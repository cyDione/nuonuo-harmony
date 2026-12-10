# `arkui/` 开发规范（API 26 HDS-First、ArkTS V2、清透瓷白 × OLED 与生成式卡片）

> 鸿蒙原生 UI 层（`entry/src/main/ets/shared/`、`features/`、`pages/`），基线对齐 **HarmonyOS NEXT API 26.0.0**（`compatibleSdkVersion = targetSdkVersion = 26.0.0`），基于 ArkUI V2 + HDS（`@kit.UIDesignKit`）。  
> **单一视觉真相（SSOT）**：[`design-system/nuonuo-harmony/MASTER.md`](../../../design-system/nuonuo-harmony/MASTER.md) 与 [`tokens.json`](../../../design-system/nuonuo-harmony/tokens.json)。

---

## 开发前检查清单（Pre-Development Checklist）

修改 `pages/`、`shared/` 或 `features/` 前必读：
1. [目录结构](./directory-structure.md) — `shared/` 公共层与 `features/` 七大功能域职责及单文件 Lucide SVG 规范
2. [ArkTS 严格类型规范](./arkts-type-safety.md) — 零 `any`/`unknown`、零 V1 装饰器、显式接口防 `arkts-no-untyped-obj-literals`
3. [API 26 HDS-First 布局与主题规范](./layout-and-theme.md) — `HdsNavigation`/`HdsTabs(miniBar)`/`HdsSideBar`/`HdsListItemCard` 强制映射、清透瓷白 `#FFFFFF → #F6F7FA` & Grok OLED `#000000`、Lucide SVG `supportSvg2(false)` 着色规则、官方糯糯矢量与 `hdsEffect`
4. [生成式卡片与高危审批隔离规范](./surface-and-safety.md) — `SurfaceCard` 14 组件（适配 `ContainerReader`）、`SurfaceEvaluator` 无 `eval` 防原型污染、`PaymentTicketCard` 物理隔离与 2/3 档一键直点
5. [可检查 UI 工程与交互规范（UI Notes 落地版）](../../../design-system/nuonuo-harmony/UI-SPEC.md) — 基础规范与去 AI 味底线、17 类 HDS 组件选型矩阵、12 条 API 26 细节打磨与 `ui-review` 三轮验收清单
6. [质量、构建与测试规范](./quality-and-testing.md) — API 26 `hvigorw assembleHap`、`@ohos/hypium` 单测、纯真数据与可选预览开关边界、HDS-First 与 `ui-ux-pro-max` 交付终检
7. 共享指南：[跨层思维指南](../guides/cross-layer-thinking-guide.md)、[代码复用指南](../guides/code-reuse-thinking-guide.md)
8. **API 签名核验**：调用任何 `@kit.UIDesignKit` / `@kit.ArkUI` / `@kit.AudioKit` API 26 接口前，必先查询本地 `harmonyos` 官方文档确认精确签名，禁止凭记忆猜测。

---

## 质量终检门禁（Quality Check）

提交任何 UI 改动前必须全部勾选：
- [ ] **HDS-First 零手搓**：无裸 `Tabs` 手搓底栏、无空 `Navigation` 材质套壳、无手写 `Row+Divider` 替代 `HdsListItem`/`HdsListItemCard`、无手搓 `SecondaryPageHeader`
- [ ] **图标与形象合规**：功能图标 100% 为单文件 Lucide SVG（`ic_lucide_*.svg` + `supportSvg2(false)` + `.fillColor(token)`），零 `Canvas` 常规图标、零 Emoji 结构图标；糯糯形象使用官方矢量
- [ ] **视觉与无障碍**：明暗模式独立满足 WCAG AA ≥ 4.5:1、夜间底栏激活态为纯白 `#F4F4F5`、触控热区 ≥ 48vp 且相邻间距 ≥ 8vp、支持系统字体缩放与减弱动效
- [ ] **构建通过**：`hvigorw assembleHap` 零错误且相关单测通过
