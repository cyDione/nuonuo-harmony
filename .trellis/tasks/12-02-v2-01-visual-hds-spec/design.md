# 子任务 1 技术设计：SSOT 规范体系与 Figma MCP 对接

## 1. 单一真相（SSOT）边界设计

避免 `design-system/`、`.trellis/spec/`、`AGENTS.md` 出现多头打架：

| 文件层级 | 职责边界 | 引用关系 |
| :--- | :--- | :--- |
| `design-system/nuonuo-harmony/tokens.json` | 机器可读色彩/字阶/间距/圆角/动效 Token（Light + Dark） | 供 ArkTS `NuonuoTheme.ets` 与 Figma MCP 变量同步消费 |
| `design-system/nuonuo-harmony/MASTER.md` | 人类与 AI 可读的视觉设计语言、对比度表与 HDS 映射 | 被 `.trellis/spec/arkui/layout-and-theme.md` 引用 |
| `design-system/nuonuo-harmony/preview.html` | 脱离设备即可评审的可交互高保真原型 | 仅视觉评审，不打包进 HAP |
| `.trellis/spec/arkui/*.md` | 代码级执行护栏（ArkTS 严格类型、HDS-First 组件强制映射、目录分层、编译与检查项） | Phase 2 每次开发由 `trellis-before-dev` / `trellis-check` 自动注入 |
| `AGENTS.md` | 仓库最高入口约束（安全红线、协议红线、HDS-First 原则与单向依赖） | 所有 AI 助手入口强制加载 |

## 2. HDS-First 强制映射契约（写入 `.trellis/spec/arkui/layout-and-theme.md`）

- 导航容器：`HdsNavigation` + `HdsNavDestination` + 原生 `titleBar`（`ScrollEffectType.GRADIENT_BLUR` + `systemMaterialEffect: ADAPTIVE`）
- 底栏 + 糯糯球：`HdsTabs` + `.barFloatingStyle({ barBottomMargin, gradientMask, systemMaterialEffect, miniBar })`
- 展开分屏与局部响应：`HdsSideBar(Embed)` + API 26 `ContainerReader`
- 列表与设置项：`HdsListItem`（含 API 26 `HdsListItemStateStylesOptions`）+ `HdsListItemCard`
- 轻提示/标签/浮层：`HdsSnackBar`、`ChipV2` / `ChipGroupV2`、`PopupV2`、`SwipeRefresherV2`、通用 `.systemMaterial(...)`
- 图标与文本：**全站功能图标统一采用 [Lucide](https://lucide.dev/)**（单文件 `ic_lucide_<name>.svg`，`24×24`、`stroke-width="1.75"`、`stroke="#000000"`，ArkUI 中使用 `supportSvg2(false)` + `.fillColor(token)` 动态着色；严禁 `Canvas` 手绘 UI 图标或按明暗拆多份 SVG）；品牌形象使用 Figma 官方 Mochi 矢量；跨节点划词使用 `SelectionContainer`
- 性能与生命周期：`LazyColumnLayout` / `LazyVWaterFlowLayout`、`@ReusableV2`、`WithEnv` / `@CustomEnv`、`@ComponentActive` / `@ComponentInactive`

## 3. 回滚策略

本子任务只变更文档与 `design-system/` 静态资产，不修改业务代码；若视觉方向需大改，只需更新 `tokens.json` / `MASTER.md` / `preview.html` 并重做一次评审即可回退，零代码返工成本。
