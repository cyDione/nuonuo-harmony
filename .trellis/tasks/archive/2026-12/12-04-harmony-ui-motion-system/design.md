# Design：鸿蒙端 UI 动效体系与编排设计（API 26 HDS-First）

## 1. 架构与模块边界

新增统一动效与触觉模块 **`entry/src/main/ets/shared/theme/NuonuoMotion.ets`**，位于 `shared/theme/` 层（与 `NuonuoTheme.ets`、`HdsThemeHelper.ets` 并列），严格遵守单向依赖：`features/*` & `shared/components/*` → `shared/theme/NuonuoMotion.ets`（零反向依赖 `core/store`）。

- **独立可测性**：`NuonuoMotion` 所有曲线工厂与过渡构造均为纯函数（接收 `reduceMotion: boolean`），可在 `@ohos/hypium` 单测中无 UI 依赖验证。
- **硬件解耦**：`NuonuoMotion.haptic()` 内部使用 `@kit.SensorServiceKit` `vibrator` + `vibrator.isSupportEffectSync(effectId)` + `try/catch`，模拟器或无线性马达设备静默降级，绝不抛错。

---

## 2. 动效令牌契约（`NuonuoMotion`）

| Token / 工厂 | 正常模式（API 26 原生参数） | `reduceMotion = true` | 适用场景 |
| :--- | :--- | :--- | :--- |
| `SPRING_SNAPPY` | `curves.springMotion(0.26, 0.82)` | `{ duration: 120, curve: Curve.EaseOut }` | 按钮微按压、图标旋转、选中态色变、胶囊切换 |
| `SPRING_SMOOTH` | `curves.springMotion(0.32, 0.86)` | `{ duration: 120, curve: Curve.EaseOut }` | 伴随页 3 栏、动态/计划分段、折叠抽屉展开 |
| `SPRING_GENTLE` | `curves.springMotion(0.38, 0.88)` | `{ duration: 120, curve: Curve.EaseOut }` | 首屏欢迎编排、实时新消息气泡轻入场 |
| `DURATION_EXIT` | `110ms` · `Curve.FastOutSlowIn` | `90ms` · `Curve.EaseOut` | 非对称退场（彻底取代全仓 `Curve.EaseIn`） |
| `DURATION_ENTER` | `200ms` · `Curve.FastOutSlowIn` | `120ms` · `Curve.EaseOut` | 常规内容进场与标题切换 |
| `clickCard(rm)` | `{ level: ClickEffectLevel.LIGHT, scale: 0.975 }` | `null` | 活动卡片、步骤行、动态简报卡、目标/点子卡片 |
| `clickButton(rm)` | `{ level: ClickEffectLevel.LIGHT, scale: 0.95 }` | `null` | 主/次胶囊按钮、审批操作钮、Surface 动作钮 |
| `clickIcon(rm)` | `{ level: ClickEffectLevel.MIDDLE, scale: 0.92 }` | `null` | 伴随页关闭钮 `×`、复制小胶囊、紧凑图标钮 |

### 触觉反馈矩阵（克制预算：全站仅 4 类节点）

| 语义枚举 | HarmonyOS 预置 `effectId` | `usage` | 触发时机 |
| :--- | :--- | :--- | :--- |
| `'soft'` | `vibrator.HapticFeedback.EFFECT_SOFT` | `'touch'` | 发送消息、长按糯糯进入降噪录音 |
| `'confirm'` | `vibrator.HapticFeedback.EFFECT_HARD` | `'touch'` | 高危审批撕票卡确认执行（同意这一次 / 本任务 / 始终） |
| `'success'` | `vibrator.HapticFeedback.EFFECT_NOTICE_SUCCESS` | `'touch'` | 扫码配对成功、审批提交成功 |
| `'warning'` | `vibrator.HapticFeedback.EFFECT_NOTICE_WARNING` | `'touch'` | 拒绝高危审批、上滑取消录音 |

> 权限要求：`entry/src/main/module.json5` 新增 `{ "name": "ohos.permission.VIBRATE" }`（normal 权限，无需运行时弹窗授权）。

---

## 3. 编排时间线（Choreography）

### 3.1 冷启动欢迎页首次入场（`WelcomeView.ets`，Rare / First-Time）

| Element | Role | Starts | Duration / Curve | Motion | Relationship |
| :--- | :--- | :--- | :--- | :--- | :--- |
| Mochi 瓷白圆章（104×104） | Lead | 0ms | `SPRING_GENTLE` | opacity 0→1 + scale 0.92→1 + translateY 10→0 | — |
| 衬线欢迎语 + 副标题 | Support | 70ms | `SPRING_GENTLE` | opacity 0→1 + translateY 8→0 | Overlaps Lead |
| 底部配对操作按钮组 | Support | 130ms | `SPRING_GENTLE` | opacity 0→1 + translateY 6→0 | Overlaps Title（始终可立即点击） |
| 顶部导航与背景画布 | Static | — | — | 不动 | Static |

- `reduceMotion = true`：折叠全部延迟与位移，3 组同步 120ms 纯淡入。

### 3.2 伴随页 3 栏 & 动态/计划分段切换（`CompanionSheet` / `FeedPage` / `ProgressPage`）

| Element | Role | Starts | Duration / Curve | Motion | Relationship |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `TabSegmentButtonV2` 滑块 | Lead | 0ms | HDS 原生动画 | 胶囊底块横向滑移 | — |
| 退场视图 | Support | 0ms | 100ms `FastOutSlowIn` | opacity 1→0 + translateX `-dir * 8vp` | Together with 滑块 |
| 进场视图 | Lead | 30ms | 200ms `FastOutSlowIn` | opacity 0→1 + translateX `dir * 12vp` | Overlaps 退场 |
| 外层容器与顶栏 | Static | — | — | 不动 | Static |

### 3.3 活动详情「思考与消耗」折叠抽屉（`ActivityDetailViews.ets`）

| Element | Role | Starts | Duration / Curve | Motion | Relationship |
| :--- | :--- | :--- | :--- | :--- | :--- |
| 右侧 `chevron_down` 图标 | Support | 0ms | `SPRING_SNAPPY` | `rotate({ angle: traceExpanded ? 180 : 0 })` | Together |
| 抽屉内容区（用量 + 思考卡片） | Lead | 0ms | `drawerRevealTransition`（200ms 进 / 110ms 出） | opacity + translateY `-6vp` + scale `0.98` | Together |
| 卡片外框与上方时间线 | Static | — | — | 自然重排，不额外动画化 `height` | Static |

### 3.4 聊天实时新消息 & 打字指示（`ChatPage.ets` / `SideChatPage.ets` / `ChatBubbleRow.ets`）

- **实时新消息判定边界**：`ChatPage` / `SideChatPage` 在会话加载或切换完成时记录当前 `lastSeenMessageIds`（或 `liveAnimEnabledAfterTs`），**仅对 `createdAt > conversationLoadedAt` 或 `id.startsWith('local_')` / `id.startsWith('stream_')` 的新到达单条气泡启用 `liveMessageTransition`（opacity 0→1 + translateY 6→0 + scale 0.98→1，≤ 180ms）**。历史消息、切换会话、上拉加载旧消息均 0 动效，绝不与瞬时滚底（`animation: false`）冲突。
- **3 点打字脉动（`TypingPulseBubble`）**：抽成独立 `@ComponentV2` 组件（`shared/components/TypingPulseBubble.ets`），使用 3 个 `Circle` + 原生往返透明/缩放动画（相位错开 140ms，周期 540ms，`PlayMode.Alternate`），挂载 `@ComponentActive` / `@ComponentInactive` 自动启停；`reduceMotion` 时呈现柔和静态 3 点。

### 3.5 `MochiMascot` 原生呼吸优化（`MochiMascot.ets`）

- 移除 `setInterval` 定时器；改为在 `syncBreathLoop()` 中通过 `this.getUIContext().animateTo({ duration, curve: Curve.EaseInOut, iterations: -1, playMode: PlayMode.Alternate }, () => { this.breathPhase = true; })` 驱动 GPU 层持续呼吸（`scale: { x: 1.035, y: 0.985 }`），切回 `IDLE`/`SLEEP` 或触发 `@ComponentInactive` / `reduceMotion` 时通过单次 `animateTo({ duration: 180, curve: Curve.EaseOut, iterations: 1 }, () => { this.breathPhase = false; })` 平滑复位至 `{ x: 1, y: 1 }`，0 JS 定时开销且可随时无跳变中断！

---

## 4. 刻意不动的元素清单（What Doesn't Move, and Why）

1. **聊天历史消息列表 & 切会话内容**：高频核心操作，已采用瞬时滚底 + 120ms 整体防闪渐显，绝不加单条气泡 stagger 拖慢阅读。
2. **动态流 / 成果归档 / 计划目标 / 活动列表首屏卡片**：`One entrance per container` 与高频访问原则，由外层 Tab/Sheet 承载转场，卡片本身不加逐条入场延迟。
3. **设置项列表（`HdsListItem` / `HdsListItemCard`）**：沿用 HDS API 26 原生多态按压与聚焦动效，不叠手写动效。
4. **`HdsTabs.miniBar` 已有 `.stateStyles` 按钮与回到底部按钮**：已有 C++ 原生按压态，不叠加 `.clickEffect` 防止双重缩放闪烁。
5. **伴随页 `MochiNodeBridge` 一镜到底飞行层**：保持既有实测 0px 跳变的 `NodeController` + `interpolatingSpring` + `HitTestMode.None`/`Visibility.None` 方案不变。

---

## 5. 兼容性、风险与回滚要点

- **动态尺寸组件禁用 `.clickEffect`**：遵循 HarmonyOS 官方文档，动态展开的卡片容器（如带内联编辑器的待确认记忆卡外框）绝不挂 `.clickEffect`，仅挂在其内部的固定尺寸按钮上。
- **`MochiMascot` 呼吸中断重置**：`animateTo` 的 `iterations: -1` 必须确保在 `IDLE`/`SLEEP`、`reduceMotion = true`、`@ComponentInactive` 时显式以 `iterations: 1` 重置状态，防止后台空转耗电或切回后定格在变形状态。
- **回滚隔离**：所有动效参数与触觉集中在 `NuonuoMotion.ets`，若某类设备出现异常可一键调整令牌或降级，零业务逻辑耦合。
