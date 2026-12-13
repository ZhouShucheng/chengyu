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
- **主题只提供 token 值**：换肤 = 换一套 `ThemePalette`，所有组件自动跟着变。
- **扩展点只追加、不替换**：需要在结果卡底部加按钮，用插槽注入，而不是改组件源码。

## 1. 目录：一个 UI 根，内部分层

```text
lib/ui/                                   # 所有共享 UI 代码（不含业务）
  ui.dart                                 # 统一入口：功能层只 import 这个文件
  theme/
    app_theme.dart                        # ThemeTokens、AppTheme、AppThemeScope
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
    pixel_display.dart                    # 图标按钮、分隔线、进度条、缩略图、徽标
  components/                             # 组合组件（不 import features）
    pixel_page.dart                       # 页面骨架与标题栏
    pixel_list.dart                       # 列表行与面板内分隔行
    pixel_states.dart                     # 空状态、提示卡、轻提示
    pixel_dialog.dart                     # 对话框、文字输入框、底部动作表
    pixel_navigation.dart                 # 底部标签栏、悬浮按钮
  slots/
    app_slots.dart                        # 插槽注册表与注入点
lib/features/                             # 业务功能：页面 + 功能专用组件 + store
lib/core/                                 # 领域纯函数：bookmarks / json / media plan
lib/app/app_shell.dart                    # 四个 tab 的外壳
lib/app/app_extensions.dart               # 内置模块向插槽注册的位置
lib/features/themes/theme_controller.dart # 当前主题、安装 / 导出 / 删除、持久化
```

为什么这样放（参照 DSH，但不照搬）：

- DSH 把 UI 拆成 `ui-primitives`、`ui-layout`、`ui-theme`、`ui-slots` 和几十个功能包，
  因为它是插件宿主，每个包要独立发布、独立加载。
- 我们是单个 Flutter 应用，不需要几十个包；但需要同样的**边界**：原子层、组合层、
  主题层、插槽层、功能层各归其位，而不是平铺在一个目录里。
- 因此：共享 UI 全部收在 `lib/ui/`，原子组件在它的 `primitives/` 子目录；功能页面
  仍留在 `lib/features/<feature>/`，因为它和业务状态强耦合。DSH 的 `ui-session`、
  `ui-settings` 也是按功能分包的，而不是塞进 `ui-primitives`。
- 内置主题按「一个主题一个文件夹」放在 `ui/theme/themes/<id>/`，`registry.dart` 只负责
  汇总；新增内置主题 = 新建一个文件夹 + 在 registry 注册一行，不改其他主题。

职责边界：

| 层              | 可以做                             | 不可以做                          |
| --------------- | ---------------------------------- | --------------------------------- |
| `ui/theme`      | 定义 token、色板、主题推导         | 依赖组件、页面、业务状态          |
| `ui/primitives` | 布局、样式、交互、动效             | import `components` / `features`  |
| `ui/components` | 组合原子组件，提供页面骨架与交互壳 | import `features`、读写业务数据   |
| `ui/slots`      | 定义插槽与注入点                   | import 任何 UI 组件或业务代码     |
| `features`      | 业务状态、数据转换、组合组件       | 写死颜色 / 字号 / 间距 / 动效时长 |
| `app`           | 组装 tab、注入主题与插槽           | 在 tab 内部复制页面结构           |
| 主题包（JSON）  | 提供色板与少量密度参数             | 执行代码、改布局、注入插槽        |

功能层只从 `lib/ui/ui.dart` 导入设计系统；直接 import `ui/primitives/...` 会在
`design_system_test.dart` 的护栏里失败。

## 2. 令牌化：页面与组件只读 `ThemeTokens`

```dart
final t = context.tokens;
Text('解析', style: t.type.display);
PixelPanel(child: ...);          // 内边距用 t.metrics.panelPadding
PixelProgressBar(value: 0.4);    // 高度用 t.metrics.progressHeight
```

`ThemeTokens` 分五组：

| 组         | 内容                                                                                                   |
| ---------- | ------------------------------------------------------------------------------------------------------ |
| `colors`   | 页面 / 面板 / 凹陷 / 描边 / 强调 / 成功 / 危险 / 文本 / 输入框 / 焦点；`onAccent` 由强调色亮度自动推导 |
| `type`     | 字体族与 display / heading / body / caption / label / button / micro                                   |
| `metrics`  | 描边、硬投影、间距阶梯、控件尺寸、面板与输入框内边距、动效外的尺寸                                     |
| `patterns` | 页面 / 面板 / 凹陷 / 输入框的底纹                                                                      |
| `motion`   | fast / base / slow 时长、standard / emphasized 曲线、toast 停留时长                                    |

硬规则（`test/widgets/design_system_test.dart` 静态扫描，违反即失败）：

- `lib/features`、`ui/primitives`、`ui/components`、`ui/slots` 不出现 `Color(0x...)`
  与 `Colors.red` 等具体颜色；唯一例外是 `Colors.transparent`（`ui/theme` 负责定义）
- 不出现 `TextStyle(...)` 与字面量 `fontSize: 12`
- 不出现 `EdgeInsets.all(14)` 这类字面量间距；内边距必须来自 `t.metrics`
- 组件不写死 `Duration(milliseconds: ...)`，动效用 `t.motion`
- 页面不自己拼 `Scaffold`，统一用 `PixelPage`
- 新视觉属性不能只写在组件里：必须进 token，或写进 `theme-rules.md` 的
  「明确不可主题化」清单

组件内部允许从 token 推导（例如 `t.metrics.md - 2`），但推导规则只存在于
`ui/primitives` 与 `ui/components`，页面不复制这些数字。

## 3. 组件清单（新增 UI 先找这里）

| 组件                                            | 用途                                       |
| ----------------------------------------------- | ------------------------------------------ |
| `PixelPage` / `PixelPageList`                   | 背景棋盘、SafeArea、统一页面内边距         |
| `PixelPageHeader`                               | 标题、说明、返回键、右侧动作、插件插槽     |
| `PixelHeaderAction` / `PixelIconButton`         | 标题栏方形图标按钮、角标、返回键、行尾更多 |
| `PixelSectionTitle`                             | 面板小节标题（图标 + 文字）                |
| `PixelPanel` / `PixelWell` / `DashedBox`        | 卡片、凹陷输入区、虚线占位                 |
| `PixelDivider`                                  | 细分隔线                                   |
| `PixelButton` / `PixelActionButton`             | 普通按钮（含危险态）与大方形图标按钮       |
| `PixelCheckbox` / `PixelCheckRow`               | 复选框（含半选 / 禁用）、可勾选行          |
| `PixelSegmented`                                | 分段选择                                   |
| `PixelTextField` / `PixelSelect` / `PixelField` | 输入框、下拉入口、只读字段                 |
| `PixelListRow` / `PixelListTile`                | 列表行骨架与面板内分隔行                   |
| `PixelThumb` / `PixelImage`                     | 网络缩略图与图片（占位 / 失败 / 解码宽度） |
| `PixelSelectableTile`                           | 可选中的方形瓦片（图片网格）               |
| `PixelBadge` / `PixelChip` / `PixelIconBox`     | 小徽标、标签、方形图标框                   |
| `PixelProgressBar`                              | 下载进度条                                 |
| `PixelEmptyState`                               | 空状态（图标 + 文案 + 动作 + 插槽）        |
| `PixelMessageCard`                              | 信息 / 成功 / 失败提示卡                   |
| `showPixelDialog` / `showPixelTextInputDialog`  | 对话框与文字输入对话框                     |
| `showPixelActionSheet`                          | 底部动作表                                 |
| `showPixelToast`                                | 统一样式的轻提示                           |
| `PixelTabBar` / `PixelFloatingButton`           | 底部标签栏、右下角悬浮按钮                 |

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
| `settingsSections`  | 设置页解析面板之后           | `SettingsPage`    |
| `tasksFooter`       | 下载任务页列表底部           | `TasksPage`       |
| `emptyStateActions` | 空状态文案下方               | `PixelEmptyState` |

约束：

- 插槽只负责「放在哪」；注入的 widget 同样必须只用 token
- 插槽不能替换标题、主按钮、列表行等核心结构，只能追加
- 主题包是纯 JSON，**不能**注入代码；插槽只给内置功能模块与后续插件用
- 没有注册时插槽返回零高度，页面行为与没有插槽完全一致

## 5. 动效 token

- 时长与曲线只在 `ThemeTokens.motion`：`fast` / `base` / `slow`、`standard` /
  `emphasized`、`toast`
- 主题可以调整动效节奏，但不能让组件依赖布局动画；进度条、按钮按压、轻提示已经接入
- 复杂动画（下载进度、页面切换）仍由组件内部实现，主题只改时长 token
- 不引入 Lottie / WebGL 等额外运行时；需要时先按依赖策略报批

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
  它们分别是**默认日间 / 夜间主题**
- 设置 →「外观」：
  - 默认主题：跟随系统 / 日间 / 夜间；选中默认模式表示「没有显式主题覆盖」
  - 自定义主题：显示当前显式选择的主题名，未选择时显示「未启用」；点它打开
    切换主题弹窗，「设置」进入主题设置页
  - 默认模式与自定义主题互相独立：显式选主题时默认模式取消高亮但不禁用；
    点任一默认模式会清除显式选择
  - 显示全局快捷主题按钮：控制右下角循环切换按钮
- 主题设置页：只保留当前主题、新建 / 导入 / 导出 / 删除
- 切换主题弹窗：一行「内置 / 自定义 / 日间 / 夜间」筛选 + 主题列表，外观页与
  主题设置页共用
- 所有主题共享同一套排版 / 间距规则，只改色板与少量密度参数（`cell` / `border` /
  `shadow` / `dense` / `mode` / `radius` / `flat` / `fontScale`）；`dense` 与
  `fontScale` 只缩放字号，间距与控件尺寸当前不可覆盖
- 主题不能执行任意 CSS / JS / Dart；页面不解析表达式，只读 token
- `family` 可指定字体族：像素主题用内置 `FusionPixel`；浅色 / 深色用 `sans-serif`
  跟随系统无衬线字体。主题包不携带字体文件，系统没有的字体名会回退

### 换肤入口

和 DSH 的 `ctx.theme.overrideTokens(source, tokens)` 对应，本项目有四个入口：

| 入口       | 位置                                                | 作用                                              |
| ---------- | --------------------------------------------------- | ------------------------------------------------- |
| 令牌层     | `ThemePalette` → `buildTokens`                      | 主题作者只需提供色板 / 密度参数，组件不改         |
| 运行时安装 | `ThemeController.installJson` / `installBytes`      | 导入 `.tooltheme`（JSON 或 zip），立即生效        |
| 切换       | `ThemeController.select` / `setMode` / `useDefault` | 显式选主题、跟随系统 / 日间 / 夜间、回到默认      |
| 全局应用   | `AppThemeScope`                                     | 把当前主题挂到 widget 树，页面读 `context.tokens` |
| 追加 UI    | `AppUiSlots` / `AppSlot`                            | 功能模块追加组件，不改主题与核心结构              |

UI 入口在设置 → 外观与主题设置页；主题作者入口是 `theme.json`。

当前 **没有**提供「只覆盖部分 token」的增量入口：`.tooltheme` 需要完整色板。如果
要做到 DSH 那样只覆盖强调色并继承其余值，需要增加 `extends: "<内置主题 id>"` + 局部
`colors` 的合并逻辑，暂未实现。

### 色板字段

`ThemePalette` 是主题包与内置主题共用的唯一输入：

| 分组 | 字段                                                                                  |
| ---- | ------------------------------------------------------------------------------------- |
| 页面 | `page` / `pageDot` / `panel` / `panelDot` / `sunk` / `sunkDot` / `field` / `fieldDot` |
| 线性 | `frame` / `shade` / `focus`                                                           |
| 强调 | `accent` / `accentDark` / `success` / `danger`                                        |
| 文本 | `text` / `muted` / `label`                                                            |
| 密度 | `family` / `cell` / `border` / `shadow` / `dense` / `fontScale` / `radius` / `flat`   |
| 分类 | `mode`：只能是「日间」或「夜间」；缺失或空值按「日间」                                |

`buildTokens` 由这些字段推导 `AppType`、`AppMetrics`、`AppPatterns` 与 `AppMotion`；
新增内置主题只需增加一个 `ThemePalette` 常量。

### `.tooltheme` 格式

`.tooltheme` 是 zip，只允许 `theme.json`（当前不打包字体与预览图）：

```json
{
  "version": 1,
  "format": "toolbox-theme",
  "id": "my-theme",
  "name": "我的主题",
  "family": "FusionPixel",
  "cell": 8,
  "border": 2,
  "shadow": 4,
  "dense": false,
  "fontScale": 1,
  "mode": "日间",
  "radius": 0,
  "flat": false,
  "colors": {
    "page": "#000000",
    "pageDot": "#0F0F19",
    "panel": "#14141D",
    "panelDot": "#1A1A26",
    "sunk": "#0B0B12",
    "sunkDot": "#14141F",
    "frame": "#6A6A99",
    "shade": "#26263C",
    "accent": "#FFD23F",
    "accentDark": "#F4C437",
    "success": "#5CFF8F",
    "danger": "#FF5A5F",
    "text": "#DCDCF0",
    "muted": "#8E8EA8",
    "label": "#B4B4CC",
    "field": "#20202E",
    "fieldDot": "#272738",
    "focus": "#38E8FF"
  }
}
```

规则：

- 颜色只接受 `#RRGGBB` / `#AARRGGBB`
- `id` / `name` / `colors` 必填；缺字段整包拒绝
- `mode` 只接受「日间」或「夜间」；没有该字段或值为空时按「日间」处理，其他值整包
  拒绝
- `radius > 0` 且 `flat: true` 时关闭棋盘格、像素括角与硬投影，使用圆角扁平外观
  （浅色 / 深色主题即如此）；像素主题保持 `radius: 0 / flat: false`
- `family` 是字体族：像素主题用内置 `FusionPixel`；浅色 / 深色用 `sans-serif`
  跟随系统无衬线字体，并通过 `fontScale: 1.15` 放大字号，接近 DeepSeek Android
- `fontScale` 只影响字号比例，不改变布局
- 安装时若 id 与内置主题冲突，自动改成 `<id>-custom`，避免遮蔽内置主题
- 同 id 再次安装视为覆盖
- 压缩包上限 32 MB；只解压 `theme.json`，不接受路径穿越
- 也可以直接粘贴上面的 JSON 安装

### 安装 / 导出 / 删除

- 导入：设置页「导入」选择 `.tooltheme`，或「新建」粘贴 JSON
- 导出：把当前主题写回 `theme.json` 并 zip，保存到系统「下载」；保存失败时保留提示
- 删除：只允许删除自定义主题；删除当前主题会回到当前默认模式解析
- 状态写在 `<support>/themes.json`：`{ version: 2, mode, selected, quickButton, custom: [palette…] }`，
  兼容旧版 `current` 字段

## 8. 新增主题时的检查清单

1. 新建 `ThemePalette` 常量（或写 `theme.json`），填色板与密度参数，并标注
   `mode`（日间 / 夜间）
2. 切到该主题，检查四个 tab、对话框、底部动作表、空状态、通知文案
3. 运行 `flutter test test/widgets/design_system_test.dart`，确认没有写死样式
4. 真机检查浅色主题下的对比度与禁用态
5. 补 golden 只在视觉结构变化时做；单纯换色不复制整套基线

## 9. 新增页面 / 组件时的检查清单

0. 先读 [`theme-rules.md`](theme-rules.md)，按其中的决策树选 token
1. 页面用 `PixelPage` / `PixelPageList`，不要自己拼 `Scaffold`
2. 标题用 `PixelPageHeader`，小节标题用 `PixelSectionTitle`
3. 卡片用 `PixelPanel`，输入框用 `PixelTextField`，按钮用 `PixelButton`
4. 列表行用 `PixelListRow`（面板内连续行加 `PixelListTile`）
5. 对话框 / 底部动作表 / 轻提示分别用 `showPixelDialog` / `showPixelActionSheet` /
   `showPixelToast`
6. 功能层统一 `import '../../ui/ui.dart';`，不直接 import 子目录
7. 需要新视觉结构时先扩展 `ui/primitives` / `ui/components`，再在页面组合
8. 需要「在固定位置追加功能」时加插槽，不要改页面源码里的固定动作
9. 跑 `dart format`、`flutter analyze`、`flutter test`、`flutter build web`

## 10. 旧 CSS 主题包迁移

旧 `.tooltheme` 的 `style` 是 CSS 文本，Flutter 无法等价执行。当前策略：

1. 读取 `tokens` / 色板，能映射的颜色尽量映射
2. CSS `style` 段丢弃，导入结果明确提示「样式已丢弃」
3. 内置主题由代码提供新版色板，不依赖旧包

## 11. 未做

- 图标包 `ThemeIcons`：当前仍是 79 处直接 `Icons.x`
- 动效进主题包：`AppMotion` 固定，`theme.json` 没有 motion 字段
- 间距 / 控件尺寸逐个 token 化：当前只有 `dense` 整体缩放
- 部分 token 继承（`extends`）：`.tooltheme` 仍需完整色板
- 字体全局表与引用计数（主题包携带字体）
- 预览图、AI 提示词、主题编辑器
- 插槽的运行时开关（当前由 `app_extensions.dart` 静态注册）
- 主题包的授权信息与来源记录
