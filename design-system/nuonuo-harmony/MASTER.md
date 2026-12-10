# Nuonuo Harmony v2 — Design System Master（SSOT）

> **单一视觉真相（Single Source of Truth）** · 适用于 `nuonuo-harmony`（HarmonyOS NEXT **API 26.0.0** · ArkUI V2 · **HDS-First**）  
> **配套可检查 UI 工程规范**：基础底线、去 AI 味、HDS 控件选型与细节打磨验收项见 [`UI-SPEC.md`](./UI-SPEC.md)  
> **Figma 参考源**：本地文件 `super-assistant 界面重设计`（`tjm9ZFHME0euKNX2GLnF3Z`）  
> - Variable Collections：`Nuonuo v27 · Porcelain Daylight`（`533:2437`）、`Nuonuo v27 · Grok OLED`（`533:2459`）  
> - 展板 Sections：`v27_01`（`533:2481` · 冷启动 / 主聊 / OLED 录音 `miniBar` / 伴随半模态）与 `v27_02`（`533:2715` · 动态归档 / 计划 / 两层分级设置 / 折叠屏 `HdsSideBar` 展开态）

---

## 1. 设计哲学：清透瓷白 × Muse 交互骨骼 × Grok 夜间克制

1. **白天 · 清透瓷白（Porcelain White Daylight）**：
   - 摒弃偏黄发昏的暖米色，全局采用 `#FFFFFF → #F6F7FA` 渐透日光瓷白画布 + `#FFFFFF` 纯白卡片 + `#E7E9EF` 细描边；**主聊与侧聊专属画布采用 `#F0F0F0` 纯中性浅灰底**（零偏蓝），衬托 **`#FFFFFF` 纯白 AI 气泡**（`#E2E2E2` 纯中性细边）与跟随 6 组强调色（`accent.brand` / `accent.onBrand`）的用户气泡，通透利落、久看不累。
   - **Muse 人情味对话流与顶部居中形象**：聊天页顶栏水平居中展示官方糯糯形象（原始 `52×38vp` 的 1.3 倍，即 `67.6×49.4vp`，置于直径 `72.8vp` 的 HDS 圆圈内）并将可配置助手名紧贴其下，轻点直达伴随面板；左侧会话切换钮收敛为纯 Lucide 图标（`messages_square`）零重复文字，输入区回归标准麦克风（空草稿长按录音/松手发送/上滑取消）/发送（有文本或附件）/停止（生成中）图标且录音态同样不重复显示糯糯形象；对话流本身保持双向轻量气泡（连续消息合并头部、零工具调用日志噪音），独立高危撕票卡与 `SurfaceCard` 直接平铺不套气泡。
   - **聊天附件**：收发文件、音频、媒体相册与待发附件复用助手气泡的纯白表面和中性细边。浅色卡片带外投影，多图共用一个外框；夜间改用炭灰表面与细边。
   - **克制编辑感衬线点缀**：正文与全部交互控件使用 **HarmonyOS Sans** 保证清晰易读；仅在**冷启动欢迎语、页面一级大标题、早晚简报与回忆编年史卡片**点缀衬线体（`Noto Serif SC` / 系统衬线）。
2. **夜间 · Grok OLED 纯黑静守（True OLED Night Quiet）**：
   - 100% 纯黑 `#000000` 底面 + `#121214` 炭黑卡片 + `#2B2B2B` AI 气泡（边 `#3A3A3D`）+ 跟随 6 组强调色的用户气泡 + `#1C1D20` 次级底面 + `#232429` 中性选中态 + `#27282D` 极细描边（全站零冷蓝灰）。
   - **零彩噪铁律**：夜间底栏激活态回归纯净白 **`#F4F4F5`**（绝不用刺眼大红）；选中列表行/芯片默认使用中性炭灰 `activeNeutralBg`（`#232429`）+ `activeNeutralBorder`（`#3A3C42`）；品牌色仅留给糯糯形象本体、主 CTA 发送键与必要高亮；原生 `hdsEffect` 点光源强度自动减半、`IDLE` 态 0 节点挂载。

---

## 2. 色彩系统（全部 58 组色对通过 WCAG AA ≥ 4.5:1 校验）

机器可读定义见 [tokens.json](./tokens.json) 与 [tokens.css](./tokens.css)。

### 2.1 基础语义令牌

| Token | 白天 · 瓷白日光 | 夜间 · Grok OLED | 用途与对比度核验 |
| :--- | :--- | :--- | :--- |
| `surface.canvas` | `#F6F7FA`（顶缘渐亮 `#FFFFFF`） | `#000000` | Plane 0 根画布（动态 / 计划 / 设置 / 侧栏） |
| `surface.chatCanvas` | `#F0F0F0` | `#000000` | 主聊与侧聊的中性灰画布，展开态会话侧栏沿用同一颜色。浅色助手气泡为纯白 `#FFFFFF` |
| `surface.card` | `#FFFFFF` | `#121214` | 瓷白卡片、`HdsListItemCard` |
| `surface.subtle` | `#EFF1F5` | `#1C1D20` | 输入框、次级按钮、未选胶囊底块 |
| `surface.assistantBubble` | `#FFFFFF` | `#2B2B2B` | 助手回复气泡与 `TypingPulseBubble` 共享底面（白天与 `text.primary` 18.23:1、`text.secondary` 6.98:1；夜间 12.88:1 / 5.52:1） |
| `surface.segmentTrack` | `#EBEEF4` | `#18181B` | `TabSegmentButtonV2` 轨道底面 |
| `surface.segmentSelected` | `#FFFFFF` | `#2C2D32` | `TabSegmentButtonV2` 选中抬升滑块（夜间严禁暗于轨道） |
| `surface.controlTrack` | `#DDE1EC` | `#323338` | `Slider` / `Progress` 未填充轨道 |
| `surface.activeNeutralBg` | `#FFFFFF` | `#232429` | 侧边栏/列表/芯片中性激活底块（避免暗红彩噪） |
| `surface.glassTint` | `#E0FFFFFF` | `#CC141417` | HDS 沉浸材质暗态回退底色 |
| `surface.topBarButtonBg` | `#E6FFFFFF` | `#E61E1F23` | 顶栏按钮中性回退底色 |
| `border.hairline` | `#E7E9EF` | `#27282D` | 0.65–1vp 细分割线与卡片/控件描边 |
| `border.assistantBubble` | `#E2E2E2` | `#3A3A3D` | 助手回复气泡、`TypingPulseBubble` 0.85vp 纯中性细描边与浅色助手气泡内 Markdown 代码/表格边框 |
| `border.activeNeutralBorder` | `#E7E9EF` | `#3A3C42` | 中性激活行/芯片描边 |
| `border.strong` | `#D4D8E2` | `#3F3F46` | 撕票虚线、焦点框、选中中性描边 |
| `text.primary` | `#14151A` | `#F4F4F5` | 主文字（白天 17.02–18.23:1 / 夜间 15.33–19.11:1） |
| `text.secondary` | `#555966` | `#A1A1AA` | 次级说明与未选态文字（白天 6.52–6.98:1 / 夜间 6.58–8.19:1） |
| `text.tertiary` | `#6A6F7D` | `#8A8B94` | 时间戳与弱提示（白天 4.69–5.02:1 / 夜间 4.98–6.20:1） |
| `accent.dockActive` | 跟随当前强调色 | `#F4F4F5` | 底部 `HdsTabs` 选中态（夜间纯白无底块背景） |
| `semantic.success` | `#216A55` | `#5AC18E` | 在线 / 完成 / 健康状态（底 `#162B22` / 边 `#2B5944`） |
| `semantic.warning` | `#A35208` | `#E8A642` | 外部待确认记忆 / 注意提醒（底 `#2E2212` / 边 `#5E441E`） |
| `semantic.danger` | `#C22A36` | `#F26D78` | 高危审批 / 不可逆动作警示（底 `#33181C` / 边 `#662C34`） |

### 2.2 六组服务端同步强调色（`/v1/settings/client-prefs`）

| 键名 | 名称 | 白天主色（白底 / 瓷白底对比度） | 夜间亮色（炭黑卡 / soft 对比度） | 夜间反色字 |
| :--- | :--- | :--- | :--- | :--- |
| `berry`（默认） | 绯珊瑚 | `#C83B4E`（5.01 / 4.68） | `#E8757E`（6.48 / 5.80） | `#141213` |
| `ink` | 徽墨 | `#1C1E24`（16.65 / 15.55） | `#E4E4E7`（14.75 / 11.76） | `#111214` |
| `mint` | 鼠尾草 | `#216A55`（6.45 / 6.02） | `#5CC298`（8.58 / 6.93） | `#0E1613` |
| `sea` | 暮海蓝 | `#265B85`（7.19 / 6.72） | `#6EA8D6`（7.34 / 6.05） | `#0E1419` |
| `grape` | 雾梅紫 | `#6A498F`（7.09 / 6.62） | `#B392D4`（7.11 / 6.17） | `#151218` |
| `slate` | 岩青灰 | `#475366`（7.78 / 7.27） | `#9AA5B8`（7.53 / 6.27） | `#111316` |

> **聊天气泡与浅色 Markdown 对比约束**：主聊与侧聊浅色画布统一采用 `surface.chatCanvas`（`#F0F0F0` 纯中性灰），聊天流时间戳/系统提示/撤回弱文案在浅色聊天画布上使用 `text.secondary`（`#555966`，6.13:1）保障 ≥ 4.5:1。右侧用户气泡运行时跟随当前 6 组强调色的 `accent.brand` + `accent.onBrand`；左侧助手气泡与 `TypingPulseBubble` 共享 `surface.assistantBubble`（浅色纯白 `#FFFFFF` / 夜间 `#2B2B2B`）+ `border.assistantBubble`（浅色纯中性 `#E2E2E2` / 夜间 `#3A3A3D`）。浅色聊天气泡内全部 Markdown 文字满足 WCAG AA ≥ 4.5:1——助手气泡代码块与表头底面采用纯中性 `#F5F5F5` 配 `border.assistantBubble`（`#E2E2E2`）、代码正文 `text.primary`（16.72:1）、代码语言小字与表头使用 `text.secondary`（`#555966`，6.41:1）；用户气泡浅色品牌底保留 `#24000000` 代码/表头底，将代码语言小字透明度调至 `0.85`（≥ 5.03:1）、引用与列表圆点调至 `0.95`（≥ 4.67:1），暗色模式与非气泡 `ArtifactPreview` 保持不变。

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
| 3 栏底栏 + 糯糯球 | `HdsTabs` + `.barFloatingStyle({ barBottomMargin, gradientMask, systemMaterialEffect, miniBar })` + `HdsTabsController.applyMiniBarStyle`；聊天页 `miniBar` 承载标准输入条（空草稿麦克风 / 有内容发送 / 生成中停止，零重复形象），官方糯糯形象归位聊天顶栏居中；动态/计划页 `miniBar` 保持糯糯伴随球与录音/TTS/审批原生展开 | 裸 `Tabs(barHeight: 0)` 手搓底栏、聊天页同时在顶栏与输入区/底栏重复渲染糯糯形象 |
| 伴随页顶栏 | `HdsNavigation.titleBar` 内左侧圆形糯糯、中间 `TabSegmentButtonV2`、右侧原生关闭菜单项。三者均以关闭键的 40vp 高度为准，分段每项宽 40vp。正文铺设不透明的页面底色，折展时保持一致。内容滚入渐变半透明顶栏，图标与选中底板同心 | 叠加独立选中底板、将滚动视口截在顶栏下沿 |
| 折叠屏展开态分屏 | `HdsSideBar`（`SideBarContainerType.Embed`）+ API 26 `ContainerReader` | 抽屉式汉堡菜单、硬判 `deviceType`/`isFoldable()` |
| 列表与两层分级设置 | `HdsListItem`（含 API 26 `HdsListItemStateStylesOptions`）+ `HdsListItemCard` | 手写 `Row + Divider` 伪造列表项 |
| 浮层、分段、标签、提示 | 通用 `.systemMaterial(...)`（`bindSheet`/`PopupV2`/`Menu`/`Dialog`）、`TabSegmentButtonV2` / `CapsuleSegmentButtonV2`、`ChipV2` / `ChipGroupV2`、`HdsSnackBar`、`SwipeRefresherV2` | 手搓 Toast/弹窗蒙层与非原生分段器 |
| 对话阅读、列表与音频 | `SelectionContainer`（跨节点划词复制）、`LazyColumnLayout` / `LazyVWaterFlowLayout` + `@ReusableV2`、`WithEnv` / `@CustomEnv`、`@ComponentActive` / `@ComponentInactive`、`AudioCapturer.setNoiseReductionMode()`、`notificationManager.openNotificationSettingsWithResult()` | 非复用全量渲染长列表、无降噪裸录 |
