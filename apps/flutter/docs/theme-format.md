# 主题包格式与 AI 提示词

返回 [`theme-pack.md`](theme-pack.md)（主题管理、预设与检查清单）与 [`theming.md`](theming.md)（核心分层与令牌）。这里定义 `.tooltheme` zip / `theme.json` 格式与主题 AI 提示词。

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
  "motionProfile": {
    "programs": [
      {
        "id": "theme.route.enter",
        "name": "页面进入",
        "tier": "strong",
        "spring": "standardDefaultSpatial",
        "layers": [
          { "effect": "slideFade", "params": { "dx": 0.1, "dy": 0 } }
        ]
      },
      {
        "id": "theme.ambient",
        "name": "星点",
        "layers": [
          { "effect": "starfield" }
        ]
      }
    ],
    "bindings": [
      {
        "trigger": "route.enter",
        "scope": "global",
        "program": "theme.route.enter"
      },
      {
        "trigger": "ambient",
        "scope": "global",
        "program": "theme.ambient"
      }
    ]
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
- `motionProfile` 可选段：`{ programs: [...], bindings: [...] }`，为主题提供动画程序库与绑定补丁（主题作者高级写法）；
  `extends` 时在基础主题 `motionProfile` 上合并同名程序 / 同 key 绑定。binding 的 `program` 可以直接引用
  App 内置动画目录成品 id（如 `builtin.tap.fireworks`、`builtin.tap.snow`、`builtin.sheet.slide`），
  也可以引用主题在 `programs` 中定义的 `theme.*` 程序。App 内用户预设不写程序，只能从每个事件的
  目录白名单选择成品；白名单不约束主题高级绑定。触发器固定 21 个（全局条目 28 个，含 5 种浮层类型；
  key 如 `route.enter` / `surface.open` + `match: {surface: dialog}` / `tap` / `press` / `progress.change` /
  `loading.loop` / `ambient` 等），作用域为 `global` / `role:...` / `anchor:...` / `instance:...` /
  `surface:...`，绑定模式 `replace`（默认）或 `add`（下层在前叠层）。程序最多 6 个效果层，每层支持
  效果模板、白名单参数、归一化 `start` / `end` 时间窗口；程序支持 `tier`、`strength`、`duration`、
  `curve`、`spring`、`steps`、`menuMorph`、`visual`。`spring` 可直接引用 Material 3
  Expressive 弹簧名（`standardFastSpatial` / `standardDefaultSpatial` /
  `expressiveFastSpatial` 等，完整名单见 `motion_spring.dart`）；写了 spring 时运行时优先
  用弹簧，旧程序继续使用 duration / curve。`visual` 只接受 App 内置视觉素材清单
  `MotionVisualKind` 的受控 key（当前 `musicRecord`「唱片声波」，目录成品
  `builtin.empty.musicRecord`），仅用于 `empty.reveal` 空状态视觉成品；非法值或文件路径
  解析时忽略，不接受任意素材或路径。非法程序 / 绑定逐项忽略；详见 [`motion.md`](motion.md)
- `motionEffects` / `motionClips` / `motionAssignments` / `motionBindings` 为旧格式，不再解析，也不
  迁移旧主题包与旧预设；旧包需要改写为 `motionProfile`
- `backgroundMotion` 只提供环境背景参数（星点 / 雨滴 / 光点共用）；需要背景动效时在
  `motionProfile` 里把 `ambient` 绑定到包含 `starfield` / `rain` / `bubbles` 的程序（可直接绑定
  `builtin.ambient.starfield` / `rain` / `bubbles`，也可写主题程序），只写
  `backgroundMotion` 不会隐式启用背景动画
- `icons` 的名字来自 `themeIconCatalog`；未知名字回退默认图标。新增默认图标名：
  `home` / `notes` / `music` / `ledger` / `drag_indicator`（以及对应目录名
  `home_outlined` / `notes` / `music_note` / `receipt_long` / `edit_note` 等）；
  音乐播放器控制使用 rounded 变体名 `play_arrow_rounded` / `pause_rounded` /
  `skip_previous_rounded` / `skip_next_rounded` / `repeat_rounded` /
  `repeat_one_rounded` / `shuffle_rounded` / `queue_music_rounded`（视频播放器仍用原图标名）；
  推荐歌单 / 榜单磁贴新增 `emoji_events_outlined`（`trophy` / 榜单）与
  `local_fire_department_outlined`（`flame` / 推荐歌单）；仿汽水操作行新增
  `share_outlined`（`share` / 分享）与 `thumb_down_outlined`（`thumbDown` / 少推荐）；
  视频播放增强工具新增 `audiotrack`（音轨）、`subtitles_outlined`（字幕）、`equalizer`（均衡器）、
  `photo_filter`（画面滤镜）、`memory`（解码器）与 `picture_in_picture_alt`（画中画）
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
  触发器清单取自 `motionGlobalTriggerEntries`，每个事件附带动画目录白名单（成品名称与 id，
  binding 可直接引用）以及模板 / 驱动 / 参数 / 视觉清单（取自 `motionGlobalWhitelists` /
  `motionCatalogProgram` / `MotionEffectKind` / `motionEffectParams` / `MotionVisualKind`），
  词表调整后自动同步
- 提示词要求 AI 先给 2–4 行搭配思路，再输出一个 json 代码块；`family`、`fontScale`、
  `flat`、圆角、颜色、`motionProfile`、`backgroundMotion` 必须按风格成套选择，并带输出前
  自检（例如玻璃 / 现代风格禁止 `FusionPixel`、棋盘格、`runner` 与 `steps`）
- 纯 JSON 提示词不能生成外部字体 / 背景图 / 预览图 / 图标文件，玻璃感通过半透明
  `#AARRGGBB` 颜色、圆角和细描边模拟，不代表真实模糊；这些资源仍需 `.tooltheme` 主题包
