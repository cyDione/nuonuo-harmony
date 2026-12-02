# Nuonuo Harmony v2 — Design System Master（SSOT）

> **单一视觉真相（Single Source of Truth）** · 适用于 `nuonuo-harmony`（HarmonyOS NEXT **API 26.0.0** · ArkUI V2 · **HDS-First**）  
> **Figma 参考源**：本地文件 `super-assistant 界面重设计`（`tjm9ZFHME0euKNX2GLnF3Z`）  
> - Variable Collections：`Nuonuo v27 · Porcelain Daylight`（`533:2437`）、`Nuonuo v27 · Grok OLED`（`533:2459`）  
> - 展板 Sections：`v27_01`（`533:2481` · 冷启动 / 主聊 / OLED 录音 `miniBar` / 伴随半模态）与 `v27_02`（`533:2715` · 动态归档 / 计划 / 两层分级设置 / 折叠屏 `HdsSideBar` 展开态）

---

## 1. 设计哲学：清透瓷白 × Muse 交互骨骼 × Grok 夜间克制

1. **白天 · 清透瓷白（Porcelain White Daylight）**：
   - 摒弃偏黄发昏的暖米色，采用 `#FFFFFF → #F6F7FA` 渐透日光瓷白画布 + `#FFFFFF` 纯白卡片与 AI 轻气泡 + `#EFF1F5` 冷润瓷灰用户气泡 + `#E7E9EF` 细描边，通透利落、久看不累。
   - **Muse 人情味对话流**：聊天采用**双向轻量气泡（类 IM）**，连续消息合并头部；**对话流极致干净**（仅轻打字脉冲与光球呼吸，零工具调用日志噪音）；独立高危撕票卡与 `SurfaceCard` 直接平铺不套气泡。
   - **克制编辑感衬线点缀**：正文与全部交互控件使用 **HarmonyOS Sans** 保证清晰易读；仅在**冷启动欢迎语、页面一级大标题、早晚简报与回忆编年史卡片**点缀衬线体（`Noto Serif SC` / 系统衬线）。
2. **夜间 · Grok OLED 纯黑静守（True OLED Night Quiet）**：
   - 100% 纯黑 `#000000` 底面 + `#111214` 炭黑卡片/AI 气泡 + `#1B1C20` 用户气泡 + `#27282D` 极细描边。
   - **零彩噪铁律**：夜间底栏激活态回归纯净白 **`#F4F4F5`**（绝不用刺眼大红）；品牌色仅留给糯糯形象本体、发送键与必要高亮；原生 `hdsEffect` 点光源强度自动减半、`IDLE` 态 0 节点挂载。

---

## 2. 色彩系统（全部 58 组色对通过 WCAG AA ≥ 4.5:1 校验）

机器可读定义见 [tokens.json](./tokens.json) 与 [tokens.css](./tokens.css)。

### 2.1 基础语义令牌

| Token | 白天 · 瓷白日光 | 夜间 · Grok OLED | 用途与对比度核验 |
| :--- | :--- | :--- | :--- |
| `surface.canvas` | `#F6F7FA`（顶缘渐亮 `#FFFFFF`） | `#000000` | Plane 0 根画布 |
| `surface.card` | `#FFFFFF` | `#111214` | 瓷白卡片、`HdsListItemCard`、AI 轻气泡 |
| `surface.subtle` | `#EFF1F5` | `#1B1C20` | 用户气泡、`TabSegmentButtonV2` 轨道、辅助底块 |
| `border.hairline` | `#E7E9EF` | `#27282D` | 0.65–1vp 细分割线与气泡描边 |
| `border.strong` | `#D4D8E2` | `#3A3C44` | 撕票虚线、焦点框、顶缘微高光 |
| `text.primary` | `#14151A` | `#F4F4F5` | 主文字（白天 17.02–18.23:1 / 夜间 17.05–19.11:1） |
| `text.secondary` | `#555966` | `#A1A1AA` | 次级说明文字（白天 6.52–6.98:1 / 夜间 7.31:1） |
| `text.tertiary` | `#6A6F7D` | `#8A8B94` | 时间戳与弱提示（白天 4.69–5.02:1 / 夜间 5.53:1） |
| `accent.dockActive` | 跟随当前强调色 | `#F4F4F5` | 底部 `HdsTabs` 选中态（夜间强制纯白） |
| `semantic.success` | `#216A55` | `#5AC18E` | 在线 / 完成 / 健康状态 |
| `semantic.warning` | `#A35208` | `#E8A642` | 外部待确认记忆 / 注意提醒 |
| `semantic.danger` | `#C22A36` | `#F26D78` | 高危审批 / 不可逆动作警示 |

### 2.2 六组服务端同步强调色（`/v1/settings/client-prefs`）

| 键名 | 名称 | 白天主色（白底 / 瓷白底对比度） | 夜间亮色（纯黑 / 炭黑卡对比度） | 夜间反色字 |
| :--- | :--- | :--- | :--- | :--- |
| `berry`（默认） | 绯珊瑚 | `#C83B4E`（5.01 / 4.68） | `#E8757E`（7.28 / 6.49） | `#141312` |
| `ink` | 徽墨 | `#1C1E24`（16.65 / 15.55） | `#E4E4E7`（16.55 / 14.77） | `#111214` |
| `mint` | 鼠尾草 | `#216A55`（6.45 / 6.02） | `#5CC298`（9.63 / 8.59） | `#101614` |
| `sea` | 暮海蓝 | `#265B85`（7.19 / 6.72） | `#6EA8D6`（8.24 / 7.35） | `#101418` |
| `grape` | 雾梅紫 | `#6A498F`（7.09 / 6.62） | `#B392D4`（7.98 / 7.12） | `#151218` |
| `slate` | 岩青灰 | `#475366`（7.78 / 7.27） | `#9AA5B8`（8.45 / 7.54） | `#111316` |

---

## 3. 排版、间距与圆角标尺

- **字体栈**：正文与控件全站 `HarmonyOS Sans`；欢迎语 / 一级页面大标题 / 早晚简报 / 回忆编年史轻点缀衬线体（`Noto Serif SC` / 系统衬线）；金额、时间、计数、模型用量统一启用等宽数字 `fontFeatureSettings: '"tnum" on'`。
- **字阶**：`heroSerif 26fp (lh 34)` · `cardSerif 18fp (lh 25)` · `sectionTitle 16fp` · `body 15fp (lh 23)` · `label 13.5fp` · `caption 12fp`。
- **间距节奏（4/8vp 网格）**：`4 / 8 / 12 / 16 / 20 / 24 / 32vp`；最小触控热区 **`48×48vp`**；相邻交互按钮间距 **`≥ 8vp`**。
- **圆角**：`sm 10vp` · `md 16vp` · `bubble 18vp（尾角 6vp）` · `lg 22vp` · `sheet 28vp` · `pill 999vp`。

---

## 4. 官方糯糯形象与 Lucide 图标体系

1. **糯糯 AI 形象本体（`assets/mochi-*.svg`）**：
   - 严格沿用 Figma `00_Components / Mochi / MiniBar 56x56`（`463:4668`）与 `v26_02` 纯净大福轮廓及表情规范（`idle` 双圆目+在线绿点、`working` 专注眨眼、`listening` 侧耳倾听、`waiting` 仰望琥珀珠 `#F59E0B`、`sleep` 柔和横目）。
   - 本体颜色动态绑定当前激活的 6 组强调色 Token（默认 `berry`）。
   - 空间光晕继承 `Spec A · HdsMochiLightOrb`（`485:11761`）：`ImmersiveStyle.ULTRA_THIN`、`IDLE` 态 0 节点点光源、`WORKING`/`ALERT` 发射器仅传 `pointLight({ options })`、受光输入栏传 `illuminatedType: BORDER_CONTENT`。
2. **全站功能图标（100% 统一 [Lucide](https://lucide.dev/)）**：
   - 规格：`24×24` viewBox、`stroke-width="1.75"`、`stroke-linecap="round"`、`stroke-linejoin="round"`。
   - **HarmonyOS API 26 SVG 着色约束**：入库 `entry/src/main/resources/base/media/ic_lucide_<name>.svg` 时统一将 `currentColor` 规范化为 `#000000`，ArkUI 中使用 `Image($r('app.media.ic_lucide_...')).supportSvg2(false).fillColor(token)` 实现**单文件明暗/6 色动态着色**（避开 API 21+ 开启 `supportSvg2(true)` 时 `fill="none"` 描边 SVG 的 `.fillColor()` 失效问题）。
   - **严禁**：`Canvas` 手绘常规 UI 图标、Emoji 替代界面图标、为明暗态复制多份重复 SVG。

---

## 5. API 26 HDS-First 强制组件映射（严禁手搓样式替代）

| 界面区域 | 强制使用的 API 26 / HDS 原生能力 | 严禁做法 |
| :--- | :--- | :--- |
| 根导航与标题栏 | `HdsNavigation` + `HdsNavDestination` 原生 `titleBar`（`ScrollEffectType.GRADIENT_BLUR` + `systemMaterialEffect: ADAPTIVE` + `bindToScrollable`） | 手搓 `SecondaryPageHeader` 与自定义模糊遮罩 |
| 3 栏底栏 + 糯糯球 | `HdsTabs` + `.barFloatingStyle({ barBottomMargin, gradientMask, systemMaterialEffect, miniBar })` + `HdsTabsController.applyMiniBarStyle`（录音/TTS/审批原生展开）与 `applyHideAnimation`/`applyShowAnimation` | 裸 `Tabs(barHeight: 0)` 手搓底栏、空 `Navigation` 套壳 `HdsImmersiveStripScope` |
| 折叠屏展开态分屏 | `HdsSideBar`（`SideBarContainerType.Embed`）+ API 26 `ContainerReader` | 抽屉式汉堡菜单、硬判 `deviceType`/`isFoldable()` |
| 列表与两层分级设置 | `HdsListItem`（含 API 26 `HdsListItemStateStylesOptions`）+ `HdsListItemCard` | 手写 `Row + Divider` 伪造列表项 |
| 浮层、分段、标签、提示 | 通用 `.systemMaterial(...)`（`bindSheet`/`PopupV2`/`Menu`/`Dialog`）、`TabSegmentButtonV2` / `CapsuleSegmentButtonV2`、`ChipV2` / `ChipGroupV2`、`HdsSnackBar`、`SwipeRefresherV2` | 手搓 Toast/弹窗蒙层与非原生分段器 |
| 对话阅读、列表与音频 | `SelectionContainer`（跨节点划词复制）、`LazyColumnLayout` / `LazyVWaterFlowLayout` + `@ReusableV2`、`WithEnv` / `@CustomEnv`、`@ComponentActive` / `@ComponentInactive`、`AudioCapturer.setNoiseReductionMode()`、`notificationManager.openNotificationSettingsWithResult()` | 非复用全量渲染长列表、无降噪裸录 |
