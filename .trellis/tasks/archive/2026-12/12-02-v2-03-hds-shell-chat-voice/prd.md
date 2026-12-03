# 子任务 3 PRD：HDS 三栏外壳与聊天/糯糯球/语音直发闭环

- **父任务**：`12-02-nuonuo-v2-hds-redesign`
- **前置依赖**：须等待 `12-02-v2-01-visual-hds-spec` 与 `12-02-v2-02-core-protocol-base` 完成。

## 1. 目标

严格遵循 **API 26 HDS-First** 铁律，从零构建核心用户主路径：3 栏悬浮外壳、主聊/侧聊实时流、糯糯伴随球（单击伴随半模态 + 长按极速语音直发）、安全隔离审批撕票卡与 `Nuonuo Surface v1` 卡片渲染器。

## 2. 需求范围

1. **首次冷启动欢迎页与三层 HDS 原生外壳（`features/shell/`）**：
   - 未配对冷启动展示**独立 Dot 极简欢迎页**（呼吸糯糯光球 + 衬线短句 + 主按钮「扫码配对 (ScanKit)」+ 次按钮「手动地址/密码连接」+ 底部隐蔽入口「先本地预览界面」）。
   - 外层 `HdsNavigation` + `HdsNavDestination`（原生 `titleBar` + `ScrollEffectType.GRADIENT_BLUR` + `systemMaterialEffect: ADAPTIVE` + 顶栏右侧统一「设置」入口）。
   - 底部 3 栏悬浮页签 + 糯糯球：**强制原生 `HdsTabs` + `.barFloatingStyle({ barBottomMargin, gradientMask, systemMaterialEffect, miniBar })`**（`聊天 · 动态 · 计划` 3 栏 + `miniBar` 承载 `56×56` 糯糯伴随球；使用 `HdsTabsController.applyMiniBarStyle` 在「长按降噪录音 / TTS 朗读播控 / 高危待你点头」时原生弹性展开为迷你实时条，键盘弹起/推栈时用 `applyHideAnimation` / `applyShowAnimation` 隐显）。
   - 展开态分屏：原生 **`HdsSideBar`**（Embed 模式）+ **`ContainerReader`** 容器断点。
2. **Tab 0「聊天」与侧聊（`features/chat/`）**：
   - 打开即进主聊流，双层悬浮底区（输入框在 3 栏底栏上方，弹键盘时自动隐藏底栏）；左上角原生材质胶囊唤起 `ThreadQuickSheet` 速切主聊/侧聊/外部渠道。
   - **双向轻量气泡（类 IM）**：用户消息右对齐暖灰气泡、糯糯回复左对齐白瓷/炭黑微气泡（连续消息合并头标，独立撕票卡/`SurfaceCard` 平铺不套气泡）。
   - **对话流极致干净**：过程态仅显示轻打字脉冲与光球呼吸，**零工具日志噪音**（工具步骤详情统一在糯糯球「活动」面板查看）。
   - 消息流使用 `LazyColumnLayout` + `@ReusableV2` 与 API 26 **`SelectionContainer`**（跨节点自由划词复制）；支持附件上传、TTS 朗读（联动 `miniBar` 展开播控）、幂等发送与前后台增量补齐（`?after=`）。
3. **糯糯伴随球与伴随半模态（`features/companion/`）**：
   - **单击**：原生 `.bindSheet(..., { systemMaterial })` 打开 3 栏伴随面板（`活动` / `浏览器` / `它是谁`；无活跃浏览器任务时弱化或折叠「浏览器」，严禁放入「权限」）。
   - **「它是谁」轻览 + 快审结构**：顶部展示糯糯人设/心境摘要卡（点开推全屏 `HdsNavDestination` 细调，彻底从 `progress` 归位）、中间置顶「外部待确认记忆」支持就地改字批准/丢弃、底部展示关于你/近期摘要（点「全部记忆」推全屏 4 分类编年史页）。
   - **长按**：触发降噪录音（`VoiceRecorder` + `miniBar` 原生展开波形条）→ 松手调 `/v1/transcribe` 极速直发至「主聊」（侧聊页发当前侧聊）→ 右上角原生 **`HdsSnackBar`** 轻提示结果；上滑取消并提供无障碍取消按钮。
4. **安全审批与生成式卡片**：
   - `PaymentTicketCard`（硬编码物理隔离，严禁走通用 `Surface`）：严格对齐服务端 2/3 档语义（可撤销 3 档 / 不可撤销 2 档），大白话标明后果与金额、充足按钮间距、**全部一键直点**。
   - `SurfaceCard`（适配新 Token、6 组温润强调色与 `ContainerReader`，支持 14 原生组件）。
   - 全站功能图标 **100% 使用 [Lucide](https://lucide.dev/)** 单文件 SVG（`ic_lucide_<name>.svg` + `supportSvg2(false)` + `.fillColor(token)`），糯糯形象使用 Figma 官方四态矢量，零 `Canvas` 常规 UI 图标。

## 3. 验收标准

1. `hvigorw assembleHap` 通过；`trellis-check` HDS-First 审查零违规（零手搓底栏、零空 Navigation 套壳、零 Canvas UI 图标）。
2. 直板机与折叠展开态切换不断流，焦点不偏移；白天（Dot 温润）与夜间（Grok OLED 纯黑，底栏激活纯白）切换无闪烁。
3. 端到端跑通扫码/密码连接、主聊/侧聊 SSE、长按糯糯球语音直发与上滑取消、高危撕票审批与 `SurfaceCard` 提交。
