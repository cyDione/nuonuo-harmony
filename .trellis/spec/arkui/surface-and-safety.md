# `arkui/` 生成式卡片与高危审批隔离规范

核心实现：`shared/surface/SurfaceEvaluator.ets`、`shared/surface/SurfaceCard.ets`、`shared/components/PaymentTicketCard.ets`。

## 1. 物理安全隔离红线（不可妥协）

1. **高危审批（`/v1/approvals`）永远不走 `SurfaceCard`**：
   - 所有需主人批准的高危操作固定由硬编码 `PaymentTicketCard` 渲染：
     - 竖排打孔撕票卡 `NotchedTicketSurface`（左右 `5vp` 内凹半圆切口、`[3,3]` `#DFE2EC` 撕裂虚线、`#0F766E` 青瓷趋势折线）
     - 横排打孔存根卡 `HorizontalTearSurface`（`329×188vp`，右侧 `121vp` 操作存根，上下 `5vp` 切口）
   - 入口分布在 `ChatConversationView.ets`、`HoverDeckView.ets` 以及 `CompanionSheetContent.ets`（活动页签直操按钮）。
2. **`meta.card.type === 'mac_permission'` 物理隔离**：
   - 严禁交给生成式 `SurfaceCard` 渲染。
   - **现状提醒**：`Models.ets` 的 `MessageLegacyCardMeta` 已预留 `type?: string`，但 `ChatConversationView.ets` 目前尚未新增 `mac_permission` 的专属渲染分支；后续接入时必须归入硬编码安全卡片而非 `SurfaceCard`。
   - 同时，当前实时审批流 `ChatConversationView.ets` 中 `runtimeApprovals()` 传给 `PaymentTicketCard` 的 `horizontalCompact` 为 `false`（外屏横排存根卡目前用于未认证 `5A` 展示），修改外屏审批样式时注意核对该参数。

## 2. 零 `eval` 表达式求值器（`SurfaceEvaluator.ets`）

- **原型污染防护**：`normalizeBindPath()`、`getSurfaceValue()`、`setSurfaceValue()` 强制校验每段满足 `/^[a-zA-Z0-9_-]{1,40}$/`，并硬拒绝 `UNSAFE_KEYS`（`'__proto__'`, `'constructor'`, `'prototype'`）。
- **4 个确定性纯函数（`evaluateSurfaceExpr` / `evaluateSurfaceText`）**：
  1. `count(x)`
  2. `sum(x)` 及 3 参过滤求和 `sum(items, selected, field)`
  3. `daysBetween(a, b)`
  4. `currency(num, symbol = '¥')`（含千分位格式化）
- 支持 `${expr}` 与 `@{path}` 文本插值，以及 `formatSurfaceCardTitle()`、`formatSurfaceTimelineSlot()`、`summarizeSurfaceForList()`。

## 3. 原生零依赖目录渲染（`SurfaceCard.ets`）

- 零第三方库、零原始 CSS 注入，内置递归深度上限（`depth <= 4`）与 `visited` 防环，原生 ArkUI 渲染全部 **14 种目录组件**：
  `Card`、`Column`、`Row`、`Divider`、`Text`、`KeyValue`、`Timeline`、`PlaceItem`（通过 `UIAbilityContext.startAbility` 拉起外部地图/链接）、`ChoiceGroup`（零套框 `0.65vp` 分割线 `list` 与折行 `chips`）、`ToggleRow`（原生 `Toggle`）、`SliderField`（原生 `Slider`）、`DateTimeField`（原生 `CalendarPickerDialog` / `showTimePickerDialog`）、`TextField`（`TextInput` / `TextArea`）、`ActionBar`。
- **一次性冻结与 `409` 静默同步**：
  - 点击动作提交 `NuonuoClient.submitSurfaceAction(surfaceId, actionId, snapshotValues)`（`POST /v1/surfaces/:surfaceId/action`）。
  - 成功后立即冻结为只读快照，并通过 `onSubmitted` 同步更新 `ChatStore.applySubmittedSurface` 与 `CompanionStore.applySubmittedSurface`。
  - 若服务端返回 HTTP `409`（已被其他终端提交），清空报错并触发 `onConflictRefresh()` 拉取最新消息静默对齐。
- **消息流去重**：`ChatConversationView.shouldRenderSurfaceAt(msg, index)` 确保同一 `surfaceId` 仅在消息流最新出现位置渲染一次。
- **当前待补齐接入点**：`CompanionSheetContent.ets` 目前尚未调用 `summarizeSurfaceForList()` 或在工单详情中嵌入 `SurfaceCard`，后续扩展伴随面板卡片摘要时优先复用 `SurfaceEvaluator.summarizeSurfaceForList`。
