# `arkui/` 质量、构建与测试规范

## 1. 构建与编译验证

- 工程环境：`compatibleSdkVersion: "5.0.0(12)"`、`targetSdkVersion: "26.0.0"`、`runtimeOS: "HarmonyOS"`、`modelVersion: "6.0.0"`、Stage Model。
- 提交前必须确认编译通过（在配置好 DevEco Studio / Command Line Tools 的环境下）：
  ```bash
  hvigorw assembleHap
  ```
- 注意：`hvigor/hvigor-config.json5` 中 `execution.typeCheck` 为 `false`（仅针对 hvigor 脚本），ArkTS 代码类型检查由 `CompileArkTS` 阶段严格执行（配合 `build-profile.json5` 的 `strictMode.caseSensitiveCheck: true`）。

## 2. 单元测试现状与扩展指南（`@ohos/hypium`）

- 根 `oh-package.json5` 引入 `@ohos/hypium: 1.0.19`（零运行时第三方依赖）。
- 已有单测：`entry/src/ohosTest/ets/test/SurfaceEvaluator.test.ets`（覆盖 `SurfaceFixtures.ets` 的 `sum`/`count`/`currency`/`setSurfaceValue`、`formatSurfaceCardTitle`/`daysBetween`/`@{trip/start}` 以及 `@__proto__.polluted` / `@constructor.prototype` 原型污染拦截）。
- **现状说明**：仓库目前尚未提交 `entry/src/ohosTest/module.json5` 与 `TestRunner` 骨架，且 `SseParser`、`PairUriParser`、`FormatUtil`、`NuonuoClient` 单飞刷新尚无单测覆盖；新增纯逻辑模块时，优先保持零 UI 依赖并在 `ohosTest/ets/test/` 补齐 Hypium 用例。

## 3. 未认证展示数据（Showcase）边界说明

- 当 `session.authenticated === false` 时，应用会展示交互式 Figma v25 演示数据（`SessionStore.showcaseMessagesFor`、`CompanionStore` 演示数据、`ItineraryTimelineCard`、`SubscriptionCleanupCard`），认证后聊天流切换为真实服务端数据。
- **已知现状**：`ArtifactLibraryView.ets` 在默认 `'全部'` 筛选下仍会在顶部展示 `V25_SHOWCASE_ARTIFACTS`，改动产物库时注意区分未认证演示态与已认证真实态，避免将演示数据写入远端接口。

## 4. 提交前检查清单（禁止事项）

- [ ] 确认未提交 `*.p12`、`*.cer`、`*.p7b`、`*.csr`、`*.jks`、`*.keystore`、`local.properties` 或包含明文签名口令的 `build-profile.json5`（`signingConfigs` 保持 `[]`）。
- [ ] 确认代码中零 `any`/`unknown`、零 V1 装饰器（`@State`/`@Prop`/`@Link`/`AppStorage`）、零 Emoji 图标。
- [ ] 确认 `hilog` 无任何 Token、密码、配对码或消息正文打印。
- [ ] 确认无页面直接拼接 `/v1/*` URL、直接读取 `AssetVault`、或把长期 Token 拼进 URL Query。
- [ ] 确认常规布局未使用 `display.isFoldable()` / `deviceInfo.deviceType`，且高危审批未走 `SurfaceCard`。
- [ ] 确认所有 `ImmersiveMaterial` 悬浮条均包在 `HdsImmersiveStripScope` 内。
