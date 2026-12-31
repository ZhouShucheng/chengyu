# 新增 UI 的主题化强制规则

面向所有在本仓库写 Flutter UI 的 AI / 开发者。**新增或修改任何视觉样式前必读。**

目标只有一句：**任何新增的 UI 样式，用户都应该能通过主题改变；不能改变的，必须
在本文「明确不可主题化」清单里有名字和原因。**

```text
能换肤 = 组件不写死任何视觉值
       + 视觉值都有具名 token
       + token 能被 ThemePalette / Material 映射 / 系统层消费
```

违反本文件的代码即使能编译、能通过旧测试，也视为未完成。

## 1. 十条硬规则

1. **先找组件，再写页面。** 页面只组合 `lib/ui/` 的组件；缺少视觉结构时新增
   `ui/primitives`（无业务语义）或 `ui/components`（组合结构），不在页面内联样式。
2. **视觉值只能来自 `ThemeTokens`。** 颜色、字体、字号、间距、尺寸、圆角、描边、
   阴影、底纹、动效时长 / 曲线、图标，全部读 `context.tokens`。
3. **需要新视觉值时，先扩 token，再写组件。** 顺序是：
   `ThemeTokens` → `ThemePalette`（可被 `.tooltheme` 覆盖）→ `buildTokens` →
   内置主题补值 → 组件使用 → 测试与文档。禁止「先写死，以后再说」。
4. **禁止字面量。** `Color(0x...)`、`Colors.red`、`TextStyle(...)`、`fontSize: 12`、
   `EdgeInsets.all(14)`、`Duration(milliseconds: 200)`、`Icons.xxx`、魔法圆角 /
   阴影数字都不允许出现在 `features/`、`ui/primitives/`、`ui/components/`、
   `ui/slots/`。唯一例外：`Colors.transparent`。
5. **状态也要 token。** 按下（`accentDark`）、选中（`accent`）、强调色上的前景
   （`onAccent`）都属于主题语义；不能靠在页面里临时 `withValues` 发明颜色。
   组件内部的禁用透明度等推导规则只写一次，不复制到页面。
6. **新 token 必须给出默认值。** `.tooltheme` 是可选字段：旧主题包缺这个字段时用默认值，
   不能导入失败。新增字段要同步 `ThemePalette` 构造、`toJson`、`fromJson`、
   4 套内置主题和兜底主题。
7. **系统层同样属于主题。** Material 默认组件、状态栏 / 导航栏、键盘明暗、通知颜色
   都要跟随主题：Material 走 `buildMaterialTheme`，系统栏走
   `systemUiOverlayStyleFor`，通知走 `TaskNotifier` 的 `color` 参数。
8. **插槽只追加。** 需要「在固定位置加功能」时用 `AppSlot`；不要复制页面源码改结构。
9. **主题包不执行代码。** `.tooltheme` 可以提供色板、尺寸 / 圆角 / 动效 / 图标映射
   与字体 / 背景 / 预览图 / 图标资源；不能注入 CSS / JS / Dart、不能改布局、不能加
   插槽。需要新能力时扩 token，不是扩执行能力。
10. **验收必须覆盖多主题。** 至少在浅色、深色、像素（深）三套主题下检查；改了视觉
    结构再补 golden，单纯换色不复制整套基线。

## 2. 决策树：这个样式该放哪

| 新增的视觉属性                            | token / 机制                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         | 能否被 `.tooltheme` 改                                                                                |
| ----------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------- |
| 颜色（任何用途）                          | `AppColors` + `ThemePalette` 字段                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    | 能（补色板字段）                                                                                      |
| 视频播放器浮层 / 进度条 / HUD / 字幕浮层  | `ThemeTokens.player`（`AppPlayerTokens`）+ `ThemePalette.extraColors` 的 `player*` 键；固定深色半透明，强调色 `playerPlayed` 缺省跟随主题强调色；`playerSeekBookmark`（进度条标记点）与 `playerAmbientScrim`（氛围模式遮罩）缺省为 `#FFD54F` / `#8A000000`；字幕浮层用 `AppPlayerType.subtitleSmall/Medium/Large` 三档字号与 `player.tagBackground` 底块，底边距 `subtitleBottomInset` / `subtitleControlsInset`；章节刻度 `seekChapter` 与字幕五色 / 描边 / 阴影颜色固定在 `AppPlayerTokens`（不随主题包覆盖）                                                                                                                                                                                                                                                                                                                                                      | 能（主题包 `colors` 里的 `player*` 额外键覆盖）                                                       |
| 音乐播放器 / 唱机 / 迷你播放条 / 音乐首页 | `ThemeTokens.music`（`AppMusicPlayerTokens`）+ `ThemePalette.extraColors` 的 `music*` 键（经典模式）；`ThemeTokens.soda`（`AppSodaPlayerTokens`，含歌名上方两行歌词专属 `lyric` 样式）+ `soda*` 键（仿汽水音乐，独立配色与歌词）；默认按当前主题日间 / 夜间色板派生柔和渐变、唱机配色与强调色浅底（`musicAccentSoft` / `sodaAccentSoft`，不按封面动态取色），`musicPlayed` / `sodaPlayed` 缺省跟随主题强调色。**受控例外**：仿汽水音乐模式下当前曲目封面取色成功时，仅仿汽水音乐「音乐」tab 与全屏仿汽水播放页通过局部 `MusicCoverTheme` 覆盖 `AppThemeScope` 为封面氛围色派生的完整颜色 token（`coverTintedPalette`：整张封面面积平均氛围色压成低饱和中等偏深底色，局部统一浅色文字 / 图标，不跟随外层日 / 夜明暗，同时保证对比度），页面仍只读 `ThemeTokens`；其它 tab / 二级页 / 全局弹窗保持根主题原配色，无封面 / 取色失败 / 经典模式回退主题原配色（ADR-0071） | 能（主题包 `colors` 里的 `music*` 额外键覆盖）                                                        |
| 强调色上的文字 / 图标                     | `colors.onAccent`（按亮度推导）                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      | 间接（随 `accent` 变）                                                                                |
| 用户主题色（强调色 / 字体色 / 图标色）    | `ThemeController` 本地状态 + `PaletteTheme.accentOverride` / `textOverride` / `textRoleOverrides`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    | 用户按主题 id 覆盖强调色、整体色、七个分级色与图标色，不能改其他 token                                |
| 强调色出现位置（操作 / 选中 / 状态）      | 组件语义变体：`primary` / `checked` / `selected` / `PixelPanelTone` / `PixelSectionTitle.accent` / `PixelSelect.accent`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              | 否：位置由产品代码决定；主题只换值                                                                    |
| 字体族 / 整体字号                         | `AppType` + `family` / `fontScale` / `font`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          | 能；字体文件随主题包                                                                                  |
| 文本角色（标题 / 正文…）                  | `AppType` 五级：`display` / `heading` / `label` / `body` / `caption`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 | 否：结构角色由代码统一                                                                                |
| 文字层级变体                              | `button` / `micro` 是 L4 / L5 变体，不新增级别                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       | 只能整体 `fontScale` / `dense`                                                                        |
| 底部标签栏                                | `ThemeTokens.tabBar`（`AppTabBarTokens`：选中 / 未选中两套 TextStyle，随主题字体族与 `fontScale` / `dense` 派生）+ 现有 `colors.text` / `colors.muted` / `player.*` / `soda.*` 颜色 + `metrics.tabBarHeight` / `tabBarCoverSize` / `tabBarCoverGap` + `radii.tabCover`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               | 能（高度 / 小封面尺寸 / 间距 / 圆角由主题 `metrics` / `radii` 覆盖；字号字重随 `fontScale` 整体缩放） |
| 间距 / 控件高度 / 图标尺寸                | `AppMetrics` + `ThemePalette.metrics`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                | 能（键与 `AppMetrics` 同名）                                                                          |
| 圆角 / 描边 / 硬投影                      | `AppMetrics` + `radii` / `border` / `shadow`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         | 能（圆角可按组件分类）                                                                                |
| 底纹（棋盘格 / 圆角扁平）                 | `AppPatterns` + `flat`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               | 能                                                                                                    |
| 页面背景图                                | `patterns.page.image / svg` + `background` 资源                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      | 能（位图或安全 SVG）                                                                                  |
| 动效时长 / 曲线                           | `AppMotion` + `ThemePalette.motion`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  | 能                                                                                                    |
| 事件动画配方（效果 / 档位 / 步进 / 参数） | `AppMotion.recipes` + `ThemePalette.motionEffects`（事件 → `MotionRecipe`，见 `motion.md`）；事件与白名单在 `ui/motion/events/`，效果在 `ui/motion/effects/`；效果库：`fade` / `slideFade` / `scaleFade` / `sizeFade` / `split` / `shatter` / `dissolve` / `shake` / `fill` / `runner` / `blocks` / `press` / `squish` / `sink` / `lift` / `tilt` / `hover` / `starfield` / `rain` / `bubbles` / `pop` / `none`                                                                                                                                                                                                                                                                                                                                                                                                                                                      | 能（事件白名单内选效果、调参数；不能注入新效果）                                                      |
| 减少动画                                  | `MotionScope` + `ThemeController.reduceMotionOverride` / 系统 `disableAnimations`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    | 用户在设置 → UI 动画手动设置；主题不能绕过                                                            |
| 背景星点动效                              | `backgroundAmbient` 事件配方（`starfield` / `rain` / `bubbles` / `none`）+ `ThemeTokens.backgroundMotion` + `PixelStarfield`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         | 能（效果开关走 `motionEffects`；数量 / 闪烁 / 漂移 / 颜色走 `backgroundMotion`）                      |
| 图标                                      | `ThemeTokens.icons` / `PixelIcon` / `icons` 映射                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     | 能（Material / 位图 / 安全 SVG）                                                                      |
| 图标着色                                  | `colors.icon`（缺省由 `label` 派生）/ `ThemePalette.icon`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            | 能；用户还可单独覆盖                                                                                  |
| 系统栏 / 键盘 / 通知                      | `material_theme.dart` / `TaskNotifier`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               | 随主题自动；通知图标 artwork 固定                                                                     |
| 首页磁贴形状 / 圆角 / 切角                | `ThemeTokens.homeShapes`（`ThemePalette.homeShapes` 可用集合 `rounded/cut/pill/circle`）+ `radii.homeTile` + `metrics.homeTileCut`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   | 能（主题决定可用形状，用户从中选择；排列 / 尺寸是用户布局）                                           |
| 布局、位置、层级                          | 组件结构                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             | **禁止**由主题改变                                                                                    |

新增一类「上表未出现」的视觉属性时，先扩展本表并决定它属于 token 还是不可主题化，
再写代码。文字级别的具体选取规则见 [`typography.md`](typography.md)。

## 3. 新增 token 的完整流程

以新增 `colors.disabled` 为例：

```text
1. lib/ui/theme/app_theme.dart
   - AppColors 增加字段与文档
2. lib/ui/theme/themes/palette_theme.dart
   - ThemePalette 增加可选字段（带默认值）
   - toJson 写出；fromJson 读取，缺失时用默认值
   - buildTokens 映射到 AppColors
3. lib/ui/theme/themes/{light,dark,pixel_dark,pixel_light}/theme.dart
   - 给出每套内置主题的值
4. lib/ui/theme/app_theme.dart 的兜底主题
   - 补同样的值（脱离 App 渲染组件时使用）
5. 组件改成读新 token；删除原有字面量 / 临时透明度
6. test/widgets/design_system_test.dart 如能加静态扫描就加
7. test/widgets/material_theme_test.dart 或主题单测加断言
8. docs/theming.md 的色板字段表、docs/theme-rules.md 第 2 节同步
```

**兼容性要求**：`.tooltheme` 的 `version` 仍为 1，新字段可缺省；旧包导入后使用默认值。
只有字段语义变化或必填化时才升版本，并在 `docs/theme-format.md` 写清迁移。

## 4. 组件写法

### 错误

```dart
Container(
  padding: const EdgeInsets.all(14),
  decoration: BoxDecoration(
    color: const Color(0xFF20202E),
    borderRadius: BorderRadius.circular(8),
    boxShadow: const [BoxShadow(color: Color(0x33000000), offset: Offset(0, 4))],
  ),
  child: Text('标题', style: const TextStyle(fontSize: 15)),
)
```

### 正确

```dart
final t = context.tokens;
Container(
  padding: t.metrics.panelPadding,
  decoration: BoxDecoration(
    color: t.colors.panel,
    borderRadius: t.metrics.panelRadius,
    boxShadow: [
      if (!t.metrics.flat && t.metrics.shadow > 0)
        BoxShadow(
          color: t.colors.shade,
          offset: Offset(t.metrics.shadow, t.metrics.shadow),
        ),
    ],
  ),
  child: Text('标题', style: t.type.heading),
)
```

### 状态色

```dart
// 强调色底上的前景：用 onAccent，保证黄 / 蓝强调色都可读
color: t.colors.onAccent,

// 按下：用 accentDark；禁用：组件层统一用 disabled / disabledOpacity
background: pressed ? t.colors.accentDark : t.colors.accent,
color: disabled ? t.colors.disabled : t.colors.text,

// 图标：用 token，不写 Icons.x
PixelIcon(t.icons.check, size: t.metrics.iconSmall, color: t.colors.onAccent),
```

## 5. 明确不可主题化（当前边界）

以下能力当前**不能**由主题包改变，新增代码不要假装它能：

| 能力                                          | 当前状态                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| --------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 启动画面 / App 图标                           | 跟系统日夜，不跟应用内主题                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| 通知 icon artwork                             | 固定单色 drawable；颜色跟随主题                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| SVG 格式                                      | 仅静态子集；不支持滤镜 / 文字 / 动画 / 外部引用；图标 ≤256 KB，背景 / 预览 ≤1 MB                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| 字体行高 / 字重 / 字距                        | 由 `AppType` 统一推导（底部标签栏的选中 / 未选中字号字重同样在 `buildTokens` 派生、随 `fontScale` / `dense` 整体缩放），不能按文本角色单独覆盖                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| 同名字体族                                    | 两个主题使用同一 `family` 时只加载第一份；主题应使用唯一名称                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| 主题资源持久化                                | Web 使用虚拟文件层（OPFS / IndexedDB / 会话内存）持久化主题资源；存储不可用时降级为只在当前会话有效                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| 取色器 HSV 渐变色                             | 内容色，不是界面样式；`PixelColorPicker` 固定绘制，不随主题改                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| 播放器专属布局尺寸与固定色                    | 推荐流底部圆角（`feedCornerRadius`，默认 16dp）、紧凑底栏高度（`compactBarHeight`，默认 44dp）、字幕三档字号（14 / 18 / 22sp）与底边距（`subtitleBottomInset` / `subtitleControlsInset`）、更多工具面板分类网格高度上限 / 二级详情上限与矮屏阈值（`moreSheetCollapsedFactor` / `moreSheetExpandedFactor` / `moreSheetCompactHeight` / `moreSheetCompactCollapsedFactor` / `moreSheetCompactExpandedFactor`）、进度条章节刻度颜色 / 宽度 / 高度（`seekChapter*`）、进度条标记宽度 / 高度、字幕五色与描边 / 阴影颜色（`subtitleWhite/Yellow/Cyan/Green/Pink/Outline/Shadow`）、氛围模式模糊半径 / 透明度 / 圆角与边距等固定在 `AppPlayerTokens`，不通过主题包覆盖；布局结构由播放器组件固定 |
| 视频播放器专属矢量字形（全屏旋转 / 两级清屏） | 轮廓形状固定在 `VideoGlyphIcon`（完整级空心四角内带顶部 / 底部居中短横线，精简级纯空心四角），颜色 / 尺寸 / 阴影读取 `ThemeTokens.player`，不映射主题包 `icons` / SVG 资源；退出全屏沿用主题 `fullscreenExit`                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| 元素级 CSS / 样式注入                         | 永久禁止                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| 布局结构                                      | 永久禁止由主题改变                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| 首页磁贴排列 / 尺寸与编辑入口                 | 用户在本机首页编辑态调整，顺序 / 尺寸 / 编辑入口保存到 `<support>/home-layout.json`；主题只提供可用形状集合与样式 token                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| 解析中卡片循环动画                            | 解析中轮廓卡由特殊位置动画「解析中卡片」的循环成品驱动（内置呼吸含边框流光 / 边框流光 / 流光扫过 / 扫描线，可自建拼装）；循环效果不进入 26 个事件配方，遵循全局减少动画                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| 效果库之外的新动画类型                        | 只能在 `lib/ui/motion/effects/` 发版实现并登记效果词表，再加入事件白名单；主题只能选用与调参                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| 语义事件关闭动画 / 白名单外效果               | 页面 / 弹窗 / 浮层 / 动作表 / 列表增删 / 内容替换 / 提交结果 / 进度 / 按压 / 拖拽写 `none` 被拒；写事件白名单外效果被拒并回落默认                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| 框架内建交互物理                              | 滚动物理、拖拽手势位移保持 Flutter 结构；视觉抬起 / 进度填充等自定义部分走事件配方与白名单                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |

这张表是「待办清单」也是「安全边界」。要把某项从「不可」变成「可」，先改 token 模型与
文档，再改实现；不要绕过 token 直接读取主题包的原始 JSON。

## 6. 自检命令

```bash
cd apps/flutter

dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test test/widgets/design_system_test.dart
flutter test test/widgets/material_theme_test.dart
flutter test
flutter build web
```

人工补充检查（静态扫描覆盖不到）：

- [ ] 新样式在浅色 / 深色 / 像素（深）下都看过
- [ ] 按下、禁用、选中、错误状态都有对应的 token 语义
- [ ] 系统栏图标、键盘、通知颜色没有「穿帮」
- [ ] 新 token 能被 `.tooltheme` 覆盖，或已列入第 5 节
- [ ] 图标走 `t.icons` / `PixelIcon`，没有新增 `Icons.x`
- [ ] 新资源（字体 / 背景 / 预览 / 图标，含 SVG）有导入、导出、重启恢复路径
- [ ] 文字使用五级之一；没有 `copyWith(fontSize:)`、`TextStyle(...)` 或临时字重
- [ ] 用户主题色只覆盖强调色 / 字体色体系；整体色的 label / muted / disabled 必须派生；分级颜色与图标色独立；导出主题包仍保持作者原色
- [ ] 新增强调色位置时，用组件语义变体表达；没有在页面里直接写 `colors.accent`，也没有维护“页面位置 → 颜色”的表
- [ ] 取色这类小面板用 `showPixelPopover` 贴在触发控件旁，不写居中对话框、不遮挡当前页
- [ ] 背景动效只读 `t.backgroundMotion`；关闭系统动画时保持静态
- [ ] 动效时长 / 曲线来自 `t.motion`，页面过渡用 `pixelRoute`；删除项用 `PixelMotionExit`，
      不自己写 `AnimatedContainer` 以外的过渡代码；减少动画经 `MotionScope` 自动归零
- [ ] 文档的 token 表与实际字段一致

## 7. 相关文档

- [`theming.md`](theming.md)：令牌定义、组件清单、插槽、系统层映射
- [`theme-pack.md`](theme-pack.md) / [`theme-format.md`](theme-format.md)：主题包管理、主题色预设、`.tooltheme` 格式与检查清单
- [`motion.md`](motion.md)：动画分层、事件与效果词表、配方格式、减少动画与预览
- [`architecture.md`](architecture.md)：分层与依赖方向
- [`decisions.md`](decisions.md)：ADR-0007 / ADR-0009 的取舍
