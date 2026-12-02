# 视觉与 API 26 HDS-First 调研记录

## 1. `/ui-ux-pro-max` 检索验证与诚实回退说明

执行了 `ui-ux-pro-max` 本地检索脚本（`scripts/search.py`）覆盖 `--design-system`、`--domain color`、`--domain typography`、`--domain style`、`--domain ux`、`--domain web` 及 `references/pro-rules.md`：

1. **已验证采纳的检索结论**：
   - **风格基线（`style`）**：`Minimalism & Swiss Style`（Light + Dark 双模式支持，低渲染开销，强制 `contrast-text-4.5`、`visible-focus`、`reduced-motion`）。
   - **字体混排（`typography`）**：`News Editorial`（`Newsreader` 衬线标题 + 干净无衬线正文）→ 映射至鸿蒙端：**正文全站 HarmonyOS Sans，页面大标题/早晚简报/回忆编年史卡片轻点缀衬线体**；数字统一启用等宽数字（`"tnum" on`）。
   - **暖纸与低饱和玫瑰色参考（`color`）**：参考 `warm paper terracotta` 暖灰底（`#F8F2F0`/`#F2E6E2`）与 `rose/coral` 深色高对比主色（`#BE185D`），结合本项目的 **Dot 温润纸感 + 糯糯暖珊瑚辨识度 + Grok OLED 纯黑** 定制双模式色板。
   - **移动端交互与无障碍（`ux` / `web` / `pro-rules.md`）**：
     - 触控热区最低 `48vp`，相邻交互控件间距 `≥ 8vp`。
     - 白天与夜间模式**独立校验**正文对比度 `≥ 4.5:1`、非文本图标/边界 `≥ 3:1`。
     - **手势冲突规避（关键发现）**：鸿蒙系统侧滑返回占据屏幕左右边缘水平手势，因此长按糯糯球录音取消交互应以**上滑取消**为主，并同步提供单点「取消」按钮满足 WCAG 2.5.7 非拖拽替代要求。
     - **图标规范（Lucide 统一）**：全站功能图标 **100% 采用 [Lucide](https://lucide.dev/)**（统一 `24×24`、`stroke-width="1.75"`、`stroke-linecap="round"`、`stroke-linejoin="round"`，严禁 Emoji 充当结构图标，严禁 `Canvas` 手绘常规 UI 图标）；按压态只变色/透明度不改尺寸防布局抖动。
     - **HarmonyOS API 26 SVG 着色核验**（出处：`https://developer.huawei.com/consumer/cn/doc/harmonyos-references/ts-basic-components-image`）：API 21+ 开启 `supportSvg2(true)` 时，对 `fill="none"` 的描边 SVG 调用 `.fillColor()` 会失效；因此入库 `resources/base/media/ic_lucide_<name>.svg` 时将 `currentColor` 规范为 `#000000` 并保持 `supportSvg2(false)` + `.fillColor(token)` 动态单文件着色。
2. **明确标注的回退（Fallback）项**：
   - `--design-system` 默认库中无直接对应「Dot × Muse × Grok + HarmonyOS HDS」的现成条目（首次检索落到了通用 SaaS 紫青色 `#7C3AED`/`#0891B2`，重试落到了通用灰青色）。遵循 `ui-ux-pro-max` 规则，**未持久化未验证的默认输出**，而是基于上述已验证原则手工收敛为定制 Token（见同目录 `tokens.json` / `tokens.css` / `preview.html`），包含基础明暗色板 + **6 组映射到服务端 `/v1/settings/client-prefs` 的 Dot 温润强调色（`berry / ink / mint / sea / grape / slate`）**，并用脚本对全部 **58 组前景色/背景色对**（22 组基础明暗对 + 36 组 6 色强调对）完成 WCAG AA ≥ 4.5:1 数学校验（全部通过）。

## 2. HarmonyOS API 26 官方文档核验（出处引用）

- **26.0.0 OS 新增特性**：`https://developer.huawei.com/consumer/cn/doc/harmonyos-releases/os-new-feature-2600`
  - ArkUI 通用 `.systemMaterial(...)`、`uiMaterial.getGlobalMaterialLevel()` / `isImmersiveMaterialSupported()`
  - V2 组件：`ChipV2`、`ChipGroupV2`、`PopupV2`、`SwipeRefresherV2`、`CounterV2`
  - 内容与布局：`SelectionContainer`、`ContainerReader`、`LazyColumnLayout`、`LazyVWaterFlowLayout`、`@ReusableV2` 全局复用池、`WithEnv`/`@CustomEnv`、`@ComponentActive`/`@ComponentInactive`
  - 媒体与通知：`AudioCapturer.setNoiseReductionMode()`、`notificationManager.openNotificationSettingsWithResult()`
  - UI Design Kit（HDS）：`HdsListItem` 多态样式、`HdsListItemCard` 单选框样式、`HdsSnackBar` 自定义图标/文案/关闭按钮、`HdsNavigation` 标题顶/底自定义区、`HdsColorPicker`
- **HDS 沉浸光感指南**：`https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ui-design-hds-component-material`
- **HdsTabs 悬浮页签与迷你栏指南**：`https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ui-design-hds-tabs-bar-floating`
  - 约束：`barPosition(BarPosition.End)` + `vertical(false)` + `barOverlap(true)` + `.barFloatingStyle({ barWidth, barBottomMargin, gradientMask, systemMaterialEffect, miniBar })`。

## 3. 官方糯糯 AI 形象与本地 Figma MCP 协同工作流

已通过本地 `figma-console` Desktop Bridge 读取文件 `super-assistant 界面重设计`（`fileKey: tjm9ZFHME0euKNX2GLnF3Z`），正式锁定糯糯 AI 形象资产与光效规范：
- **官方矢量形象**：复用 Figma 组件集 `Mochi / MiniBar 56x56 (Immersive)`（节点 `463:4668`，四态：`state=idle` / `state=working` / `state=waiting` / `state=dark`），圆润扁平大福轮廓配合高辨识度灵动双目（`idle` 双圆点 + 绿点在线、`working`/`recording` 眨眼短线、`waiting` 抬头望向右上琥珀点 `#F59E0B`、`dark` OLED 纯黑玻璃底）；肤色随当前激活的 6 组 Dot 温润强调色 Token 动态着色（默认暖珊瑚 `#C2414E` / 夜间 `#E8757E`）。
- **原生 HDS 空间光效规范**：继承 Figma `Spec A · HdsMochiLightOrb`（节点 `485:11761`）校验参数——`ImmersiveStyle.ULTRA_THIN` 超透材质、降噪点击光效（深色 `#18FFFFFF` / 浅色 `#20FFFFFF`）、`IDLE` 态 0 节点点光源挂载、`WORKING`/`ALERT` 态点光源发射器仅传 `pointLight({ options })`（不传 `sourceType`）、邻近输入框接收器传 `illuminatedType: BORDER_CONTENT`、OLED 纯黑下发光强度自动减半防刺眼。

与本地 Figma MCP 协同闭环：
1. **新建独立页，严禁破坏现有 `v25` 页面**：在 `super-assistant 界面重设计` 中新建独立页面 `v26 · Dot × Muse × Grok · API 26 HDS`。
2. **Token 同步**：通过 `figma-console` 的 `figma_setup_design_tokens` / `figma_import_tokens` 将 `tokens.json` 导入为双模式 Variable Collection（`Light · Dot` + `Dark · Grok OLED`）及 6 组强调色集合。
3. **画板留档**：加载 `figma-use` + `figma-generate-design` 技能，直接实例化官方 `Mochi / MiniBar 56x56` 形象并生成核心 5 屏（欢迎页、聊天直板与折叠展开态、动态/归档、计划、两层分级设置 + 伴随半模态）截图核验留档。
4. **单一真相（SSOT）**：最终确认的 Token 与官方 Mochi SVG 资产写入 `design-system/nuonuo-harmony/`，并在 `.trellis/spec/arkui/layout-and-theme.md` 中声明为唯一基准，ArkTS `NuonuoTheme.ets` 与统一 Lucide SVG 图标集（`ic_lucide_*.svg`）严格 1:1 映射。
