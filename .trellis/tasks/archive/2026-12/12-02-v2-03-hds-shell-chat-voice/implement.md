# 子任务 3 执行清单

## 前置条件
- 子任务 1（`12-02-v2-01-visual-hds-spec`）与子任务 2（`12-02-v2-02-core-protocol-base`）已归档 ✅
- 用户审阅本子任务的 `prd.md`、`design.md`、`implement.md` 并批准启动 `task.py start 12-02-v2-03-hds-shell-chat-voice`。

## 执行步骤
1. [x] 实现 `shared/components/` 基础组件：`LucideIcon.ets`（单文件 SVG + `supportSvg2(false)` + `.fillColor`）、`MochiMascot.ets`（官方四态大福 + `hdsEffect` + `@ComponentActive`）、`MarkdownTextView.ets`（API 26 `SelectionContainer`）、`PaymentTicketCard.ets`（硬编码物理隔离审批撕票卡，2/3 档一键直点）、`SurfaceCard.ets`（14 组件 + `ContainerReader`）。
2. [x] 实现 `features/welcome/`：`WelcomeView.ets`（未配对清透瓷白欢迎页 + `ScanKit` 扫码 + 隐蔽本地预览入口）与 `ConnectServerView.ets`（`HdsNavDestination` 手动地址探测 / 配对码 / Owner 密码登录）。
3. [x] 实现 `features/chat/`：`ChatBubbleRow.ets`（`@ReusableV2` 双向轻气泡 + 合并头标 + TTS/复制/撤回/重发）、`ChatComposerBar.ets`（双层悬浮输入区 + 降噪语音按钮）、`ThreadQuickSheet.ets`（`HdsListItem` 会话速切半模态）、`ChatPage.ets`（`LazyColumnLayout` + `HdsSideBar(Embed)` + `ContainerReader` + 零工具日志噪音）与 `SideChatPage.ets`（`HdsNavDestination` 侧聊）。
4. [x] 实现 `features/companion/CompanionSheet.ets`：原生 `bindSheet` + `TabSegmentButtonV2` 固定 3 栏（`活动` / `浏览器` / `它是谁` 轻览+快审待确认外部记忆，零「权限」入口）。
5. [x] 实现 `features/shell/NuonuoShell.ets` 与更新 `pages/Index.ets`：`HdsNavigation` + 3 栏悬浮 `HdsTabs`（`barFloatingStyle` + `miniBar` 长按降噪录音弹性展开、TTS 播控、审批胶囊 + `applyHideAnimation`/`applyShowAnimation`）+ `HdsSnackBar` + Tab 1/2 与二级页占位路由。
6. [x] 运行 `/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap --no-daemon` 真机 SDK 编译验证（`BUILD SUCCESSFUL`，0 Error）+ 静态安全/HDS-First 红线检查；待用户确认 Phase 3.4 批量提交计划。

## 验收命令
- `/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap --no-daemon`
- 静态红线检查：零手搓底栏、零 `Canvas` UI 图标、零 V1 装饰器、零 `any`/`unknown`、零 `V25Showcase`
