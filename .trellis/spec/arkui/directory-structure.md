# `arkui/` 目录结构

## 源码布局（`entry/src/main/ets/`）

| 分组 | 目录 / 文件 | 核心职责 |
| --- | --- | --- |
| **入口页** | `pages/Index.ets` | 唯一页面入口（`main_pages.json`），挂载 `NuonuoShell` |
| **布局与主题** | `shared/layout/` (`WindowUtil.ets`, `GripPostureService.ets`) | 横纵断点、避让区、API 20+ 键盘动画同步、半折悬停折痕几何、握姿传感服务（当前默认关闭） |
| | `shared/theme/NuonuoTheme.ets` | 浅色 / OLED 纯黑暗色令牌、6 套强调色、`TABULAR_NUMS`、`cardRimBorder` |
| | `shared/motion/NuonuoMotion.ets` | 动效弹簧与时序参数 |
| | `shared/utils/FormatUtil.ets` | 时间、文件大小、数值格式化工具 |
| **生成式卡片** | `shared/surface/` (`SurfaceEvaluator.ets`, `SurfaceCard.ets`, `SurfaceFixtures.ets`) | 零 `eval` 表达式求值器、14 种原生 ArkUI 目录组件、测试/展示夹具 |
| **共享组件** | `shared/components/` (15 文件) | `NuonuoImmersive.ets`（材质+点光源+`HdsImmersiveStripScope`）、`PlaneBackground.ets`（渐变+点阵）、`PageHeaders.ets`、`HdsMochiLightOrb.ets`、`MochiMiniBar.ets`、`AnimatedDockTabIcon.ets`、`AnimatedSymbolButton.ets`、`HdsSegmentedControl.ets`、`PaymentTicketCard.ets`（高危审批撕票卡）、`MarkdownTextView.ets`、`SymbolIcon.ets`、`ToneDotPad.ets`、`WatchmakerQuietScaleBar.ets`、`ItineraryTimelineCard.ets`、`SubscriptionCleanupCard.ets` |
| **顶层外壳** | `features/shell/` (`NuonuoShell.ets`, `HoverDeckView.ets`) | 三层根容器（`HdsNavigation` + `Tabs` + 独立悬浮液态玻璃底栏/Mochi + `HdsSideBar`）、半折悬停桌面态 |
| **对话** | `features/chat/` (`ChatConversationView.ets`, `ChatHubView.ets`, `ThreadQuickSheet.ets`) | 主聊/侧聊消息流、乐观输入栏、分屏会话侧栏、直板/外屏 `会话速切` 半模态 |
| **伴随面板** | `features/companion/CompanionSheetContent.ets` | 固定 3 页签（`活动` / `浏览器` / `它是谁`）伴随内容 |
| **动态与计划** | `features/feed/FeedView.ets`, `features/progress/` (`ProgressView.ets`, `MoodDetailView.ets`) | 动态流、长期目标与点子画布、心境与 2D 语调垫详情 |
| **设置体系** | `features/settings/` (13 文件) | `SettingsHubView.ets`（宽屏 `HdsSideBar` 主从 / 窄屏推栈）、`ConnectServerView.ets`（ScanKit 扫码/配对/密码）、`ArtifactLibraryView.ets`（含 `ArkWeb` `ArtifactPreviewView`）、`AppearanceInteractionView.ets`、`DevicesSessionsView.ets`、`MemoriesView.ets`、`ModelRoutingView.ets`、`NotificationsQuietView.ets`、`PermissionsSafetyView.ets`（薄包装转 `SourcesRoutinesView`）、`ProactiveSettingsView.ets`、`ProvidersUsageView.ets`、`SkillsPluginsView.ets`、`SourcesRoutinesView.ets` |

## 资源目录约束

- `AppScope/resources/base/profile/configuration.json` 启用系统字体缩放（`fontSizeScale: "followSystem"`, `fontSizeMaxScale: "1.75"`），UI 排版须容忍大字号不截断关键按钮。
- `entry/src/main/resources/base/media/` 存放全部矢量 SVG/PNG 图标（含 `ic_*` 与 `v25_set_*` 浅色/暗色/OLED 变体），**严禁使用 Emoji 替代界面图标**。
