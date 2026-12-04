# `arkui/` ArkTS 严格类型规范

`build-profile.json5` 开启了 `strictMode: { caseSensitiveCheck: true, useNormalizedOHMUrl: true }`，全仓严格遵守 ArkTS 静态检查规则（零 `any` / `unknown`、零隐式未类型化对象字面量）。

## 1. 强类型规则（基于真实代码约定）

1. **严禁使用 `any` 与 `unknown`**：
   - 全仓可执行代码中 `any`/`unknown` 数量必须保持为 `0`（避免触发 `arkts-no-any-unknown`）。
   - 通用 JSON 容器字段使用显式 `Record<string, Object | null>` 或 `Array<Object | null>`（参考 `SurfaceEvaluator.ets` 与 `Models.ets`）。
2. **禁止未类型化对象字面量（`arkts-no-untyped-obj-literals`）**：
   - 所有 HTTP 请求体、响应 DTO、组件参数、回调载荷必须在 `Models.ets` 或当前模块显式定义 `interface`（参考 `NuonuoClient.ets` 的 `CreateSkillPayload`、`FeedReactPayload`、`MoodUpdatePayload`）。
   - 变量声明与循环变量显式标注类型（如 `for (let i: number = 0; i < list.length; i++)`）。
3. **禁止动态增删对象属性与结构化对象展开**：
   - 不可在运行时对 DTO 做 `delete obj.key` 或隐式 `{ ...dto, field }` 克隆；更新 DTO 时按接口字段构造显式对象字面量（参考 `ChatStore.ets`、`CompanionStore.ets`）。
   - 数组修改用 `slice()` / `concat()` / `filter()` 返回新数组以正确触发 `@Trace`。
4. **异常捕获与 JSON 反序列化**：
   - `catch (error)` 标注 `error: Object` 或在块内做显式收窄：`error instanceof NuonuoApiError`、`error instanceof Error`、`error as BusinessError`。
   - `JSON.parse(...)` 结果必须立即显式断言为具体接口 `JSON.parse(raw) as TargetDto`。

## 2. ArkUI V2 组件声明规范

- 组件结构体一律使用 `@ComponentV2 export struct XxxView`，严禁 `@Component`。
- 内部私有状态用 `@Local`，外部入参用 `@Param`（必填用 `@Require @Param`），回调事件用 `@Event`，派生属性用 `@Computed`，状态联动监听用 `@Monitor`。
- 单例 Store 注入统一写法：
  ```ets
  @Local private session: SessionStore = StoreHub.get().session;
  @Local private win: WindowUtil = WindowUtil.get();
  ```
- 文件导入路径严格区分大小写（`caseSensitiveCheck: true`），严禁依赖 macOS 不区分大小写文件系统掩盖拼写错误。

## 3. ArkUI V2 响应式更新红线（防实时数据冻死）

1. **禁止向私有 `@Builder` 传入 2 个及以上按值参数承载动态状态**：
   - 依 HarmonyOS 官方规范（`arkts-builder.md`），`@Builder` 按值传参或存在 2 个及以上参数（未使用 `UIUtils.makeBinding`）时，调用方状态更新**不会**重新触发 `@Builder` 内 UI 刷新（会导致首次渲染后永久冻死）。
   - 正确做法：私有 `@Builder` 不传动态对象参数，直接通过 `this` 读取 `@Local` / `@Computed` / `@ObservedV2` `@Trace` 字段（参考 `ActivityDetailViews.ets`）。
2. **`ForEach` 稳定键 + 子组件直连 `@Trace` Store**：
   - `ForEach` 在键值未变时会直接复用已有节点且不重新执行 itemGenerator；切勿指望稳定 `id` 键把新的纯 DTO 覆盖传进子组件。
   - 列表项需要实时原地刷新且避免闪烁重建时，抽取独立 `@ComponentV2` 子组件仅接收稳定 `id`（如 `ticketId` / `stepId`），内部通过 `@Computed` 直连 Store 的 `@Trace` 数组与序列号（参考 `ActivityTicketCard`、`ActivityTimelineStepRow`）。
3. **推栈详情页禁止仅靠冻结快照渲染进行中状态**：
   - `NavPathStack` 参数在推栈时冻结；对可能继续演进的对象（如运行中的步骤详情 `ActivityStepPage`），须同时传 `ticketId` + `phaseKey` 并优先从 Store 实时查询最新条目，仅将路由对象作为兜底快照。

## 4. ArkUI V2 动效与过渡红线（防硬切失效）

1. **`@Monitor` 与 `animateTo` 必须配合 `UIUtils.applySync`（API 22+）**：
   - ArkUI V2 修改 `@Local`/`@Trace` 时通过微任务异步标脏，而 `UIContext.animateTo` 会立刻刷新已标脏节点来捕捉首/尾帧；在 `@Monitor` 中或连续修改首帧后直接调 `animateTo` 会因标脏延迟导致**动效彻底丢失（硬切）**。
   - 正确做法：先通过 `setTimeout(..., 0)` 跳出 `@Monitor` 微任务（防止嵌套 `applySync` 被跳过），再用 `UIUtils.applySync(() => { /* 首帧 */ })` + `NuonuoMotion.animateV2(this.getUIContext(), param, () => { /* 尾帧 */ })`（内部调用 `UIUtils.applySync`）确保首尾帧 100% 同步捕获。
2. **`TransitionEffect.combine(...)` 的 `.animation()` 必须挂在链首**：
   - 依 HarmonyOS 官方规范（`ts-transition-animation-component.md`），`.animation(param)` **自上而下**沿 `.combine(...)` 传递；若把 `.animation()` 写在链尾，前面的 `OPACITY` / `translate` 在非 `animateTo` 触发时会失去动效直接硬切。
   - 正确写法：`TransitionEffect.OPACITY.animation(param).combine(TransitionEffect.scale(...)).combine(TransitionEffect.translate(...))`。
3. **跨 Store 更新驱动列表位移动效必须由 UI 层 `@Local` 编排**：
   - 纯 Store 内替换数组不在任何 `UIContext.animateTo` 作用域内，会导致 `ForEach` 既有项直接瞬移下移；需在页面层维护 `@Local` + `@ObservedV2` 编排态（如 `ActivityDetailPage` 的 `AnimatedPhaseState`），在 `NuonuoMotion.animateV2(...)` 闭包内执行 `unshift` 与属性变更，让既有行平滑下移、连接线向上延长、新步骤顶部弹出。
