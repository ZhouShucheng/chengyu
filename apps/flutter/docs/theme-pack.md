# 主题包与主题管理

返回 [`theming.md`](theming.md)（核心分层、令牌、组件与插槽）。这里包含内置主题与切换、主题色预设、色板与图标、`.tooltheme` 导入导出与新增主题检查清单；zip / `theme.json` 字段与 AI 提示词见 [`theme-format.md`](theme-format.md)。

## 当前主题与 `.tooltheme`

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

- **页面**：`page` / `pageDot` / `panel` / `panelDot` / `sunk` / `sunkDot` / `field` / `fieldDot`
- **线性**：`frame` / `shade` / `focus`
- **强调**：`accent` / `accentDark` / `success` / `danger`
- **文本**：`text` / `muted` / `label` / `icon`（`icon` 可选，缺失时由 `label` 派生）
- **额外颜色**：`disabled` / `overlay` / `selection` / `scrollbar` / `divider`（可选，缺失时推导）；视频播放器可用 `playerBackground` / `playerTopScrim` / `playerBottomScrim` / `playerSurface` /
  `playerSurfaceAlt` / `playerSheet` / `playerForeground` / `playerMuted` / `playerTrack` / `playerBuffered` / `playerPlayed` / `playerThumb` / `playerSeekRange` / `playerSeekBookmark` / `playerAmbientScrim` / `playerHud` / `playerHudForeground`
  / `playerError` 覆盖默认深色浮层，缺省回退内置深色值，`playerPlayed` / `playerThumb` / `playerForeground` 缺省纯白、`playerTrack` 缺省半透明白、`playerBuffered` 缺省更明显的半透明白、`playerSeekRange` 缺省中灰、`playerSeekBookmark` 缺省 `#FFD54F`、`playerAmbientScrim` 缺省 `#8A000000`；播放器浮层的系统无衬线字体、字号、阴影、字幕三档字号（`AppPlayerType.subtitleSmall/Medium/Large`）、字幕底边距（`subtitleBottomInset` / `subtitleControlsInset`）、进度条 / 预览 / 标记尺寸、章节刻度颜色与尺寸（`seekChapter*`）、更多工具面板占屏比与矮屏阈值（`moreSheet*`）、字幕可选五色与描边 / 阴影颜色、氛围模糊与圆角尺寸固定在 `AppPlayerTokens.type` 等内置令牌（不随主题包覆盖）；音乐播放器可用 `musicBackground` / `musicBackgroundTop` / `musicBackgroundMiddle` / `musicBackgroundBottom` / `musicGlow` / `musicCard` /
  `musicSurface` / `musicSurfaceAlt` / `musicSheet` / `musicOutline` / `musicForeground` / `musicMuted` / `musicTrack` / `musicPlayed` / `musicAccentSoft` / `musicThumb` /
  `musicPlayForeground` / `musicPlayGlow` / `musicDisc` / `musicDiscGroove` / `musicDiscRim` / `musicArm` / `musicArmWeight` / `musicNoticeBackground` / `musicNoticeForeground` /
  `musicError` / `musicShadow` 覆盖，缺省按主题日间 / 夜间色板派生（`musicPlayForeground` 随 `musicPlayed` 亮度推导黑 / 白）；仿汽水播放器可用 `sodaBackground` / `sodaBackgroundTop` / `sodaBackgroundMiddle` /
  `sodaBackgroundBottom` / `sodaGlow` / `sodaSurface` / `sodaSurfaceAlt` / `sodaSheet` / `sodaOutline` / `sodaForeground` / `sodaMuted` / `sodaTrack` / `sodaPlayed` / `sodaProgressTrack` / `sodaProgressPlayed` / `sodaProgressThumb` / `sodaProgressThumbGlow` /
  `sodaAccentSoft` / `sodaThumb` / `sodaPlayForeground` / `sodaPlayGlow` / `sodaNoticeBackground` / `sodaNoticeForeground` / `sodaError` / `sodaShadow` / `sodaLyricCurrent` /
  `sodaLyricNext` / `sodaTabEqualizer` / `sodaTabEqualizerScrim` 覆盖（均衡器颜色缺省白色、遮罩缺省 35% 黑，不随日 / 夜变暗），缺省按主题日间 / 夜间色板独立派生（`sodaProgressTrack` 缺省为前景色 28% 透明，`sodaProgressPlayed` / `sodaProgressThumb` 缺省跟随前景色）；歌词字号 / 行高 / 字距 / 字重可用 `metrics` 的 `sodaLyricCurrentSize` / `sodaLyricNextSize` / `sodaLyricLineHeight` / `sodaLyricLetterSpacing` /
  `sodaLyricCurrentWeight` / `sodaLyricNextWeight` 覆盖；底部仿汽水播放圆键尺寸可用 `sodaTabPlaySize` / `sodaTabPlayStroke` / `sodaTabPlayIconSize` 覆盖；进度条触控区高度与操作行图标 / 触控区 / 间距可用 `sodaProgressTouchHeight` / `sodaActionIconSize` / `sodaActionButtonSize` / `sodaActionGap` 覆盖；底部「音乐」缩略图推荐流均衡器可用 `sodaTabEqualizerBarWidth` / `sodaTabEqualizerGap` / `sodaTabEqualizerMinHeight` / `sodaTabEqualizerMaxHeight` / `sodaTabEqualizerPeriod` 覆盖尺寸与周期；操作行内置实心圆角矢量图标的名字为 `soda_favorite` / `soda_comment` / `soda_share` / `soda_more`（更多三点在图标框内居中，图标框右边缘与封面右边框对齐），音乐页顶栏搜索内置矢量图标名为 `music_search`（大圆圈 + 短斜柄），均可用 `icons` 名称映射（如 `favorite_rounded` / `comment_rounded` / `forward_rounded` / `more_vert` / `search`）或 `icons/<name>.svg` / 位图覆盖，主题显式覆盖后不再使用内置矢量。仿汽水音乐模式下当前曲目封面取色生效时，仅统一音乐页「推荐」tab 内容与全屏仿汽水播放页局部使用 `coverTintedPalette` 从封面面积平均氛围色重算的配色（保留原主题字体 / 尺寸 / 圆角 / 动效 / 图标，`music*` /
  `soda*` 等额外颜色覆盖暂不生效）：氛围色限制饱和度并压到中等偏深亮度，局部主题统一为夜间语义的浅色文字 / 图标与深色半透明表面，日间 / 夜间主题下播放器都接近汽水式封面氛围底；其它 tab / 二级页 / 全局弹窗仍使用用户主题及日 / 夜配色。播放器整屏渐变由封面明暗方向（暗→亮）决定起止位置，只在氛围底上做小幅明度变化，不保留固定角光晕；
  无封面 / 取色失败或切回经典模式恢复主题原配色
- **密度**：`family` / `cell` / `border` / `shadow` / `dense` / `fontScale` / `radius` / `flat`
- **分类圆角**：`radii`：`panel` / `button` / `field` / `dialog` / `thumb` / `chip` / `segment` / `badge` / `homeTile`
- **尺寸覆盖**：`metrics`：标量字段用数字，`pagePadding` / `wellPadding` 用四元数组；`homeHeaderHeight` / `menuWidth` / `homeGridGap` / `homeTileCut` / `drawerWidth` 等可覆盖
- **首页形状**：`homeShapes`：可用磁贴形状数组，取值 `rounded` / `cut` / `pill` / `circle`；缺省为全部四种，非法值拒包
- **动效**：`motion`：`fast` / `base` / `slow` / `toast` + 曲线名
- **动画方案**：主题 `motionProfile` 保留高级写法 `{ programs, bindings }`（binding 可直接引用内置动画目录成品 id，如 `builtin.tap.snow`，或引用主题自定义 `theme.*` 程序）；程序由最多 6 个效果层（模板 + 白名单参数 + `start` / `end` 时间窗口）与档位 / 强度 / 时长 / 曲线 / 弹簧 / 步进组成；`spring` 引用 M3 Expressive 弹簧 token，绑定 = 固定触发器 + 作用域（`global` / `role` / `anchor` / `instance` / `surface`）+ 可选 `match` + 程序 id + `mode: replace | add`
- **用户侧选择**：App 内置动画目录与每个事件的语义白名单；用户在「自定义动画」与「位置与控件」中只能选所属事件白名单内的成品，预设保存 `selections` 选择表（不兼容旧 `profile` 预设）；详见 [`motion.md`](motion.md)
- **动画解析**：作用域优先级 `instance > anchor > role > surface > global`，同作用域精确 `match` 优先；主题 `add` 把本层叠在下层之上；预设激活时完整替换主题动效；全局 / 减少动画优先级最高（`MotionScope.reduceMotion` 归零），缺失绑定回落内置默认
- **旧格式**：`motionEffects` / `motionClips` / `motionAssignments` / `motionBindings` 不再解析，不兼容旧主题包 / 旧预设
- **背景动效**：`backgroundMotion`：星点数量 / 闪烁 / 速度 / 漂移 / 颜色 / 光晕（参数）；启用需在 `motionProfile` 把 `ambient` 绑定到 `starfield` / `rain` / `bubbles` 程序
- **图标**：`icons`：默认图标名 → `themeIconCatalog` 中的 Material 图标名
- **元数据**：`author` / `license` / `source`
- **继承**：`extends`：基础主题 id；缺失字段全部继承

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

## 新增主题时的检查清单

1. 新建 `ThemePalette` 常量（或写 `theme.json`），至少填 18 个基础颜色并标注
   `mode`（日间 / 夜间）；只想改几项时用 `extends` 继承内置主题
2. 按需覆盖 `metrics` / `radii` / `motion` / `motionProfile` / `icons`；需要资源时在 zip 里放
   `font` / `background` / `preview` / `icons/`
3. 切到该主题，检查四个 tab、页面过渡、对话框、底部动作表、空状态、图标与通知颜色；
   到设置 → UI 动画 →「动画预览」试播当前主题与动画目录成品，并确认「减少动画」生效
4. 资源主题检查：字体是否生效、背景图是否铺满、预览图是否出现在切换弹窗、
   图标（位图 / SVG）是否按预期着色
5. 运行 `flutter test test/widgets/design_system_test.dart`，确认没有写死样式或图标
6. 真机检查浅色主题下的对比度、禁用态、系统栏与键盘
7. 补 golden 只在视觉结构变化时做；单纯换色不复制整套基线
