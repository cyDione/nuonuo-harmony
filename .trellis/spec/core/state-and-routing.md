# `core/` V2 状态管理与路由规范

## 1. 100% 纯 ArkUI V2 状态管理（全仓硬规范）

代码库全面采用 ArkUI State Management V2，**禁止混用 V1 装饰器或 `AppStorage`**：
- **Store 模型层**：全部核心 Store 标注 `@ObservedV2`，响应字段标注 `@Trace`，派生状态使用 `@Computed`，响应副作用使用 `@Monitor`（已落地 8 个 `@ObservedV2` 类：`SessionStore`、`CompanionStore`、`ChatStore`、`ObservableMessage`、`ConversationStreamState`、`ApprovalStore`、`AppRouter`、`WindowUtil`）。
- **组件消费层**：使用 `@ComponentV2`，通过 `@Local` 持有单例引用，例如：
  ```ets
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private chat: ChatStore = StoreHub.get().chat;
  @Local private win: WindowUtil = WindowUtil.get();
  ```
  组件属性使用 `@Param`、事件回调使用 `@Event`、双向绑定使用 `!!`（如 `.bindSheet(this.mobileCompanionOpen!!, ...)`）。
- **禁止使用**：`@Component`、`@Observed`、`@State`、`@Prop`、`@Link`、`@Provide`、`@Consume`、`@StorageProp`、`@StorageLink`、`AppStorage`。

## 2. 细粒度更新与不可变集合触发

- **流式文本零整表重绘**：`ChatStore.ets` 将每条消息包装为 `@ObservedV2 class ObservableMessage`，流式 `reply.delta` 只改写单个实例的 `found.text`，避免触发外层 `List` 重排。
- **对象与数组变更**：修改嵌套 DTO 或数组型 `@Trace` 字段时，构造新的显式克隆对象或使用 `slice()` / `concat()` / `filter()` 替换引用，确保 V2 观察者精确感知变化且符合 ArkTS 严格类型规范。

## 3. 能力协商、RBAC 门控与路由

- **RBAC 与能力门控（`SessionStore.ets`）**：
  - 优先使用 `session.hasScope('approvals' | 'tasks:read' | 'tasks:write' | 'admin')` 与 `session.isAdmin()` 门控审批、工单与管理页签（已在 `ApprovalStore`、`CompanionStore`、`StoreHub` 广泛使用）。
  - 接入服务端可选/新增能力时，必须调用 `session.hasFeature(name)` 检查 `GET /v1/hello` 返回的 `features` 列表并做优雅降级，**禁止硬编码判断服务端版本号**（注意：`hasFeature()` 已在 `SessionStore` 实现，新增可选特性时应优先接入）。
- **二级推栈路由（`AppRouter.ets`）**：
  - 统一使用 `SecondaryRoutes` 常量（17 个路由：`MAIN_CHAT`, `SIDE_CHAT`, `CONNECT`, `LIBRARY`, `ARTIFACT_PREVIEW`, `PERMISSIONS`, `MODEL_ROUTING`, `MOOD_DETAIL`, `MEMORIES`, `SOURCES_ROUTINES`, `ROUTINES`, `DEVICES_SESSIONS`, `APPEARANCE`, `PROACTIVE`, `SKILLS`, `PROVIDERS`, `USAGE`, `NOTIFICATIONS`），在 `NuonuoShell.RouteDestination` 集中分发并渲染 `HdsNavDestination`。
  - 严禁在业务页面里直接绕过 `AppRouter` 硬编码字符串路由名。
