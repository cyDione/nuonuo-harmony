# 子任务 2 PRD：API 26 纯净工程底座与核心协议层

- **父任务**：`12-02-nuonuo-v2-hds-redesign`
- **前置依赖**：须等待 `12-02-v2-01-visual-hds-spec` 完成并确立规范基线。

## 1. 目标

在干净分支 `feat/v2-hds-redesign` 上建立 `compatibleSdkVersion = targetSdkVersion = 26.0.0` 的 HarmonyOS Stage Model 工程骨架，并构建**零 V25 样板污染、零 UI 耦合**的 `core/` 与 `shared/theme` / `shared/surface` 底座。

## 2. 需求范围

1. **Stage Model API 26 工程骨架**：
   - `AppScope/`、`build-profile.json5`（`compatibleSdkVersion: "26.0.0"`, `targetSdkVersion: "26.0.0"`, `signingConfigs: []`）、`hvigor/`、`oh-package.json5`、`entry/src/main/module.json5`（含 `INTERNET`、`MICROPHONE` 权限声明与深链 `nuonuo://pair`）。
2. **纯协议与鉴权层（经审计后从 `archive/v25-prototype` 选择性移植并净化）**：
   - `core/auth/`：`AssetVault.ets`（`@kit.AssetStoreKit` 硬件加密 `refreshToken`）、`PairUriParser.ets`、`ServerRegistry.ets`。
   - `core/api/`：`Models.ets`（纯净 Protocol 2.0 模型，删除任何 `V25Showcase*` 类型）、`SseParser.ets`（跨 chunk UTF-8 与未知事件静默忽略）、`NuonuoClient.ets`（全局单飞刷新、能力协商 `hello.features`、30s `resource-ticket`、幂等 `clientId`、`POST /v1/transcribe` 多部分上传）。
   - `shared/surface/SurfaceEvaluator.ets` + `ohosTest` 单元测试（无 `eval` 表达式求值器）。
3. **纯净音频底座（新建 + 移植）**：
   - `core/audio/TtsPlayer.ets`（语音播报）
   - `core/audio/VoiceRecorder.ets`（**全新实现**：基于 API 26 `AudioCapturer` + `setNoiseReductionMode` 实现按住录音、分贝电平回调、取消清理与生成上传音频流，对照 `harmonyos` 官方文档核验签名）。
4. **纯净状态层与主题底座（100% 从零重写）**：
   - `core/store/`：`SessionStore`、`ChatStore`、`ApprovalStore`、`CompanionStore`、`StoreHub`（主路径 100% 真数据驱动，仅暴露默认关闭的 `localPreviewMode: boolean` 开关；彻底清除旧 `V25Showcase` 逻辑）。
   - `shared/theme/NuonuoTheme.ets`：1:1 映射 `design-system/nuonuo-harmony/tokens.json`，配合 API 26 `WithEnv` / `@CustomEnv` 下发。
   - `shared/layout/WindowUtil.ets`：基于窗口与容器断点驱动直板/展开态一多适配。

## 3. 验收标准

1. `hvigorw assembleHap` 零错误通过，且 `entry/src/ohosTest/` 单测逻辑完整无报错。
2. 全仓检索零 `V25Showcase` / `v25_` 硬编码残留；安全红线检查通过（`accessToken` 不落盘不打日志、单飞刷新无竞态、`build-profile.json5` 无签名密钥）。
3. `VoiceRecorder` 严格通过 `harmonyos` API 26 官方文档核验，具备麦克风权限动态申请、降噪开关、取消清理与异常兜底。
