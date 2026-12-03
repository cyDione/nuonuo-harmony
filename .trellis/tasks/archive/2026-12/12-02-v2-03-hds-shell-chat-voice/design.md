# 子任务 3 技术设计：API 26 HDS 三栏悬浮壳、主聊/侧聊、糯糯球语音直发与审批/卡片系统

## 1. 架构与导航分层（100% API 26 HDS-First）

严格遵循 [`design-system/nuonuo-harmony/MASTER.md`](../../../design-system/nuonuo-harmony/MASTER.md) 与已核验的 HarmonyOS API 26.0.1 SDK 契约：

1. **入口切换（`pages/Index.ets`）**：
   - 保持根级 `WithEnv().env(WritableEnvKey.FONT_SCALE, this.session.palette.fontScale)` + V2 `@Provider(NUONUO_THEME_KEY)` 同步主题。
   - 未配对且 `localPreviewMode === false` → 独立清透瓷白欢迎页 **`WelcomeView`**（零演示数据污染）。
   - 已认证或手动开启 `localPreviewMode` → 根壳 **`NuonuoShell`**。
2. **第一层根壳（`features/shell/NuonuoShell.ets`）**：
   - 外层 **`HdsNavigation(router.pathStack)`**（`NavigationMode.Stack`）：
     - 原生 `titleBar`：`ScrollEffectType.GRADIENT_BLUR` + `systemMaterialEffect: { materialType: ADAPTIVE, materialLevel }`（`aboutToAppear` 调用 `hdsMaterial.getSystemMaterialTypes()` 动态判定 `EXQUISITE` / `SMOOTH`）。
     - 按 `faqs-arkui-1095` 官方方案，为 3 个 Tab 维护独立 `Scroller` 并仅动态 `bindToScrollable([currentTabScroller])`，避免滚动模糊串扰。
     - 顶栏右侧统一放置 Lucide `settings` 图标入口（推入 `SecondaryRoutes.SETTINGS`）；聊天 Tab 左侧放置会话速切入口。
   - 底部 3 栏悬浮页签 + 糯糯球：**原生 `HdsTabs`**（`barPosition(BarPosition.End)`、`vertical(false)`、`barOverlap(true)`）+ **`.barFloatingStyle({ barBottomMargin, gradientMask, systemMaterialEffect, miniBar })`**：
     - 固定 3 栏：**`聊天` · `动态` · `计划`**（Lucide 单文件 SVG：`ic_lucide_message_circle` / `ic_lucide_book_open` / `ic_lucide_circle_check`；夜间静守模式激活态强制纯白 `#F4F4F5`）。
     - 右侧 **`miniBar`**（`HdsBarLayoutMode.HORIZONTAL`）：
       - 默认折叠态（`HdsBarStyle.COLLAPSE`）承载 `56×56` 官方大福 `MochiMascot`。
       - **单击**：打开 3 栏原生 `bindSheet` 伴随半模态（`CompanionSheet`）。
       - **长按**：启动 API 26 降噪 `VoiceRecorder` → `HdsTabsController.applyMiniBarStyle(HdsBarStyle.EXPAND)` 原生弹性展开为实时波形条 + 计时 + 无障碍「取消」按钮（并支持手指上滑取消）→ 松手调用 `StoreHub.finishVoiceRecordingAndSend(targetConvId)` → `POST /v1/transcribe` 直发至主聊（或当前侧聊）→ 原生 **`HdsSnackBar`** 轻提示结果。
       - **TTS 朗读 / 待审批高危**：`miniBar` 自动 `applyMiniBarStyle(HdsBarStyle.EXPAND)` 显示播控（停止朗读）或待审批胶囊（点击直达审批）。
       - **软键盘弹起 / 推栈二级页（`router.stackDepth > 0`）**：调用 `HdsTabsController.applyHideAnimation(HdsAnimationMode.CLICK_ANIMATION)` / `applyShowAnimation(...)` 平滑隐显。
3. **展开态分屏（`>= 600vp`）**：
   - `ChatPage` 在 `WindowUtil.isUnfolded`（`>= 600vp`）下采用原生 **`HdsSideBar`**（`sideBarContainerType: SideBarContainerType.Embed`, `autoHide: false`），左侧内嵌会话列表，右侧使用 API 26 **`ContainerReader`** 控制阅读最大行宽（`720vp`）与卡片列数。
4. **第二层推栈（`HdsNavDestination`）**：
   - `ConnectServerView`（手动配对/密码登录）、`SideChatPage`（侧聊与外部渠道），以及预留给子任务 4 的 `SETTINGS` / `MOOD_DETAIL` / `MEMORIES` / `ARTIFACT_PREVIEW` 占位路由目标。
5. **第三层伴随半模态（`features/companion/CompanionSheet.ets`）**：
   - 原生 `.bindSheet(..., { detents: [SheetSize.MEDIUM, SheetSize.LARGE], preferType: SheetType.CENTER })` 配合系统材质。
   - 顶部使用 **`TabSegmentButtonV2`** 严格固定 3 栏：**`活动` / `浏览器` / `它是谁`**（无活跃浏览器页面时弱化折叠浏览器提示；**严禁放入权限管理**）。
   - **`它是谁`**采用「轻览 + 快审」：顶部人设与心境衬线摘要卡（点开推 `MOOD_DETAIL`）+ 中间外部待确认记忆就地编辑/批准/丢弃卡 + 底部 `HdsListItemCard` 推入全屏 `MEMORIES` 编年史页。

## 2. 聊天流、安全隔离审批与生成式卡片

- **`shared/components/LucideIcon.ets`**：全站功能图标 100% 使用 `ic_lucide_<name>.svg` + `.supportSvg2(false).fillColor(color)`，零 `Canvas` UI 图标、零 Emoji 图标。
- **`shared/components/MochiMascot.ets`**：官方四态大福 SVG + `hdsEffect.HdsEffectBuilder().pointLight({ options })`（`IDLE` 态 0 节点挂载；夜间静守强度减半；不传 `sourceType`）+ `@ComponentActive` / `@ComponentInactive` 精准控制呼吸动效启停。
- **`shared/components/MarkdownTextView.ets`**：消息正文包裹在 API 26 **`SelectionContainer`**（`copyOption(CopyOptions.LocalDevice)`）内，支持跨段落自由划词复制。
- **`features/chat/ChatPage.ets` + `ChatBubbleRow.ets` + `ChatComposerBar.ets`**：
  - 主聊流使用 API 26 **`LazyColumnLayout`** + `@ReusableV2` 复用池。
  - 双向轻量气泡：用户右对齐 `#EFF1F5`/`#1B1C20`，糯糯左对齐 `#FFFFFF`/`#111214` 细描边微气泡，连续回复自动合并头标；过程态仅呈现极简打字脉冲与糯糯球呼吸，**零工具调用日志噪音**（工具步骤在伴随面板「活动」中查看）。
  - 独立审批撕票卡与 `SurfaceCard` 直接平铺，不套聊天聊天气泡。
- **`shared/components/PaymentTicketCard.ets`（物理安全隔离）**：
  - 独立硬编码高危审批组件，**严禁经由 `SurfaceCard` 渲染**。
  - 严格对齐服务端 2/3 档语义：不可撤销/花钱动作 2 键（`拒绝` / `确认本次`）；可持久授权动作 3 键（`拒绝` / `仅本次` / `本次任务` 或 admin 的 `始终允许`）；按钮充足间距、大白话说明后果、**全部一键直点**。
- **`shared/components/SurfaceCard.ets`**：
  - 复用 `SurfaceEvaluator.ets`（零 `eval`），渲染 `Nuonuo Surface v1` 14 个标准组件，内嵌 `ContainerReader` 自适应多列指标。

## 3. 新增与更新文件清单

| 目录 | 文件 | 职责 |
| :--- | :--- | :--- |
| `shared/components/` | `LucideIcon.ets`、`MochiMascot.ets`、`MarkdownTextView.ets`、`PaymentTicketCard.ets`、`SurfaceCard.ets` | 全站图标、官方大福、划词文本、物理隔离审批撕票卡、A2UI 卡片 |
| `features/welcome/` | `WelcomeView.ets`、`ConnectServerView.ets` | 未配对清透瓷白欢迎页（ScanKit 扫码）与手动连接/密码登录页 |
| `features/chat/` | `ChatBubbleRow.ets`、`ChatComposerBar.ets`、`ThreadQuickSheet.ets`、`ChatPage.ets`、`SideChatPage.ets` | 双向轻气泡主聊/侧聊、双层悬浮输入区、会话速切、`HdsSideBar` 展开态分屏 |
| `features/companion/` | `CompanionSheet.ets` | 固定 3 栏（`活动` / `浏览器` / `它是谁` 轻览+快审）伴随半模态 |
| `features/shell/` | `NuonuoShell.ets` | `HdsNavigation` + 3 栏悬浮 `HdsTabs(miniBar)` + `HdsSnackBar` 根壳 |
| `pages/` | `Index.ets` | 按认证状态切换 `WelcomeView` 与 `NuonuoShell` |

## 4. 验收与回滚边界
- 真实编译：`/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap --no-daemon` 0 Error。
- HDS-First & 安全红线静态检查：零手搓悬浮底栏、零空 `Navigation` 套壳、零 `Canvas` UI 图标、零 V1 装饰器、零 `any`/`unknown`、零 `SurfaceCard` 渲染审批。
- 全部提交在 `feat/v2-hds-redesign` 独立分组 commit，可原子回滚。
