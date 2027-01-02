# ADR · 主题、设计系统、首页、动画与交互

返回 [`../decisions.md`](../decisions.md) 索引。

## ADR-0007 主题包只接受受控 token 与资源，不执行样式

**背景**：主题包不能执行任意样式；Flutter 没有 CSS，逐条属性执行等于重新造一个样式引擎。

**选择**：

- `.tooltheme` zip 读取 `theme.json`：`ThemePalette` 色板 + `metrics` / `radii` /
  `motion` / `icons`，以及受控资源（字体 / 背景 / 预览图 / 图标位图）
- 布局结构仍由组件决定；主题只改 token 与资源，不能注入代码
- 内置主题也是 `ThemePalette`，与导入包同一条路径
- 内置 id 冲突时导入为 `<id>-custom`，避免遮蔽；同 id 自定义主题再次导入为覆盖

**后果**：主题表达力比 CSS 弱，但不会破坏可读性与布局；字体、背景、预览图与图标位图作为受控资源随主题包分发。
---

## ADR-0008 账号 / 同步走条件导入的 `SyncApi`，Token 进保险库

**背景**：Flutter 需要和旧 Web 共用云端账号、书签和平台 Cookie；Web 端不能用 `dart:io`。

**选择**：

- `lib/capabilities/sync/`：`SyncApi` 接口 + `sync_io.dart`（`HttpClient` + Bearer）+ `sync_stub.dart`（不支持）
- `AccountStore` 管登录态、rev、冲突与 Cookie 同步；书签文档保持 `{ version: 1, sort, root }`
- 账号 Token、平台 Cookie、第三方密钥都进 `capabilities/vault`；普通状态写 `account.json`，不写明文密钥
- 冲突不自动合并：远端 `rev` 与本地不一致时让用户选「用本机覆盖 / 恢复云端」

**后果**：Web 端账号同步在 Phase 7 接同源 Cookie；iOS 需要 Keychain 实现后才能启用同样的流程。
---

## ADR-0009 主题按「组件化 + 令牌化 + 插槽」落地

**背景**：主题要能高度自定义，不能靠页面里写样式再逐处替换；主题包也不允许
执行任意样式。

**决定**：

- 页面只组合 `lib/ui/` 的组件，视觉结构不下沉到业务代码
- `ThemeTokens` 六组（colors / type / metrics / patterns / motion / icons）是唯一视觉来源；
  用 `design_system_test.dart` 静态扫描，禁止写死颜色、字号、间距、动效时长
- 组件在固定位置留 `AppSlot`，功能模块通过 `AppUiSlots` 追加 widget；插槽只追加
- 主题包提供 `ThemePalette` 与受控资源，不能注入代码或改布局

**理由**：换肤只替换 token 值；新增功能不改页面核心结构；主题包保持沙箱安全。

**代价**：需要先补齐组件层；新增视觉结构要先进 `ui/components`，不能就地内联。
---

## ADR-0010 主题色是运行时用户覆盖，不写入主题包

**背景**：用户希望像其他软件一样自定义强调色；主题包是纯数据、可分享，把用户颜色写回包会覆盖作者设计，也会在换设备后分不清颜色来源。

**决定**：

- `ThemeController` 按主题 id 保存 `enabled` + `color`，存在本机 `themes.json`（v4 `accents`）
- `PaletteTheme.accentOverride` 只影响 `buildTokens`，`palette` 保持作者原值；导出仍是原色
- 只覆盖强调色体系：`accent` / 派生 `accentDark` / `selection` / `onAccent`；`focus` 只在原本跟随强调色时跟随
- 取色器手写 HSV + 十六进制，不新增依赖；主题包格式不增加字段

**后果**：用户配置不随主题包分享、不跟账号同步；主题包保持 v1 兼容；切换主题时各自记住颜色。
---

## ADR-0011 字体色采用受控派生，不开放独立文字角色

**背景**：用户能自定义强调色后，也希望改字体色；但文字有 `text` / `label` / `muted` / `disabled` 多个角色，只改一个会破坏层级，全部开放又容易出现不可读的组合。

**决定**：

- 用户只选一个字体色，覆盖 `text`
- `label` / `muted` / `disabled` 按比例向页面底色靠拢派生（约 18% / 42% / 64%）
- 单色图标跟随 `text` / `muted` / `label`
- `onAccent` / `success` / `danger` / `focus` 不变
- 对比度检查覆盖 `page` / `panel` / `sunk` / `field`；低于 4.5 提示，并提供「自动调整到可读」
- 每主题独立、默认关闭、只存本机；导出主题包保持作者原色
- 状态从 v4 `accents` 迁移到 v5 `overrides.<id>.accent` / `.text`

**后果**：字体色不会破坏文字层级；用户不能单独控制 caption / label 的颜色；要做到「只改字形、不改图标」需要另拆 icon 颜色 token，暂不提供。
---

## ADR-0012 文字收成五级结构角色

**背景**：原 `AppType` 有 display / heading / body / caption / label / button / micro 七个角色，但 body / label / caption 都是 12 / 400，只靠颜色区分；设置页的字段名和字段值几乎看不出层级。

**决定**：

- 五级：`display` 28 / 700 / `text`、`heading` 16 / 700 / `text`、`label` 13 / 500 / `text`、`body` 12 / 400 / `text`、`caption` 11 / 400 / `muted`
- `button` 是 L4 变体，用 `text`；`micro` 是 L5 紧凑变体，用 `label`，都不新增级别
- 默认图标、次级控件用 `colors.label`，不再用淡灰 `colors.muted`
- 主题只能整体 `fontScale` / `dense`，不能单独改某一级的字号或字重
- 设置项复选框用 L3；内容选择与列表标题用 L4；帮助浮层保持 L5 字号，但颜色提升到 `label`
- 新增 `typography_test` 锁住字号顺序、字重与颜色角色

**后果**：L3 字重落在 L2（700）与正文（400）之间；正文、图标与 micro 保持常规对比度，高频内容不发灰；所有 golden 需要重出。
---

## ADR-0013 字体色按级覆盖，图标色独立成 token

**背景**：上一版只有一个「字体色」，靠派生 label / muted / disabled 区分层级；用户希望能给页面标题、区块标题、控件标题、正文、注释、图标和 micro 分别选色，同时保留一键调整全部文字的能力。

**决定**：

- 保留「整体」作为基准色，旧版单一 `text` 覆盖自动迁移到这里
- `overrides.<id>.roles` 按主题 id 存七个角色：`display` / `heading` / `label` / `body` / `caption` / `icon` / `micro`；未设置的角色跟随整体或主题原色
- 新增 `colors.icon` token，主题包可选 `colors.icon`，缺失时由 `label` 派生；用户还可以单独覆盖
- 总开关「字体色」关闭时分级颜色暂不生效但保留；单级只改当前角色，单级恢复回到「跟随整体」
- 选中、强调色底、危险、禁用图标仍用语义色，不参与分级
- 所有覆盖只存 `themes.json` v6，不写进 `.tooltheme`，不跟账号同步
- 不按主题 id 或字体族写任何分支；主题包仍是插头，原子组件只读 token

**后果**：主题色面板从两行变成七行分级，需要更紧凑的开关文案与锚定取色器；新增 icon token 会影响所有默认图标，需要重出 golden。
---

## ADR-0014 取色器改为锚定浮层并实时预览

**背景**：居中对话框挡住整个页面，用户调色时看不到实际效果。

**决定**：

- 新增 `showPixelPopover`：用透明遮罩的 `showGeneralDialog` 把小面板贴着触发按钮弹出，上下自动翻转并夹在屏幕安全区内；键盘弹出时避让
- 浮层宽度 / 最大高度进 `AppMetrics`，主题可覆盖
- `showPixelColorPopover` 拖动即回调预览，页面实时变色；关闭时控制器只写一次 `themes.json`
- 浮层内提供预设、对比度提示、自动调整到可读与「恢复默认 / 跟随整体」；点空白、返回键、完成都关闭
- `PixelColorPicker` 支持外部改色同步，预设与自动调整能刷新面板和十六进制输入

**后果**：不再用 `showPixelColorPicker` 居中对话框；需要 widget 测试验证浮层贴锚点、当前页仍可见、实时回传与关闭行为。
---

## ADR-0015 强调色位置用组件变体表达，不做位置表

**背景**：随着页面增加，需要一个稳定的方式管理“强调色出现在哪里”。按位置维护 JSON / 数组（例如“设置页保存按钮 = 强调色”）会把颜色和页面结构绑在一起，新增、移动或删除 UI 时都要同步改表，且主题包会知道页面结构。

**决定**：

- 强调色值仍只在 `ThemePalette` → `AppColors` 定义一次，组件读 token
- 强调色出现的位置由**组件语义变体**表达：
  - `PixelButton(primary: true)` / `PixelActionButton(primary: true)`
  - `PixelCheckbox(checked: true)` / `PixelProgressBar` / 选中导航
  - `PixelSegmented` 选中项
  - `PixelPanel(tone: ...)`
  - `PixelSectionTitle(accent: true)`
- 页面只表达“主操作 / 选中 / 进行中 / 成功 / 失败”，不直接写 `colors.accent`
- 不建“页面位置 → 颜色”的运行时表；需要全局查看时维护 `docs` 的角色清单、设计系统预览和静态检查
- 主题包只换 token 值，不决定强调色出现的位置

**后果**：新页面组合已有组件即自动获得强调色；新增位置需要加组件变体或参数，而不是改一张位置表；主题包仍是插头，原子组件仍是插座。
---

## ADR-0016 强调色用于状态边与选中态

**背景**：当前强调色主要集中在按钮、复选框、进度条和导航，任务卡、分段控件、小节标题仍以中性色为主，状态层次不够明显。

**决定**：

- `PixelPanel` 增加 `PixelPanelTone`：`neutral` / `accent` / `success` / `danger`，只改描边与括角，不改底纹、文字与布局
- 下载任务卡按状态取色：进行中 / 已暂停用强调色，已完成用成功色，失败用危险色；排队与取消保持中性
- `PixelSegmented` 选中项增加强调色内描边，文字仍用 `text`，不依赖强调色文字保证对比度
- 分段选中项的端头圆角取「外框圆角 − 边框宽度」，内角仍用 `segmentRadius`；背景与强调描边共用，避免最左 / 最右选中时缺角
- `PixelSectionTitle` 增加 `accent` 开关，只给每页主面板使用（设置「外观」、主题设置「主题色」、解析设置「解析」），其他小节保持中性
- 显式选择主题时，「自定义主题」下拉框用强调色描边与箭头；默认模式分段不再高亮，避免两个状态同时强调
- 浅色 / 深色主题是 `flat`，面板状态色通过描边生效；像素主题同时把括角染成状态色

**后果**：任务状态、当前选项和主面板更容易扫读；强调色仍然只用于状态 / 操作，不扩散到正文与所有边框。
---

## ADR-0017 设置页图标强调色跟随当前触控行

**背景**：设置页固定强调「外观」图标时，其他入口没有状态反馈；页面变长后，用户也很难看出当前操作的是哪一块。按位置维护强调色表又会把颜色和页面结构绑在一起。

**决定**：

- 设置页维护一个当前高亮的小节索引，默认是第 1 行「账号」。
- 每次切回设置 tab 时重置到第 1 行；进入子页再返回不强制重置。
- 每个小节外包一层 `Listener`，在 `onPointerDown` 时把高亮索引切到该小节；不改文字、底纹与布局。
- `PixelNavRow` 增加 `accent`，`PixelSectionTitle` 复用现有 `accent`，`AppearancePanel` 增加 `accent` 参数。
- 同一时间只强调一个小节图标；主题设置页、解析子页等独立页面仍按各自的主面板规则静态强调。
- 页面仍然不写 `colors.accent`，只传语义布尔值。

**后果**：设置页默认强调「账号」，触控哪一小节就强调哪一小节的图标，切回设置 tab 时回到「账号」。
---

## ADR-0018 UI 动画走可插拔配方，主题不能注入动画代码

**背景**：希望 UI 动画也像颜色 / 尺寸 / 图标一样由主题包高度自定义，做到「换包即换动画」（例如一套主题删除时撕开、另一套粉碎）；但主题包不能执行任意代码，Flutter 也不允许运行时注入 UI 代码。

**决定**：

- 动画分三层：逻辑层只发事件 / 调用统一组件；`lib/ui/motion/` 是唯一持有动画的地方；主题包通过 `motionEffects` 把事件映射到配方
- 固定 14 个事件词表（`MotionEvent`，App 定义，主题只能映射已有事件）；已接入 `pageEnter` / `pageExit` / `dialogOpen` / `dialogClose` / `popoverOpen` / `popoverClose` / `itemRemoved`
- 全局一套效果词表（`fade` / `slideFade` / `scaleFade` / `sizeFade` / `none`），每个效果声明三档预设（soft / default / strong）、可覆盖参数白名单与降级目标；`steps` 把进度量化到 N 帧
- 语义事件（列表增删、页面、弹窗 / 浮层、内容替换、提交结果）写 `none` 直接拒绝；只有 `toastShow` / `tabSwitch` / `themeSwitch` 允许关掉
- 手势跟随型与数据驱动型动画是固定实现，只暴露参数，不进入配方词表；新增效果类型必须发版
- `motionEffects` 放进 `ThemePalette` 成为 `AppMotion.recipes`；`theme.json` 版本号不升，缺段即默认，`extends` 按事件整条替换
- `MotionScope` 统一「减少动画」（用户设置优先于系统 `disableAnimations`）与预览倍速；为 true 时全部配方时长归零
- 设置 → UI 动画（在「外观」标题上方）提供「减少动画」与「动画预览」入口；预览页可试播 14 个事件、慢速 0.5×，并显示解析后的效果 / 预设 / 时长 / 帧数
- 当时内置像素深 / 浅主题在 `pageEnter` / `itemRemoved` / `toastShow` 上使用 8 帧步进；该内置覆盖已在 ADR-0023 移除
- Golden 统一包在 `MotionScope(reduceMotion: true)` 下只拍静态帧，动画正确性由配方单测、运行时单测与预览页人工检查覆盖

**后果**：主题包能换动画效果与节奏，但不能注入新效果或关掉语义反馈；想支持「撕开」「粉碎」这类全新效果，需要先发版在效果库实现一次，再让主题按事件选用。
---

## ADR-0019 动画第二批次：全事件接入与新效果库

**背景**：ADR-0018 的首批只接入了页面 / 弹窗 / 浮层 / 书签主列表删除，其余事件只能预览；同时需要验证「主题自定义完全不同的删除动画」（如撕开、粉碎）能否落地。

**决定**：

- 事件词表扩到 16 个并全部接入：新增 `sheetOpen` / `sheetClose`（动作表，默认 `dy = 1` 从底部滑入）；接入 `tabSwitch`（AppShell）、`themeSwitch`（AppShell 检测主题 id 变化）、`toastShow`（Overlay 轻提示，替换 Material SnackBar）、
  `itemAdded` / `itemRemoved`（书签主列表 / 搜索 / 回收站、解析历史、下载历史）、`contentSwap`（书签视图切换、解析历史与下载任务空状态）、`submitSuccess` / `submitFail`（JSON 结果卡片与账号表单错误）
- 效果库新增 `split`（撕开：沿过中心直线裁剪成两半并分开旋转）、`shatter`（粉碎：`RepaintBoundary.toImage` 抓图后按网格切片飞散，抓图失败退回淡出）、`dissolve`（溶解：按固定格子噪声逐格消失）、`shake`（横向衰减抖动）；`submitFail` 默认效果改为 `shake`
- 每个新效果声明三档预设、参数白名单与越界夹取；`shatter` 降级到 `dissolve`，再降级到 `sizeFade`
- 删除类操作统一为「数据立即删除 + 删除前快照播完退场」；新增 `MotionReplay` 承接原地重播型事件（Tab / 主题切换、内容替换、提交反馈、列表加入）
- 轻提示不再使用 `SnackBar`，改为 Overlay + 配方；停留时长仍读 `motion.toast`
- 预览页自动列出 16 个事件与全部效果，不再标记未接入

**后果**：主题包现在可以对 16 个事件选择 9 种效果并调参（包括撕开、粉碎、溶解、抖动）；新增效果类型仍需发版；`shatter` 有抓图开销，低端机手动设置里可开启「减少动画」或由主题改用 `dissolve` / `split`。
---

## ADR-0020 统一动效目录、事件驱动类型与效果白名单

**背景**：之前只把过渡 / 删除等事件纳入配方，按钮按压、进度条、背景星点、拖拽抬起仍是组件里的固定动画；事件与效果模型也放在 `ui/theme/`。这样后续想给进度条加「小人跑 / 小猫跑」等效果、或把新事件做成可配置动画，都要跨目录修改且缺少兼容性约束。

**决定**：

- 所有 App 自定义 UI 动画代码迁入 `lib/ui/motion/`：`events/`（事件词表、驱动类型、白名单）、`effects/`（效果词表、预设、参数、渲染、星点）、`recipe/`（配方解析与白名单校验）、`runtime/`（范围、转场、进度、按压、自动退场、拖拽抬起）；`theme/` 只保留令牌与原始配置数据
- `MotionEvent` 增加 `MotionDriver`（enter / exit / replay / state / progress / ambient / gesture）和 `allowedEffects` 白名单；主题写白名单外效果会拒绝并回落到事件默认效果
- 事件扩到 20 个并全部接入：新增 `progressUpdate`（进度条，白名单 `fill`）、`buttonPress`（按钮按压，白名单 `press`）、`backgroundAmbient`（背景星点，白名单 `starfield` / `none`）、`reorderLift`（拖拽抬起，白名单 `lift`）；
  对应效果加入效果库并有预设与参数夹取
- 进度条改用 `MotionProgress` 驱动、按钮改用 `MotionPress`、轻提示改用 `MotionAutoDismiss`、书签拖拽改用 `buildMotionReorderLift`；减少动画统一走 `MotionScope`
- 旧 `backgroundMotion` 继续兼容：未写 `backgroundAmbient` 时自动视为 `starfield`；显式写 `none` 可关闭；星点参数仍读 `backgroundMotion`
- 动画预览页两个选项都列出全部 20 个事件：当前主题每个事件显示唯一生效配方；动画库按事件白名单展开可选效果并试播，按驱动类型显示对应示例
- 主题包格式向后兼容：`motionEffects` 仍是事件 → 单条配方，旧包缺新事件用默认值；主题不能注入代码，新增效果类型仍需发版

**后果**：App 内自定义动画都可通过事件白名单与效果库统一管理和主题化；进度条等数据驱动 / 手势动效也能按事件选择兼容效果，不兼容搭配（如进度条写撕开）会被白名单拒绝；以后新增动画只需在 `ui/motion/effects/` 实现并加入相关事件白名单。
---

## ADR-0021 动画配方字段 preset 更名为 tier，预览页顶部固定

**背景**：动画预览里用「预设」称呼 `柔和 / 标准 / 强硬` 不准确，主题包 JSON 字段也叫 `preset`；同时预览页整个页面一起滚动，调参时示例卡片与慢速开关容易被滑出屏幕。

**决定**：

- 主题包 `motionEffects` 条目的字段 `preset` 更名为 `tier`（档位），内部 `MotionPreset` 更名为 `MotionTier`、`MotionRecipe.tier`；旧主题包的 `preset` 仍兼容导入，导入时迁移为 `tier`，重新导出只写 `tier`
- 动画预览页顶部（标题、两个选项、示例、摘要、慢速 0.5×）固定，不再随事件列表滚动；只滚动事件列表
- 删除动画库标题副标题的引导提示；摘要未选事件时不显示空提示
- 事件行去掉左侧播放图标；动画库行右侧箭头收起向右、展开向下
- 展开面板改为「档位」（三项一行）在上、「动画效果」（两列）在下

**后果**：界面与主题包字段都用「档位 / tier」；旧主题包无需手动修改即可导入，新导出的包统一使用 `tier`。
---

## ADR-0022 淡入效果区分、白名单收紧与事件 / 效果扩展

**背景**：`fade` / `slideFade` / `scaleFade` 标准档参数过小（位移 2%、缩放 98%），预览里几乎一样；`split` / `shatter` 的进度方向与退出流程不一致，会在关闭 / 删除时反向拼回；`shake` 被放进所有过渡事件白名单但本身不改变可见性；进度条、按钮按压、拖拽抬起、背景动效各自只有一个效果可选；
选项切换、图片出现、拖拽落下还没有独立事件。

**决定**：

- `slideFade` 档位改为 dy 0.04 / 0.10 / 0.22，`scaleFade` 改为 0.96 / 0.90 / 0.80；预览通用示例卡片加高到 `buttonHeight * 2`
- 效果统一方向约定：0 = 消失 / 初始，1 = 完整 / 静止；重写 `split` / `shatter` 让退出真正撕开 / 粉碎，`shatter` 不再在末帧闪回
- 效果增加 `motionEffectDrivers` 能力声明；白名单收紧：进入事件只允许核心 5 种（fade / slideFade / scaleFade / sizeFade / dissolve），退出事件额外允许 `split` / `shatter`，`shake` 只允许 `submitFail`，`none` 只允许装饰事件与背景动效
- 事件扩到 23 个：新增 `selectionToggle`（复选框 / 分段 / 颜色选项，白名单 pop / fade / scaleFade）、`imageReveal`（图片首帧出现，白名单 fade / scaleFade / dissolve）、`reorderSettle`（书签拖拽落位，白名单 pop / fade /
  scaleFade）
- 新增 9 个效果：`runner`（像素小人跑）、`blocks`（分段填充）、`squish`（压扁）、`sink`（下沉）、`tilt`（倾斜抬起）、`hover`（上浮抬起）、`rain`（雨滴）、`bubbles`（光点）、`pop`（回弹）；环境背景层用 `PixelAmbientBackdrop` 按 `backgroundAmbient`
  配方在星点 / 雨滴 / 光点间切换，参数复用 `backgroundMotion`

**后果**：三种淡入实际与预览都明显不同；白名单只保留能正确表现的搭配，并扩展了稀疏事件的可选效果；新增动画事件接入时仍按驱动能力 + 白名单组织。
---

## ADR-0023 像素主题改回平滑动画，预览页收紧布局

**背景**：内置像素深 / 浅主题给 `pageEnter` / `itemRemoved` / `toastShow` 写了 `steps: 8`，在动画预览里点击默认的 `pageEnter` 或其他被覆盖事件时，以及进入页面时，动画被量化成 8 帧，看起来像卡顿；预览页还有一句“点击事件，按当前主题播放一次。”提示，
通用示例卡片因固定高度与内部列撑满导致下方留白远大于上方；慢速复选框固定在顶部却没有下边距，列表滚动上去时内容贴着它被裁切。

**决定**：

- 移除像素深 / 浅主题的 `motionEffects` 8 帧覆盖，四个内置主题统一使用平滑缓动；`steps` 能力保留给主题包显式配置
- 删除动画预览页“点击事件，按当前主题播放一次。”提示（减少动画提示保留）
- 通用示例卡片去掉固定高度与 `Align` 包裹，由面板内边距紧贴内容，上下留白一致
- 慢速复选框下方增加 `metrics.md` 间距，列表滚动视口与固定顶部拉开距离

**后果**：像素主题换肤不再附带卡顿动画；预览页示例卡片更紧凑、列表滚动时不会紧贴复选框被裁切；自定义主题包仍可用 `steps` 获得步进效果。
---

## ADR-0024 一个主题对应一个 .tooltheme 文件

**背景**：此前自定义主题的色板全部内嵌在 `<support>/themes.json` 的 `custom` 数组里，资源散落在 `<support>/themes/<id>/` 目录；内置主题只有 Dart 常量，没有可直接导入的独立主题文件。虽然界面导入 `.tooltheme` 后能使用，但存储与分发都不是「一个主题一个文件」。

**决定**：

- 自定义主题改为 `<support>/themes/<id>.tooltheme`，每个文件是完整 zip（`theme.json` + 字体 / 背景 / 预览 / 图标资源）；导入 `.tooltheme` 或 JSON 都写成单个主题文件
- 启动时扫描 `themes/*.tooltheme` 恢复自定义主题；`themes.json` 升到 v8，只保存 mode / selected / quickButton / reduceMotion / overrides，不再内嵌 `custom`
- 旧版 v7 的 `custom` 条目启动时自动迁移为独立 `.tooltheme` 文件，并清理旧资源目录
- 内置 4 套主题的对应 `.tooltheme` 文件放在 `apps/flutter/themes/`，与 `SVG 测试.tooltheme` 一起构成现有 5 个主题文件；内置 id 冲突仍自动改成 `<id>-custom`
- 删除自定义主题时同时删除对应 `.tooltheme` 文件

**后果**：主题数据与资源都封装在一个可导入 / 导出的文件里，复制一个文件即可迁移或分享主题；应用状态文件不再随主题资源变大。
---

## ADR-0025 UI 动画设置改为三段动画开关

**背景**：原来的「减少动画」复选框默认跟随系统，并附带状态文字与「跟随系统」按钮；用户容易把“减少动画”误解为按内存动态降级，也不清楚跟随系统的含义。默认主题已经使用「跟随系统 / 日间 / 夜间」三段选择，交互更直接。

**决定**：

- 设置 → UI 动画去掉复选框、状态说明和「跟随系统」按钮，改为标题「动画开关」+ 三段选择 `跟随系统` / `开启` / `关闭`
- 复用默认主题的 `PixelSegmented` 样式与位置；`跟随系统` 映射 `reduceMotionOverride = null`，`开启` 映射 false（正常播放），`关闭` 映射 true（动效时长归零、背景静止）
- 持久化格式不变，仍为 `themes.json` 的 `reduceMotion` 字段；不迁移旧数据
- 同步更新设置页 golden 与动画设置测试

**后果**：动画开关语义与默认主题一致，用户可直接选择开启动画、关闭动画或跟随 Android 无障碍设置，不再需要理解“减少动画”与额外清除按钮。
---

## ADR-0026 全局自定义动画预设

**背景**：动画库已经能按事件选择白名单效果与档位，但只能通过主题包 `motionEffects` 配置；希望像主题一样拥有多套可切换、可编辑的全局动画预设，并且不与主题绑定。

**决定**：

- 新增 `MotionPreset` 模型与 `MotionPresetStore`，持久化到 `<support>/motion-presets.json`；第一项虚拟预设「当前主题」不落盘，动态跟随当前主题，其余预设保存全部 23 个事件的配方快照且与主题解绑
- 设置 → UI 动画底部同一行显示「自定义动画」「动画预览」；自定义动画页顶部是胶囊预设列表（颜色圆点、名称、选中勾选），最多两行，超出时第二行最后变成「更多」，隐藏预设和 `＋ 自定义...` 收进可滚动列表
- 非编辑状态切换预设立即全局生效，事件列表只读（与当前主题一致，每个事件只展示效果 / 档位摘要，点击只预览）；标题右侧常驻 `＋ 自定义`，不受胶囊「更多」溢出影响，创建自定义预设先生成未保存草稿并进入编辑
- 选中自定义预设时标题右侧再显示编辑按钮；编辑状态才显示重命名 / 删除 / 保存 / 取消，事件列表改为动画库样式。编辑只改内存草稿并用于试播，保存才落盘并退出，取消丢弃草稿；重命名随保存生效，删除确认后立即执行
- 编辑期间「当前主题」禁用，其余自定义预设与「更多」可自由切换继续编辑；当前草稿有修改时切换先确认放弃，取消则留在原预设
- 「更多」弹窗使用与顶部一致的胶囊自动换行，一行多个，保留 `＋ 自定义...` 入口；编辑状态下同样可用
- 预设名称唯一：不能为空、不能与已有名称重复（忽略大小写）、不能使用「当前主题」；对话框内联提示并阻止提交，旧版本同名项加载时自动加后缀迁移
- 运行时 `MotionScope` 增加 `preset`，所有事件通过 `motionRecipeFor(context, event)` 读取实际配方；预设缺少事件时回落当前主题，关闭动画（`reduceMotion`）优先级最高
- 预设颜色不写死，圆点按主题强调色派生的色相序号着色；设置页与自定义动画页补 golden，记录文档

**后果**：用户可以保存多套全局动画方案并即时生效，主题切换不再影响自定义预设；新增事件仍自动出现在预设编辑列表中，缺失事件兼容旧预设并回落主题。
---

## ADR-0027 动画预设一预设一文件、通用内置预设与主题内置动画

**背景**：ADR-0026 把全部自定义动画预设内嵌在单个 `motion-presets.json` 中；后来希望统一到一个目录按文件管理，并为 App 提供两套不可编辑的通用内置动画预设，同时给现有 5 个主题包各配一套符合主题气质的 `motionEffects`。

**决定**：

- 自定义动画预设改为一个预设一个文件：`<support>/motion-presets/<id>.json`；`motion-presets.json` 升到 v2，只保存 `selected`；旧 v1 内嵌 `presets` 启动时自动拆分迁移
- 仓库新增 `apps/flutter/motion-presets/`，内置两个通用预设「轻简」「灵动」各占一个 JSON 文件；App 中由 `builtInMotionPresets` 提供，不能编辑 / 重命名 / 删除，可被选中并持久化 `selected`；自定义名称不能与内置名重复
- 通用内置预设出现在「当前主题」之后、自定义预设之前，并参与两行溢出与「更多」胶囊；编辑自定义预设时内置预设不可切走
- 5 个主题包写入各自 `motionEffects`：浅色清透淡入 + 溶解 + 上浮；深色流光分段进度 + 下沉 + 强硬溶解；像素（深）街机小人跑 + 压扁 + 撕开 + 倾斜；像素（浅）纸艺缩放进入 + 分段 + 下沉 + 上浮；SVG 测试极光强硬缩放 + 溶解 + 小人跑 + 压扁 + 保留高清极光背景与原有星点动效
- 同步更新仓库 `themes/` 下 4 个内置 `.tooltheme` 与 `SVG 测试.tooltheme`，并导出到下载目录

**后果**：动画预设与主题一样按目录和单文件管理、便于备份分发；用户开箱即可切换两套通用内置动画，5 个主题切换时自带明显不同的动效风格。
---

## ADR-0030 首页模块容器与可编辑磁贴

**背景**：底部第一个标签原本固定为解析页，后续要增加音乐下载、记账、笔记等模块；继续把模块塞进底部标签会超过四项且解析页没有首页聚合入口。需要类似抖音的顶部模块切换 + 首页常用功能磁贴，同时保留高度可定制主题与「主题不改布局」的约束。

**决定**：

- 底部标签改为 **首页 / 书签 / 工具 / 设置**，默认启动首页；首页内顶部为三横线菜单按钮 + 横向可滑模块标题栏，顺序为 **笔记 / 首页 / 解析 / 音乐 / 记账**；点击标题或左右滑动内容区切页，编辑首页时禁用左右滑动；`PageView` 自保活解析页状态
- 模块定义与页面构造集中在 `lib/app/home_modules.dart` 组合根；笔记 / 音乐 / 记账先使用 `ComingSoonPage` 占位页，解析页嵌入模块容器并去掉重复大标题；解析任务 / 历史入口保留在解析内容顶部
- 首页磁贴默认顺序 **解析 / 音乐 / 记账 / 笔记**，两列为 `1×1` / `2×1` / `1×2` / `2×2` 自动排布网格；长按或「编辑」进入编辑态，可拖拽排序、选择尺寸、从主题可用形状里选圆角 / 切角 / 胶囊 / 圆形、重置 / 完成
- 布局与编辑选择由 `HomeLayoutStore` 持久化到 `<support>/home-layout.json`（v1：id / size / shape）；新模块自动补默认项，损坏回退默认；主题不支持已选形状时仅显示回退到第一个可用形状，不覆盖用户保存偏好
- 主题新增 `homeShapes` 可选字段、`homeHeaderHeight` / 菜单线 / 网格间距 / 切角 / 侧边栏宽度等 metrics、`radii.homeTile`、首页 / 笔记 / 音乐 / 记账 / 拖拽图标；旧 `.tooltheme` 缺省使用默认值
- 侧边栏做成空壳 + `AppSlot.drawerHeader` / `drawerBody` / `drawerFooter` 插槽；`PixelMenuButton` 三条横线自上而下递减；遮罩 / 关闭按钮 / 返回键关闭，不预放待定菜单项
- 新增 `PixelMenuButton`、`PixelTopTabs`、`PixelDrawer`、`PixelTileCard` 与首页测试 / golden（首页、解析嵌入、首页编辑态、侧边栏、占位页），多主题在 widget 测试渲染验证

**后果**：首页可扩展更多模块且解析不再占底部标签；用户可自定义磁贴布局并跨主题保留，主题只能决定可用形状与样式 token；旧主题包保持兼容；后续功能只需替换组合根里的占位页构造器，侧边栏入口等定案后通过插槽注入。
---

## ADR-0031 首页卡片与三横线侧边栏动画

**背景**：首页卡片点击后页面切换过于生硬；顶部三横线打开侧边栏时按钮仍保持静态图标，缺少与抽屉滑入呼应的形态变化。三横线还要按最终视觉要求把长度比例改为第一根 1、第二根 0.75、第三根 0.5，颜色与模块标题文字一致。

**决定**：

- `PixelMenuButton` 三条横线宽度比例改为 `[1, 0.75, 0.5]`，颜色读取标题文字 token（`type.heading.color`），打开进度由 0 到 1 时上 / 下两条收拢旋转成 X、中间线缩短淡出、颜色过渡到强调色
- 菜单按钮从 `HomeHub` 移到 `AppShell` 叠在 `PixelDrawer` 之上；同一 `AnimationController` 驱动抽屉与三横线，打开 / 关闭分别读取 `drawerOpen` / `drawerClose` 配方时长与进度曲线，关闭后反向恢复三横线；返回键、遮罩与按钮都走同一状态
- `PixelDrawer` 改用 `buildMotionEffect` + 配方进度渲染遮罩与面板；移除旧关闭图标按钮，`drawerHeader` 从菜单按钮下方开始
- 首页磁贴点击增加 `MotionPress` 按压回弹（复用 `buttonPress` 配方），模块页切换改为 `jumpToPage` + `MotionReplay(homeCardOpen)`，默认 `scaleFade` 从当前档位缩放到 1 并淡入
- 新增事件 `drawerOpen`、`drawerClose`、`homeCardOpen`（事件词表共 26 项）；内置预设 JSON、配方测试、文档计数同步更新；减少动画时时长归零，直接切换终态

**后果**：卡片点击与抽屉开合都有可被主题 / 自定义预设覆盖的动画；三横线比例与颜色符合首页标题栏视觉；新增事件进入动画库与自定义预设并可被主题 `motionEffects` 覆盖。
---

## ADR-0032 整体动画成品与自定义拼装

**背景**：事件级配方一个事件只能选一个效果，无法表达“首页卡片打开 / 三横线侧边栏各内置两套可切换整体动画”，也不能给操作或单个按钮组合多个效果；把内部轨道直接暴露给用户又会造成多动画并存的混乱。

**决定**：

- 新增 `MotionClip` 整体动画成品：范围 `control` / `enter` / `drawer`，1–4 个白名单效果层（`control` 只允许 `press` / `squish` / `sink`，`enter` / `drawer` 只允许核心 5 种进入效果），统一档位、0.75–1.25 强度、时长、曲线与步进；
  `drawer` 额外带 `menuMorph`（`foldX` 收拢成 X / `staggerFold` 错峰折叠）
- 内置成品：首页卡片打开 `builtin-enter-pop`「弹起缩放」与 `builtin-enter-slide`「上滑淡入」；三横线侧边栏 `builtin-drawer-fold-x`「三线收拢成 X」与 `builtin-drawer-stagger`「三线错峰折叠」；控件按压
  `builtin-control-press/squish/sink`
- 操作只选一个成品：`MotionOperation`（`homeCardOpen` / `drawerToggle`）→ 成品 id；`AppShell` / `PixelDrawer` 按成品渲染面板与遮罩，`PixelMenuButton` 按 `menuMorph` 绘制两种顶部形态；`MotionReplay` 在 `homeCardOpen`
  时按成品渲染页面进入
- 控件专属绑定：`MotionControlAnchor` 注册表（`home.tile.parse/music/ledger/notes`、`parse.submit`、`any.button`）；`MotionPress` 优先控件专属绑定，其次 `any.button`，未绑定回落 `buttonPress` 事件配方；`PixelButton`
  支持 `motionId`
- 「动画成品」页：每个操作 / 控件只展示当前一个成品与兼容成品列表；自定义预设编辑态可复制内置 / 当前成品并调整档位、强度、时长、曲线或增删白名单效果层，也可通过「新建动画」选择范围后从白名单效果拼装新成品；删除成品同时移除引用并回落默认
- 持久化：`MotionPreset` 增加 `clips` / `assignments` / `bindings` 字段（旧预设缺省为空）；`ThemePalette` 支持可选 `motionClips` / `motionAssignments` / `motionBindings` 并解析进 `AppMotion`；
  内置预设与当前主题未显式配置时由事件配方合成并匹配对应内置成品
- 同步更新 `test/media/motion_clip_test.dart`、`test/widgets/motion_clip_page_test.dart`、`test/widgets/motion_clip_runtime_test.dart`、golden（`motion_clips.png`、`drawer_stagger.png`）与
  `docs/motion.md` / `theming.md` / `testing.md`

**后果**：两个操作各有两套可直接切换的内置整体动画；用户能复制内置成品调参，也能从白名单效果拼装新成品并绑定到操作或具体控件；运行时仍统一受减少动画（归零）、白名单与主题 / 预设优先级约束。
---

## ADR-0033 统一「应用位置」与卡片打开整体动画

**背景**：ADR-0032 把操作动画与控件专属分成两块，且首页卡片行只绑定按下反馈；用户认为二者本质都是给某个位置选一个整体动画，而且首页卡片的特殊动画应当是从按下到打开页面的完整过程，不是只改按下那一下。单独的页面进入与卡片按压分离也不直观。

**决定**：

- 「动画成品」页去掉「操作动画 / 控件专属」两个分区，统一为 `应用位置` 列表：`首页卡片打开（默认）`、四张 `首页卡片 · 解析 / 音乐 / 记账 / 笔记`、`三横线侧边栏`、`解析页 · 解析按钮`、`通用按钮`；每行统一显示角色与当前成品、选择弹窗与复制 / 编辑 / 删除 / 新建入口
- `MotionClipScope` 由 `control / enter / drawer` 改为 `control（按钮按下） / cardOpen（卡片打开） / drawer（侧边栏开关）`；旧 `enter` 成品 JSON 按 `cardOpen` 兼容读取
- `cardOpen` 成品同时包含主体页面进入 `layers[]`（核心 5 种进入效果，必填 1–4 层）与卡片按下动作 `cardLayers[]`（`press` / `squish` / `sink`，可选最多 2 层）；内置 `builtin-enter-pop`「弹起缩放」与 `builtin-enter-slide`「上滑淡入」都包含
  `press` 卡片动作
- 首页卡片行写入 `assignments['homeCardOpen.<id>']`，未写时跟随默认 `homeCardOpen`；卡片按下由该卡片生效成品的 `cardLayers` 驱动（为空才回落默认按钮按下），目标页进入由同一成品的 `layers` 驱动；点击顶部标题仍用默认成品
- `motionClipRuntime` 增加 `effectiveCardOpenClip` / `effectiveCardOpenClipFromConfig` / `cardPressClipFor`，`MotionReplay` 支持 `cardOpenTileId`、`MotionPress` 支持直接 `motionClip`；
  `HomeOverviewPage` / `HomeHub` 传递来源卡片 id 以按卡片成品打开对应页面
- 动画成品编辑器按播放方式展示：卡片打开可编辑卡片按下动作与页面进入效果；按钮按下名为按下动画；复制 / 调档位 / 强度 / 时长 / 曲线 / 拼装 / 主题与预设持久化能力保留
- 同步更新 395 项测试、动画成品页 golden、文档与 `AGENTS.md` 状态

**后果**：首页卡片位置选择的动画就是完整的“卡片按下 + 打开页面动画”，默认与单卡覆盖语义清晰；操作与按钮在同一个应用位置列表中管理，内部仍按播放方式校验可用效果白名单。
---

## ADR-0034 合并新建拼装、必选多选组合与就近选择浮层

**背景**：应用位置行同时提供「复制并调整」与「新建拼装」，两者只是初始草稿来源不同，入口重复；卡片按下被写成「（可选）」，但留空会暗中回落默认按钮按下，与完整卡片打开动画的语义不一致；页面进入允许临时全部取消，只在保存时报错；应用位置「选择」使用中心弹窗，点选后立即关闭，无法连续比较各成品在页面顶部预览里的效果。

**决定**：

- 行内合并为「新建拼装」：默认复制该位置当前生效成品（未绑定按钮用该范围默认模板），生成新 id / 名称并进入编辑页，保存后加入「我的动画成品」并绑定当前位置，原成品不变；右上角「新建动画」保留为不绑定位置的独立创建入口，「我的动画成品」保留编辑 / 复制 / 删除
- 编辑器保持白名单效果的多选组合（主体 1–4 层、卡片按下 1–2 层），但每组至少保留 1 个：只选中一个时再次点击不能取消选中；卡片打开去掉「（可选）」，旧预设 `cardLayers` 为空时读取兼容、编辑时默认补 `press`，保存校验卡片动作与页面进入均非空
- 应用位置「选择」改用 `showPixelPopover` 贴按钮弹出透明浮层（同层，当前页与顶部预览完整可见）；点选选项只更新当前选择与顶部预览试播，不关闭浮层，点击浮层外区域才关闭；浮层内高亮随选择即时切换
- 同步更新 `test/widgets/motion_clip_page_test.dart`、`motion_clips.png` / `motion_clip_editor.png` golden、`docs/motion.md` / `testing.md` 与 `AGENTS.md`

**后果**：应用位置行只有一个「新建拼装」入口，默认以当前生效成品为起点；多选组合仍可叠加，但不会保存空组；选择成品时可以在浮层不关闭的情况下连续切换并观察页面顶部预览。
---

## ADR-0035 「特殊位置动画」与「新建拼装」命名统一

**背景**：「动画成品」标题偏实现结果，和上一级给事件绑定动画效果的自定义动画页不够区分；这一页实际是给具体应用位置配置特殊动画。右上角 `+` 与行内「新建拼装」都是创建一个拼装动画，分开叫「新建动画」不够一致；编辑器里的「播放方式」实际选择的是按钮按下 / 卡片打开 / 侧边栏开关这类组件动画范围。

**决定**：

- 预设页入口和页面标题统一为「特殊位置动画」，「我的动画成品」改为「我的拼装」，空状态与删除确认同步使用拼装措辞
- 右上角独立创建入口和编辑器标题改为「新建拼装」，与行内复制当前位置成品的「新建拼装」保持一致；独立创建仍可选择组件动画且不绑定位置
- 编辑器范围标签「播放方式」改为「组件动画」，选项保持按钮按下 / 卡片打开 / 侧边栏开关
- 内部类名、字段与 JSON 结构不变；同步更新测试、golden 与文档

**后果**：界面文案直接对应用途，减少“动画成品 / 动画预设 / 播放方式”之间的歧义，已保存预设与主题包无需迁移。
---

## ADR-0036 动画预设按主题独立绑定

**背景**：动画预设原先只保存一个全局 `selected`，在「浅色」手动选择预设后切到「深色」、或导入 / 新建主题，仍沿用同一个全局选择；用户希望每个主题默认「当前主题」，只有手动切换预设后才把该主题与该预设绑定，切回该主题时恢复之前的选择。

**决定**：

- `motion-presets.json` 升级 v3，保存 `bindings: { themeId: presetId }`；未绑定的主题一律解析为「当前主题」，不写显式条目。`MotionPresetStore.selectedId` 改为当前生效主题的绑定结果，新增 `activateTheme` / `clearThemeBinding` /
  `bindingFor` / `bindings`
- 首次安装所有内置主题均无绑定（当前主题）；手动 `select` 或保存新预设只绑定当前生效主题；手动选回「当前主题」移除该主题绑定；删除预设清理所有引用它的绑定，删除主题清理该主题绑定
- 新建 / 导入 / 覆盖主题时 `ThemeController._installPalette` 选中新主题，并通过 `onThemeInstalled` 回调清除该主题旧绑定；删除主题通过 `onThemeUninstalled` 清理；根节点监听 `ThemeController` 与系统明暗变化，把当前生效主题 id 同步给
  `MotionPresetStore`，导入 / 删除回调中同步激活新主题
- 旧版 v2 全局 `selected` 迁移为升级时当前生效主题的绑定；v1 内嵌预设继续拆分迁移。主题包与导出文件不包含本机绑定
- 同步更新单元测试、文档与 `AGENTS.md`

**后果**：每个主题独立保持自己的动画偏好，首次安装与新建 / 导入主题都从「当前主题」开始；手动切换后的绑定跨主题切换与重启保留。
---

## ADR-0037 可配置日间 / 夜间主题与删除确认

**背景**：默认主题解析原先固定日间使用「浅色」、夜间使用「深色」，用户无法把自定义或其他内置主题设为跟随系统的日间 / 夜间主题；主题设置页删除按钮对自定义主题直接执行删除，缺少二次确认，内置主题虽然被拦截但提示不够明确。

**决定**：

- `ThemeController` 增加 `dayThemeId` / `nightThemeId` 与 `setDayTheme` / `setNightTheme`，默认分别为 `light` / `dark`；`themes.json` 升级 v9 保存 `dayTheme` / `nightTheme`，旧状态缺省使用默认值，无效 id
  自动回落并持久化
- 默认解析（跟随系统、固定日间、固定夜间、显式选择清空后的回落）统一使用日间 / 夜间绑定；显式选择的当前主题仍优先；删除自定义主题时清理相关绑定
- 主题设置页标题下方直接提供「日间主题」「夜间主题」两行（不再增加「跟随系统模式」标题，避免重复且覆盖固定日 / 夜模式），点击复用主题选择弹窗（不含「跟随默认」动作）；下方显示当前主题、操作按钮与主题色面板
- 删除主题改为二次确认弹窗；内置主题仍拒绝删除并提示「内置主题不能删除」
- 同步更新主题控制器 / 页面测试、主题设置页 golden 与文档

**后果**：跟随系统与固定日 / 夜模式都能使用用户选择的主题；删除自定义主题需明确确认，避免误删。
---

## ADR-0038 轻提示原子组件与就近锚点提示

**背景**："轻提示"原先直接在 `pixel_states.dart` 里拼 Overlay 气泡并固定在屏幕底部居中；用户操作页面中部按钮时视线也在中部，底部弹出的提示很难被发现，同时气泡样式和动画只能在内部写死或依赖全局 `toastShow`，无法作为通用原子组件复用。

**决定**：

- 新增 `lib/ui/primitives/pixel_toast.dart`：`PixelToast` 是纯视觉原子组件（消息 / 自定义内容、可选前后附件、可点按），默认颜色 / 圆角 / 内边距 / 文字全部来自 `ThemeTokens`，可通过 `PixelToastStyle` 逐项覆盖背景、前景、描边、圆角、内边距、文字、最大宽度与投影，
  未填字段回落主题
- `PixelToastAnimation` 可覆盖事件、`MotionRecipe` 配方与停留时长；`MotionAutoDismiss` 支持显式配方与停留时长，并修复减少动画时进度停在 0 导致不可见的问题（无动画时直接置为终态）
- `showPixelToast(context, message, anchorKey / anchorContext, style, animation)` 成为浮层宿主：解析锚点 `RenderBox` 相对 Overlay 的矩形，在锚点行正下方居中显示，底部空间不足自动翻到上方，始终夹在安全区并支持键盘避让；无锚点或锚点失效时回落到屏幕底部居中；
  同一时间仍只保留一条提示
- 主题设置页的 `新建 / 导入 / 导出 / 删除` 行作为锚点（点击删除内置主题的提示贴近按钮行）；设置页下载目录操作行、账号页资料 / 安全操作行、解析结果卡、书签页头部 / 管理行 / 单行操作、自定义动画编辑操作行等现有轻提示均绑定最近操作区域
- 同步更新 `docs/theming.md` / `motion.md` / `testing.md` / `AGENTS.md`、新增/更新 widget 测试与 `pixel_toast_pixel.png` golden

**后果**：轻提示成为可复用、可自定义样式与动画的原子组件；操作反馈出现在操作位置附近，一眼可见且不阻挡底层点击。
---

## ADR-0039 移除默认页面底部大留白并按需避让悬浮快捷按钮

**背景**：内置主题与兜底主题的 `pagePadding` 底部固定为 120dp，各页面把它作为 `ListView` / `PixelPageList` 的内边距。Flutter 会把底部 padding 算进滚动范围，导致首页、设置、自定义动画、自定义主题等页面内容结束后仍可向上滑出一大片空白；该留白原为底部标签栏 / 悬浮按钮预留，
但标签栏现已放在滚动内容之外，二级页面也没有标签栏。

**决定**：

- `ThemePalette` 默认与 `AppMetrics` 兜底的 `pagePadding` 改为 `[16, 24, 20, 24]`，移除默认 120dp 底部预留
- 右下角悬浮快捷主题按钮的避让改为按需追加：`AppShell` 在 `quickButtonVisible` 为 true 时计算 `quickButton + lg`，通过 `bottomInset` 传给首页模块容器、书签页与工具页；各页把它作为列表底部的**最小总避让**（`max(基础底部内边距, bottomInset)`），不再叠加在基础
  padding 上，避免放大滚动空白；按钮隐藏时为 0，设置页与主题设置、自定义动画等二级页面不追加
  - 该避让在 ADR-0040 中取消：快捷主题按钮改为真正悬浮并支持拖动后，列表恢复普通底部边距
- 首页模块通过 `HomeModuleScope.bottomInset` 把避让传给首页磁贴、解析页等滚动页面；`HomeHub`、`BookmarksPage`、`ToolsPage`、`MediaPage` 新增可选 `bottomInset` 参数，默认 0，保持独立使用与旧测试兼容
- 同步更新 `docs/theming.md`、`docs/testing.md`、新增 `test/widgets/page_scroll_test.dart`，并重出受底部内边距影响的解析结果 golden

**后果**：所有页面底部只保留正常 24dp 页边距，不再滑出大块空白；悬浮快捷按钮显示时仍能滚过最后一项，不会遮挡内容。
---

## ADR-0040 快捷主题按钮改为真正悬浮并支持拖动

**背景**：快捷主题按钮虽然使用 `Positioned` 浮在页面上，但为了避开按钮，列表底部仍保留 56dp 的快速主题按钮避让，内容不足时也会产生滚动空白；用户希望按钮真正悬浮，并允许长按拖到任意位置。

**决定**：

- 移除 `AppShell` / `HomeHub` / `HomeModuleScope` / 首页 / 解析页 / 书签页 / 工具页的 `bottomInset` 与快捷按钮避让；滚动列表恢复普通底部边距，内容不足时不再产生滚动空白
- 快捷主题按钮保持 `Stack + Positioned` 悬浮，始终显示，允许轻微遮挡最后一行；点击仍循环切换主题
- `PixelFloatingButton` 增加长按开始 / 移动 / 结束回调；快捷按钮包裹层按安全内容区计算边界，长按后跟随手指移动，越界时夹回可见区域
- `themes.json` 升级 v10，新增归一化 `quickButtonX` / `quickButtonY`（0–1），默认右下角；重启、切换标签和隐藏后重新开启均恢复保存位置，屏幕尺寸变化时重新夹取
- 同步更新 `test/widgets/page_scroll_test.dart`、新增 `test/widgets/quick_button_test.dart`、`theme_controller` 位置持久化测试与文档

**后果**：快捷主题按钮不再影响滚动与页面留白，用户可以长按把它拖到顺手的位置并跨重启保留。
---

## ADR-0041 首页编辑入口与 4×4 单位磁贴网格

**背景**：首页内容顶部单独占一行「重置 / 编辑」，导致标题栏到首排磁贴之间空白偏大；尺寸 / 形状按钮因 Container 居中对齐在 Wrap 中会撑满整行；2×2 单位网格的尺寸档位不够精细。

**决定**：

- 编辑入口保留在首页内容右上角，使用铅笔图标；编辑态切换为完成图标；内容顶部不再保留「重置 / 编辑」整行，图标到下方内容只留 `xs` 间距
- 重置改为编辑面板标题右侧的刷新图标；首页列表顶部间距缩小到 `xs`
- 尺寸 / 形状选项改为四列紧凑按钮行：尺寸共 `1×1` 到 `4×4` 十六档，形状按主题可用集合排列
- 首页磁贴网格改为 4×4 单位：`HomeTileSize` 提供 16 个新尺寸 id，并保留旧 `small` / `wide` / `tall` / `large` 别名映射到 `2×2` / `4×2` / `2×4` / `4×4`，旧布局视觉大小基本不变
- `packHomeGrid` 默认按 4 列排布；`home-layout.json` 继续兼容旧尺寸名，新保存写新 id
- 同步更新布局 / 首页交互测试、`home.png` / `home_edit.png` / 侧边栏 golden 与文档

**后果**：编辑入口更轻量，标题到内容更紧凑；磁贴尺寸可以按四分之一屏单位细调，旧布局不会明显跳变。
---

## ADR-0042 首页透明底编辑按钮与多选首页编辑入口

**背景**：首页内容右上角的铅笔按钮带独立底色与描边，与带底纹的页面背景不一致；首页只能通过图标或长按进入编辑，缺少下拉进入方式；设置项需要同时启用多种入口，但不能全部关闭。

**决定**：

- `PixelIconButton` 增加可复用的 `transparent` 样式：不画底色与描边、保留标准图标尺寸和命中区域；首页铅笔 / 完成按钮使用透明底，让页面底纹透出，编辑态勾号仍用强调色
- 设置页新增「首页编辑」小节，标题直接为「首页编辑」；三个多选项：`显示图标` / `下拉编辑` / `长按编辑`；支持多选和三项全选，至少保留一项，最后一项再点不取消；默认仅选中 `显示图标`
- 三个选项保存在 `<support>/home-layout.json` 的 `editMethods[]`（与 `tiles[]` 同文件、v1 兼容）；旧配置缺失、未知或为空时回退为 `{icon}`；「重置布局」只重置磁贴，不修改编辑入口
- 首页行为：未编辑时只有开启「显示图标」才显示右上角铅笔，进入编辑后完成按钮始终显示；「下拉编辑」开启时仅首页模块列表已在顶部并真实向下拖动超过 `buttonHeight × 1.5` 才进入编辑，短内容也可下拉，编辑态与惯性滚回顶部不触发；「长按编辑」开启时长按磁贴进入并选中该磁贴
- 同步更新布局 / 首页交互 / 设置页测试、`home.png` / `home_edit.png` / `settings.png` / 侧边栏 golden 与文档

**后果**：编辑按钮融入页面底纹；首页入口可按习惯组合且始终至少可用一种；默认保持仅显示图标，下拉与长按需要用户到设置页开启；无需新增依赖。
---

## ADR-0043 解析页提示上移、轮廓卡与「解析中卡片」持续循环动画

**背景**：解析页顶部沿用整页顶部内边距，提示行与模块标题栏间距偏大；点击解析后结果区空白，只有按钮文案变化，等待反馈不足；轮廓卡原有固定呼吸节奏无法配置，需要把解析过程中的持续动效纳入「特殊位置动画」，而不是给正式结果卡添加入场动画。

**决定**：

- 解析页列表顶部内边距从 `pagePadding.top` 收到 `sm`，左右 / 底部不变
- 新增 `PixelSkeleton` / `PixelSkeletonBlock` 设计系统原子组件：占位块使用 `sunk` 底色与 `frame` 细描边；`PixelSkeleton` 不内置固定动画，通过 `MotionLoop` 按操作位置持续循环播放循环成品，用户 / 系统减少动画时直接显示静态占位
- 效果词表新增循环效果 `breathe`「呼吸」（`depth`）、`shimmer`「流光扫过」（`width`）、`scan`「扫描线」（`thickness`）、`borderPulse`「边框流光」（`length` / `thickness`）与驱动类型 `loop`；首尾周期一致，由 `MotionLoop` 重复播放；
  只允许用于解析中卡片成品，不进入事件配方的白名单（当前共 27 个事件）
- 呼吸默认强度提高（标准 `depth = 0.55`，整张轮廓卡参与明暗呼吸）；`borderPulse` 沿卡片边框绘制强调色高亮段，越靠近头部越粗越亮，并沿圆角矩形周长匀速循环绕行；起点 / 角点 / 跨接缝按真实弧长连续采样，消除圆角毛刺和断段
- `MotionClipScope` 新增 `parsingCard`「解析中卡片」，`MotionOperation` 新增 `parseLoading`「解析中卡片」（应用位置写入 `assignments.parseLoading`）；内置四套循环成品：`builtin-loading-breathe`「呼吸」（默认，呼吸 + 边框流光，
  2200ms）、`builtin-loading-border`「边框流光」（2600ms）、`builtin-loading-shimmer`「流光扫过」（2200ms）、`builtin-loading-scan`「扫描线」（1300ms），可在自定义预设的特殊位置动画里选择，也支持主题 / 预设自建拼装组合多种循环效果
- `ParsePhase.parsing` 时在输入面板下方显示 `MediaResultSkeleton`（通用结果卡轮廓，不展示平台细节、不可交互），由 `MotionLoop(operation: MotionOperation.parseLoading)` 持续循环播放所选成品；解析成功替换为正式 `MediaResultCard` 并立即显示，
  失败 / 取消移除轮廓、停止循环
- 旧版 `resultCard` 作用域与 `parseResult` 应用位置（上浮显现 / 弹入显现）移除；旧预设里的遗留选择不再生效并安全回落默认呼吸循环，不影响加载
- 同步更新解析页 / 特殊位置动画测试、`media.png`、`media_result_skeleton.png`、`motion_clips.png` golden 与文档

**后果**：解析页提示更紧凑，等待解析期间卡片持续播放可配置的循环动效并在结果返回时消失；正式结果卡不再有额外入场动画；循环效果不进入事件配方表，减少动画时静态展示。
---

## ADR-0044 动画预设改名「主题默认」与主题色预设

**背景**：自定义动画的第一项虚拟预设「当前主题」与主题设置页的「当前主题」标题重名；主题设置里的主题色配置一直是每主题单套本地覆盖，缺少像动画预设那样可复用、可切换、可共享的全局方案。主题内置的「主题默认」也应当是只读的，不能通过本地控件改动；同时多套全局内置预设需要同时体现明显的强调色与字体色差异，且不能在浅色 / 深色主题上与默认配色雷同。

**决定**：

- 动画预设的虚拟项「当前主题」统一改名为「主题默认」：界面胶囊、名称校验保留名、旧同名迁移、文档与测试同步；内部 id 仍为 `theme`，已保存的主题绑定不受影响。主题设置页的「当前主题」标题与动画预览页的「当前主题」标签保持不变
- 主题色配置加入预设机制：
  - 虚拟预设「主题默认」= 当前主题包自带配色（`ThemePalette` 原色），只读：不能重命名 / 删除 / 被其他主题选中，选中时只展示只读摘要，不再提供强调色 / 字体色编辑开关与取色控件；自定义配色只能通过全局自定义预设实现
  - 全局内置预设（只读）为三套同时覆盖强调色与字体色的组合预设：
    - 「暖霞」：珊瑚 `#D97757` 强调色 + 柔和动态字体色（当前主题原文字色向页面底色过渡，保证 ≥ 4.5:1）
    - 「青岚」：松石青 `#0EA5A5` 强调色 + 成对色调字体色（亮底 `#0B3B36` / 暗底 `#C7F5EA`）
    - 「暮紫」：紫 `#8B5CF6` 强调色 + 成对色调字体色（亮底 `#2D1B4E` / 暗底 `#E6D9FF`）
  - 组合预设解析时同时保留固定强调色与按当前主题色板计算出的字体色；成对色调字体色按页面明暗选档并做 4.5:1 对比度保护；编辑浮层内的快捷颜色仍用于自定义取色
  - 只有这三套内置预设；旧版本内置预设 id（含已移除的「晴空」）绑定按失效绑定自动清理并回落「主题默认」
  - 全局自定义预设保存完整 `ThemeOverrides`；新建时复制当前生效配置（主题默认下把主题原色复制为显式颜色），编辑态先改草稿并实时预览，保存后才落盘并绑定当前主题；支持重命名 / 取消 / 删除与名称唯一性校验（禁止「主题默认」「暖霞」「青岚」「暮紫」与已有自定义名）
  - 每主题单独保存绑定：未绑定使用主题包自带「主题默认」；选中全局预设只绑定当前生效主题，切换主题恢复各自绑定；导入 / 新建 / 覆盖 / 删除主题清理对应绑定；删除自定义预设清理所有引用并回落「主题默认」
  - 持久化：自定义预设一个文件 `<support>/theme-color-presets/<id>.json`；绑定状态 `<support>/theme-color-presets.json`（v1）；损坏文件与失效绑定安全跳过 / 清理
  - `themes.json` 升级 v11，不再保存本地主题色 `overrides`；旧版 v10 `overrides`、v5 单一 `text`、v4 `accents` 启动时迁移为名为「<主题名>自定义」的自定义预设并绑定对应主题，写入失败则保留待下次重试
  - 导出 `.tooltheme` 仍导出作者原色，不写回本机主题色预设
- 同步更新主题设置页、控制器测试、主题色面板 golden 与文档

**后果**：动画预设首个入口名称与主题设置页区分清楚；主题默认只读且始终等于主题作者配色，自定义配色和跨主题复用统一走全局主题色预设；三套内置组合在浅色 / 深色 / 像素主题下都有明显不同的强调色与字体色。ADR-0010 / 0011 / 0013 中按主题直写本地覆盖状态的方式由本 ADR 取代。
---

## ADR-0045 预设草稿取消与退出页面确认保存

**背景**：全局自定义动画预设与主题色预设的编辑草稿原先点「取消」直接丢弃，直接返回页面也会静默丢失修改；新建草稿本身尚未保存，但取消 / 返回没有任何确认。

**决定**：

- 两处预设编辑共用 `showPresetSavePrompt`：标题「保存预设？」，新建副标题「新建的预设尚未保存。」，编辑修改副标题「修改尚未保存。」；按钮「继续编辑 / 不保存 / 保存」，点遮罩或返回关闭弹窗视为继续编辑
- 新建草稿点「取消」或退出页面始终弹确认；编辑已有预设仅在 `_draftDirty` 为真时确认，未修改直接退出
- 保存复用原保存流程，保存成功才退出编辑或返回上一页；保存失败留在编辑态并显示原错误提示
- 动画预设页与主题设置页用 `PopScope(canPop: false)` 拦截顶部返回与系统返回；主题色面板通过 `GlobalKey` 向主题设置页暴露未保存草稿确认方法，取消按钮与退出页面共用同一流程
- 切换预设、点「自定义...」、删除预设沿用现有确认逻辑
- 同步更新页面测试与文档

**后果**：动画预设与主题色预设在取消 / 返回时行为一致，新建和修改的草稿不会因误触返回而静默丢失，并且可以当场保存。

---

## ADR-0155 底部标签栏改为汽水式纯文字 5 列等宽与「音乐」小封面

**背景**：原 `PixelTabBar` 为图标 + micro 小字上下结构，内容高 60dp，普通模式选中项带描边胶囊；参考汽水音乐底部栏，希望统一高度、间距、字号与字重，颜色与字体族仍跟随当前主题。

**决定**：

- `PixelTabBar` 改为 5 列等宽纯文字：去掉图标列与选中描边胶囊，每列整块可点；内容高 `tabBarHeight` 从 60 调整为 52（不含底部安全区）；普通页面保留主题面板底纹与顶边，视频推荐流 / 仿汽水音乐沉浸态继续透明无边框悬浮。
- 新增 `ThemeTokens.tabBar`（`AppTabBarTokens`）：未选中基准 14sp / w600（`colors.muted`），选中基准 16sp / w700（`colors.text`；沉浸态用 `player.foreground` / `soda.foreground` 与对应 muted 色），随主题字体族与 `fontScale` / `dense` 缩放；新增 `metrics.tabBarCoverSize`（22）、`tabBarCoverGap`（5）与 `radii.tabCover`（默认 5）。
- `PixelTabItem` 去掉必填 `icon`，增加可选 `leading`；`AppShell` 在「音乐」tab 注入 `MusicTabCover`：仿汽水模式取推荐流当前曲、其他模式取普通播放器当前曲，无曲 / 无封面回退主题化圆角占位块。
- 保留选中视频 / 仿汽水「音乐」tab 的 `PixelTabBar.overrides` 播放圆键覆盖；未选中时显示汽水式文字（音乐带封面）。视频悬浮未选中文字色 `player.tabMuted` 默认调为 60% 白。
- 移除不再使用的 `AppPlayerType.tabLabel` 与 `AppPlayerTokens.tabIconSize`；补充底部标签栏单测、更新受影响 golden 并同步文档。

**后果**：底部栏更紧凑、选中层级更清晰；普通模式与沉浸模式共用同一套排版令牌，颜色仍跟随主题与封面取色。`tabBarHeight` 变矮 8dp 后，视频画面底部留白、仿汽水进度条避让、快捷悬浮按钮边界与页面底部预留随 token 自动收紧。

---

## ADR-0156 普通底部标签栏改为透明融入页面背景

**背景**：参考汽水音乐，普通页面底部标签栏背景与页面背景一致，底栏与页面连成一体；视频推荐流与仿汽水音乐 tab 已有各自的特殊背景（透明悬浮叠在视频上、封面取色局部主题 + 透明底栏）。ADR-0155 中「普通页面保留主题面板底纹与顶边」与参考观感不一致。

**决定**：

- `PixelTabBar` 不再为普通模式包裹面板容器：去掉 `colors.panel` 底色、`patterns.panel` 棋盘格底纹、顶部 `frame` 描边与向上硬阴影；`overlay` 仅保留为特殊背景下的默认文字配色开关。
- 普通 tab（首页 / 工具 / 设置 / 经典模式音乐）底栏透明，直接透出整屏 `CheckerBackground`（棋盘格 / 主题背景图 / 环境动效连续延伸）；视频推荐流与仿汽水音乐 tab 的透明底栏、播放圆键覆盖与 `player.tabMuted` / 封面取色保持不变。
- `AppShell` 内容区底部预留移除原先为顶边预留的 `t.metrics.border`（`tabBarHeight + bottomInset + miniPlayer`）；不新增颜色 token（透明即复用页面背景），主题包格式不变。
- 补充透明底栏断言、更新普通页 golden 并同步文档。

**后果**：普通页底栏与页面背景完全连续，层次由选中加粗文字与颜色区分；迷你播放条仍是独立面板停在底栏上方。视频 / 仿汽水底栏观感不变。

---

## ADR-0168 屏幕点击事件、一次性粒子效果与推荐源点击特殊位置

**背景**：动画体系此前只有针对控件 / 路由的 26 个事件，缺少「屏幕任意点击」的全局反馈；特殊位置动画也缺少「点击某个具体位置时播放局部粒子」的能力。同时推荐源文字按钮在 ADR-0167 中使用整行 `AnimatedContainer` + `MotionPress` 按压底色，导致点击热区撑满整行、点头部空白也触发，按下整行闪烁。

**决定**：

- 新增事件 `screenTap`「屏幕点击」（replay，默认 `fireworks`，白名单 `fireworks` / `snow` / `none`），事件词表共 27 个；新增一次性局部粒子效果 `fireworks`「烟花」与 `snow`「飘雪」（`count` 4–32、`spread` 0.4–2.0，档位给默认值并夹取，降级目标 `none`）；未写 `duration` 时烟花默认 700ms、飘雪默认 900ms。
- 粒子由 `MotionParticleLayer` / `MotionParticlePainter` 确定性绘制，颜色取当前主题 `colors.accent` / `colors.text`，只覆盖局部不改变布局、`IgnorePointer` 不拦截点击；局部点击反馈通过 `OverlayPortal` 绘制在页面之上，不被顶部控件裁切；全局屏幕点击绘制在根层全屏 `Stack`，不参与命中测试。开启减少动画时不播放。
- 全局屏幕点击层 `MotionScreenTapLayer` 挂在 `main.dart` 的 `MaterialApp.builder` 中、`MotionScope` 之下并包住整个 Navigator：监听主指针按下 / 抬起，位移超过触摸阈值、长按超过系统长按阈值（`kLongPressTimeout`） 或次要鼠标键不触发，短点击在点击坐标播放一次当前 `screenTap` 配方（覆盖所有路由 / 弹层）。
- 特殊位置新增 `MotionClipScope.tapFeedback`「点击反馈」与 `MotionOperation.recommendSourceTap` / 应用位置 `recommendSourceTap`「推荐源点击」（写入 `assignments`）：白名单 `fireworks` / `snow` / `pop` / `none`，内置 `builtin-tap-snow`「飘雪」（默认，900ms）、`builtin-tap-fireworks`「烟花」（700ms）、`builtin-tap-snow-pop`「飘雪回弹」、`builtin-tap-fireworks-pop`「烟花回弹」、`builtin-tap-none`「无动效」；支持多效果叠加、档位、强度、时长、曲线，可在特殊位置页选择、调整与新建拼装，也支持主题包 `motionClips` / `motionAssignments`。该位置未显式选择时固定回落内置飘雪，不读取 `screenTap` 事件配方。
- 明确事件动画与特殊位置动画的分层和优先级（写入 `motion.md` 等规范）：关闭 / 减少动画 ＞ 特殊位置绑定（当前预设 ＞ 主题包 ＞ 位置内置默认）＞ 事件动画（当前预设事件配方 ＞ 主题 `motionEffects` ＞ 内置默认）；特殊位置只覆盖绑定位置，不改变同一事件在其他位置的表现。全局烟花 + 推荐源飘雪时，点击推荐源只显示飘雪，其他位置仍烟花；推荐源设为无动效时该次点击也不回落烟花。
- `MotionTapFeedback` 负责点击反馈播放并在指针按下阶段通过 `MotionTapScope` 向根层 `MotionTapCoordinator` 登记该 pointer 已由特殊位置处理，根层在指针抬起时跳过该 pointer，避免同一次点击同时触发特殊位置与全局屏幕点击。
- `MusicPlayerSourceButton` 改为 shrink-wrap 文字 + 极小内边距（横向 `metrics.xs` / 纵向 `metrics.sm`），去掉整行 `AnimatedContainer`、按压底色、`MotionPress` 与按压闪烁；保留居中对齐、`palette.played` 交互色与轻触觉。点击触发「推荐源点击」特殊位置动画并立即打开来源选择面板；移除 ADR-0167 的按压态与整行触控部分。
- 更新内置预设 JSON（轻简 `screenTap` 飘雪柔和、灵动 `screenTap` 烟花强硬）、相关单元 / Widget 测试、`soda_recommendation_test.dart` 热区与默认飘雪 / 全局烟花覆盖断言、特殊位置页与预览测试、受影响 golden 与全部相关规范文档；无新增依赖。

**后果**：任意屏幕点击有可配置的一次性烟花反馈，推荐源点击只显示自身飘雪且热区精确、无整行闪烁；主题 / 预设可分别调整全局事件动画和具体位置成品，二者层叠关系明确且可预测。

---

## ADR-0169 统一交互动画模型（Trigger → Target/Scope → Program → Binding → Driver → Renderer）

**背景**：ADR-0032 ~ 0035 把动画拆成「事件动画（单条配方）」与「特殊位置动画（整体成品）」两套概念，ADR-0168 又在其上补了屏幕点击特殊位置。两套模型各自解析、各自页面、各自优先级，导致同一位置无法自由组合效果、无法按作用域统一覆盖，也不便于用户自定义多效果层程序与绑定关系。

**决定**：

- 废弃双轨概念，统一为 Trigger → Target/Scope → Program → Binding → Driver → Renderer：
  - 固定 21 个 `MotionTriggerKind`（导航 / 指针 / 手势 / 数据 / 控件 / 环境，空状态出现在 ADR-0177 追加）与 8 种 `MotionDriver`，由 App 定义语义与默认模板；全局与局部都只引用同一套触发器。
  - `MotionTargetScope` 五级优先级 `instance > anchor > role > surface > global`；`match`（如 `surface: dialog/popover/sheet/drawer/toast`）在同一作用域精确优先于通配；`MotionBinding.mode` 支持 `replace`（默认）与 `add`（下层在前叠层）；全局 / 减少动画优先级最高。
  - `MotionProgram` 支持最多 6 个 `MotionLayer` 组合，每层有白名单参数与归一化 `start/end` 时间窗口；程序支持档位、强度、时长、曲线、步进与侧边栏菜单形态；`ResolvedMotion` 统一解析层配方与进度。
  - `MotionProfile { programs, bindings }` 为唯一方案格式；主题写 `motionProfile` 补丁（`extends` 按程序 / 绑定合并），预设保存完整快照；`backgroundMotion` 仅作为环境程序参数。
- 内置方案 `builtinMotionProfile` 覆盖全部全局触发器与标准目标：首页卡片、四张单卡实例、三横线侧边栏、解析中卡片、推荐源点击、解析按钮、通用按钮与控件角色；推荐源点击默认飘雪并消费指针，全局点击默认烟花；内置预设「轻简」「灵动」提供完整快照。
- 界面重构：`MotionPresetPage` 管理全局触发器与预设；`MotionTargetsPage` 管理位置 / 角色目标与自定义程序库（覆盖 / 叠加 / 恢复默认 / 新建成品）；`MotionProgramEditorPage` 支持多效果层、参数步进、层时间窗口、重排、档位、强度、时长、曲线、步进与菜单形态；`MotionPreviewPage` 更新为当前主题 / 动画库试播。
- 明确不兼容：旧主题包 `motionEffects` / `motionClips` / `motionAssignments` / `motionBindings`、旧预设 JSON（无 `profile`）与旧已保存动画配置不再解析或迁移；仓库内置主题包与 `motion-presets/*.json` 已改写为新格式。
- 运行时补齐 `surface.close` 与 `surface.open` 独立程序（轻提示等），点击层按局部绑定消费指针、`add` 模式在本地叠加全局程序；更新测试、golden 与文档。

**后果**：全局与具体位置共用一套触发器 / 作用域 / 程序 / 绑定，组合能力与解析逻辑统一且可预测；用户可完整自定义多效果层程序与作用域绑定；旧动画配置需重写，不保留兼容层。


---

## ADR-0170 交互动画收成目录成品 + 事件白名单，用户只选成品；主题保留高级写法

**背景**：ADR-0169 统一了运行时模型，但把引擎维度直接暴露到用户配置：全局事件按驱动能力放行效果（`tab.switch` / `item.add` 可选粉碎、烟花等语义不合适组合），预设编辑要逐项设置档位、强度、时长、曲线、步进、层参数与层时间窗口，还要先维护「我的动画」程序库再绑定，位置页支持随意选择任意成品并叠加多层组合。反馈是操作过于复杂、多数参数难以感知，多效果现场组合实际价值很低。

**决定**：

- 用户配置层收成 **动画目录 + 事件白名单 + 选择表**：
  - App 内置目录成品 `builtinMotionPrograms`（如淡入淡出、上滑淡入、烟花、飘雪、呼吸、无动效），成品内部可组合效果层与参数，但只属于作者侧定义。
  - 每个全局条目（含 5 种浮层类型）声明语义白名单 `motionGlobalWhitelists` 与默认成品；白名单不再按驱动机械开放，排除不合适的语义组合；`none` 永远可选。
  - 特殊位置通过 `motionEventKey(trigger, match)` 继承所属事件白名单（含目标专属 `loading.loop`）；`canInherit` 目标可「跟随默认」（`inherit` 哨兵），不可继承目标有内置默认成品（首页卡片缩放、侧边栏左侧滑入滑出、解析中卡片呼吸、推荐源点击飘雪）。
  - 用户在全局事件与位置页只从白名单选一个成品，不提供多效果层拼装、程序编辑、程序库、「我的动画」、覆盖 / 叠加切换，也不暴露强度 / 曲线 / 步进 / 参数等旋钮；有效组合（如呼吸 + 边框流光）由 App 预先做成目录成品。
  - 预设 `MotionPreset` 改为选择表 `{ id, name, color, selections }`，用 `motionProfileFromSelections` 生成运行时方案；旧无 `selections` 的 `profile` 预设直接拒绝；仓库内置「轻简」「灵动」JSON 同步改为选择表。
- **主题高级写法保留**：`theme.json` 的 `motionProfile` 继续使用 `{ programs, bindings }`，支持自定义多层程序、作用域绑定与 `replace` / `add`；binding 的 `program` 可直接引用目录成品 id（如 `builtin.tap.snow`）或主题自定义 `theme.*` 程序。白名单只约束 App 内用户预设与位置选择，不限制主题高级绑定；主题自定义程序只在「主题默认」生效（按程序名显示），切换到自定义预设时预设选择表完整替换主题动效；从主题默认新建预设时，`motionSelectionsFromProfile` 保留白名单内的目录绑定，主题自定义程序对应条目回落内置默认。
- 界面与数据：`MotionPresetPage` 选择浮层只列事件白名单成品；`MotionTargetsPage` 只列目标白名单成品与「跟随默认」，删除「我的动画」区与程序编辑页（`MotionProgramEditorPage` 及其测试 / golden）；`MotionPreviewPage` 第二模式改为「动画目录」按事件白名单试播；`MotionScope` / 作用域解析 / 效果渲染器保持不变。AI 主题提示词同时列出目录白名单成品 id / 名称与完整高级程序格式。
- 明确不兼容：旧预设 `profile` 快照与旧已保存动画配置不迁移；内置主题包继续使用高级 `motionProfile` 格式（仍不读取旧 `motionEffects` / `motionClips` 等字段）；`docs/motion.md`、主题 / 测试 / 状态文档与内置预设 JSON、受影响 golden 同步更新。

**后果**：用户在每个事件 / 位置只面对少量语义合适的成品，配置路径从「建程序库 → 拼层调参 → 绑定」降为「选一个成品」；主题作者仍保留完整组合与参数能力，目录成品只对 App 内用户选择生效，避免主题包绕过白名单造成混乱。


---

## ADR-0171 交互动画由共享入口统一触发并加静态护栏，禁止页面绕过

**背景**：ADR-0169 / ADR-0170 统一了动画模型与用户选择方式，但事件触发仍分散在页面和组件里：部分视频底部面板直接调用 `showModalBottomSheet`，音乐面板 / 视频工具气泡使用 `OverlayPortal` 加手写动画，`action.success` / `action.fail`、选择与按压等事件只在少数或部分控件接入。用户选了某个事件的成品动画后，很多页面不会生效，且以后新增页面是否接入全靠记忆。

**决定**：

- **共享入口触发，页面只组合组件**：交互动画由 `lib/ui/` 的共享组件 / 标准入口统一触发：
  - 路由：`pixelRoute`；
  - 对话框 / 动作表 / 自定义底部面板 / 浮层 / 轻提示：`showPixelDialog`、`showPixelActionSheet`、`showPixelTabbedActionSheet`、新增通用 `showPixelSheet`、`showPixelPopover`、`showPixelPopoverMenu`、`showPixelColorPopover`、`showPixelToast`；
  - 自定义 `OverlayPortal` 浮层：新增 `MotionSurfaceTransition`，按 `surface.open/close` 与 `match`（sheet / popover）播完退场后通知宿主收起；音乐底部面板 / 歌词覆盖层和视频工具气泡改用它；
  - 按压：`PixelButton`、新增 `PixelPressable`（供图标键、方键、下拉入口、选择标签、列表行、菜单行、底部标签等复用），统一触发 `press` 与具名 `motionId`；
  - 选择：`PixelChoiceChip` 自带 `selection.change`（`PixelChipTabs` 去掉重复包装），`PixelTopTabs`、`PixelSegmented`、`PixelCheckbox`、`PixelColorOption` 同步；
  - 图片首帧：新增 `PixelImageReveal`，`PixelImage`、`PixelThumb`、视频缩略图、音乐封面、媒体查看器、视频库缩略图、主题预览共用 `asset.reveal`；
  - 结果反馈：`PixelMessageCard` 按 `kind` 自动触发 `action.success` / `action.fail` / `content.swap`，JSON 页移除重复包装；
  - 既有 `PixelProgressBar`、`PixelSkeleton` / `MotionLoop`、`PixelDrawer`、根层点击与拖拽 / 列表增删 / 时间窗包装保持不变。
- **禁止绕过**：`features/` 与 `app/` 不直接调用 `showDialog`、`showModalBottomSheet`、`showBottomSheet`、`showMenu`、`showGeneralDialog`、`showCupertinoModalPopup`、`showCupertinoDialog`、`MaterialPageRoute`、`PageRouteBuilder`、`SnackBar`；新增静态护栏 `test/widgets/motion_integration_test.dart` 扫描并失败。已有的 10 处视频 `showModalBottomSheet` 全部迁移到 `showPixelSheet`，视频工具气泡移除手写 `TweenAnimationBuilder`，音乐面板 / 歌词覆盖层通过 `MotionSurfaceTransition` 进入与退场。
- **文档规范**：`apps/flutter/AGENTS.md` 主题硬约束新增「交互动画接入」条目；`docs/motion.md` 新增「事件接入契约与覆盖保障」章节（原则、事件接入矩阵、目标位置、微观物理边界、新增页面 / 控件检查清单）；`docs/theme-rules.md` 与 `docs/theming.md` 检查清单同步；`docs/architecture.md` / `docs/status.md` / `docs/plan.md` / `docs/testing/core.md` / `docs/README.md` 更新；新增本 ADR。
- **边界**：视频 / 音频拖动、长按滑动手势、双指缩放、唱片旋转、歌词滚动等属于直接操作或播放器内部视觉，不映射为用户可配置事件，仍遵循主题 token 与减少动画；Toast 负责轻提示（`surface.toast`），不替代内联结果反馈（`action.success/fail`）；新共享入口必须补对应测试并同步本规范。

**后果**：配置的事件效果在同类交互上默认一致生效，新增页面用共享组件即可获得动画；绕过统一入口会在测试阶段失败。代价是页面不能再随手写 `showModalBottomSheet` / 手写浮层动画，必须先把通用结构放进 `ui/`，改动成本集中在共享层。


---

## ADR-0172 交互动画手感升级：M3 Expressive spring + 可拖拽底部面板

**背景**：ADR-0169 ~ 0171 已经统一动画模型、用户选择和共享入口，但运行时仍主要使用固定
`duration + Curve`：按压、面板、抽屉、轻提示都是曲线插值，没有弹簧的惯性、可打断和
速度接管；底部面板只能点击打开 / 关闭，不能跟手下拉。用户反馈动画“效果不咋样”，主要
是运动质感与手势连续性不足，而不是成品数量不够。

**决定**：

- 使用 `material_ui` 已自带的 Material 3 Expressive `Springs` token，不新增依赖：
  `MotionProgram` 增加可选 `springKey`，并支持 `standard*Spatial` / `expressive*Spatial`
  等官方弹簧名；旧程序的 `duration + curve` 继续有效。
- 运行时按场景使用弹簧：
  - `MotionPress` / `PixelPressable`：按压和松开用 `SpringSimulation`，从当前值和当前速度继续；
  - `MotionSurfaceTransition` / 音乐面板 / 视频工具气泡：进入 / 退场用弹簧，可中途反向；
  - `MotionAutoDismiss` / `MotionReplay` / `PixelDrawer`：开启 / 关闭或重播按弹簧推进；
  - 路由（`pixelRoute`、对话框、浮层、`showPixelSheet`）使用 `MotionSpringCurve` 把同一段
    M3 弹簧映射到 Flutter 路由进度；名义时长由 `SpringSimulation.isDone` 计算。
- 弹簧只允许位移、缩放、倾斜等空间属性 overshoot；透明度、尺寸与裁剪仍夹在 0..1，
  避免 Flutter `Opacity` / `SizeTransition` 断言。
- 新增 `PixelSheetDragSurface`：底部面板顶部可向下拖动，跟手累加；松手按屏幕高度 16%
  或向下速度 700 px/s 决定关闭；关闭前用弹簧落到屏幕底部；减少动画时直接关闭 / 复位。
  `showPixelSheet`、动作表 / 分组动作表、音乐播放器底部面板共用该拖拽层；暂不做
  滚动协调与 snap points。
- 内置目录的 `builtin.press*`、`builtin.sheet.slide`、`builtin.drawer.*`、
  `builtin.toast.slide`、`builtin.scale`、`builtin.enter.slideUp` /
  `builtin.exit.slideDown` 改用 M3 spring；用户预设仍是选择表，不暴露弹簧参数。
- 文档与测试同步：`motion_spring.dart` token 与 JSON 往返、弹簧按压 / 面板 / 拖拽测试；
  `docs/motion.md`、`theme-format.md`、`theme-pack.md`、`theme-rules.md`、
  `testing/core.md`、`architecture.md`、`status.md`、`plan.md` 与 AI 提示词更新。

**后续路线（明确记录，避免以后丢失）**：

1. **已完成（本轮）**：核心手感升级——M3 spring 按压、面板 / 抽屉 / 轻提示 / 路由
   弹簧，可拖拽底部面板。
2. **下一步**：页面空间关系——Shared Axis / Container Transform（优先首页卡片到模块页、
   设置二级页）；评估官方 `animations` 包，按依赖体积规则确认。
3. **再下一步**：选择器 / 导航 / 列表细节——Segmented / TopTabs / ChoiceChip / 底部导航
   的弹簧液态指示器、列表错峰进入、删除让位与重排连续性。
4. **可选视觉动效**：Rive / Lottie 概念验证，先用于空状态等少量场景；
   需先确认素材、native 体积与导出授权。

**后果**：高频按压和面板操作有物理回弹与手势连续性，减少动画与旧程序保持兼容；
所有弹簧参数集中在 M3 token，不在页面写死。代价是路由 / 面板过渡时长由弹簧落位计算，
新增测试需要覆盖中途反向、速度和减少动画分支。


---

## ADR-0173 页面转场 Shared Axis 与封面共享元素 Hero

**背景**：ADR-0172 已把按压、浮层、抽屉与路由接上 M3 弹簧，但所有页面仍统一使用垂直
`slideFade`（dx=0、dy=0.1），页面之间没有前后方向感；旧页面被新页面覆盖时保持静止，
没有空间连续性；列表封面点进详情也没有共享元素。

**决定**：

- **Shared Axis 横向转场**
  - 新增内置成品 `builtin.enter.sharedAxis`（横向推进）/ `builtin.exit.sharedAxis`
    （横向退回）：覆盖完整窗口的水平 `slideFade`（dx=0.08、dy=0）+ `standardDefaultSpatial`
    弹簧；设为 `route.enter` / `route.exit` 默认选择，并保留旧 `slideUp` / `slideDown`
    供旧预设兼容与主题改选。
  - `ResolvedMotion.sharedAxisDx` 是唯一判定：只有覆盖完整窗口且 `dx≠0`、`dy=0` 的
    `slideFade` 层触发共享轴；竖向、缩放、淡入淡出等程序保持原行为，主题可自行退出。
  - `buildMotionTransition` 增加 `secondaryAnimation`：新页从右带弹簧滑入并淡入，旧页
    向左错位 `-dx` 并淡出，返回时复位；减少动画时不产生 secondary 位移。
  - `pixelRoute` 改为 `PageRoute<T> with MaterialRouteTransitionMixin<T>`，使下层
    `pixelRoute` 与 `MaterialApp.home` 都能收到 `secondaryAnimation`；根页面通过
    `pixelPageTransitionsTheme()` 挂到 `ThemeData.pageTransitionsTheme`（`main.dart`）。
  - 新增 `springProgressReverse(raw) = 1 - springProgress(1 - raw)`，退出 / 收起方向
    （路由、弹窗 / 浮层、抽屉与三横线进度）从终点自然落回起点，避免正向弹簧曲线的
    缓尾拖到退场前半段；四套内置主题的 route 程序同步改为横向共享轴 + 不同距离 / 弹簧。
  - 主题模板 `motionProfilePatchFromTemplates` 支持 `params` 与 `spring` 字段。

- **共享元素 Hero（`PixelSharedThumb`）**
  - 新增 `lib/ui/components/pixel_shared_thumb.dart`：同 tag 的列表封面与详情封面用
    `Hero` 飞行；飞行样式取 `ThemeTokens`（底色 / 圆角 / 描边），图片沿用同一 URL /
    headers / cacheWidth；减少动画或无封面时退化为普通 `PixelThumb`；`features/` 与
    `app/` 禁止裸写 `Hero(`，由 `motion_integration_test` 扫描。
  - 先覆盖两对音乐封面：推荐歌单卡片 → 歌单详情头部、榜单卡片 → 榜单详情头部
    （tag 由 `music_hero_tags.dart` 统一生成，包含平台 sourceId 与条目 id）。
  - 不做全页 Container Transform：它会碰到 `PixelPage` 棋盘背景 / `CheckerBackground`
    与首页 PageView 模块切换，收益集中在第一帧而风险高；不做全屏播放器封面 Hero：
    迷你播放条在 Navigator 之上的根级浮层，不在路由子树内，且经典唱机封面位于旋转唱片中。

**后续路线（保持顺序）**：

1. ~~核心手感升级~~（ADR-0172 完成）。
2. ~~页面转场与共享元素~~（本轮完成：Shared Axis 横向转场 + 歌单 / 榜单封面 Hero）。
3. **下一步**：选择器与导航细节——`PixelSegmented` / `PixelTopTabs` / `PixelChoiceChip` /
   底部导航的滑动指示器、列表错峰进入、删除让位与重排连续性。
4. **可选**：Rive / Lottie 视觉动效概念验证，先用于空状态 / 引导 / 庆祝；先评估素材、
   native 体积与导出授权。

**后果**：所有 `pixelRoute` 页面默认获得前后方向与旧页联动，推入二级页时根页面也一起
错位淡出；减少动画与主题改选仍完全可控；没有新增依赖。`pixelRoute` 的路由类型从
`PageRouteBuilder` 改为 `MaterialRouteTransitionMixin` 路由，路由时长仍取主题弹簧名义
落位时长；共享封面以列表/详情封面 URL 非空为前提，网络封面失败时两端都显示占位图标。


---

## ADR-0174 选择器滑动指示器与列表错峰 / 删除连续性

**背景**：ADR-0173 已完成页面方向感与封面共享元素，但控件内部仍是“即时换色”：
`PixelTopTabs` 的每 tab 下划线各自从 0 长大，`PixelSegmented` 的选中底色直接跳到新格；
列表首屏一次性出现，删除项在淡出 / 溶解等方案下要先等动画结束再跳掉整段空位。

**决定**：

- **滑动指示器**：`PixelTopTabs` 与 `PixelSegmented` 改为一条共享指示器。
  - 位置取 tab / 格子的实际布局矩形（`GlobalKey` + `RenderBox` 测量），不要在页面里
    按固定宽度计算；`PixelSegmented` 静止时用格子矩形插值，保证像素对齐。
  - 切换用 M3 `Springs.standardFastSpatial`，支持中途改目标；减少动画直接落位。
  - 顶部 tab 保留“选中项占指示器宽度、未选中项收起”的占位，静止外观与旧版一致；
    分段控件端头圆角贴合外框。`selection.change` 仍负责内容反馈，指示器不新增触发器，
    也不进入用户预设。
- **列表首屏错峰**：新增 `PixelListReveal`。
  - 按索引延迟播放 `item.add` 程序，延迟步长取 `t.motion.fast / 4`，只作用于前 8 项；
    后续追加 / 滚动加载 / 更靠后的项直接显示。
  - 减少动画、无方案或零时长时直接显示，不创建 ticker；页面不再自己写延迟定时器。
  - 首批接入书签（普通 / 搜索 / 管理）、下载历史、推荐歌单详情、榜单详情与本地歌单
    详情；列表项间距移入动画项内部，让入场 / 退场都包含间距。
- **删除连续性**：`PixelMotionExit` 在 `item.remove` 方案没有 `sizeFade` 层时额外包一层
  高度收拢（淡出 / 溶解 / 撕开 / 粉碎等），`sizeFade` 保持原样；避免退场结束后列表跳动。

**不做的部分**：底部 tab 仍是纯文字无指示器（现有设计），不改；Rive / Lottie 继续只做
可选视觉动效评估。全页 Container Transform 与全屏播放器共享元素仍按 ADR-0173 暂缓。

**后果**：指示器和列表入场都来自共享组件与主题 token，页面不再各自实现；`PixelListReveal`
需要按列表逐步接入，未接入的列表保持原有一次性出现；新增 `test/widgets/sliding_indicator_test.dart`
与 `test/widgets/list_reveal_test.dart` 覆盖滑动、错峰、减少动画与空位收拢。


---

## ADR-0175 共享轴去双层淡出与共享封面关闭图片入场

**背景**：真机浅色主题（主题默认动画）实测发现两类闪烁：

- 设置子页、下载任务 / 解析历史、JSON、书签等所有 `pixelRoute` 二级页进出时整屏闪一下；
- 歌单 / 榜单进入详情与返回列表时，封面图片闪一下。

原因是共享轴转场让旧页与新页同时做透明度动画，两层全屏半透明叠加时总不透明度不足 1，
透出窗口底色；Hero 飞行会移除并重新挂载两端封面，`PixelImage` 的 `asset.reveal` 在飞行
shuttle 与重挂时各重播一次淡入。

**决定**：

- 共享轴下 `secondaryAnimation` 只让旧页反向错位，不再叠加透明度；旧页保持不透明，
  透明度只由顶部进入 / 退出页面承担，保证任意时刻合成结果不透明。
- `PixelImage` / `PixelThumb` 增加 `reveal` 参数（默认 `true`）；`PixelSharedThumb` 的
  两端封面与 Hero `flightShuttleBuilder` 都使用 `reveal: false` 的静态图片，保留
  `gaplessPlayback`、缓存、headers 与占位 / 失败图标；普通列表图片仍保留首帧入场。

**后果**：页面转场不再透出底色，封面 Hero 起飞 / 落地与返回不再重播淡入；旧页视觉上
保持完整直到被新页覆盖，返回时直接露出并滑回原位。更新 `motion_integration_test`
（旧页不透明断言、共享封面与 shuttle 均为静态图片）与 `pixel_image_test`（`reveal`
开关），`PixelSharedThumb` 不再承担图片入场动画。

---

## ADR-0176 共享封面缓存统一、路由内迷你条与全屏音乐页保持系统栏

**背景**：真机（默认浅色主题、主题默认动画）复测仍有三处问题：

- 歌单 / 榜单详情进出时封面偶发闪烁或在飞行中消失：列表卡片与详情头部的 `cacheWidth` 不同（卡片按 `side`、详情按 `historyThumb * 2`），Hero shuttle 的 `ResizeImageKey` 不一致会重新下载解码并短暂显示占位；详情 `_load` 还会用接口返回的 `meta.coverUrl` 覆盖列表传入的封面 URL，可能在飞行期间换图。
- 歌单 / 榜单详情点迷你条进入全屏播放页，退出后迷你条要等全屏页退场结束、`PixelMediaStage` 销毁并经 post-frame 通知后才出现。
- 从首页 / 工具 / 设置 tab 进出全屏音乐页后底部栏变高卡顿：全屏页切 `immersiveSticky` / `edgeToEdge` 改变全局 `MediaQuery.padding.bottom`，`AppShell` 底部预留与 `PixelTabBar` 底部安全区随系统栏隐藏 / 恢复跳动。

**决定**：

- **共享封面统一缓存 key**：`musicHeroCoverCacheWidth(context)`（`historyThumb * 4 * dpr`）作为推荐歌单 / 榜单列表卡片、详情头部与 Hero shuttle 的统一 `cacheWidth`；两端同一 URL / headers / 解码宽度产生相同 `ImageProvider`，飞行直接命中已加载缓存。详情元数据刷新保留已有 `coverUrl`，只在原为空时补全。
- **迷你条进入路由内容**：`pixelRoute` 增加 `PixelRouteChromeScope` / `PixelRouteChromeBuilder` 与 `useRouteChrome`（默认 `true`）；`MusicOverlayHost` 提供 `MusicOverlayScope` 并在路由内容里渲染 `MusicRouteChrome`（浮动迷你条 + 底部安全留白 + 顶层路由为弹窗 / 底部动作表时隐藏）。根路由继续由 `AppShell` 渲染自己的迷你条；全屏舞台路由（`MusicPlayerPage`、整剧视频播放器）传 `useRouteChrome: false` 跳过。底层详情页的迷你条随路由退场自然露出，不盖在退场全屏页上，也不依赖舞台销毁；删除不再使用的 `MediaStageController` / `MediaStageScope`。
- **全屏音乐页保持 edge-to-edge**：`MusicPlayerPage` 只通过 `PlayerSystem.lockPortrait` / `restoreOrientation` 锁竖屏与退出恢复朝向，不再切换 `immersiveSticky` / `edgeToEdge`，底部安全区全程稳定，底栏高度不再跳变；视频播放器的沉浸式策略不变。

**后果**：封面 Hero 进出详情稳定复用缓存且不会被元数据换图打断；二级页迷你条即时出现且路由结构清晰；进出全屏音乐页不再改变底部安全区与底栏高度。测试补充两端 `cacheWidth` / provider 一致与封面 URL 保留、退场动画中底层迷你条立即可见、底栏高度 / 安全区稳定、音乐全屏页只锁竖屏不切沉浸式；更新 motion / 音乐播放器 / 架构 / 测试文档。

---

## ADR-0177 空状态视觉动效归入统一事件与目录成品

**背景**：上一轮先把音乐空状态的 Lottie 唱片做成独立演示卡与页面传入素材路径：
动画预览单列演示卡，`PixelEmptyState` 接收素材路径，音乐页面硬编码素材常量，
绕过了统一模型里「全局事件 / 特殊位置 / 目录成品 / 事件白名单」的分层。结果是
自定义动画看不到「空状态出现」、位置与控件无法单独覆盖音乐空状态，后续新增
空状态视觉动画仍要逐页改业务页面，也容易让主题或用户误以为素材可任意注入。

**决定**：

- **事件归类**：新增全局触发器 `empty.reveal`「空状态出现」（数据与内容 / replay），
  在 `motionGlobalTriggerEntries` 中成为第 28 个全局条目；全局默认 `builtin.none`，
  普通空状态保持静态图标。
- **特殊位置**：新增目标 `emptyMusic`「音乐空状态」（`MotionAnchorIds.musicEmpty` /
  `musicEmptyTarget`，`anchor:musicEmpty`），归属 `empty.reveal`，默认目录成品
  `builtin.empty.musicRecord`「唱片声波」，`canInherit: true`；可在位置与控件页改为
  跟随全局、其他白名单成品或无动效。
- **受控视觉成品**：新增 `MotionVisualKind`（`model/motion_visual.dart`），只保存内置
  视觉素材 key / 名称 / 本地路径（当前 `musicRecord` → `assets/motion/empty_music_record.json`）；
  `MotionProgram` 增加可选 `visual` 字段，JSON 只写枚举 key，非法值与任意文件路径忽略为
  null；`motionProgramCompatibleWithTrigger` 只允许视觉成品用于 `empty.reveal`。目录成品
  `builtin.empty.musicRecord` 只含 `visual`、不依赖效果层，`isNone` 为 false 但
  `hasLayerMotion` 为 false，避免为其额外创建图层 controller / ticker。
- **共享接入**：`PixelEmptyState` 改为解析 `empty.reveal` + 可选 `motionTarget`，移除原
  素材路径参数；音乐空状态页面统一传 `MotionAnchorIds.musicEmptyTarget`，普通空状态不传
  目标。视觉成品由 `PixelMotionVisual`（原独立素材封装更名）渲染，通用淡入 / 缩放 /
  上滑成品由 `MotionReplay(empty.reveal)` 播放；动画预览删除独立演示卡，在「动画目录 →
  空状态出现」和「位置与控件 → 音乐空状态」中按白名单试播。素材、组件与测试文件
  更名去掉旧称呼，文档统一使用「空状态出现 / 唱片声波 / 音乐空状态」。
- **自动扩展**：新增空状态视觉动画只需放入 `assets/motion/`、登记 `MotionVisualKind`
  枚举、添加带 `visual` 的目录成品并加入 `empty.reveal` 白名单（专属位置再加目标条目）；
  自动出现在自定义动画、位置与控件、动画预览、预设保存、AI 提示词与主题高级
  `motionProfile` 绑定；主题只能用目录 id 或受控枚举 key，不能注入文件路径。

**后果**：空状态动画与其余交互动画走同一事件 / 目标 / 目录 / 白名单链路，音乐空状态
可由用户单独配置，普通空状态默认不受影响；全局改成唱片声波时未覆盖的空状态会跟随。
减少动画仍只显示视觉静态首帧且不创建 ticker，素材失败回退占位图标，加载 / 错误 /
权限 / 登录等非内容空态保持原图标。仓库内置预设（轻简 / 灵动）与 `motion-presets/`
JSON 同步完整选择表；测试新增受控视觉 JSON 往返、主题导出、全局 / 位置切换、通用
入场与预览试播，golden 更新位置与控件页音乐空状态行。

---

## ADR-0178 底部面板滚动协调、可选多档位与高频列表错峰补齐

**背景**：`PixelSheetDragSurface` 之前只响应顶部拖拽手柄，长面板内部竖向滚动到顶后无法
继续下拉关闭；也没有半开 / 全开停靠档位。同时，顶部手柄此前放在 `Transform.translate`
外层，引入位移停靠后手柄会停在原位，不随可见面板顶边移动。此外，若干高频音乐与视频
二级列表尚未接入 `PixelListReveal`。

**决定**：

- **手柄跟随面板**：将 `pixel-sheet-drag-handle` 与内容 `Stack` 一起放入
  `Transform.translate` 内，保证任意停靠高度下都能直接从可见顶边继续拖动；渲染位移下限
  钳到 `>= 0`，避免弹簧过冲让底边离开屏幕下沿。
- **竖向滚动协调**：`PixelSheetDragSurface` 通过 `NotificationListener<ScrollNotification>`
  只监听用户手势发起（`dragDetails != null`）的竖向滚动，忽略横向滚动与
  `ReorderableListView` 长按重排 / 自动边缘滚。Android `ClampingScrollPhysics` 消费
  `OverscrollNotification`（`overscroll < 0`），iOS `BouncingScrollPhysics` 消费负向越界
  `ScrollUpdateNotification`，拉起时优先推回停靠点；`ScrollEndNotification` 统一落位判定。
- **可选 `snapPoints`**：`PixelSheetDragSurface` 与 `showPixelSheet` 增加可选升序
  `snapPoints` 与 `initialSnapIndex`（默认最高档），按实际渲染高度计算停靠位移，内容矮于
  目标档位时自动折叠为单档位；面板切换移除 `snapPoints` 时复位位移。不传时保持原有单档位
  行为。首批只在音乐「播放队列」（`[0.48, 0.72]`）与仿汽水「更多」（`[0.55, 0.84]`）开启
  双档位，默认全开；减少动画下直接落位或关闭、不残留 ticker。
- **高频列表错峰补齐**：在最近播放、已下载音乐、在线缓存、本地音乐分组详情以及视频收藏 /
  最近、视频搜索结果、视频缓存 7 个页面接入 `PixelListReveal`（外边距移入动画项内）；
  短固定入口卡片（如音乐「我的」四行入口）保持静态不加错峰。

**后果**：长面板内部滑到顶即可流畅联动下拉或吸附半开 / 全开，短动作表与重排手势不受影响，
新增 `test/widgets/pixel_sheet_drag_test.dart` 覆盖全部手势与边界分支；高频列表入场体验
更统一且减少动画下直接显示。全页 Container Transform 与全屏播放器共享元素仍保持暂缓。
