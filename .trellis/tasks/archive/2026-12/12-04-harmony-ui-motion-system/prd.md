# PRD：鸿蒙端 UI 动效体系建设与全站交互精修

> 任务目录：`12-04-harmony-ui-motion-system` · 分支：`feat/v2-hds-redesign`
> 选定方案：**方案 A（克制顺滑全站基建 + 关键亮点）**
> 基准真相：[`design-system/nuonuo-harmony/MASTER.md`](../../../design-system/nuonuo-harmony/MASTER.md)、UI/UX Pro Max（`pro-rules.md` / `ux` 准则）、Emil 动效审计准则（`AUDIT.md` + `choreograph`）、HarmonyOS NEXT API 26 引力弹簧与触觉体系。

## 1. 目标与用户价值

在严格维持「清透瓷白 × Muse 人情味 × Grok OLED 夜间静守」视觉克制的前提下，将 `nuonuo-harmony` 零散分布在 6 个文件中的局部动画升级为全站统一、物理连续、可中断、100% 尊重减弱动效（`reduceMotion`）的 HarmonyOS 原生动效体系，消除其余 19 个页面与组件的 0ms 瞬切与无按压反馈割裂感，同时保障高频操作（聊天浏览、切会话、列表滚动）零拖慢。

## 2. 需求与缺陷收敛（含真实代码锚点）

### R1. 统一动效与触觉令牌底座（`shared/theme/NuonuoMotion.ets`）
- **问题现状**：全仓 25 个 UI 文件仅 6 个含动效，15+ 处曲线参数分散硬编码（`springMotion(0.28, 0.80)` / `(0.26, 0.78)` / `(0.28, 0.82)`、`FastOutSlowIn` 180–260ms）；[NuonuoDockViews.ets:83](../../../entry/src/main/ets/features/shell/NuonuoDockViews.ets#L83) 与 [NuonuoDockViews.ets:543](../../../entry/src/main/ets/features/shell/NuonuoDockViews.ets#L543) 退场误用 `Curve.EaseIn`。
- **需求**：
  1. 新建 `entry/src/main/ets/shared/theme/NuonuoMotion.ets`，收敛 5 组共享弹簧/缓动令牌与工厂方法（`clickCard`/`clickButton`/`clickIcon`、`horizontalSwitchTransition`、`drawerRevealTransition`、`floatingButtonTransition`、`liveMessageTransition`）。
  2. 清除全仓全部 `Curve.EaseIn` 退场用法，统一改为利落 `FastOutSlowIn` / 弹簧退场（退场短于进场）。
  3. 封装 `@kit.SensorServiceKit` `vibrator` 轻触觉反馈助手 `NuonuoMotion.haptic()`（在 `entry/src/main/module.json5` 补充 `ohos.permission.VIBRATE`，调用前经 `isSupportEffectSync` 校验并使用 `usage: 'touch'` + `try/catch` 安全降级），仅接入 4 个高价值动作节点：长按启动/取消语音、高危审批撕票卡确认/拒绝、发送消息、扫码配对成功。

### R2. 全仓 `session.reduceMotion` 100% 合规覆盖
- **问题现状**：[NuonuoShell.ets:1159/1180/1197](../../../entry/src/main/ets/features/shell/NuonuoShell.ets#L1159-L1197)（主 Tab 切换位移）、[ChatPage.ets:538-542](../../../entry/src/main/ets/features/chat/ChatPage.ets#L538-L542) / [SideChatPage.ets:407-411](../../../entry/src/main/ets/features/chat/SideChatPage.ets#L407-L411)（回到底部钮 `scale + translate`）、[NuonuoDockViews.ets:772/823](../../../entry/src/main/ets/features/shell/NuonuoDockViews.ets#L772-L826)（语音/发送钮缩放切换）未响应 `session.reduceMotion`。
- **需求**：全仓所有位移动效、缩放动效、打字脉动、呼吸与编排入场均读取 `session.reduceMotion`；开启时折叠位移/缩放/循环动画，保留 120ms 柔和透明度过渡（不剥夺状态反馈）并将 `.clickEffect` 置为 `null`。

### R3. 全站 API 26 原生 `.clickEffect` 无抖动按压回弹
- **问题现状**：全仓 0 处使用 HarmonyOS 原生 `.clickEffect()`，静态尺寸卡片、步骤行、审批按钮、生成式卡片按钮、欢迎页主次按钮、动态/计划按钮点击无按下回弹。
- **需求**：使用 `NuonuoMotion.clickCard` / `clickButton` / `clickIcon` 为静态尺寸交互元素统一补齐物理回弹（严禁与自定义 `.stateStyles({ pressed: scale })` 重复叠加，严禁挂在动态变尺寸容器上，符合官方文档边界）。

### R4. 消除核心状态硬跳变（伴随页、活动详情、聊天、动态与计划）
- **伴随页与活动详情**：
  - [CompanionSheet.ets:872-878](../../../entry/src/main/ets/features/companion/CompanionSheet.ets#L872-L878)：`活动 / 浏览器 / 它是谁` 3 栏按切换方向做平滑可中断 crossfade（≤ 200ms）；
  - [ActivityDetailViews.ets:364-412](../../../entry/src/main/ets/features/companion/ActivityDetailViews.ets#L364-L412)：「查看思考与消耗」折叠抽屉改为平滑展开过渡，右侧单一 `chevron_down` 图标随 `traceExpanded` 弹性旋转 `0° ↔ 180°`；
  - `CompanionSheet` 待确认记忆就地编辑面板展开/收起补齐 `drawerRevealTransition`。
- **聊天对话流**：
  - [ChatPage.ets:400-419](../../../entry/src/main/ets/features/chat/ChatPage.ets#L400-L419) & `SideChatPage`：将静止的 3 点打字气泡升级为柔和相位波浪脉动组件 `TypingPulseBubble`（内置 `@ComponentActive`/`@ComponentInactive` 生命周期暂停与 `reduceMotion` 静态降级）；
  - [ChatBubbleRow.ets](../../../entry/src/main/ets/features/chat/ChatBubbleRow.ets)：仅为**实时新发出/新到达的单条消息**提供极克制的 ≤ 180ms 轻上浮（6vp）+ 淡入过渡；切会话、首次加载历史消息、滚动复用池严格保持 0 动效，不破坏瞬时滚底体验。
  - [PaymentTicketCard.ets](../../../entry/src/main/ets/shared/components/PaymentTicketCard.ets) & `SurfaceCard.ets`：审批卡入场/离场平滑淡变、按钮统一按压回弹与审批提交态柔和过渡。
- **动态与计划**：
  - [FeedPage.ets:522-580](../../../entry/src/main/ets/features/feed/FeedPage.ets#L522-L580) & [ProgressPage.ets:546-647](../../../entry/src/main/ets/features/progress/ProgressPage.ets#L546-L647)：二级分段切换（动态/归档、目标/点子）平滑 crossfade，筛选胶囊选中态色值过渡与目标进度条原生平滑变化，点子卡片「暂不考虑」离场平滑淡出。

### R5. `MochiMascot` 原生呼吸优化与 `WelcomeView` 首屏克制编排
- [MochiMascot.ets:59-69 & 148-155](../../../entry/src/main/ets/shared/components/MochiMascot.ets#L59-L69)：移除 JS `setInterval` 定时器轮询，改用 ArkUI 原生持续往返动画（`iterations: -1, playMode: PlayMode.Alternate`）+ 极细微大福纵横弹性呼吸（`scaleX: 1.035, scaleY: 0.985`），继续严格遵守 `IDLE`/`SLEEP` 零光晕节点与 `@ComponentActive`/`@ComponentInactive` 挂起规则。
- [WelcomeView.ets:104-175](../../../entry/src/main/ets/features/welcome/WelcomeView.ets#L104-L175)：冷启动欢迎页（rare / first-time 场景）加入一次克制 3 拍编排入场（Mochi 徽章 Lead → 衬线欢迎语 Support → 底部按钮组 Support，总时长 ≤ 440ms，不阻塞按钮立即点击；`reduceMotion` 时整体 120ms 纯淡入）。

## 3. 明确不做（Out of Scope）

- 不改造已验证 0px 跳变的 `MochiNodeBridge` 一镜到底核心迁移机制与手势物理参数（仅复用统一常量）；
- 不给聊天历史消息列表、动态流卡片、计划目标卡片、设置列表、活动列表首屏加载添加 stagger 阶梯入场动画；
- 不新增第三方动效库（如 Lottie）或修改服务端协议；
- 不对所有普通点击滥用震动（严格限定上述 4 类关键动作节点）。

## 4. 验收标准（Acceptance Criteria）

- [ ] **AC1（Token 与零反模式）**：新增 `NuonuoMotion.ets`，全仓 `grep "Curve.EaseIn\b"` 结果为 0，现有零散曲线收敛到共享令牌；
- [ ] **AC2（减弱动效合规）**：全仓所有新增及既有动效均接入 `session.reduceMotion`，开启「减弱动效」后无位移/缩放/呼吸/打字脉动，且保留 120ms 柔和状态淡变；
- [ ] **AC3（触控与触感）**：核心静态尺寸按钮/卡片统一接入原生 `.clickEffect`（无与 `.stateStyles` 冲突、无点击闪烁、无布局抖动）；`module.json5` 声明 `ohos.permission.VIBRATE`，4 个关键动作接入 `NuonuoMotion.haptic()` 且在无马达环境零异常；
- [ ] **AC4（平滑状态切换与生命力）**：伴随页 3 栏切换、活动详情「思考与消耗」抽屉与箭头 180° 旋转、动态/计划分段切换、聊天 3 点波浪打字气泡与实时新消息轻入场、`MochiMascot` 原生呼吸、`WelcomeView` 首屏编排均按设计生效，切会话保持瞬时滚底无长滚；
- [ ] **AC5（构建、单测与真机验证）**：`hvigorw assembleHap --no-daemon` 零错误，零 `any`/`unknown`，`build-profile.json5` 保持 `"signingConfigs": []`；Pura X Max 模拟器实机验证 L1/L2/L3 伴随页、返回键、Tab 切换、抽屉展开、减弱动效开关，全程 `hilog` 零 JS/StateMgmt 异常。
