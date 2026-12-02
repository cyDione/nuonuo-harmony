# 子任务 2 技术设计：API 26 纯净工程底座与核心协议层

## 1. 工程骨架配置（100% API 26.0.0）

从 `archive/v25-prototype` 移植基础 Stage Model 配置文件并升级对齐 API 26.0.0：
- `build-profile.json5`：**`compatibleSdkVersion: "26.0.0"`**、`targetSdkVersion: "26.0.0"`、`signingConfigs: []`、`strictMode: { caseSensitiveCheck: true, useNormalizedOHMUrl: true }`。
- `AppScope/app.json5`、`AppScope/resources/`（含 `fontSizeScale: "followSystem"`, `fontSizeMaxScale: "1.75"`）、`hvigor/`、`hvigorfile.ts`、`oh-package.json5`（含 `@ohos/hypium`）。
- `entry/src/main/module.json5`：
  - 声明权限：`ohos.permission.INTERNET`、`ohos.permission.GET_NETWORK_INFO`、新增 **`ohos.permission.MICROPHONE`**（带 `reason` 资源字符串与 `usedScene` 前台场景说明）。
  - 保留深链 `nuonuo://pair` 技能配置。
- `entry/src/main/resources/base/media/`：仅放置官方 4 态 Mochi SVG（从 `design-system/nuonuo-harmony/assets/` 同步）与首批核心单文件 Lucide SVG（`ic_lucide_*.svg`，`stroke="#000000"`、`stroke-width="1.75"`），零 `v25_*` 历史冗余素材。

## 2. 审计移植 vs 全新重写边界

| 模块 | 策略 | 改造与净化要点 |
| :--- | :--- | :--- |
| `core/auth/{AssetVault,PairUriParser,ServerRegistry}.ets` | 审计移植 | 保持 `AssetStoreKit` 硬件加密 `refreshToken`；清理 `ServerRegistry` 中 `v25` 注释与多余旧设置字段 |
| `core/api/SseParser.ets` | 审计移植 | 保持跨 TCP chunk UTF-8 解码、`pendingCarryCr` 帧切分与未知事件静默忽略 |
| `core/api/Models.ets` | 审计移植 + 精简 | `RootTab` 严格收为 3 项（`CHAT=0, FEED=1, PROGRESS=2`）；`MochiStatus` 补齐 `LISTENING` / `RECORDING` / `SLEEP`；新增 `TranscribeResult` 接口；删除无关展示字段 |
| `core/api/NuonuoClient.ets` | 审计移植 + 增强 | 保持单飞刷新（`refreshPromise` 原子串行）、能力协商、`resource-ticket`、幂等 `clientId`；**新增 `transcribeAudio(wavBytes: Uint8Array, filename?: string): Promise<TranscribeResult>`**（`POST /v1/transcribe`，multipart 字段 `file`，校验 `<= 25MB`） |
| `core/audio/TtsPlayer.ets` | 审计移植 | 保持 `@kit.MediaKit` 播报并暴露播放进度/暂停状态回调供 `HdsTabs.miniBar` 展开态联动 |
| `core/audio/VoiceRecorder.ets` | **全新编写** | 基于 API 26 `@kit.AudioKit` `AudioCapturer`：`SourceType.SOURCE_TYPE_VOICE_MESSAGE` + 16kHz/16-bit/mono PCM；启动前调用 `getSupportedNoiseReductionModes()`，支持时启用 `NoiseReductionMode.PURE_VOCALS` 否则回退 `FIDELITY`；实时输出分贝电平（0..1）驱动波形条；松手封装标准 44 字节 RIFF WAV 头返回 `Uint8Array`；取消时零泄漏释放资源；使用 `@kit.AbilityKit` `abilityAccessCtrl` 动态申请麦克风权限 |
| `core/store/*`（`SessionStore`、`ChatStore`、`ApprovalStore`、`CompanionStore`、`StoreHub`） | **100% 全新重写** | 纯 ArkUI V2（`@ObservedV2` / `@Trace`），**彻底零 `V25Showcase` 污染**；主路径 100% 驱动于 `/v1/*` 接口，仅在 `SessionStore` 提供默认 `false` 的 `localPreviewMode: boolean` 开关；`SessionStore` 支持 6 组强调色（`berry/ink/mint/sea/grape/slate`）双向同步；`ChatStore` 保持 24ms流式 delta 合并与 `?after=` 前台增量补齐；`ApprovalStore` 严格维护 2/3 档审批状态 |
| `core/router/AppRouter.ets` | **全新编写** | 适配 `HdsNavigation` `NavPathStack`，明确定义二级推栈路由常量（`SETTINGS`、设置子页、`MOOD_DETAIL`、`MEMORIES`、`ARTIFACT_PREVIEW`、`SIDE_CHAT`、`CONNECT_SERVER`） |
| `shared/theme/NuonuoTheme.ets` | **全新编写** | 1:1 映射 `design-system/nuonuo-harmony/tokens.json`（清透瓷白 `#FFFFFF → #F6F7FA` + Grok OLED `#000000` + 6 组 WCAG AA 强调色），配合 API 26 `WithEnv` / `@CustomEnv`（`NUONUO_THEME_ENV`）下发 |
| `shared/layout/WindowUtil.ets` | **全新编写** | 仅维护窗口横纵断点（`<600vp` 直板 / `>=600vp` 展开态）、安全避让区与键盘高度/动画曲线；零 `isFoldable()` / `deviceType` 布局分支，零悬停/握姿历史包袱 |
| `shared/surface/SurfaceEvaluator.ets` + `shared/utils/FormatUtil.ets` | 审计移植 | 保持零 `eval` 求值、原型污染硬拦截与 Hypium 单测 |
| `entryability/EntryAbility.ets` + `pages/Index.ets` | **全新编写** | 初始化窗口、深链解析、前后台 SSE 挂起/补齐；`Index.ets` 提供可编译验证的最小 `WithEnv` 主题挂载壳（子任务 3 接入完整 `NuonuoShell`） |

## 3. 安全与编译验收边界

- `hvigorw assembleHap`（使用本机 `/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw`）零报错通过。
- 全仓零 `V25Showcase` / `v25_` / `any` / `unknown` / V1 装饰器残留。
- `entry/src/ohosTest/ets/test/` 补齐 `SurfaceEvaluator.test.ets`、`SseParser.test.ets` 与 `PairUriParser.test.ets`。
- 回滚策略：全部在 `feat/v2-hds-redesign` 独立提交，出问题可原子回退单批 commit，不影响 `main` 与 `archive/v25-prototype`。
