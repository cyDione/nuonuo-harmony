# `arkui/` 生成式卡片与高危审批隔离规范

核心实现：`shared/surface/SurfaceEvaluator.ets`、`shared/surface/SurfaceCard.ets`、`shared/components/PaymentTicketCard.ets`。

## 1. 物理安全隔离红线（不可妥协）

1. **高危审批（`/v1/approvals`）永远不走 `SurfaceCard`**：
   - 所有需主人批准的高危操作固定由硬编码原生组件 `PaymentTicketCard` 渲染（使用 `NuonuoTheme` 瓷白 / Grok OLED 令牌与虚线撕口分隔）：
     - 严格对齐服务端 2/3 档决策语义：可撤销操作提供「同意这一次 / 这件事里都同意 / 不同意」三档，不可撤销的花钱/外发/删改仅提供「同意这一次 / 不同意」两档。
     - 大白话标明后果与金额，按钮触控高度 `≥ 48vp`、间距 `≥ 8vp`，**全部一键直点**不加额外摩擦。
     - 入口分布在 `ChatConversationView.ets`（平铺不套气泡）与 `CompanionSheetContent.ets`（`活动` 页签直操）。
2. **`meta.card.type === 'mac_permission'` 物理隔离**：
   - 严禁交给生成式 `SurfaceCard` 渲染，必须归入硬编码安全审批卡片分支。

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
- **宽屏自适应与消息流去重**：`SurfaceCard` 内建 API 26 `ContainerReader` 响应容器宽度（展开屏自动双列排布键值信息，直板屏单列），并与聊天流气泡平级渲染（禁止气泡套卡片）；同一 `surfaceId` 仅在消息流最新出现位置渲染一次。
- **伴随面板摘要复用**：伴随面板及列表摘要统一复用 `SurfaceEvaluator.summarizeSurfaceForList()`。
