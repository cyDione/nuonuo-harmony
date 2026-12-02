# Nuonuo Harmony（糯糯 · 原生鸿蒙客户端）

原生 **HarmonyOS NEXT（API 26.0.0 / ArkTS / ArkUI V2 Stage Model）** 个人助理客户端，基于统一 `/v1/*` 协议 2.0 直连你自托管的 **[Nuonuo（糯糯）](https://github.com/cyDione/nuonuo)** 独立服务端（`v0.4.0+`）。

> [!NOTE]
> 当前 `feat/v2-hds-redesign` 分支正在按 **HarmonyOS API 26 + HDS-First** 架构重塑（旧原型已完整归档于 `archive/v25-prototype`）。设计系统与 8 屏视觉规范已定稿落盘于 [`design-system/nuonuo-harmony/MASTER.md`](design-system/nuonuo-harmony/MASTER.md)。

---

## 定位与设计原则

- **随身主端（高频极简 + 低频收纳）**：零内置服务端、零 Web 套壳；全端采用 **API 26 原生 `HdsNavigation` + 3 栏悬浮 `HdsTabs`（`聊天 · 动态 · 计划`）+ `miniBar` 官方糯糯球 + 顶栏两层分级设置** 架构。
- **100% HDS-First（拒绝手搓样式）**：导航模糊（`HdsNavigation`）、悬浮底栏与弹性展开迷你条（`HdsTabs` + `applyMiniBarStyle`）、展开屏分栏（`HdsSideBar` Embed + `ContainerReader`）、设置列表（`HdsListItem` / `HdsListItemCard`）、划词复制（`SelectionContainer`）、降噪语音直发（`AudioCapturer.setNoiseReductionMode`）均强制使用原生 API 26 能力。
- **端服彻底解耦 & 能力协商**：仅消费公开 `/v1/*` Protocol 2.0，通过 `GET /v1/hello` 的 `features` 动态适配服务端能力，支持多服切换、ScanKit 扫码配对（`nuonuo://pair?...`）与 Owner 密码登录；主路径 100% 真实数据驱动（仅保留默认关闭的可选「本地视觉预览模式」）。
- **视觉语言（清透瓷白 × Muse × Grok OLED）**：
  - 白天态：`#FFFFFF → #F6F7FA` 清透瓷白底面、`#FFFFFF` 纯白卡片与双向轻量气泡、`#C83B4E` 绯珊瑚（支持 6 组 WCAG AA ≥ 4.5:1 强调色与服务端同步）、HarmonyOS Sans 正文 + 关键标题轻衬线。
  - 夜间静守：100% `#000000` Grok OLED 纯黑底面、底栏激活纯白 `#F4F4F5` 零彩噪。
  - 图标与形象：全站功能图标 100% 统一 [Lucide](https://lucide.dev/) 单文件 SVG，品牌形象沿用官方糯糯大福四态矢量。

---

## 重塑路线（v2 · API 26 HDS-First）

- [x] **阶段 1 · 视觉设计系统与 API 26 HDS 规范基线**
  - 完成清透瓷白 × Grok OLED 设计系统（[`MASTER.md`](design-system/nuonuo-harmony/MASTER.md) / [`tokens.json`](design-system/nuonuo-harmony/tokens.json) / [`preview.html`](design-system/nuonuo-harmony/preview.html)）与 8 屏 Figma 高保真定稿
  - 固化 [`AGENTS.md`](AGENTS.md) 与 `.trellis/spec/arkui/` 的 API 26 HDS-First 与 Lucide SVG 护栏
- [ ] **阶段 2 · API 26 纯净工程底座与核心协议层**
  - 建立 `compatibleSdkVersion = targetSdkVersion = 26.0.0` Stage Model 工程与零演示污染的 `core/` 底座（单飞刷新、`AssetStoreKit`、跨 chunk SSE、降噪 `VoiceRecorder` + `TtsPlayer`、`SurfaceEvaluator` 单测）
- [ ] **阶段 3 · HDS 三栏外壳与聊天/糯糯球/语音直发闭环**
  - 独立冷启动欢迎页、`HdsNavigation` + 3 栏 `HdsTabs(miniBar)` + `HdsSideBar` 展开态
  - 双向轻气泡聊天流（零工具噪音 + `SelectionContainer`）、长按糯糯球降噪录音直发（`applyMiniBarStyle(EXPAND)`）、伴随 3 栏半模态（`活动 / 浏览器 / 它是谁` 轻览+外部记忆快审）、物理隔离撕票审批卡与 `Nuonuo Surface v1` 卡片
- [ ] **阶段 4 · 动态归档 / 计划 / 两层分级设置与编译联调验收**
  - `动态`（含 `LazyVWaterFlowLayout` 成果归档 + 30s `resource-ticket` + `ArkWeb` 预览）、`计划`（目标/点子）、顶栏两层分级设置（5 项手机高频 + 折叠服务端高级配置 + 可选本地视觉预览）
  - 通过 `hvigorw assembleHap` 与真机端服联调闭环
- [ ] **二期规划（P2）**
  - 离线推送（Huawei Push Kit + 主仓 `/v1/devices/:id/push`）、FormKit 万能卡片、Live View Kit 实况窗、半折悬停态

---

## 开发环境

1. 安装 **DevEco Studio**（支持 HarmonyOS NEXT **API 26.0.0**）。
2. 在本机或 VPS 启动糯糯服务端（`v0.4.0+`）并签发一次性配对二维码：
   ```sh
   nuonuo start -d
   nuonuo pair --admin --qr
   ```
3. 严禁将签名密钥或口令写入已提交的 `build-profile.json5`；`.gitignore` 已屏蔽 `*.p12`、`*.cer`、`*.p7b`、`local.properties` 等敏感资产。

---

## 相关文档

- **[设计系统单一真相（MASTER.md）](design-system/nuonuo-harmony/MASTER.md)**：清透瓷白 / Grok OLED 色板、6 组强调色、官方糯糯形象、Lucide 图标与 HDS-First 组件映射
- **[协议接入与架构设计](docs/protocol-and-architecture.md)**：`/v1/*` 认证、单飞轮换、SSE 流式消费与 Stage Model 模块划分
- **[AGENTS.md](AGENTS.md)**：AI 编程助手与协作者开发护栏
- **[Nuonuo 主仓库](https://github.com/cyDione/nuonuo)**：独立 Headless 服务端、WebUI、macOS 桌面端与 `/v1/*` 协议规范

---

## 开源协议

基于 **[MIT License](LICENSE)** 开源。
