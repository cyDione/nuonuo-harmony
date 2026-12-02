# 子任务 1 执行清单

## 前置条件
- 用户审阅 `.trellis/tasks/12-02-v2-01-visual-hds-spec/research/preview.html` 与设计方案，并明确批准 `task.py start 12-02-v2-01-visual-hds-spec`。

## 执行步骤
1. [x] 将经评审确认的 `tokens.json`、`tokens.css`、`preview.html` 与官方四态 Mochi 矢量资产落盘至 `design-system/nuonuo-harmony/`，并编写 `design-system/nuonuo-harmony/MASTER.md`。
2. [x] 通过本地 `figma-console` MCP 创建双模式 Variable Collections（`Nuonuo v27 · Porcelain Daylight` / `Nuonuo v27 · Grok OLED`）与全部 8 屏高保真画板（`v27_01` / `v27_02`），完成清透瓷白精修并截图终检。
3. [x] 更新仓库根目录 `AGENTS.md`（保留安全/协议红线，升级为 API 26 HDS-First 与 3 栏新架构）。
4. [x] 重写 `.trellis/spec/arkui/index.md`、`layout-and-theme.md`、`directory-structure.md`、`quality-and-testing.md`、`surface-and-safety.md`，清除旧版手搓与演示数据绑定，写入 HDS-First 与 Lucide SVG 强制检查表。
5. [x] 更新 `README.md` 与 `docs/protocol-and-architecture.md`，保持全仓文档口径 100% 一致。

## 验收与检查命令
- 检查无旧版过时规则残留：`grep -rn "Figma v18\|Figma v20\|v25\|HdsImmersiveStripScope" AGENTS.md README.md docs/ .trellis/spec/ design-system/`
- 校验 `tokens.json` 为合法 JSON 且 22 组明暗对比度 `>= 4.5:1`
- 运行 `trellis-check` 与 `trellis-update-spec` 后按 Phase 3.4 提交本子任务变更
