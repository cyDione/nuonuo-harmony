# `core/` 目录结构与依赖边界

## 源码布局（`entry/src/main/ets/`）

| 目录/文件 | 职责 | 关键符号 |
| --- | --- | --- |
| `entryability/EntryAbility.ets` | Stage Model Ability 入口：全屏、`FOLLOW_DESKTOP`、`WindowUtil` 初始化、深链 `nuonuo://pair` 消费、前后台切换 | `EntryAbility`, `onCreate`, `onNewWant`, `onWindowStageCreate`, `onForeground`, `onBackground` |
| `core/auth/AssetVault.ets` | `@kit.AssetStoreKit` 硬件级加密存储 Refresh Token（按 `serverId` 隔离） | `AssetVault`, `saveRefreshToken`, `readRefreshTokenOutcome`, `deleteRefreshToken` |
| `core/auth/ServerRegistry.ets` | `@kit.ArkData` `preferences`（`nuonuo_server_registry`）存非敏感多服配置与本地外观偏好 | `ServerRegistry`, `ServerProfile`, `LocalUiPrefs` |
| `core/auth/PairUriParser.ets` | `nuonuo://pair` URI 解析、Base URL 归一化与 `XXXX-XXXX` 配对码格式化 | `PairUriParser`, `parse`, `normalizeBaseUrl`, `formatPairingCode` |
| `core/api/Models.ets` | Protocol 2.0 全量显式 DTO 与响应信封接口（100+ 接口） | `NuonuoSurface`, `SurfaceComponent`, `MessageDto`, `ApprovalDto`, `TicketDto`, `HelloResponse`, `MessageLegacyCardMeta` 等 |
| `core/api/NuonuoClient.ets` | `/v1/*` 全量 REST 客户端（~70 方法）、单飞刷新、PATCH 降级、multipart 上传、资源票据与 `requestInStream` SSE 管理 | `NuonuoClient`, `NuonuoApiError`, `refreshSingleFlight`, `createResourceTicket`, `createClientId`, `openSseConnection` |
| `core/api/SseParser.ets` | 跨 TCP chunk 安全的 UTF-8 与 `\r\n`/`\n\n` SSE 帧解析器（含 `id:` 游标字段） | `SseParser`, `feed`, `flush` |
| `core/api/StateCursor.ets` | `<bootId>:<seq>` 游标解析/合并与 `ready`/`reset` 快照重同步状态机 | `StateCursor`, `StateResyncTracker` |
| `core/audio/TtsPlayer.ets` | 基于 `@kit.MediaKit` `AVPlayer` 播放 `/v1/speech` 语音合成音频 | `TtsPlayer` |
| `core/router/AppRouter.ets` | 二级页面 `NavPathStack` 路由管理与 17 个常量路由 | `AppRouter`, `SecondaryRoutes` |
| `core/store/StoreHub.ets` | 全局单例聚合、SSE 事件总分发器、`/v1/state` 快照重同步与前后台增量补齐编排 | `StoreHub`, `reconcileStateDirect`, `reconcileStateFromServer`, `dispatchSseFrame` |
| `core/store/ChatStopPolicy.ets` | `chat.stop` 能力协商与逐工单停止降级协调器 | `ChatStopFeature`, `ConversationStopCoordinator` |
| `core/store/SessionStore.ets` | 多服连接、静默恢复、RBAC Scope / `hello.features` 能力判断、深链队列、未认证 v25 展示数据 | `SessionStore`, `trySilentRestore`, `hasFeature`, `hasScope`, `isAdmin`, `handleIncomingPairUri` |
| `core/store/ChatStore.ets` | 会话列表、消息流、`ObservableMessage` 24ms delta 合并、乐观幂等发送、Surface 提交状态回写 | `ChatStore`, `ObservableMessage`, `ConversationStreamState`, `sendMessage`, `appendReplyDelta`, `catchUpActiveConversation` |
| `core/store/ApprovalStore.ets` | `/v1/approvals` 高危审批队列、裁决与授权撤销 | `ApprovalStore`, `refreshFromServer` |
| `core/store/CompanionStore.ets` | 工单、动态、目标、点子、产物、浏览器、云电脑、心境、记忆、技能、模型路由与设置全量状态 | `CompanionStore`, `requestArtifactPreviewUrl`, `applySubmittedSurface` |

## 依赖方向红线

- `core/auth/*`、`core/api/*`、`core/audio/*` **严禁**导入 `features/` 或 `shared/`。
- `core/store/*`、`core/router/*` **严禁**导入 `features/` 或任何 ArkUI 组件，仅允许导入非 UI 工具（`shared/layout/WindowUtil`、`shared/utils/FormatUtil`）。
