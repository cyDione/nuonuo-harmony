# `arkui/` 多形态断点、导航壳与沉浸材质规范

> 本文档同时记录**不可突破的架构护栏**与**当前代码演进到 Figma v25/v26 的真实落地现状**。

## 1. 窗口横纵断点驱动（`shared/layout/WindowUtil.ets`）

- 在 `EntryAbility.onWindowStageCreate` 初始化全屏（`setWindowLayoutFullScreen(true)`）与 `FOLLOW_DESKTOP` 方向，监听 `windowSizeChange`、`avoidAreaChange`、API 20+ `keyboardWillShow`/`keyboardWillHide`（提取原生 `WindowAnimationConfig` 实现输入栏 1:1 跟随软键盘动画）与 `display.on('foldStatusChange')`。
- **断点语义**（优先调用 `uiContext.getWindowWidthBreakpoint()` / `getWindowHeightBreakpoint()`，vp 兜底）：
  - 直板机：`widthVp < 440`
  - 外屏阔竖屏（Pura X Max `459×672vp`）：`isOuterWide`（`440 <= widthVp < 600`）
  - 紧凑半模态阈值：`isCompactSheet`（`< 600vp`）
  - 展开分栏阈值：`isSplitLayout` / `isSplitChat`（`>= 600vp && !isHalfFoldedHover`）
  - 宽幅双栏画布：`isWideEditorial`（`(WIDTH_LG || widthVp >= 800) && !isHalfFoldedHover`）
- **折叠与设备 API 严控**：
  - `display.isFoldable()`、`display.getFoldStatus()`、`display.getCurrentFoldCreaseRegion()` **仅允许**在 `WindowUtil.refreshFoldHoverState()` 中调用，用于检测横向折痕半折悬停态（`isHalfFoldedHover`、`creaseTopVp`、`creaseHeightVp`）。
  - `deviceInfo.deviceType` **仅允许**在 `NuonuoClient.buildDevicePayload()` 上报设备类型元数据，**严禁用于 UI 布局分支**。
  - 注：`GripPostureService.ets`（`@kit.MultimodalAwarenessKit` 握姿传感）已完整实现，但当前 `WindowUtil.onForeground()` 刻意关闭启动（默认 `DockHandMode.AUTO_CENTER` 居中对称）。

## 2. 三层留白叙事外壳（`features/shell/NuonuoShell.ets` — 当前 v25/v26 实现）

1. **第一层（根容器与悬浮底栏）**：
   - 外层 `HdsNavigation(this.router.stack)`（`NavigationMode.Stack`）承载 4 页签 `Tabs`（`barHeight: 0`）。当前根页签名称为 **`聊天` · `动态` · `计划` · `设置`**（`DOCK_TAB_ENTRIES`）。
   - 悬浮 4 栏液态玻璃胶囊（`FloatingTabBarLayer`，`56vp` 高、`r=28`，严禁内嵌实心套框）与 `56×56vp` 正圆 Mochi 球（`HdsMochiLightOrb`）挂载在 `HdsNavigation` **外部**的根 `Stack` 中，防止被 `NavBar` 裁剪阴影。
   - **Mochi 球位置（v26 现状）**：
     - 在主聊页（`聊天`）：`56×56vp` Mochi 球居中锚定于聊天顶栏（`ChatHeaderMochiLayer`，侧聊为顶栏旁 `32×32vp`），4 栏胶囊位于底部居中（窄屏）或对齐 `296vp` 左侧栏底部（展开态）。
     - 在 `动态` / `计划` / `设置` 页签：`[4 栏胶囊] [10vp] [56×56 Mochi]` 居中并列悬浮于底部（`DockSideMochiLayer`）。
     - 推栈子页（`stackDepth > 0`）、半折悬停、窄屏侧聊与软键盘弹起时自动隐藏底栏与 Mochi。
   - **展开态分屏方式**：`NuonuoShell.AdaptiveChatLayout` 与 `SettingsHubView` 均采用 **`@kit.UIDesignKit` `HdsSideBar`（`sideBarContainerType: SideBarContainerType.Embed`, `sideBarWidth: 296`, `autoHide: false`）** 实现固定嵌入式双栏主从视图；**严禁使用抽屉滑出式 `SideBarContainer`、汉堡菜单 `≡` 或三分栏垂直图标轨**。窄屏 Tab 0 直接显示当前活跃对话流，左上角 `会话 · N` 唤起 `ThreadQuickSheet`。
   - **半折悬停态（`HoverDeckView.ets`）**：`win.isHalfFoldedHover` 为真时替换根 `Tabs`，上屏为云电脑视口 + 手账预览，中间留出物理折痕避让区（`40vp`），下屏为左撕票审批卡 + 右快捷输入（注：`@kit.PenKit` 手写板暂未接入）。
2. **第二层（二级推栈 `HdsNavDestination`）**：
   - 全部 17 个二级页由 `NuonuoShell.RouteDestination` 渲染并使用 `SecondaryPageHeader`（圆形 `<` 返回键置于 `HdsImmersiveStripScope`）。
3. **第三层（糯糯伴随面板 `CompanionSheetContent.ets`）**：
   - 内部严格固定为 **`['活动', '浏览器', '它是谁']` 3 个页签**，**严禁把「权限」放入伴随面板**（权限入口归设置页 `PermissionsSafetyView` / `SourcesRoutinesView`）。
   - `< 600vp` 使用原生 `.bindSheet(..., { preferType: SheetType.BOTTOM, radius: 28, systemMaterial: NuonuoImmersive.sheetMaterial(...) })`；`>= 600vp` 使用 `WideAnchoredCompanionOverlay`（最大 `404×540vp`）锚定于 Mochi 球旁。

## 3. 主题、OLED 纯黑静守与材质稀缺（`NuonuoTheme.ets`, `NuonuoImmersive.ets`）

- **当前 v25 视觉令牌**：
  - **浅色 `Plane 0`**（`PlaneBackground.ets`）：对角渐变 `#F8F6F5 → #F5F7FA` + 径向遮罩 `22vp` 点阵（`AtmosphericDotGrid`, `maxAlpha: 0.035`）；白瓷卡 `#FFFFFF`，分割线 `#EEF0F5`，主墨色 `#14151B`，绯红强调 `#E11D48`（支持 `berry`/`ink`/`mint`/`sea`/`grape`/`slate` 6 色与服务端 `/v1/settings/client-prefs` 双向同步）。
  - **OLED 夜间静守**：**100% 纯黑 `#000000` 底面与侧栏** + `#14161D` 炭黑卡片（注：`dark/element/color.json` 仍保留 `#141416`，运行时组件统一走 `NuonuoTheme` 的 `DARK_PALETTE`）+ `cardRimBorder` 顶边微高光描边。
  - **等宽数字**：价格、时长、计数、模型用量与 ID 统一附加 `NuonuoTheme.TABULAR_NUMS`（`'"tnum" on'`）。
- **材质稀缺与作用域护栏**：
  - `@kit.ArkUI` `uiMaterial.ImmersiveMaterial`（`ULTRA_THIN`/`THIN`）仅限悬浮底栏/Mochi、顶栏胶囊/输入栏、半模态/弹出菜单 3 类悬浮层；**所有使用沉浸材质的悬浮条必须包在 `HdsImmersiveStripScope` 内**，否则会触发 `Material inactive: out of scope` 运行时告警。
  - 滚动边界渐变模糊统一用 `NuonuoEdgeBlur`（`.linearGradientBlur`）；内容卡片保持纯实底白瓷/炭黑，列表项采用零套框内缩细分割线（`0.5–0.65vp`），严禁灰框套白框、严禁彩虹糖果色图标底块、严禁 Emoji 图标。
  - `@kit.UIDesignKit` `hdsEffect` 空间点光源仅在 `WORKING`/`THINKING`/`ALERT`/回复突发态挂载，**`IDLE` 态 0 节点挂载**（`bloom: 0`）。
