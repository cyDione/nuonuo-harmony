# PRD：鸿蒙活动详情切换为消费后端结构化步骤时间线

## 1. 背景与目标

配合 `nuonuo` 后端任务 `12-04-backend-activity-detail-timeline` 将活动步骤时间线与摘要清洗下沉至 `/v1/tickets*` 协议层，鸿蒙端（`nuonuo-harmony`）切换为「能力协商 + 直读服务端结构化结果」架构，消除端侧重复的启发式日志解析逻辑，同时对旧版服务端保留最小优雅降级。

## 2. 功能与改造范围

1. **Protocol 2.0 强类型模型（`core/api/Models.ets`）**
   - 在 `TicketItem` 补齐可选字段 `cardSummary?: string`；
   - 在 `TicketDetail` 补齐可选字段 `steps?: TicketTimelineStep[]`、`thoughts?: TicketTimelineThought[]`、`summaryHeadline?: string`、`cardSummary?: string`；
   - 严格遵守 ArkTS 类型规范（显式 interface，零 `any` / `unknown`）。
2. **能力协商优先与精简映射（`core/api/ActivityTimeline.ets`）**
   - 检查 `SessionStore.hasFeature(...)`（来自 `GET /v1/hello` `features`）及响应体 `detail.steps` / `ticket.cardSummary` 存在性；
   - 命中服务端结构化字段时直接映射为 L1/L2/L3 视图模型（零重复 `tool-call`/`tool-result` 配对、零重复 shell 解析与正则清洗）；
   - 当连接旧版未升级服务端（无对应 feature 或字段缺失）时，仅保留轻量最小回退（不崩溃、可查看原始步骤概要）。
3. **视图层零回归（`features/companion/ActivityDetailViews.ets`、`CompanionSheet.ets`、`NuonuoDockViews.ets`）**
   - 伴随页活动卡片（L1）、详情主视图（L2）及步骤展开原始命令/输出（L3）视觉与交互保持一致；
   - 继续遵守 API 26 HDS-First、单文件 Lucide SVG 与 `SelectionContainer` 划词规范。

## 3. 涉及文件

- `entry/src/main/ets/core/api/Models.ets`
- `entry/src/main/ets/core/api/ActivityTimeline.ets`
- `entry/src/main/ets/features/companion/ActivityDetailViews.ets`
- `entry/src/main/ets/features/companion/CompanionSheet.ets`
- `entry/src/main/ets/features/shell/NuonuoDockViews.ets`（如引用摘要辅助）

## 4. 验收标准

- [ ] 连接新版 `nuonuo` 服务端时 100% 直读服务端 `steps` / `thoughts` / `summaryHeadline` / `cardSummary`；
- [ ] 连接旧版服务端（无对应 `features`）时不报错且可优雅降级展示；
- [ ] `ActivityTimeline.ets` 体积显著精简，零 `any`/`unknown`，零 V1 装饰器；
- [ ] `hvigorw assembleHap --no-daemon` 零错误通过，且 `build-profile.json5` 保持 `"signingConfigs": []`；
- [ ] 在 Pura X Max 模拟器实机联调 `CompanionSheet` 活动列表与活动详情 L1/L2/L3 正常渲染、`hilog` 零异常。
