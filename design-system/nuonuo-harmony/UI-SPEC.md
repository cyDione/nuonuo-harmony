# Nuonuo Harmony v2 — 可检查 UI 工程与交互规范（UI Notes 落地版）

> **适用范围**：`nuonuo-harmony`（HarmonyOS NEXT **API 26.0.0** · ArkUI V2 · **HDS-First** `@kit.UIDesignKit`）  
> **视觉 Token 真源（SSOT）**：色板、字阶、圆角与间距以 [`MASTER.md`](./MASTER.md)、[`tokens.json`](./tokens.json)、[`NuonuoTheme.ets`](../../entry/src/main/ets/shared/theme/NuonuoTheme.ets)、[`NuonuoMotion.ets`](../../entry/src/main/ets/shared/theme/NuonuoMotion.ets) 为唯一真源；本文件基于 [UI Notes](https://ui.im0o.top/llms.txt) 沉淀可直接逐条验收的工程底线、组件选型与细节打磨契约。  
> **一句话设计简报**：面向直板手机（`< 600vp`）与折叠屏展开态（`>= 600vp`）的鸿蒙原生个人 AI 助手客户端，采用「白天清透瓷白（`#FFFFFF → #F6F7FA` / 聊天中性灰 `#F0F0F0`）× 夜间 Grok OLED 纯黑静守（`#000000`）+ 6 组服务端同步强调色」，保持舒展阅读密度、可打断弹簧动效与零工具日志噪音的人情味对话体验。

---

## 1. 底线一 · 去 AI 味专项红线（Anti-Slop Baseline，必守）

### 1.1 按钮按对齐锚边排序 `[button-weight-order]`
- **硬约束**：同一操作组内按钮按「**主按钮贴紧容器对齐锚边、向内由重到轻递减**」排布，严禁混排：
  1. **右对齐组**（居中确认框底栏、卡片右下角操作区）：**左轻右重**（`Ghost 纯文本` → `Secondary 细描边` → `实心 Primary / Destructive` 贴右缘）；独立低频危险动作用 `FlexAlign.SpaceBetween` 推至最左隔离。
  2. **左对齐组**（单页表单底部、内联空态引导）：**左重右轻**（实心主按钮贴左阅读轴 → 次要按钮居右）。
  3. **纵向堆叠组**（`WelcomeView` 配对入口、`PaymentTicketCard` 窄屏 3 档授权、窄屏半模态底部）：**上重下轻**（全宽主按钮置顶 → 次级描边居中 → 纯文本收底）。
- **Pass/Fail**：所有 `Row`/`Column` 操作组内不得出现右对齐主按钮悬左、右侧拖挂弱文本按钮，也不得并排两个等权重实心主按钮。

### 1.2 严禁单侧彩色高亮竖条 `[left-accent-bar-slop]`
- **硬约束**：常规提示块、`HdsListItemCard` 分区、`HdsSideBar` 会话选中行、设置激活项，**严禁**使用左侧 `3–4vp` 彩色竖线（如 `border({ width: { left: 3 }, color: brand })` 或左侧色条）。
- **标准替代**：提示块用全周 `0.65–1vp` 细描边 + 柔和语义底色 + 差异化 Lucide 图标；列表/侧栏激活行用圆角中性底块（浅色 `#FFFFFF` / 夜间 `#232429`）+ 全周细边 + 文字提亮至 `textPrimary`。
- **唯一豁免**：`MarkdownTextView` 内标准 Markdown `blockquote` 引用左细线。
- **Pass/Fail**：全文检索 `.border(` 与窄色条，确认常规 UI 与列表行零单侧装饰竖条。

### 1.3 两步法 UI 文案去模型腔 `[writing-ui-copy]` `[action-led-button-copy]`
- **硬约束**：
  1. **剥离模型腔**：严禁装饰 Emoji、空转套话（「赋能」「无缝衔接」「开启……之旅」「值得注意的是」）、卖萌或客服腔（「搞定啦！」「哎呀，网络开小差了」「我再想想」）及名词化冗词（「执行删除操作」→「删除」）。
  2. **标点与动宾收束**：
     - **零尾句号**：页面/卡片标题、按钮、分段标签、表单辅助提示、单句 `HdsSnackBar`、空态标题与单句说明**末尾一律不加中文句号 `。`**（仅两句及以上连续段落保留句号）。
     - **具体动宾按钮**：确认框与高风险卡片必须写明「动词 + 对象」（如 `删除记忆`、`移除服务器`、`同意这一次`、`保留草稿`），**严禁**孤立裸写 `确定`、`提交`、`是 / 否`。
     - **可恢复报错**：写清客观原因 + 内容保留承诺/下一步动作（如 `连接超时，已填内容已保留，请检查地址后重试`），禁露裸错误码。
- **Pass/Fail**：扫描 `.ets` 文案，确认零 Emoji、单句提示与按钮零末尾 `。`、确认框零裸 `确定`。

---

## 2. 底线二 · 基础规范硬约束（Foundation Baseline，必守）

### 2.1 空间接近性、同心圆角与单层卡片边界
1. **三级接近性间距 `[padding-gap-proximity]`**：外卡 `padding >= 1.25 × space`（如 `padding: 16vp` 时内部 `space <= 12vp`）；标签与输入框间距 `4–6vp`，跨语义分组间距 `20–24vp`（组内的 `3–4×`）。
2. **单层卡片嵌套与留白代线 `[nested-cards-hairline]` `[divider-whitespace]`**：带边框/投影卡片嵌套**最多 1 层**，内部子块仅靠 `theme.subtle` / `#F5F5F5` 面差与同心圆角区分；列表统一用 `HdsListItemCard` / `HdsListItem` 或 `4–8vp` 间距，**严禁**手写 `Row + Divider` 逐行画满 `1vp` 网格线，跨大区块细线用 `0.65vp hairline` 且末项零底线。
3. **嵌套同心圆角 `[concentric-radius]`**：按 `r_inner = Math.max(0, r_outer - padding - borderWidth)` 推导（如 `22vp` 外卡配 `12vp` 内边距 → 内层 `10vp`；全圆胶囊 `999vp` 豁免）。
4. **顶栏与侧栏共轴 `[shared-navbar-container]` `[sidebar-header-alignment]`**：顶栏毛玻璃通栏铺满，起止控件与正文卡片共用水平安全边距；`HdsSideBar` 分组小标题与下方会话行内容共享同一左 `padding` 轴线。

### 2.2 排版层级、等宽数字、截断防撑破与大字号弹性
1. **三档明度与 WCAG AA 对比度 `[hierarchy-weight-tracking]` `[contrast-ratio-wcag]`**：文字色严格收敛 `textPrimary` / `textSecondary` / `textTertiary` 三档，单卡字号 `<= 3` 档，`<= 14fp` 正文禁 `Bold`；全部可读文字（含 `#F0F0F0` 聊天画布弱提示与 6 色用户气泡 Markdown）对比度 **≥ 4.5:1**，控件边界 **≥ 3:1**，禁止裸 `.opacity(0.4)` 偷懒弱化文字。
2. **动态读数与对账等宽 `[tabular-numbers]` `[digit-grouping]`**：计时器、进度、审批金额（`PaymentTicketCard` / `currency()`）、未读角标、耗时、Token 用量强制 `.fontFeature(NuonuoFont.TABULAR_NUMS)`（`"tnum" on`）；长编号/配对码展示按 4 位空格分段，复制与提交自动剥离空格。
3. **弹性截断与阅读对齐 `[line-clamp-flex]` `[hanging-indent]` `[baseline-alignment]` `[key-value-alignment]`**：
   - `Row` 内动态 `Text` 必配 `.layoutWeight(1)`（复合行补 `minWidth: 0`）+ `.maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })`，右侧按钮/徽标/时间 `.flexShrink(0)`，120 字符无空格串不挤出右侧操作。
   - 大小字号同行（主数值+单位、标题+时间）按文字基线对齐；有序/无序多行列表分配独立固定左槽（`20–28vp`）对齐折行轴；属性明细（`PaymentTicketCard`、`SurfaceCard` `KeyValue`）用「固定左标签列（`68–120vp`，`textTertiary`，无冒号）+ 右值列（`layoutWeight(1)`，`tnum`）」，窄于 `280vp` 退化单列上下堆叠。
4. **宽屏行宽限制与大字号零裁切 `[prose-measure-ch]` `[text-scaling-200]` `[rtl-text-expansion]`**：
   - `>= 600vp` 展开屏长文区（简报、`ArtifactPreviewPage`、宽屏对话）经 `ContainerReader` 控宽（中文 28–38 字 / `maxWidth: 640–720vp`），宽表与代码块允许独立横滚。
   - 全站字号走 `theme.fs()` + `WithEnv(WritableEnvKey.FONT_SCALE)`；含字按钮、胶囊、输入行一律用 `constraintSize({ minHeight })` + `padding` 撑高，**严禁**固定 `height` + `.clip(true)`，确保 `1.28x` 最大字号零切字重叠。

### 2.3 焦点预算、Grok OLED 暗色分层与多模态状态信号
1. **单视口焦点预算与 OLED 逐层提亮 `[visual-density-skeleton-test]` `[dark-mode-elevation]`**：单屏高对比焦点控制在 **1–2 处**；夜间底栏激活态强制纯白 `#F4F4F5`，列表/侧栏激活统一炭灰 `#232429`；夜间关闭黑阴影（`radius: 0`），靠表面逐级提亮分层：`#000000` 画布 → `#121214` 卡片 → `#1C1D20` 次表面 → `#232429` 激活 → `#2B2B2B` 助手泡 / `#2C2D32` 分段滑块 + `0.65–1vp` 细边。
2. **只标异常项 + 色觉冗余 `[selective-status-signal]` `[colorblind-redundant-signal]`**：清单中正常/已完成项退居中性文字色，仅对异常、待确认记忆、待审批项显警示徽标与就近动作；状态绝不单靠纯色圆点区分，须同时具备差异化外轮廓单文件 Lucide 图标与短文案。

### 2.4 控件热区、表单容错与零抖动按钮
1. **唯一主按钮与状态锁宽 `[button-hierarchy]` `[fixed-width-stateful-button]`**：同组实心 Primary `<= 1`；动态换字按钮（`探测/探测中`、`换一批/生成中…`、`记一条/收起`）用 `Stack` 同格叠放全部状态文本（非激活态 `.visibility(Visibility.Hidden)` 保自然最宽占位），切换时邻项 **0vp 横跳**。
2. **`48vp` 热区、静态卡静默与划词边界 `[touch-target]` `[static-hover-trap]` `[hover-layout-shift]` `[interactive-user-select]`**：
   - 所有可点控件（含紧凑图标钮）通过内边距或 `.responseRegion` 保证命中热区 **≥ `48×48vp`**、间距 **≥ `8vp`**，纯图标钮必填 `.accessibilityText(...)`。
   - 静态分组外卡禁挂 `.clickEffect()` 假装可点；胶囊/列表行切换选中态**严禁**改 `borderWidth` 或无占位改字重推挤邻项。
   - 操作控件不可选词；消息正文、代码块、报错与地址置于 API 26 `SelectionContainer` 内可自由划词复制。
3. **单层输入器与表单容错 `[unified-autogrow-composer]` `[ime-composition-guard]` `[label-vs-placeholder]` `[inline-validation]` `[forgiving-input-formats]` `[recoverable-error-state]` `[secret-field]` `[inputmode-numeric]`**：
   - 聊天输入条（主聊 `miniBar`、侧聊 `ChatComposerBar`）只留**单层外框**，`TextArea` 自增高至上限转内滚，动作键独立分列不挡字；物理键盘 Enter 发送避开输入法组合态。
   - 多字段表单必留常驻可见标签（`placeholder` 仅放格式示例）；校验前自动 `trim()`/补齐协议头，失焦报错、回改即消错；失败 **100% 保留输入**并由底部单一主按钮切为 `重试连接` / `重试保存`；密钥展示走单行等宽首尾掩码条（`accessToken` 仅驻内存、零落盘零 `hilog`）；编号/验证码以 `string` 存储保前导零。

### 2.5 滚动锚定、零 CLS、主题同步与两层披露封顶
1. **流式追底锚定 `[streaming-scroll-anchor]`**：`reply.delta` 仅在距底 `<= 24vp` 时无动画追底，上滑即解耦并浮现 `↓` 回底钮；切会话 `scrollTo({ animation: false })` 瞬时落底。
2. **异步媒体 0 CLS 与模糊保护 `[reserved-media-stage-cls]` `[backdrop-fade-pitfall]`**：图片/视频按元数据锁定宽高比占位（`0vp` CLS）；`.systemMaterial` 祖先禁叠 `opacity < 1` 过渡截断模糊采样。
3. **单帧同步切主题与根底色 `[clean-theme-switch]` `[root-canvas-background]`**：切浅深或强调色单帧同步更新 `@Provider` 与 `applicationContext.setColorMode`，根容器、`HdsSideBar` 与 `CompanionSheet` 铺满不透明 `canvas`/`chatCanvas` 防回弹露白。
4. **两层披露、LIFO 返回与减弱动效 `[max-two-level-disclosure]` `[layered-dismiss-stack]` `[overscroll-contain]` `[reduced-motion-fallback]`**：浮层最多 **2 层**（禁在 `bindSheet` 内再弹表单 Modal，重流程推 `HdsNavDestination`）；返回手势按 LIFO 逐层关栈顶且内部滚动不穿透；`reduceMotion = true` 降级位移/缩放为 `120ms Curve.EaseOut` 淡变，保留 `LiveIndeterminateBar` 温和运行。
5. **虚拟列表与读写分离 `[ui-perf-bottlenecks]` `[batch-layout-reads]`**：长列表强制 `LazyColumnLayout` / `LazyVWaterFlowLayout` + `@ReusableV2`（**严禁**嵌在 `Column` 下防 `SIGABRT`）；`MochiNodeBridge` 先批量读 `FrameNode.convertPosition` 再统一写 GPU 变换。

> **鸿蒙原生 Stage Model 显式豁免的 Web DOM 专属条目**：  
> `matched-font-fallback`（系统内置 `HarmonyOS Sans` + 启动期 `loadFontSync` 同步加载衬线体，无换字重排）、`stable-mobile-viewport-units` & `mobile-web-polish`（原生全屏沉浸窗口 + `avoidLayoutSafeArea` + `KeyboardAvoidMode.RESIZE`，无浏览器地址栏伸缩）、`scrollbar-gutter-stable` & `dark-color-scheme-scrollbar` & `url-state-back-behaviour` & `filtered-zebra-striping` & `submenu-safe-triangle`（原生覆盖式滚动条、`setColorMode`、`HdsNavigation` 路由栈与单层点击菜单）。

---

## 3. 组件用法与 HDS API 26 选型矩阵（Component Usage Matrix）

| 交互场景与引用规则 | 强制选用的 HDS / ArkUI API 26 控件 | 严禁误用反例 | 可检查验收条件 |
| :--- | :--- | :--- | :--- |
| **一级主导航** `[nav-structure-choice]` | 底部 3 栏 `HdsTabs`（`聊天 · 动态 · 计划`）+ `.barFloatingStyle({ miniBar })`；设置归顶栏右入口 | 裸 `Tabs(barHeight: 0)` 手搓底栏、底栏塞 `> 5` 项、汉堡抽屉菜单 | 底栏固定 3 页签 + `miniBar`，推栈与弹键盘调用 `applyHideAnimation` |
| **主从与详情容器** `[master-detail-drawer-page]` | `>= 600vp` 会话/设置用 `HdsSideBar(Embed)` 分栏；伴随与会话快切用 `.bindSheet` / `CompanionSheet`；重编辑与 `ArkWeb` 预览推 `HdsNavDestination` | `< 600vp` 硬挤双栏、长文档塞居中窄弹窗、用 `isFoldable()` 硬判分支 | `>= 600vp` 主从常驻分栏；`< 600vp` 单栏 + 推栈/半模态 |
| **三类转场语义** `[three-ai-transitions]` | 同级页签/分段用 **Context**（`180–220ms` 交叉淡变）；进二级页用 **Drill**（`HdsNavigation` 推栈）；糯糯球进伴随页与图片放大用 **Continuity**（`MochiNodeBridge` 单节点 1:1 跟手 / `MediaLightboxOverlay`） | 所有切页无差别慢淡入、双实例叠层伪造糯糯飞跃致分身跳变 | 全屏任意时刻仅 1 个糯糯 `BuilderNode`；`reduceMotion` 统一降级 `120ms` 淡变 |
| **Tabs vs 分段控件** `[tabs-vs-segmented]` | `2–3` 个短词互斥切换（伴随 3 栏、动态/计划 2 栏、配对方式）用原生 `TabSegmentButtonV2` / `CapsuleSegmentButtonV2` | 分段器塞 `> 5` 项、标签折成两行、手写无滑块 `Row` 伪造选项卡 | 分段项 `2–5` 且单行零折行；夜间滑块 `#2C2D32` 亮于轨道 `#18181B` |
| **弹窗 vs 半模态** `[modal-vs-drawer]` | 不可逆短确认用居中确认框；属性浏览、筛选与多字段配置用底部 `.bindSheet`（`.systemMaterial`）；高危审批用平铺 `PaymentTicketCard` | 只读详情塞居中 Modal、`bindSheet` 内再弹表单 Modal、高危审批走 `SurfaceCard` | 破坏性确认带具体动宾按钮；高危审批 100% 走 `PaymentTicketCard` 一键直点 |
| **Popover vs 只读提示** `[popover-vs-tooltip]` | 含按钮、菜单项、复制或链接的浮层一律用点击触发的 `PopupV2` 或 `.bindMenu` | 在只读提示泡内塞可点击按钮导致移入消失或焦点不可达 | 含动作浮层均由点击稳定开启，支持点外部与返回手势关闭 |
| **Switch vs 勾选/向导** `[switch-vs-checkbox]` `[single-form-vs-stepper]` | 拨动即生效偏好用原生 `Toggle(Switch)`；需点提交才生效的多选用 `ChoiceGroup` / `ChipV2`；3–6 字段配对坚持**单页表单**而非多步向导 | 把 `Switch` 放进须点底部保存才生效的表单、保存失败静默无回滚 | `Switch` 即刻持久化，失败自动回滚并弹 `HdsSnackBar` |
| **Toast vs 持久通知** `[toast-vs-notification]` | 用户操作短回执（已复制、已同步）用原生 `HdsSnackBar`（`3–5s` 自消）；外部异步待办（新审批、待确认记忆、任务告警）持久驻留队列 / `miniBar` | 用 3 秒自动消失的 `HdsSnackBar` 承载待审批提醒、普通复制成功弹阻塞框 | 审批与待确认记忆在人工处理前持久可见 |
| **等待指示器** `[loading-state-selection]` | `< 300ms` 零转圈；`0.3–3s` 锁宽按钮内显 `LoadingProgress`；已知区块用等高占位；回复中显 `TypingPulseBubble`；长后台任务在伴随页显 `LiveIndeterminateBar` / `tnum` 进度 | 聊天流刷屏原始工具日志、按钮切加载态宽度收缩扯动邻项 | 按钮切 `submitting` 外框宽度 `0vp` 变化；聊天流零工具调用日志 |
| **小圆角标签分工** `[badge-chip-pill-tag]` | **Badge**（只读状态/计数，零点击态+`tnum`）；**Chip**（分类筛选，`ChipV2` 或恒宽胶囊）；**Pill**（高频动作胶囊）；**Tag**（待发附件/可移除标签） | 给只读 Badge 加 `.clickEffect` 假装按钮 | Badge 无按压缩放；Chip 选中态清晰且零边框宽跳变 |
| **三级空状态** `[empty-state-tiers]` | 整页空画布：克制图标 + 无句号短标题 + 1 句引导 + CTA；区块空态：`40vp` 图标井 + 短句；窄卡/侧栏：单行迷你态 | 窄卡片塞大插画长段落、筛选/搜索无结果只写「暂无数据」无重置按钮 | 分类筛选或搜索为空时提供「查看全部 / 清空搜索」一键恢复按钮 |
| **底色 / 细边 / 阴影** `[border-shadow-surface]` | 大分区靠底色面差；并排卡片/气泡/输入框靠 `0.65–1vp` 细边（白天轻空气影 `r:10, y:2`，夜间零阴影）；悬浮重投影仅留浮层/底栏 | 静态内嵌块叠粗框+大黑影、夜间靠黑阴影撑层次 | 夜间 `cardShadow` / `floatingShadow` 均为透明，靠表面提亮与细边分层 |
| **截断、续载与宽表** `[truncation-strategy-choice]` `[middle-truncation]` `[pagination-loadmore-infinite]` `[responsive-table-strategies]` `[sticky-vs-fixed]` | 标题/句子用**尾部省略**；带扩展名附件与成果文件名用**中部截断**（`FormatUtil.middleTruncate` 保首段与 `.ext`）；气泡内宽表**独立横滚** | 长文件名尾部省略吞掉扩展名、窄气泡把多列表格挤成单字竖条 | `242vp` 窄气泡 + 最大字号下 8 列表末列可横滑读全且纵滑顺畅滚聊天 |

---

## 4. 结合鸿蒙 API 26 技术栈的「细节打磨」规则（Curated Craft Rules）

1. **容器级查询替代设备判断 `[container-queries-card]`**：组件按自身容器实测宽度响应排版（`SurfaceCard` `>= 420vp` 双列键值、`FeedPage` `ContainerReader` `>= 600vp` 3 列瀑布流、聊天气泡按行内宽 `82%/88%` 传 `maxContentWidth`），严禁用 `isFoldable()` 或 `deviceType` 写布局分支。
2. **非对称进退场缓动 `[easing-asymmetric-exit]`**：统一走 `NuonuoMotion`——进场快启慢停（`200ms FastOutSlowIn` / 弹簧），退场缩短至 `110–140ms` 立即启动，**严禁**退场用 `Curve.EaseIn` 或 `Linear`；打字脉冲槽退场用 `TransitionEffect.IDENTITY` 零重叠交接流式消息。
3. **100% 可打断弹簧与 V2 同步提交 `[interruptible-motion]`**：伴随折展（`companionMorphProgress`）、底栏隐显与抽屉开关基于目标值 + 可打断弹簧（`springMotion` / `interpolatingSpring`），**严禁** `isAnimating` 锁点击；V2 显式动画必走 `NuonuoMotion.animateV2`（内含 `UIUtils.applySync`），仅变换 `translate/scale/opacity`；历史与常规列表首屏**零 stagger**。
4. **反比行高阶梯 `[line-height-balance]`**：字号越大行高比越紧（`HERO_SERIF 26/34 = 1.31×`、`CARD_SERIF 18/25 = 1.39×`、`BODY 15/23 = 1.53×`），随 `theme.fs()` 同步缩放。
5. **图标侧光学内边距与播放三角重心补偿 `[optical-button-padding]` `[optical-alignment]`**：纯文字胶囊保持约 `1:2` 纵横内边距；带单侧 Lucide 图标的胶囊将**图标侧水平内边距收窄 `2–4vp`**；圆形音频播放钮（`ChatAudioAttachmentCard`）在右向 `play` 三角态施加 `.translate({ x: 1.5 })`，`pause` 双竖线态归 `{ x: 0 }`。
6. **滚动感知渐隐与阴影安全边 `[edge-fade-scroll]`**：顶栏绑定 HDS `GRADIENT_BLUR` + `bindToScrollable`（顶端清晰、滚后渐隐）；横向滚动条（`ChatPendingAttachmentBar` 等）内留阴影安全边距（`CHAT_PENDING_MIN_EDGE_PAD_VP`）防投影与按压态被裁切。
7. **持久化单 `TextArea` 与三态动作键 `[composer-focus-expand]`**：主聊 `miniBar` 与侧聊 `ChatComposerBar` 全程复用同一 `TextArea` 节点防丢焦闪退；右侧动作键在固定圆钮内按「空草稿 `mic` → 有内容 `arrow_up` → 运行中 `square`」无抖动切换，输入与录音区零重复糯糯形象。
8. **空会话建议胶囊边界 `[suggested-prompts]`**：若启用空态建议词，严格限定新空白会话展示 `<= 3` 条可执行胶囊（2 行截断），发首条消息即收起，无数据时零空白占位。
9. **可逆动作 0ms 乐观更新与安全边界 `[optimistic-update]`**：置顶/归档、偏好 `Switch`、待确认记忆操作 0ms 乐观更新并在失败时回滚 + `HdsSnackBar` 提示；高危审批 `PaymentTicketCard` 与 `SurfaceCard` 提交**严禁**乐观跳过确认（HTTP `409` 静默刷新对齐决议）。
10. **刷新/筛选保留旧列表防塌陷 `[keep-previous-data-refetch]`**：分类切换与下拉刷新期间保留已渲染条目撑住高度；**多服隔离红线**：切换不同服务器或断开配对时必须**立即清空**旧服会话/消息/审批/伴随数据防串服泄露。
11. **低频可选配置按需折叠 `[progressive-disclosure]`**：手动连接页（如可选设备名称）与设置页首屏仅露 80% 核心项，低频可选项默认收拢为 `>= 48vp` 展开行并挂载 `NuonuoMotion.drawerRevealTransition`（有已填值或报错时自动展开）。
12. **相对时间与标签 `+N` 收敛 `[relative-time]` `[tag-overflow]`**：列表默认用 `FormatUtil.relativeTime`（开 `tnum`），详情提供精确时间；单行多标签超宽动态收敛为 `+N` 胶囊，不截出半截残字。

> **可选灵感参考（按需取用）**：`[thinking-tool-steps]`（后台工具轨迹收纳于伴随页 `活动` 可展开单行步骤 + `tnum` 耗时）、`[voice-input]`（长按降噪录音胶囊原地展开波形+双取消通道）、`[shared-element-continuity]`（`MochiNodeBridge` 单实例跨槽 1:1 跟手迁移）。

---

## 5. UI 交付与 `ui-review` 三轮自检清单（Pass/Fail Gate）

### Pass 1 · 基础规范与鸿蒙 API 26 红线（阻断级 P0/P1）
- [ ] **HDS-First 零手搓**：`HdsNavigation` / `HdsNavDestination`（`avoidLayoutSafeArea: true`，双态高对比标题栏）、3 栏 `HdsTabs` + `miniBar`、`HdsListItem` / `HdsListItemCard`、`HdsSideBar(Embed)` + `ContainerReader`（零 `isFoldable()` / `deviceType` 布局分支）。
- [ ] **安全与防崩红线**：高危审批 100% 走 `PaymentTicketCard`；`LazyColumnLayout` / `LazyVWaterFlowLayout` 未嵌套在 `Column` 下；受保护资源走 30s `resource-ticket`；`hilog` 零凭据打印。
- [ ] **对比度、暗色与色盲冗余**：浅色（含 `#F0F0F0` 聊天画布与 6 色用户泡）与夜间 OLED（`#000000` 画布、`#F4F4F5` 纯白底栏激活、零黑影逐级提亮）文字 `>= 4.5:1`、控件边界 `>= 3:1`；状态兼具差异化单文件 Lucide SVG（`supportSvg2(false)` + `.fillColor(token)`）与短文字。
- [ ] **防溢出、0 CLS 与大字号/热区**：`Row` 动态文本配 `layoutWeight(1)` + 右控件 `flexShrink(0)`；动态数字全开 `TABULAR_NUMS`；状态按钮与选中胶囊切换 `0vp` 横跳；媒体预留尺寸 `0vp` CLS；触控热区 `>= 48×48vp`、间距 `>= 8vp`；`1.28x` 最大字号下 `minHeight` 自适应零切字。

### Pass 2 · 组件选型与细节打磨（体验级 P2）
- [ ] **控件职责准确**：`2–3` 短词互斥用 `TabSegmentButtonV2`；即时偏好用 `Toggle(Switch)`（失败回滚+提示）；短回执用 `HdsSnackBar` 而异步待办持久驻留；筛选/搜索无结果提供一键重置按钮；长期记忆删除具备防误触保护；渐进披露 `<= 2` 层。
- [ ] **动效、输入与光学细节**：进场 `200ms` / 退场 `110–140ms` 非对称可打断（零 `EaseIn` / `Linear`），`reduceMotion` 降级 `120ms` 淡变并保留进度条运转；单层输入条复用同一 `TextArea` 且零重复糯糯形象；长文件名接入 `FormatUtil.middleTruncate`；单侧图标胶囊收窄 `2–4vp`、音频 `play` 三角右偏 `+1.5vp`。

### Pass 3 · 去 AI 味终审扫尾（收口必检）
- [ ] **锚边按钮序**：右对齐左轻右重、左对齐左重右轻、竖排上重下轻，单组实心 Primary `<= 1`。
- [ ] **零装饰噪音**：零左侧 `3–4vp` 彩色高亮竖条（Markdown `blockquote` 除外）、零多层重框套娃卡、零静态外卡假按压态、零 `Canvas` 常规图标与装饰 Emoji。
- [ ] **工具级干净文案**：零模型套话与卖萌口语，标题/按钮/单句提示末尾零中文句号 `。`，确认按钮皆为具体「动词 + 对象」，报错保留输入并由主按钮承接重试。
