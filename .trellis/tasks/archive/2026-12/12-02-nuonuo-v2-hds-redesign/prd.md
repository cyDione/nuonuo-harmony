# Nuonuo Harmony v2 — API 26 HDS-First 重塑总 PRD

## 1. 背景与目标

基于干净的 `main` 切出新分支 `feat/v2-hds-redesign`（旧 Figma v25 原型已完整归档于 `archive/v25-prototype`），彻底摆脱旧稿像素级硬编码、手搓样式和 V25 样板数据污染，重建面向 **HarmonyOS API 26（`compatibleSdkVersion = targetSdkVersion = 26.0.0`）** 的原生 **HDS-First** 糯糯个人助理客户端。

## 2. 产品定位与信息架构

- **核心定位**：随身主端（**高频极简 + 低频收纳**）——以随时对话、极速语音直发、高危撕票审批、活体伴随为核心，低频配置深度折叠但不阉割能力。
- **一级导航骨架**：
  - **底部 3 栏悬浮胶囊**（强制原生 `HdsTabs` + `.barFloatingStyle({ systemMaterialEffect, miniBar })`）：`聊天` · `动态` · `计划`
  - **右下角 `56×56` 糯糯伴随球**（承载于 `HdsTabs` `miniBar` 槽位，并善用 `HdsTabsController.applyMiniBarStyle` 原生 `COLLAPSE ↔ EXPAND` 弹性变形）：
    - **平时折叠圆球**：单击拉起伴随半模态（`活动` / `浏览器` / `它是谁`；无活跃浏览器任务时弱化或折叠「浏览器」，严禁将「权限」放入伴随面板）。
    - **动态原生展开为实时迷你条**：在「长按降噪录音 / TTS 朗读播控 / 高危待你点头」时原生弹性展开为胶囊状态条（展开屏 `>=600vp` 按 HDS 默认与页签栏并排展开）。
    - **长按极速语音直发**：调用 API 26 降噪录音（`AudioCapturer.setNoiseReductionMode`）→ `POST /v1/transcribe` → 转写文本直接发送至「主聊」（当前处于侧聊页时发当前侧聊），上滑取消（提供辅助取消按钮防手势冲突），右上角 `HdsSnackBar` 轻提示结果。
  - **顶栏统一入口**：进入「设置」（从原底栏移出）；软键盘弹起与推栈子页使用原生 `HdsTabsController.applyHideAnimation` / `applyShowAnimation`。
- **四维职责分工与交互细则**：
  - **首次冷启动（未配对）**：进入**独立 Dot 极简欢迎页**（呼吸光球 + 衬线欢迎语 + 主按钮「扫码配对 (ScanKit)」+ 次按钮「手动输入地址/密码」+ 底部隐蔽入口「先本地预览界面」）；多服务端切换统一收在「设置 → 连接服务」。
  - **对话（Tab 0 · 聊天）**：打开即进主聊流，双层悬浮底区（输入框在 3 栏底栏上方，弹键盘时自动隐藏底栏）；左上角胶囊速切侧聊与外部渠道（`ThreadQuickSheet`）。消息流采用**双向轻量气泡（类 IM）**（你的消息右对齐暖灰气泡、糯糯回复左对齐白瓷/炭黑微气泡，连续回复合并头标，独立撕票卡/`SurfaceCard` 平铺不套气泡）；**对话流极致干净**（只显轻打字态 + 光球呼吸，所有工具调用与 Worker 后台步骤收进糯糯球「活动」面板）。
  - **高危审批撕票卡（物理安全隔离，不走 `Surface`）**：严格对齐服务端 2/3 档语义（可撤销操作提供「同意这一次 / 这件事里都同意 / 不同意」，不可撤销的花钱/外发/删改提供「同意这一次 / 不同意」），大白话标明后果与金额、充足触控间距、**全部一键直点**不加额外摩擦。
  - **此刻（Now · 糯糯球「活动」+ 聊天流内联）**：运行中 Worker 与工具步骤详情、待批高危动作。
  - **已发生（Past · Tab 1 · 动态）**：糯糯主动简报、通知、已完成事项 + **成果归档库**（30s `resource-ticket` + `ArkWeb` 沙箱预览）。
  - **向未来（Future · Tab 2 · 计划）**：长期目标（Goals）+ 点子（Ideas）。
  - **关于它（Who · 糯糯球「它是谁」）**：半模态采用**“轻览 + 快审”**结构——顶部人设/心境摘要卡（点开推全屏 `HdsNavDestination` 细调个性与边界，彻底从 `progress` 归位）、中间置顶「外部待确认记忆」就地改字批准/丢弃、底部展示关于你/近期摘要（点「全部记忆」推全屏 4 分类编年史管理）。
  - **系统配置（System · 顶栏「设置」）**：两层分级收纳——一级手机高频 5 项（连接服务、外观与交互、通知与静守、权限与安全、设备与会话），底部折叠「服务端高级配置」（12 层模型路由、供应商与用量、渠道与例行任务、技能与插件、主动性策略）及开发深处可选的「本地视觉预览模式」开关。

## 3. 全新视觉与 API 26 HDS-First 硬约束

- **美学配方**：**Dot 温润底色 × Muse 交互骨骼 × Grok 夜间克制**
  - 白天态：暖纸微雾底（`#F7F5F2`）、白瓷卡/AI 轻气泡（`#FFFFFF`）、默认降饱和暖珊瑚强调（`#C2414E`）、HarmonyOS Sans 正文 + 欢迎页/大标题/简报/回忆卡片轻衬线混排。
  - **6 组 Dot 温润强调色同步**：支持与服务端 `/v1/settings/client-prefs` 双向同步 `berry`（暖珊瑚默认）/ `ink`（徽墨）/ `mint`（鼠尾草）/ `sea`（暮海蓝）/ `grape`（雾梅紫）/ `slate`（岩青灰），全套 6 色明暗均通过 WCAG AA ≥ 4.5:1 校验。
  - 夜间静守：Grok 式 OLED 100% 纯黑（`#000000`）、炭黑卡/AI 轻气泡（`#111214`）、底栏选中纯白（`#F4F4F5`）零红光干扰、低噪单色秩序。
- **官方糯糯 AI 形象与空间受光**：直接沿用已连接的本地 Figma 文件 `super-assistant 界面重设计` 中的 `Mochi / MiniBar 56x56`（`463:4668`，四态表情矢量：`idle / working / waiting / dark`，肤色绑定 6 组 Dot 强调色 Token）及 `Spec A · HdsMochiLightOrb`（`485:11761`）原生 `hdsEffect` 点光源参数。
- **Figma 衔接节奏**：先用仓库内升级版 `tokens.json` + `preview.html` 快速拍板，再在 Figma 新建独立页面 `v26 · Dot × Muse × Grok · API 26 HDS`（不改动原 `v25` 页）将双模式 Tokens + 核心 5 屏通过本地 `figma-console` MCP 同步留档，不阻塞后续 API 26 HDS 编码。
- **SDK 基线**：`compatibleSdkVersion` 与 `targetSdkVersion` 均设为 `26.0.0`，零低版本兼容分支包袱。
- **HDS-First 铁律**：导航与标题栏（`HdsNavigation`/`HdsNavDestination`）、底部悬浮页签与迷你栏（`HdsTabs`）、分栏（`HdsSideBar`）、列表（`HdsListItem`/`HdsListItemCard`）、提示/标签/气泡（`HdsSnackBar`/`ChipV2`/`ChipGroupV2`/`PopupV2`/`SwipeRefresherV2`）、通用 `.systemMaterial(...)`、视效（`hdsEffect`/`HdsVisualComponent`）、文本划词（`SelectionContainer`）、容器响应（`ContainerReader`）、懒加载（`LazyColumnLayout`/`LazyVWaterFlowLayout`）一律强制使用原生 API，严禁手搓样式替代。
- **统一图标体系（Lucide）**：全站功能图标 **100% 统一采用 [Lucide](https://lucide.dev/)**（`24×24`、`stroke-width="1.75"`、圆角线帽；仅糯糯 AI 形象本体使用 Figma 官方四态矢量）。在 ArkUI API 26 中单文件存为 `resources/base/media/ic_lucide_<name>.svg`（`stroke="#000000"`），保持 `supportSvg2(false)` + `.fillColor(token)` 动态适配白天/夜间 OLED 与 6 组强调色；严禁 `Canvas` 手绘常规 UI 图标或为明暗态复制多份重复 SVG。

## 4. 设备优先级、数据净化与安全红线

- **设备形态**：直板手机 + 折叠屏展开态（统一走窗口/容器断点，禁止硬判设备）为 **P0**；外屏阔竖屏为 **P1 自然兼容**；半折悬停态降为 **P2**。
- **数据净化**：主路径 100% 驱动于真实 `/v1/*` Protocol 2.0 数据与干净空态/扫码配对引导，彻底杜绝默认路径硬编码样板会话；仅保留默认关闭的可选「本地视觉预览模式」。
- **不可变安全与协议底线**：`accessToken` 仅驻内存、`refreshToken` 走 `AssetStoreKit` + 全局单飞刷新、受保护资源与 `ArkWeb` 走 30s `resource-ticket`、高危审批撕票卡物理隔离不走 `Surface`、`Nuonuo Surface v1` 14 组件渲染器接入新 Token、发消息 `clientId` 幂等、SSE 跨 chunk UTF-8 解析与未知事件静默忽略、严禁提交签名资产。
- **代码复用策略**：UI / Store / 资源 100% 从零重写；非 UI 纯协议与鉴权底层（`AssetVault`、`SseParser`、`PairUriParser`、`SurfaceEvaluator` 等）经安全与代码审计后从 `archive/v25-prototype` 选择性移植净化。

## 5. 子任务规划与依赖图

| 顺序 | 子任务目录 | 独立交付物 | 前置依赖 |
| :--- | :--- | :--- | :--- |
| 1 | `12-02-v2-01-visual-hds-spec` | 新视觉 Design System/Tokens/`preview.html`（可选同步本地 Figma MCP）+ 更新 `AGENTS.md` 与 `.trellis/spec/arkui/` 固化 API 26 HDS-First 铁律 | 无（首步） |
| 2 | `12-02-v2-02-core-protocol-base` | API 26 Stage Model 纯净工程骨架 + 审计移植的纯协议/鉴权/SSE/TTS/降噪录音/Store 底座 + `SurfaceEvaluator` 单测 | 依赖子任务 1 |
| 3 | `12-02-v2-03-hds-shell-chat-voice` | `HdsNavigation` + `HdsTabs(miniBar)` + `HdsSideBar` 三栏外壳、主聊/侧聊、伴随半模态（含个性心境归位）、长按语音直发、撕票卡与 `SurfaceCard` | 依赖子任务 1、2 |
| 4 | `12-02-v2-04-feed-plan-settings-verify` | `动态`（含成果归档 `ArkWeb`）、`计划`（目标/点子）、顶栏两层分级设置、可选本地视觉预览开关、`hvigorw assembleHap` 编译与真机联调闭环 | 依赖子任务 3 |

## 6. 明确不纳入本期（P2 / 二期）

- Huawei Push Kit 离线推送（需联动 `nuonuo` 主仓补 `POST /v1/devices/:id/push`）
- FormKit 鸿蒙桌面万能卡片、Live View Kit 实况窗
- 折叠屏半折悬停态（`HoverDeckView`）与 `@kit.PenKit` 手写板

## 7. 跨子任务总验收标准

1. `build-profile.json5` 对齐 `compatibleSdkVersion = targetSdkVersion = 26.0.0`，且 `hvigorw assembleHap` 零报错通过。
2. 零手搓底栏/空 Navigation 材质套壳/Canvas 常规图标；关键 HDS & API 26 组件核验符合华为 26.0.0 官方文档签名。
3. 未连接服务端时呈现干净配对引导与空态，零默认样板污染；连上 `nuonuo` v0.4+ 服务端后跑通扫码配对、单飞刷新、主聊/侧聊 SSE、长按糯糯球语音直发、审批撕票卡、Surface 卡片、动态/归档预览、计划与分级设置。
4. 白天（Dot 温润）与夜间（Grok OLED 纯黑）均满足 WCAG AA ≥ 4.5:1 对比度与直板/展开态断点切换不断流。
