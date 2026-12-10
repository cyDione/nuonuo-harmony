# API 26 HDS-First 布局、导航壳与视觉主题规范

> 视觉 Token 与色彩数值以 [`design-system/nuonuo-harmony/MASTER.md`](../../../design-system/nuonuo-harmony/MASTER.md) 与 [`tokens.json`](../../../design-system/nuonuo-harmony/tokens.json) 为唯一真相（SSOT）；本文件定义 ArkUI V2 + HDS API 26 的强制实现规则。

---

## 1. 多形态断点与设备优先级

- **P0**：直板手机（`< 600vp`）+ 折叠屏展开态（`>= 600vp`），严格基于 `WindowUtil` 横纵窗口断点与 API 26 **`ContainerReader`** 容器级断点驱动。
- **P1 自然兼容**：阔折叠外屏（`440–599vp`）按断点自然流式排布，不写死外屏硬编码特例。
- **P2 延后**：半折悬停态本期不做重定制。
- **严禁硬判设备**：`display.isFoldable()` 与 `deviceInfo.deviceType` 严禁用于任何 UI 布局分支（`deviceType` 仅允许在 `NuonuoClient` 上报设备元数据）。

---

## 2. 三层 HDS-First 导航骨架（严禁手搓样式替代）

### 第一层：根壳 `HdsNavigation` + 3 栏 `HdsTabs` + `miniBar` 糯糯球

- **未配对冷启动**：独立清透瓷白欢迎页（呼吸糯糯大福 + 衬线欢迎语 + 「扫码配对」主按钮 + 「手动输入地址或密码」+ 底部隐蔽入口「先本地预览界面」）。
- **已配对主壳**：
  - 外层 `HdsNavigation(this.router.stack)`（`NavigationMode.Stack`），使用原生 `titleBar`（`ScrollEffectType.GRADIENT_BLUR` + `systemMaterialEffect: { materialType: ADAPTIVE, materialLevel: ADAPTIVE }` + `bindToScrollable`），右侧承载统一「设置」入口（Lucide `settings`）。
  - 底部导航强制采用原生 **`HdsTabs`**（`barPosition(BarPosition.End)`、`vertical(false)`、`barOverlap(true)`）配合 **`.barFloatingStyle({ barBottomMargin, gradientMask, systemMaterialEffect, miniBar })`**：
    - 页签固定 3 栏：**`聊天` · `动态` · `计划`**（图标采用 Lucide `message-circle` / `book-open` / `circle-check`）。
    - 右侧 **`miniBar`** 承载官方糯糯形象：
      - **平时折叠圆球（`HdsBarStyle.COLLAPSE`）**：单击唤起伴随半模态；长按触发降噪语音直发（上滑取消 + 单点取消按钮防与系统边缘返回手势冲突）。
      - **实时弹性展开（`HdsTabsController.applyMiniBarStyle(HdsBarStyle.EXPAND)`）**：在「长按降噪录音 / TTS 朗读播控 / 高危审批待点头」时原生展开为迷你实时条；`>= 600vp` 展开屏按 HDS 原生策略与 3 栏页签并排双展开。
    - 软键盘弹起、推栈二级页时通过原生 **`HdsTabsController.applyHideAnimation` / `applyShowAnimation`** 平滑隐显。
  - **严禁**：裸 `Tabs(barHeight: 0)` 手搓悬浮底栏、或用空 `Navigation` 套壳骗取沉浸材质作用域。
- **展开态分屏（`>= 600vp`）**：
  - `聊天` 与 `设置` 主从页强制使用 **`HdsSideBar`**（`sideBarContainerType: SideBarContainerType.Embed`, `autoHide: false`）+ 右侧 **`ContainerReader`** 控制舒适阅读行宽与生成式卡片自适应列数。严禁滑出抽屉或汉堡菜单 `≡`。

### 第二层：二级推栈 `HdsNavDestination`

- 全部二级页面（侧聊、两层分级设置及其子页、个性与心境细调、记忆编年史全屏管理、成果 `ArkWeb` 沙箱预览）均使用原生 `HdsNavDestination` 与原生 `titleBar` 返回键，推栈期间底栏自动隐藏。

### 第三层：伴随页（`HdsNavigation`）

- 严格固定 3 栏（`TabSegmentButtonV2`）：**`活动` / `浏览器` / `它是谁`**；无活跃浏览器接管任务时弱化或折叠「浏览器」提示，**严禁将「权限」放入伴随面板**。
- 以 `titleBar.content.menu` 原生关闭键的 40vp 为尺寸基准。左侧糯糯圆圈直径、居中分段外轨高度均为 40vp，三者共用同一条中心线。每个分段宽 40vp，36vp 高的选中底板与轨道上下各留 2vp。根 `Scroll` 与顶栏共用上边缘，`bindToScrollable` 驱动 `GRADIENT_BLUR`，首项在滚动内容内留出顶栏间距。
- **`活动`**：运行中后台 Worker 与工具调用步骤详情（聊天流本身保持零工具噪音）、待批高危队列。
- **`它是谁`（轻览 + 快审）**：顶部人设/心境衬线摘要卡（点开推全屏细调，彻底迁离原 `progress`）、中间置顶「外部待确认记忆」支持就地改字确认/丢弃、底部 `HdsListItemCard` 入口推全屏 4 分类编年史页。

---

## 3. 聊天流、列表与 API 26 原生组件契约

- **聊天消息语法与专属中性灰画布**：主聊与侧聊浅色背景统一采用 `theme.chatCanvas`（纯中性浅灰 `#F0F0F0`，零偏蓝；暗色保持 `#000000` OLED 纯黑，其他页面保持瓷白 `#F6F7FA`）。双向轻量气泡（用户消息右对齐跟随 6 组强调色 `theme.brand` / `theme.onBrand`；糯糯回复与打字脉冲泡 `TypingPulseBubble` 共享独立语义色 `theme.assistantBubble` / `theme.assistantBubbleBorder`，浅色纯白 `#FFFFFF` / 纯中性细边 `#E2E2E2`、夜间 `#2B2B2B` / 边 `#3A3A3D`，保留 0.85vp 细描边与轻阴影，连续回复自动合并头标）；浅色聊天气泡与中性灰画布内全部文字满足 WCAG AA ≥ 4.5:1（助手气泡代码块与表头底面采用纯中性 `#F5F5F5` + `theme.assistantBubbleBorder` `#E2E2E2`、代码语言小字与表头用 `theme.textSecondary` `#555966`；浅色 `#F0F0F0` 画布上的时间戳/系统提示/撤回弱文案使用 `theme.textSecondary` `#555966`；用户气泡浅色品牌底保留 `#24000000` 代码/表头底并将代码语言与表头透明度置 `0.85`、引用与列表圆点置 `0.95`），不改变暗色与非气泡 `ArtifactPreviewPage`；独立审批撕票卡与 `SurfaceCard` 直接平铺不套气泡；过程态仅展示极简打字脉冲与顶部糯糯呼吸，严禁向聊天流倾倒工具日志。
- 展开聊天时，`HdsSideBar` 的左右区域和内容根容器均使用 `theme.chatCanvas`，浅色选中会话使用白色底和中性细边。伴随页在滚动内容与导航下铺设不透明的 `theme.canvas`，仅顶栏随滚动渐透。跟随系统外观时，仅显式深色或浅色事件更改主题，折叠或旋转回调省略颜色时保留当前外观。
- **聊天顶栏居中形象与标准输入区（零重复糯糯形象）**：聊天页（直板与展开右栏）在原生 `HdsNavigation.titleBar` 水平居中放置直径 72.8vp 的 HDS 圆圈，官方糯糯形象采用原始尺寸的 1.3 倍（`67.6×49.4vp`），并将 `SessionStore.getAssistantName()` 可配置名称紧贴其下，轻点经 `MochiNodeBridge` 一镜到底打开伴随面板；直板左上角会话切换钮去除文字仅保留 Lucide `messages_square` 图标与 `切换会话` 无障碍语义；聊天输入区（主聊 `HdsTabs.miniBar` 与侧聊 `ChatComposerBar`）回归标准 Lucide `mic`（空草稿长按录音 / 松手转写发送 / 上滑取消）/`arrow_up`（文本或附件发送）/`square`（生成中停止）图标，录音态与聊天页 TTS/审批条均改用 Lucide 图标，绝不在聊天页重复渲染第二个糯糯形象；「动态」与「计划」Tab 保留原生 `HdsTabs.miniBar` 糯糯伴随球，侧聊顶栏右侧保留伴随面板入口。
- **附件表面**：收发与待发卡片共用 `resolveChatAttachmentBoxStyle`。媒体圆角裁剪挂在内层；单张媒体、文件和音频在外层绘制细边与投影，多张媒体由相册外框统一投影。主聊与侧聊的待发条在横向 `Scroll` 内为两端和上下留出投影空间。
- **文本划词与长列表**：消息正文必须包裹在 API 26 **`SelectionContainer`** 内支持跨节点自由划词复制；聊天流使用 **`LazyColumnLayout`** + `@ReusableV2` 复用池，动态成果库使用 **`LazyVWaterFlowLayout`**（实测 API 26.0.1 Beta1 需同时从 `@kit.ArkUI` 显式导入 `SelectionContainerAttribute` / `LazyColumnLayoutAttribute` / `LazyVWaterFlowLayoutAttribute`）。
- **列表与设置项**：全部列表与设置条目强制使用 **`HdsListItem`**（含 API 26 `HdsListItemStateStylesOptions` 多态样式）与 **`HdsListItemCard`**（其 `TextOptions` 配色通过 `modifier: new TextModifier().fontColor(...)` 指定），严禁手写 `Row + Divider` 伪造列表。
- **弹窗、标签与反馈**：优先原生 **`HdsSnackBar`**、**`PopupV2`**、**`ChipV2` / `ChipGroupV2`**、**`SwipeRefresherV2`** 及 API 26 通用 `.systemMaterial(...)`；通知设置直调 API 26 `notificationManager.openNotificationSettingsWithResult()`。
- **主题下发与生命周期**：根壳 `pages/Index.ets` 使用 API 26 **`WithEnv().env(WritableEnvKey.FONT_SCALE, fontScale)`** 下发局部字体缩放，并配合 ArkUI V2 **`@Provider(NUONUO_THEME_KEY)` / `@Consumer(NUONUO_THEME_KEY)`** 跨文件响应式下发 `NuonuoPalette`（实测 API 26.0.1 Beta1 编译器 `10905382` 要求 `@CustomEnv` 的 key 必须为同文件顶层 `const`，跨文件导入 `CustomEnvKey` 会触发编译报错，故跨文件主题采用 `@Provider`/`@Consumer`，同文件局部环境变量可用 `@CustomEnv`）；根组件对 `@Local session` 使用 `@Monitor('session.palette')` 驱动同步；在切换 Tab 或后台时配合 **`@ComponentActive` / `@ComponentInactive`** 精准暂停/恢复光效与轮询。

---

## 4. 清透瓷白 × Grok OLED 视觉与图标铁律

- **白天（清透瓷白）**：`#FFFFFF → #F6F7FA` 渐透瓷白底面、`#FFFFFF` 纯白浮卡、`#EFF1F5` 次表面、`#E7E9EF` 细线、`#14151A` 墨黑主字、`#C83B4E` 默认绯珊瑚（支持 6 组 WCAG AA ≥ 4.5:1 强调色与 `/v1/settings/client-prefs` 双向同步）。
- **夜间静守（Grok OLED）**：100% 纯黑 `#000000` 底面、`#111214` 炭黑卡片、`#27282D` 细线、`#F4F4F5` 纯白主字与**纯白底栏激活态**（绝不用红光污染底栏）；`hdsEffect` 点光源发光强度减半，`IDLE` 态 0 节点挂载（emitter 仅传 `pointLight({ options })`，严禁传 `sourceType`；receiver 仅传 `illuminatedType: BORDER_CONTENT`）。
- **Lucide 图标与 API 26 SVG 着色**：全站功能图标 100% 使用 [Lucide](https://lucide.dev/) 单文件 SVG（`resources/base/media/ic_lucide_<name>.svg`，由原版 `1.75px` 圆角描边 20× 超采样轮廓化为纯 `fill="#000000" fill-rule="evenodd"` 单路径矢量，严禁保留未轮廓化的 `stroke` + `fill="none"` 闭合图形，因为 ArkUI `Image.fillColor()` 及 HDS 原生标题栏菜单图标仅改 `fill` 不改 `stroke`，会将 `<rect>`/`<circle>` 填成实心块），ArkUI 统一通过 `.supportSvg2(false).fillColor(token)` 动态着色；严禁 `Canvas` 手绘常规 UI 图标或 Emoji 替代图标。
- **等宽数字**：价格、时长、计数、用量统一启用 `fontFeatureSettings: '"tnum" on'`。

---

## 5. API 26 模拟器实测运行时护栏（2026-12 联调沉淀）

- **`LazyColumnLayout` / `LazyVWaterFlowLayout` 严禁嵌套在 `Column` 下**：ArkUI API 26 C++ 引擎会直接 `SIGABRT`（`LazyColumnLayout cannot be used under the Column`）。必须作为 `Scroll` / `List` / `WaterFlow` 的直接子组件；混合页面使用 `Scroll -> LazyColumnLayout -> LazyVWaterFlowLayout`。
- **全屏沉浸下标题栏避让与双色高对比**：启用 `setWindowLayoutFullScreen(true)` 后，`HdsNavigation` 与所有 `HdsNavDestination` 的 `.titleBar` 必须显式配置 `avoidLayoutSafeArea: true`（默认 `false`，否则会叠在状态栏下并导致菜单点击被状态栏吞掉），且通过 `buildHdsTitleBarStyle` 同步设置 `originalStyle` 与 `scrollEffectStyle` 的 `contentStyle` 颜色，防止 `GRADIENT_BLUR` 滚动后默认切白导致白底白字。
- **`HdsTabs` 宽屏 `miniBar` 展开行为**：`>= 600vp` 时系统自动将 `miniBar` 切至 `HdsBarStyle.EXPAND`（忽略 `COLLAPSE` 初值），须监听 `onBarStyleChange` 在展开态渲染紧凑伴随胶囊，`< 600vp` 折叠态保持 56×56 纯大福球。
- **手动暗色同步系统资源**：`SessionStore.recomputeTheme()` 须同步调用 `applicationContext.setColorMode(COLOR_MODE_DARK / LIGHT / NOT_SET)`，使原生 `bindSheet` 标题/关闭钮、`HdsTabs` 材质与系统弹窗同步明暗；`HdsListItem` 在 `ForEach` 中将主题状态纳入 key 以确保手动切主题时卡片对象刷新。
- **收缩气泡**。主聊和侧聊按消息行的实际宽度计算用户气泡（82%）和助手气泡（88%）的上限。扣除气泡内边距和边框后，将 `maxContentWidth` 与 `shrinkWrap: true` 传给 `MarkdownTextView`。引用、列表和代码块用剩余内宽换行，避免内部的 `100%` 按整行宽度计算而裁掉行尾。
- **宽表验收**。当当前字号下各列的文字放不进气泡时，表格在气泡内横向滚动。用 242 vp 消息行、最大字号和八列周计划验证末列可读、首列可滑回，手指从单元格纵滑时聊天仍能滚动。
- **二级页滚动对齐**。二级页 `Scroll` 统一加 `.align(Alignment.Top)`，少量内容从顶部开始显示。
- **禁止跨类静态初始化循环（TDZ）**：`NuonuoTheme` 静态常量构造 `new NuonuoPalette(...)` 时，构造函数严禁回调尚未完成初始化的 `NuonuoTheme.*` 静态方法，应抽为模块顶层纯函数。
- **防双重键盘避让**：`EntryAbility.ets` 在 `loadContent` 回调中显式设置 `uiContext.setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE)`；`ChatPage` / `SideChatPage` 键盘开启时底部留白仅留 `8vp`（绝不重复叠加 `winUtil.keyboardHeightVp`），并监听 `winUtil.isKeyboardOpen` 与消息数自动滚底。

---

## 6. 原生一镜到底与 HDS 交互契约（2026-12 沉淀）

### 6.1 单实例共享元素 1:1 跟手一镜到底（`MochiNodeBridge`）

- **设计决策**：底栏 `HdsTabs.miniBar` 与全屏 `CompanionSheet` 之间的糯糯大福转场，**禁止**使用 `geometryTransition`（依赖 `animateTo` 无法 1:1 跟手拖拽，且跨 `miniBar` 独立 `ComponentContent` 子树无法配对）或双实例叠层伪造（必然出现双身或切换跳变）。统一采用 HarmonyOS 官方 **`NodeController` + `BuilderNode` 跨容器节点迁移**模式（见 `features/shell/MochiNodeBridge.ets`）。
- **核心契约**：
  1. **1:1 控制器隔离**：ArkUI 严格要求 **1 个 `NodeController` 只能绑定 1 个 `NodeContainer`**。`MochiNodeBridge` 维护唯一 `BuilderNode<[MochiNodeState]>` 与 9 个独立 `MochiSlotController`（聊天顶栏直板/展开态 `titleChatFolded` / `titleChatUnfolded`、非聊底栏 `dockOrb` / `dockTask` / `dockIdle` / `dockApproval` / `dockTts`、`flight`、`companion`），确保聊天页与非聊页在任意时刻全屏仅存在 1 个糯糯实景节点。
  2. **先卸后挂防双父节点**：`migrateTo(target: MochiSlotKey)` 必须先对原宿主执行 `setOwned(false)`，再更新 `activeHost` 并对目标宿主执行 `setOwned(true)`。每个槽先布局居中容器，在同一棵共享节点树上完成交接。
  3. **单一进度状态机与飞行层防吞触控**：`NuonuoShell` 以单一 `companionMorphProgress ∈ [0, 1]` 统一驱动底栏上滑 1:1 跟手、单击打开、伴随页下拉 1:1 跟手收回与点击关闭；松手通过 `curves.interpolatingSpring(normVel, 1, stiffness, damping)` 继承手势初速。飞行容器 `#nuonuo_mochi_flight_layer` 保持与共享画布一致的固有尺寸，仅做 GPU `translate` + `scale`，展开卡片透明度按 `p / 0.14` 渐显，避免起手 `p = 0.01` 突现暗色实心盒。**关键红线**：ArkUI `HitTestMode.None` 仅跳过容器自身、不阻止默认 `HitTestMode.Default` 的子 `NodeContainer` 拦截下层兄弟节点触摸——外层与 `NodeContainer(flight)` 均使用 `.hitTestBehavior(HitTestMode.None)`，使下层详情页返回按钮始终可点。空闲时飞行层使用 `Visibility.Hidden` 保留布局，随当前槽位更新位置；打开时先核对实测位置，再交接同一个糯糯节点。

### 6.2 转场坐标与归位

- 读取聊天顶栏、底栏及伴随页的实际形象槽。通过 `FrameNode.convertPosition` 将槽位的两个角转换至对应布局容器的坐标系，再计算中心与等比缩放。测量返回的物理尺寸用 `px2vp` 转换一次。
- 保留底栏自身的水平位移，排除整页在转场中产生的缩放。窗口或侧栏宽度变化后重新测量当前目标槽。交接前后使用同一尺寸的绘制节点，避免归位第一帧短暂缩小、偏移。

### 6.3 标题栏持久化与聊天滚动交互防闪烁

- **标题栏按钮防闪烁**：`HdsNavigation.titleBar.content.stackBuilderComponent` 必须复用单一持久化 `ComponentContent`（`NuonuoTitleBarHost` + `@ObservedV2 TitleBarState`），按钮按压态采用原生 `.stateStyles({ normal, pressed })`，半模态采用双向绑定 `.bindSheet(this.threadSheetOpen!!, ...)`，禁止在 `NuonuoShell` 每次状态更新时重建 `titleBar` 组件树导致左上角 `ThreadCapsule` 点击闪烁或丢失。
- **切会话瞬时定位最新消息**：`ChatPage` / `SideChatPage` 切换会话时，须使用 `scrollTo({ xOffset: 0, yOffset: 999999, animation: false })` 配合短促透明度遮罩渐显，禁止 `animation: true` 从消息顶部滚到底部。
- **浮动操作钮防点击闪烁**：回到底部 `↓` 按钮的进出场 `.transition(...)` 必须挂在外层包装容器，内层 `Button` 仅承载 `.stateStyles({ pressed })` 与自动滚底锁（`scrollingToBottomAuto`），避免点击收起瞬间过渡动画与按压态互相打架。

### 6.4 统一动效令牌、原生 `.clickEffect` 与触觉反馈契约（`NuonuoMotion.ets`）

- **单一动效令牌源**：所有弹簧曲线、方向感知切换、抽屉展开、实时新消息轻入场与减弱动效降级统一经 `shared/theme/NuonuoMotion.ets` 下发；**严禁在退场动效使用 `Curve.EaseIn`**，退场时长固定短于进场（`110ms` vs `200ms`），`reduceMotion = true` 折叠位移与缩放为 `120ms Curve.EaseOut` 纯淡变。
- **原生按压回弹边界**：静态尺寸卡片/按钮/图标统一使用 `NuonuoMotion.clickCard` / `clickButton` / `clickIcon`（API 18+ `.clickEffect()`），**严禁**挂在动态变尺寸容器上，且**严禁**与自定义 `.stateStyles({ pressed: scale })` 重复叠加。
- **高频零 stagger 铁律**：聊天历史消息、切会话、动态/归档/计划/活动/设置列表首屏绝不加逐条 stagger；实时新气泡动效仅对 `local_` / `stream_` / 会话揭幕后新到达单条消息生效。
- **原生持续呼吸与打字脉动**：`MochiMascot` 与 `TypingPulseBubble` 统一采用 `animateTo({ iterations: -1, playMode: PlayMode.Alternate })` + `@ComponentActive` / `@ComponentInactive` 自动挂起，严禁使用 JS `setInterval` 轮询驱动缩放动画；退出活跃态或开启 `reduceMotion` 时须显式 `iterations: 1` 复位。
- **克制触觉预算**：`NuonuoMotion.haptic()`（`@kit.SensorServiceKit` `vibrator` + `isSupportEffectSync` + `usage: 'touch'` + `try/catch`）仅限语音启停/取消、高危审批确认/拒绝、发送消息、扫码成功等高价值确认动作，严禁普通浏览点击震动。

### 6.5 零横跳状态锁宽、`48vp` 热区扩展与码点安全文件名截断（2026-12 UI Notes 沉淀）

- **状态按钮与胶囊零横跳（`Stack` 同格锁宽）**：
  - 动态换字按钮（如 `探测 / 探测中`、`连接 / 连接中… / 重试连接`、`换一批 / 生成中…`、`记一条 / 收起`）必须采用 `Button() { Stack({ alignContent: Alignment.Center }) { ... } }` 同格叠放全部状态 `Text`，非当前态使用 `.visibility(Visibility.Hidden)`（严禁条件卸载或手写脆弱像素 `minWidth`），确保大字号缩放与点击切换瞬间相邻输入框/按钮 `0vp` 横跳。
  - 筛选/分类胶囊选中与未选态统一固定 `.border({ width: 0.85 })`（严禁 `1.2 ↔ 0.85` 边框宽跳变），并在同格叠放隐藏 `FontWeight.Medium` 基准 `Text`，消除字重切换推挤邻项。
- **紧凑控件 `48×48vp` 热区与大字号防裁切**：
  - 视觉高度 `32–38vp` 的紧凑按钮/圆钮使用 `.responseRegion({ x, y, width, height })` 将触控命中盒扩展至 `>= 48×48vp`（相邻控件保留 `space >= 8vp` 防止热区重叠），纯图标控件必声明 `.accessibilityText(...)`。
  - 含文本按钮与单行输入框统一使用 `.constraintSize({ minHeight })` + `padding` 替代硬编码 `.height(...)`，保障 `fontScale = 1.28` 下自动撑高零切字。
- **Unicode 码点安全中部截断（`FormatUtil.middleTruncate`）**：
  - 附件芯片、文件卡与成果回退文件名统一调用 `FormatUtil.middleTruncate(raw, maxChars)`（内部基于 `Array.from(raw)` 按码点切分，零孤立代理对，同时保留首段主体与末尾 `.ext` / 版本号）。
