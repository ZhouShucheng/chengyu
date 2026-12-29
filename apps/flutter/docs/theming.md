# 主题系统

## 0. 结论：高度可定制的主题由三件事决定

```text
高度可定制主题 = 彻底的 UI 逻辑分离（组件化）
              + 强制使用设计令牌（令牌化）
              + 预留扩展点（插槽机制）
```

这三条不是 Flutter 专属技巧，而是所有设计系统（Material、Ant Design、DSH）能支持
多主题、多品牌的前提。本项目按同样的原理落地，只是把 CSS 变量换成 `ThemeTokens`，
把 CSS 注入换成受约束的 Flutter 组件。

> 新增或修改 UI 样式前，先读 [`theme-rules.md`](theme-rules.md)：那里是强制规则、
> 决策树和自检清单；本文记录当前设计系统的结构、token 与主题包格式。

### 反面教材

如果页面在业务代码里顺手写样式：

```dart
// 错误：页面自己拼 Scaffold、自己写颜色和间距
Scaffold(
  backgroundColor: const Color(0xFF000000),
  body: Padding(
    padding: const EdgeInsets.all(14),
    child: Text('解析', style: const TextStyle(fontSize: 28)),
  ),
)
```

换主题时就要去几十个页面里逐个找写死的颜色、字号、间距，几乎不可能改全。更糟的是
布局和业务逻辑耦合，主题包也无法安全地只改外观。

### 正例

- **业务 / 页面只负责组合**：页面写 `PixelPageHeader(title: '解析')`，不关心标题多大、
  什么颜色、有没有投影。
- **组件只读 token**：组件内部写 `t.type.display` / `t.colors.text`，不出现具体色值。
- **主题只提供 token 值与受控资源**：换肤 = 换一套 `ThemePalette`，所有组件自动跟着变。
- **扩展点只追加、不替换**：需要在结果卡底部加按钮，用插槽注入，而不是改组件源码。

## 1. 目录：一个 UI 根，内部分层

```text
lib/ui/                                   # 所有共享 UI 代码（不含业务）
  ui.dart                                 # 统一入口：功能层只 import 这个文件
  theme/
    app_theme.dart                        # ThemeTokens、AppTheme、AppThemeScope
    color_overrides.dart                  # 主题色预设 / 派生 / 对比度工具
    theme_color_role.dart                 # 用户可单独覆盖的颜色角色
    themes/palette_theme.dart             # ThemePalette → ThemeTokens
    themes/registry.dart                  # defaultTheme / builtInThemes
    themes/light/theme.dart               # 浅色（色板 + 主题类）
    themes/dark/theme.dart                # 深色
    themes/pixel_dark/theme.dart          # 像素（深）
    themes/pixel_light/theme.dart         # 像素（浅）
  primitives/                             # 原子组件（不 import components / features）
    pixel_pattern.dart                    # 棋盘底纹与角落括角 painter
    pixel_panel.dart                      # 面板 / 凹陷区 / 虚线框
    pixel_controls.dart                   # 按钮、复选框、分段、输入框、标签
    pixel_color_option.dart               # 主题色色块
    pixel_display.dart                    # 图标按钮、分隔线、进度条、缩略图、徽标
    pixel_toast.dart                      # 轻提示原子组件与浮层宿主
  components/                             # 组合组件（不 import features）
    pixel_page.dart                       # 页面骨架与标题栏
    pixel_color_picker.dart               # HSV 取色器（色相条 + 饱和度 / 明度）
    pixel_list.dart                       # 列表行与面板内分隔行
    pixel_states.dart                     # 空状态、提示卡
    pixel_dialog.dart                     # 对话框、文字输入框、底部动作表
    pixel_image_preview.dart              # 图片 / 封面放大预览弹窗
    pixel_navigation.dart                 # 底部标签栏、悬浮按钮
  slots/
    app_slots.dart                        # 插槽注册表与注入点
lib/features/                             # 业务功能：页面 + 功能专用组件 + store
lib/core/                                 # 领域纯函数：bookmarks / json / media plan
lib/app/app_shell.dart                    # 四个 tab 的外壳
lib/app/app_extensions.dart               # 内置模块向插槽注册的位置
lib/features/themes/theme_controller.dart # 当前主题、导入 / 导出 / 删除、持久化
themes/                                   # 内置主题包文件（一个主题一个 .tooltheme）
  light / dark / pixel_dark / pixel_light 对应的中文名 .tooltheme
  SVG 测试.tooltheme                      # 示例自定义主题包（extends dark）
```

为什么这样放（参照 DSH，但不照搬）：

- DSH 把 UI 拆成 `ui-primitives`、`ui-layout`、`ui-theme`、`ui-slots` 和几十个功能包，
  因为它是插件宿主，每个包要独立发布、独立加载。
- 我们是单个 Flutter 应用，不需要几十个包；但需要同样的**边界**：原子层、组合层、
  主题层、插槽层、功能层各归其位，而不是平铺在一个目录里。
- 因此：共享 UI 全部收在 `lib/ui/`，原子组件在它的 `primitives/` 子目录；功能页面
  仍留在 `lib/features/<feature>/`，因为它和业务状态强耦合。DSH 的 `ui-session`、
  `ui-settings` 也是按功能分包的，而不是塞进 `ui-primitives`。
- 内置主题的 Dart 色板按「一个主题一个文件夹」放在 `ui/theme/themes/<id>/`，`registry.dart` 只负责
  汇总；同时 `themes/` 为每个主题提供独立可导入的 `.tooltheme` 主题包文件。
  新增内置主题 = 新建一个文件夹 + 在 registry 注册一行 + 生成对应 `.tooltheme` 文件，不改其他主题。

职责边界：

| 层              | 可以做                                         | 不可以做                          |
| --------------- | ---------------------------------------------- | --------------------------------- |
| `ui/theme`      | 定义 token、色板、主题推导                     | 依赖组件、页面、业务状态          |
| `ui/primitives` | 布局、样式、交互、动效                         | import `components` / `features`  |
| `ui/components` | 组合原子组件，提供页面骨架与交互壳             | import `features`、读写业务数据   |
| `ui/slots`      | 定义插槽与注入点                               | import 任何 UI 组件或业务代码     |
| `features`      | 业务状态、数据转换、组合组件                   | 写死颜色 / 字号 / 间距 / 动效时长 |
| `app`           | 组装 tab、注入主题与插槽                       | 在 tab 内部复制页面结构           |
| 主题包（JSON）  | 提供色板 / 尺寸 / 圆角 / 动效 / 图标与受控资源 | 执行代码、改布局、注入插槽        |

功能层只从 `lib/ui/ui.dart` 导入设计系统；直接 import `ui/primitives/...` 会在
`design_system_test.dart` 的护栏里失败。

## 2. 令牌化：页面与组件只读 `ThemeTokens`

```dart
final t = context.tokens;
Text('解析', style: t.type.display);
PixelPanel(child: ...);          // 内边距用 t.metrics.panelPadding
PixelProgressBar(value: 0.4);    // 高度用 t.metrics.progressHeight
```

`ThemeTokens` 分十组：

| 组                 | 内容                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| ------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `colors`           | 页面 / 面板 / 凹陷 / 描边 / 强调 / 成功 / 危险 / 文本 / 图标 / 输入框 / 焦点 / 禁用 / 遮罩 / 选择 / 滚动条 / 分隔线；`onAccent` 由强调色亮度推导                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| `type`             | 字体族与 display / heading / label / body / caption / button / micro                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| `metrics`          | 描边、硬投影、间距阶梯、控件尺寸、内边距、分类圆角、禁用透明度、浮层宽度 / 最大高度、首页顶部栏 / 标签指示条 / 三横线 / 网格间距 / 切角 / 侧边栏宽度                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| `patterns`         | 页面 / 面板 / 凹陷 / 输入框的底纹；页面可带主题包背景图（位图或 SVG）                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| `motion`           | fast / base / slow / toast 时长、standard / emphasized 曲线；`recipes` 为 14 个事件的动画配方（见 [`motion.md`](motion.md)）                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| `backgroundMotion` | 背景星点动效：数量、闪烁、速度、漂移、颜色、光晕；不配置则背景静止                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| `icons`            | 每个 UI 图标对应的 `ThemeIcon`：Material 字形或主题包位图 / SVG；包含首页 / 笔记 / 音乐 / 记账 / 拖拽 / 播放器图标（随机 / 循环 / 上一首 / 下一首等）                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| `player`           | 视频播放器专属令牌：舞台背景、顶部 / 底部渐变遮罩（竖屏遮罩高度 `topScrimHeight` / `bottomScrimHeight`）、按钮底色、面板底色、前景 / 次级文字、进度条轨道 / 滑块（视频保留纯白）、拖动区间高亮 `seekRange`（历史兼容 token；视频进度条已播放段与长按目标区间实际使用 `colors.accent`）、HUD、错误色；`type`（`AppPlayerType`）为播放器浮层专属系统无衬线纯白字（标题 / 元信息 / 按钮标签 / 顶栏 / 标签 / 时间 / 长按预览目标时间 `scrubTime` 与总时长 `scrubTotal` / HUD / tab 栏标签，均带阴影），`chromeIconSize` / `chromeTouchSize` / `compactBarHeight`（竖屏进度条下方紧凑操作行高度，默认 44）/ `feedCornerRadius`（推荐流视频画面底部圆角，默认 16）/ `actionIconSize` / `actionTouchSize` / `centerPlaySize` / `tab*` 为浮层按钮与底栏尺寸，`seekNormalHeight` / `seekExpandedHeight` / `seekThumbSize` / `seekExpandedThumbWidth` / `seekExpandedThumbHeight` / `seekMarkerWidth` / `seekMarkerHeight` / `seekTouchHeight` / `seekPreview*` 为进度条与长按预览尺寸，`tagBackground` / `iconShadows` / `tabMuted` 为标签底、图标阴影与视频 tab 未选中色；推荐流进度条满宽但无时间行，底部栏与画面下沿分离；固定深色半透明浮层，浮层字体与按钮不跟随全局点阵字体与主题强调色（进度条强调色除外）。推荐流竖滑播放器、默认竖屏整剧播放器（三级清屏 / 全屏级控件显隐与紧凑底栏）与横屏全屏叠层全部只用这一组；首页 / 搜索 / 收藏 / 面板等普通页面仍用 `colors` / `type` / `metrics` |
| `music`            | 经典音乐播放器与音乐首页专属令牌：日间 / 夜间主题派生的背景三段渐变与光晕、唱机卡片、按钮 / 面板底色、描边、前景 / 次级文字、进度条、实心播放键前景与光晕（`playForeground` / `playGlow`）、强调色浅底（`accentSoft`，图标底块 / 当前曲目高亮）、黑胶唱片 / 纹路 / 边缘、唱臂 / 配重、底部提示条、错误色与硬投影；不读取封面动态取色                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| `soda`             | 仿汽水音乐播放器专属令牌（`AppSodaPlayerTokens`）：独立于经典模式配色，日间 / 夜间主题派生的背景渐变与柔光、药丸 / 面板底色、描边、前景 / 次级文字、进度条、实心播放键前景与光晕、强调色浅底、底部提示条、错误色与硬投影，以及歌名上方两行歌词专属的 `lyric`（`AppSodaLyricTokens`：当前行 / 下一句独立 TextStyle，不套用五级 `AppType`）；封面取色生效时仅仿汽水音乐 tab 与全屏仿汽水播放页局部由 `coverTint` 从封面面积平均氛围色重算颜色 token（见 ADR-0071）：低饱和中等偏深底色 + 浅色文字 / 图标，不随外层日间主题变浅；播放页整屏背景使用由封面明暗分布（暗→亮）决定的不透明三段柔和氛围渐变（不铺封面图、不叠半透明层），无封面 / 取色失败回落主题 `soda` 令牌                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| `homeShapes`       | 当前主题允许首页磁贴使用的形状集合：`rounded` / `cut` / `pill` / `circle`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |

> `type` 是固定的五级文字模型：`display` / `heading` / `label` / `body` / `caption`，
> `button` / `micro` 是 L4 / L5 的变体；主题只能整体 `fontScale` / `dense`，不能单独改某一级。
> 每个场景该用哪一级见 [`typography.md`](typography.md)。

硬规则（`test/widgets/design_system_test.dart` 静态扫描，违反即失败）：

- `lib/features`、`ui/motion`、`ui/primitives`、`ui/components`、`ui/slots` 不出现 `Color(0x...)`
  与 `Colors.red` 等具体颜色；唯一例外是 `Colors.transparent`（`ui/theme` 负责定义）
- 不出现 `TextStyle(...)` 与字面量 `fontSize: 12`
- 不出现 `EdgeInsets.all(14)` 这类字面量间距；内边距必须来自 `t.metrics`
- 组件不写死 `Duration(milliseconds: ...)`，动效用 `t.motion`；页面 / 弹窗 / 浮层过渡走
  配方，列表项删除用 `PixelMotionExit`，见 [`motion.md`](motion.md)
- 不直接写 `Icons.x`；用 `t.icons.x` / `PixelIcon`，主题才能替换图标
- 页面不自己拼 `Scaffold`，统一用 `PixelPage`
- 新视觉属性不能只写在组件里：必须进 token，或写进 `theme-rules.md` 的
  「明确不可主题化」清单

组件内部允许从 token 推导（例如 `t.metrics.md - 2`），但推导规则只存在于
`ui/primitives` 与 `ui/components`，页面不复制这些数字。

## 3. 组件清单（新增 UI 先找这里）

| 组件                                                                     | 用途                                                                                                                   |
| ------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------- |
| `PixelPage` / `PixelPageList`                                            | 背景棋盘、SafeArea、统一页面内边距                                                                                     |
| `PixelPageHeader`                                                        | 标题、说明、返回键、右侧动作、插件插槽                                                                                 |
| `PixelHeaderAction` / `PixelIconButton`                                  | 标题栏方形图标按钮、角标、返回键、行尾更多                                                                             |
| `PixelSectionTitle`                                                      | 面板小节标题（图标 + 文字，可强调图标；二级页可 L3 compact）                                                           |
| `PixelPanel` / `PixelWell` / `DashedBox`                                 | 卡片（可带状态色描边 / 括角）、凹陷区、虚线占位                                                                        |
| `PixelDivider`                                                           | 细分隔线                                                                                                               |
| `PixelButton` / `PixelActionButton`                                      | 普通按钮（含危险态）与大方形图标按钮                                                                                   |
| `PixelCheckbox` / `PixelCheckRow`                                        | 复选框（含半选 / 禁用）、可勾选行                                                                                      |
| `PixelSegmented`                                                         | 分段选择（选中项强调描边）                                                                                             |
| `PixelTextField` / `PixelSelect` / `PixelField`                          | 输入框、下拉入口、只读字段                                                                                             |
| `PixelListRow` / `PixelListTile`                                         | 列表行骨架与面板内分隔行                                                                                               |
| `PixelNavRow`                                                            | 设置 / 工具页的标题导航行（可强调图标 + 标题 + 右箭头）                                                                |
| `PixelThumb` / `PixelImage`                                              | 网络缩略图与图片（占位 / 失败 / 解码宽度）                                                                             |
| `PixelSkeleton` / `PixelSkeletonBlock`                                   | 循环骨架容器（按解析中卡片成品播放）与占位块（读主题色 / 动效，遵循减少动画）                                          |
| `PixelSelectableTile`                                                    | 可选中的方形瓦片（图片网格）                                                                                           |
| `PixelBadge` / `PixelChip` / `PixelIconBox`                              | 小徽标、标签、方形图标框                                                                                               |
| `PixelChoiceChip`                                                        | 可选中的小标签（查看器成品切换、本地音乐来源下拉等；选中时强调色描边，可选 `trailing` 尾部图标，父级限宽时长文案省略） |
| `PixelProgressBar`                                                       | 下载进度条                                                                                                             |
| `PixelSlider`                                                            | 可拖动进度条（视频 / 音频拖动定位，范围内 0–1）                                                                        |
| `PixelEmptyState`                                                        | 空状态（图标 + 文案 + 动作 + 插槽）                                                                                    |
| `PixelMessageCard`                                                       | 信息 / 成功 / 失败提示卡                                                                                               |
| `showPixelDialog` / `showPixelTextInputDialog` / `showPixelChoiceDialog` | 对话框、文字输入对话框与统一单选列表弹窗（`PixelChoiceOption`）                                                        |
| `showPixelImagePreview`                                                  | 图片 / 封面放大预览弹窗（可缩放，可带下载按钮）                                                                        |
| `showPixelPopover` / `showPixelPopoverMenu` / `showPixelColorPopover`    | 贴着控件弹出的浮层、锚定菜单与取色器，不遮挡当前页                                                                     |
| `showPixelActionSheet`                                                   | 底部动作表                                                                                                             |
| `PixelToast` / `PixelToastStyle` / `PixelToastAnimation`                 | 通用轻提示原子组件（默认主题 token，可覆盖样式与动画）                                                                 |
| `showPixelToast`                                                         | 就近定位的轻提示宿主（有锚点贴操作行，无锚点回落底部或居中）                                                           |
| `PixelTabBar` / `PixelFloatingButton`                                    | 底部标签栏、右下角悬浮按钮                                                                                             |
| `PixelMenuButton` / `PixelTopTabs`                                       | 三条递减横线菜单按钮、横向可滑动模块标题栏                                                                             |
| `PixelDrawer`                                                            | 左侧滑出侧边栏（遮罩 + 滑入面板 + drawer slots）                                                                       |
| `PixelTileCard`                                                          | 首页磁贴外观（圆角 / 切角 / 胶囊 / 圆形 + 状态描边）                                                                   |

轻提示拆成视觉原子组件与浮层宿主：`PixelToast` 只负责气泡本身，不绑定 Overlay；
默认样式全部来自主题 token，可用 `PixelToastStyle` 逐项覆盖背景 / 前景 / 描边 / 圆角 /
内边距 / 文字 / 最大宽度 / 投影。`showPixelToast(context, message, anchorKey: ...)`
负责定位、动画与自动消失：传入 `anchorKey` 或 `anchorContext` 时在操作行正下方居中显示，
空间不足翻到上方，始终夹在安全区；没有锚点或锚点失效时按 `placement` 回落到屏幕底部
居中（默认）或屏幕中间（`PixelToastPlacement.center`，优先于锚点）。
`PixelToastAnimation` 可用 `recipe` 覆盖 `toastShow` 配方、用 `holdDuration` 覆盖停留
时长，仍受 `MotionScope` 减少动画与预览倍速限制；同一时间只保留一条提示。

强调色出现的位置由组件语义变体表达：`PixelButton(primary: true)`、
`PixelCheckbox(checked: true)`、`PixelSegmented` 选中项、`PixelPanel(tone: ...)`、
`PixelSectionTitle(accent: true)`、`PixelNavRow(accent: true)`、`PixelSelect(accent: true)`。页面只传
“主操作 / 选中 / 进行中 / 成功 / 失败 / 显式选择主题”，不直接写 `colors.accent`，
也不维护“页面位置 → 颜色”的运行时表。需要新位置时，先给组件加语义变体；
主题包只换值，不决定位置。

设置页同一时间只强调一个小节图标：默认第 1 行，切回设置 tab 时重置；
触控到某小节时切换到该行的图标，由 `SettingsPage` 维护索引，组件只接收 `accent`。

新增页面时先组合这些组件；确实缺少一种视觉结构时，把新结构加进
`ui/primitives`（无业务语义）或 `ui/components`（组合结构），而不是在页面里内联样式。

## 4. 插槽：只追加，不替换

组件在固定位置留出命名插槽，功能模块通过 `AppUiSlots` 注入 widget：

```dart
// 注册（app_extensions.dart）
AppUiSlots buildAppUiSlots() => AppUiSlots([
  AppSlotContribution(
    slot: AppSlot.pageHeaderActions,
    order: 10,
    builder: (context) => PixelIconButton(
      icon: Icons.extension,
      label: '插件动作',
      onTap: openPlugin,
    ),
  ),
]);
```

```dart
// 组件内部（PixelPageHeader）
context.uiSlots.build(context, AppSlot.pageHeaderActions);
```

当前插槽：

| 插槽                | 位置                         | 使用者            |
| ------------------- | ---------------------------- | ----------------- |
| `pageHeaderActions` | 页面标题右侧，内置动作之后   | `PixelPageHeader` |
| `resultCardFooter`  | 解析结果卡底部，下载按钮之后 | `MediaResultCard` |
| `settingsSections`  | 设置页同步入口之后           | `SettingsPage`    |
| `tasksFooter`       | 下载任务页列表底部           | `TasksPage`       |
| `emptyStateActions` | 空状态文案下方               | `PixelEmptyState` |
| `drawerHeader`      | 侧边栏顶部（菜单按钮下方）   | `PixelDrawer`     |
| `drawerBody`        | 侧边栏滚动内容区             | `PixelDrawer`     |
| `drawerFooter`      | 侧边栏底部固定区             | `PixelDrawer`     |

约束：

- 插槽只负责「放在哪」；注入的 widget 同样必须只用 token
- 插槽不能替换标题、主按钮、列表行等核心结构，只能追加
- 主题包不能注入代码；插槽只给内置功能模块与后续插件用
- 没有注册时插槽返回零高度，页面行为与没有插槽完全一致

## 5. 动效 token

- 时长与曲线在 `ThemeTokens.motion`：`fast` / `base` / `slow`、`standard` /
  `emphasized`、`toast`
- 主题包用 `motion` 覆盖：`fast` / `base` / `slow` / `toast` 是毫秒数，
  `standard` / `emphasized` 是曲线名（`linear` / `easeOutCubic` / `easeOutBack` 等）
- 事件动画配方在 `ThemeTokens.motion.recipes`（`MotionEvent` → `MotionRecipe`）：
  效果、档位（`tier`）、时长、曲线、步进帧数与白名单参数；事件词表、驱动类型、效果白名单与
  格式见 [`motion.md`](motion.md)。主题包用 `motionEffects` 覆盖，主题不能注入
  新效果代码，也不能把语义事件设为 `none` 或写事件白名单外的效果
- 所有 App 自定义动画的事件定义、效果实现、配方解析与运行时集中在
  `lib/ui/motion/`：`events/`、`effects/`、`recipe/`、`runtime/`；
  `MotionScope`（减少动画 / 预览倍速）、`MotionEffect` 与 `buildMotionEffect`、
  `MotionReplay`、`PixelMotionExit`、`MotionProgress`（进度条）、`MotionPress`
  （按钮按压）、`MotionAutoDismiss`（轻提示）、`buildMotionReorderLift`（拖拽抬起）、
  `buildMotionTransition`；整体动画成品模型与运行时（`MotionClip`、`buildMotionClipEffect`、
  `motionClipDurationFor`、`effectiveOperationClip`、`effectiveCardOpenClip`、
  `cardPressClipFor`、`bindingClipFor`）在 `recipe/motion_clip*.dart`、
  `recipe/built_in_motion_clips.dart` 与 `runtime/motion_clip_runtime.dart`
- 已接入全部 26 个事件：页面路由（`pixelRoute`）、对话框（`showPixelDialog`）、浮层
  （`showPixelPopover`）、动作表（`showPixelActionSheet`）、Tab 与主题切换、
  `showPixelToast`、列表增删 / 回收站 / 历史清空、内容替换、JSON 与表单提交反馈、
  进度条填充（`progressUpdate`）、按钮按压（`buttonPress`）、背景环境动效
  （`backgroundAmbient`：星点 / 雨滴 / 光点）、书签拖拽抬起（`reorderLift`）、
  选项切换（`selectionToggle`）、图片出现（`imageReveal`）、拖拽落下（`reorderSettle`）、
  首页卡片打开模块（`homeCardOpen`）、侧边栏打开 / 关闭（`drawerOpen` / `drawerClose`）
  以及特殊位置动画（统一「应用位置」列表：默认卡片打开与四张首页卡片单卡覆盖、
  三横线侧边栏、解析按钮与通用按钮；卡片打开拼装同时包含卡片按下动作与页面进入）
- `MotionScope.reduceMotion` 为 true（用户设置或系统关闭动画）时所有配方时长归零
- 主题只能改节奏与已有效果，不能让组件依赖布局动画；不能执行 Ticker / 自定义绘制代码
- 不引入 Lottie / WebGL 等额外运行时；需要时先按依赖策略报批

### 背景星点动效

主题可以在 `theme.json` 里配置 `backgroundMotion`，在背景图 / 棋盘格之上叠加一层
会闪烁、缓慢上漂的星点，由 `backgroundAmbient` 事件的 `starfield` / `rain` / `bubbles` 效果启用；也可在
`motionEffects.backgroundAmbient` 显式写 `none` 关闭背景动效。它由 `lib/ui/motion/effects/`
里的 `PixelStarfield` / `PixelRain` / `PixelBubbles` 绘制，不执行 SVG / GIF 动画：

```json
"backgroundMotion": {
  "stars": 140,
  "twinkle": 0.65,
  "speed": 0.8,
  "drift": 0.05,
  "minSize": 0.8,
  "maxSize": 2.4,
  "colors": ["#FFFFFF", "#5CF8FF", "#FF4FD8", "#FFE66D"],
  "glow": 0.45
}
```

| 字段                  | 含义                                  | 默认          |
| --------------------- | ------------------------------------- | ------------- |
| `stars`               | 星点数量，限制在 1–400                | `120`         |
| `twinkle`             | 闪烁幅度，0 不闪，1 从全暗到全亮      | `0.6`         |
| `speed`               | 闪烁与漂移速度倍率，限制在 0.1–4      | `1`           |
| `drift`               | 每个周期向上漂移的屏幕高度比例，0–0.5 | `0.06`        |
| `minSize` / `maxSize` | 星点逻辑像素尺寸                      | `0.8` / `2.4` |
| `colors`              | 星点颜色列表，`#RRGGBB` / `#AARRGGBB` | `#FFFFFF`     |
| `glow`                | 光晕强度，0 关闭，1 最亮              | `0.35`        |

- 不配置 `backgroundMotion` 或 `stars` 小于 1 时，背景完全静止
- 开启减少动画（`MotionScope`）或系统「关闭动画」时保留静态星点，不启动 `AnimationController`
- 星点位置由主题 id 生成的稳定种子决定；同一主题重启后位置不跳
- 星点层在 `RepaintBoundary` 内，只重绘自己，不影响页面内容
- 动画使用单调递增的 `Ticker`，不做周期回零；循环边界不会跳帧或停住
- 小星点关闭抗锯齿、默认不画光晕，避免糊成一团；需要霓虹感再调大 `glow`
- 这是引擎侧动效，不是 SVG SMIL / GIF / 视频；主题仍然不执行代码

## 6. 系统层跟随主题

自绘组件之外，系统与 Material 默认样式也必须跟随主题，否则浅色主题会出现暗色
文本选择菜单、深色键盘等问题。

| 位置              | 入口                                                                                           | 行为                                                                                                                                   |
| ----------------- | ---------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| Material 默认组件 | `lib/ui/theme/material_theme.dart` 的 `buildMaterialTheme`                                     | 按 `ThemeKind` 选 `ColorScheme.light` / `dark`，映射 primary / surface / error / 文本选择 / 滚动条 / 分隔线；`onPrimary` 用 `onAccent` |
| 状态栏 / 导航栏   | `systemUiOverlayStyleFor` + `MaterialApp.builder` 里的 `AnnotatedRegion<SystemUiOverlayStyle>` | 状态栏透明，图标明暗随主题；导航栏底色取 `colors.page`                                                                                 |
| 键盘              | `PixelTextField.keyboardAppearance`                                                            | 夜间主题用 `Brightness.dark`，日间用 `Brightness.light`                                                                                |
| 通知              | `TaskNotifier.start/update/finish({int? color})` + `DownloadService`                           | 通知小图标固定单色 `ic_stat_download`，颜色取主题强调色                                                                                |

- `main()` 只调用一次 `SystemChrome.setEnabledSystemUIMode(edgeToEdge)`；主题切换时
  由 `AnnotatedRegion` 重设图标明暗，不需要重启
- Android 启动画面仍然只能跟随系统日夜，不跟应用内主题；这是系统限制
- 新增系统层样式时按 `theme-rules.md` 第 1 节第 7 条处理：先映射主题，再写原生代码

## 7. 当前主题与 `.tooltheme`

- **4 套内置主题**：浅色、深色、像素（深）、像素（浅）；其余色板通过 `.tooltheme`
  导入
- 浅色与深色仿 DeepSeek Android App：白 / 近黑底、蓝色强调、扁平背景、圆角卡片；
  首次安装时它们分别是**默认日间 / 夜间主题**，可在主题设置页改成其他内置或自定义主题
- 设置 →「外观」：
  - 默认主题：跟随系统 / 日间 / 夜间；选中默认模式表示「没有显式主题覆盖」
  - 自定义主题：显示当前显式选择的主题名，未选择时显示「未启用」；点它打开
    切换主题弹窗，「设置」进入主题设置页
  - 默认模式与自定义主题互相独立：显式选主题时默认模式取消高亮但不禁用；
    点任一默认模式会清除显式选择
  - 显示全局快捷主题按钮：控制右下角悬浮循环切换按钮；长按可拖动到安全内容区任意位置，松手后保存
- 主题设置页：标题下方直接显示「日间主题」「夜间主题」两行（点击选择具体主题），再往下是「当前主题」、新建（支持「问 AI」复制生成提示词）/ 导入 / 导出 / 删除，以及带预设功能的「主题色」配置（只读主题默认 / 三套组合内置预设 / 自定义全局预设）
- 日间 / 夜间主题绑定属于默认主题解析：跟随系统按明暗取对应绑定，固定「日间」使用日间主题、固定「夜间」使用夜间主题；显式选择的当前主题仍优先。主题不存在或被删除时自动回落到浅色 / 深色
- 每个主题分别记住绑定的动画预设：未绑定时跟随「主题默认」；手动切换预设只绑定当前生效主题，切换主题（含默认日间 / 夜间与系统明暗）恢复该主题的绑定；导入 / 新建 / 覆盖主题回到「主题默认」；删除主题或删除预设会清理对应绑定
- 每个主题也分别记住绑定的主题色预设：未绑定时使用当前主题包自带的「主题默认」配色（只读）；三套组合内置 / 自定义全局主题色预设可在任意主题下选中，只绑定当前生效主题；切换主题恢复各自绑定，切回「主题默认」恢复主题自带配色；导入 / 新建 / 覆盖 / 删除主题与删除预设都会清理对应绑定
- 切换主题弹窗：一行「内置 / 自定义 / 日间 / 夜间」筛选 + 主题列表，外观页与
  主题设置页共用
- 所有主题共享同一套组件结构与交互，换肤可改色板、`metrics` / `radii` / `motion` /
  `icons`、`homeShapes`、字体与资源；布局结构本身不可由主题改变。
  首页磁贴的排列顺序 / 尺寸与编辑入口由用户设置并存 `<support>/home-layout.json`，主题只提供可用形状集合与样式 token，不覆盖用户布局与编辑入口
- 主题不能执行任意 CSS / JS / Dart；页面不解析表达式，只读 token
- `family` 可指定字体族：像素主题用内置 `FusionPixel`；浅色 / 深色用 `sans-serif`
  跟随系统无衬线字体。主题包不携带字体文件，系统没有的字体名会回退

### 换肤入口

和 DSH 的 `ctx.theme.overrideTokens(source, tokens)` 对应，本项目有以下入口：

| 入口       | 位置                                                                                  | 作用                                                              |
| ---------- | ------------------------------------------------------------------------------------- | ----------------------------------------------------------------- |
| 令牌层     | `ThemePalette` → `buildTokens`                                                        | 主题作者只需提供色板 / 密度参数，组件不改                         |
| 运行时导入 | `ThemeController.installJson` / `installBytes`                                        | 导入 `.tooltheme`（JSON 或 zip），立即生效                        |
| 切换       | `ThemeController.select` / `setMode` / `useDefault` / `setDayTheme` / `setNightTheme` | 显式选主题、跟随系统 / 日间 / 夜间、设置日间 / 夜间绑定、回到默认 |
| 主题色预设 | `ThemeController.selectColorPreset` / `saveColorPreset` / `deleteColorPreset`         | 按主题绑定全局内置 / 自定义主题色预设，只存本机                   |
| 全局应用   | `AppThemeScope`                                                                       | 把当前主题挂到 widget 树，页面读 `context.tokens`                 |
| 追加 UI    | `AppUiSlots` / `AppSlot`                                                              | 功能模块追加组件，不改主题与核心结构                              |

UI 入口在设置 → 外观与主题设置页；主题作者入口是 `theme.json`。

`.tooltheme` 仍需要完整色板；运行时的「主题色」只覆盖强调色、字体色与图标色，属于用户本地状态，
不改变主题包格式。要做到 DSH 那样让主题包声明局部色板，仍需要 `extends` + 局部
`colors` 的合并逻辑。

### 主题色自定义

用户可以通过全局「主题色预设」给任意主题绑定自定义强调色与字体色，属于**用户本地状态**，
不是 `.tooltheme` 字段。每个主题默认使用主题包自带配色作为只读的虚拟预设「主题默认」；
要自定义时从「自定义...」新建全局自定义预设：强调色 / 字体色独立开关，字体色下面还有
「整体」基准色与页面标题 / 区块标题 / 控件标题 / 正文 / 注释 / 图标 / micro 七个分级行。

### 主题色预设

- 预设胶囊顺序：固定第一项只读的「主题默认」（当前主题包自带配色），然后是三套全局内置组合预设、自定义预设与「自定义...」；胶囊用圆点颜色预览预设强调色
- 全局内置预设（只读）为三套同时覆盖强调色与字体色的组合预设：
  - 「暖霞」= 珊瑚 `#D97757` 强调色 + 柔和字体色（在当前主题原文字色基础上向页面底色柔和过渡，并保证至少 4.5:1 对比度）
  - 「青岚」= 松石青 `#0EA5A5` 强调色 + 成对色调字体色（亮底 `#0B3B36` / 暗底 `#C7F5EA`，按当前页面明暗选档并做 4.5:1 对比度保护）
  - 「暮紫」= 紫 `#8B5CF6` 强调色 + 成对色调字体色（亮底 `#2D1B4E` / 暗底 `#E6D9FF`，同样按页面明暗选档与对比度保护）
- 主题色编辑浮层里的强调色快捷色（珊瑚 / 靛蓝 / 青 / 紫 / 绿 / 粉）与字体色快捷项（高对比 / 柔和）仍保留，用于自定义配置取色，不属于内置组合预设
- 自定义预设保存完整主题色配置（强调色开关与颜色、字体色开关与颜色、全部分级颜色）；支持新建（复制当前生效配置，主题默认下把主题原色复制为显式颜色）、编辑顶栏的重命名 / 删除 / 保存 / 取消；编辑只改草稿并实时预览，保存后才落盘并绑定当前主题；名称不能为空、不能与内置或其他自定义重名、不能使用「主题默认」
- 新建草稿点「取消」或直接退出页面时始终弹「保存预设？」确认；编辑已有预设仅在有修改时确认，提供「继续编辑 / 不保存 / 保存」，保存成功才退出编辑或返回上一页，保存失败留在编辑态并显示错误
- 选中「主题默认」时只读展示主题内置强调色与字体色，不提供编辑开关与取色控件；选中内置预设时只读展示并可新建自定义；选中自定义预设时可进入编辑
- 生成 token 时使用该主题绑定的全局预设解析结果（强调色 + 动态字体色 + 自定义分级色），未绑定或目标失效时保持主题包原色；导出主题包仍写作者原色
- 持久化：`<support>/theme-color-presets/<id>.json` 一个自定义预设一个文件；`<support>/theme-color-presets.json` 保存 `{ version: 1, bindings: { <主题 id>: <预设 id> } }`，未绑定不写条目；损坏文件跳过，失效绑定自动清理回落「主题默认」
- 旧版 `themes.json` 的本地主题色覆盖（v10 及更早 `overrides`、v4 `accents`）启动时自动写成名为「<主题名>自定义」的自定义预设并绑定到该主题，随后从状态中移除；写入失败则保留旧覆盖待下次重试

**强调色**

- `accent` 用用户颜色
- `accentDark` 按 HSL 明度自动推导
- `selection` / `onAccent` 跟随强调色
- `focus` 只在主题原本就用强调色做焦点框时跟随；像素主题那种独立青色焦点框保持原样
- `success` / `danger` 不跟随
- 对比度低于 2.5 时只提示，不阻止保存

**字体色**

- `text` 用用户颜色；`label` / `muted` / `disabled` 按比例向页面底色靠拢派生
  （约 18% / 42% / 64%），保留「正文 → 标签 → 次要文字」层级
- 单色图标跟随派生 `label`，也可以单独覆盖 `colors.icon`；主题包可选 `colors.icon`，
  缺失时由 `label` 派生，选中 / 强调色底 / 危险 / 禁用图标仍用语义色
- 「整体」改色只影响没有单独设置的级别；分级色单独设置后显示十六进制，未设置显示
  「跟随整体」；总开关关闭时分级色暂不生效但保留
- 对比度检查覆盖 `page` / `panel` / `sunk` / `field`；正文级低于 4.5、注释 / 图标 /
  micro 低于 3.0 时提示，并提供
  「自动调整到可读」（推向黑 / 白直到达标）
- `onAccent` 仍由强调色推导；`success` / `danger` / `focus` 不变

**共同规则**

- 内置主题和导入的主题都支持；按主题 id 保存预设绑定，未绑定使用主题包自带原色，切换主题读取各自状态
- 取色器用 `showPixelColorPopover`：贴着「选择」按钮弹出，遮罩透明，当前页完整可见；
  拖动即实时预览，只在关闭时写一次状态。色相条 + 饱和度 / 明度面板 + 十六进制由
  `PixelColorPicker` 提供，不新增依赖
- 导出主题包时仍使用作者原色，本地预设不会写进 `theme.json`，也不跟账号同步
- 预设绑定存在 `<support>/theme-color-presets.json`；旧版 `themes.json` 的 `overrides`
  （含 v5 单一 `text`、v4 `accents`）在启动时迁移成自定义预设，之后 `themes.json` 不再保存本地颜色覆盖

### 色板与参数

`ThemePalette` 是主题包与内置主题共用的唯一输入：

| 分组     | 字段                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| -------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 页面     | `page` / `pageDot` / `panel` / `panelDot` / `sunk` / `sunkDot` / `field` / `fieldDot`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| 线性     | `frame` / `shade` / `focus`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
| 强调     | `accent` / `accentDark` / `success` / `danger`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| 文本     | `text` / `muted` / `label` / `icon`（`icon` 可选，缺失时由 `label` 派生）                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| 额外颜色 | `disabled` / `overlay` / `selection` / `scrollbar` / `divider`（可选，缺失时推导）；视频播放器可用 `playerBackground` / `playerTopScrim` / `playerBottomScrim` / `playerSurface` / `playerSurfaceAlt` / `playerSheet` / `playerForeground` / `playerMuted` / `playerTrack` / `playerPlayed` / `playerThumb` / `playerSeekRange` / `playerHud` / `playerHudForeground` / `playerError` 覆盖默认深色浮层，缺省回退内置深色值，`playerPlayed` / `playerThumb` / `playerForeground` 缺省纯白、`playerTrack` 缺省半透明白、`playerSeekRange` 缺省中灰；播放器浮层的系统无衬线字体、字号、阴影、进度条 / 预览尺寸与按钮 / 紧凑底栏尺寸固定在 `AppPlayerTokens.type` 等内置令牌（不随主题包覆盖）；音乐播放器可用 `musicBackground` / `musicBackgroundTop` / `musicBackgroundMiddle` / `musicBackgroundBottom` / `musicGlow` / `musicCard` / `musicSurface` / `musicSurfaceAlt` / `musicSheet` / `musicOutline` / `musicForeground` / `musicMuted` / `musicTrack` / `musicPlayed` / `musicAccentSoft` / `musicThumb` / `musicPlayForeground` / `musicPlayGlow` / `musicDisc` / `musicDiscGroove` / `musicDiscRim` / `musicArm` / `musicArmWeight` / `musicNoticeBackground` / `musicNoticeForeground` / `musicError` / `musicShadow` 覆盖，缺省按主题日间 / 夜间色板派生（`musicPlayForeground` 随 `musicPlayed` 亮度推导黑 / 白）；仿汽水播放器可用 `sodaBackground` / `sodaBackgroundTop` / `sodaBackgroundMiddle` / `sodaBackgroundBottom` / `sodaGlow` / `sodaSurface` / `sodaSurfaceAlt` / `sodaSheet` / `sodaOutline` / `sodaForeground` / `sodaMuted` / `sodaTrack` / `sodaPlayed` / `sodaAccentSoft` / `sodaThumb` / `sodaPlayForeground` / `sodaPlayGlow` / `sodaNoticeBackground` / `sodaNoticeForeground` / `sodaError` / `sodaShadow` / `sodaLyricCurrent` / `sodaLyricNext` 覆盖，缺省按主题日间 / 夜间色板独立派生；歌词字号 / 行高 / 字距 / 字重可用 `metrics` 的 `sodaLyricCurrentSize` / `sodaLyricNextSize` / `sodaLyricLineHeight` / `sodaLyricLetterSpacing` / `sodaLyricCurrentWeight` / `sodaLyricNextWeight` 覆盖。仿汽水音乐模式下当前曲目封面取色生效时，仅该模式「音乐」tab 与全屏仿汽水播放页局部使用 `coverTintedPalette` 从封面面积平均氛围色重算的配色（保留原主题字体 / 尺寸 / 圆角 / 动效 / 图标，`music*` / `soda*` 等额外颜色覆盖暂不生效）：氛围色限制饱和度并压到中等偏深亮度，局部主题统一为夜间语义的浅色文字 / 图标与深色半透明表面，日间 / 夜间主题下播放器都接近汽水式封面氛围底；其它 tab / 二级页 / 全局弹窗仍使用用户主题及日 / 夜配色。播放器整屏渐变由封面明暗方向（暗→亮）决定起止位置，只在氛围底上做小幅明度变化，不保留固定角光晕；无封面 / 取色失败或切回经典模式恢复主题原配色 |
| 密度     | `family` / `cell` / `border` / `shadow` / `dense` / `fontScale` / `radius` / `flat`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| 分类圆角 | `radii`：`panel` / `button` / `field` / `dialog` / `thumb` / `chip` / `segment` / `badge` / `homeTile`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| 尺寸覆盖 | `metrics`：标量字段用数字，`pagePadding` / `wellPadding` 用四元数组；`homeHeaderHeight` / `menuWidth` / `homeGridGap` / `homeTileCut` / `drawerWidth` 等可覆盖                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| 首页形状 | `homeShapes`：可用磁贴形状数组，取值 `rounded` / `cut` / `pill` / `circle`；缺省为全部四种，非法值拒包                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| 动效     | `motion`：`fast` / `base` / `slow` / `toast` + 曲线名                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| 动效配方 | `motionEffects`：事件名 → `effect` / `tier` / `duration` / `curve` / `steps` / `params`（旧 `preset` 兼容导入）                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| 整体动画 | `motionClips`（可选成品数组，字段同 `MotionClip.toJson`）/ `motionAssignments`（应用位置 / 卡片 → 成品 id）/ `motionBindings`（按钮锚点 / `any.button` → 成品 id）                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| 背景动效 | `backgroundMotion`：星点数量 / 闪烁 / 速度 / 漂移 / 颜色 / 光晕                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| 图标     | `icons`：默认图标名 → `themeIconCatalog` 中的 Material 图标名                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| 元数据   | `author` / `license` / `source`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| 继承     | `extends`：基础主题 id；缺失字段全部继承                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |

`buildTokens` 由这些字段推导 `AppType`、`AppMetrics`、`AppPatterns`、`AppMotion`、
`AppBackdropMotion` 与 `AppIcons`。尺寸、圆角、动效、图标都有默认值，旧主题包不写这些字段仍可导入。

### 图标目录

- 页面与组件只读 `ThemeTokens.icons`，通过 `PixelIcon` 渲染；不允许直接写 `Icons.x`
- `theme.json` 的 `icons` 用「默认图标名 → `themeIconCatalog` 中的名字」替换字形，
  例如 `{"check": "done", "folder_outlined": "folder"}`
- zip 里的 `icons/<默认图标名>.png|webp|jpg|svg` 自动作为图标；默认按主题色着色，
  `iconTint: false` 可保留原始 artwork 颜色
- SVG 由 `flutter_svg` 渲染，只接受静态子集：路径 / 基本图形 / 渐变 / `use` 内部引用；
  拒绝脚本、外部引用、DOCTYPE、滤镜、动画；图标单文件上限 256 KB，
  背景 / 预览上限 1 MB、元素上限 16000
- `themeIconCatalog` 是 Material 字形白名单，未收录的名字回退默认字形

### `.tooltheme` 格式

`.tooltheme` 是 zip：必须有 `theme.json`，可选 `fonts/`、`backgrounds/`、
`icons/` 与预览图。单包上限 32 MB、解压后总量上限 48 MB、最多 64 个条目；
`id` 不能是 `.` 或 `..`；只接受以下资源类型：

| 资源     | `theme.json` 字段 | 文件位置                                    |
| -------- | ----------------- | ------------------------------------------- |
| 字体     | `font`            | `.ttf` / `.otf`                             |
| 页面背景 | `background`      | `.png` / `.webp` / `.jpg` / `.svg`          |
| 预览图   | `preview`         | `.png` / `.webp` / `.jpg` / `.svg`          |
| 图标资源 | `iconFiles`       | `icons/<默认图标名>.png / webp / jpg / svg` |

`format` 写出并只接受 `chengyu-theme`；未知格式的主题包会被拒绝。

```json
{
  "version": 1,
  "format": "chengyu-theme",
  "id": "my-theme",
  "name": "我的主题",
  "extends": "light",
  "family": "MyFont",
  "font": "fonts/my.ttf",
  "background": "backgrounds/page.webp",
  "preview": "preview.png",
  "mode": "日间",
  "colors": { "accent": "#FF0000", "icon": "#8A8F99", "disabled": "#8A8F99" },
  "metrics": {
    "buttonHeight": 44,
    "pagePadding": [16, 24, 20, 24],
    "panelPadding": 14,
    "popoverWidth": 280,
    "popoverMaxHeight": 440,
    "colorLabelWidth": 84
  },
  "radii": { "panel": 6, "button": 14, "chip": 2 },
  "motion": {
    "fast": 90,
    "base": 200,
    "slow": 320,
    "toast": 3000,
    "standard": "easeOutCubic",
    "emphasized": "easeOutBack"
  },
  "motionEffects": {
    "pageEnter": { "tier": "strong", "steps": 8 },
    "itemRemoved": { "effect": "shatter", "tier": "standard" }
  },
  "backgroundMotion": {
    "stars": 140,
    "twinkle": 0.65,
    "speed": 0.8,
    "drift": 0.05,
    "colors": ["#FFFFFF", "#5CF8FF", "#FF4FD8", "#FFE66D"],
    "glow": 0.45
  },
  "icons": { "check": "done", "folder_outlined": "folder" },
  "iconTint": { "check": true, "logo": false },
  "iconFiles": { "check": "icons/check.svg" },
  "author": "作者",
  "license": "CC BY 4.0",
  "source": "https://example.com/theme"
}
```

规则：

- 颜色只接受 `#RRGGBB` / `#AARRGGBB`
- `extends` 存在时，`colors` 可只写要覆盖的键；其余颜色、尺寸、圆角、动效、图标与
  资源继承基础主题。没有 `extends` 时 18 个基础颜色必填；`icon` 可选，缺失时由 `label` 派生
- `mode` 只接受「日间」或「夜间」；没有该字段或值为空时按「日间」处理，其他值整包
  拒绝
- `metrics` 的键与 `AppMetrics` 同名；`pagePadding` / `wellPadding` 用
  `[left, top, right, bottom]` 四元数组，默认 `[16, 24, 20, 24]`（底部只保留
  正常页边距；快捷主题按钮是真正悬浮的右侧覆盖层，不参与页面布局或滚动留白），
  其他键用数字；`popoverWidth` /
  `popoverMaxHeight` / `colorLabelWidth` 与首页相关尺寸（`homeHeaderHeight` /
  `homeTabIndicatorWidth` / `homeTabIndicatorHeight` / `menuWidth` / `menuLineHeight` /
  `menuLineGap` / `homeGridGap` / `homeTileCut` / `drawerWidth`）也在这里覆盖
- `radii` 支持 `panel` / `button` / `field` / `dialog` / `thumb` / `chip` /
  `segment` / `badge` / `homeTile`，未写的分类回落到 `radius`
- `homeShapes` 可选数组，只接受 `rounded` / `cut` / `pill` / `circle`；缺失时用默认
  全部四种，`extends` 未写时继承基础主题，写非法形状 / 类型整包拒绝
- `motion` 的时长单位是毫秒；曲线名见 `motion_recipe.dart` 的 `parseMotionCurve`
- `motionEffects` 是可选段，按事件配置动画配方（效果、档位 `tier`、时长、曲线、步进、白名单参数；旧 `preset` 字段兼容导入）；
  `extends` 按事件整条替换；语义事件写 `none` 会被拒绝回落到默认；详见 [`motion.md`](motion.md)
- `motionClips` 可选段定义主题自带的整体动画拼装（白名单效果、组件动画、卡片按下动作、解析中
  卡片循环效果、档位、强度、时长、曲线、抽屉菜单变形），非法项逐项忽略；`motionAssignments` /
  `motionBindings` 选择应用位置与按钮使用哪个成品 id；未写时按事件配方回落（解析中卡片固定回落
  内置呼吸循环），详见 [`motion.md`](motion.md)
- `backgroundMotion` 只在需要星点动效时写；字段与默认值见第 5 节；旧包只写它仍等价于启用 `backgroundAmbient` 的 `starfield`
- `icons` 的名字来自 `themeIconCatalog`；未知名字回退默认图标。新增默认图标名：
  `home` / `notes` / `music` / `ledger` / `drag_indicator`（以及对应目录名
  `home_outlined` / `notes` / `music_note` / `receipt_long` / `edit_note` 等）；
  音乐播放器控制使用 rounded 变体名 `play_arrow_rounded` / `pause_rounded` /
  `skip_previous_rounded` / `skip_next_rounded` / `repeat_rounded` /
  `repeat_one_rounded` / `shuffle_rounded` / `queue_music_rounded`（视频播放器仍用原图标名）；
  音乐首页磁贴新增 `emoji_events_outlined`（`trophy` / 榜单）与
  `local_fire_department_outlined`（`flame` / 推荐歌单）；仿汽水操作行新增
  `share_outlined`（`share` / 分享）与 `thumb_down_outlined`（`thumbDown` / 少推荐）
- `iconTint` 默认 `true`：按 UI 颜色着色；设为 `false` 时保留 SVG / 位图原始颜色，
  适合多色 artwork
- 图标资源支持 PNG / WebP / JPG / SVG；SVG 只接受静态子集，拒绝脚本、外部引用、
  DOCTYPE / 实体、滤镜与动画，单文件上限 256 KB
- 背景图与预览图也支持 SVG：同样拒绝脚本、外部引用、滤镜与动画；单文件上限
  1 MB、元素上限 16000。整屏背景由 `RepaintBoundary` 包裹，解析结果由
  `flutter_svg` 缓存，切换主题时才重新解码
- `font` 存在时建议同时给 `family` 一个唯一名称；字体用 `FontLoader` 在导入 /
  选中时注册。缺字体或注册失败时回退系统字体
- 预览图显示在切换主题弹窗；背景图铺满页面，有背景图时不再画棋盘格
- 背景 / 预览可以是位图或 SVG；同时存在时优先 SVG
- SVG 图标按 `ThemeIcon.tint` 决定是否套用 UI 颜色；不支持滤镜 / 文字 / 动画 /
  外部图片，遇到不安全内容整包导入失败
- 背景 / 预览 SVG 不做着色，按 artwork 原色渲染；同样不支持滤镜、文字排版、动画
  与外部引用
- 资源路径必须是相对路径，不能有 `..`、绝对路径或反斜杠
- 导入时若 id 与内置主题冲突，自动改成 `<id>-custom`，避免遮蔽内置主题
- 同 id 再次导入视为覆盖
- 导入时会做基本对比度检查（正文 / 页面、次要文字 / 页面、强调色前景），低于 2.5
  只提示，不阻止导入
- 也可以直接粘贴 JSON 导入；`installJson` 兼容整段 AI 回复，会优先提取 json 代码块中的对象，其次提取说明文字里的 `{...}`；JSON 不能携带资源文件
- 导出会重新打包当前主题的 `theme.json` 与资源文件

### AI 主题提示词

- 主题设置页「新建主题」弹窗提供「问 AI」按钮：点击复制提示词并关闭弹窗，提示
  「已复制主题提示词，发给 AI 生成后再粘贴回来」；AI 输出的 JSON 可直接粘贴回新建弹窗
- 提示词由 `lib/features/themes/theme_ai_prompt.dart` 的 `buildThemeAiPrompt()` 生成；
  事件与效果白名单从 `MotionEvent` / `motionEffectParams` 读取，动画词表调整后自动同步
- 提示词要求 AI 先给 2–4 行搭配思路，再输出一个 json 代码块；`family`、`fontScale`、
  `flat`、圆角、颜色、`motionEffects`、`backgroundMotion` 必须按风格成套选择，并带输出前
  自检（例如玻璃 / 现代风格禁止 `FusionPixel`、棋盘格、`runner` 与 `steps`）
- 纯 JSON 提示词不能生成外部字体 / 背景图 / 预览图 / 图标文件，玻璃感通过半透明
  `#AARRGGBB` 颜色、圆角和细描边模拟，不代表真实模糊；这些资源仍需 `.tooltheme` 主题包

### 导入 / 导出 / 删除

- 一个主题对应一个文件：自定义主题包保存在 `<support>/themes/<主题 id>.tooltheme`，
  每个文件都是独立的 zip（内含 `theme.json` 与资源），导入文件即可导入完整主题包
- 内置 4 套主题的对应主题包文件放在仓库 `apps/flutter/themes/`（`浅色.tooltheme` /
  `深色.tooltheme` / `像素（深）.tooltheme` / `像素（浅）.tooltheme`），与自定义主题
  `SVG 测试.tooltheme` 一起是当前 5 个主题文件
- 导入：设置页「导入」选择 `.tooltheme`，或「新建」粘贴 JSON；导入后都落成一个独立
  `.tooltheme` 文件
- 导出：把当前主题写回 `theme.json` 并 zip，保存到系统「下载」；保存失败时保留提示
- 删除：内置主题不可删除（只提示「内置主题不能删除」）；自定义主题点击删除先弹二次确认，确认后才删除对应 `.tooltheme` 文件与动画 / 主题色预设绑定；删除当前主题或正被用作日间 / 夜间绑定的主题时自动清理并回落默认解析
- 应用状态写在 `<support>/themes.json`：`{ version: 11, mode, selected, dayTheme, nightTheme, quickButton, quickButtonX, quickButtonY, reduceMotion }`；
  `dayTheme` / `nightTheme` 默认 `light` / `dark`，无效主题自动回落默认；`reduceMotion` 为 null
  表示跟随系统；v11 不再保存主题色 `overrides`（v10 及更早的 `overrides`、v5 的 `text`、v4 的
  `accents` 启动时自动迁移为自定义主题色预设并绑定对应主题）；兼容 v8 及更早状态（缺少日 / 夜
  字段时使用浅色 / 深色）、v7 的 `custom` 内嵌主题（首次启动自动迁移成独立 `.tooltheme` 文件
  并清理旧资源目录）、v6、v2 的纯 palette 条目与 v1 的 `current` 字段
- 主题色预设状态写在 `<support>/theme-color-presets.json`：`{ version: 1, bindings: { <主题 id>: <预设 id> } }`（未绑定不写条目）；自定义预设按一个预设一个文件保存在 `<support>/theme-color-presets/<id>.json`

## 8. 新增主题时的检查清单

1. 新建 `ThemePalette` 常量（或写 `theme.json`），至少填 18 个基础颜色并标注
   `mode`（日间 / 夜间）；只想改几项时用 `extends` 继承内置主题
2. 按需覆盖 `metrics` / `radii` / `motion` / `motionEffects` / `icons`；需要资源时在 zip 里放
   `font` / `background` / `preview` / `icons/`
3. 切到该主题，检查四个 tab、页面过渡、对话框、底部动作表、空状态、图标与通知颜色；
   到设置 → UI 动画 →「动画预览」试播事件配方，并确认「减少动画」生效
4. 资源主题检查：字体是否生效、背景图是否铺满、预览图是否出现在切换弹窗、
   图标（位图 / SVG）是否按预期着色
5. 运行 `flutter test test/widgets/design_system_test.dart`，确认没有写死样式或图标
6. 真机检查浅色主题下的对比度、禁用态、系统栏与键盘
7. 补 golden 只在视觉结构变化时做；单纯换色不复制整套基线

## 9. 新增页面 / 组件时的检查清单

0. 先读 [`theme-rules.md`](theme-rules.md)，按其中的决策树选 token
1. 页面用 `PixelPage` / `PixelPageList`，不要自己拼 `Scaffold`
2. 标题用 `PixelPageHeader`，小节标题用 `PixelSectionTitle`
3. 卡片用 `PixelPanel`，输入框用 `PixelTextField`，按钮用 `PixelButton`
4. 列表行用 `PixelListRow`（面板内连续行加 `PixelListTile`）
5. 对话框 / 底部动作表 / 轻提示分别用 `showPixelDialog` / `showPixelActionSheet` /
   `showPixelToast`；页面内只展示气泡本身时用 `PixelToast`；操作反馈给 `showPixelToast`
   传最近操作行的 `anchorKey`，让它出现在操作行附近；贴着控件弹出的小面板用
   `showPixelPopover`，菜单类用 `showPixelPopoverMenu`，不要另写居中对话框
6. 功能层统一 `import '../../ui/ui.dart';`，不直接 import 子目录
7. 需要新视觉结构时先扩展 `ui/primitives` / `ui/components`，再在页面组合
8. 需要「在固定位置追加功能」时加插槽，不要改页面源码里的固定动作
9. 跑 `dart format`、`flutter analyze`、`flutter test`、`flutter build web`

## 10. 未做 / 边界

- Android / iOS 启动画面与应用图标只能跟随系统日夜，不跟应用内主题
- 通知小图标 artwork 固定；主题只能改通知颜色
- SVG 只支持静态子集：不支持滤镜、文字排版、动画、外部引用与脚本；图标上限
  256 KB，背景 / 预览上限 1 MB；遇到不安全内容整包拒绝
- 超大背景 SVG 仍会带来解码与光栅化开销；若出现卡顿，优先换回位图或减少元素
- 背景星点动效由 Flutter 绘制，不是 SVG / GIF 动画；`backgroundMotion` 只控制参数，
  不能注入绘制代码
- 文字行高 / 字重 / 字距仍由 `AppType` 五级统一推导，不能按文本角色单独覆盖；级别顺序与选取规则见 [`typography.md`](typography.md)
- 主题不能做元素级 CSS / 布局微调；这是有意的安全边界
- 主题编辑器、主题商店尚未实现
- Web 没有真实应用目录时使用虚拟文件层（OPFS / IndexedDB / 会话内存）持久化主题资源；存储不可用时降级为当前会话有效
- 同一 `family` 的两个自定义字体只加载第一份；主题包应使用唯一字体族名
- 插槽的运行时开关（当前由 `app_extensions.dart` 静态注册）
