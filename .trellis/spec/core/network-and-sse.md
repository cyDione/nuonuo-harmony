# `core/` 网络与 SSE 实时流规范

核心实现：`NuonuoClient.ets`、`SseParser.ets`、`StoreHub.ets`、`SessionStore.ets`、`ChatStore.ets`。

## 1. HTTP 传输与兼容性规范（`NuonuoClient.ets`）

- 统一基于 `@kit.NetworkKit` `http.createHttp()`，每次短请求在 `finally` 中必须调用 `req.destroy()` 释放原生资源。
- **401 自动单飞重试**：`authorizedJson`、`authorizedBinary`、`uploadFile` 在发包前检查 `!hasSessionToken()`，收到 `401` 后调用 `refreshSingleFlight()` 并重试一次。
- **HarmonyOS API 12–22 `PATCH` 降级兼容**：发送 `method: PUT` + `customMethod: 'PATCH'`；若系统忽略 `customMethod` 导致服务端返回 `404`/`405` 或底层抛错 `401`，自动回退为 `POST` + `X-HTTP-Method-Override: PATCH`（与服务端 `apps/daemon/src/app.ts` 对应）。
- **附件上传**：通过 `buildMultipartBody()` 手动构造二进制 `multipart/form-data` 提交至 `POST /v1/uploads`。
- **能力范围现状**：已覆盖全部核心 `/v1/*` 端点、`/v1/speech`（经 `TtsPlayer` `@kit.MediaKit` `AVPlayer` 播放）以及 `/v1/transcribe`（经 `VoiceRecorder` API 26 降噪录音 + `module.json5` `ohos.permission.MICROPHONE` 权限直发）。
- **活动时间线能力协商（`tickets.timeline`）**：`ActivityTimeline` 通过 `SessionStore.hasFeature('tickets.timeline')` 与响应字段存在性优先直读服务端下发的 `ticket.cardSummary` 及 `detail.steps` / `detail.thoughts` / `detail.summaryHeadline` / `detail.fullSummary`，仅在连接旧版未升级服务端时执行极简 `transcript` 降级映射，严禁在客户端重写业务级工具日志解析或 shell 横幅正则。

## 2. SSE 实时流与防截断解码（`SseParser.ets` + `NuonuoClient.ets`）

- **流式订阅**：使用 `http.createHttp().requestInStream("${baseUrl}/v1/events", { method: GET, header: { Accept: 'text/event-stream', Cache-Control: 'no-cache', Authorization: 'Bearer ...' }, readTimeout: 0, connectTimeout: 15000, usingCache: false })`。
- **UTF-8 多字节与 CRLF 跨 chunk 拼接（`SseParser.ets`）**：
  - 使用 `@kit.ArkTS` `util.TextDecoder.create('utf-8', { ignoreBOM: true })`，每次 `dataReceive` 传 `{ stream: true }`，`dataEnd` 调用 `flush()`（`{ stream: false }`），防止中文多字节字符跨 TCP 分片乱码。
  - 通过 `pendingCarryCr: boolean` 正确处理被切在两个 chunk 边界上的 `\r\n`，按 `\n\n` 分帧、跳过 `:` 注释行、合并多行 `data:`。
- **防竞态代次控制与退避（`NuonuoClient.ets`）**：
  - 用递增 `sseGen` 屏蔽过期回调；`dataEnd` 只 flush 解析器，连接终止统一以 `requestInStream()` Promise 结算为准，避免吞掉真实的 `401`/`403` HTTP 状态码。
  - `401` 触发 `refreshSingleFlight()` 重连；`403` 或刷新失败停止流并回调 `onDisconnected(true)`。
  - 网络抖动重连退避：初始 `1000ms`，每次 `× 1.8`，上限 `20000ms`（收到 `ready` 或 `2xx` 重置为 `1000ms`）；UI 断线横幅防抖 `2500ms`。
- **SSE 游标与 `Last-Event-ID`（`SseParser.ets` + `StateCursor.ets` + `NuonuoClient.ets`）**：
  - 解析每帧 `id:` 字段（`<bootId>:<seq>`）；`ready`/`reset` 缺少 `id:` 时回退读取 JSON `data.cursor`。
  - 重连请求头携带 `Last-Event-ID`（仅游标，绝不携带 Token）；`StateCursor.merge` 保证同一 epoch 游标不回退、新 `bootId` 可切换；`configure()` / `clearInMemoryToken()` / `resetSseCursor()` 清零游标。
  - `StateResyncTracker` 保证：初始 `ready(replayed:false)` 与 `reset` 触发 `GET /v1/state`；`reset + ready(replayed:false)` 只拉取一次；`ready(replayed:true)` 跳过快照；失败 reconcile 清理去重窗口。
- **快照原子重同步（`StoreHub.ets`）**：
  - 登录 / 回前台 / SSE 触发时调用 `GET /v1/state`（`V1StateSnapshot` 强类型）；`router.state` 覆盖 Router 状态并清理空闲流式草稿；`activeTickets` 清理僵尸 Worker 状态/文本并保留真实运行工单文本；`pendingApprovals` 覆盖待审批队列；快照 `cursor` 回写 `Last-Event-ID`。
  - 旧版无 `/v1/state` 的服务端优雅降级到既有 `hydrateInitialData` / 回前台补齐路径。
- **静默忽略未知事件（`StoreHub.ets`）**：
  - 消费 `ready`、`reset`、`approval`、`notice` 及 `message` 下的各类子事件；遇到格式异常 JSON 或服务端新增的未知事件类型时**必须静默忽略**，严禁抛错导致 SSE 断流。

## 3. 前后台生命周期与消息幂等

- **后台挂起与回前台补齐（`EntryAbility.ets` → `SessionStore.ets` → `StoreHub.ets`）**：
  - `onBackground()`：停止传感器服务、清理断线定时器并主动关闭 SSE（`stopEventsStream()`），内存保留 `Last-Event-ID` 游标不落盘。
  - `onForeground()`：若 `hasSessionToken()` 仍有效则立即重连 SSE（带 `Last-Event-ID`）并调用 `StoreHub.reconcileStateDirect('foreground', true)`：
    1. `GET /v1/state` 原子合并 Router / 活跃工单 / 待审批快照并回写游标；
    2. 对活跃/侧聊会话拉取 `?after=<lastServerMessageId>&limit=80` 增量补齐并按 `id` 去重合并（遇 404 回退全量加载）；
    3. 刷新工单列表；旧版服务端无 `/v1/state` 时降级为原有审批/工单/消息补齐。
  - 若后台期间令牌已过期，走 `trySilentRestore()` 单飞刷新并全量拉齐；SSE 断线重连 `ready(replayed:true)` 只做 `after` 增量补齐，不重复拉取快照；`reset` 触发一次原子快照重同步。
- **会话级停止协商（`ChatStopPolicy.ets` + `StoreHub.stopConversation`）**：
  - 仅在 `hello.features` 包含 `chat.stop` 时调用 `POST /v1/conversations/:id/stop`；旧服务端或返回 `404/405/501` 时回退逐工单 `POST /v1/tickets/:id/stop`；并发停止加单飞保护。
- **发送幂等与 24ms 流式节流（`ChatStore.ets`）**：
  - `sendMessage()` 通过 `NuonuoClient.createClientId()`（`util.generateRandomUUID(true)`）生成稳定 `clientId`，插入乐观节点 `local_${clientId}`；弱网重试复用原 `retryClientId`，收到服务端 DTO 后经 `replaceOptimisticNode()` 原地对账替换。
  - `appendReplyDelta()` 按 `conversationId::callId` 缓冲，每 `24ms` 合并写入对应 `ObservableMessage.text`。
