# UI 动画

动效层把「发生了什么」和「怎么演」分开：页面只触发事件或调用统一组件，
效果由当前主题的配方决定。所有事件定义、效果实现、配方解析与运行时都集中在
`lib/ui/motion/`；主题可以换白名单内的效果、调参数、设步进；不能注入动画代码。
在此基础上还有全局「自定义动画」预设：复制当前主题或已有预设的全部事件动画效果，
存成与主题无关的预设；每个主题分别记住自己绑定的预设——未绑定时跟随「主题默认」，手动切换
预设只绑定当前生效主题，切换主题（含默认日间 / 夜间与系统明暗）自动恢复该主题的绑定；
以及「特殊位置动画」：把首页卡片打开、解析中卡片循环、三横线侧边栏、按钮按下、推荐源点击等封装成整体动画，统一在
「应用位置」列表中给每个位置只选择一个成品，也可复制内置成品调参或从白名单效果拼装新成品。

动效分为两层，并遵循统一优先级：

- **事件动画**（`motionEffects` / `MotionEvent`）：描述「发生了什么」的全局语义方向与默认表现，例如所有屏幕点击默认烟花、所有列表删除默认收缩淡出。
- **特殊位置动画**（`motionClips` + `motionAssignments` / `motionBindings` / `MotionApplicationTarget`）：针对某个具体位置或控件绑定一个完整动画成品，例如「推荐源点击」默认飘雪。它只覆盖绑定位置，不影响同一事件在其他位置的表现。
- 优先级（从高到低）：**关闭 / 减少动画** ＞ **特殊位置绑定**（当前预设选择 ＞ 主题包选择 ＞ 位置内置默认成品）＞ **事件动画**（当前预设事件配方 ＞ 主题 `motionEffects` ＞ 内置默认配方）。全局屏幕点击烟花 + 推荐源点击飘雪时，点推荐源只显示飘雪，点其他位置才显示烟花。

## 1. 目录与分层

```text
① 逻辑层（features / components / primitives）
   只触发事件或调用动效组件，不写控制器、时长与曲线
② 动效层（lib/ui/motion/）
   events/    全部事件：驱动类型、默认配方、效果白名单
   effects/   全部效果：档位、参数白名单与夹取、渲染实现、星点、一次性粒子
   recipe/    配方模型、解析、白名单校验、整体动画成品与位置目标
   runtime/   驱动组件与通用转场：范围、进度、按压、自动退场、拖拽抬起、屏幕点击与点击反馈
③ 主题层（.tooltheme 的 motionEffects）
   事件 → 一条配方，导入即生效；白名单外的效果被拒绝
```

- 目录结构：

```text
lib/ui/motion/
  events/motion_driver.dart          MotionDriver 驱动类型
  events/motion_event.dart           MotionEvent 词表 / 事件白名单
  effects/motion_effect_kind.dart    效果词表、档位、参数白名单与夹取
  effects/motion_effect.dart         buildMotionEffect 与全部效果渲染
  effects/motion_particles.dart      一次性局部粒子：烟花 / 飘雪（Overlay 与全局点击共用）
  effects/motion_starfield.dart      环境背景层：星点 / 雨滴 / 光点
  preset/motion_preset.dart          全局自定义动画预设模型与配方快照
  recipe/built_in_motion_presets.dart 通用内置预设：轻简 / 灵动
  recipe/built_in_motion_clips.dart  内置整体动画成品（卡片打开 / 侧边栏各两套 + 解析中卡片四套 + 按钮按下三套 + 推荐源点击五套）
  recipe/motion_clip.dart            整体动画成品模型 / JSON 白名单校验（含 tapFeedback 点击反馈）
  recipe/motion_clip_targets.dart    统一「应用位置」目标注册表（卡片 / 侧边栏 / 解析中卡片 / 推荐源点击 / 按钮）
  recipe/motion_recipe.dart          MotionRecipe / 解析 / 白名单校验
  runtime/motion_scope.dart          减少动画与预览倍速
  runtime/motion_clip_runtime.dart   整体动画解析、层级渲染、控件绑定与时长
  runtime/motion_transition.dart     路由 / 弹窗 / 浮层转场
  runtime/motion_progress.dart       进度型事件驱动（进度条）
  runtime/motion_press.dart          状态型事件驱动（按钮按压）
  runtime/motion_auto_dismiss.dart   自动退场型（轻提示）
  runtime/motion_screen_tap.dart     全局「屏幕点击」事件层与 `MotionTapScope` 协调器
  runtime/motion_tap_feedback.dart   特殊位置点击反馈（推荐源点击 / 粒子覆盖层不裁切）
  runtime/motion_reorder.dart        手势型代理装饰（拖拽抬起）
```

- 页面只通过 `ui/ui.dart` 使用这些组件；组件不写死 `Duration`、曲线、效果代码。
- 新增一个效果：在 `effects/` 实现并登记效果词表 / 档位 / 参数 / 降级目标，加入需要它
  的事件白名单；预览页与主题解析自动识别。主题包仍然只能选用已有效果。

## 2. 驱动类型

事件定义带 `MotionDriver`，决定配方进度如何解释、由哪个运行时组件驱动：

| 驱动             | 含义            | 驱动组件                                                                         |
| ---------------- | --------------- | -------------------------------------------------------------------------------- |
| `enter` / `exit` | 进入 / 退出过渡 | `buildMotionTransition`、`PixelMotionExit`、`MotionReplay`                       |
| `replay`         | 原地重播一次    | `MotionReplay`、`MotionAutoDismiss`、`MotionScreenTapLayer`、`MotionTapFeedback` |
| `state`          | 按下 / 松开状态 | `MotionPress`                                                                    |
| `progress`       | 数值变化驱动    | `MotionProgress`                                                                 |
| `ambient`        | 持续环境动效    | `PixelStarfield`                                                                 |
| `gesture`        | 跟随手势进度    | `ReorderableListView.proxyDecorator` 适配器                                      |
| `loop`           | 循环等待动效    | `MotionLoop`（解析中卡片）                                                       |

## 3. 事件词表（共 27 个，全部已接入）

事件由 App 定义、固定枚举（`MotionEvent`）；主题只能映射已有事件，不能新增。
`motionEffects` 里出现未知事件键会被忽略。每个事件带效果白名单，主题写白名单外的
效果会被拒绝并回落到该事件的默认效果。

「核心 5 种」= `fade` / `slideFade` / `scaleFade` / `sizeFade` / `dissolve`，
进入与退出方向都能正确表现；`split` / `shatter` 只允许退出型事件，`shake` 只允许
`submitFail`，`none` 只允许装饰类事件。

| 事件                | 含义         | 驱动     | 默认效果           | 默认时长 | 效果白名单                                | 接入位置                                                 |
| ------------------- | ------------ | -------- | ------------------ | -------- | ----------------------------------------- | -------------------------------------------------------- |
| `pageEnter`         | 页面进入     | enter    | slideFade          | base     | 核心 5 种                                 | `pixelRoute` 正向                                        |
| `pageExit`          | 页面退出     | exit     | slideFade          | base     | 核心 5 种 + `split` / `shatter`           | `pixelRoute` 反向                                        |
| `tabSwitch`         | Tab 切换     | replay   | fade               | fast     | 核心 5 种 + `none`                        | `AppShell` 底部 tab 切换                                 |
| `dialogOpen`        | 弹窗打开     | enter    | scaleFade          | fast     | 核心 5 种                                 | `showPixelDialog` 打开                                   |
| `dialogClose`       | 弹窗关闭     | exit     | scaleFade          | fast     | 核心 5 种 + `split` / `shatter`           | `showPixelDialog` 关闭                                   |
| `popoverOpen`       | 浮层打开     | enter    | scaleFade          | fast     | 核心 5 种                                 | `showPixelPopover` 打开                                  |
| `popoverClose`      | 浮层关闭     | exit     | scaleFade          | fast     | 核心 5 种 + `split` / `shatter`           | `showPixelPopover` 关闭                                  |
| `sheetOpen`         | 动作表打开   | enter    | slideFade（dy=1）  | base     | 核心 5 种                                 | `showPixelActionSheet` 打开                              |
| `sheetClose`        | 动作表关闭   | exit     | slideFade（dy=1）  | base     | 核心 5 种 + `split` / `shatter`           | `showPixelActionSheet` 关闭                              |
| `drawerOpen`        | 侧边栏打开   | enter    | slideFade（dx=-1） | base     | 核心 5 种                                 | `PixelDrawer` + `AppShell` 菜单打开                      |
| `drawerClose`       | 侧边栏关闭   | exit     | slideFade（dx=-1） | base     | 核心 5 种 + `split` / `shatter`           | `PixelDrawer` + `AppShell` 菜单关闭 / 恢复三横线         |
| `toastShow`         | 轻提示出现   | replay   | slideFade          | fast     | 核心 5 种 + `none`                        | `showPixelToast` 进入与退出                              |
| `itemAdded`         | 列表项加入   | replay   | sizeFade           | fast     | 核心 5 种                                 | 书签列表新增条目                                         |
| `itemRemoved`       | 列表项删除   | exit     | sizeFade           | fast     | 核心 5 种 + `split` / `shatter`           | 书签列表 / 搜索结果 / 回收站、解析历史清空、下载历史清空 |
| `contentSwap`       | 内容替换     | replay   | fade               | fast     | 核心 5 种                                 | 书签搜索 / 管理 / 排序切换、解析历史与下载任务空状态切换 |
| `homeCardOpen`      | 首页卡片打开 | replay   | scaleFade          | base     | 核心 5 种                                 | `HomeHub` 首页卡片 / 模块标题打开对应模块页              |
| `submitSuccess`     | 提交成功     | replay   | fade               | fast     | 核心 5 种                                 | JSON 工具结果卡片出现                                    |
| `submitFail`        | 提交失败     | replay   | shake              | fast     | 核心 5 种 + `shake`                       | JSON 错误卡片、账号资料 / 改密 / 登录注册错误提示        |
| `themeSwitch`       | 主题切换     | replay   | fade               | base     | 核心 5 种 + `none`                        | 主题 id 变化时重播                                       |
| `progressUpdate`    | 进度变化     | progress | fill               | fast     | `fill` / `runner` / `blocks`              | `PixelProgressBar` 进度驱动                              |
| `buttonPress`       | 按钮按压     | state    | press              | fast     | `press` / `squish` / `sink`               | `PixelButton` 按压 / 松开                                |
| `screenTap`         | 屏幕点击     | replay   | fireworks          | 700/900  | `fireworks` / `snow` / `none`             | 根层 `MotionScreenTapLayer` 任意点击位置                 |
| `backgroundAmbient` | 背景动效     | ambient  | none               | base     | `starfield` / `rain` / `bubbles` / `none` | `CheckerBackground` 环境背景层                           |
| `reorderLift`       | 拖拽抬起     | gesture  | lift               | fast     | `lift` / `tilt` / `hover`                 | 书签拖拽排序代理装饰                                     |
| `selectionToggle`   | 选项切换     | replay   | pop                | fast     | `pop` / `fade` / `scaleFade`              | 复选框、分段选项、颜色选项切换                           |
| `imageReveal`       | 图片出现     | replay   | fade               | fast     | `fade` / `scaleFade` / `dissolve`         | `PixelImage` / `PixelThumb` 图片帧加载完成               |
| `reorderSettle`     | 拖拽落下     | replay   | pop                | fast     | `pop` / `fade` / `scaleFade`              | 书签拖拽排序松手落位                                     |

说明：

- 删除类操作都采用「数据立即删除 + 删除前快照保留播完退场」：书签主列表（普通 /
  管理 / 搜索）、回收站单条与清空、解析历史清空、下载历史清空。后面的项随高度
  收缩让位；减少动画时立即完成。
- 轻提示走 `PixelToast` 原子组件 + Overlay `showPixelToast`，默认读取 `toastShow` 配方：
  进入正向、退出反向、停留后自动退场，停留时长读 `motion.toast`；可用
  `PixelToastAnimation` 覆盖配方或停留时长，仍受 `MotionScope` 减少动画与倍速约束；
  同一时间只保留一条。有锚点时贴近操作行显示，无锚点或锚点失效回落底部。
- 底部动作表的默认配方用 `defaultParams: {dy: 1}` 从底部整屏滑入；主题改
  `params.dy` 可调整滑入距离。
- 侧边栏的默认配方用 `defaultParams: {dx: -1, dy: 0}` 从左侧整屏滑入，打开时
  顶部三横线收拢成关闭 X 并过渡到强调色；关闭按反向恢复三横线。
- 首页卡片打开模块时先由 `MotionPress` 按 `buttonPress` 配方按压回弹，再由
  `homeCardOpen` 按 `scaleFade`（标准档约 0.90 → 1）缩放淡入目标模块页。
- `themeSwitch` 在 `AppShell` 检测主题 id 变化时重播，不是颜色插值。
- `progressUpdate` 由数值变化驱动：新值按配方时长 / 曲线从当前显示进度过渡；减少动画
  时直接跳到新值。`runner` 画像素小人沿进度条跑，`blocks` 按分段块点亮；以后加
  `catRun` 只需实现进度型效果并加入此事件白名单。
- `buttonPress` 是状态型：按下播到 1，松开回到 0；`press` 轻微缩小，`squish`
  横向压宽纵向压矮，`sink` 向下位移并轻微缩小。
- `screenTap` 是全局屏幕点击事件：根层 `MotionScreenTapLayer` 位于 `MaterialApp.builder` 的 `MotionScope`
  之下并包住整个 Navigator，监听主指针按下 / 抬起并在未超过触摸阈值的短点击位置播放一次当前配方的
  一次性粒子（默认 `fireworks` 烟花）。拖动、长按超过系统长按阈值（`kLongPressTimeout`）、次要鼠标按键不触发；覆盖所有路由、
  弹窗与浮层；减少动画时不播放。白名单允许 `fireworks` / `snow` / `none`，默认时长 700ms（烟花）/
  900ms（飘雪），主题或预设显式写 `duration` 时以配置为准。点击特殊位置（如推荐源点击）时由
  `MotionTapScope` 标记该指针已消费，根层跳过 `screenTap`，保证特殊位置覆盖事件动画。
- `backgroundAmbient` 的白名单允许 `starfield` / `rain` / `bubbles` / `none`。旧主题只写
  `backgroundMotion` 时内部视为 `backgroundAmbient: {effect: starfield}`；显式写
  `backgroundAmbient: {effect: none}` 可关闭背景。粒子数量、颜色、速度、漂移等参数
  仍由 `backgroundMotion` 配置，三种效果共用。
- `reorderLift` 只决定拖拽中被拖起项的外观（`lift` 放大、`tilt` 放大 + 倾斜、
  `hover` 放大 + 上浮）；手势位移与列表让位由 Flutter `ReorderableList` 负责。
- `selectionToggle` 在复选框 / 分段 / 颜色选项选中态变化时原地重播一次；`pop` 首尾
  保持完整，只在中间轻微放大回弹。
- `imageReveal` 在图片首帧加载完成时播放一次；不会替换加载占位与失败图标。
- `reorderSettle` 在书签拖拽松手落位后对被落下项重播一次。

## 4. 效果词表与档位

统一方向约定：`0` = 消失 / 初始状态，`1` = 完整 / 静止状态。进入与重播从 `0 → 1`，
退出从 `1 → 0`（页面 / 弹窗反向转场、列表退场）；`split` / `shatter` 按此约定实现，
退出时真正撕开 / 粉碎，末帧不闪回。`shake` / `pop` 在 0 和 1 都保持完整，适合重播
反馈；进度 / 状态 / 手势 / 环境效果由各自驱动组件传入进度。

| 效果          | 说明                                                     | 可覆盖参数（白名单）                                                                   | 柔和 / 标准 / 强硬                                | 降级目标  | 驱动                  |
| ------------- | -------------------------------------------------------- | -------------------------------------------------------------------------------------- | ------------------------------------------------- | --------- | --------------------- |
| `fade`        | 纯淡入淡出                                               | 无                                                                                     | 相同                                              | fade      | 过渡 / 重播           |
| `slideFade`   | 淡入 + 位移                                              | `dx` / `dy`（比例，-2..2）                                                             | dy: 0.04 / 0.10 / 0.22                            | fade      | 过渡 / 重播           |
| `scaleFade`   | 淡入 + 缩放                                              | `scale`（0.5..1.0）                                                                    | 0.96 / 0.90 / 0.80                                | fade      | 过渡 / 重播           |
| `sizeFade`    | 高度收缩 + 淡出                                          | 无                                                                                     | 相同                                              | fade      | 过渡 / 重播           |
| `split`       | 撕开：沿过中心直线分两半分开                             | `angle`（-180..180）/ `gap`（0..1.5）/ `spin`（0..1），只用退出事件                    | gap: 0.06 / 0.12 / 0.24，spin: 0.02 / 0.04 / 0.08 | sizeFade  | 过渡                  |
| `shatter`     | 粉碎：位图切片飞散、旋转淡出                             | `cols`（2..8）/ `rows`（2..6）/ `spread`（0..4）/ `spin`（0..3），只用退出事件         | 3×2 / 5×3 / 8×4，spread 0.6 / 1.0 / 1.5           | dissolve  | 过渡                  |
| `dissolve`    | 溶解：按固定随机顺序逐格消失                             | `cols`（2..16）/ `rows`（2..12）                                                       | 6×4 / 8×6 / 12×8                                  | sizeFade  | 过渡 / 重播           |
| `shake`       | 横向衰减抖动                                             | `amplitude`（0..0.2，宽度比例）                                                        | 0.015 / 0.035 / 0.06                              | fade      | 重播（仅 submitFail） |
| `fill`        | 进度填充：按进度改变宽度                                 | 无                                                                                     | 相同                                              | fill      | progress              |
| `runner`      | 小人跑：进度头部画像素小人                               | `bounce`（0..1）                                                                       | 0.4 / 0.7 / 1.0                                   | fill      | progress              |
| `blocks`      | 分段填充：按进度逐块点亮                                 | `cols`（4..24）                                                                        | 8 / 12 / 16                                       | fill      | progress              |
| `press`       | 按压：0→1 轻微缩小                                       | `scale`（0.85..1.0）                                                                   | 0.985 / 0.97 / 0.94                               | press     | state                 |
| `squish`      | 压扁：横宽纵矮                                           | `stretch`（0..0.25）                                                                   | 0.06 / 0.12 / 0.20                                | press     | state                 |
| `sink`        | 下沉：向下位移 + 轻微缩小                                | `depth`（0..0.15）                                                                     | 0.02 / 0.05 / 0.08                                | press     | state                 |
| `lift`        | 抬起：0→1 轻微放大                                       | `scale`（1.0..1.25）                                                                   | 1.02 / 1.04 / 1.08                                | lift      | gesture               |
| `tilt`        | 倾斜抬起：放大 + 倾斜                                    | `angle`（0..15）/ `scale`（1..1.15）                                                   | 2°+1.02 / 4°+1.04 / 7°+1.07                       | lift      | gesture               |
| `hover`       | 上浮抬起：放大 + 上移                                    | `rise`（0..0.25）/ `scale`（1..1.15）                                                  | 0.02+1.02 / 0.05+1.04 / 0.09+1.06                 | lift      | gesture               |
| `starfield`   | 背景星点闪烁 / 漂移                                      | 无（参数读 `backgroundMotion`）                                                        | —                                                 | none      | ambient               |
| `rain`        | 背景像素雨滴下落                                         | 无（参数读 `backgroundMotion`）                                                        | —                                                 | starfield | ambient               |
| `bubbles`     | 背景光点上浮                                             | 无（参数读 `backgroundMotion`）                                                        | —                                                 | starfield | ambient               |
| `fireworks`   | 烟花：一次性局部粒子向外绽放（围绕文字 / 点击点）        | `count`（4..32）/ `spread`（0.4..2.0）                                                 | 8+0.85 / 12+1.0 / 18+1.25                         | none      | replay                |
| `snow`        | 飘雪：一次性局部粒子缓降（围绕文字 / 点击点）            | `count`（4..32）/ `spread`（0.4..2.0）                                                 | 10+0.9 / 16+1.1 / 24+1.35                         | none      | replay                |
| `pop`         | 原地回弹一下（首尾保持完整）                             | `scale`（0..0.3）                                                                      | 0.04 / 0.08 / 0.14                                | fade      | replay                |
| `breathe`     | 呼吸：整体明暗缓慢起伏                                   | `depth`（0.05..0.85，透明度起伏幅度）                                                  | 0.32 / 0.55 / 0.72                                | none      | loop                  |
| `shimmer`     | 流光扫过：强调色光带横向扫过                             | `width`（0.1..0.8，带宽占卡片宽度比例）                                                | 0.20 / 0.30 / 0.42                                | none      | loop                  |
| `scan`        | 扫描线：强调色细线自上而下                               | `thickness`（0.02..0.25，线高占卡片高度比例）                                          | 0.03 / 0.06 / 0.10                                | none      | loop                  |
| `borderPulse` | 边框流光：强调色高亮段沿四边循环绕行，越靠近头部越粗越亮 | `length`（0.05..0.7，高亮占周长比例）/ `thickness`（1.5..6，峰值线宽相对主题边框倍率） | 0.22+2.8 / 0.32+3.8 / 0.44+5.0                    | none      | loop                  |
| `none`        | 无动画（仅装饰事件）                                     | 无                                                                                     | —                                                 | none      | 全部                  |

- 一次性局部粒子：`fireworks` / `snow` 与背景 `starfield` / `rain` / `bubbles` 不同，不读
  `backgroundMotion`、不持续铺满屏幕；由 `MotionParticleLayer` / `MotionParticlePainter` 绘制，颜色取当前
  主题 `colors.accent` / `colors.text`，粒子位置由进度与确定性散列推导，不改变布局、`IgnorePointer`
  不拦截点击。局部点击反馈通过 `OverlayPortal` 画在页面之上，不会被顶部控件裁切；全局屏幕点击画在根层
  全屏 `Stack` 中。未显式写时长时 `fireworks` 默认 700ms、`snow` 默认 900ms；减少动画时跳过不绘制。
- 别名：`slide` → `slideFade`、`scale` → `scaleFade`、`size` → `sizeFade`、
  `tear` → `split`、`progressFill` → `fill`、`stars` → `starfield`、
  `progressRunner` → `runner`、`progressBlocks` → `blocks`、`breathing` → `breathe`、
  `borderGlow` / `borderFlow` → `borderPulse`
- 循环效果（`breathe` / `shimmer` / `scan` / `borderPulse`）按周期进度渲染：首尾 `0` / `1`
  保持同一形态，由 `MotionLoop` 重复播放，只允许出现在 `parsingCard` 解析中卡片成品里；
  不加入 27 个事件的效果白名单
- 每个效果声明 `motionEffectDrivers`（可服务的驱动类型）；事件白名单只能包含匹配
  该事件驱动的效果，并由单元测试强制校验
- `params` 只接受当前效果白名单里的字段，其余静默忽略；数值越界会被夹到安全范围，
  整数参数（`cols` / `rows`）四舍五入
- 写了 `params` 时先取对应档位的默认参数，再用事件 `defaultParams` 与主题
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
  "screenTap": { "effect": "fireworks", "tier": "standard" },
  "backgroundAmbient": { "effect": "starfield" },
  "reorderLift": { "effect": "lift", "tier": "soft" },
  "toastShow": { "effect": "none" }
}
```

字段规则：

- `effect`：效果名；未知名字、语义事件的 `none`、不在该事件白名单里的效果都会被拒绝
  并回落到该事件默认效果
- `tier`（档位）：`soft` / `default`（或 `standard`）/ `strong`；旧主题包里的 `preset` 字段仍可导入，重新导出时只写 `tier`
- `duration`：毫秒，0–2000；缺省按事件的默认时长（`motion.fast` 或 `motion.base`；一次性粒子
  `fireworks` / `snow` 缺省分别为 700ms / 900ms，不受 `fast` / `base` 截短）
- `curve`：`motion` 支持的曲线名（`linear` / `easeOutCubic` / `easeOutBack` 等）
- `steps`：2–24 的整数；按帧量化进度（主题包可选，内置主题不使用）
- `params`：当前效果的白名单参数，见上一节
- `extends`：按事件逐个合并，子主题写了的事件整条替换基础主题的同名条目，
  没写的事件继承基础主题
- 缺失事件回落内置默认配方；每个事件只有一条配方，不叠加多个动画

### 整体动画成品（`motionClips`）

「一个应用位置只选一个完整动画」，内部可协同多个元素，不把轨道暴露给用户：

- 统一 `应用位置` 列表（`motionApplicationTargets`）：`首页卡片打开（默认）`、四张
  `首页卡片 · 解析 / 音乐 / 记账 / 笔记`、`三横线侧边栏`、`解析中卡片`、`推荐源点击`、
  `解析页 · 解析按钮`、`通用按钮`；操作与卡片选择写入 `assignments`（默认卡片 `homeCardOpen`，
  单张卡片 `homeCardOpen.<id>`，侧边栏 `drawerToggle`，解析中卡片 `parseLoading`，推荐源点击
  `recommendSourceTap`），按钮选择写入 `bindings`（`parse.submit` / `any.button`）
- 播放方式 / 成品范围 `scope`：
  - `cardOpen` 卡片打开：主体 `layers[]` 管目标页面进入（1–4 层），`cardLayers[]`
    管卡片自身按下动作（1–2 层；旧预设允许为空兼容回落）；内置两套都包含卡片按压 +
    页面进入：`builtin-enter-pop`「弹起缩放」（`press` + `scaleFade`）、
    `builtin-enter-slide`「上滑淡入」（`press` + `slideFade`）
  - `parsingCard` 解析中卡片：主体 `layers[]` 管等待解析时的持续循环效果（1–4 层，无卡片
    按下与菜单变形；只允许 `breathe` / `borderPulse` / `shimmer` / `scan`，可同时组合）；
    内置四套：`builtin-loading-breathe`「呼吸」（默认，`breathe` + `borderPulse` 边框流光，
    2200ms）、`builtin-loading-border`「边框流光」（2600ms）、`builtin-loading-shimmer`
    「流光扫过」（2200ms）、`builtin-loading-scan`「扫描线」（1300ms）；边框流光按圆角矩形
    真实弧长匀速移动并精确采样四角与循环接缝
  - `drawer` 侧边栏开关：`layers[]` 管抽屉面板，`menuMorph` 管三横线形态（`foldX` /
    `staggerFold`）；内置 `builtin-drawer-fold-x`「三线收拢成 X」与
    `builtin-drawer-stagger`「三线错峰折叠」（滑入 + 缩放淡入 + 错峰折叠）
  - `control` 按钮按下：只允许 `press` / `squish` / `sink`，内置「按压 / 压扁 / 下沉」；
    具名按钮优先绑定，未绑定回落 `any.button`，再回落 `buttonPress` 事件配方
  - `tapFeedback` 点击反馈（当前用于「推荐源点击」）：只允许 `fireworks` / `snow` / `pop` / `none`，
    支持多效果叠加（例如飘雪 + 回弹、烟花 + 回弹）；内置五套：`builtin-tap-snow`「飘雪」（默认，
    900ms）、`builtin-tap-fireworks`「烟花」（700ms）、`builtin-tap-snow-pop`「飘雪回弹」（900ms）、
    `builtin-tap-fireworks-pop`「烟花回弹」（700ms）、`builtin-tap-none`「无动效」（0ms）；
    推荐源点击时由 `MotionTapFeedback` 在文字周围播放粒子覆盖层（`OverlayPortal`，不被头部裁切、
    不拦截点击）并把 `pop` 等变换层叠加到文字上；该位置未显式选择时固定回落内置「飘雪」，
    **不读取 `screenTap` 事件配方**，因此修改全局屏幕点击不会改变推荐源点击
- 成品结构：`scope` + 白名单主体 `layers[]`（1–4 层）+ `cardOpen` 的 `cardLayers[]`
  （1–2 层，旧预设允许为空兼容回落）+ `tier`（档位）+ `strength`（0.75 / 1.0 / 1.25
  强度倍率）+ `duration`（0–6000 毫秒）+ `curve` + 可选 `steps`；`drawer` 额外带 `menuMorph`。
  旧版 `"scope": "enter"` 按 `cardOpen` 读取并保留空 `cardLayers`，兼容已保存预设
- 首页卡片打开实际行为：
  - 点击卡片时，卡片自身按下动作取该卡片生效成品的 `cardLayers`（旧预设为空才回落默认按钮按下；
    编辑器保存的卡片打开成品至少含 1 个卡片动作）；
  - 页面切换时，目标模块页按同一成品的 `layers` 进入；
  - 卡片行单独覆盖（`homeCardOpen.<id>`）只影响该卡片的完整打开过程，其他卡片继续跟随
    `首页卡片打开（默认）`；顶部标题切换使用默认成品
- 解析中卡片实际行为：
  - 解析进行中显示通用结果卡轮廓（`MediaResultSkeleton` + `PixelSkeleton` 包裹整张卡片），
    由 `MotionLoop` 按 `parseLoading` 生效成品持续循环播放，直到轮廓从树上移除；默认「呼吸」
    为整卡明暗呼吸 + 强调色高亮沿卡片边框循环绕行（越靠近头部越粗越亮），可在特殊位置动画里
    切换「边框流光」/「流光扫过」/「扫描线」或自建循环拼装；特殊位置页 / 编辑页预览播一个周期
  - 解析成功时轮廓替换为正式 `MediaResultCard` 并立即显示（正式结果卡不播放入场动画）；
    解析失败 / 取消时移除轮廓并停止循环
  - 开启减少动画时时长为 0，轮廓直接静态展示
- 组合方式：
  - 应用位置行的「新建拼装」默认复制该位置当前生效成品（未绑定按钮用范围默认模板），
    生成新 id / 名称并进入编辑页，保存后加入「我的拼装」并绑定该位置，原成品不变；
    右上角「新建拼装」用于不绑定位置的独立创建；「我的拼装」仍支持编辑 / 复制 / 删除
  - 编辑器按组件动画从白名单多选组合：主体 1–4 层；卡片打开另有卡片按下 1–2 层；
    每组至少保留 1 个效果，只选中一个时再点它保持选中，不能清空；可调档位、强度、时长、
    曲线与菜单变形
- 应用与回退：
  - 主题默认 / 通用内置预设下「特殊位置动画」只读可试播；自定义预设编辑态可「新建拼装」、
    调参、选择应用位置与删除，保存后随预设文件落盘
  - 未显式选择时，卡片打开默认从 `homeCardOpen`、侧边栏从 `drawerOpen` 事件配方回落；
    与内置成品等价时映射为对应内置成品，否则显示为「当前事件配方」并可由新建拼装复制修改；
    解析中卡片未显式选择（或旧预设仍写着已移除的 `parseResult`）时固定回落内置
    `builtin-loading-breathe`「呼吸」；推荐源点击未显式选择时固定回落内置
    `builtin-tap-snow`「飘雪」，选「无动效」后点击不播放动画但该次点击仍被特殊位置消费，
    不会回落播放全局 `screenTap` 事件动画
  - 删除自定义成品会清理 `assignments` / `bindings` 引用，相关位置回落到默认；减少动画时
    整体动画与卡片按下时长归零
- 主题包可在 `theme.json` 写可选的 `motionClips` / `motionAssignments` / `motionBindings`，
  与 `motionEffects` 一起解析进 `AppMotion`；自定义预设文件同样保存 `clips` / `assignments` /
  `bindings`，旧预设缺省为空配置
- 侧边栏顶部菜单按钮按所选成品的 `menuMorph` 变化：`foldX` 上 / 下两条旋转收拢、中间线淡出成 X；
  `staggerFold` 上 / 下两条错峰收短、中间线伸长成强调色把手；遮罩与面板按成品曲线正向 / 反向播放

### 事件动画 vs 特殊位置动画：分层与优先级

两类动画分别回答「发生了什么」与「哪个具体位置用什么完整动画」：

| 维度         | 事件动画（`MotionEvent` / `motionEffects`）                                 | 特殊位置动画（`MotionClip` / `MotionApplicationTarget`）                                                          |
| ------------ | --------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------- |
| 作用范围     | 全局同类事件（所有页面 / 控件）                                             | 仅绑定的具体位置 / 控件（如首页卡片、侧边栏、解析中卡片、推荐源点击、按钮按下）                                   |
| 配置入口     | 自定义动画预设事件列表 / 主题包 `motionEffects` / 动画预览「动画库」        | 自定义动画 →「特殊位置动画」/ 主题包 `motionClips` + `motionAssignments` / `motionBindings`                       |
| 形态         | 单一效果配方（效果 + 档位 + 参数 + 时长 + 曲线 + 步进）                     | 完整成品：多效果层叠加（含粒子 + 变换 / 循环）、档位、强度、时长、曲线、卡片按下动作或菜单变形                    |
| 解析逻辑     | `motionRecipeFor`：当前预设事件配方 ＞ 主题 `motionEffects` ＞ 内置默认配方 | `effectiveOperationClip` / `bindingClipFor`：当前预设选择 ＞ 主题包选择 ＞ 位置内置默认（部分位置可回落事件配方） |
| 未显式选择时 | 回落内置默认配方                                                            | 卡片 / 侧边栏 / 按钮映射事件配方等价内置成品；解析中卡片固定「呼吸」、推荐源点击固定「飘雪」，不读事件配方        |

**唯一优先级顺序（从高到低）**：

1. **关闭 / 减少动画**：`reduceMotion = true`（用户关闭或系统移除动画）时所有事件与特殊位置动画时长归零、粒子不绘制。
2. **特殊位置绑定**：对绑定位置生效，覆盖同一位置上的事件动画。选择优先级为 **当前预设选择 ＞ 主题包 `motionAssignments` / `motionBindings` ＞ 位置内置默认**。
3. **事件动画**：未绑定特殊位置的交互使用；选择优先级为 **当前预设事件配方 ＞ 主题 `motionEffects` ＞ 内置默认配方**。

注意区分「同层选择优先级」（预设 ＞ 主题 ＞ 内置默认）与「位置覆盖事件优先级」（特殊位置绑定高于事件动画）。
特殊位置只覆盖它绑定的位置，不影响同一事件在其他位置的表现。覆盖示例：

| 全局事件 `screenTap` | 特殊位置「推荐源点击」 | 点击推荐源文字                               | 点击其他位置      |
| -------------------- | ---------------------- | -------------------------------------------- | ----------------- |
| `fireworks`（默认）  | 未选择（默认飘雪）     | 只播放飘雪，不叠烟花                         | 播放烟花          |
| `fireworks`          | 烟花回弹               | 烟花 + 回弹                                  | 只播放烟花        |
| `fireworks`          | 无动效                 | 无动效（该次点击被特殊位置消费，不回落烟花） | 播放烟花          |
| `snow` / `none`      | 未选择（默认飘雪）     | 仍播放飘雪                                   | 播放飘雪 / 无动效 |

实现上，点击特殊位置时 `MotionTapFeedback` 在指针按下阶段通过 `MotionTapScope` 向根层
`MotionTapCoordinator` 登记该 pointer 已由特殊位置处理；根层 `MotionScreenTapLayer` 在指针抬起时
跳过这个 pointer，因此同一次点击不会同时播特殊位置和全局屏幕点击动画。

## 6. 语义 vs 表现

主题改「怎么演」，不改「演不演」；效果必须匹配事件白名单：

| 可主题化（表现）                                           | 不可主题化（语义）                                                                                                   |
| ---------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| 白名单内效果选择、时长、曲线、步进帧数、方向、距离、透明度 | 页面进入、弹窗 / 浮层 / 动作表开关、列表增删、内容替换、提交结果、进度变化、按钮按压必须有反馈                       |
| 各事件效果白名单内的参数与档位、特殊位置成品选择与调参     | 装饰类（`tabSwitch` / `toastShow` / `themeSwitch` / `screenTap` / `backgroundAmbient`）可设 `none`，其余 `none` 被拒 |
| `extends` 的事件级覆盖                                     | 白名单外的效果（例如进度条写 `split`、按钮写 `shatter`）被拒绝                                                       |
|                                                            | 主题注入任意代码 / 新效果类型（只能发版在 `effects/` 实现）                                                          |

所有 App 自定义 UI 动画——页面 / 弹窗 / 浮层、列表增删、轻提示、提交反馈、
按钮按压、进度条、背景星点、拖拽抬起、屏幕点击与推荐源点击——都走同一套事件与白名单；Flutter 框架
自身的滚动物理与拖拽手势位移属于结构，不进入配方词表。要新增一种效果类型必须发版
在 `lib/ui/motion/effects/` 实现并登记到需要它的事件白名单。

## 7. 减少动画与预览

- 根节点 `main.dart` 用 `MotionScope` 包裹页面：`reduceMotion` 取
  「用户手动设置 > 系统 `MediaQuery.disableAnimations`」，为 true 时所有配方时长
  压到 0，转场、重播、删除、进度条、按压立即完成，星点保持静态，屏幕点击与特殊位置
  粒子不播放
- 设置 → **UI 动画**（在「外观」标题上方）：
  - `动画开关` 用三段选择 `跟随系统` / `开启` / `关闭`：跟随系统读 Android
    无障碍“移除动画”或动画缩放为 0；开启 = 正常播放动画（`reduceMotion = false`）；
    关闭 = 动效时长归零、背景静止（`reduceMotion = true`），对应
    `reduceMotionOverride` 的 false / true / null；设置持久化在 `themes.json`
    （v8；v7 起增加 `reduceMotion` 字段，null 表示跟随系统）
  - 底部同一行两个按钮：`自定义动画` / `动画预览`
- 设置 → UI 动画 →「动画预览」：
  - 顶部（标题、选项、示例、摘要、慢速 0.5×）固定在页面上方，不随列表滚动；
    只有下方事件列表滚动；未开启减少动画时不显示说明文字；示例卡片上下留白一致；
    慢速复选框下方留出间距，列表滚动时内容不会贴边被裁切。减少动画开启时仍显示提示
  - 顶部两个选项都列出全部 27 个事件；事件行不显示左侧播放图标，动画库行右侧箭头
    收起时向右、展开后向下
  - **当前主题**：每个事件只显示当前生效的那一条配方；点击按实际效果、档位与参数
    播放一次。被当前主题 `motionEffects` 显式覆盖的事件标「主题覆盖」
  - **动画库**：点击任意事件在本行下方先展开「档位」（柔和 / 标准 / 强硬，一行
    三个等宽按钮），再展开「动画效果」（该事件白名单内的可视效果，不含 `none`，
    一行两个等宽按钮）；点效果或切换档位立即试播，再次点事件收起。白名单外的
    效果不出现（例如进度条只有 `fill`，按钮只有 `press`）
  - 方向跟随事件（进入型从无到有、退出型从有到无），时长取事件默认档位
    （`fast` / `base`；一次性粒子 `fireworks` / `snow` 默认 700 / 900ms），曲线取主题
    标准曲线，保留事件自带默认参数（如动作表 `dy = 1`），不读主题 `motionEffects` 配方
  - 示例区按驱动类型展示：普通事件用示例卡片，进度事件用进度条轨道，背景事件用
    星点示例
- 顶部摘要显示 `事件 · 效果 · 档位 · 时长 · [帧数] · 参数`
- 主题作者改 `motionEffects` 后在「当前主题」自查；想比较同一事件换成其他白名单
  效果用「动画库」试播；预览页也遵循动画开关（关闭时不播放）
- 设置 → UI 动画 →「自定义动画」：
  - 预设顺序：第一项固定为只读的「主题默认」，随后是两个通用内置预设
    「轻简」「灵动」（代码内置、不可编辑 / 重命名 / 删除，仓库
    `apps/flutter/motion-presets/` 分别有 `轻简.json`、`灵动.json`），然后是全局
    自定义预设；通用内置预设同样按主题绑定持久化
  - 顶部胶囊预设最多两行：放不下时第二行最后变成「更多」，点击打开隐藏预设胶囊列表
    （自动换行，含 `＋ 自定义...`）。当前选中的预设始终保证可见；超出两行的部分收进
    「更多」
  - 非编辑状态：标题右侧常驻 `＋ 自定义`（复制当前选中预设的全部 27 个事件效果，
    生成未保存草稿并进入编辑）；选中自定义预设时旁边再显示编辑按钮。即使胶囊里的
    `＋ 自定义...` 被收进「更多」，标题入口仍始终可见
  - 切换预设立即对当前生效主题生效，并把该预设绑定到当前生效主题；下方事件列表只读，
    每个事件只显示当前效果 / 档位摘要（与「主题默认」一致），点击事件只预览
  - 点击编辑按钮进入草稿编辑，才显示
    `重命名 / 删除 / 保存 / 取消`，事件行切换为动画库样式：展开事件选档位与白名单效果。
    所有修改只改内存草稿并用于试播，不写入全局配置
  - 编辑期间「主题默认」与两个通用内置预设保持禁用，其余自定义预设和「更多」都可切换
    继续编辑；当前草稿有未保存修改时先确认「放弃未保存的修改？」，取消则留在原预设
  - 「更多」弹窗同样用胶囊自动换行，一行多个，保留 `＋ 自定义...` 和选中勾选；
    编辑状态下也正常工作
  - 自定义按钮 / 右上角 `+` / 「更多」里的自定义入口共用「新建动画预设」弹窗
    （复制当前预设的全部事件动画效果）；`保存` 后写入当前全局预设并绑定到当前生效主题，
    退出编辑；`取消` 或直接退出页面时先弹「保存预设？」确认（新建草稿始终确认，编辑已有
    预设仅在修改后确认；提供「继续编辑 / 不保存 / 保存」，保存成功才退出编辑或返回上一页，
    保存失败留在编辑态）；`重命名` 只改草稿名称，保存后才生效；`删除` 确认后立即删除并
    退出编辑，同时清理所有主题对它的绑定，受影响主题回到「主题默认」
  - 预设名称必须唯一：去空格后不能为空、不能重复（忽略大小写）、不能使用
    「主题默认」「轻简」「灵动」；重名提示保留在名称对话框内。旧版本的同名预设加载
    时自动追加 ` 2`、` 3` 后缀
  - 自定义预设与主题解绑，**一个预设一个文件**：`<support>/motion-presets/<id>.json`；
    状态文件 `<support>/motion-presets.json`（v3）保存 `bindings`（主题 id → 预设 id），
    没有条目的主题默认「主题默认」。首次安装所有内置主题都为「主题默认」；导入 / 新建 /
    覆盖主题后清除该主题绑定并选中该主题，因此动画预设立即回到「主题默认」。旧版 v2
    `selected` 升级时绑定到当前生效主题，其他主题默认「主题默认」；v1 内嵌 `presets`
    状态继续自动拆成独立文件。根节点把当前生效主题 id（含默认日夜 / 系统明暗解析）同步给
    `MotionPresetStore`，在主题安装 / 删除回调中清理对应绑定并更新当前主题；主题包本身
    不携带本机绑定；运行时由 `MotionScope.preset` 注入，
    `motionRecipeFor(context, event)` 统一解析（预设缺事件时回落主题默认配方）
  - 标题右侧还有「特殊位置动画」入口：打开特殊位置动画页（自定义预设选中时自动进入编辑态）；
    页内统一为「应用位置」列表（默认卡片打开 / 四张首页卡片 / 侧边栏 / 解析中卡片 / 推荐源点击 / 解析按钮 / 通用按钮），
    每行只显示当前选中的一个成品与「选择」按钮；「选择」贴着按钮弹出透明浮层（同层，当前页
    仍完整可见），浮层只列该位置可用的成品；点击选项选中后浮层不关闭，页面顶部预览立即切换
    播放，点击浮层外区域才关闭；行内「新建拼装」默认复制当前位置当前生效成品再调整（未绑定
    按钮用默认模板），也可用右上角「新建拼装」独立创建；下方「我的拼装」统一管理自定义
    拼装的编辑 / 复制 / 删除
  - 编辑当前 / 新建拼装共用的编辑页顶部固定显示当前草稿的预览舞台与摘要，右上角「预览」可
    重播；切换组件动画、效果、卡片动作、菜单变形、档位、强度、曲线或提交时长时自动按当前
    草稿重播，减少动画时不播放动效；卡片按下与页面进入等效果组保持多选组合，至少保留 1 个，
    只选中一个时再次点击不能取消选中
  - 优先级：关闭动画（`reduceMotion = true`） > 特殊位置绑定（当前预设 > 主题包 > 位置内置默认）
    > 事件动画（当前预设事件配方 > 主题 `motionEffects` > 内置默认配方）；「慢速 0.5×」只影响预览

## 8. 内置主题

- 浅色 / 深色 / 像素（深）/ 像素（浅）与仓库中的 `SVG 测试` 主题文件各带一套
  主题动画效果：
  - 浅色（清透）：页面 `fade`、删除 `dissolve`、拖拽 `hover`、进度 `fill`、按压 `press`
  - 深色（沉静流光）：页面 `slideFade`、删除 `dissolve` 强硬、进度 `blocks`、按压 `sink`
  - 像素（深）（街机）：删除 `split`、进度 `runner`、按压 `squish`、拖拽 `tilt`
  - 像素（浅）（纸艺）：页面 `scaleFade`、进度 `blocks`、按压 `sink`、拖拽 `hover`、删除 `dissolve`
  - SVG 测试（极光）：`scaleFade` 强硬、删除 `dissolve` 强硬、进度 `runner`、按压 `squish`、
    拖拽 `tilt`、背景沿用原有星点闪烁
- 四个内置主题保持静态背景；SVG 测试保留高清极光背景与原有 `backgroundMotion` 星点动效
- 全部不做帧步进；`steps` 能力保留给主题包显式配置（2–24 帧）
- 仓库 `apps/flutter/themes/` 的 4 个内置 `.tooltheme` 与 `SVG 测试.tooltheme` 同步
  写入对应 `motionEffects`；手机已安装的旧 `SVG 测试` 需要重新导入新文件

## 9. 测试

- `test/media/motion_recipe_test.dart`：默认配方、配方字段解析（含旧 `preset` 兼容导入并导出为 `tier`）、语义事件 `none`
  拒绝、装饰事件 `none` 允许、事件效果白名单与驱动能力匹配、进出 / 反馈白名单收紧、
  白名单外效果回落、全部效果档位与参数夹取、步进量化、`extends` 合并、内置主题
  保持平滑、降级目标、27 个事件词表全部接入与白名单完整性、烟花 / 飘雪档位参数与默认时长
- `test/widgets/pixel_toast_test.dart`：原子组件默认 token 样式与样式覆盖、锚点下方
  居中、底部空间不足翻到上方、边缘夹取与无锚点回落、自定义动画配方 / 停留时长 /
  减少动画保持可见；`test/media/theme_settings_page_test.dart` 校验删除内置主题的提示
  出现在操作按钮行下方
- `test/widgets/motion_runtime_test.dart`：`pixelRoute` 读取进出配方与时长、
  减少动画时长归零、`PixelMotionExit` 退场与立即完成、`MotionReplay` 重播、
  动作表读取 `sheetOpen` / `sheetClose` 配方、全部效果渲染、撕开 / 粉碎方向、
  轻提示进入与自动消失、进度条按 `progressUpdate` 配方过渡与减少动画跳转、
  按钮按压 `buttonPress` 配方、勾选 `selectionToggle` 回弹、环境背景雨滴 / 光点、
  倍速换算
- `test/widgets/bookmarks_motion_test.dart`：书签加入按 `itemAdded` 入场、删除按
  `itemRemoved` 退场、回收站永久删除退场
- `test/media/motion_preset_controller_test.dart`：全局预设复制当前主题全部事件、
  白名单编辑、草稿不落盘与保存、复制已有预设、重命名 / 删除 / 重启恢复、一预设一文件
  与 v1 迁移、两个通用内置预设不可编辑与持久化、名称唯一性与旧同名迁移、缺省事件
  回落与损坏文件回退；按主题分别绑定与切换恢复、手动选回「主题默认」解除绑定、v2
  `selected` 迁移到当前生效主题、删除预设 / 删除主题清理绑定、导入 / 覆盖主题回到主题默认
- `test/widgets/motion_preset_page_test.dart`：主题默认只读、创建草稿与保存、新建 / 编辑草稿取消与退出页面保存确认（继续编辑 / 不保存 / 保存）、未修改直接取消、编辑态事件修改与重命名、编辑中切换与放弃确认、通用内置预设只读与编辑时禁用、删除、
  预设超过两行的「更多」胶囊、重名拦截、全局配方覆盖、关闭动画优先级、背景效果兜底
- `test/widgets/motion_preview_test.dart`：当前主题列出全部 27 个事件并标出主题
  覆盖；顶部标题 / 示例 / 慢速固定只有事件列表滚动；示例卡片上下留白一致、慢速
  复选框下方留出滚动间距；删除事件播放提示文案；动画库删除提示文案、无左侧
  图标、右侧箭头随展开切换、档位在效果上方且三档同行、效果两列排布、切换效果 /
  档位 / 事件并试播、收起；进度条只显示 `fill` / `runner` / `blocks`、按钮只显示
  `press` / `squish` / `sink`、背景只显示 `starfield` / `rain` / `bubbles`、拖拽
  抬起与新增事件按白名单展示；屏幕点击只提供烟花 / 飘雪并标出粒子参数与默认时长；减少动画时不播放但仍可展开与切换选项
- `test/media/motion_clip_test.dart`：内置成品覆盖卡片打开两套 / 解析中卡片四套（呼吸含边框流光 /
  边框流光 / 流光扫过 / 扫描线）/ 侧边栏两套 / 按钮按下三套 / 推荐源点击五套（飘雪 / 烟花 / 飘雪回弹 /
  烟花回弹 / 无动效）、成品 JSON 往返（含 `cardLayers`、`parsingCard` 与 `tapFeedback` 白名单、
  旧 `resultCard` 拒绝）与旧 `enter` 兼容、白名单校验 / 参数夹取 / 强度缩放、
  主题包 `motionClips` / `motionAssignments` / `motionBindings` 继承与导出、自定义预设
  持久化成品与复制继承、旧预设缺省空配置
- `test/widgets/motion_clip_page_test.dart`：主题默认只读查看统一「应用位置」与默认打开动画、
  自定义预设统一设置默认卡片 / 单张卡片 / 侧边栏 / 按钮并保存持久化、解析中卡片选择内置循环
  动画（呼吸含边框流光 / 边框流光 / 流光扫过 / 扫描线）并保存与新建拼装组合循环效果、应用位置「选择」贴按钮
  浮层与点击外部关闭、连续选项不关闭并即时更新顶部预览、新建拼装复制当前卡片动画调档位 /
  强度 / 时长 / 曲线与卡片动作 / 页面效果、编辑页顶部预览随草稿更新并可重播、效果组合至少
  保留一个且最后一个不能取消、旧卡片成品补齐按压、从白名单拼装按钮动画并绑定解析按钮、
  推荐源点击位置选择内置烟花回弹 / 无动效并保存、从推荐源点击新建拼装叠加飘雪与回弹、删除成品移除引用并回落默认、重名与非法时长校验
- `test/widgets/motion_clip_runtime_test.dart`：卡片打开成品（含单张卡片覆盖）、解析中卡片默认
  呼吸与切换流光扫过、旧 `parseResult` 选择安全回落默认与侧边栏 / 按钮绑定 / 减少动画时长解析、
  推荐源点击默认飘雪且不随 `screenTap` 变化、可指定烟花或关闭、无效选择回落默认、默认映射到内置弹起缩放与收拢成 X、主题 `motionAssignments` 优先、`MotionPress` 锚点专属与
  `any.button` 回落、首页卡片按卡片成品播放卡片按下 + 目标页进入、侧边栏按所选成品播放
- `test/widgets/motion_screen_tap_test.dart`：屏幕点击默认在点击位置播放一次烟花并自动移除、
  拖动 / 长按不触发、主题可把屏幕点击改成飘雪或关闭、减少动画不播放、点击覆盖新路由与弹层、
  推荐源点击默认飘雪并消费该次点击不叠加全局烟花、覆盖层不被顶部 ClipRect 裁切、
  推荐源点击可配置烟花回弹 / 无动效且减少动画不播放
- Golden：`goldens/motion_clips.png`（特殊位置动画页）、`goldens/motion_clips_tap.png`（特殊位置动画页 · 推荐源点击飘雪回弹）、`goldens/motion_clip_editor.png`（拼装编辑页）、`goldens/drawer_stagger.png`（错峰折叠侧边栏）、`goldens/media.png` / `goldens/media_result_skeleton.png`（解析页与轮廓卡）
- `test/widgets/settings_page_test.dart`：UI 动画小节位置在「外观」上方、动画开关
  支持跟随系统 / 开启 / 关闭、自定义动画与动画预览同一行并进入子页、动画预览打开与试播事件
- `test/media/theme_controller_test.dart`：`reduceMotion` 持久化与恢复跟随系统、
  `backgroundMotion` 星点 token
- Golden 统一包在 `MotionScope(reduceMotion: true)` 下只拍静态帧，不锁动画中间帧；
  动画正确性由单测与预览页人工检查
