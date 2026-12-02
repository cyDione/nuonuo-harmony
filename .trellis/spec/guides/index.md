# Nuonuo Harmony 共享思维指南

> 在编写 HarmonyOS NEXT / ArkTS / ArkUI V2 代码前，先核对跨层数据流、Protocol 2.0 边界与共享基础设施清单。

---

## 可用指南

| 指南 | 用途 | 何时阅读 |
| --- | --- | --- |
| [跨层思维指南](./cross-layer-thinking-guide.md) | 梳理模块单向分层、Protocol 2.0 消费边界、SSE→V2 细粒度追踪、Surface 隔离与多形态断点联动 | 改动跨越 `core` / `shared` / `features`，或新增接口、SSE 事件、卡片类型、导航路由 |
| [代码复用指南](./code-reuse-thinking-guide.md) | 查阅已有单实例基础设施与共享组件，防止页面重复拼装网络/样式/材质 | 新建组件、Store 方法、格式化工具、材质容器或弹窗前 |

---

## 快速触发检查

### 改动前必查
- [ ] **单向依赖**：`core/auth` / `core/api` / `core/audio` 绝不反向依赖 `features/` 或 `shared/`；UI 页面绝不直接拼 `/v1/*` URL 或直接读 `AssetVault`。
- [ ] **纯 ArkUI V2**：全仓统一 `@ComponentV2` + `@ObservedV2` + `@Trace` + `@Local` + `@Param`，**零 V1 状态装饰器、零 `AppStorage`**。
- [ ] **安全红线**：`accessToken` 仅驻留内存；`refreshToken` 经 `@kit.AssetStoreKit` 原子持久化；单飞刷新先落盘后放行；受保护资源走 `POST /v1/auth/resource-ticket`；`hilog` 零令牌/正文输出。
- [ ] **多形态驱动**：常规布局只由 `WindowUtil` 横纵断点驱动，禁止 `display.isFoldable()` / `deviceInfo.deviceType` 控制常规布局（`foldStatusChange` 仅用于半折悬停折痕避让）。
- [ ] **安全隔离**：高危审批（`/v1/approvals`）永远走硬编码 `PaymentTicketCard`，绝不进入生成式 `SurfaceCard`。
- [ ] **编译验证**：改动后确保 `hvigorw assembleHap` 通过且未引入签名证书/口令或 `local.properties`。

### 改值前先全局搜索（强制）

```bash
rg "<symbol_or_route_or_token>" entry/src
```
