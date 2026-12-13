# 主题系统

## 0. 代码里的主题层

```text
lib/core/theme/app_theme.dart          # AppTheme 接口、ThemeTokens、AppThemeScope
lib/core/theme/themes/palette_theme.dart # ThemePalette → ThemeTokens
lib/core/theme/themes/builtins.dart    # 2 套内置色板
lib/core/theme/themes/registry.dart    # defaultTheme / builtInThemes
lib/features/themes/theme_controller.dart # 当前主题、安装 / 导出 / 删除、持久化
```

- 页面与组件**只允许**通过 `final t = context.tokens;` 取样式，不写死颜色、字号、间距、图标尺寸
- `ThemeTokens` 分四组：`colors`（色板）、`type`（字体与字号）、`metrics`（描边 / 阴影 / 间距 / 控件尺寸）、`patterns`（底纹）
- 主题切换在根部替换 `AppThemeScope.theme`；`ThemeController` 负责当前 id 与持久化
- 右下角快捷按钮循环切换主题；设置页可选择、安装、导出、删除

## 1. 当前实现

- **2 套内置主题**：像素（深）、像素（浅）；其余色板通过 `.tooltheme` 安装
- 所有主题共享同一套排版 / 间距规则，只改色板与少量密度参数（`cell` / `border` / `shadow` / `dense`）
- 主题不能执行任意 CSS / JS / Dart；页面不解析表达式，只读 token
- 字体固定使用内置 FusionPixel；字体全局表与引用计数尚未实现

## 2. 色板字段

`ThemePalette` 是主题包与内置主题共用的唯一输入：

| 分组 | 字段                                                                                  |
| ---- | ------------------------------------------------------------------------------------- |
| 页面 | `page` / `pageDot` / `panel` / `panelDot` / `sunk` / `sunkDot` / `field` / `fieldDot` |
| 线性 | `frame` / `shade` / `focus`                                                           |
| 强调 | `accent` / `accentDark` / `success` / `danger`                                        |
| 文本 | `text` / `muted` / `label`                                                            |
| 密度 | `family` / `cell` / `border` / `shadow` / `dense`                                     |

`buildTokens` 由这些字段推导 `AppType`、`AppMetrics` 与 `AppPatterns`；新增内置主题只需增加一个 `ThemePalette` 常量。

## 3. `.tooltheme` 格式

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
- 安装时若 id 与内置主题冲突，自动改成 `<id>-custom`，避免遮蔽内置主题
- 同 id 再次安装视为覆盖
- 压缩包上限 32 MB；只解压 `theme.json`，不接受路径穿越
- 也可以直接粘贴上面的 JSON 安装

## 4. 安装 / 导出 / 删除

- 安装：设置页「安装」选择 `.tooltheme`，或「新建」粘贴 JSON
- 导出：把当前主题写回 `theme.json` 并 zip，保存到系统「下载」，同时复制 JSON 失败时保留提示
- 删除：只允许删除自定义主题；删除当前主题会回到像素（深）
- 状态写在 `<support>/themes.json`：`{ version, current, custom: [palette…] }`

## 5. 旧 CSS 主题包迁移

旧 `.tooltheme` 的 `style` 是 CSS 文本，Flutter 无法等价执行。当前策略：

1. 读取 `tokens` / 色板，能映射的颜色尽量映射
2. CSS `style` 段丢弃，导入结果明确提示「样式已丢弃」
3. 内置主题由代码提供新版色板，不依赖旧包

## 6. 未做

- 字体全局表与引用计数（主题包携带字体）
- 预览图、AI 提示词、主题编辑器
- 主题包的授权信息与来源记录
