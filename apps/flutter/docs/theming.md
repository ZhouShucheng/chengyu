# 主题系统

主题包格式、主题色预设、导入导出与新增主题检查清单见 [`theme-pack.md`](theme-pack.md)。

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

`ThemeTokens` 分组：

- **`colors`**：页面 / 面板 / 凹陷 / 描边 / 强调 / 成功 / 危险 / 文本 / 图标 / 输入框 / 焦点 / 禁用 / 遮罩 / 选择 / 滚动条 / 分隔线；`onAccent` 由强调色亮度推导
- **`type`**：字体族与 display / heading / label / body / caption / button / micro
- **`tabBar`**：底部标签栏专属排版（`AppTabBarTokens`）：未选中基准 14sp / w600、选中基准 16sp / w700，随主题字体族与 `fontScale` / `dense` 整体缩放；颜色由普通模式 `colors.text` / `colors.muted` 或沉浸态 `player.*` / `soda.*` 提供；整条底栏透明、直接透出页面背景（`CheckerBackground` 的棋盘格 / 背景图 / 环境动效连续延伸），不铺面板底色、不画顶边与阴影；高度走 `metrics.tabBarHeight`（默认 52），「音乐」小封面走 `metrics.tabBarCoverSize`（默认 22）/ `tabBarCoverGap`（默认 5）与 `radii.tabCover`（默认 5）
- **`metrics`**：描边、硬投影、间距阶梯、控件尺寸、内边距、分类圆角、禁用透明度、浮层宽度 / 最大高度、首页顶部栏 / 标签指示条 / 三横线 / 网格间距 / 切角 / 侧边栏宽度、底部标签栏高度 / 小封面尺寸与间距
- **`patterns`**：页面 / 面板 / 凹陷 / 输入框的底纹；页面可带主题包背景图（位图或 SVG）
- **`motion`**：fast / base / slow / toast 时长、standard / emphasized 曲线与 `profile`（主题高级 `motionProfile` 补丁；用户侧使用动画目录 + 事件白名单 + 选择表，见 [`motion.md`](motion.md)）
- **`backgroundMotion`**：背景星点动效：数量、闪烁、速度、漂移、颜色、光晕；不配置则背景静止
- **`icons`**：每个 UI 图标对应的 `ThemeIcon`：Material 字形或主题包位图 / SVG；包含首页 / 笔记 / 音乐 / 记账 / 拖拽 / 播放器图标（随机 / 循环 / 上一首 / 下一首、截图 / 章节 / 播放模式 / A-B / 后台播放 / 字幕样式 / 在线字幕 / HUD 编排 / 手势等）
- **`player`**：视频播放器专属令牌：舞台背景、顶部 / 底部渐变遮罩（竖屏遮罩高度 `topScrimHeight` / `bottomScrimHeight`）、按钮底色、面板底色、前景 / 次级文字、进度条轨道 / 滑块（视频保留纯白）、拖动区间高亮 `seekRange`（历史兼容 token；视频进度条已播放段与长按目标区间实际使用
  `colors.accent`）、HUD、错误色；`type`（`AppPlayerType`）为播放器浮层专属系统无衬线纯白字（标题 / 元信息 / 按钮标签 / 顶栏 / 标签 / 时间 / 长按预览目标时间 `scrubTime` 与总时长 `scrubTotal` / HUD，均带阴影），`chromeIconSize` /
  `chromeTouchSize` / `compactBarHeight`（竖屏进度条下方紧凑操作行高度，默认 44）/ `feedCornerRadius`（推荐流视频画面底部圆角，默认 16）/ `moreSheetCollapsedFactor` / `moreSheetExpandedFactor` / `moreSheetCompactHeight` / `moreSheetCompactCollapsedFactor` / `moreSheetCompactExpandedFactor`（更多工具面板分类网格高度上限 / 二级详情上限与矮屏阈值，默认 0.5 / 0.5 / 480 / 0.85 / 0.85，固定在 `AppPlayerTokens`）/ `actionIconSize` / `actionTouchSize` / `centerPlaySize` / `tabPlaySize` / `tabPlayIconSize` 为浮层按钮与底部播放圆键尺寸，
  `seekNormalHeight` / `seekExpandedHeight` / `seekThumbSize` / `seekExpandedThumbWidth` / `seekExpandedThumbHeight` / `seekMarkerWidth` / `seekMarkerHeight` / `seekTouchHeight` /
  `seekPreview*` 为进度条与长按预览尺寸，`seekChapter` / `seekChapterWidth` / `seekChapterHeight` 为章节刻度颜色与尺寸，`subtitleWhite/Yellow/Cyan/Green/Pink` 与 `subtitleOutline` / `subtitleShadow` 为字幕扩展颜色与描边 / 阴影（固定在 `AppPlayerTokens`，不随主题包覆盖），`tagBackground` / `iconShadows` / `tabMuted` 为标签底、图标阴影与视频悬浮底栏未选中文字色（默认 60% 白）；推荐流进度条满宽但无时间行，底部栏与画面下沿分离；固定深色半透明浮层，浮层字体与按钮不跟随全局点阵字体与主题强调色（进度条强调色除外）。推荐流竖滑播放器、
  默认竖屏整剧播放器（三级清屏 / 全屏级控件显隐与紧凑底栏）与横屏全屏叠层全部只用这一组；首页 / 搜索 / 收藏 / 面板等普通页面仍用 `colors` / `type` / `metrics`
- **`music`**：经典音乐播放器与音乐页专属令牌：日间 / 夜间主题派生的背景三段渐变与光晕、唱机卡片、按钮 / 面板底色、描边、前景 / 次级文字、进度条、实心播放键前景与光晕（`playForeground` / `playGlow`）、强调色浅底（`accentSoft`，图标底块 / 当前曲目高亮）、黑胶唱片 / 纹路 / 边缘、唱臂 /
  配重、底部提示条、错误色与硬投影；不读取封面动态取色
- **`soda`**：仿汽水音乐播放器专属令牌（`AppSodaPlayerTokens`）：独立于经典模式配色，日间 / 夜间主题派生的背景渐变与柔光、药丸 / 面板底色、描边、前景 / 次级文字、进度条、实心播放键前景与光晕、强调色浅底、底部提示条、错误色与硬投影，以及歌名上方两行歌词专属的
  `lyric`（`AppSodaLyricTokens`：当前行 / 下一句独立 TextStyle，不套用五级 `AppType`）；进度条使用独立高对比 `progressTrack`（前景色 28% 透明）/ `progressPlayed` / `progressThumb`（默认前景色）与 `progressThumbGlow`（默认透明），不占用强调色 `played`；进度条触控区高度 `progressTouchHeight`（默认 26）压缩时间行到细线的空白；底部仿汽水播放圆键尺寸走 `tabPlaySize`（默认 52）/ `tabPlayStroke`（默认 2.5）/ `tabPlayIconSize`（默认 30），可用 `metrics` 的 `sodaTabPlaySize` / `sodaTabPlayStroke` / `sodaTabPlayIconSize` 覆盖；操作行（喜欢 / 评论 / 分享 / 更多）只显示图标且改为内置实心圆角矢量图标（`sodaFavorite` / `sodaComment` / `sodaShare` / `sodaMore`，主题包可用 `icons` 名称映射或 SVG / 位图覆盖），尺寸走 `actionIconSize`（默认 32）/ `actionButtonSize`（默认 48）/ `actionGap`（默认 20），可用 `sodaActionIconSize` / `sodaActionButtonSize` / `sodaActionGap` 覆盖；左侧图标在触控区内左对齐、更多图标框右对齐，分别与封面左右边框对齐（更多三点在 32dp 图标框内居中，视觉上距封面右边框约半个图标框）；底部「音乐」缩略图在仿汽水推荐流播放且位于其它 tab 时叠加均衡器：三条圆角竖条宽 `tabEqualizerBarWidth`（默认 2）/ 间距 `tabEqualizerGap`（默认 2）/ 最小高 `tabEqualizerMinHeight`（默认 4）/ 最大高 `tabEqualizerMaxHeight`（默认 11）/ 周期 `tabEqualizerPeriod`（默认 1100ms）/ 颜色 `tabEqualizerColor`（默认白色）/ 封面暗色遮罩 `tabEqualizerScrim`（默认 35% 黑），可用 `metrics` 的 `sodaTabEqualizer*` 与颜色 `sodaTabEqualizer` / `sodaTabEqualizerScrim` 覆盖；普通播放器点播与经典模式不显示；封面取色生效时仅统一音乐页「推荐」tab 内容与全屏仿汽水播放页局部由 `coverTint` 从封面面积平均氛围色重算颜色 token（顶部 tab 栏与其它顶部 tab 保持外层主题，见 ADR-0071）：低饱和中等偏深底色 + 浅色文字 / 图标，不随外层日间主题变浅；
  播放页整屏背景使用由封面明暗分布（暗→亮）决定的不透明三段柔和氛围渐变（不铺封面图、不叠半透明层），无封面 / 取色失败回落主题 `soda` 令牌
- **`homeShapes`**：当前主题允许首页磁贴使用的形状集合：`rounded` / `cut` / `pill` / `circle`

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

| 组件                                                                     | 用途                                                                                                                                |
| ------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------- |
| `PixelPage` / `PixelPageList`                                            | 背景棋盘、SafeArea、统一页面内边距                                                                                                  |
| `PixelPageHeader`                                                        | 标题、说明、返回键、右侧动作、插件插槽                                                                                              |
| `PixelHeaderAction` / `PixelIconButton`                                  | 标题栏方形图标按钮、角标、返回键、行尾更多                                                                                          |
| `PixelSectionTitle`                                                      | 面板小节标题（图标 + 文字，可强调图标；二级页可 L3 compact）                                                                        |
| `PixelPanel` / `PixelWell` / `DashedBox`                                 | 卡片（可带状态色描边 / 括角）、凹陷区、虚线占位                                                                                     |
| `PixelDivider`                                                           | 细分隔线                                                                                                                            |
| `PixelButton` / `PixelActionButton`                                      | 普通按钮（含危险态）与大方形图标按钮                                                                                                |
| `PixelCheckbox` / `PixelCheckRow`                                        | 复选框（含半选 / 禁用）、可勾选行                                                                                                   |
| `PixelSegmented`                                                         | 分段选择（选中项强调描边）                                                                                                          |
| `PixelTextField` / `PixelSelect` / `PixelField`                          | 输入框、下拉入口、只读字段                                                                                                          |
| `PixelListRow` / `PixelListTile`                                         | 列表行骨架与面板内分隔行                                                                                                            |
| `PixelNavRow`                                                            | 设置 / 工具页的标题导航行（可强调图标 + 标题 + 右箭头）                                                                             |
| `PixelThumb` / `PixelImage`                                              | 网络缩略图与图片（占位 / 失败 / 解码宽度）                                                                                          |
| `PixelSkeleton` / `PixelSkeletonBlock`                                   | 循环骨架容器（按解析中卡片成品播放）与占位块（读主题色 / 动效，遵循减少动画）                                                       |
| `PixelSelectableTile`                                                    | 可选中的方形瓦片（图片网格）                                                                                                        |
| `PixelBadge` / `PixelChip` / `PixelIconBox`                              | 小徽标、标签、方形图标框                                                                                                            |
| `PixelChoiceChip`                                                        | 可选中的小标签（查看器成品切换、本地音乐来源下拉等；选中时强调色描边，可选 `trailing` 尾部图标，父级限宽时长文案省略）              |
| `PixelProgressBar`                                                       | 下载进度条                                                                                                                          |
| `PixelSlider`                                                            | 可拖动进度条（视频 / 音频拖动定位，范围内 0–1）                                                                                     |
| `PixelEmptyState`                                                        | 空状态（按「空状态出现」事件解析图标 / 视觉成品 / 通用入场 + 文案 + 动作 + 插槽，可传专属 `MotionTarget`）                              |
| `PixelMessageCard`                                                       | 信息 / 成功 / 失败提示卡                                                                                                            |
| `showPixelDialog` / `showPixelTextInputDialog` / `showPixelChoiceDialog` | 对话框、文字输入对话框与统一单选列表弹窗（`PixelChoiceOption`）                                                                     |
| `showPixelImagePreview`                                                  | 图片 / 封面放大预览弹窗（可缩放，可带下载按钮）                                                                                     |
| `showPixelPopover` / `showPixelPopoverMenu` / `showPixelColorPopover`    | 贴着控件弹出的浮层、锚定菜单与取色器，不遮挡当前页                                                                                  |
| `showPixelActionSheet`                                                   | 底部动作表                                                                                                                          |
| `PixelToast` / `PixelToastStyle` / `PixelToastAnimation`                 | 通用轻提示原子组件（默认主题 token，可覆盖样式与动画）                                                                              |
| `showPixelToast`                                                         | 就近定位的轻提示宿主（有锚点贴操作行，无锚点回落底部或居中）                                                                        |
| `PixelTabBar` / `PixelFloatingButton`                                    | 汽水式底部标签栏（5 列等宽纯文字、选中放大加粗、未选中次级色；支持「音乐」小封面与选中视频 / 仿汽水音乐播放键覆盖）、右下角悬浮按钮 |
| `PixelMenuButton` / `PixelTopTabs`                                       | 三条递减横线菜单按钮、横向可滑动模块标题栏                                                                                          |
| `PixelDrawer`                                                            | 左侧滑出侧边栏（遮罩 + 滑入面板 + drawer slots）                                                                                    |
| `PixelTileCard`                                                          | 首页磁贴外观（圆角 / 切角 / 胶囊 / 圆形 + 状态描边）                                                                                |

轻提示拆成视觉原子组件与浮层宿主：`PixelToast` 只负责气泡本身，不绑定 Overlay；
默认样式全部来自主题 token，可用 `PixelToastStyle` 逐项覆盖背景 / 前景 / 描边 / 圆角 /
内边距 / 文字 / 最大宽度 / 投影。`showPixelToast(context, message, anchorKey: ...)`
负责定位、动画与自动消失：传入 `anchorKey` 或 `anchorContext` 时在操作行正下方居中显示，
空间不足翻到上方，始终夹在安全区；没有锚点或锚点失效时按 `placement` 回落到屏幕底部
居中（默认）或屏幕中间（`PixelToastPlacement.center`，优先于锚点）。
`PixelToastAnimation` 可用 `trigger` / `closeTrigger` / `match` 覆盖出现与退场使用的
触发器（默认 `surface.open` / `surface.close` + `{surface: toast}`）、用 `holdDuration`
覆盖停留时长，仍受 `MotionScope` 减少动画与预览倍速限制；同一时间只保留一条提示。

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

- 基础节奏与曲线在 `ThemeTokens.motion`：`fast` / `base` / `slow`、`standard` /
  `emphasized`、`toast`。主题包用 `motion` 覆盖：`fast` / `base` / `slow` / `toast`
  是毫秒数，`standard` / `emphasized` 是曲线名（`linear` / `easeOutCubic` /
  `easeOutBack` 等）。
- **用户配置层**：App 内置动画目录 `builtinMotionPrograms`（写完的成品）+ 每个全局
  事件的语义白名单 `motionGlobalWhitelists`。用户只能在全局事件或特殊位置上从所属
  事件白名单里选一个成品；预设（`MotionPreset`）保存 `{ id, name, color, selections }`
  选择表，经 `motionProfileFromSelections` 转成运行时方案。用户界面不提供程序编辑、
  多效果层组合或曲线 / 档位 / 强度 / 步进 / 参数调节；内置「轻简」「灵动」也是选择表。
- **主题作者层**：`ThemeTokens.motion.profile`（`ThemePalette.motionProfile`）保留
  高级 `MotionProfile { programs, bindings }`：程序 = 多效果层 + 档位 / 强度 / 时长 /
  曲线 / 步进 + 层时间窗口，绑定 = 固定触发器 + 作用域（`instance` / `anchor` / `role`
  / `surface` / `global`）+ 可选 `match` + 程序 id + `mode: replace | add`；binding
  可引用目录成品 id 或主题自定义 `theme.*` 程序。白名单只约束 App 内用户预设；主题
  自定义程序只在「主题默认」生效。完整格式、事件白名单、效果 / 参数白名单与解析优先级见
  [`motion.md`](motion.md)。
- 所有动效模型、目录、解析与运行时集中在 `lib/ui/motion/`：`model/`（触发器 / 作用域 /
  目录与白名单 / 程序 / 方案 / 绑定 / 选择表转换）、`effects/`（效果渲染与参数规格）、
  `recipe/`（`ResolvedMotion` 层解析与内置预设）、`preset/`（选择表快照）、`runtime/`
  （`MotionScope` / `MotionReplay` / `PixelMotionExit` / `MotionLoop` / `MotionPress` /
  `MotionProgress` / `MotionAutoDismiss` / `MotionSurfaceTransition` /
  `buildMotionReorderLift` / `buildMotionTransition` / `MotionTapFeedback` /
  `MotionScreenTapLayer`）。公共入口在 `ui/primitives` 与 `ui/components`：
  `PixelPressable`（`press`）、`PixelChoiceChip` / `PixelSegmented` / `PixelCheckbox` /
  `PixelColorOption` / `PixelTopTabs`（`selection.change`）、`PixelImageReveal` /
  `PixelImage`（`asset.reveal`）、`PixelProgressBar`（`progress.change`）、
  `PixelMessageCard`（结果反馈）、`showPixelSheet`（任意自定义底部面板）。
- 解析优先级：**关闭 / 减少动画**（最高，时长归零、粒子与循环停止）＞ 作用域绑定
  （`instance > anchor > role > surface > global`，同作用域精确 `match` 优先；
  预设选择表替换下层或目标 `inherit` 跟随默认；主题高级绑定可用 `replace` / `add`；
  `none` 静音）＞ 预设选择表（激活预设时完整替换主题动效）＞ 主题 `motionProfile`
  高级补丁 ＞ 内置默认目录方案。旧 `motionEffects` / `motionClips` 不再读取，旧预设
  （无 `selections`）被拒绝。
- 已接入全部 21 个触发器：页面路由（`pixelRoute`）、对话框 / 浮层 / 动作表 / 侧边栏 /
  轻提示（`surface.open` / `surface.close` + `surface` match）、Tab 与主题切换、
  内容替换、全局点击（`tap`：根层 `MotionScreenTapLayer` 在短点击位置播放一次粒子）与
  推荐源点击（`tap` + `anchor:recommendSource`，默认飘雪并消费该次指针）、按压
  （`press`：状态驱动）、列表增删、提交成功 / 失败、图片出现、空状态出现（`empty.reveal`：
  `PixelEmptyState` 解析事件 + 可选目标，音乐空状态默认「唱片声波」视觉成品，通用入场走
  `MotionReplay`）、进度条
  （`progress.change`）、选项切换、解析中卡片等待循环（`loading.loop` +
  `anchor:parsingCard`）、背景环境动效（`ambient` + `backgroundMotion` 参数）与书签
  拖拽抬起 / 落位。
  `popoverMaxHeight` / `colorLabelWidth` 与首页相关尺寸（`homeHeaderHeight` /
  `homeTabIndicatorWidth` / `homeTabIndicatorHeight` / `menuWidth` / `menuLineHeight` /
  `menuLineGap` / `homeGridGap` / `homeTileCut` / `drawerWidth`）也在这里覆盖
- `radii` 支持 `panel` / `button` / `field` / `dialog` / `thumb` / `chip` /
  `segment` / `badge` / `homeTile`，未写的分类回落到 `radius`
- `homeShapes` 可选数组，只接受 `rounded` / `cut` / `pill` / `circle`；缺失时用默认
  全部四种，`extends` 未写时继承基础主题，写非法形状 / 类型整包拒绝
- `motion` 的时长单位是毫秒；曲线名见 `motion_recipe.dart` 的 `parseMotionCurve`

### 背景星点动效

主题可以在 `theme.json` 里配置 `backgroundMotion` 参数，并在 `motionProfile` 里把
`ambient` 绑定到一个包含 `starfield` / `rain` / `bubbles` 的程序（可直接绑定目录成品
`builtin.ambient.starfield` / `builtin.ambient.rain` / `builtin.ambient.bubbles`，也可写
主题自定义程序），才会在背景图 / 棋盘格之上叠加环境动效层。仅写 `backgroundMotion` 不启用任何动画；旧的
`backgroundAmbient` 字段不再读取。环境层由 `lib/ui/motion/effects/` 里的
`PixelStarfield` / `PixelRain` / `PixelBubbles` 绘制，不执行 SVG / GIF 动画：

```json
"motionProfile": {
  "programs": [
    { "id": "theme.ambient", "name": "星点", "layers": [{ "effect": "starfield" }] }
  ],
  "bindings": [
    { "trigger": "ambient", "scope": "global", "program": "theme.ambient" }
  ]
},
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

- `backgroundMotion` 缺省时若 `ambient` 绑定了环境效果，运行时使用 `fallbackBackdropMotion`
  兜底参数；`ambient` 绑定为 `none` 或未绑定时背景保持静态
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

## 7. 新增页面 / 组件时的检查清单

0. 先读 [`theme-rules.md`](theme-rules.md) 与 [`motion.md`](motion.md) 的「事件接入契约」：
   列出页面的交互点并映射到固定触发器；新交互先找共享入口或扩展共享组件，不要在页面里
   直接写转场 / 弹层 / 手写动画
1. 页面用 `PixelPage` / `PixelPageList`，不要自己拼 `Scaffold`
2. 标题用 `PixelPageHeader`，小节标题用 `PixelSectionTitle`
3. 卡片用 `PixelPanel`，输入框用 `PixelTextField`，按钮用 `PixelButton`（可点行 / 图标键 /
   选择标签 / 列表行用对应共享组件或 `PixelPressable`，自动带 `press`）
4. 列表行用 `PixelListRow`（面板内连续行加 `PixelListTile`）；内容分支切换用
   `MotionReplay(content.swap)`，列表删除用 `PixelMotionExit`，新增项用
   `MotionReplay(item.add)`，结果卡用 `PixelMessageCard`
5. 对话框 / 底部动作表 / 任意自定义底部面板 / 轻提示分别用 `showPixelDialog` /
   `showPixelActionSheet` / `showPixelSheet` / `showPixelToast`；页面内只展示气泡本身时用
   `PixelToast`；操作反馈给 `showPixelToast` 传最近操作行的 `anchorKey`，让它出现在操作行
   附近；贴着控件弹出的小面板用 `showPixelPopover`，菜单类用 `showPixelPopoverMenu`，
   不要另写居中对话框或直接调用 `showModalBottomSheet`
6. 自定义 `OverlayPortal` 浮层用 `MotionSurfaceTransition` 绑定 `surface.open/close`，
   不要自己写 `TweenAnimationBuilder` 或固定时长转场
7. 图片展示用 `PixelImage` / `PixelThumb` / `PixelImageReveal`（自动触发 `asset.reveal`）；
   进度条用 `PixelProgressBar`（自动触发 `progress.change`）
8. 功能层统一 `import '../../ui/ui.dart';`，不直接 import 子目录
9. 需要新视觉结构时先扩展 `ui/primitives` / `ui/components` 并接入对应触发器，再在页面组合
10. 需要「在固定位置追加功能」时加插槽，不要改页面源码里的固定动作
11. 跑 `dart format`、`flutter analyze`、`flutter test`、`flutter build web`

## 8. 未做 / 边界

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
