# Implementation Plan：鸿蒙端 UI 动效体系与全站交互精修

## 执行前检查（Gate）

- 等待用户明确批准规划摘要后再运行 `python3 .trellis/scripts/task.py start .trellis/tasks/12-04-harmony-ui-motion-system`。
- 严格遵循 `AGENTS.md`：ArkUI V2 装饰器、零 `any`/`unknown`、`build-profile.json5` 保持 `"signingConfigs": []`。

---

## 实施清单（按依赖顺序分 5 阶段）

### Phase 1：动效与触觉底座 + 修复高危缺陷
1. **权限配置**：编辑 `entry/src/main/module.json5`，在 `requestPermissions` 追加 `{ "name": "ohos.permission.VIBRATE" }`。
2. **新建 `entry/src/main/ets/shared/theme/NuonuoMotion.ets`**：
   - 实现统一弹簧/缓动令牌（`SPRING_SNAPPY`、`SPRING_SMOOTH`、`SPRING_GENTLE`、`DURATION_ENTER`、`DURATION_EXIT`）；
   - 实现 `clickCard`、`clickButton`、`clickIcon`、`horizontalSwitchTransition`、`drawerRevealTransition`、`floatingButtonTransition`、`liveMessageTransition`、`haptic` 纯函数与硬件安全封装。
3. **修复既有 `Curve.EaseIn` 与 `reduceMotion` 缺口**：
   - `entry/src/main/ets/features/shell/NuonuoDockViews.ets`：替换第 83/543 行 `Curve.EaseIn` 为 `NuonuoMotion` 统一退场，统一 15 处硬编码弹簧曲线，为第 772/823 行语音/发送按钮过渡补齐 `reduceMotion` 适配，在长按启动/取消录音与发送消息处接入 `NuonuoMotion.haptic('soft' | 'warning')`。
   - `entry/src/main/ets/features/shell/NuonuoShell.ets`：第 1159/1180/1197 行 3 个主 Tab 位移动画补齐 `reduceMotion` 分支与统一令牌。

### Phase 2：聊天对话流微动效与打字脉动
4. **新建 `entry/src/main/ets/shared/components/TypingPulseBubble.ets`**：
   - 3 点柔和相位波浪脉动组件，支持 `@ComponentActive` / `@ComponentInactive` 自动挂起与 `reduceMotion` 静态降级。
5. **更新 `entry/src/main/ets/features/chat/ChatBubbleRow.ets`、`ChatPage.ets`、`SideChatPage.ets`**：
   - 替换静止 3 点打字气泡为 `TypingPulseBubble`；
   - 修复回到底部 `↓` 按钮（`ChatPage.ets:538` / `SideChatPage.ets:407`）缺失 `reduceMotion` 的问题（使用 `NuonuoMotion.floatingButtonTransition`）；
   - 仅对实时新发出/新到达单条气泡启用 `liveMessageTransition`（历史加载与切会话 0 动效）；
   - 为 `ChatBubbleRow` 附件胶囊补充 `NuonuoMotion.clickIcon`。
6. **更新 `entry/src/main/ets/shared/components/PaymentTicketCard.ets` 与 `SurfaceCard.ets`**：
   - 审批卡主/次/拒绝按钮统一 `.clickEffect(NuonuoMotion.clickButton(...))`，点击确认触发 `haptic('confirm')`、拒绝触发 `haptic('warning')`；
   - 审批卡容器挂载平滑出入场淡变；`SurfaceCard` 的选项芯片/动作按钮补充 `.clickEffect`。

### Phase 3：伴随页、活动详情与动态/计划交互平滑化
7. **更新 `entry/src/main/ets/features/companion/CompanionSheet.ets`**：
   - 记录 `tabSwitchDir`（`idx >= prev ? 1 : -1`），为 `活动 / 浏览器 / 它是谁` 3 栏包裹 `NuonuoMotion.horizontalSwitchTransition`；
   - 为活动卡片、关闭按钮 `×`、待确认记忆操作按钮添加对应 `.clickEffect`；
   - 为待确认记忆就地编辑区补齐 `drawerRevealTransition`。
8. **更新 `entry/src/main/ets/features/companion/ActivityDetailViews.ets`**：
   - 「查看思考与消耗」抽屉补齐 `drawerRevealTransition`，右侧单一 `chevron_down` 图标绑定 `.rotate({ angle: this.traceExpanded ? 180 : 0 })` + `SPRING_SNAPPY`；
   - 步骤行、停止/重试按钮、产物胶囊、复制按钮补齐 `.clickEffect`。
9. **更新 `entry/src/main/ets/features/feed/FeedPage.ets` 与 `features/progress/ProgressPage.ets`**：
   - 二级分段切换（动态/归档、目标/点子）按切换方向补齐 `horizontalSwitchTransition`；
   - 筛选胶囊、简报卡片、目标卡片、点子按钮补充 `.clickEffect` 与柔和选中色值过渡，点子卡片移除补齐离场淡出。

### Phase 4：`MochiMascot` 原生呼吸与 `WelcomeView` 首屏编排
10. **更新 `entry/src/main/ets/shared/components/MochiMascot.ets`**：
    - 移除 JS `setInterval`，改为 `animateTo({ iterations: -1, playMode: PlayMode.Alternate })` 原生平滑纵横微呼吸，非活跃/静态态/`reduceMotion` 以 `iterations: 1` 平滑归零。
11. **更新 `entry/src/main/ets/features/welcome/WelcomeView.ets`**：
    - 实现 3 拍克制编排入场（0ms Mochi 徽章 → 70ms 衬线欢迎语 → 130ms 底部按钮组，全过程按钮可立即点击；`reduceMotion` 折叠为 120ms 纯淡入）；
    - 主/次按钮添加 `clickButton`，扫码配对成功接入 `haptic('success')`。

### Phase 5：测试、Spec 同步与实机体验验收
12. **单测**：新增 `entry/src/ohosTest/ets/test/NuonuoMotion.test.ets` 覆盖 `reduceMotion = false/true` 下全部令牌工厂契约。
13. **构建与静态门禁**：
    - `hvigorw assembleHap --no-daemon` 零错误；
    - 静态检查：`Curve.EaseIn` 计数为 0、`any`/`unknown` 计数为 0、`signingConfigs: []`。
14. **Pura X Max 模拟器实机 Feel-Check**：
    - `hdc install -r` 安装并逐项验证：伴随页 3 栏切换、活动详情「思考与消耗」展开与箭头旋转、返回按钮无遮挡、动态/计划分段切换、主 Tab 切换、设置中开启/关闭「减弱动效」前后对比、`hilog` 零异常。
15. **同步更新 `.trellis/spec/arkui/layout-and-theme.md` 与 `directory-structure.md`** 登记 `NuonuoMotion.ets` 与 `TypingPulseBubble.ets`。

---

## 高风险文件与回滚点

- `NuonuoShell.ets` & `NuonuoDockViews.ets`：涉及 `HdsTabs.miniBar` 持久化 `ComponentContent` 与一镜到底，严禁修改 `MochiNodeBridge` 坐标测量及 `mochiFlightVisible` / `HitTestMode.None` 防遮挡逻辑。
- `ChatPage.ets` & `SideChatPage.ets`：严禁破坏「切会话无动画瞬时滚底 + 120ms 遮罩渐显」及「浮动回底按钮外层 `.transition` / 内层 `.stateStyles` 分离」。
