# `arkui/` 目录结构（v2 API 26 HDS-First）

## 源码布局（`entry/src/main/ets/`）

严格遵循单向依赖：`features/*` → `core/store` → `core/api` & `core/audio` → `core/auth`。

| 分组 | 目录 / 文件 | 核心职责 |
| :--- | :--- | :--- |
| **入口能力** | `entryability/EntryAbility.ets` | 生命周期、深链 `nuonuo://pair`、窗口断点初始化、前后台重连通知 |
| **入口页** | `pages/Index.ets` | 唯一页面入口，通过 `WithEnv` 注入主题并挂载 `NuonuoShell` |
| **认证与多服** | `core/auth/` (`AssetVault.ets`, `PairUriParser.ets`, `ServerRegistry.ets`) | `@kit.AssetStoreKit` 硬件加密 `refreshToken`、扫码 URI 解析、多服配置持久化 |
| **网络与协议** | `core/api/` (`Models.ets`, `SseParser.ets`, `NuonuoClient.ets`, `ActivityTimeline.ets`) | Protocol 2.0 强类型模型（零演示类型）、跨 chunk UTF-8 SSE 解析、全局单飞刷新、`resource-ticket`、幂等发消息、`/v1/transcribe`、活动步骤视图映射 |
| **语音与播报** | `core/audio/` (`VoiceRecorder.ets`, `TtsPlayer.ets`) | API 26 `AudioCapturer` 降噪录音直发、`@kit.MediaKit` TTS 朗读播报 |
| **路由与状态** | `core/router/AppRouter.ets`, `core/store/` (`SessionStore`, `ChatStore`, `ApprovalStore`, `CompanionStore`, `StoreHub`) | 纯真数据驱动的 V2 响应式状态层 + 默认关闭的 `localPreviewMode` 开关 |
| **主题与布局** | `shared/theme/` (`NuonuoTheme.ets`, `HdsThemeHelper.ets`, `NuonuoMotion.ets`), `shared/layout/WindowUtil.ets`, `shared/utils/FormatUtil.ets` | 1:1 映射 `design-system/nuonuo-harmony/tokens.json`（瓷白/OLED + 6 色）、HDS 标题栏样式辅助、统一 API 26 弹簧/触觉动效令牌、横纵断点与安全区工具、格式化工具 |
| **生成式卡片** | `shared/surface/` (`SurfaceEvaluator.ets`, `SurfaceFixtures.ets`), `shared/components/SurfaceCard.ets` | 零 `eval` 求值器、14 原生 ArkUI 组件（适配 `ContainerReader`）、单测与离线预览夹具 |
| **共享组件** | `shared/components/` | `LucideIcon.ets`（统一 `supportSvg2(false)` + `.fillColor`）、`MochiMascot.ets`（官方四态大福矢量 + `hdsEffect` + 原生 `PlayMode.Alternate` 呼吸）、`TypingPulseBubble.ets`（3 点原生波浪脉动打字泡）、`LiveIndeterminateBar.ets`（隔离状态刷新的 120fps 原生 GPU 不确定进度条与呼吸状态点）、`ActivityLivePrimitives.ets`（语义动态 Lucide 图标 `LiveSemanticIcon` 与单行纵向翻牌工具槽 `VerticalToolReel`）、`PaymentTicketCard.ets`（物理隔离审批撕票卡）、`MarkdownTextView.ets`（含 `SelectionContainer` 与表格渲染） |
| **冷启动与根壳** | `features/welcome/` (`WelcomeView.ets`, `ConnectServerView.ets`), `features/shell/` (`NuonuoShell.ets`, `NuonuoDockViews.ets`, `MochiNodeBridge.ets`) | 独立清透瓷白欢迎页与连接配对页；`HdsNavigation` + 3 栏 `HdsTabs(miniBar)` + `HdsSideBar(Embed)` 根壳、持久 `ComponentContent` 标题栏与 `NodeController` 单实例糯糯一镜到底桥接 |
| **对话域** | `features/chat/` (`ChatPage.ets`, `SideChatPage.ets`, `ChatBubbleRow.ets`, `ChatComposerBar.ets`, `ThreadQuickSheet.ets`, `AttachmentPickerHelper.ets`) | 双向轻量气泡主聊/侧聊流、瞬时滚底与浮动回到底部按钮、展开态会话侧栏、会话速切半模态、附件挑选 |
| **伴随域** | `features/companion/` (`CompanionSheet.ets`, `ActivityDetailViews.ets`, `MoodDetailPage.ets`, `MemoriesPage.ets`) | 固定 3 栏伴随页（`活动` / `浏览器` / `它是谁` 轻览+就地快审）、三层活动详情视图、全屏个性心境与记忆编年史页 |
| **动态与计划** | `features/feed/` (`FeedPage.ets`, `ArtifactPreviewPage.ets`), `features/progress/ProgressPage.ets` | 动态流 + `LazyVWaterFlowLayout` 成果归档与 `ArkWeb` 预览；长期目标 + 点子 |
| **两层分级设置** | `features/settings/` (`SettingsHubPage.ets`, `SettingsDetailPages.ets`) | 一级高频 `HdsListItemCard` + 折叠「服务端高级配置」+ 本地预览开关及各设置子页 |

## 资源目录约束

- `AppScope/resources/base/profile/configuration.json` 启用系统字体缩放（`fontSizeScale: "followSystem"`, `fontSizeMaxScale: "1.75"`）。
- `entry/src/main/resources/base/media/` 仅存放单文件 Lucide SVG（`ic_lucide_<name>.svg`）与官方 Mochi 矢量（`mochi_*.svg`）；**严禁按浅/深色复制多份重复图标，严禁 Emoji 替代结构图标**。
