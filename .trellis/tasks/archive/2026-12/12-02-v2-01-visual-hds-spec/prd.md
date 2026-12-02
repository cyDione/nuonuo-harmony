# 子任务 1 PRD：视觉设计系统与 API 26 HDS 规范基线

- **父任务**：`12-02-nuonuo-v2-hds-redesign`
- **依赖**：无（首个执行子任务）

## 1. 目标

在写任何 ArkTS 业务代码之前，把全新的 **Dot 温润底色 × Muse 交互骨骼 × Grok 夜间克制** 视觉设计系统，以及 **HarmonyOS API 26 + HDS-First 强制规范** 固化为仓库单一真相（SSOT），彻底清除旧 `AGENTS.md` / `.trellis/spec/arkui/` 中绑定旧 Figma v20/v25 像素稿的过时约束。

## 2. 需求与交付物

1. **持久化设计系统**（`design-system/nuonuo-harmony/`）：
   - `MASTER.md`：全局设计原则、双模式基础色 + **6 组 Dot 温润强调色（映射服务端 `client-prefs`: `berry/ink/mint/sea/grape/slate`）**、字体/间距/圆角/动效规范、58 组色对 WCAG AA 对比度表、组件级 HDS-First 映射规则（含 `HdsTabs.miniBar` 折叠↔展开态）、反模式清单。
   - `tokens.json`（W3C DTCG 格式，含 6 组强调色预设）与 `tokens.css`。
   - `preview.html`：终版可交互 HTML 预览（白天 Dot×Muse / 夜间 Grok OLED / 6 色切换 / 独立冷启动欢迎页 / 折叠展开态 / 聊天双向轻量气泡与零工具噪音 / `HdsTabs.miniBar` 4 态展开模拟 / 「它是谁」就地快审待定记忆 / 分级设置）。
   - **本地 Figma MCP 留档同步**：在仓库 `tokens.json` + `preview.html` 拍板后，将双模式 Tokens + 核心 5 屏通过本地 `figma-console` MCP 同步进 Figma 留档（不阻塞后续子任务 2/3/4 编码进度）。
2. **重写仓库规范文档**：
   - 更新根目录 `AGENTS.md`：保留安全与协议红线，将视觉与工程基线更新为 API 26 + HDS-First + 新 3 栏架构。
   - 更新 `.trellis/spec/arkui/index.md`、`layout-and-theme.md`、`directory-structure.md`、`quality-and-testing.md`：写入强制 **HDS-First 检查表**（逐条禁止裸 `Tabs` 手搓底栏、禁止空 `Navigation` 材质套壳、禁止 `Canvas` 手绘常规图标、禁止手搓列表替代 `HdsListItem`/`HdsListItemCard`，强制修改 ArkUI 前查阅 `harmonyos` 官方文档核验 API 26 签名）。
   - 更新 `README.md` 与 `docs/protocol-and-architecture.md` 第 6–7 节：对齐新架构、API 26 基线与 HDS-First 分层，消除 v18/v20/v25 版本撕裂。

## 3. 验收标准

1. `design-system/nuonuo-harmony/` 下 `MASTER.md`、`tokens.json`、`tokens.css`、`preview.html` 完整落盘，且全部 22 组明暗色对通过 WCAG AA ≥ 4.5:1 校验。
2. `AGENTS.md`、`.trellis/spec/arkui/*`、`README.md`、`docs/protocol-and-architecture.md` 之间零冲突，不再残留旧 Figma v18/v20/v25 4 栏底栏或「设置占底栏第 4 格」的过时规定。
3. `.trellis/spec/arkui/index.md` 的 Pre-Development Checklist 与 Quality Check 明确包含 HDS-First 与 API 26 官方文档核验条目，能被后续子任务 2/3/4 的 `trellis-before-dev` 与 `trellis-check` 直接注入生效。
