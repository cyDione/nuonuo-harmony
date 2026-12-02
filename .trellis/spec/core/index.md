# `core/` 开发规范（认证、网络与 SSE、V2 状态管理、路由）

> 鸿蒙客户端核心逻辑层（`entry/src/main/ets/core/` 与 `entryability/`），独立于页面 UI。

---

## 开发前检查清单（Pre-Development Checklist）

修改 `entryability/` 或 `core/` 前必读：
1. [目录结构与分层边界](./directory-structure.md) — `entryability`、`core/auth`、`core/api`、`core/store`、`core/router`、`core/audio` 职责与单向依赖
2. [认证与安全红线](./auth-and-security.md) — 内存 `accessToken`、`AssetVault`（`@kit.AssetStoreKit`）、单飞刷新先落盘后放行、配对码与扫码、临时资源票据、`hilog` 脱敏
3. [网络与 SSE 实时流规范](./network-and-sse.md) — `NuonuoClient`、`PATCH` 兼容降级、`SseParser` 跨 chunk UTF-8/CRLF、`sseGen` 防竞态、静默忽略未知事件、前后台重连增量补齐、`clientId` 幂等
4. [V2 状态管理与路由规范](./state-and-routing.md) — 100% ArkUI V2、`StoreHub` 单例注入、`ObservableMessage` 24ms 节流、`AppRouter` 17 路由与权限门控
5. 共享指南：[跨层思维指南](../guides/cross-layer-thinking-guide.md)

---

## 层级定位

- **目录**：`entry/src/main/ets/entryability/`、`entry/src/main/ets/core/`
- **编译验证**：`hvigorw assembleHap`（或 DevEco Studio 构建）
