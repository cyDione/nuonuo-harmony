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
