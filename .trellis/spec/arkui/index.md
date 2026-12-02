# `arkui/` 开发规范（ArkTS 类型、多形态布局、沉浸材质与生成式卡片）

> 鸿蒙原生 UI 层（`entry/src/main/ets/shared/`、`features/`、`pages/`），基于 HarmonyOS NEXT ArkUI V2 + HDS（`@kit.UIDesignKit`）。

---

## 开发前检查清单（Pre-Development Checklist）

修改 `pages/`、`shared/` 或 `features/` 前必读：
1. [目录结构](./directory-structure.md) — `shared/` 公共组件与 `features/` 五大功能域职责
2. [ArkTS 严格类型规范](./arkts-type-safety.md) — 零 `any`/`unknown`、显式接口防 `arkts-no-untyped-obj-literals`、不可变更新与 `strictMode`
3. [多形态断点、导航壳与沉浸材质规范](./layout-and-theme.md) — `WindowUtil` 横纵断点、`HdsSideBar`（`Embed`）、三层导航壳（v25/v26 现状）、OLED 纯黑 `#000000`/`#14161D`、`HdsImmersiveStripScope`、零套框与零 Emoji
4. [生成式卡片与高危审批隔离规范](./surface-and-safety.md) — `SurfaceCard` 14 组件、`SurfaceEvaluator` 4 纯函数与防原型污染、一次性冻结与 `409` 同步、`PaymentTicketCard` 物理隔离
5. [质量、构建与测试规范](./quality-and-testing.md) — `hvigorw assembleHap`、`@ohos/hypium` 单测、v25 展示数据边界与提交前检查
6. 共享指南：[跨层思维指南](../guides/cross-layer-thinking-guide.md)、[代码复用指南](../guides/code-reuse-thinking-guide.md)
