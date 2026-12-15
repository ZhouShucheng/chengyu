# UI 动画

动效层把「发生了什么」和「怎么演」分开：页面只触发事件或调用统一组件，
效果由当前主题的配方决定。所有事件定义、效果实现、配方解析与运行时都集中在
`lib/ui/motion/`；主题可以换白名单内的效果、调参数、设步进；不能注入动画代码。

## 1. 目录与分层

```text
① 逻辑层（features / components / primitives）
   只触发事件或调用动效组件，不写控制器、时长与曲线
② 动效层（lib/ui/motion/）
   events/    全部事件：驱动类型、默认配方、效果白名单
   effects/   全部效果：档位、参数白名单与夹取、渲染实现、星点
   recipe/    配方模型、解析、白名单校验
   runtime/   驱动组件与通用转场：范围、进度、按压、自动退场、拖拽抬起
③ 主题层（.tooltheme 的 motionEffects）
   事件 → 一条配方，导入即生效；白名单外的效果被拒绝
```

- 目录结构：

```text
lib/ui/motion/
  events/motion_event.dart           MotionEvent / MotionDriver / 事件白名单
  effects/motion_effect_kind.dart    效果词表、档位、参数白名单与夹取
  effects/motion_effect.dart         buildMotionEffect 与全部效果渲染
  effects/motion_starfield.dart      背景星点绘制
  recipe/motion_recipe.dart          MotionRecipe / 解析 / 白名单校验
  runtime/motion_scope.dart          减少动画与预览倍速
  runtime/motion_transition.dart     路由 / 弹窗 / 浮层转场
  runtime/motion_progress.dart       进度型事件驱动（进度条）
  runtime/motion_press.dart          状态型事件驱动（按钮按压）
  runtime/motion_auto_dismiss.dart   自动退场型（轻提示）
  runtime/motion_reorder.dart        手势型代理装饰（拖拽抬起）
```

- 页面只通过 `ui/ui.dart` 使用这些组件；组件不写死 `Duration`、曲线、效果代码。
- 新增一个效果：在 `effects/` 实现并登记效果词表 / 档位 / 参数 / 降级目标，加入需要它
  的事件白名单；预览页与主题解析自动识别。主题包仍然只能选用已有效果。

## 2. 驱动类型

事件定义带 `MotionDriver`，决定配方进度如何解释、由哪个运行时组件驱动：

| 驱动             | 含义            | 驱动组件                                                   |
| ---------------- | --------------- | ---------------------------------------------------------- |
| `enter` / `exit` | 进入 / 退出过渡 | `buildMotionTransition`、`PixelMotionExit`、`MotionReplay` |
| `replay`         | 原地重播一次    | `MotionReplay`、`MotionAutoDismiss`                        |
| `state`          | 按下 / 松开状态 | `MotionPress`                                              |
| `progress`       | 数值变化驱动    | `MotionProgress`                                           |
| `ambient`        | 持续环境动效    | `PixelStarfield`                                           |
| `gesture`        | 跟随手势进度    | `ReorderableListView.proxyDecorator` 适配器                |

## 3. 事件词表（共 20 个，全部已接入）

事件由 App 定义、固定枚举（`MotionEvent`）；主题只能映射已有事件，不能新增。
`motionEffects` 里出现未知事件键会被忽略。每个事件带效果白名单，主题写白名单外的
效果会被拒绝并回落到该事件的默认效果。

| 事件                | 含义       | 驱动     | 默认效果          | 默认时长 | 效果白名单           | 接入位置                                                 |
| ------------------- | ---------- | -------- | ----------------- | -------- | -------------------- | -------------------------------------------------------- |
| `pageEnter`         | 页面进入   | enter    | slideFade         | base     | 8 种过渡效果         | `pixelRoute` 正向                                        |
| `pageExit`          | 页面退出   | exit     | slideFade         | base     | 8 种过渡效果         | `pixelRoute` 反向                                        |
| `tabSwitch`         | Tab 切换   | replay   | fade              | fast     | 8 种过渡效果 + none  | `AppShell` 底部 tab 切换                                 |
| `dialogOpen`        | 弹窗打开   | enter    | scaleFade         | fast     | 8 种过渡效果         | `showPixelDialog` 打开                                   |
| `dialogClose`       | 弹窗关闭   | exit     | scaleFade         | fast     | 8 种过渡效果         | `showPixelDialog` 关闭                                   |
| `popoverOpen`       | 浮层打开   | enter    | scaleFade         | fast     | 8 种过渡效果         | `showPixelPopover` 打开                                  |
| `popoverClose`      | 浮层关闭   | exit     | scaleFade         | fast     | 8 种过渡效果         | `showPixelPopover` 关闭                                  |
| `sheetOpen`         | 动作表打开 | enter    | slideFade（dy=1） | base     | 8 种过渡效果         | `showPixelActionSheet` 打开                              |
| `sheetClose`        | 动作表关闭 | exit     | slideFade（dy=1） | base     | 8 种过渡效果         | `showPixelActionSheet` 关闭                              |
| `toastShow`         | 轻提示出现 | replay   | slideFade         | fast     | 8 种过渡效果 + none  | `showPixelToast` 进入与退出                              |
| `itemAdded`         | 列表项加入 | replay   | sizeFade          | fast     | 8 种过渡效果         | 书签列表新增条目                                         |
| `itemRemoved`       | 列表项删除 | exit     | sizeFade          | fast     | 8 种过渡效果         | 书签列表 / 搜索结果 / 回收站、解析历史清空、下载历史清空 |
| `contentSwap`       | 内容替换   | replay   | fade              | fast     | 8 种过渡效果         | 书签搜索 / 管理 / 排序切换、解析历史与下载任务空状态切换 |
| `submitSuccess`     | 提交成功   | replay   | fade              | fast     | 8 种过渡效果         | JSON 工具结果卡片出现                                    |
| `submitFail`        | 提交失败   | replay   | shake             | fast     | 8 种过渡效果         | JSON 错误卡片、账号资料 / 改密 / 登录注册错误提示        |
| `themeSwitch`       | 主题切换   | replay   | fade              | base     | 8 种过渡效果 + none  | 主题 id 变化时重播                                       |
| `progressUpdate`    | 进度变化   | progress | fill              | fast     | `fill`               | `PixelProgressBar` 进度驱动                              |
| `buttonPress`       | 按钮按压   | state    | press             | fast     | `press`              | `PixelButton` 按压 / 松开                                |
| `backgroundAmbient` | 背景动效   | ambient  | none              | base     | `starfield` / `none` | `CheckerBackground` 星点层                               |
| `reorderLift`       | 拖拽抬起   | gesture  | lift              | fast     | `lift`               | 书签拖拽排序代理装饰                                     |

说明：

- 「8 种过渡效果」= `fade` / `slideFade` / `scaleFade` / `sizeFade` / `split` /
  `shatter` / `dissolve` / `shake`。
- 删除类操作都采用「数据立即删除 + 删除前快照保留播完退场」：书签主列表（普通 /
  管理 / 搜索）、回收站单条与清空、解析历史清空、下载历史清空。后面的项随高度
  收缩让位；减少动画时立即完成。
- 轻提示走 Overlay + `toastShow` 配方，进入正向、退出反向、停留后自动退场，停留
  时长读 `motion.toast`；同一时间只保留一条。
- 底部动作表的默认配方用 `defaultParams: {dy: 1}` 从底部整屏滑入；主题改
  `params.dy` 可调整滑入距离。
- `themeSwitch` 在 `AppShell` 检测主题 id 变化时重播，不是颜色插值。
- `progressUpdate` 由数值变化驱动：新值按配方时长 / 曲线从当前显示进度过渡；减少动画
  时直接跳到新值。默认 `fill` 效果保持现有宽度填充；以后加 `runner`（小人跑）/
  `catRun`（小猫跑）只需实现进度型效果并加入此事件白名单。
- `buttonPress` 是状态型：按下播到 1，松开回到 0；当前白名单只有 `press`（轻微
  缩放），以后可扩展按压类效果。
- `backgroundAmbient` 的白名单允许 `starfield` 与 `none`。旧主题只写
  `backgroundMotion` 时内部视为 `backgroundAmbient: {effect: starfield}`；显式写
  `backgroundAmbient: {effect: none}` 可关闭星点。星点数量、颜色、漂移等参数仍由
  `backgroundMotion` 配置。
- `reorderLift` 只决定拖拽中被拖起项的外观；手势位移与列表让位由 Flutter
  `ReorderableList` 负责。

## 4. 效果词表与档位

| 效果        | 说明                         | 可覆盖参数（白名单）                                             | 柔和 / 标准 / 强硬                                | 降级目标 |
| ----------- | ---------------------------- | ---------------------------------------------------------------- | ------------------------------------------------- | -------- |
| `fade`      | 纯淡入淡出                   | 无                                                               | 相同                                              | fade     |
| `slideFade` | 淡入 + 位移                  | `dx` / `dy`（比例，-2..2）                                       | dy: 0.012 / 0.02 / 0.06                           | fade     |
| `scaleFade` | 淡入 + 缩放                  | `scale`（0.5..1.0）                                              | 0.99 / 0.98 / 0.93                                | fade     |
| `sizeFade`  | 高度收缩 + 淡出              | 无                                                               | 相同                                              | fade     |
| `split`     | 撕开：沿过中心直线分两半分开 | `angle`（-180..180）/ `gap`（0..1.5）/ `spin`（0..1）            | gap: 0.06 / 0.12 / 0.24，spin: 0.02 / 0.04 / 0.08 | sizeFade |
| `shatter`   | 粉碎：位图切片飞散、旋转淡出 | `cols`（2..8）/ `rows`（2..6）/ `spread`（0..4）/ `spin`（0..3） | 3×2 / 5×3 / 8×4，spread 0.6 / 1.0 / 1.5           | dissolve |
| `dissolve`  | 溶解：按固定随机顺序逐格消失 | `cols`（2..16）/ `rows`（2..12）                                 | 6×4 / 8×6 / 12×8                                  | sizeFade |
| `shake`     | 横向衰减抖动                 | `amplitude`（0..0.2，宽度比例）                                  | 0.015 / 0.035 / 0.06                              | fade     |
| `fill`      | 进度填充：按进度改变宽度     | 无                                                               | 相同                                              | fill     |
| `press`     | 按压：0→1 轻微缩小           | `scale`（0.85..1.0）                                             | 0.985 / 0.97 / 0.94                               | press    |
| `lift`      | 抬起：0→1 轻微放大           | `scale`（1.0..1.25）                                             | 1.02 / 1.04 / 1.08                                | lift     |
| `starfield` | 背景星点闪烁 / 漂移          | 无（参数读 `backgroundMotion`）                                  | —                                                 | none     |
| `none`      | 无动画（仅装饰事件）         | 无                                                               | —                                                 | none     |

- 别名：`slide` → `slideFade`、`scale` → `scaleFade`、`size` → `sizeFade`、
  `tear` → `split`、`progressFill` → `fill`、`stars` → `starfield`
- `params` 只接受当前效果白名单里的字段，其余静默忽略；数值越界会被夹到安全范围，
  整数参数（`cols` / `rows`）四舍五入
- 写了 `params` 时先取对应档位档位的默认参数，再用事件 `defaultParams` 与主题
  `params` 覆盖
- 每个效果声明降级目标（`MotionEffectKind.fallback`）。`shatter` 抓取位图失败
  或尚未完成时会自动退回淡出；`split` / `dissolve` 是纯裁剪与 widget 复制，无额外资源
- `shatter` 通过 `RepaintBoundary.toImage` 抓图后切片绘制；`t >= 1` 时始终显示原
  child，抓图在后台完成，不阻塞交互

## 5. 配方格式（`motionEffects`）

`theme.json` 顶层可选的 `motionEffects` 段，`motion` 段继续管基础时长与曲线，
两者互不影响。`theme.json` 版本号不变：旧包没有新事件时用默认配方，新包给旧版
App 时旧版忽略该段。

```json
"motionEffects": {
  "itemRemoved": {
    "effect": "shatter",
    "tier": "strong",
    "params": { "cols": 6, "rows": 3, "spread": 1.2 }
  },
  "pageExit": {
    "effect": "split",
    "tier": "standard",
    "duration": 260,
    "params": { "angle": 0, "gap": 0.2 }
  },
  "contentSwap": { "effect": "dissolve", "tier": "soft", "steps": 8 },
  "progressUpdate": { "effect": "fill", "duration": 180 },
  "buttonPress": { "effect": "press", "tier": "strong" },
  "backgroundAmbient": { "effect": "starfield" },
  "reorderLift": { "effect": "lift", "tier": "soft" },
  "toastShow": { "effect": "none" }
}
```

字段规则：

- `effect`：效果名；未知名字、语义事件的 `none`、不在该事件白名单里的效果都会被拒绝
  并回落到该事件默认效果
- `tier`（档位）：`soft` / `default`（或 `standard`）/ `strong`；旧主题包里的 `preset` 字段仍可导入，重新导出时只写 `tier`
- `duration`：毫秒，0–2000；缺省按事件的默认时长（`motion.fast` 或 `motion.base`）
- `curve`：`motion` 支持的曲线名（`linear` / `easeOutCubic` / `easeOutBack` 等）
- `steps`：2–24 的整数；按帧量化进度（像素主题用 8 帧）
- `params`：当前效果的白名单参数，见上一节
- `extends`：按事件逐个合并，子主题写了的事件整条替换基础主题的同名条目，
  没写的事件继承基础主题
- 缺失事件回落内置默认配方；每个事件只有一条配方，不叠加多个动画

## 6. 语义 vs 表现

主题改「怎么演」，不改「演不演」；效果必须匹配事件白名单：

| 可主题化（表现）                                           | 不可主题化（语义）                                                                                     |
| ---------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| 白名单内效果选择、时长、曲线、步进帧数、方向、距离、透明度 | 页面进入、弹窗 / 浮层 / 动作表开关、列表增删、内容替换、提交结果、进度变化、按钮按压必须有反馈         |
| 各事件效果白名单内的参数与档位                             | 装饰类（`tabSwitch` / `toastShow` / `themeSwitch` / `backgroundAmbient`）可设 `none`，其余 `none` 被拒 |
| `extends` 的事件级覆盖                                     | 白名单外的效果（例如进度条写 `split`、按钮写 `shatter`）被拒绝                                         |
|                                                            | 主题注入任意代码 / 新效果类型（只能发版在 `effects/` 实现）                                            |

所有 App 自定义 UI 动画——页面 / 弹窗 / 浮层、列表增删、轻提示、提交反馈、
按钮按压、进度条、背景星点、拖拽抬起——都走同一套事件与白名单；Flutter 框架
自身的滚动物理与拖拽手势位移属于结构，不进入配方词表。要新增一种效果类型必须发版
在 `lib/ui/motion/effects/` 实现并登记到需要它的事件白名单。

## 7. 减少动画与预览

- 根节点 `main.dart` 用 `MotionScope` 包裹页面：`reduceMotion` 取
  「用户手动设置 > 系统 `MediaQuery.disableAnimations`」，为 true 时所有配方时长
  压到 0，转场、重播、删除、进度条、按压立即完成，星点保持静态
- 设置 → **UI 动画**（在「外观」标题上方）：`减少动画` 复选框默认跟随系统；
  手动勾选后以用户为准，可点「跟随系统」清除；设置持久化在 `themes.json`
  （v7 增加 `reduceMotion` 字段，null 表示跟随系统）
- 设置 → UI 动画 →「动画预览」：
  - 顶部（标题、选项、示例、摘要、慢速 0.5×）固定在页面上方，不随列表滚动；
    只有下方事件列表滚动。减少动画开启时仍显示提示
  - 顶部两个选项都列出全部 20 个事件；事件行不显示左侧播放图标，动画库行右侧箭头
    收起时向右、展开后向下
  - **当前主题**：每个事件只显示当前生效的那一条配方；点击按实际效果、档位与参数
    播放一次。被当前主题 `motionEffects` 显式覆盖的事件标「主题覆盖」
  - **动画库**：点击任意事件在本行下方先展开「档位」（柔和 / 标准 / 强硬，一行
    三个等宽按钮），再展开「动画效果」（该事件白名单内的可视效果，不含 `none`，
    一行两个等宽按钮）；点效果或切换档位立即试播，再次点事件收起。白名单外的
    效果不出现（例如进度条只有 `fill`，按钮只有 `press`）
  - 方向跟随事件（进入型从无到有、退出型从有到无），时长取事件默认档位
    （`fast` / `base`），曲线取主题标准曲线，保留事件自带默认参数（如动作表
    `dy = 1`），不读主题 `motionEffects` 配方
  - 示例区按驱动类型展示：普通事件用示例卡片，进度事件用进度条轨道，背景事件用
    星点示例
- 顶部摘要显示 `事件 · 效果 · 档位 · 时长 · [帧数] · 参数`
- 主题作者改 `motionEffects` 后在「当前主题」自查；想比较同一事件换成其他白名单
  效果用「动画库」试播；预览页也遵循减少动画开关

## 8. 内置主题

- 浅色 / 深色：使用默认平滑缓动配方
- 像素（深）/ 像素（浅）：`pageEnter`、`itemRemoved`、`toastShow` 覆盖 `steps: 8`，
  其余事件保持默认；演示离散帧步进与平滑缓动的差异

## 9. 测试

- `test/media/motion_recipe_test.dart`：默认配方、配方字段解析（含旧 `preset` 兼容导入并导出为 `tier`）、语义事件 `none`
  拒绝、装饰事件 `none` 允许、事件效果白名单与越界夹取、白名单外效果回落、进度 /
  按压 / 抬起 / 星点档位、步进量化、`extends` 合并、像素主题 8 帧、降级目标、
  20 个事件词表全部接入与白名单完整性
- `test/widgets/motion_runtime_test.dart`：`pixelRoute` 读取进出配方与时长、
  减少动画时长归零、`PixelMotionExit` 退场与立即完成、`MotionReplay` 重播、
  动作表读取 `sheetOpen` / `sheetClose` 配方、新效果渲染、轻提示进入与自动消失、
  进度条按 `progressUpdate` 配方过渡与减少动画跳转、按钮按压 `buttonPress` 配方、
  倍速换算
- `test/widgets/bookmarks_motion_test.dart`：书签加入按 `itemAdded` 入场、删除按
  `itemRemoved` 退场、回收站永久删除退场
- `test/widgets/motion_preview_test.dart`：当前主题列出全部 20 个事件并标出主题
  覆盖；顶部标题 / 示例 / 慢速固定只有事件列表滚动；动画库删除提示文案、无左侧
  图标、右侧箭头随展开切换、档位在效果上方且三档同行、效果两列排布、切换效果 /
  档位 / 事件并试播、收起；进度条白名单只显示 `fill`、按钮只显示 `press`、背景只
  显示 `starfield`；减少动画时不播放但仍可展开与切换选项
- `test/widgets/settings_page_test.dart`：UI 动画小节位置在「外观」上方、减少动画
  开关与恢复跟随系统、动画预览打开与试播事件
- `test/media/theme_controller_test.dart`：`reduceMotion` 持久化与恢复跟随系统、
  `backgroundMotion` 星点 token
- Golden 统一包在 `MotionScope(reduceMotion: true)` 下只拍静态帧，不锁动画中间帧；
  动画正确性由单测与预览页人工检查
