# Nuonuo Harmony 代码复用指南

> 新建组件、材质容器、网络调用或状态逻辑前，优先查阅以下全仓共享基础设施，避免在 60+ `.ets` 文件间重复造轮子或产生视觉漂移。

---

## 已有共享基础设施索引

| 能力领域 | 标准实现位置 | 说明与用法 |
| --- | --- | --- |
| 单例 Store 聚合入口 | `entry/src/main/ets/core/store/StoreHub.ets` (`StoreHub.get()`) | 统一暴露 `.session`、`.chat`、`.approval`、`.companion`、`.client` |
| 响应式窗口与断点 | `entry/src/main/ets/shared/layout/WindowUtil.ets` (`WindowUtil.get()`) | 横纵断点、`isOuterWide`/`isCompactSheet`/`isSplitLayout`/`isWideEditorial`/`isHalfFoldedHover`、避让区与键盘动画参数 |
| 导航栈路由 | `entry/src/main/ets/core/router/AppRouter.ets` (`AppRouter.get()`, `SecondaryRoutes`) | 统一管理 17 个二级推栈路由，不在页面手写字符串路由名 |
| 视觉令牌与 OLED 暗色 | `entry/src/main/ets/shared/theme/NuonuoTheme.ets` | 浅色/OLED 纯黑调色板、6 套强调色、`TABULAR_NUMS = '"tnum" on'`、顶边高光描边 `cardRimBorder` |
| 沉浸材质与点光源 | `entry/src/main/ets/shared/components/NuonuoImmersive.ets` | `NuonuoImmersive`（`ULTRA_THIN`/`THIN`）、`HdsImmersiveStripScope`、`NuonuoEdgeBlur`、`hdsEffect` 点光源 |
| 动效曲线令牌 | `entry/src/main/ets/shared/motion/NuonuoMotion.ets` | 统一弹簧与时序参数 |
| 通用格式化 | `entry/src/main/ets/shared/utils/FormatUtil.ets` | 时间、字节数、数字等格式化工具 |
| 页面底布与顶栏 | `PlaneBackground.ets`、`PageHeaders.ets` | 统一 Plane 0 渐变+22vp 点阵与二级页 `SecondaryPageHeader` |
| 图标与富文本 | `SymbolIcon.ets`、`MarkdownTextView.ets`、`HdsSegmentedControl.ets` | 统一 `sys.symbol.*` / SVG 矢量图标（严禁 Emoji）、Markdown 渲染、分段控件 |
| 流式消息细粒度节点 | `entry/src/main/ets/core/store/ChatStore.ets` (`ObservableMessage`) | `@ObservedV2` 单消息节点，配合 24ms delta 合并防整表重绘 |
| Surface 纯表达式求值 | `entry/src/main/ets/shared/surface/SurfaceEvaluator.ets` | `normalizeBindPath`、`getSurfaceValue`/`setSurfaceValue`、`evaluateSurfaceExpr`/`Text`、`formatSurfaceCardTitle` |
| 高危审批撕票卡 | `entry/src/main/ets/shared/components/PaymentTicketCard.ets` | `NotchedTicketSurface`（竖排）与 `HorizontalTearSurface`（横排），所有高危审批复用 |

---

## 复用原则与常见误区

1. **禁止在页面中自造 HTTP 请求或拼 URL**：全部接口走 `NuonuoClient.ets`；需要图片/产物/浏览器截图预览 URL 时一律经 `NuonuoClient.createResourceTicket()`（或 `CompanionStore.requestArtifactPreviewUrl()`）。
2. **禁止裸用 `ImmersiveMaterial` 不套 `HdsImmersiveStripScope`**：鸿蒙 HDS 材质若不在有效作用域内会在运行时打印 `Material inactive: out of scope` 并退化失效。
3. **禁止在业务组件里散落硬编码色值**：优先从 `NuonuoTheme`（及动态强调色）取值，保证浅色、纯黑 OLED 暗色与 6 套强调色一致联动。
4. **禁止把非 UI 业务状态塞进页面 `@Local`**：跨页共享或需要 SSE 驱动的状态一律归入 `SessionStore` / `ChatStore` / `ApprovalStore` / `CompanionStore`。
