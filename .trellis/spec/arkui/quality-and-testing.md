# `arkui/` 质量、构建与测试规范（API 26 HDS-First）

## 1. 构建与编译验证

- 工程环境：`compatibleSdkVersion: "26.0.0"`、`targetSdkVersion: "26.0.0"`、`runtimeOS: "HarmonyOS"`、Stage Model、`strictMode.caseSensitiveCheck: true`。
- 提交代码前必须确认编译通过：
  ```bash
  hvigorw assembleHap
  ```

## 2. 单元测试规范（`@ohos/hypium`）

- 根 `oh-package.json5` 引入 `@ohos/hypium`（零运行时第三方依赖）。
- 纯逻辑层（`SurfaceEvaluator`、`SseParser`、`PairUriParser`、`FormatUtil`、`NuonuoClient` 单飞刷新状态机）必须保持零 UI 依赖，并在 `entry/src/ohosTest/ets/test/` 维护 Hypium 单元测试。

## 3. 真数据与本地视觉预览模式边界

- **主路径 100% 真实 `/v1/*` 协议数据**：未配对时进入独立清透瓷白欢迎页（`WelcomeView`），严禁在未认证默认路径或已认证界面中注入硬编码演示数据。
- **可选「本地视觉预览模式」**：仅允许作为设置深处（及欢迎页底部隐蔽入口）显式开启的开关存在，默认 `false`；开启期间隔离所有远端写操作，绝不将本地预览数据写入真实服务端。

## 4. 提交前强制检查清单（结合 `trellis-check` + `ui-ux-pro-max/pro-rules.md`）

- [ ] **安全与签名**：未提交 `*.p12`、`*.cer`、`*.p7b`、`*.csr`、`*.jks`、`*.keystore`、`local.properties`；`build-profile.json5` 中 `signingConfigs` 保持 `[]`；`hilog` 零 Token/密码/配对码/消息正文打印。
- [ ] **API 26 + HDS-First**：无裸 `Tabs` 手搓底栏、无空 `Navigation` 材质套壳、无手写 `Row+Divider` 替代 `HdsListItem`/`HdsListItemCard`、无手搓 `SecondaryPageHeader`；所有新用 API 26 接口均核验过 `harmonyos` 官方文档。
- [ ] **类型与图标**：零 `any`/`unknown`、零 V1 装饰器、零 `Canvas` 常规 UI 图标、零 Emoji 结构图标；全部 Lucide SVG 使用单文件 `ic_lucide_*.svg` + `supportSvg2(false)` + `.fillColor(token)`。
- [ ] **协议与隔离**：无 UI 页面直接拼接 `/v1/*` 或读取 `AssetVault`；受保护资源/ArkWeb 全部走 30s `resource-ticket`；高危审批走物理隔离 `PaymentTicketCard` 而非 `SurfaceCard`。
- [ ] **无障碍与多形态**：明暗模式独立满足 WCAG AA ≥ 4.5:1（夜间底栏激活纯白 `#F4F4F5`）、触控热区 ≥ 48vp、相邻间距 ≥ 8vp、长按语音取消优先上滑并配单点取消按钮、直板与展开态断点切换不断流。
