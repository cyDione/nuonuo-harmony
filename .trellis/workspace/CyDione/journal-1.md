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
