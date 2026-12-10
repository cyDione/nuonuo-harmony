# 技术设计（Design）：全站 UI Notes 规范审查与体验细节精修

> 任务目录：`12-10-ui-notes-audit-polish`  
> 规范依据：[`design-system/nuonuo-harmony/UI-SPEC.md`](../../../design-system/nuonuo-harmony/UI-SPEC.md) · [`.trellis/spec/arkui/layout-and-theme.md`](../../spec/arkui/layout-and-theme.md)

## 1. 架构边界与并行模块切分

为充分发挥 **Antigravity · Gemini 4 Neon (`thought_level: xhigh`)** 的并行执行能力且在共享工作区（或独立子任务）**零文件写冲突**，按单向依赖 `shared/* -> features/*` 将改动切分为 3 个严格正交的文件域：

| 批次 / 子域 | 独占修改文件集合 | 覆盖需求 |
| :--- | :--- | :--- |
| **WS1 · 公共工具、聊天附件与浏览器卡片** | `entry/src/main/ets/shared/utils/FormatUtil.ets`<br>`entry/src/ohosTest/ets/test/FormatUtil.test.ets`（或对应测试文件）<br>`entry/src/main/ets/features/chat/ChatAttachmentList.ets`<br>`entry/src/main/ets/features/chat/ChatPendingAttachmentBar.ets`<br>`entry/src/main/ets/shared/components/BrowserHandoffCard.ets` | `FormatUtil.middleTruncate` 纯函数与单测、文件附件/待发条中部截断、音频圆钮 `play` `+1.5vp` 光学偏移与 `48vp` `responseRegion`、`BrowserHandoffCard` 去尾句号 |
| **WS2 · 配对连接、欢迎页与设置详情** | `entry/src/main/ets/features/welcome/WelcomeView.ets`<br>`entry/src/main/ets/features/welcome/ConnectServerView.ets`<br>`entry/src/main/ets/features/settings/SettingsDetailPages.ets` | `WelcomeView` 去尾句号、`minHeight` 与图标按钮光学内边距；`ConnectServerView` 历史服务行恒定边框宽+色盲冗余状态图标、`探测/探测中` 同格 `Stack` 锁宽、`48vp` 热区、可选设备名渐进折叠+`drawerRevealTransition`、失败态 `重试连接` 主按钮；`SettingsDetailPages` 单句空态去尾句号 |
| **WS3 · 动态归档、计划与伴随记忆/活动** | `entry/src/main/ets/features/feed/FeedPage.ets`<br>`entry/src/main/ets/features/progress/ProgressPage.ets`<br>`entry/src/main/ets/features/companion/MemoriesPage.ets`<br>`entry/src/main/ets/features/companion/ActivityDetailViews.ets`<br>`entry/src/main/ets/features/companion/BrowserPaneView.ets`<br>`entry/src/main/ets/features/companion/BrowserWatchCard.ets` | 筛选/节奏/分类胶囊零抖动锁宽、`换一批/记一条` 按钮同格 `Stack` 锁宽、`FeedPage` 成果中部截断与分类空态「查看全部」重置、`MemoriesPage` 搜索/分类空态区分与两步防误删、`ProgressPage` 新增目标可见标签、内联表单 `drawerRevealTransition`、紧凑控件 `48vp` `responseRegion` 与 `minHeight`、伴随各子视图单句文案去尾句号 |

> **依赖顺序**：若 `FeedPage.ets` 需调用 `FormatUtil.middleTruncate`，则先完成（或先落地）`FormatUtil.ets` 签名，再并行运行 WS2 与 WS3，彻底杜绝编译期符号缺失与合并冲突。

---

## 2. 关键技术契约与 ArkUI API 26 实现模式

### 2.1 `FormatUtil.middleTruncate` 纯函数契约
```ts
/**
 * Preserves leading stem and trailing extension/version suffix when truncating filenames.
 * Falls back to original string when length <= maxChars or maxChars < 9.
 */
public static middleTruncate(raw: string, maxChars: number = 24): string
```
- **算法规则**：
  - 使用 `Array.from(raw)` 按 Unicode 码点切分，严禁截断代理对（Emoji / 生僻汉字）产生乱码。
  - 若码点长度 `<= maxChars`：原样返回 `raw`。
  - 识别有效扩展名（末个 `.` 不在首位且后缀长 `1..8`）：尾段长度 `tailLen = Math.min(Math.max(extWithDotLen + 3, 7), Math.floor((maxChars - 1) / 2))`；无扩展名时 `tailLen = Math.max(4, Math.floor((maxChars - 1) * 0.35))`。
  - 首段长度 `headLen = Math.max(3, maxChars - 1 - tailLen)`，返回 `${head}…${tail}`（使用单字符水平省略号 `…` `\u2026`）。

### 2.2 动态文案按钮与胶囊零横跳模式（ArkUI V2 `Stack` 同格锁宽）
- **状态按钮锁宽**（如 `探测` / `探测中`、`换一批` / `生成中…`、`记一条` / `收起`）：
  ```ts
  Button() {
    Stack({ alignContent: Alignment.Center }) {
      Text('生成中…')
        .fontSize(this.theme.fs(12))
        .fontWeight(FontWeight.Medium)
        .visibility(this.isLoading ? Visibility.Visible : Visibility.Hidden)
      Text('换一批')
        .fontSize(this.theme.fs(12))
        .fontWeight(FontWeight.Medium)
        .visibility(this.isLoading ? Visibility.Hidden : Visibility.Visible)
    }
  }
  ```
  两个 `Text` 始终挂载在同一 `Stack` 内，非当前态用 `Visibility.Hidden` 保留布局盒占位，无需硬编码像素 `minWidth`，在大字号缩放下同样自然按最长文案锁死宽度，`0vp` 抖动。
- **筛选胶囊零抖动**：
  - 边框宽度在选中与未选中态统一固定为 `0.85vp`（或 `1.0vp`），仅切换 `border.color`（`theme.borderStrong` vs `theme.hairline`）与 `backgroundColor`。
  - 胶囊内叠放隐藏 `FontWeight.Medium` 基准 `Text`（`Visibility.Hidden`）与可见状态 `Text`，消除 `Normal ↔ Medium` 字重切换时的像素微移。

### 2.3 `48×48vp` 触控热区扩展（零视觉膨胀）与大字号弹性
- **热区扩展**：对视觉高度为 `32–38vp` 的紧凑按钮/圆钮（如 `38×38vp` 音频播放圆钮、`36×36vp` 记忆删除圆钮、`32vp` 行内胶囊），使用 ArkUI 原生 `.responseRegion({ x: ..., y: ..., width: ..., height: ... })`（修改前核验本地 `harmonyos` API 26 文档确认 `Rectangle` 百分比/vp 写法，例如 `38×38vp` 圆钮配 `{ x: -5, y: -5, width: 48, height: 48 }`），并确保同一 `Row` 相邻按钮 `space >= 8vp` 且扩展区不越界重叠。
- **大字号弹性**：将含文字按钮/单行输入容器的 `.height(48)` / `.height(50)` 改为 `.constraintSize({ minHeight: 48 })`（配合适度上下 `padding`），使 `1.0x` 字号维持完全相同的视觉高度，而 `1.28x` 大字号自动纵向伸展不切字。

### 2.4 `MemoriesPage` 长期记忆两步防误删状态机
- 在 `MemoriesPage` 维护 `@Local private armedDeleteId: string = ''` 与定时器清理（`aboutToDisappear` 必清 timer）：
  - 常态：右侧圆钮显示中性 `trash_2` 图标（`36×36vp` 视觉，`.responseRegion` 扩至 `48×48vp`，`.accessibilityText('删除此条记忆')`）。
  - 首次点击：不立即发 `DELETE`，将 `armedDeleteId = mem.id`，平滑展开为警示红胶囊 `确认删除`（`theme.dangerSoft` 底 + `theme.danger` 字/边，3.5 秒未二次点击自动归位常态，点击其他项或搜索时立即归位）。
  - 3.5 秒内再次点击：执行 `deleteMemory(mem.id)` 并弹 `HdsSnackBar` `已删除记忆`（失败保留条目并弹错误提示）。

### 2.5 `ConnectServerView` 失败态主按钮承接重试与可选字段折叠
- 新增 `@Local private lastAttemptFailed: boolean = false` 与 `@Local private showDeviceNameField: boolean = false`：
  - `submit()` 进入 `catch` 时置 `lastAttemptFailed = true`；`serverUrl` / `pairCode` / `password` / `authTabIndex` 任一变更时置 `lastAttemptFailed = false`。
  - 主按钮使用 `Stack` 叠放 `连接` / `连接中…` / `重试连接`，失败后无需寻找额外按钮即可一键重试。
  - `deviceName` 为空时默认折叠为单行轻量入口（`LucideIcon('Sliders' / 'chevron_right')` + `自定义设备名称（可选）`，命中高度 `>= 48vp`），点击后通过 `NuonuoMotion.drawerRevealTransition(this.session.reduceMotion)` 展开输入框。

---

## 3. 兼容性、风险与回滚考量

1. **严守 C++ 布局红线**：`FeedPage.ets` 修改成果空态与胶囊条时，严禁改动 `Scroll -> LazyColumnLayout -> LazyVWaterFlowLayout` 父子层级关系。
2. **保留自动化测试钩子**：`ChatPendingAttachmentBar.ets` 保留外层 `Row` 的 `.id(this.resolveChipId(att.id))` 及点击移除回调，不改变既有模拟器回归脚本契约。
3. **回滚粒度**：3 个工作流（WS1 / WS2 / WS3）文件完全隔离，任一批次若在 `trellis-check` 或 `hvigorw assembleHap` 中发现异常，可按文件域单点修正或回滚，不影响其余模块。
