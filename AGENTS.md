# AGENTS.md — Nuonuo Harmony 开发与架构护栏

本文件是 AI 编程助手与协作者进入 `nuonuo-harmony` 仓库的入口约束；视觉单一真相见 [`design-system/nuonuo-harmony/MASTER.md`](design-system/nuonuo-harmony/MASTER.md)，协议与模块细节见 [`docs/protocol-and-architecture.md`](docs/protocol-and-architecture.md)。

## 1. 仓库定位与基线边界

- 本仓库是 **[Nuonuo（糯糯）](https://github.com/cyDione/nuonuo)** 的**原生鸿蒙客户端**（HarmonyOS NEXT **API 26.0.0** / ArkTS / ArkUI V2 Stage Model，`compatibleSdkVersion = targetSdkVersion = 26.0.0`）。
- **只消费公开协议**：严禁假设服务端源码存在于本仓库，所有数据与能力严格经由统一 `/v1/*` Protocol 2.0（响应头 `x-nuonuo-protocol: 2.0`）获取。
- **能力协商优先**：涉及服务端可选或后续新增能力时，必须检查 `GET /v1/hello` 返回的 `features` 列表并做优雅降级，禁止硬编码判断服务端版本号来开关功能。
- **零默认演示污染**：主路径 100% 驱动于真实 `/v1/*` 接口数据与未配对独立欢迎页；仅允许在设置深处保留默认关闭的「本地视觉预览模式」开关。

## 2. 不可突破的安全与认证红线

1. **Token 生命周期与存储隔离**：
   - `accessToken`（`nna_…`，15 分钟短效）**仅驻留内存**，绝不落盘、绝不写入明文 Preferences、绝不打印到 `hilog`。
   - `refreshToken`（`nnr_…`，30 天单次轮换）**必须使用鸿蒙系统安全存储**（`@kit.AssetStoreKit` / `@kit.UniversalKeystoreKit` HUKS 加密后存盘），禁止明文写入普通 Preferences 或沙箱文本文件。
2. **严格单飞刷新（Single-Flight Refresh）**：
   - 服务端启用了 Refresh Token 重放检测，同一旧 `refreshToken` 被并发发送两次会**立即吊销整条会话家族**。
   - 网络层必须维护全局串行/单飞刷新 Promise（复用同一次 `POST /v1/auth/refresh`），拿到新令牌对后**先原子持久化新 `refreshToken`**，再放行等待中的请求。
3. **严禁 URL 携带长期令牌**：
   - 受保护的文件下载、图片加载或 `ArkWeb` 产物预览，禁止将 `accessToken` / `refreshToken` 拼进 URL Query；必须请求 `POST /v1/auth/resource-ticket` 获取 30 秒单路径临时票据。
4. **高危审批物理安全隔离**：
   - 涉及花钱、对外发消息、不可逆删改的高危审批撕票卡（`/v1/approvals` 与 `mac_permission`）必须由硬编码原生组件 `PaymentTicketCard` 渲染，严禁经由通用 `Nuonuo Surface v1` 生成式卡片渲染。
5. **严禁提交签名与密钥资产**：
   - 禁止提交 `*.p12`、`*.cer`、`*.p7b`、`*.csr`、`local.properties` 或包含明文签名口令的 `build-profile.json5`（`signingConfigs` 保持 `[]`）；本地自动/手动签名配置需与提交配置分离。

## 3. HarmonyOS API 26 + HDS-First 视觉与交互红线

编写或修改任何 ArkUI / HDS 代码前，须先查阅本地 `harmonyos` 官方文档核验精确 API 26 签名，严禁凭记忆编造，并强制遵守：

1. **系统交互基建 100% 强制使用原生 HDS（`@kit.UIDesignKit`）与 ArkUI 26**：
   - 根导航与标题栏：强制 `HdsNavigation` + `HdsNavDestination` 原生 `titleBar`（`ScrollEffectType.GRADIENT_BLUR` + `systemMaterialEffect: ADAPTIVE` + `bindToScrollable`），禁止手搓 `SecondaryPageHeader`。
   - 3 栏底栏与糯糯伴随球：强制 **`HdsTabs` + `.barFloatingStyle({ barBottomMargin, gradientMask, systemMaterialEffect, miniBar })`**（`聊天 · 动态 · 计划` 3 栏，`设置` 移至顶栏统一入口；`miniBar` 承载官方糯糯大福，配合 `HdsTabsController.applyMiniBarStyle` 在录音 / TTS / 待审批时原生弹性展开，`applyHideAnimation`/`applyShowAnimation` 处理键盘与推栈隐显）。**严禁**裸 `Tabs(barHeight: 0)` 手搓底栏或空 `Navigation` 材质套壳。
   - 展开态分屏与局部响应：强制 `HdsSideBar`（`SideBarContainerType.Embed`）+ API 26 `ContainerReader`，严禁抽屉式汉堡菜单或用 `deviceType` / `isFoldable()` 硬编码布局分支。
   - 列表、浮层、标签与阅读：强制 `HdsListItem`（含多态样式）/`HdsListItemCard`、`HdsSnackBar`、`TabSegmentButtonV2` / `CapsuleSegmentButtonV2`、`ChipV2` / `ChipGroupV2`、`PopupV2`、`SwipeRefresherV2`、通用 `.systemMaterial(...)`、`SelectionContainer`、`LazyColumnLayout` / `LazyVWaterFlowLayout` + `@ReusableV2`、`WithEnv` / `@CustomEnv`、`@ComponentActive` / `@ComponentInactive`。
2. **美学与资产统一**：
   - 视觉遵循 [`design-system/nuonuo-harmony/MASTER.md`](design-system/nuonuo-harmony/MASTER.md)（清透瓷白 `#FFFFFF → #F6F7FA` + 夜间 Grok OLED `#000000` 纯黑静守 + 6 组 WCAG AA ≥ 4.5:1 服务端同步强调色；夜间底栏激活态强制纯白 `#F4F4F5`）。
   - **全站功能图标 100% 采用 [Lucide](https://lucide.dev/)**（`ic_lucide_<name>.svg`，`stroke="#000000"`、`stroke-width="1.75"`，ArkUI 保持 `supportSvg2(false)` + `.fillColor(token)` 单文件动态着色）；仅糯糯 AI 形象本体使用 Figma 官方大福矢量（`design-system/nuonuo-harmony/assets/mochi-*.svg`）。严禁 `Canvas` 手绘常规 UI 图标或 Emoji 替代图标。
   - 伴随半模态严格固定 3 栏（`活动` / `浏览器` / `它是谁`），严禁将「权限」放入伴随面板；「个性与心境」归位至「它是谁」。

## 4. ArkTS 与网络层约束

- **遵守 ArkTS 严格类型规范**：禁用 `any` / `unknown` 隐式推断、禁用动态增删对象属性、明确定义接口/类模型，仅使用 ArkUI V2 状态装饰器（`@ComponentV2`/`@Local`/`@Param`/`@Event`/`@ObservedV2`/`@Trace`），禁止混用 V1 装饰器。
- **SSE 实时流规范**：
  - 使用 `@kit.NetworkKit` 的 `http.createHttp().requestInStream()` 订阅 `GET /v1/events`（带 `Authorization: Bearer <accessToken>` 与 `Accept: text/event-stream`）。
  - 正确处理跨 TCP chunk 截断的 UTF-8 多字节字符（中文）与 `\r\n` / `\n\n` 事件分隔。
  - **静默忽略未知事件类型**：保障前向兼容，切勿因服务端新增 SSE 事件导致解析抛错断流。
  - 进入后台（`onBackground`）妥善挂起连接；回到前台（`onForeground`）立即重连并按 `GET /v1/conversations/:id/messages?after=<lastId>` 增量拉取漏掉的消息，同时刷新 `/v1/approvals`。
- **发送消息幂等**：调用 `POST /v1/conversations/:id/messages` 必须携带稳定的 `clientId`（UUID），弱网重试复用同一 `clientId` 避免重复发消息。
- **原生降噪语音**：长按糯糯 `miniBar` 与输入框语音键使用 API 26 `AudioCapturer.setNoiseReductionMode()` 录音并调用 `POST /v1/transcribe`。

## 5. 模块分层方向

在 `entry/src/main/ets/` 中严格单向依赖：

```text
features/* (UI 页面与视图状态：welcome / shell / chat / companion / feed / progress / settings)
   ↓
core/store (会话、消息、审批、伴随、多服纯净状态管理)
   ↓
core/api   (NuonuoClient、SSE 解析、单飞刷新、Protocol 2.0 强类型模型)
core/audio (AudioCapturer 降噪录音、TtsPlayer 语音播报)
   ↓
core/auth  (Asset Store / HUKS 凭据库、配对 URI 解析、多服配置库)
```

禁止 UI 页面直接拼接 `/v1/*` URL 或直接读取底层凭据存储。

## 6. 提交前检查

- 确认未包含签名证书、明文 Token、本机局域网真实凭据或 `local.properties`。
- 确认零手搓替代 HDS 组件、零 `Canvas` 常规 UI 图标、零默认演示数据污染。
- 确保 `hvigorw assembleHap`（及 `entry/src/ohosTest/` 单元测试）通过后再提交。

<!-- TRELLIS:START -->
# Trellis Instructions

These instructions are for AI assistants working in this project.

This project is managed by Trellis. The working knowledge you need lives under `.trellis/`:

- `.trellis/workflow.md` — development phases, when to create tasks, skill routing
- `.trellis/spec/` — package- and layer-scoped coding guidelines (read before writing code in a given layer)
- `.trellis/workspace/` — per-developer journals and session traces
- `.trellis/tasks/` — active and archived tasks (PRDs, research, jsonl context)

If a Trellis command is available on your platform (e.g. `/trellis:finish-work`, `/trellis:continue`), prefer it over manual steps. Not every platform exposes every command.

If you're using Codex or another agent-capable tool, additional project-scoped helpers may live in:
- `.agents/skills/` — reusable Trellis skills
- `.codex/agents/` — optional custom subagents

Managed by Trellis. Edits outside this block are preserved; edits inside may be overwritten by a future `trellis update`.

<!-- TRELLIS:END -->
