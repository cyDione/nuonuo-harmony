# 实施计划（Implement）：全站 UI Notes 规范审查与体验细节精修

> 任务目录：`12-10-ui-notes-audit-polish`  
> 执行模型：通过 T3 `delegate_task` 委派 **Antigravity · Gemini 4 Neon（`providerInstanceId: "antigravity"`, `model: "gemini-4-neon"`, `options: { thought_level: "xhigh" }`）**；主控 Agent 负责批次调度、代码审查、`ui-review` 三轮核验与构建单测门禁。

## 1. 有序执行清单（Ordered Checklist）

### Step 1 · WS1：公共截断工具、单测、聊天附件与浏览器接管卡（AGY Neon xhigh）
- [x] **1.1** 在 `entry/src/main/ets/shared/utils/FormatUtil.ets` 实现 `FormatUtil.middleTruncate(raw: string, maxChars?: number): string`（按 Unicode 码点安全切分，保留前缀与扩展名）。
- [x] **1.2** 在 `entry/src/ohosTest/ets/test/` 新增或扩展 `FormatUtil` Hypium 单测，覆盖短文件名、超长带扩展名、多点号如 `.tar.gz`/版本号、纯中文长名、无扩展名哈希串边界。
- [x] **1.3** 更新 `entry/src/main/ets/features/chat/ChatPendingAttachmentBar.ets` 与 `ChatAttachmentList.ets`：
  - 待发附件芯片与聊天文件附件卡接入 `FormatUtil.middleTruncate`（保留 `${stripId}_chip_${att.id}` ID 与整块点击兼容，扩展垂直响应热区至 `48vp`）；
  - `ChatAudioAttachmentCard` 的 `38×38vp` 播放圆钮在 `play` 态对图标加 `.translate({ x: 1.5 })`、`pause` 态 `{ x: 0 }`，补充 `.responseRegion({ x: -5, y: -5, width: 48, height: 48 })` 与 `.accessibilityText(this.isThisPlaying() ? '暂停音频' : '播放音频')`。
- [x] **1.4** 清理 `entry/src/main/ets/shared/components/BrowserHandoffCard.ets:34` 单句提示末尾中文句号 `。`。
- **Gate 1（主控初审）**：主控 Agent 核查 WS1 diff，确认无 `any`/`unknown`、单测断言完整、`FormatUtil.middleTruncate` 签名稳定可供 WS3 调用。

### Step 2 · WS2 & WS3 并行委派（AGY Neon xhigh 双路无冲突执行）
- [x] **2.1 WS2（欢迎页、服务连接与设置详情）**：
  - `WelcomeView.ets`：标题 `你好，我是糯糯` 去尾句号；主按钮图标侧光学内边距收窄 `3vp`；按钮改 `constraintSize({ minHeight: 50 })`；底部「本地预览」补齐 `48vp` 触控高度。
  - `ConnectServerView.ets`：
    - 历史服务行固定边框宽度 `0.85vp`，将纯色 `Circle` 升级为差异化语义 Lucide 图标（在线 `check` / 离线 `shield_alert` / 历史 `server`）；
    - 「扫一扫填充」图标侧内边距收窄 `2vp` 并扩充 `responseRegion` 至 `48vp` 高；
    - `探测 / 探测中` 按钮与底部 `连接 / 连接中… / 重试连接` 主按钮改用 `Stack` 同格锁宽；连接报错后切换 `重试连接`，编辑任意输入后复位 `连接`；
    - 「设备名称（可选）」默认折叠为 `>= 48vp` 高的按需展开触发行（非空值自动展开），挂载 `NuonuoMotion.drawerRevealTransition(this.session.reduceMotion)`；
    - 输入框与按钮固定 `.height` 改为 `.constraintSize({ minHeight })`。
  - `SettingsDetailPages.ets`：清理单句空态与辅助说明末尾的中文句号 `。`（两句以上段落保留）。
- [x] **2.2 WS3（动态归档、计划、长期记忆与伴随子视图）**：
  - `FeedPage.ets`：成果分类胶囊固定 `0.85vp` 边框宽 + 同格 Medium 隐藏字重锁宽防抖；成果标题在文件名回退态应用 `FormatUtil.middleTruncate`；`renderArtifactsEmpty` 区分总成果为空与当前分类无结果（提供 `查看全部` 胶囊一键重置 `selectedCategory = '全部'`）；「全部标已读」「全部归档 ›」补齐 `48vp` 响应热区；严守 `Scroll -> LazyColumnLayout -> LazyVWaterFlowLayout` 层级不变。
  - `ProgressPage.ets`：灵感节奏胶囊固定边框宽 + 同格字重锁宽；`换一批 / 生成中…` 同格 `Stack` 锁宽；新增目标表单补齐 `目标名称 / 目标数值 / 计量单位` 可见小标签并挂载 `NuonuoMotion.drawerRevealTransition`；「采纳」「开侧聊推进」「暂不考虑」与输入框升级 `minHeight` + `responseRegion` `48vp` 热区。
  - `MemoriesPage.ets`：记忆分类胶囊固定边框宽 + 同格字重锁宽；`记一条 / 收起` 按钮同格 `Stack` 锁宽；新增记忆面板挂载 `NuonuoMotion.drawerRevealTransition`；空状态区分「尚无记忆」「该分类暂无记忆」与「未找到匹配关键词（附『清空搜索』按钮）」；删除记忆升级为 `armedDeleteId` 两步防误触确认（配 `48vp` 热区、`.accessibilityText`、`.clickEffect` 与 `aboutToDisappear` 定时器清理）；待确认记忆「丢弃/确认记住」扩展热区与 `minHeight`。
  - `ActivityDetailViews.ets`、`BrowserPaneView.ets`、`BrowserWatchCard.ets`：清理单句空态与提示末尾的中文句号 `。`。

### Step 3 · 主控三轮审查、构建与单测门禁（Orchestrator Review & Verification）
- [x] **3.1 `ui-review` 三轮全量复核**：主控 Agent 按 `UI-SPEC.md` 第 5 节对 `git diff` 逐项执行 Pass 1（Foundation & API 26 红线）→ Pass 2（Usage & Craft）→ Pass 3（Anti-Slop 扫尾），发现细微偏差由主控直接修正或重派独立审查。
- [x] **3.2 编译与测试验证**：
  ```bash
  ./hvigorw assembleHap --no-daemon
  ./hvigorw --mode module -p module=entry@ohosTest -p product=default assembleHap --no-daemon
  ```
  （若本地 API 26 模拟器在线，同步执行 Hypium 单测套件验证 100% 通过）。
- [x] **3.3 `trellis-check` 与 `trellis-update-spec`**：核验安全红线（`signingConfigs: []`、零敏感日志、零 `any`/`unknown`），沉淀新模式至 `.trellis/spec/`（如需），随后按 Phase 3.4 向用户提交合并 Commit 计划待批。

## 2. 风险文件与回滚锚点

- `entry/src/main/ets/features/feed/FeedPage.ets`：严禁在 `LazyColumnLayout` 与 `LazyVWaterFlowLayout` 之间或外层插入 `Column` 包裹器。
- `entry/src/main/ets/features/chat/ChatPendingAttachmentBar.ets`：严禁移除 `${this.stripId}_chip_${att.id}` 组件 ID 或阻断其点击移除事件。
- 若任一文件在 ArkTS `10905xxx` 严格编译器下触发 untyped literal / stateStyles 限制，优先回退到显式命名接口或原生属性链式调用。
