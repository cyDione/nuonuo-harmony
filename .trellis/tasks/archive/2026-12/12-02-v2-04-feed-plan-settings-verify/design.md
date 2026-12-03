# 子任务 4 技术设计：动态归档、计划、个性/记忆编年史与两层分级设置

## 1. 功能架构与 API 26 HDS-First 映射

1. **Tab 1「动态」（`features/feed/`）**：
   - **`FeedPage.ets`**：顶部原生 `TabSegmentButtonV2` 切换「动态流 / 成果归档」，包裹 `Refresh` 下拉刷新 + 共享 `feedScroller`（与 `NuonuoShell` 的 `HdsNavigation.bindToScrollable` 联动滚动模糊）：
     - **动态流**：清透瓷白 / Grok OLED 衬线标题简报卡片，支持指标对比（`tabular-nums`）、快捷指令按钮（`action.say` 一键发送至主聊并切到 Tab 0）、点赞/收藏/忽略与全部标已读。
     - **成果归档**：API 26 **`LazyVWaterFlowLayout`**（显式导入 `LazyVWaterFlowLayoutAttribute`）+ **`ContainerReader`** 自适应列数（直板 2 列 `1fr 1fr`，展开态 `>=600vp` 3 列 `1fr 1fr 1fr`），支持分类过滤（全部/网页/文档/表格/图片）。
   - **`ArtifactPreviewPage.ets`（`HdsNavDestination`）**：
     - 严格遵守安全红线：打开成果前必须调用 `CompanionStore.requestArtifactPreviewUrl(artifactId)`（走 `POST /v1/auth/resource-ticket` 换取 30 秒单路径临时票据），严禁 URL 携带长期 Token。
     - 文本/Markdown 成果渲染在可划词 `MarkdownTextView`（`SelectionContainer`）内；HTML/网页/图片/二进制成果加载至沙箱 **`ArkWeb`**（`@kit.ArkWeb` `Web` 组件）。
2. **Tab 2「计划」（`features/progress/ProgressPage.ets`）**：
   - 原生 `TabSegmentButtonV2` 切换「长期目标 / 点子」（严禁出现「个性与心境」，已永久归位至伴随面板「它是谁」）：
     - **长期目标**：目标进度条与 `tabular-nums` 计数、置顶/完成/删除、内联新增步骤、AI 拆解建议（`suggestGoalSteps`）及近 7 日进展日志。
     - **点子**：灵感卡片列表，支持「去聊聊」（`goIdea` 自动建侧聊并推入 `SideChatPage`）、忽略、手动刷新灵感与频率设置（每天/每周/关闭）。
3. **身份详情二级页（`features/companion/`，从伴随面板「它是谁」推栈）**：
   - **`MoodDetailPage.ets`（`SecondaryRoutes.MOOD_DETAIL`）**：糯糯人设（称呼/性格/角色倾向/语言）、4 维心境调节（mood/energy/patience/trust）、心境日记置顶与删除、重置心境与 `SOUL.md` 指令查看编辑。
   - **`MemoriesPage.ets`（`SecondaryRoutes.MEMORIES`）**：顶部搜索与 4 分类筛选（全部 / 关于你 / 偏好 / 事实 / 边界）、置顶待确认外部记忆队列、新增记忆与删除记忆。
4. **顶栏进入的两层分级「设置」（`features/settings/`）**：
   - **`SettingsHubPage.ets`（`SecondaryRoutes.SETTINGS`）**：100% 原生 **`HdsListItem`** + **`HdsListItemCard`**（零手搓 `Row + Divider`）：
     - **Tier 1（手机高频 5 项）**：连接与多服（切换/扫码新增/断开）、外观与交互（清透瓷白/Grok OLED/自动、6 组 WCAG AA 强调色与 `/v1/settings/client-prefs` 双向同步、5 档字号、减弱动效）、通知与静守（接入 API 26 `notificationManager.openNotificationSettingsWithResult()` 系统半模态 + 服务端通知开关与测试通知）、权限与安全执行（审批队列/常驻授权撤销/审查与沙箱策略/审计日志）、设备与会话管理（已配对设备与活跃会话强制踢下线）。
     - **Tier 2（可折叠「服务端高级配置」，默认收起降噪）**：12 层模型路由、模型供应商与用量账本、渠道来源与例行任务、技能与插件、主动性策略。
     - **深层开关**：「本地视觉预览模式」（默认 `false`，位于设置最深处；关闭时主路径 100% 纯真实 `/v1/*` 数据，零假数据污染）。
   - **`SettingsDetailPages.ets`**：聚合 9 个轻量子设置 `HdsNavDestination`（`AppearancePage`、`NotificationsPage`、`PermissionsPage`、`DevicesSessionsPage`、`ModelRoutingPage`、`ProvidersUsagePage`、`SourcesRoutinesPage`、`SkillsPage`、`ProactivePage`）。

## 2. 路由接入与终验范围

- 更新 `features/shell/NuonuoShell.ets`：将 Tab 1、Tab 2 与所有二级路由完整接入真实页面，移除所有子任务 3 阶段占位视图。
- 真机 SDK 编译验证：`/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap --no-daemon` 0 Error。
- 交付前终检：静态红线审计（安全 / HDS-First / Strict ArkTS V2 / Lucide 图标 / `PaymentTicketCard` 隔离 / 零默认演示数据）+ 移动端交付清单核验（48vp 热区、WCAG AA 对比度、安全区避让、减弱动效、动态字号）。
