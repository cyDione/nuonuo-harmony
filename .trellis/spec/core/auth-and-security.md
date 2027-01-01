# `core/` 认证与安全红线

核心实现：`AssetVault.ets`、`ServerRegistry.ets`、`PairUriParser.ets`、`NuonuoClient.ets`、`SessionStore.ets`。

## 1. Token 生命周期与硬件存储隔离（不可突破）

1. **`accessToken`（`nna_*`，15 分钟）严格仅驻留内存**：
   - 保存在 `NuonuoClient` 私有字段 `accessToken` 与 `accessExpiresAt` 中，绝不写入 `Preferences`、文件或 `hilog`。
   - `hasSessionToken()` 要求剩余有效期至少 `60s`；SSE 运行期间通过 `scheduleProactiveRefresh()` 在过期前 `180s`（最小等待 `30s`）主动触发单飞刷新。
2. **`refreshToken`（`nnr_*`，30 天单次轮换）严格使用 `@kit.AssetStoreKit`**：
   - `AssetVault.ets` 独家使用 `@kit.AssetStoreKit`（当前代码未使用 HUKS），按 `nuonuo_refresh_${serverId}` 别名隔离多服凭据。
   - **原子更新策略（`saveRefreshToken`）**：优先原地 `asset.update(query, updates)`（瞬态错误绝不删除原有合法密钥）；仅在 `24000002`（未找到）或属性不匹配时 `asset.add`（`ACCESSIBILITY: DEVICE_FIRST_UNLOCKED`, `CONFLICT_RESOLUTION: OVERWRITE`）；仅在 `24000003`（不可变属性冲突）时先删后加，其余瞬态错误延时 `120ms` 重试一次。
   - **区分“不存在”与“瞬态 IPC 故障”（`readRefreshTokenOutcome`）**：返回 `'ok' | 'not_found' | 'transient_error'` 并对非 `24000002` 错误延时 `180ms` 重试一次；`SessionStore` 遇 `transient_error` 保留登录态并退避重试，**绝不误清用户会话**。
3. **非敏感偏好隔离（`ServerRegistry.ets`）**：
   - `@kit.ArkData` `preferences`（`nuonuo_server_registry`）**只存** `ServerProfile[]`、`active_server_id` 与串行写盘（`uiSaveChain`）的 `LocalUiPrefs`，严禁存任何 Token 或密码。

## 2. 严格单飞刷新（Single-Flight Refresh）

- `NuonuoClient.refreshSingleFlight()` 用 `refreshInFlight: Promise<string> | null` 合并所有并发刷新来源（`authorizedJson`、`authorizedBinary`、`uploadFile`、`openSseConnection`、主动定时器）。
- `SessionStore.trySilentRestore()` 同样用 `restoreInFlight` 防止启动与回前台并发恢复。
- **先落盘、后放行（硬性顺序）**：收到新令牌对后，**必须先 `await AssetVault.saveRefreshToken(this.serverId, bundle.refreshToken)`，成功后再 `recordTokenBundle(bundle)` 并向等待队列返回新 `accessToken`**（`exchangePairingCode` 与 `loginWithPassword` 遵循完全相同顺序）。
- 收到 `401` / `403` 时清空内存令牌、删除 Asset Store 密钥并触发 `onAuthLostCb()`。

## 3. 配对、扫码与临时资源票据

- **配对 URI 与深链**：`module.json5` 注册 `nuonuo://pair`（`ohos.want.action.viewData`）；`EntryAbility.onCreate`/`onNewWant` 解析后写入 `SessionStore.handleIncomingPairUri`，经 `PairUriParser` 校验 `http://`/`https://`、剥离尾部 `/v1` 与格式化 `XXXX-XXXX`。
- **扫码接入**：`ConnectServerView.launchQrScanner()` 调用 `@kit.ScanKit` `scanBarcode.startScanForResult`，取消（`1000500002`）或不可用时优雅回退手动输入。
- **受保护资源严禁拼长期令牌**：
  - `ArkWeb` 产物预览（`CompanionStore.requestArtifactPreviewUrl`，`maxUses = 6`）与浏览器截图（`CompanionSheetContent.refreshBrowserScreenshot`，`maxUses = 4`）统一调用 `NuonuoClient.createResourceTicket()`（`POST /v1/auth/resource-ticket`），仅拼接 30 秒单路径 `?ticket=nnrt_...`。

## 4. `hilog` 脱敏与签名资产红线

- **安全凭据输入卡（`credentials.v1`）**：`CredentialProtocol` / `CredentialStore` / `CredentialRequestCard` 只消费脱敏元数据；`secret` 仅作为提交方法的瞬时参数进入 `POST /v1/credential-requests/:id/submit` 请求体，**绝不存入 Store 字段、Preferences、文件或 `hilog`**，错误文本需用 `scrubSecretFromText` 去除可能回显的 secret。仅当 `hello.features` 含 `credentials.v1` 且设备具备 `admin` scope 时才允许提交；旧服务端缺少字段或未知状态时按非 pending 只读降级。卡片必须为硬编码独立组件，禁止进入 `SurfaceCard` / Markdown。
- 全仓 `@kit.PerformanceAnalysisKit` 日志统一使用 `DOMAIN = 0x0000` + 模块 `TAG`，**严禁打印 `accessToken`、`refreshToken`、密码、配对码、请求/响应体或用户消息正文**（只允许打印错误码、计数、布尔值、非敏感 `hostLabel` 与窗口几何）。
- `build-profile.json5` 保持 `"signingConfigs": []`；`.gitignore` 屏蔽 `*.p12`/`*.cer`/`*.p7b`/`*.csr`/`*.jks`/`*.keystore`/`signing/`/`local.properties`/`.env*`，提交前必须核验。
