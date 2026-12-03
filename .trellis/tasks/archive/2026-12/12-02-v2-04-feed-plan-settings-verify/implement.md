# 子任务 4 执行清单

## 前置条件
- 子任务 1、2、3 均已归档 ✅
- 用户审阅本子任务的 `prd.md`、`design.md`、`implement.md` 并批准执行 `task.py start 12-02-v2-04-feed-plan-settings-verify`。

## 执行步骤
1. [x] 实现 `features/feed/FeedPage.ets`（`TabSegmentButtonV2` 切换动态流与 API 26 `LazyVWaterFlowLayout` + `ContainerReader` 成果归档）与 `features/feed/ArtifactPreviewPage.ets`（30s `resource-ticket` + `ArkWeb` 沙箱 / `SelectionContainer` 文本预览）。
2. [x] 实现 `features/progress/ProgressPage.ets`（`TabSegmentButtonV2` 切换长期目标与点子，支持进度推进、AI 步骤建议与点子一键转侧聊，零「个性与心境」残留）。
3. [x] 实现 `features/companion/MoodDetailPage.ets`（人设、心境 4 维滑块、心境日记、`SOUL.md`）与 `features/companion/MemoriesPage.ets`（搜索、4 分类编年史、待确认外部记忆快审与增删）。
4. [x] 实现 `features/settings/SettingsHubPage.ets`（100% `HdsListItem`/`HdsListItemCard` 两层分级：手机高频 5 项 + 折叠服务端高级配置 + 默认关闭的本地视觉预览开关）与 `features/settings/SettingsDetailPages.ets`（含 API 26 `notificationManager.openNotificationSettingsWithResult()` 系统通知半模态与 9 个完整子页）。
5. [x] 更新 `features/shell/NuonuoShell.ets` 接入全部真实页面并移除占位视图。
6. [x] 运行 `/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap --no-daemon` 编译验证（`BUILD SUCCESSFUL`，0 Error，0 UI 告警）+ 全仓安全/HDS-First/移动端交付清单终检；待用户确认 Phase 3.4 批量提交计划。

## 验收命令
- `/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap --no-daemon`
- 全仓静态红线检查（安全 / HDS-First / ArkTS V2 / 零演示污染）
