# 子任务 2 执行清单

## 前置条件
- 子任务 1（`12-02-v2-01-visual-hds-spec`）已归档 ✅
- 用户审阅本子任务的 `prd.md`、`design.md`、`implement.md` 并批准执行 `task.py start 12-02-v2-02-core-protocol-base`。

## 执行步骤
1. [x] 搭建 API 26.0.0 Stage Model 工程骨架（`AppScope/`、`build-profile.json5`、`hvigor/`、`oh-package.json5`、`entry/build-profile.json5`、`entry/src/main/module.json5` 含 `MICROPHONE` 权限声明与资源文件）。
2. [x] 同步设计资产到 `entry/src/main/resources/base/media/`（官方 4 态 Mochi SVG + 核心 Lucide 单文件 SVG）。
3. [x] 审计移植并净化纯底层模块：`core/auth/`（`AssetVault`、`PairUriParser`、`ServerRegistry`）、`core/api/`（`SseParser`、精简版 `Models`、新增 `transcribeAudio` 的 `NuonuoClient`）、`core/audio/TtsPlayer.ets`、`shared/surface/SurfaceEvaluator.ets`、`shared/utils/FormatUtil.ets`。
4. [x] 全新实现 API 26 降噪录音模块 `core/audio/VoiceRecorder.ets`（`SOURCE_TYPE_VOICE_MESSAGE` + `getSupportedNoiseReductionModes()` + `PURE_VOCALS` + 44B WAV 封装 + 权限申请与安全释放）。
5. [x] 全新重写零样板污染的状态层与基础设施：`core/router/AppRouter.ets`、`core/store/`（`SessionStore`、`ChatStore`、`ApprovalStore`、`CompanionStore`、`StoreHub`）、`shared/theme/NuonuoTheme.ets`（1:1 映射 `tokens.json` + API 26 `WithEnv(FONT_SCALE)` / V2 `@Provider`/`@Consumer`）、`shared/layout/WindowUtil.ets`、`entryability/EntryAbility.ets` 与最小可编译 `pages/Index.ets`。
6. [x] 补齐纯逻辑单元测试：`entry/src/ohosTest/ets/test/{SurfaceEvaluator,SseParser,PairUriParser}.test.ets`。
7. [x] 运行 `/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap` 编译验证（`BUILD SUCCESSFUL`，0 Error）+ 静态红线检查；待用户确认 Phase 3.4 批量提交计划。

## 验收与检查命令
- `/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap`
- 静态红线检查：无 `V25Showcase` / `v25_` / `any` / V1 装饰器 / 签名口令 / Token 日志打印
