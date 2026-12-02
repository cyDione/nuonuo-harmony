# 子任务 4 PRD：动态归档/计划/分级设置与编译联调验收

- **父任务**：`12-02-nuonuo-v2-hds-redesign`
- **前置依赖**：须等待 `12-02-v2-03-hds-shell-chat-voice` 完成。

## 1. 目标

补齐剩余两个一级页签（`动态` 与 `计划`）、顶栏进入的两层分级「设置」体系以及默认关闭的可选「本地视觉预览模式」，并完成全量 `hvigorw assembleHap` 编译、`trellis-check` + `ui-ux-pro-max` 交付前清单终检与真机联调闭环。

## 2. 需求范围

1. **Tab 1「动态」（`features/feed/`）**：
   - 定位「已发生」：展示糯糯主动简报、通知、已完成事项，内置 `TabSegmentButtonV2` 切换「动态流 / 成果归档」。
   - 成果归档采用 API 26 `LazyVWaterFlowLayout` + `ContainerReader` 自适应列数，点开成果强制先请求 30s `resource-ticket` 再由 `ArkWeb` 沙箱预览。
2. **Tab 2「计划」（`features/progress/`）**：
   - 定位「向未来」：采用 `TabSegmentButtonV2` 切换「长期目标 / 点子」，支持步骤推进与点子转对话/目标（不再包含「个性与心境」）。
3. **顶栏两层分级「设置」（`features/settings/`）**：
   - 全部列表项强制采用 **`HdsListItem`**（含 API 26 多态样式）与 **`HdsListItemCard`**，严禁手写 `Row+Divider` 伪造列表。
   - **一级手机高频 5 项**：连接服务（含 `@kit.ScanKit` 扫码配对与多服切换）、外观与交互（白天/夜间 OLED 静守、减弱动效）、通知与静守（接入 API 26 `notificationManager.openNotificationSettingsWithResult()` 系统通知半模态）、权限与安全执行、设备与会话管理。
   - **底部折叠「服务端高级配置」**：12 层模型路由、模型供应商与用量账本、渠道来源与例行任务、技能与插件、主动性策略（均保留可查可改，折叠降噪）。
   - **深层开发开关**：「本地视觉预览模式」（默认关闭，仅在用户主动开启时注入一套与新视觉一致的离线预览数据方便无服务端调 UI）。
4. **全量终检与验收**：
   - `hvigorw assembleHap` 编译通过 + `SurfaceEvaluator` 测试通过。
   - 逐项核验 `ui-ux-pro-max/references/pro-rules.md` 移动端交付前检查表（无障碍标签、48vp 热区、明暗对比度、安全区避让、减弱动效、动态字体）。

## 3. 验收标准

1. 全量功能接入真实 `/v1/*` 协议，未开启预览模式时零假数据。
2. 全量 HDS-First 审计通过，API 26 能力无编译告警或运行时 `Material inactive` 告警。
3. 达成父任务 `12-02-nuonuo-v2-hds-redesign` 全部跨子任务验收标准。
