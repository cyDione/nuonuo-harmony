# PRD：全站 UI Notes 规范审查与体验细节精修

> 任务目录：`12-10-ui-notes-audit-polish` · 分支：`feat/v2-hds-redesign`  
> 选定范围：**方案 A（三轮闭环精修：Pass 1 基础规范 + Pass 2 组件与细节打磨 + Pass 3 去 AI 味扫尾）**  
> 规范基准：[`design-system/nuonuo-harmony/UI-SPEC.md`](../../../design-system/nuonuo-harmony/UI-SPEC.md) · [`design-system/nuonuo-harmony/MASTER.md`](../../../design-system/nuonuo-harmony/MASTER.md)  
> 协作模式：主控 Agent 统筹规划、代码审查与构建验收；实现工作拆分为互不冲突的模块批次委派给 **Antigravity · Gemini 4 Neon（`thought_level: xhigh`）**。

## 1. 目标与用户价值

以新建立的 [`UI-SPEC.md`](../../../design-system/nuonuo-harmony/UI-SPEC.md) 为可执行标尺，在不触碰现有清透瓷白 × Grok OLED 视觉调性及已通过 API 26 模拟器验收的核心机制（`MochiNodeBridge` 一镜到底、浏览器接管、`HdsTabs` / `HdsNavigation` 壳层）的前提下，系统性消除全站交互期的横向抖动、紧凑按钮误触/点空、大字号固定高裁切、无标签盲填、筛选空态死胡同、长文件名吞扩展名以及单句提示残留句号等细节缺陷，达成 `ui-review` 三轮全绿与原生构建单测零回归。

## 2. 背景与已确认事实

1. 视觉 Token、动效曲线与 HDS 强制映射已定义于 `entry/src/main/ets/shared/theme/NuonuoTheme.ets`、`NuonuoMotion.ets` 及 `MASTER.md`。
2. 既有自动化与模拟器回归对部分组件 ID 和行为有明确依赖（如 `ChatPendingAttachmentBar.ets:93` 的 `${stripId}_chip_${att.id}` 整块可点移除、`PaymentTicketCard.ets:172` 对齐 Figma `02_Chat` 的 2/3 档左主右次撕票布局、`FeedPage.ets:597` 的 `Scroll -> LazyColumnLayout -> LazyVWaterFlowLayout` 防 `SIGABRT` 层级），本次精修必须 100% 保持兼容。

## 3. 需求规格（含真实代码锚点）

### R1（P1 · Foundation）消除选中态边框/字重跳变与状态按钮抖宽 `[hover-layout-shift]` `[fixed-width-stateful-button]`
- **命中证据**：
  - 筛选/分类胶囊选中态同时切换 `border.width`（`1.2` vs `0.85`）与 `FontWeight`（`Medium` vs `Normal`）导致邻项微移：`FeedPage.ets:551-561`、`ProgressPage.ets:610-622`、`MemoriesPage.ets:144-152, 208-216`；`ConnectServerView.ets:302-347` 历史服务行切换 `1.0` vs `0.85` 边框宽。
  - 状态按钮动态改字引发同行输入框或邻项横跳：`ConnectServerView.ets:410`（`探测` ↔ `探测中`）、`ProgressPage.ets:632`（`换一批` ↔ `生成中…`）、`MemoriesPage.ets:124`（`记一条` ↔ `收起`）。
- **要求**：
  1. 上述胶囊与历史服务行统一固定边框宽度（`0.85vp` 或 `1.0vp` 恒定，仅切换边框色/底色/字色），并通过同格隐藏 `FontWeight.Medium` 占位或固定字重消除横向推挤。
  2. 状态切换按钮改为 `Stack` 同格叠放各状态文案（非激活态 `.visibility(Visibility.Hidden)` 保留最宽自然占位），确保切换前后外框宽度变化 `0vp`。

### R2（P1 · Foundation）紧凑控件 `48×48vp` 触控热区扩展、无障碍语义与大字号防裁切 `[touch-target]` `[text-scaling-200]`
- **命中证据**：
  - 紧凑按钮实际命中盒小于 `48×48vp` 或缺 `.accessibilityText`：`MemoriesPage.ets:307-318`（删除圆钮 `36×36vp`，无 `.accessibilityText` 与 `.clickEffect`）、`ChatAttachmentList.ets:721-739`（音频播放圆钮 `38×38vp`）、`ConnectServerView.ets:374-388`（「扫一扫填充」高约 `27vp`）、`FeedPage.ets:365-376, 507-513`（「全部标已读」「全部归档 ›」）、`ProgressPage.ets:327-335, 690-715`（「采纳」`30vp`、点子操作钮 `34–36vp`）、`MemoriesPage.ets:243-260`（「丢弃/确认记住」`32vp`）。
  - 含文字按钮与输入框硬写固定 `.height(...)`：`ConnectServerView.ets:398,412,480,505,530,564`、`ProgressPage.ets:439,456,472,489,535`、`MemoriesPage.ets:106,126,160,177`、`WelcomeView.ets:221,232`。
- **要求**：
  1. 在不改变 1.0x 字号视觉尺寸的前提下，使用 ArkUI `.responseRegion(...)`（相邻控件保证热区不重叠）或外层命中余量将紧凑可点控件触控热区扩至 `>= 48×48vp`，并为纯图标控件补齐 `.accessibilityText(...)` 与 `NuonuoMotion.clickIcon/clickButton`。
  2. 将含文本按钮与输入条的硬编码 `.height(H)` 升级为 `.constraintSize({ minHeight: H })` 配合合理上下 `padding`，确保系统最大字号档位（`fontScale = 1.28`）下文字自动撑高不切边。

### R3（P1 · Foundation）表单可见标签、连接失败主按钮重试、色盲冗余信号与记忆防误删 `[label-vs-placeholder]` `[recoverable-error-state]` `[colorblind-redundant-signal]`
- **命中证据**：
  - `ProgressPage.ets:438-486` 新增目标面板预填 `'10'` 与 `'次'`，导致 `目标值` 和 `单位` 占位名彻底消失。
  - `ConnectServerView.ets:545-572` 连接失败展示 `errorText` 后底部主按钮仍写 `连接`；`ConnectServerView.ets:291-295` 历史服务列表仅靠 `7×7` 纯色圆点区分连接态。
  - `MemoriesPage.ets:307-318` 长期记忆点击垃圾桶无确认、无撤销直接删除。
- **要求**：
  1. 为 `ProgressPage` 新增目标表单的三个字段补齐常驻可见上方小标签（`目标名称` / `目标数值` / `计量单位`），`placeholder` 仅放格式示例。
  2. `ConnectServerView` 连接失败且表单值未变更期间，底部主按钮文案切为 `重试连接`（保留全部已填输入，编辑任意输入框后自动恢复为 `连接`）；历史服务行将纯色圆点替换为带差异化轮廓的语义 Lucide 图标（如在线 `circle_check` / 离线 `wifi_off` 或 `alert_circle` / 历史记录 `server`）配合徽标文案。
  3. `MemoriesPage` 删除长期记忆改为两步防误触（首次点击变警示红「再点删除」并在失焦/超时后复位，或弹出带明确动宾「保留 / 删除记忆」的轻量确认），杜绝单次误触硬删。

### R4（P2 · Usage & Craft）三级空状态区分筛选/检索无结果 + 长文件名中部截断 `[empty-state-tiers]` `[middle-truncation]`
- **命中证据**：
  - `FeedPage.ets:576-588` 成果归档按分类（网页/文档/表格/图片）筛选为空时，仍显示泛泛的 `暂无归档` 且无重置入口。
  - `MemoriesPage.ets:277-286` 搜索关键词无匹配时仍显示 `该分类暂无长期记忆` 且无清空入口。
  - `ChatPendingAttachmentBar.ets:72`、`ChatAttachmentList.ets` 文件卡与 `FeedPage.ets:323` 成果文件名一律尾部省略，长文件名被截断扩展名与版本号。
- **要求**：
  1. `FeedPage` 成果归档区分「总成果为空」与「当前分类无匹配成果（展示『当前分类暂无成果』+『查看全部』胶囊按钮一键切回 `全部`）」；`MemoriesPage` 区分「尚无长期记忆」「当前分类为空」与「未找到匹配『xxx』的记忆（附『清空搜索』按钮）」。
  2. 在 `FormatUtil.ets` 新增纯函数 `FormatUtil.middleTruncate(name: string, maxChars: number = 22): string`（保留首段主体与末尾扩展名/版本号，短文件名原样返回），应用于待发附件芯片、聊天文件附件卡与成果归档文件名展示，并补充 Hypium 单元测试覆盖中文、多点号扩展名、无扩展名与短串边界。

### R5（P2 · Craft）低频可选字段渐进折叠、平滑抽屉过渡与图标/播放钮光学补偿 `[progressive-disclosure]` `[interruptible-motion]` `[optical-button-padding]` `[optical-alignment]`
- **命中证据**：
  - `ConnectServerView.ets:521-543` 低频「设备名称（可选）」在配对首屏常驻整块输入框。
  - `ProgressPage.ets:436`（新增目标）与 `MemoriesPage.ets:138`（新增记忆）展开/收起为 0ms 硬切，未接入 `NuonuoMotion.drawerRevealTransition`。
  - 带单侧图标的胶囊按钮（如 `ConnectServerView.ets:382`、`WelcomeView.ets:210` 等）左右对称内边距未做图标侧收窄；`ChatAttachmentList.ets:728-733` 圆形音频播放钮的右向 `play` 三角未做圆心光学补偿。
- **要求**：
  1. `ConnectServerView` 将「设备名称（可选）」默认收拢为轻量可点展开行（「自定义此设备名称 ›」，若已有非空值则默认展开），展开/收起挂载 `NuonuoMotion.drawerRevealTransition(this.session.reduceMotion)`。
  2. `ProgressPage` 新增目标卡与 `MemoriesPage` 新增记忆卡统一补齐 `NuonuoMotion.drawerRevealTransition(this.session.reduceMotion)`。
  3. 带单侧 Lucide 图标的胶囊按钮将图标侧水平内边距较文字侧收窄 `2–4vp`；`ChatAudioAttachmentCard` 播放圆钮内的 `LucideIcon` 在 `play` 态施加 `.translate({ x: 1.5 })`，切换为 `pause` 双竖线时恢复 `{ x: 0 }`。

### R6（P3 · Anti-Slop）全站单句提示/标题/空态去尾句号与锚边顺序复核 `[writing-ui-copy]` `[button-weight-order]`
- **命中证据**：
  - 单句 UI 文案末尾残留中文句号 `。`：`WelcomeView.ets:168`、`BrowserHandoffCard.ets:34`、`BrowserWatchCard.ets:405`、`BrowserPaneView.ets:784,871`、`ActivityDetailViews.ets:1002,1427`、`SettingsDetailPages.ets:245,770,931-932,1029,1164,1336-1337,1509-1510`。
- **要求**：
  1. 清理全站标题、单句空态说明、单句表单辅助说明与单句卡片提示末尾的中文句号 `。`（两句及以上的连续段落说明正常保留标点），确认全站确认动作零孤立裸 `确定`、零装饰 Emoji。
  2. 复核本次涉及的所有操作组按钮排序符合锚边轻重规则（右对齐左轻右重、左对齐左重右轻、竖排上重下轻；`PaymentTicketCard` 保持已验收的 Figma `02_Chat` 规范不变）。

## 4. 明确不做（Out of Scope）

- 不在聊天空白新会话新增「空态建议提示词胶囊」或改动 `ChatPage` / `SideChatPage` 消息流与 `MochiNodeBridge` 转场几何；
- 不修改 `BrowserTakeoverPage` / `LiveBrowserFrame` 的接管状态机、网络协议层（`/v1/*`）或 `AssetVault` 凭据存储；
- 不改动 `PaymentTicketCard` 既有 2/3 档审批布局与 `SurfaceCard` 14 组件协议契约。

## 5. 验收标准（Acceptance Criteria）

- [ ] **AC1（零横向抖动）**：切换成果分类、灵感节奏、记忆分类、历史服务行，以及点击「探测 / 换一批 / 记一条」切换状态时，胶囊边框宽度恒定且相邻控件/输入框宽度零抖动（`0vp` 偏移）。
- [ ] **AC2（触控、无障碍与大字号弹性）**：本次范围内紧凑操作控件均通过 `.responseRegion` 或内边距达到 `>= 48×48vp` 触控热区且互不重叠，纯图标控件具备 `.accessibilityText`；含文本按钮与输入区改用 `constraintSize({ minHeight })`，在 `fontScale = 1.28` 下无文字裁切。
- [ ] **AC3（表单清晰度与容错防误删）**：`ProgressPage` 新增目标三字段均带常驻可见标签；`ConnectServerView` 连接报错保留输入且主按钮切为 `重试连接`（修改输入后恢复 `连接`），历史服务行具备差异化状态图标；`MemoriesPage` 删除长期记忆具备二次确认/防误触保护。
- [ ] **AC4（空态可恢复与文件名中部截断）**：`FeedPage` 成果分类筛选无结果与 `MemoriesPage` 搜索无结果均展示针对性文案与一键重置按钮；`FormatUtil.middleTruncate` 在待发附件条（保留 `${stripId}_chip_${att.id}` 原有整块点击兼容）、聊天文件卡与成果标题生效，Hypium 新增单测 100% 通过。
- [ ] **AC5（细节打磨与去 AI 味）**：`ConnectServerView` 可选设备名默认折叠且同 `ProgressPage` / `MemoriesPage` 内联面板共享 `drawerRevealTransition`（响应 `reduceMotion`）；单侧图标胶囊完成 `2–4vp` 光学内边距补偿，音频播放圆钮 `play` 态右偏 `+1.5vp` / `pause` 态 `0vp`；全站单句提示/空态/标题末尾零残留中文句号 `。`。
- [ ] **AC6（编译构建与三轮终检）**：零 `any`/`unknown`、零 V1 装饰器、`signingConfigs` 保持 `[]`；`hvigorw assembleHap` 编译零错误，Hypium 单元测试全部通过，主控 Agent 按 `UI-SPEC.md` 第 5 节执行 `ui-review` Pass 1–3 全项通过。
