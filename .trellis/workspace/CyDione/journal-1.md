# Journal - CyDione (Part 1)

> AI development session journal
> Started: 2026-12-02

---



## Session 1: HDS 原生一镜到底、底栏与聊天体验精修
<!-- trellis-session: v=2 fp=8f9d8bf77c469ac5 -->

**Date**: 2026-12-04
**Task**: HDS 原生一镜到底、底栏与聊天体验精修
**Branch**: `feat/v2-hds-redesign`

### Summary

完成 Figma v27 视觉对齐、HdsTabs miniBar 原生输入/语音、展开态平滑动效，以及基于 HarmonyOS NodeController+BuilderNode 的单实例 1:1 跟手糯糯一镜到底、防闪烁标题栏、瞬时滚底与浮动回到底部按钮。

### Main Changes

- 新增 MochiNodeBridge（1 个 BuilderNode + 8 个 1:1 MochiSlotController），实现底栏 miniBar ↔ 飞行层 ↔ CompanionSheet 顶栏唯一糯糯节点的 1:1 跟手一镜到底，零双身零跳变
- 发现并修复 HdsTabs.miniBar C++ 水平 translate 导致 ComponentUtils 与 getPositionToWindow 坐标左偏问题，统一切换为 FrameNode.getPositionToWindowWithTransform()
- 将 HdsNavigation 标题栏抽离至持久 ComponentContent（NuonuoTitleBarHost + TitleBarState），消除左上角 ThreadCapsule 点击闪烁与漏弹问题
- ChatPage / SideChatPage 切会话改用无动画瞬时滚底+120ms 渐显，新增外层 transition 与内层 Button 分离的防闪烁浮动回到底部（↓）按钮
- 同步沉淀 API 26 HDS 与 NodeController 契约至 .trellis/spec/arkui/layout-and-theme.md、directory-structure.md 与 core/network-and-sse.md

### Git Commits

| Hash | Message |
|------|---------|
| `d194363` | feat(ui): align porcelain daylight, serif typography, grouped cards, and 8 screens with Figma v27 |
| `b0a150f` | fix(ui): native HDS miniBar glass, concentric list press states, and copy cleanup |
| `50cffb5` | feat(chat): embed live TextInput in native HdsTabs miniBar with long-press voice |
| `24ccde2` | feat(shell): smooth tab transitions, animated unfolded dock, and synced split-bar width |
| `02de7d8` | feat(shell,chat): native NodeController 1:1 Mochi morph, flicker-free titlebar, instant thread jump, and scroll-to-bottom button |

### Testing

- [OK] hvigorw assembleHap --no-daemon 编译零错误，build-profile.json5 保持 signingConfigs: []
- [OK] Pura X Max 模拟器实机联调（hdc install -r 连接 10.0.0.117:7420）：hilog 零 JS/StateMgmt 异常，逐帧截屏验证聊天态/动态折叠球上滑与下拉 0px 跳变
- [OK] 最新无签名包（SHA-256 3aadd6ba...）已同步至 smb://10.0.0.11/cydione 并校验一致

### Status

[OK] **Completed**

### Next Steps

- 将活动详情步骤时间线解析与卡片摘要清洗下沉至 nuonuo 后端 /v1/tickets*，客户端按 GET /v1/hello features 能力协商消费并精简前端解析逻辑


## Session 2: 切换消费服务端活动时间线并修复活动页返回按钮遮挡
<!-- trellis-session: v=2 fp=d25e3424cd1a8d42 -->

**Date**: 2026-12-04
**Task**: 切换消费服务端活动时间线并修复活动页返回按钮遮挡
**Branch**: `feat/v2-hds-redesign`

### Summary

鸿蒙端按 tickets.timeline 能力协商直读服务端活动摘要与步骤时间线，精简 ActivityTimeline.ets 重复解析逻辑；修复 #nuonuo_mochi_flight_layer 子 NodeContainer 拦截伴随页二级页返回按钮点击的问题。

### Main Changes

- Models.ets 与 ActivityTimeline.ets 切换为优先直读服务端 cardSummary/steps/thoughts/summaryHeadline，仅保留旧服极简降级
- NuonuoShell.ets 为 NodeContainer(flight) 加 HitTestMode.None 并在着陆迁出后切为 Visibility.None，彻底消除返回按钮左半边至中心死区
- 更新 ActivityTimeline.test.ets 与 .trellis/spec（arkui/layout-and-theme.md、core/network-and-sse.md）

### Git Commits

| Hash | Message |
|------|---------|
| `bebdb80` | feat(companion,shell): consume server tickets.timeline and fix flight layer blocking back button |

### Testing

- [OK] hvigorw assembleHap --no-daemon 编译零错误，build-profile.json5 保持 signingConfigs: []
- [OK] Pura X Max 模拟器实机验证：直连服务端渲染步骤时间线成功，且返回按钮左边缘与正中心点击一次即返回

### Status

[OK] **Completed**


## Session 3: HarmonyOS API 26 Motion System & Calm Chronological Activity Trace
<!-- trellis-session: v=2 fp=94f2ab9712d96787 -->

**Date**: 2026-12-04
**Task**: HarmonyOS API 26 Motion System & Calm Chronological Activity Trace
**Branch**: `feat/v2-hds-redesign`

### Summary

Built NuonuoMotion API 26 token system with reduceMotion, ClickEffect, UIUtils.applySync V2 animation primitives, real-time SSE activity updates, and zero-bounce chronological downward tool timeline with parallel detached job tracking and internal IPC filtering.

### Git Commits

| Hash | Message |
|------|---------|
| `3d75a16` | feat(motion,companion): build API 26 motion system and calm chronological live activity trace |

### Status

[OK] **Completed**


## Session 4: HDS MiniBar Stretch, Conversation Stop, Mochi Voice Hold & Zero-Jump Tab Capsule
<!-- trellis-session: v=2 fp=03fc7a376e2d0b20 -->

**Date**: 2026-12-04
**Task**: HDS MiniBar Stretch, Conversation Stop, Mochi Voice Hold & Zero-Jump Tab Capsule
**Branch**: `feat/v2-hds-redesign`

### Summary

Extended native HdsTabs miniBar composer to right screen edge with focus stretch, added 1:1 40vp Mochi-matched conversation stop button with graceful fallback, moved hold-to-record voice input onto Mochi to preserve native TextInput context menu, and eliminated tab capsule jumps when switching from Chat to Feed/Plan.

### Git Commits

| Hash | Message |
|------|---------|
| `ee620a7` | feat(shell,chat): unify HDS miniBar composer, conversation stop, Mochi voice hold, and zero-jump tab switches |

### Status

[OK] **Completed**


## Session 5: UI Notes 规范建制与全站三轮闭环精修
<!-- trellis-session: v=2 fp=154ef3609b807f9d -->

**Date**: 2026-12-10
**Task**: UI Notes 规范建制与全站三轮闭环精修
**Branch**: `feat/v2-hds-redesign`

### Summary

全局安装 jz0ojiang/ui-notes-skills，结合鸿蒙 API 26 HDS-First 体系建立可逐条检查的 UI-SPEC.md，统筹三路 AGY Neon Extra High 并行完成全站零横跳锁宽、48vp 热区、大字号弹性、码点安全中部截断、三级空态与去 AI 味精修，并通过 assembleHap 与单测验收。

### Main Changes

- 新增 design-system/nuonuo-harmony/UI-SPEC.md 并将零横跳 Stack 锁宽、48vp responseRegion 热区与码点安全中部截断沉淀入 .trellis/spec/arkui/
- 实现 FormatUtil.middleTruncate 与 Hypium 单测，接入待发附件芯片、文件卡与成果标题，并为音频播放圆钮增加 +1.5vp 光学重心补偿
- 消除分类/节奏胶囊与历史连接行边框及字重跳变，为探测/连接/换一批/记一条实现同格 Stack 锁宽，补齐新增目标可见标签、连接失败重试主按钮、可选设备名弹簧折叠与长期记忆两步防误删
- 清理全站单句提示、空态与欢迎语末尾中文句号，升级含文本控件为 constraintSize({ minHeight }) 兼容 1.28x 大字号

### Git Commits

| Hash | Message |
|------|---------|
| `b5ceb01` | docs(design,spec): add checkable UI Notes spec and ArkUI V2 zero-jitter patterns |
| `6908f1f` | feat(ui): apply UI Notes foundation, craft, and anti-slop polish across views |

### Testing

- [OK] hvigorw assembleHap --no-daemon 编译零错误通过；FormatUtilTest 等纯逻辑单元测试全部通过；全仓正则扫描 0 处 any/unknown、V1 装饰器、Curve.EaseIn 与单句尾句号

### Status

[OK] **Completed**
