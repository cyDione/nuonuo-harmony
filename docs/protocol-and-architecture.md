# Nuonuo Harmony · 协议接入与架构设计

本文档基于主仓库 **[Nuonuo](https://github.com/cyDione/nuonuo) v0.4.0** 的统一公开协议 `/v1/*`（Protocol 2.0），给出原生鸿蒙（HarmonyOS NEXT / API 12+ / Stage Model）客户端的接口映射、安全存储、实时流处理与工程分层蓝图。

---

## 1. 协议基础约定

| 项目 | 规范 |
| --- | --- |
| Base URL | 用户填写的服务端根地址（如 `https://nuonuo.example.com` 或 `http://192.168.1.10:7420`），客户端规范化时去掉尾部 `/` 与 `/v1` |
| API 前缀 | `<baseUrl>/v1` |
| 协议响应头 | `x-nuonuo-protocol: 2.0` |
| 认证请求头 | `Authorization: Bearer <accessToken>` |
| 错误响应格式 | `{ "error": { "code": string, "message": string } }` |
| 设备元数据 | `{ name: "<设备名>", kind: "phone", platform: "harmonyos", display: "full" }`（折叠屏/平板可用 `kind: "tablet"`） |

---

## 2. 认证、配对与 Token 轮换

### 2.1 探测服务端能力（公开接口）

```http
GET /v1/auth/methods
```

返回：
```json
{
  "protocol": "2.0",
  "server": { "name": "nuonuo", "version": "0.4.0" },
  "webUi": true,
  "methods": {
    "pairing": true,
    "password": false,
    "passkey": false,
    "passkeyConfigured": false
  }
}
```

### 2.2 二维码 / 配对码登录（推荐）

服务端运行 `nuonuo pair --admin --qr` 会生成 10 分钟有效的一次性二维码，内容为标准 URI：

```text
nuonuo://pair?server=https%3A%2F%2Fnuonuo.example.com&code=K7QF-2M9D
```

鸿蒙端使用 **Scan Kit (`@kit.ScanKit`)** 扫码后解析 `server` 与 `code`，提交兑换：

```http
POST /v1/auth/pair/exchange
Content-Type: application/json

{
  "code": "K7QF-2M9D",
  "device": {
    "name": "Mate 70 Pro",
    "kind": "phone",
    "platform": "harmonyos",
    "display": "full"
  }
}
```

成功返回 `201 AuthTokenBundle`：
- `accessToken`（`nna_…`，15 分钟有效）→ **仅存内存**
- `refreshToken`（`nnr_…`，30 天有效，单次轮换）→ **立即存入鸿蒙 Asset Store Kit**
- `device`（含分配的 `scopes`）、`session`

同样支持 Owner 密码登录：`POST /v1/auth/password/login`，请求体 `{ password, device }`。

### 2.3 单飞 Refresh Token 轮换（关键防踩坑）

> [!CAUTION]
> 服务端对 `refreshToken` 实行严格一次性轮换：**若旧 `refreshToken` 被并发发送两次，服务端会判定为令牌重放并立即吊销整条会话家族**。

鸿蒙端 `AuthManager` 必须实现全局互斥刷新：
1. 任意接口收到 `401` 时调用 `refreshSingleFlight()`；
2. 若已有进行中的 `refreshPromise`，所有并发 `401` 请求复用同一个 Promise，绝不重复发 `POST /v1/auth/refresh`；
3. 请求 `POST /v1/auth/refresh`（Body `{ "refreshToken": currentRefreshToken }`）；
4. 收到新 `AuthTokenBundle` 后，**先原子覆盖写入 Asset Store 中的 `refreshToken`**，再更新内存 `accessToken` 并重试原请求；
5. 若刷新本身返回 `401`，清空该服务器凭据并触发 `onAuthLost` 引导重新配对/登录。

### 2.4 鸿蒙安全存储映射

| 数据 | 存储位置 | 说明 |
| --- | --- | --- |
| `accessToken` | 内存（`SessionState`） | 不落盘，进程重启后用 `refreshToken` 静默换取 |
| `refreshToken` | `@kit.AssetStoreKit`（关键资产存储服务） | 硬件级加密保护，按 `serverId` 做 alias 隔离；可选开启生物识别解锁 |
| 服务器列表（`id`, `name`, `baseUrl`, `assistant`） | `@kit.ArkData` Preferences | 非敏感元数据，支持多台服务端一键切换 |

---

## 3. 握手与能力协商（跨版本对齐核心）

登录或切回前台后调用：

```http
GET /v1/hello
Authorization: Bearer <accessToken>
```

返回：
```json
{
  "protocol": "2.0",
  "server": { "name": "nuonuo", "version": "0.4.0", "webUi": true },
  "assistant": { "name": "糯糯", "avatar": "...", "color": "#E11D48", "language": "zh-CN" },
  "device": { "id": "...", "scopes": ["chat", "notices", "approvals", "tasks:read", "tasks:write", "admin"] },
  "sessionId": "...",
  "mainConversationId": "main",
  "features": ["..."],
  "limits": { "maxUpload": 26214400, "maxText": 32000 }
}
```

客户端功能可见性由两部分共同决定：
1. **`device.scopes`**：无 `approvals` 隐藏审批操作、无 `tasks:write` 禁用任务编辑等；
2. **`features`**：新增端云联动特性（如未来离线推送、新产物类型）按 `features.includes(...)` 动态开启，避免手机端升级后连旧服务端报错。

### 3.1 登录 / 回前台快照重同步（`GET /v1/state`）

登录（配对、密码登录、静默恢复、切换服务器）与 `EntryAbility.onForeground` 回前台后调用：

```http
GET /v1/state
Authorization: Bearer <accessToken>
```

返回 `V1StateSnapshot`（强类型定义于 `core/api/Models.ets`）：

```json
{
  "cursor": "<bootId>:<seq>",
  "bootId": "b1b2c3d4",
  "serverTime": 1767225600000,
  "router": { "state": "running" },
  "activeTickets": [
    { "id": "tkt_1", "conversationId": "main", "title": "...", "stage": "working", "sessionState": "running", "updatedAt": 1767225600000 }
  ],
  "pendingApprovals": []
}
```

快照按原子语义合并：
- `router.state` 覆盖 `ChatStore` 的 Router 运行/输入态；`idle` 同时清理断流遗留的流式草稿；
- `activeTickets` 以 `sessionState === "running"` 为唯一真相重建 Worker 状态：清理僵尸 running 记录与流式文本，保留真实运行工单的实时文本；
- `pendingApprovals` 在具备 `approvals` scope 时覆盖待审批队列（仍只由硬编码 `PaymentTicketCard` 渲染）；
- 快照 `cursor` 合并进 SSE `Last-Event-ID` 游标，旧 epoch/旧 `seq` 不会回退；旧版无 `/v1/state` 的服务端自动降级到既有 `hydrateInitialData` / 回前台补齐路径。

---

## 4. 核心业务接口速查

### 对话与消息（`chat`）
- `GET /v1/conversations?archived=0|1` — 会话列表（主聊 `main: true` + 侧聊）
- `POST /v1/conversations` — 新建侧聊 `{ title? }`
- `GET /v1/conversations/:id/messages?after=<msgId>&limit=50` — 历史与增量拉取（`:id` 支持 `main`）
- `POST /v1/conversations/:id/messages` — 发消息 `{ text, clientId, attachments?: string[] }`（`clientId` 幂等去重）
- `POST /v1/conversations/:id/read` — 标记已读
- `POST /v1/conversations/:id/stop` — 停止该对话全部运行中工单并中止 Router 本轮回复；客户端严格按 `GET /v1/hello` 的 `features.includes('chat.stop')` 协商，旧服务端或返回 `404/405/501` 时回退为逐工单 `POST /v1/tickets/:id/stop`

### 附件与受保护产物（`chat` / `tasks:read`）
- `POST /v1/uploads` — `multipart/form-data`（`file` + 可选 `conversation`）→ 返回 `{ upload: Attachment }`
- `POST /v1/auth/resource-ticket` — `{ path, maxUses?: 4 }` → 返回 30 秒临时票据 `{ ticket, expiresAt }`，供 `ArkWeb` 预览 HTML 产物或文件下载使用

### 高危审批（`approvals`）
- `GET /v1/approvals` — 获取全部待确认卡片（`id`, `task`, `tool`, `action`, `risk`, `reason`, `createdAt`）
- `POST /v1/approvals/:id` — 提交审批 `{ approve: boolean, note?: string, scope?: "once" | "task" | "always" }`（非 `admin` 仅限 `once` / `task`）

### 安全凭据输入卡（`credentials.v1`，写操作需 `admin`）
- **能力协商**：仅当 `GET /v1/hello` 的 `features` 包含 `credentials.v1` 时启用凭据卡片网络请求与提交；旧服务端缺少该能力时优雅降级，不请求 `/v1/state` 的凭据字段、不暴露密钥输入控件。
- **脱敏元数据来源**：消息内嵌 `credentialRequest`、`GET /v1/state` 的 `pendingCredentialRequests`、`GET /v1/tickets*` 的 `credentialRequests` 以及审批的 `credentialUse` / `standing`。未知状态与未知目标类型按只读、非 pending 处理，保持前向兼容。
- **公开路由**：
  - `GET /v1/credentials` — 只返回非敏感凭据元数据（`secretHint`、绑定域名、策略等），不返回 secret。
  - `POST /v1/credential-requests/:id/submit` — `{ account?: string, secret: string, grant?: "once" | "always" }`；仅 `vault` 目标提供「永久允许」，`source` / `plugin` / `mcp` 固定一次性填写。
  - `POST /v1/credential-requests/:id/cancel` — `{ reason?: string }`。
- **安全约束**：卡片由硬编码 `CredentialRequestCard` 渲染，物理独立于 `SurfaceCard` 与聊天 Markdown；`secret` 仅存在于输入控件的瞬时本地状态并直接进入提交请求体，不写入 Store、Preferences、文件或 `hilog`；提交失败/冲突时清空或脱敏错误文本，409 冲突后清空已输入密钥并刷新状态。

### 语音、任务与主动能力（M2+）
- `POST /v1/transcribe` / `POST /v1/speech` — 语音听写与朗读
- `GET /v1/tickets/*`, `/v1/artifacts/*`, `/v1/feed/*`, `/v1/ideas/*`, `/v1/goals/*`, `/v1/memories/*` — 活动步骤、成品、动态、点子、目标与记忆

### 远端浏览器接管与云电脑画面（`admin` / `tasks:read`）

浏览器与登录会话保存在执行任务的主机上。`local:…` 指糯糯服务端所在的机器。只有标签截图能力时，App 拉取原标签画面，把触摸位置换算成远端坐标，向同一服务端提交输入。云电脑提供交互流时，App 用 ArkWeb 打开服务端签发的查看器地址，画面和触摸由该查看器处理。具体是否经过中继取决于服务商与网络。两种模式均由糯糯服务端负责授权、暂停自动操作和交还。[Nuonuo 接管接口](https://github.com/cyDione/nuonuo/blob/main/apps/daemon/src/app.ts) · [Instabox 桌面流实现](https://github.com/cyDione/nuonuo/blob/main/plugins/instabox/index.mjs)

- **交互式接管（需 `admin` scope）**：
  - `GET /v1/browsers` — 返回 `{ available, computer, pages }`，列出当前本地与云电脑浏览器页签及 `handoff` 状态；若 `available === false` 或返回 `403`/`501`，客户端优雅降级。
  - `POST /v1/browsers/open` — `{ url? }` 打开或唤醒浏览器页签，返回 `{ key, url?, hasDesktop?, computerId? }`。
  - `POST /v1/browsers/handoff` / `POST /v1/browsers/return` / `POST /v1/browsers/close` — 暂停/交还/关闭指定 `key` 的远端控制权。
  - `POST /v1/browsers/input` — `{ key, mode?: "page" | "desktop", action }` 发送点击、双击、右键、拖拽、滚动、文本输入（非 ASCII/多行自动走 `paste`）、快捷键、跳转与刷新。
  - `GET /v1/browsers/screenshot?key=<encodedKey>` — 经 Bearer 头拉取实时截图二进制（严禁 URL 携带长期令牌）；返回体需为合法 PNG/JPEG/WebP/GIF/BMP 字节流。
  - `POST /v1/computers/:id/desktop` — `{ viewOnly? }` 申请云电脑实时交互流 `{ ok, url, expiresAt? }`；若 `url` 为受保护 `/v1/*` 相对路径，客户端先走 `POST /v1/auth/resource-ticket` 换取 30 秒临时票据再交由 `ArkWeb` 加载；当实时流发生 HTTP `>=400`、SSL 校验失败（取消而非绕过）、渲染退出、凭证过期或 8 秒加载超时时，自动平滑回退至截图画布模式（优先直接展示截图首帧，避免白屏）。
  - `GET /v1/computers/:id/desktop/screenshot` — 云电脑桌面截图二进制（同时作为云端页签截图失败时的自动回退端点）。
  - 已有页签 `key` 时，App 并行请求截图、接管和可用的桌面流。只有任务 ID 时，App 在查询对应页签的同时显示任务预览。普通标签和桌面截图都要等服务端确认控制权，点按只作用于当前画面的有效区域。
  - ArkWeb 首次内容绘制（`onFirstContentfulPaint`）后显示实时流并暂停截图轮询。查看器直接接收触摸和键盘输入。空 HTML 即使返回 HTTP 200 并完成加载，也应继续显示截图。界面用“云桌面实时流”和“截图模式”标明实际路径。
  - 打开、接管、交还以各自 POST 的回执为准，会话列表在后台刷新。临时接管期间退出会在接管完成后释放一次。由任务进入时，返回上一级保留暂停状态，用户点击“交还”且服务端确认后才恢复任务。
- **只读任务看一眼（需 `tasks:read` scope）**：
  - `GET /v1/browser/:ticketId/state` — 任务当前浏览页面与步骤记录 `{ state, steps }`。
  - `GET /v1/browser/:ticketId/screenshot` / `GET /v1/browser/:ticketId/steps/:n` — 任务实时截图与历史步骤截图。历史截图始终只读。实时任务截图也用于接管页预览；要通过这帧发送输入，当前已接管的目标必须与 `local:<ticketId>` 一致。

若要为普通服务端标签增加低延迟直播，需要把同一浏览器会话接到可交互的显示服务，并通过 `GET /v1/hello` 返回的 `features` 协商新能力。有 VNC 显示面时可用 noVNC 通过 WebSocket 复用已有桌面；新建受控浏览器环境时可评估 Neko 的 WebRTC 方案，允许 ICE 直连或 TURN 中继。两者都需将临时查看器与当前标签、控制权及显式交还绑定。[noVNC](https://github.com/novnc/noVNC) · [Neko WebRTC 配置](https://neko.m1k1o.net/docs/v3/configuration/webrtc)

### Gmail 跟进（`ticket.followup` 能力）

当 `GET /v1/hello` 的 `features` 包含 `ticket.followup` 时，客户端在活动卡片与活动详情中消费任务上的可选 `followup` 摘要（`TicketFollowupSummary`）；未声明该能力时完全隐藏跟进卡片、动作与试用开关，仅保留原有任务展示（优雅降级）。摘要只包含非敏感元数据（`targetLabel` / `targetEmail` / `dueAt` / `timezone` / `status` / `detail` / `outcomeReason` / `recommendedDueAt` / `recommendedReason` / `paused` / `threadUrl?`），**绝不包含邮件正文或草稿正文**，客户端也不将任何正文、Token 或 secret 写入 `hilog` 或持久化存储。

- **只读与设置（`admin`）**：`GET /v1/followups/settings` → `{ settings: { enabled, halted, updatedAt }, stats }`；`PUT /v1/followups/settings` 提交 `{ enabled?, halted? }`（试用开关 / 紧急停用，默认关闭，仅管理员设置页展示）。
- **版本围栏动作（`tasks:write`；`redraft` 额外要求 `chat`）**：

| 路由 | 请求体 | 说明 |
| --- | --- | --- |
| `POST /v1/tickets/:id/followup/reschedule` | `{ version, dueAt? \| dueLocal? + timezone? }` | 改期；`dueLocal` 为 `YYYY-MM-DD HH:mm`，服务端按跟进时区解析并拒绝夏令时不存在/歧义时刻（400） |
| `POST /v1/tickets/:id/followup/cancel` | `{ version }` | 取消跟进 |
| `POST /v1/tickets/:id/followup/handled` | `{ version }` | 标为已处理 |
| `POST /v1/tickets/:id/followup/redraft` | `{ version }` | 草稿失败后重新起草（需 `chat`） |
| `POST /v1/tickets/:id/followup/restart` | `{ version, dueAt? \| dueLocal? + timezone? }` | 按用户补发原信重新计时（无可用补发原信时服务端返回 409） |

- 动作响应为 `{ followup: TicketFollowupSummary, ticket?: TicketItem }`；客户端用响应立即更新活动列表与活动详情，并以服务端返回的 `canReschedule` / `canCancel` / `canRedraft` / `canRestartFromFollowupSent` 再叠加设备 scope 控制按钮显隐。
- **409 版本冲突可恢复**：携带旧 `version` 返回 `409 conflict` 时提示「跟进已被更新，已刷新，请重试。」并自动重新拉取 `/v1/tickets` 与当前活动详情（`/v1/tickets/:id`），下一次点击使用新版本。403/404/400 展示服务端错误消息。
- **状态前向兼容**：`waiting` / `checking` / `draft_delivered` / `replied_silent` / `replied_expired` / `needs_decision` / `unverifiable` / `cancelled` / `handled` 有中文标签与说明；未来新增状态统一显示「跟进状态未知」且不抛出异常。
- `threadUrl` 仅在设备具备 `chat` scope 时由服务端下发；客户端只提供「复制原邮件链接」（剪贴板），不将长期令牌拼入任何 URL。

### 关注 / 后台暂停 / 摘要（`attention` 能力）

当 `GET /v1/hello` 的 `features` 包含 `attention` 且设备具备 `tasks:read` 时，伴随面板「活动」页展示提醒/后台暂停控制与「待汇总变化」；写操作（暂停、恢复、现在汇总）额外要求 `tasks:write`（管理员可写）。未声明 `attention` 或缺少 scope 时整块隐藏。

- **读取（`tasks:read`）**：`GET /v1/attention` → `AttentionOverview`（`epoch`、`muted`、`pauses[]`（每条带 `impact`）、`muteImpact`、`agreements`）；`GET /v1/digest` → `{ matters[], count }`。
- **预览与执行**：`POST /v1/attention/preview` 提交 `{ scopes?: PauseScope[], mute? }` → `{ pause: PauseImpact, mute? }`；`POST /v1/pauses` 提交 `{ scopes }` → `{ pauses, impact, overview }`；`POST /v1/pauses/resume` 提交 `{ scopes? }`（省略即全部恢复）→ `{ resumed, results, impact, overview }`；`POST /v1/digest/consume` → `{ delivered, bannerSuppressed?, reason? }`。
- **影响范围与未受影响项必须同时展示**：预览/暂停前展示受影响约定（跟进、定时任务、来源、任务、主动筛查）以及 `unaffected.otherSources`、`unaffected.manualWork`、`unaffected.approvals`（其他来源、手动工作、审批不受影响）。
- **暂停与静音语义区分**：静音只停普通提醒（后台检查与站内结果照常）；后台暂停会停止选中范围的定时读取、事件复核、重试与模型调用。恢复时只按当前时间核实现状一次，不批量补报暂停期间的变化。
- **恢复结果与未知状态**：`resumed` / `rescheduled` / `preserved` 展示「已恢复：只核实现状一次，不批量补报。」；`unverifiable` / `cancelled` / `disabled` / `still_paused` 展示服务端 `detail` 或降级提示；未来未知状态展示「已提交恢复，部分项状态未知，请稍后刷新。」。未知 `PauseKind` 统一显示「其他范围」。
- **SSE 与前后台**：`event: message` 下的 `pause.updated` 刷新 `/v1/attention` 与 `/v1/digest`；`settings.updated` 的 `notify` / `attention` 键同样刷新；进入前台、重连与握手补数时按能力刷新。409/网络错误提示后刷新概览以恢复一致状态。

### 活动结构化时间线（`tickets.timeline` 能力）

- `GET /v1/hello` 的 `features` 含 `tickets.timeline` 时，活动列表直接消费 `ticket.cardSummary`；活动详情消费 `summaryHeadline` / `fullSummary` / `steps[]` / `thoughts[]`，在详情页展示「结果摘要」「思考过程」与有序步骤时间线。
- 未知 `thought.kind` 或步骤状态保留文本/原值，不抛错；空文本跳过。
- 旧版服务端未声明 `tickets.timeline` 且无 `steps` 时，降级为极简 `transcript` 映射，不在客户端重写业务级工具日志清洗。

### 本任务验收编号（NNA-FUP / NNA-PAUSE / NNA-TIMELINE）

| 编号 | 通过条件 | 对应自动化/检查 |
| --- | --- | --- |
| NNA-FUP-01 | 仅当 `hello.features` 含 `ticket.followup` 时展示跟进与动作；缺失时隐藏且不报错 | `FollowupAttention.test.ets` |
| NNA-FUP-02 | 跟进阶段、状态标签/色调与说明覆盖全部已知状态；未知状态安全降级 | 同上 |
| NNA-FUP-03 | 动作权限 = 服务端 `can*` 标志 + `tasks:write`/`chat` scope；`redraft` 需 `chat` | 同上 |
| NNA-FUP-04 | 改期/重新计时输入校验 `YYYY-MM-DD HH:mm`，按跟进时区解析并拒绝夏令时不存在/歧义时刻 | 同上 |
| NNA-FUP-05 | 409 版本冲突提示刷新后重试并自动重拉；403/404/400/5xx 展示可恢复提示 | 同上 |
| NNA-FUP-06 | 跟进展示仅含非敏感元数据（称呼/邮箱/到期/推荐），不含邮件或草稿正文 | 同上 |
| NNA-FUP-07 | 五个公开动作路由与 `{ version }` / `dueAt`/`dueLocal`+`timezone` 请求体对齐服务端 | `NuonuoClient.ets` + 静态核对 |
| NNA-FUP-08 | 管理员试用开关/紧急停用走 `GET/PUT /v1/followups/settings`，非管理员与无能力时隐藏 | `FollowupAttentionViews.ets` |
| NNA-PAUSE-01 | 仅当 `features` 含 `attention` 且 `tasks:read` 时展示；未知暂停类型显示「其他范围」 | `FollowupAttention.test.ets` |
| NNA-PAUSE-02 | 按 `source` / `followup` / `routine` / `task` / `proactive` 生成可选暂停对象 | 同上 |
| NNA-PAUSE-03 | 活动暂停行展示范围名称，未知类型回退 `targetId` 且不抛错 | 同上 |
| NNA-PAUSE-04 | 暂停预览同时列出受影响约定与未受影响项（其他来源、手动工作、审批） | 同上 |
| NNA-PAUSE-05 | 恢复结果映射 `resumed`/`rescheduled`/`preserved`、异常状态与未知状态提示 | 同上 |
| NNA-PAUSE-06 | 暂停/恢复 409 与其他错误可恢复并刷新概览；静音与暂停文案区分 | 同上 |
| NNA-PAUSE-07 | 摘要事项格式化（价格卡/文本/未知类型）与消费提示覆盖空摘要/静音抑制/正常汇总 | 同上 |
| NNA-TIMELINE-01 | `tickets.timeline` 下直读 `cardSummary`、`summaryHeadline`、`fullSummary` | `ActivityTimeline.test.ets` |
| NNA-TIMELINE-02 | `steps[]` / `thoughts[]` 有序消费，未知类型与空文本前向兼容 | 同上 |
| NNA-TIMELINE-03 | 能力缺失或字段为空时降级到 `latestReport` / `transcript`，不重写业务日志清洗 | 同上 |

---

## 5. 实时事件流（SSE）在鸿蒙端的实现要点

### 订阅端点

```http
GET /v1/events
Authorization: Bearer <accessToken>
Accept: text/event-stream
```

可选 `?conversation=main|<id>` 过滤单会话。

### 事件类型（与 `@nuonuo/client` 严格一致）

| SSE `event:` | JSON `data` 关键字段 | 客户端处理 |
| --- | --- | --- |
| `ready` | `{ protocol, device, sessionId, bootId, cursor, replayed }` | 标记在线状态、重置重连退避为 1s；记录 `<bootId>:<seq>` 游标；`replayed=false` 触发 `/v1/state` 重同步，`replayed=true` 仅做增量补齐 |
| `reset` | `{ bootId, cursor, reason }` | 服务端重启 / 游标过期：立即采用新游标并触发一次 `/v1/state` 原子重同步（随后同一游标的 `ready` 不重复拉取） |
| `approval` | `{ op: "requested", approval }` / `{ op: "resolved", id }` | 实时弹出或移除审批确认卡 |
| `message` | `type: "message.created" \| "message.updated"` + `{ conversationId, messageId, message? }` | 插入或更新气泡；如无内嵌 `message` 则按 `after` 补拉 |
| `message` | `type: "reply.delta"` + `{ conversationId, callId, text }` | 流式追加当前回复气泡草稿 |
| `message` | `type: "conversation.updated"` + `{ conversationId }` | 刷新会话列表顺序与未读角标 |
| `message` | `type: "notice"` + `{ kind, title, body, silent }` | 非静默时展示应用内横幅或系统通知 |
| 其他未知类型 | 任意 | **静默忽略**，保持前向兼容 |

每条 SSE 帧可携带 `id: <bootId>:<seq>`；客户端解析 `id:` 字段并通过请求头 `Last-Event-ID` 断线续传。`ready`/`reset` 缺少 `id:` 时回退读取 JSON `data.cursor`。

### 鸿蒙网络层注意事项

1. **流式接收**：使用 `@kit.NetworkKit` 的 `http.createHttp().requestInStream()`，监听 `dataReceive` 回调接收 `ArrayBuffer`。
2. **UTF-8 跨分片解码**：使用 `@kit.ArkTS` 的 `util.TextDecoder.create('utf-8', { ignoreBOM: true })` 并传 `{ stream: true }`，防止中文字符恰好被 TCP 分片截断产生乱码。
3. **重连与退避**：网络波动按 `1s → 2s → 4s → ... → 30s` 指数退避；遇到 `401` 先走单飞刷新再重连；收到 `403` 或刷新 `401` 则停止重连并提示重新认证。重连请求头携带 `Last-Event-ID`（仅 `<bootId>:<seq>`，绝不携带任何 Token）。
4. **前后台切换补齐**：
   - `onBackground`：停止 SSE 并保留内存中的 `<bootId>:<seq>` 游标（不落盘），允许系统回收长连接；
   - `onForeground`：重建 SSE（带 `Last-Event-ID`），调用 `GET /v1/state` 原子合并快照，并立即对活跃/侧聊会话执行 `GET /v1/conversations/:id/messages?after=<lastServerMessageId>` 增量补齐；消息按 `id` 去重合并，避免重复插入。

### 5.1 验收对照（Task 12-31 state-resync）

| 验收编号 | 实现位置 | 验证方式 |
| --- | --- | --- |
| NNA-STATE-01 | `Models.ets` `V1StateSnapshot`、`NuonuoClient.fetchState()` | `StateResync.test.ets` 游标解析/合并用例 + `hvigorw assembleHap` |
| NNA-STATE-02 | `StateCursor.ets` `StateResyncTracker`、`NuonuoClient` `Last-Event-ID` | `StateResync.test.ets` ready/reset/重放单次拉取用例 |
| NNA-STATE-03 | `SseParser.ets` `id:` 解析、`NuonuoClient.consumeSseFrameCursor` | `SseParser.test.ets` 跨 chunk/CRLF `id:` 用例 |
| NNA-STATE-04 | `CompanionStore.applyStateSnapshot`、`ApprovalStore.applyPendingSnapshot`、`ChatStore.applyRouterSnapshotState` | `StateResync.test.ets` 僵尸清理/运行态保留/审批覆盖用例 |
| NNA-STATE-05 | `ChatStore.catchUpConversation` + `StoreHub.catchUpConversationsViaAfterCursor` | `StateResync.test.ets` `after` 游标与去重用例 |
| NNA-STATE-06 | `StoreHub.onForeground` / `reconcileStateDirect` / `reconcileStateFromServer`（`EntryAbility` 生命周期接线） | `hvigorw assembleHap` + 代码走查 |
| NNA-STOP-01 | `ChatStopPolicy.ets` `ChatStopFeature` / `ConversationStopCoordinator` | `ChatStop.test.ets` 能力协商直连用例 |
| NNA-STOP-02 | `ConversationStopCoordinator` 旧服务端逐工单回退 | `ChatStop.test.ets` 无 `chat.stop` 回退用例 |
| NNA-STOP-03 | `ConversationStopCoordinator` 404/405/501 回退、并发保护、错误透传 | `ChatStop.test.ets` 边界用例 |
| NNA-SEC-01 | `buildSseHeaders`：Bearer 仅驻留 `Authorization` 头 | `StateSecurity.test.ets` 请求头用例 + 静态扫描 |
| NNA-SEC-02 | `StateCursor` 严格 `<bootId>:<seq>` 校验，拒绝畸形控制帧 | `StateSecurity.test.ets` 输入加固用例 |
| NNA-SEC-03 | `refreshSingleFlight` / `AssetVault` / `resource-ticket` 未改动 | `git diff` 核对未触碰相关实现 |
| NNA-SEC-04 | `PaymentTicketCard` / `SurfaceCard` 未改动 | `git diff` 核对未触碰相关文件 |
| NNA-SEC-05 | 新增 `hilog` 仅输出静态原因与错误码，不含 Token/游标/正文 | 静态扫描 + `StateSecurity.test.ets` 游标元数据用例 |

---

## 6. 推荐 Stage Model 目录划分

待 DevEco Studio 生成工程后，建议 `entry/src/main/ets/` 按单向分层组织：

```text
entry/src/main/ets/
├── entryability/
│   └── EntryAbility.ets          # 生命周期、深链 nuonuo://pair、窗口断点初始化、前后台状态通知
├── pages/
│   └── Index.ets                 # 唯一入口页，通过 WithEnv 注入主题并挂载 NuonuoShell
├── core/
│   ├── auth/
│   │   ├── AssetVault.ets        # @kit.AssetStoreKit 存取 refreshToken
│   │   ├── PairUriParser.ets     # 解析 nuonuo://pair?server=...&code=...
│   │   └── ServerRegistry.ets    # 多服务端配置持久化
│   ├── api/
│   │   ├── Models.ets            # Protocol 2.0 强类型模型（strict ArkTS，零演示模型）
│   │   ├── SseParser.ets         # UTF-8 流式分帧 + 未知事件静默忽略
│   │   └── NuonuoClient.ets      # 单飞刷新 + REST + SSE + /v1/transcribe + resource-ticket
│   ├── audio/
│   │   ├── VoiceRecorder.ets     # API 26 AudioCapturer 降噪录音（长按糯糯球直发）
│   │   └── TtsPlayer.ets         # @kit.MediaKit TTS 语音播报（联动 miniBar 展开播控）
│   ├── router/
│   │   └── AppRouter.ets         # HdsNavigation 推栈路由管理
│   └── store/
│       ├── SessionStore.ets      # 当前连接、hello.features、在线状态、夜间静守、localPreviewMode
│       ├── ChatStore.ets         # 主聊/侧聊/外部渠道、流式 delta、幂等发送队列
│       ├── ApprovalStore.ets     # 待审批队列、物理隔离撕票卡（2/3 档语义一键直点）
│       ├── CompanionStore.ets    # 动态、成果归档、目标/点子、记忆信任隔离、个性心境
│       └── StoreHub.ets          # 全局单一 Store 注册中心
├── features/
│   ├── welcome/                  # 未配对独立清透瓷白欢迎页（ScanKit 扫码 / 手动连接 / 本地预览入口）
│   ├── shell/                    # HdsNavigation + 3 栏悬浮 HdsTabs(miniBar) + HdsSideBar(Embed) 根壳
│   ├── chat/                     # 双向轻气泡主聊/侧聊（SelectionContainer、零工具噪音）、会话速切
│   ├── companion/                # 固定 3 栏伴随半模态（活动 / 浏览器 / 它是谁 轻览+快审）+ 个性心境/记忆全屏页
│   ├── feed/                     # 动态流 + LazyVWaterFlowLayout 成果归档 + ArkWeb 沙箱预览
│   ├── progress/                 # 计划（长期目标 / 点子）
│   └── settings/                 # 顶栏进入的两层分级设置（5 项手机高频 HdsListItemCard + 折叠服务端高级）
└── shared/
    ├── theme/                    # 1:1 映射 design-system/nuonuo-harmony/tokens.json（清透瓷白 / Grok OLED + 6 色）
    ├── layout/                   # WindowUtil 横纵断点 + API 26 ContainerReader 辅助工具
    ├── surface/                  # Nuonuo Surface v1（A2UI v1.0）无 eval 求值器与 14 组件渲染器
    ├── utils/                    # FormatUtil 时间/金额/文件大小格式化
    └── components/               # LucideIcon、MochiMascot（官方四态大福 + hdsEffect）、PaymentTicketCard、MarkdownTextView
```

---

## 7. 后续需要主仓配合增强的能力（二期可选）

当前 `v0.4.0` 服务端已经足以跑通完整的 **M1 + M2** 体验；后续如需体验更接近原生即时通讯，可在主仓库 `cyDione/nuonuo` 增量补充两项能力（通过 `hello.features` 向下兼容）：

1. **离线推送注册**（`POST /v1/devices/:id/push`）：切后台后用 Huawei Push Kit / ntfy / Bark 推送高危审批与重要动态提醒。
2. **机器可读 OpenAPI 导出**：从 `apps/daemon` 导出 `openapi.json`，便于本仓库校验模型字段与主仓零漂移。
