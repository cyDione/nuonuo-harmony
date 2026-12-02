# Nuonuo Harmony 代码复用指南

> 新建组件、材质容器、网络调用或状态逻辑前，优先查阅以下全仓共享基础设施，避免在 60+ `.ets` 文件间重复造轮子或产生视觉漂移。

---

## 已有共享基础设施索引

| 能力领域 | 标准实现位置 | 说明与用法 |
| --- | --- | --- |
| 单例 Store 聚合入口 | `entry/src/main/ets/core/store/StoreHub.ets` (`StoreHub.get()`) | 统一暴露 `.session`、`.chat`、`.approval`、`.companion`、`.client` |
| 响应式窗口与断点 | `entry/src/main/ets/shared/layout/WindowUtil.ets` (`WindowUtil.get()`) | 横纵断点、`isOuterWide`/`isCompactSheet`/`isSplitLayout`/`isWideEditorial`/`isHalfFoldedHover`、避让区与键盘动画参数 |
| 导航栈路由 | `entry/src/main/ets/core/router/AppRouter.ets` (`AppRouter.get()`, `SecondaryRoutes`) | 统一管理 17 个二级推栈路由，不在页面手写字符串路由名 |
| 视觉令牌与 OLED 暗色 | `entry/src/main/ets/shared/theme/NuonuoTheme.ets` | 1:1 映射 `design-system/nuonuo-harmony/tokens.json`（清透瓷白 / OLED 纯黑 + 6 套强调色、`TABULAR_NUMS`），配合 API 26 `WithEnv` / `@CustomEnv` 下发 |
| 沉浸材质与点光源 | API 26 原生 `.systemMaterial(...)` + `HdsNavigation` / `HdsTabs` 原生 `systemMaterialEffect` + `hdsEffect` | **强制使用原生 HDS / API 26 通用材质属性**，严禁手写空 `Navigation` 套壳骗取材质作用域 |
| 动效曲线令牌 | `entry/src/main/ets/shared/motion/NuonuoMotion.ets` | 统一弹簧与时序参数；底栏隐显与 `miniBar` 展开优先调用 `HdsTabsController` 原生动效 |
| 通用格式化 | `entry/src/main/ets/shared/utils/FormatUtil.ets` | 时间、字节数、数字等格式化工具 |
| 图标、形象与富文本 | `LucideIcon.ets`、`MochiMascot.ets`、`MarkdownTextView.ets` | 全站 100% 单文件 Lucide SVG（`supportSvg2(false)` + `.fillColor(token)`）、官方糯糯四态大福矢量、含 `SelectionContainer` 的 Markdown 渲染 |
| 流式消息细粒度节点 | `entry/src/main/ets/core/store/ChatStore.ets` (`ObservableMessage`) | `@ObservedV2` 单消息节点，配合 24ms delta 合并与 `LazyColumnLayout` + `@ReusableV2` 防整表重绘 |
| Surface 纯表达式求值 | `entry/src/main/ets/shared/surface/SurfaceEvaluator.ets` | `normalizeBindPath`、`getSurfaceValue`/`setSurfaceValue`、`evaluateSurfaceExpr`/`Text`、`formatSurfaceCardTitle` |
| 高危审批撕票卡 | `entry/src/main/ets/shared/components/PaymentTicketCard.ets` | 硬编码物理安全隔离撕票卡（2/3 档语义一键直点），严禁走 `SurfaceCard` |

---

## 复用原则与常见误区

1. **禁止在页面中自造 HTTP 请求或拼 URL**：全部接口走 `NuonuoClient.ets`；需要图片/产物/浏览器截图预览 URL 时一律经 `NuonuoClient.createResourceTicket()`（或 `CompanionStore.requestArtifactPreviewUrl()`）。
2. **强制 HDS-First（禁止手搓样式）**：导航用 `HdsNavigation`/`HdsNavDestination`、3 栏底栏与糯糯球用 `HdsTabs` + `barFloatingStyle(miniBar)`、列表用 `HdsListItem`/`HdsListItemCard`、浮层用 API 26 通用 `.systemMaterial(...)`。
3. **禁止在业务组件里散落硬编码色值**：统一通过 `WithEnv` / `NuonuoTheme` 取值，保证清透瓷白、纯黑 OLED 与 6 组强调色一致联动。
4. **禁止把非 UI 业务状态塞进页面 `@Local`**：跨页共享或需要 SSE 驱动的状态一律归入 `SessionStore` / `ChatStore` / `ApprovalStore` / `CompanionStore`。
