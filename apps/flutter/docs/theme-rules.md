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
   阴影、底纹、动效时长 / 曲线，全部读 `context.tokens`。
3. **需要新视觉值时，先扩 token，再写组件。** 顺序是：
   `ThemeTokens` → `ThemePalette`（可被 `.tooltheme` 覆盖）→ `buildTokens` →
   内置主题补值 → 组件使用 → 测试与文档。禁止「先写死，以后再说」。
4. **禁止字面量。** `Color(0x...)`、`Colors.red`、`TextStyle(...)`、`fontSize: 12`、
   `EdgeInsets.all(14)`、`Duration(milliseconds: 200)`、魔法圆角 / 阴影数字都不允许
   出现在 `features/`、`ui/primitives/`、`ui/components/`、`ui/slots/`。
   唯一例外：`Colors.transparent`。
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
9. **主题包不执行代码。** `.tooltheme` 只能提供色板与密度参数；不能注入 CSS / JS /
   Dart、不能改布局、不能加插槽。需要新能力时扩 token，不是扩执行能力。
10. **验收必须覆盖多主题。** 至少在浅色、深色、像素（深）三套主题下检查；改了视觉
    结构再补 golden，单纯换色不复制整套基线。

## 2. 决策树：这个样式该放哪

| 新增的视觉属性             | token / 机制                              | 能否被 `.tooltheme` 改                    |
| -------------------------- | ----------------------------------------- | ----------------------------------------- |
| 颜色（任何用途）           | `AppColors` + `ThemePalette` 字段         | 能（补色板字段）                          |
| 强调色上的文字 / 图标      | `colors.onAccent`（按亮度推导）           | 间接（随 `accent` 变）                    |
| 字体族 / 整体字号          | `AppType` + `family` / `fontScale`        | 字体族与整体比例能；单角色字号 / 行高不能 |
| 文本角色（标题 / 正文…）   | `AppType` 新增字段                        | 否：结构角色由代码统一                    |
| 间距 / 控件高度 / 图标尺寸 | `AppMetrics`                              | **否**：当前固定，`dense` 只缩字号        |
| 圆角 / 描边 / 硬投影       | `AppMetrics.radius` / `border` / `shadow` | 能                                        |
| 底纹（棋盘格 / 圆角扁平）  | `AppPatterns` + `flat`                    | 能                                        |
| 动效时长 / 曲线            | `AppMotion`                               | 否（当前固定在 `buildTokens`）            |
| 图标 artwork               | 当前直接 `Icons.x`                        | **否**，收敛到 `ThemeIcons` 后才能        |
| 图片 / 背景资源            | 组件内资源，不读主题包                    | **否**（主题包不带资源）                  |
| 系统栏 / 键盘 / 通知       | `material_theme.dart` / `TaskNotifier`    | 随主题自动                                |
| 布局、位置、层级           | 组件结构                                  | **禁止**由主题改变                        |

新增一类「上表未出现」的视觉属性时，先扩展本表并决定它属于 token 还是不可主题化，
再写代码。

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
只有字段语义变化或必填化时才升版本，并在 `docs/theming.md` 写清迁移。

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
    borderRadius: t.metrics.borderRadius,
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

// 按下：用 accentDark；禁用：组件层统一 opacity，不在页面各处写
background: pressed ? t.colors.accentDark : t.colors.accent,
```

## 5. 明确不可主题化（当前边界）

以下能力当前**不能**由主题包改变，新增代码不要假装它能：

| 能力                       | 当前状态                                        |
| -------------------------- | ----------------------------------------------- |
| 图标 artwork               | 代码直接 `Icons.x`；尚未收敛 `ThemeIcons`       |
| 动效节奏                   | `AppMotion` 固定；`theme.json` 没有 motion 字段 |
| 间距 / 控件尺寸逐个调整    | `AppMetrics` 固定；`dense` 只缩字号，不缩间距   |
| 每类组件单独圆角 / 颜色    | 单一 `radius` / 色板角色，未拆组件级 token      |
| 字体文件                   | 只能选字体族名；主题包不携带字体                |
| 预览图 / 作者 / 许可证     | `.tooltheme` 只读 `theme.json`                  |
| 部分 token 继承（extends） | 必须提供完整色板                                |
| 启动画面 / App 图标        | 跟系统日夜，不跟应用内主题                      |
| 通知 icon artwork          | 固定单色 drawable；颜色跟随主题                 |
| 元素级 CSS / 样式注入      | 永久禁止                                        |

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
- [ ] 文档的 token 表与实际字段一致

## 7. 相关文档

- [`theming.md`](theming.md)：令牌定义、组件清单、插槽、`.tooltheme` 格式、系统层映射
- [`architecture.md`](architecture.md)：分层与依赖方向
- [`decisions.md`](decisions.md)：ADR-0008 / ADR-0010 的取舍
