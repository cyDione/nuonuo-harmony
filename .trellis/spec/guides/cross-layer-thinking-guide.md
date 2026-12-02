# Nuonuo Harmony 跨层思维指南

> 本仓库是 Nuonuo（糯糯）的原生鸿蒙客户端（HarmonyOS NEXT / API 12+ / `targetSdkVersion: 26.0.0` / ArkUI V2 Stage Model），只消费服务端公开 `/v1/*` Protocol 2.0，绝不假设服务端源码存在本地。

---

## 1. 模块分层与依赖方向

```text
features/* (页面、外壳、设置、伴随面板)
   ↓
shared/*   (WindowUtil 断点、NuonuoTheme、NuonuoImmersive、SurfaceCard、通用组件)
   ↓
core/store & core/router (StoreHub、Session/Chat/Approval/Companion Store、AppRouter)
   ↓
core/api & core/audio    (NuonuoClient、SseParser、Models、TtsPlayer)
   ↓
core/auth                (AssetVault、ServerRegistry、PairUriParser)
```

**已验证的边界事实**：
- `core/auth/*`、`core/api/*`、`core/audio/*` 严格零 UI / `shared` / `features` 依赖。
- `core/store/*` 与 `core/router/*` 绝不依赖 `features/` 或 UI struct，仅允许引用非 UI 基础设施（`shared/layout/WindowUtil`、`shared/utils/FormatUtil`）。
- `shared/surface/*` 与 `shared/components/*` 绝不依赖 `features/`；部分有状态公共组件（`SurfaceCard`、`HdsMochiLightOrb`、`MarkdownTextView`、`PageHeaders`）经 `StoreHub.get()` 读取状态，纯视觉原语仅依赖 `Models` 与 `NuonuoTheme`。
- `features/*` 统一通过 `StoreHub.get()` / `AppRouter.get()` / `WindowUtil.get()` 获取数据与动作，**严禁在页面层直连 HTTP 或读取 `AssetVault`**。

---

## 2. Protocol 2.0 → Store → ArkUI V2 数据流

```text
GET /v1/events (NuonuoClient.requestInStream)
  → SseParser (UTF-8 流式解码 + pendingCarryCr 帧切分)
  → StoreHub.handleSseEvent() (未知事件静默忽略)
  → ChatStore / ApprovalStore / CompanionStore / SessionStore (@ObservedV2 @Trace)
  → ObservableMessage.text (24ms delta 合并) / 不可变数组替换
  → @ComponentV2 细粒度局部刷新
```

跨层新增接口或 SSE 事件检查：
- [ ] 在 `entry/src/main/ets/core/api/Models.ets` 定义显式接口与响应信封（禁用隐式对象字面量与 `any`/`unknown`）。
- [ ] 在 `NuonuoClient.ets` 封装请求并经 `authorizedJson` / `authorizedBinary` 统一处理 401 单飞刷新（若使用 `PATCH`，走内置的 `PUT`+`customMethod: 'PATCH'` → `POST`+`X-HTTP-Method-Override: PATCH` 降级通道）。
- [ ] 若为可选服务端能力，通过 `SessionStore.hasFeature()`（来自 `GET /v1/hello`）与 `hasScope()` / `isAdmin()` 做能力与 RBAC 降级，禁止硬编码版本号。
- [ ] 考虑前后台切换与断线重连：`StoreHub.catchUpOnForeground()` 在回到前台或 SSE 重连后补拉 `?after=<lastId>`、工单/审批与动态。

---

## 3. 生成式卡片与高危审批的物理隔离边界

- 生成式卡片（`NuonuoSurface`，A2UI v1.0）：`Models.ets` → `SurfaceEvaluator.ets`（纯函数求值、防原型污染）→ `SurfaceCard.ets`（14 种原生 ArkUI 组件、一次性提交冻结、`409` 静默回拉）→ `ChatStore.applySubmittedSurface` & `CompanionStore.applySubmittedSurface`。
- **物理隔离红线**：高危审批（`/v1/approvals`）永远走 `ApprovalStore` → `PaymentTicketCard`（含竖排 `NotchedTicketSurface` 与横排 `HorizontalTearSurface`）；`meta.card.type === 'mac_permission'` 同样不得路由进 `SurfaceCard`（注：当前 `ChatConversationView.ets` 尚未单独实现 `mac_permission` 卡片分支，后续补齐时必须归入硬编码卡片而非 `SurfaceCard`）。

---

## 4. 多形态断点与三层沉浸壳联动边界

- `EntryAbility.onWindowStageCreate` 初始化全屏、`FOLLOW_DESKTOP` 方向与 `WindowUtil`。
- `WindowUtil`（`@ObservedV2`）统一向 `NuonuoShell`、`ChatConversationView`、`SettingsHubView`、`HoverDeckView` 暴露横纵断点（`<440`、`440..599`、`>=600`、`>=800`）、键盘高度/动画曲线（API 20+ `keyboardWillShow`）以及悬停态折痕几何（`isHalfFoldedHover`）。
- 悬浮底栏与 `56×56` Mochi 必须挂在 `HdsNavigation` 外层的 `Stack` 并包裹于 `HdsImmersiveStripScope`，防止 `NavBar` 裁剪阴影或触发 `Material inactive: out of scope`。
