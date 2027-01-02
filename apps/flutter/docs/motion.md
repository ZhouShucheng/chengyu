# UI 动画

动效运行时采用统一的 **Trigger → Target / Scope → Program → Binding → Driver → Renderer** 模型，
并分为两层：

- **用户配置层**：App 自带一份**动画目录**（写完的成品），每个全局事件有自己的**白名单**，
  特殊位置继承所属事件的白名单；用户在全局事件或特殊位置上只能从白名单里选一个成品，
  预设就是一张「事件 / 位置 → 成品」选择表。用户界面不提供新建程序、拼装多效果层、
  调曲线 / 档位 / 强度 / 步进 / 参数。
- **主题作者层**：主题 `motionProfile` 保留高级写法 `{ programs, bindings }`，可以按
  目录成品 id 直接绑定，也可以自定义多层程序；白名单只约束 App 内用户的选择。
  用户名下的自定义预设只能使用目录成品。

旧的「事件动画 + 特殊位置动画」双轨、`motionEffects` / `motionClips` 等旧格式、
旧预设（无 `selections`）与旧已保存动画配置不再兼容；不保留迁移或兼容层。所有模型、
效果、解析与运行时都在 `lib/ui/motion/`，页面只触发触发器或使用统一组件。

## 1. 目录与核心组件

```text
lib/ui/motion/
  events/motion_driver.dart           MotionDriver 驱动类型
  model/motion_trigger.dart           21 个固定触发器、分类、全局条目、模板过滤
  model/motion_target.dart            作用域层级、目标上下文、具名锚点与「位置与控件」目标表
  model/motion_visual.dart            内置视觉动效清单（受控 id → 本地素材路径）
  model/built_in_motion_profile.dart  动画目录、事件白名单、默认选择表、选择表 ↔ 方案转换
  model/motion_program.dart           MotionProgram / MotionLayer、受控 visual 字段、JSON 白名单校验（作者格式）
  model/motion_profile.dart           MotionProfile（程序库 + 绑定表）、作用域解析与叠加
  model/motion_binding.dart           MotionBinding、replace / add
  model/motion_curve.dart             曲线名与 Curve 双向映射
  model/motion_spring.dart            M3 弹簧 token、落位时长与路由弹簧曲线
  effects/motion_effect_kind.dart     效果词表、驱动能力、档位、参数白名单与规格、夹取
  effects/motion_effect.dart          buildMotionEffect 与全部效果渲染
  effects/motion_particles.dart       一次性局部粒子：烟花 / 飘雪
  effects/motion_starfield.dart       环境背景层：星点 / 雨滴 / 光点
  recipe/motion_recipe.dart           ResolvedMotion / MotionRecipe 解析与层时间窗口
  recipe/built_in_motion_presets.dart 两个通用内置预设：轻简 / 灵动（选择表）
  preset/motion_preset.dart           MotionPreset 选择表快照与 JSON
  runtime/motion_scope.dart           减少动画、预览倍速、当前预设与方案解析
  runtime/motion_transition.dart      页面 / 弹窗 / 浮层 / 动作表转场
  runtime/motion_replay.dart          MotionReplay / PixelMotionExit / MotionLoop
  runtime/motion_press.dart           MotionPress（按压状态驱动）
  runtime/motion_progress.dart        MotionProgress（数值进度驱动）
  runtime/motion_reorder.dart         拖拽抬起代理装饰
  runtime/motion_auto_dismiss.dart    轻提示进入 / 退出自动退场
  runtime/motion_screen_tap.dart      全局点击层与 MotionTapScope 指针协调
  runtime/motion_tap_feedback.dart    局部点击反馈（消费指针 / 粒子覆盖层）
  runtime/motion_surface.dart         自定义浮层宿主的 enter / exit 转场
  components/pixel_dialog.dart        统一浮层入口与 `PixelSheetDragSurface` 底部面板拖拽层
  components/pixel_motion_visual.dart 内置视觉动效播放器（`PixelMotionVisual`，只读取受控素材）
  components/pixel_shared_thumb.dart  共享元素封面（`PixelSharedThumb`，Hero 飞行）
```

页面与组件只通过 `ui/ui.dart` 使用动效模型与运行时；主题与预设不能注入代码或新效果。

## 2. 模型

### Trigger（触发器）

`MotionTriggerKind` 固定 21 项，按 `MotionTriggerCategory` 分为导航与容器 / 指针与输入 /
手势与滑动 / 数据与内容 / 控件状态 / 持续与环境。触发器语义、默认效果、默认节奏与
可用模板由 App 定义；用户、主题与预设只能按 key 引用，不能新增。

| 触发器 key        | 标签       | 类别     | 驱动     | 说明 / 默认模板                                                 |
| ----------------- | ---------- | -------- | -------- | --------------------------------------------------------------- |
| `route.enter`     | 页面进入   | 导航容器 | enter    | 页面路由正向；默认「横向推进」（Shared Axis X）                  |
| `route.exit`      | 页面退出   | 导航容器 | exit     | 页面路由反向；默认「横向退回」                                   |
| `tab.switch`      | Tab 切换   | 导航容器 | replay   | `AppShell` 底部 tab；默认「淡入淡出」                            |
| `surface.open`    | 浮层打开   | 导航容器 | enter    | `match: { surface: ... }` 区分弹窗 / 浮层 / 动作表 / 侧边栏 / 轻提示 |
| `surface.close`   | 浮层关闭   | 导航容器 | exit     | 与打开配对，独立白名单与选择                                       |
| `content.swap`    | 内容替换   | 导航容器 | replay   | 空状态 / 内容切换；默认「淡入淡出」                              |
| `theme.change`    | 主题切换   | 导航容器 | replay   | 主题 id 变化；默认「淡入淡出」                                   |
| `tap`             | 点击       | 指针输入 | replay   | 全局默认「烟花」；推荐源锚点默认「飘雪」                          |
| `press`           | 按压       | 指针输入 | state    | 按下到 1、松开回 0；默认「按下缩小」                             |
| `reorder.lift`    | 拖拽抬起   | 手势滑动 | gesture  | 拖拽代理装饰；默认「抬起放大」                                   |
| `reorder.settle`  | 拖拽落位   | 手势滑动 | replay   | 松手落位；默认「落位回弹」                                       |
| `item.add`        | 列表项加入 | 数据内容 | replay   | 新增条目；默认「展开收起」                                       |
| `item.remove`     | 列表项删除 | 数据内容 | exit     | 删除退场；默认「展开收起」                                       |
| `action.success`  | 提交成功   | 数据内容 | replay   | 默认「淡入淡出」                                                 |
| `action.fail`     | 提交失败   | 数据内容 | replay   | 默认「抖动」                                                     |
| `asset.reveal`    | 图片出现   | 数据内容 | replay   | 图片首帧；默认「淡入淡出」                                       |
| `empty.reveal`    | 空状态出现 | 数据内容 | replay   | 空状态展示；全局默认「无动效」，音乐空状态默认「唱片声波」         |
| `progress.change` | 进度变化   | 数据内容 | progress | 进度条数值变化；默认「进度填充」                                 |
| `selection.change`| 选项切换   | 控件状态 | replay   | 复选 / 分段 / 颜色 / 标签切换；默认「回弹」                      |
| `loading.loop`    | 等待循环   | 持续环境 | loop     | 解析中卡片循环；默认「呼吸」                                     |
| `ambient`         | 背景动效   | 持续环境 | ambient  | 默认「无动效」，可绑定星点 / 雨滴 / 光点                          |

- 没有显式时长时，`route.enter` / `route.exit` / `theme.change` 与 `surface.open` /
  `surface.close` 中的动作表和侧边栏使用主题 `base`，其余触发器使用主题 `fast`。
- `motionGlobalTriggerEntries` 是「自定义动画」页的全局条目：21 个触发器拆分出
  5 种浮层的打开与关闭（`surface.*` + `match.surface`），共 28 项；`loading.loop`
  只作为 `anchor:parsingCard` 目标存在，不出现在全局条目里。

### Target / Scope（作用位置）

`MotionTarget` 携带 `instanceId` / `anchorId` / `roleId` / `surfaceId`，按以下顺序
生成作用域候选（越靠前越具体）：

| 作用域 key 示例               | 层级     | 优先级 | 说明                                                         |
| ----------------------------- | -------- | ------ | ------------------------------------------------------------ |
| `instance:homeCard.parse`     | instance | 4      | 单个实例                                                     |
| `anchor:recommendSource`      | anchor   | 3      | 具名位置（首页卡片 / 侧边栏 / 解析中卡片 / 音乐空状态 / 推荐源 / 解析按钮） |
| `role:button`                 | role     | 2      | 控件类型（button / listItem / image / selection）              |
| `surface:dialog`              | surface  | 1      | 由 `match.surface` 自动加入                                  |
| `global`                      | global   | 0      | 全局默认                                                     |

- 解析顺序：`instance > anchor > role > surface > global`；同一作用域下精确
  `match`（如 `{surface: dialog}`）优先于空 `match` 通配。
- `MotionTargetScope` 可序列化为 `global` / `role:button` / `anchor:recommendSource` /
  `instance:homeCard.parse` 等 key；`MotionAnchorIds` 定义具名目标 id。
- 「位置与控件」统一目标表 `motionTargetEntries`：`homeCardOpen`（首页卡片默认）、
  `homeCardOpen.<parse|music|ledger|notes>`（单卡实例）、`drawerToggle` /
  `drawerToggle.close`（三横线侧边栏）、`parseLoading`（解析中卡片）、`emptyMusic`
  （音乐空状态）、`recommendSourceTap`（推荐源点击）、`parse.submit`（解析按钮）、
  `any.button`（通用按钮）、`role.listItem.remove` / `role.image.reveal` /
  `role.selection.change`（控件角色）。
- 目标所属事件 key 由 `motionEventKey(trigger, match)` 得出（浮层带类型，如
  `surface.open.drawer`），目标白名单直接继承该事件白名单；`canInherit` 为 true 的
  目标默认「跟随默认」（无显式绑定，回落到更宽作用域 / 全局）。

### 动画目录与白名单

- **目录成品**在 `builtinMotionPrograms` / `motionCatalogProgram(id)` 中，是 App 固定
  提供的写完的动画，例如「淡入淡出」`builtin.fade`、「上滑淡入」`builtin.enter.slideUp`、
  「烟花」`builtin.tap.fireworks`、「飘雪」`builtin.tap.snow`、「呼吸」
  `builtin.loading.breathe`、「唱片声波」`builtin.empty.musicRecord`（空状态视觉成品）、
  「无动效」`builtin.none`。成品内部仍可用效果层、参数、时长、曲线、步进与菜单形态组合
  （例如「呼吸」= 呼吸 + 边框流光），但这些只属于作者侧。
- **受控视觉素材** `MotionVisualKind`（`model/motion_visual.dart`）是内置视觉动效白名单，
  每个枚举值只包含受控 key / 名称 / 本地资源路径（目前只有 `musicRecord`「唱片声波」→
  `assets/motion/empty_music_record.json`）。`MotionProgram.visual` 只序列化枚举 key
  （如 `"visual":"musicRecord"`），JSON 解析遇到非法值或任意文件路径会忽略为 null，不能
  加载外部素材；`motionProgramCompatibleWithTrigger` 只允许视觉成品用于 `empty.reveal`。
- **事件白名单** `motionGlobalWhitelists`：每个全局条目 key（以及仅目标的
  `loading.loop`）对应一组有序的成品 id；列表顺序即选择器展示顺序，且都包含
  `builtin.none`。默认选择表 `motionGlobalDefaultSelections` 的每个默认值都必须落在
  白名单里。
- **语义白名单**按事件挑选合适效果，不按驱动机械放行：例如 `tap` 只有烟花 / 飘雪 /
  无，`item.remove` 才有溶解 / 撕开 / 粉碎，`action.fail` 只有抖动 / 无，`empty.reveal`
  开放唱片声波 / 淡入淡出 / 缩放淡入淡出 / 上滑淡入 / 无动效，进度与等待循环只开放各自
  的效果，`ambient` 只开放星点 / 雨滴 / 光点 / 无。
- **目标继承**：`motionWhitelistForTarget(entry)` 等于父事件白名单；
  `motionTargetDefaultSelections` 记录位置的内置默认（首页卡片「缩放淡入淡出」、
  侧边栏「左侧滑入滑出」、解析中卡片「呼吸」、音乐空状态「唱片声波」、推荐源点击
  「飘雪」），其余可继承目标默认 `inherit`（回落到全局 / 更宽作用域）。

### 选择表与预设

`MotionPreset` 保存完整的选择表快照：

```json
{
  "id": "builtin-brief",
  "name": "轻简",
  "color": 1,
  "selections": {
    "route.enter": "builtin.fade",
    "tap": "builtin.tap.snow",
    "recommendSourceTap": "builtin.tap.snow",
    "parseLoading": "builtin.loading.breathe",
    "any.button": "inherit"
  }
}
```

- key 是全局条目 key 或目标条目 key；value 是目录成品 id，目标可用哨兵 `inherit`
  表示跟随默认（仅 `canInherit` 目标允许）。
- `defaultMotionSelections()` 给出覆盖全部全局条目与目标的完整默认表；
  `sanitizeMotionSelections()` 过滤未知 key / 非白名单成品；`motionProfileFromSelections()`
  把选择表转换为运行时 `MotionProfile`（目录程序 + 各全局条目绑定 + 目标显式绑定）。
- 预设不再携带程序库；缺少 `selections` 的旧预设 JSON 直接被拒绝。内置「轻简」「灵动」
  也是选择表，仓库 `apps/flutter/motion-presets/轻简.json`、`灵动.json` 与代码一致。

### Spring 运动（M3 Expressive）

`MotionProgram` 可选 `springKey`，直接引用 `material_ui` 自带的 Material 3
Expressive 弹簧 token，不需要新增依赖：

- spatial：`standardFastSpatial` / `standardDefaultSpatial` / `standardSlowSpatial`、
  `expressiveFastSpatial` / `expressiveDefaultSpatial` / `expressiveSlowSpatial`
- effects：`standardFastEffects` / `standardDefaultEffects` / `standardSlowEffects`、
  `expressiveFastEffects` / `expressiveDefaultEffects` / `expressiveSlowEffects`

规则：

- 写了 `spring` 时，`MotionPress`、`MotionSurfaceTransition`、`MotionAutoDismiss`、
  `MotionReplay` 与 `PixelDrawer` 使用 `SpringSimulation` 驱动；`baseDuration` 由
  `SpringSimulation.isDone` 计算出名义落位时长，用于 Navigator 路由的过渡时长。
- 路由转场通过 `MotionSpringCurve` 把同一段自然弹簧映射到 Flutter 自己推进的路由
  进度；页面 / 弹窗 / 浮层的进入与退出都读取同一事件。退出 / 收起方向用
  `springProgressReverse` 从终点以自然速度落回起点，不把正向弹簧的缓尾倒放成
  「先停一下再猛退」。
- 弹簧只允许空间属性 overshoot（位移、缩放、倾斜）；透明度、尺寸、裁剪和粒子
  进度仍夹在 0..1，避免 `Opacity` / `SizeTransition` 断言或闪烁。
- 首次打开、反向关闭、误触松开都从当前值 + 当前速度继续，不重置到起点。
- 减少动画（`MotionScope.reduceMotion`）下所有 spring 直接落到终态；不残留 ticker。
- 内置目录中的按压、面板、抽屉、轻提示、页面进入 / 退出与缩放入场已使用
  M3 spring；主题高级 `motionProfile` 的 `programs` 可以写同一组 `spring` 名。
  用户预设仍然是选择表，不需要也不暴露 stiffness / damping。
- **选择器指示器**：`PixelTopTabs` 的下划线、`PixelSegmented` 的选中块（底色 +
  强调色描边）由共享控件内部的一条滑动指示器驱动，切换时用
  `standardFastSpatial` 弹簧从中途继续；位置取 tab / 格子的实际布局矩形，
  端头圆角贴合外框。减少动画直接落位。它是控件结构反馈，不新增触发器，
  也不进入用户动画预设；`selection.change` 仍负责内容本身的反馈。

### 页面转场（Shared Axis）

`pixelRoute` 与根页面统一按主题 `route.enter` / `route.exit` 程序转场：

- 当进入 / 退出程序是覆盖完整窗口的**水平** `slideFade`（`dx≠0`、`dy=0`，例如内置
  `builtin.enter.sharedAxis` / `builtin.exit.sharedAxis`，dx 默认 0.08）时，路由按
  共享轴横向不透明平推：
  - 新页从右侧屏幕外（100% 宽度）带弹簧不透明平推滑入，不叠透明度，避免新旧页面文字叠影；
    位移钳在 `0..1` 避免弹簧轻微过冲露出右侧缝隙；
  - 被覆盖的旧页用 `secondaryAnimation` 向左 `-dx` 错位并保持不透明，返回时从左侧
    回到原位；底层页左移时外层补一层 `t.colors.page` 不透明底色，避免右侧露出的缝隙
    透出窗口黑底形成灰色竖条阴影；
  - 返回时顶部页面按 `route.exit` 向右整宽不透明平推退出，`springProgressReverse` 让
    退出立即起步。
- 竖向 `slideFade`（`dx=0`）、缩放、淡入淡出等程序保持原行为：只播当前页，被覆盖页
  不动；主题把 `route.enter` 改成这些成品即可退出共享轴。
- `PixelPageTransitionsBuilder` / `pixelPageTransitionsTheme()` 让 `MaterialApp.home`
  这类根页面也接收 `secondaryAnimation`；`main.dart` 把它挂到 `ThemeData.pageTransitionsTheme`
  （所有平台），因此从底部 tab 页推入二级页时根页面也会跟随错位（保持不透明）。
- 四套内置主题的 `route.enter` / `route.exit` 覆盖均为横向共享轴 + spring，仅距离与
  弹簧档位不同（浅色 0.06 / `standardFastSpatial`；深色与像素浅 0.08 / `standardDefaultSpatial`；
  像素深 0.10 / `standardDefaultSpatial`）。主题模板 `motionProfilePatchFromTemplates`
  同样支持 `params` 与 `spring` 字段。
- 减少动画时不产生 secondary 位移，路由时长按 `MotionScope` 归零；非共享轴程序不会
  给旧页加额外包裹层。
- `ResolvedMotion.sharedAxisDx` 是唯一的共享轴判定（只看覆盖完整窗口的水平
  `slideFade` 层），不要在页面里自行判断或手写横向转场。
- `pixelRoute` 默认通过 `PixelRouteChromeScope` 把路由内容交给应用提供的外壳（音乐
  迷你条）；`MusicRouteChrome` 始终保留 `MediaQuery` 包裹且底部留白只跟随 `hasTrack`，
  避免起播或弹起 / 关闭动作表时改变树形导致二级页重建、重拉列表或重播入场动画；全屏媒体
  舞台路由（`MusicPlayerPage`、整剧视频播放器）传 `useRouteChrome: false` 跳过，底层路由
  的迷你条在退场时随路由自然露出。

### 共享元素（Hero）

同一张封面在列表卡片与详情页之间复用（“封面飞入”）时统一用 `PixelSharedThumb`
（`lib/ui/components/pixel_shared_thumb.dart`），页面不裸写 `Hero`：

- 两端传入同一个 `tag`（`features/music/widgets/music_hero_tags.dart` 提供
  `musicPlaylistCoverTag(sourceId, id)` / `musicChartCoverTag(sourceId, id)`）；
  对端没有同 tag 的 Hero 时 Flutter 自动跳过飞行，同屏重复 tag 会报错，列表项 id
  必须唯一。
- 飞行样式全部取当前 `ThemeTokens`（底色 / 圆角 / 描边），图片沿用同一 URL、headers
  与解码宽度；推荐歌单 / 榜单统一用 `musicHeroCoverCacheWidth(context)`
  （`historyThumb * 4 * dpr`）作为列表卡片、详情头部与 shuttle 的 `cacheWidth`，两端
  产生相同 `ImageProvider` key 直接命中已加载缓存，避免 Hero 飞行重新下载解码显示
  占位造成闪烁 / 消失；详情加载元数据保留已有 `coverUrl`，只在原为空时补全。对端
  尺寸变化时由 `PixelImage` 填满飞行矩形。
- 共享封面关闭图片 `asset.reveal` 入场（两端 `PixelThumb` 与飞行 shuttle 都使用静态
  图片）：Hero 飞行会移除并重挂两端封面，关闭后不会在起飞 / 落地或返回时重播淡入
  造成闪烁；普通列表图片仍保留首帧入场。
- `MotionScope.reduceMotion` 为 true 或没有封面 URL 时退化为普通 `PixelThumb`，
  不参与飞行；飞行时长跟随路由转场时长，所以减少动画下路由零时长即瞬间切换。
- 共享元素不是可配置事件：它跟随 `route.enter` / `route.exit` 转场一起播放，不新增
  触发器或白名单，也不进入用户动画预设。
- 当前覆盖：推荐歌单卡片 → 歌单详情头部封面、榜单卡片 → 榜单详情头部封面。
  迷你播放条由根路由 `AppShell` 与二级页 `MusicRouteChrome` 各自渲染在路由内容内，
  全屏舞台路由不渲染；歌曲行点按只启动播放不推入路由，经典唱机封面处于旋转唱片内、
  仿汽水封面位于竖滑 PageView，因此全屏播放器暂不做 Hero 共享元素。

### 列表入场与删除连续性

首屏列表统一用 `PixelListReveal`（`lib/ui/components/pixel_list_reveal.dart`）：

- 每项按索引延迟播放 `item.add` 程序，延迟步长取主题 `t.motion.fast / 4`，只作用于
  前 8 项；滚动加载、后续追加与更靠后的项直接显示，避免长列表越晚越慢。
- 同一滚动容器内通过 `Expando` 记录已播放项（优先 `key`，否则 `index`）：项被
  `ListView` 回收后滑回顶部不再重播 `sizeFade` 高度展开；滚动偏移已大于 `0.5px`
  时新挂载的项也直接满高显示，避免滑回顶部时把下方列表瞬间顶出“加速跳跃”。
- 时长、曲线与效果仍来自 `item.add` 方案（默认「展开收起」），主题高级程序或用户预设
  改选都会生效；不新增触发器或白名单。
- 减少动画、无方案或零时长时直接显示，不创建 ticker；页面不要自己写延迟定时器或
  `AnimatedList`。
- 当前接入：书签（普通 / 搜索 / 管理）、任务 / 下载历史、推荐歌单与榜单详情、本地
  歌单详情、推荐歌单 / 榜单卡片网格、音乐搜索结果、本地音乐（歌曲 / 艺术家 / 专辑）、
  最近播放、已下载音乐、在线缓存、本地音乐分组详情，以及视频收藏 / 最近、视频搜索结果、
  视频缓存。本地音乐把首行测高锚点放在 `PixelListReveal` 子树内部，拿到完整行高，错峰
  收缩不会把右侧字母索引的滚动偏移测小；短固定入口卡片不强加错峰，其余长列表按同一
  组件逐步接入。
- 删除项继续用 `PixelMotionExit`：当 `item.remove` 方案本身不改变高度（淡出 / 溶解 /
  撕开 / 粉碎等）时，组件额外收拢高度，避免退场结束后列表整段跳动；`sizeFade` 保持
  原样。列表项的外边距放在动画项内部，让收拢包含间距。

### 底部面板拖拽

`showPixelSheet`、动作表 / 分组动作表以及音乐播放器底部面板共用一个
`PixelSheetDragSurface`：

- 顶部手柄随面板位移一起移动，从顶部拖动直接跟手（向上拉可展开更高档位，向下拉回落
  或关闭）；
- **滚动协调**：监听内部竖向 `ScrollNotification`（忽略横向滚动与 `dragDetails == null`
  的程序滚动 / `ReorderableListView` 边缘自动滚）；内容在顶部继续向下拉时（Android
  `ClampingScrollPhysics` 的 `OverscrollNotification` 或 iOS `BouncingScrollPhysics`
  负向越界 `ScrollUpdateNotification`）接管面板位移，拉起时优先把面板推回停靠点；
- **可选多档位 `snapPoints`**：`PixelSheetDragSurface` 与 `showPixelSheet` 接受升序
  高度比例（如 `[0.55, 0.84]`）与可选 `initialSnapIndex`（默认最高档）。按实际渲染高度
  计算停靠位移，内容矮于目标档位时自动折叠为单档位；不传时保持单档位回弹 / 关闭。
  目前在音乐播放器「播放队列」（`[0.48, 0.72]`）与仿汽水「更多」（`[0.55, 0.84]`）
  开启双档位，默认全开；切换面板移除 `snapPoints` 时复位位移；
- 松手判定：单档位按位移（屏幕高度 16%）或向下速度（700 px/s）关闭；多档位下快速下甩
  （> 700 px/s）关闭、快速上甩（< -700 px/s）到最高档，其余吸附最近停靠点或超过最低档
  + 16% 屏高关闭；
- 使用 `standardFastSpatial` 回弹 / 吸附、`standardDefaultSpatial` 关闭，渲染位移下限
  钳到 `>= 0` 避免弹簧过冲让底边离屏；
- 拖动过程不重播 `surface.open` 程序；关闭仍走 `surface.close.sheet` 事件；
- 减少动画时拖动不播放弹簧，松手直接落到目标档位或关闭，不残留 ticker。

### 空状态出现与视觉成品

空状态动效按正式事件归类，页面不再传素材路径：

- 全局事件 `empty.reveal`「空状态出现」（数据与内容 / replay）白名单：`builtin.empty.musicRecord`
  「唱片声波」、`builtin.fade`「淡入淡出」、`builtin.scale`「缩放淡入淡出」、
  `builtin.enter.slideUp`「上滑淡入」、`builtin.none`「无动效」；全局默认 `builtin.none`，
  普通空状态保持静态图标。
- 特殊位置 `emptyMusic`「音乐空状态」挂在 `anchor:musicEmpty`（`MotionAnchorIds.musicEmpty` /
  `musicEmptyTarget`），归属 `empty.reveal`，默认 `builtin.empty.musicRecord`，`canInherit: true`；
  用户可在「位置与控件」改为跟随全局、白名单内其他成品或无动效。全局改成唱片声波时，
  未单独覆盖的空状态也会跟随；音乐空状态默认保留唱片声波。
- 目录成品 `builtin.empty.musicRecord` 是没有效果层、仅携带 `visual: MotionVisualKind.musicRecord`
  的视觉成品，时长 3000 ms。素材 `assets/motion/empty_music_record.json`（约 9 KB，自绘）
  只从本地资源加载，不联网，也不开放主题包资源字段。
- `PixelEmptyState` 解析 `empty.reveal` + 可选 `motionTarget`，不再由页面传入素材路径：
  音乐页面统一传入 `MotionAnchorIds.musicEmptyTarget`，普通空状态不传目标；解析到视觉
  成品时渲染 `PixelMotionVisual`（一次播放后停在末帧），解析到通用 `fade` / `scale` /
  `slideUp` 时由 `MotionReplay(empty.reveal)` 播放整块入场，`none` 只显示静态图标。
  视觉程序没有效果层（`hasLayerMotion == false`）时不会为 `MotionReplay` / 预览控制器创建
  多余 controller / ticker；`isNone` 仍把视觉程序视为有效动效。
- 当前覆盖：音乐搜索无结果、本地音乐歌曲 / 艺术家 / 专辑空结果、最近播放 / 已下载音乐 /
  在线缓存为空、本机歌单为空、收藏为空、推荐歌单详情与榜单详情为空；加载中、加载失败、
  无权限、平台不支持、未登录、搜索初始提示、文件夹未添加、歌单已删除等状态保持普通图标
  或提示，不传音乐空状态目标。动画预览移除独立演示卡，统一在「动画目录 → 空状态出现」与
  「位置与控件 → 音乐空状态」试播。
- `PixelMotionVisual`（`lib/ui/components/pixel_motion_visual.dart`）封装打包在 App 内的
  Lottie 动画素材，页面与业务组件不直接使用 Lottie：
  - 只渲染 `MotionVisualKind` 白名单里的本地素材，不接收任意文件路径；播放速率跟随
    `MotionScope.rate`。
  - 主题色由 `ValueDelegate` 映射到当前 `ThemeTokens`：`rippleA` / `rippleB` 的
    `Ring / Stroke`、`record` 的 `Accent / Groove / Hole / Notch`、`sparkA` / `sparkB` /
    `sparkC` 的 `Star / Fill` 分别跟随 `accent` / `accentDark` / `panel` / `text` /
    `muted`；新增素材沿用这套图层路径和组件映射。
  - `MotionScope.reduceMotion` 为 true 时只绘制静态首帧（`RawLottie` progress 0），不创建
    动画 controller / ticker；素材加载失败回退 `fallbackIcon`；占位时不拦截点击，只有传
    `semanticLabel` 才向读屏暴露。
  - 依赖 `lottie ^3.3.0`（纯 Dart、MIT；pub 最新 3.8.x 依赖 `archive ^4`，当前仓库仍固定
    `archive ^3.6.1`，本轮不升级 archive）。实测 Web `main.dart.js` gzip 增加约 67 KB
    （1,334,755 → 1,402,196 字节），素材另 8.8 KB，小于 2 MB 直接引入阈值。
- **后续新增空状态视觉动画**（只动共享目录，不改业务页面）：
  1. 将离线自绘 Lottie JSON 放入 `assets/motion/`（`pubspec.yaml` 已登记该目录）；
  2. 在 `MotionVisualKind` 添加枚举 key / 名称 / 本地素材路径；
  3. 在 `built_in_motion_profile.dart` 增加带 `visual` 的目录成品，并加入 `empty.reveal`
     白名单（需要时设为全局或某一特殊位置默认）；
  4. 若用于新的专属位置，在 `motion_target.dart` 增加目标条目并让共享组件传入该目标；
  5. 新素材若有新图层名，在 `PixelMotionVisual` 统一映射主题色。
  完成后新成品自动出现在自定义动画、位置与控件、动画预览、预设保存、AI 提示词与主题高级
  `motionProfile` 绑定（目录 id 或受控 `visual` key），无需逐页接入。
- **Rive 评估（仍未接入）**：当前官方 `rive 0.15.0` 依赖 `rive_native`，构建期会下载预编译
  原生库，测试与各平台构建都需额外准备；运行时 MIT，但 `.riv` 导出需要 Rive 账号，免费导出
  带启动画面，去水印需付费。导出授权、启动画面与原生体积均未满足先决条件，因此不改
  `pubspec.yaml`；后续如有授权明确的 `.riv` 素材且接受上述约束，再单独申请接入对比。

### 主题高级方案：MotionProfile

主题 `motionProfile` 仍使用完整作者格式，用于覆盖全局触发器或特殊位置：

- `MotionProfile` 包含 `programs`（id → 程序）与 `bindings`（binding key → 绑定）。
- `MotionProgram` 是可复用程序：`id` / `name` / 1–6 个 `MotionLayer`（效果模板、
  白名单参数覆盖 `params`、归一化 `start` / `end` 窗口）、`tier`（档位）、
  `durationMs`（0–6000）、`curveKey`、`springKey`（M3 弹簧名，写了以后优先于
  `durationMs` / `curveKey`）、`steps`（2–24）、`strength`（1.0 = 原样，0.5–1.5）、
  `menuMorph`（侧边栏菜单形态）、`visual`（受控视觉素材 id，仅空状态视觉成品使用，只接受
  `MotionVisualKind` 枚举 key，不接受文件路径）。它是作者侧格式，不出现在用户配置界面。
- `MotionBinding`：`trigger` + `scope` + 可选 `match` + `programId` + `mode`。`mode`
  默认 `replace`（替换下层命中），`add` 把下层在前、本层在后合成一个 `ResolvedMotion`。
- `MotionProfile.merge(overlay)` 按同名程序 / 同 key 绑定覆盖；主题 `extends` 在基础
  主题 `motionProfile` 上合并。
- binding 的 `program` 可以直接引用目录成品 id（如 `builtin.tap.snow`），也可以引用
  主题自己定义的 `theme.xxx` 程序；引用目录 id 时不需要重复写程序定义。
- 主题自定义程序/绑定不受用户白名单限制；它们只在「主题默认」下生效。用户切换到某个
  自定义预设时，预设的目录选择表完整替换主题动效（不叠加主题 `motionProfile`）。
  新建自定义预设时，`motionSelectionsFromProfile()` 会保留主题直接绑定且在白名单内的
  目录成品选择；主题自定义程序对应的条目回落到内置默认选择。

### Driver 与渲染

`resolvedMotionFrom(program, trigger, match, fast, base, standard, binding)` 把程序解析成
`ResolvedMotion`：每层合并档位默认参数 + 覆盖参数 + 夹取 + 强度，按层窗口与曲线 /
步进给出 `layerProgress`；`build(raw, child)` 顺序包裹所有非 none 层，
`buildEased(progress, child)` 用于进度驱动。

八个驱动由运行时组件提供进度：

| 驱动 | 含义 | 组件 |
| --- | --- | --- |
| `enter` / `exit` | 进入 / 退出过渡 | `buildMotionTransition`、`PixelMotionExit` |
| `replay` | 原地重播一次 | `MotionReplay`、`MotionScreenTapLayer`、`MotionTapFeedback` |
| `state` | 按下 / 松开状态 | `MotionPress` |
| `progress` | 数值变化 | `MotionProgress` |
| `ambient` | 持续环境 | `CheckerBackground` + `PixelAmbientBackdrop` |
| `gesture` | 跟随手势 | `buildMotionReorderLift` 代理装饰 |
| `loop` | 持续循环 | `MotionLoop` |

## 3. 效果与参数

所有效果共用 `buildMotionEffect(MotionRecipe, progress, child)`；统一方向 `0` = 消失 /
初始，`1` = 完整 / 静止。`none` 可用于所有驱动的静音；每个效果声明 `motionEffectDrivers`，
`motionTemplateAllowedForTrigger` 供引擎与主题校验驱动兼容性；参数规格在
`motionParamSpecs`，解析时由 `clampMotionParams` 夹到安全范围。

| 效果 key      | 可用驱动           | 白名单参数（范围） | 说明 |
| ------------- | ------------------ | ------------------ | ---- |
| `none`        | 全部               | — | 无动画 |
| `fade`        | enter/exit/replay  | — | 纯淡入淡出 |
| `slideFade`   | enter/exit/replay  | `dx` / `dy`（-2..2） | 淡入 + 位移 |
| `scaleFade`   | enter/exit/replay  | `scale`（0.5..1） | 淡入 + 缩放 |
| `sizeFade`    | enter/exit/replay  | — | 高度收缩 + 淡出 |
| `split`       | enter/exit/replay  | `angle`（-180..180）/ `gap`（0..1.5）/ `spin`（0..1） | 沿中心直线撕开 |
| `shatter`     | enter/exit/replay  | `cols`（2..8）/ `rows`（2..6）/ `spread`（0..4）/ `spin`（0..3） | 位图切片飞散 |
| `dissolve`    | enter/exit/replay  | `cols`（2..16）/ `rows`（2..12） | 固定随机顺序逐格消失 |
| `shake`       | replay             | `amplitude`（0..0.2） | 横向衰减抖动 |
| `fill`        | progress           | — | 按进度改变宽度 |
| `runner`      | progress           | `bounce`（0..1） | 进度头部像素小人 |
| `blocks`      | progress           | `cols`（4..24） | 分段点亮 |
| `press`       | state              | `scale`（0.85..1） | 按压轻微缩小 |
| `squish`      | state              | `stretch`（0..0.25） | 横向压宽纵向压矮 |
| `sink`        | state              | `depth`（0..0.15） | 向下位移 + 轻微缩小 |
| `lift`        | gesture            | `scale`（1..1.25） | 拖拽抬起放大 |
| `tilt`        | gesture            | `angle`（0..15）/ `scale`（1..1.15） | 放大 + 倾斜 |
| `hover`       | gesture            | `rise`（0..0.25）/ `scale`（1..1.15） | 放大 + 上浮 |
| `starfield`   | ambient            | —（参数读 `backgroundMotion`） | 背景星点 |
| `rain`        | ambient            | —（参数读 `backgroundMotion`） | 背景雨滴 |
| `bubbles`     | ambient            | —（参数读 `backgroundMotion`） | 背景光点 |
| `fireworks`   | replay             | `count`（4..32）/ `spread`（0.4..2） | 一次性烟花粒子 |
| `snow`        | replay             | `count`（4..32）/ `spread`（0.4..2） | 一次性飘雪粒子 |
| `pop`         | replay             | `scale`（0..0.3） | 回弹（首尾完整） |
| `breathe`     | loop               | `depth`（0.05..0.85） | 明暗呼吸 |
| `shimmer`     | loop               | `width`（0.1..0.8） | 流光扫过 |
| `scan`        | loop               | `thickness`（0.02..0.25） | 扫描线 |
| `borderPulse` | loop               | `length`（0.05..0.7）/ `thickness`（1.5..6） | 边框流光 |

- 档位默认参数由 `motionTierParams` 给出；`params` 覆盖后统一夹取；强度只缩放对应
  参数（位移、缩放差、粒子数量等）。
- 别名解析：`slide`→`slideFade`、`scale`→`scaleFade`、`size`→`sizeFade`、
  `tear`→`split`、`progressFill`→`fill`、`stars`→`starfield`、`progressRunner`→`runner`、
  `progressBlocks`→`blocks`、`breathing`→`breathe`、`borderGlow`/`borderFlow`→`borderPulse`。
- 粒子由 `MotionParticleLayer` 确定性绘制、颜色取当前主题 `accent` / `text`，不改变布局、
  `IgnorePointer` 不拦截点击；局部反馈通过 `OverlayPortal` 绘制不被顶部裁剪，全局点击画在
  根层全屏 `Stack`（全局 `tap` 只渲染粒子层，其余变换层在局部作用域的 `MotionTapFeedback`
  中作用于控件）。开启减少动画时不绘制。
- 环境效果由 `PixelAmbientBackdrop` 绘制，参数来自主题 `backgroundMotion`。
- 每个效果有 `fallback` 降级目标；`shatter` 抓图失败或未完成时退回淡出。

## 4. 内置动画目录与默认方案

目录成品（`builtinMotionPrograms`）与各事件白名单（`motionGlobalWhitelists`）：

| 事件 key（白名单） | 可选成品（名称 / id，顺序即展示顺序） |
| --- | --- |
| `route.enter` | 横向推进 `builtin.enter.sharedAxis` / 上滑淡入 `builtin.enter.slideUp` / 缩放淡入淡出 `builtin.scale` / 淡入淡出 `builtin.fade` / 无动效 `builtin.none` |
| `route.exit` | 横向退回 `builtin.exit.sharedAxis` / 下滑淡出 `builtin.exit.slideDown` / 缩放淡入淡出 / 淡入淡出 / 无动效 |
| `tab.switch` | 淡入淡出 / 缩放淡入淡出 / 无动效 |
| `surface.open\|close.dialog` / `.popover` | 缩放淡入淡出 / 淡入淡出 / 无动效 |
| `surface.open\|close.sheet` | 从底部滑动 `builtin.sheet.slide` / 淡入淡出 / 无动效 |
| `surface.open\|close.drawer` | 左侧滑入滑出 `builtin.drawer.slide` / 错峰侧滑 `builtin.drawer.stagger` / 无动效 |
| `surface.open\|close.toast` | 轻微上滑 `builtin.toast.slide` / 淡入淡出 / 无动效 |
| `content.swap` / `theme.change` | 淡入淡出 / 缩放淡入淡出 / 无动效 |
| `tap` | 烟花 `builtin.tap.fireworks` / 飘雪 `builtin.tap.snow` / 无动效 |
| `press` | 按下缩小 `builtin.press` / 压扁 `builtin.press.squish` / 下沉 `builtin.press.sink` / 无动效 |
| `reorder.lift` | 抬起放大 `builtin.reorder.lift` / 倾斜抬起 `builtin.reorder.tilt` / 上浮放大 `builtin.reorder.hover` / 无动效 |
| `reorder.settle` | 落位回弹 `builtin.reorder.settle` / 淡入淡出 / 缩放淡入淡出 / 无动效 |
| `item.add` | 展开收起 `builtin.sizeFade` / 上滑淡入 / 缩放淡入淡出 / 淡入淡出 / 无动效 |
| `item.remove` | 展开收起 / 溶解 `builtin.dissolve` / 淡入淡出 / 撕开 `builtin.split` / 粉碎 `builtin.shatter` / 无动效 |
| `action.success` | 淡入淡出 / 缩放淡入淡出 / 回弹 `builtin.pop` / 无动效 |
| `action.fail` | 抖动 `builtin.shake` / 无动效 |
| `asset.reveal` | 淡入淡出 / 缩放淡入淡出 / 溶解 / 无动效 |
| `empty.reveal` | 唱片声波 `builtin.empty.musicRecord`（视觉成品）/ 淡入淡出 / 缩放淡入淡出 / 上滑淡入 / 无动效 |
| `progress.change` | 进度填充 `builtin.progress.fill` / 分段填充 `builtin.progress.blocks` / 小人跑 `builtin.progress.runner` / 无动效 |
| `selection.change` | 回弹 / 缩放淡入淡出 / 淡入淡出 / 无动效 |
| `loading.loop`（目标专属） | 呼吸 `builtin.loading.breathe` / 边框流光 / 流光扫过 / 扫描线 / 无动效 |
| `ambient` | 星点 / 雨滴 / 光点 / 无动效 |

- 全局默认：页面进入「横向推进」/ 退出「横向退回」（共享轴 + M3 弹簧）；Tab / 内容 / 主题「淡入淡出」；
  弹窗与浮层「缩放淡入淡出」、动作表「从底部滑动」、侧边栏「左侧滑入滑出」、轻提示
  「轻微上滑」（打开 / 关闭各自可选）；全局点击「烟花」；推荐源点击「飘雪」并消费该次
  指针；解析中卡片「呼吸」；全局「空状态出现」默认「无动效」，音乐空状态默认「唱片声波」；
  其余见上表默认（`motionGlobalDefaultSelections` / `motionTargetDefaultSelections`）。
  「无动效」可静音任意事件或被选定的位置。
- 特殊目标：首页卡片锚点默认「缩放淡入淡出」，四张单卡实例默认继承锚点；侧边栏目标
  默认「左侧滑入滑出」；解析中卡片默认「呼吸」；音乐空状态默认「唱片声波」并允许修改为
  跟随默认 / 其他白名单成品 / 无动效；推荐源点击默认「飘雪」；解析按钮 / 通用按钮 /
  列表项删除 / 图片出现 / 选项切换默认跟随全局（`inherit`）。
- 内置通用预设：**轻简**（页面纯淡入、点击飘雪、菜单项淡入 / 选择淡入等更克制选择，
  全局空状态无动效、音乐空状态保留唱片声波）、**灵动**（点击烟花、列表删除溶解、进度分段
  填充、按压压扁、拖拽倾斜、侧边栏错峰、空状态缩放入场；音乐空状态保留唱片声波）。两者
  都是完整选择表，保存在仓库 `motion-presets/`。

## 5. 解析、优先级与减少动画

1. **减少动画**最高：`MotionScope.reduceMotion` 为 true（用户「关闭」或系统
   `MediaQuery.disableAnimations`）时所有时长归零、循环停止、粒子不绘制；主题 / 预设
   无法绕过。
2. **当前方案**：`MotionScope.preset` 非空时使用该预设选择表生成的 `MotionProfile`
   （不合并主题动效）；否则使用 `builtinMotionProfile.merge(theme.motionProfile)`，
   主题高级方案覆盖内置默认。
3. **作用域解析** `profile.resolve(trigger, target, match)`：
   `instance > anchor > role > surface > global`，同作用域精确 `match` 优先；主题
   绑定可用 `add` 在下层之上叠层；用户选择表只能替换（`replace`）或跟随默认
   （目标无显式绑定，回落到更宽作用域 / 全局）；找不到绑定时回落内置默认。
4. 运行时把程序按触发器默认节奏换算时长，再乘预览倍速（仅预览页）或归零；页面 / 弹窗 /
   浮层 / 抽屉 / 轻提示各自使用对应进入或退出触发器。

## 6. 主题与预设格式

`theme.json` 顶层可选的 `motionProfile` 是主题高级补丁（完整作者格式）：

```json
"motionProfile": {
  "programs": [
    {
      "id": "theme.tap",
      "name": "雨滴点击",
      "tier": "soft",
      "duration": 520,
      "curve": "easeOutCubic",
      "strength": 1,
      "layers": [
        { "effect": "snow", "params": { "count": 18, "spread": 1.2 } },
        { "effect": "pop", "params": { "scale": 0.04 }, "start": 0.2, "end": 0.8 }
      ]
    }
  ],
  "bindings": [
    {
      "trigger": "tap",
      "scope": "global",
      "program": "theme.tap",
      "mode": "replace"
    },
    {
      "trigger": "surface.open",
      "scope": "global",
      "match": { "surface": "sheet" },
      "program": "builtin.sheet.slide",
      "mode": "replace"
    }
  ]
}
```

- binding 可以直接引用目录成品 id（上例 `builtin.sheet.slide`），也可以引用主题在
  `programs` 中定义的程序；`match`、`scope`、`mode: replace | add` 仍由主题高级写法使用。
- 主题包 `extends` 时在基础主题的 `motionProfile` 上合并：同名程序 / 同 key 绑定覆盖。
- `backgroundMotion` 只提供环境背景参数（`stars` / `twinkle` / `speed` / `drift` /
  `minSize` / `maxSize` / `colors` / `glow`）；要让背景动起来，必须在 `motionProfile`
  里把 `ambient` 绑定到包含 `starfield` / `rain` / `bubbles` 的程序（可直接绑定目录
  id 如 `builtin.ambient.starfield` 或自定义程序）；只看 `backgroundMotion` 不再隐式
  启用星点（旧主题的 `motionEffects` 也不再读取）。
- 用户自定义预设 `MotionPreset`：`{ id, name, color, selections }`，`selections` 是完整
  选择表；仓库内置预设与代码一致。旧预设缺少 `selections` 会被拒绝；旧主题
  `motionEffects` / `motionClips` / `motionAssignments` / `motionBindings` 字段不再解析；
  旧的保存配置不会自动迁移。
- AI 提示词（`theme_ai_prompt.dart`）同时列出目录成品 id / 名称与完整作者格式，方便
  AI 直接绑定目录成品或写自定义程序。

## 7. 自定义动画界面

- 设置 → **UI 动画**（在「外观」标题上方）：
  - `动画开关` 三段：跟随系统 / 开启 / 关闭，对应 `reduceMotionOverride` 的
    `null / false / true`，持久化在主题状态 `themes.json`（v11）；减少动画时页面、
    转场、循环、粒子全部停止或归零。
  - 同一行入口：`自定义动画`、`动画预览`。
- **自定义动画**页：
  - 顶部胶囊：固定只读「主题默认」、两个只读通用内置预设「轻简」「灵动」、所有
    自定义预设；胶囊自动换行。选中自定义预设可编辑；切换预设只绑定当前生效主题并持久化。
  - 非编辑状态：按分类列出全部全局触发器，每行显示当前成品名，标题为事件名，点击试播；
    被当前主题 `motionProfile` 显式覆盖的标「主题覆盖」。标题右侧是「位置与控件」、
    新建预设 `+`、选中自定义预设时的编辑按钮。
  - 编辑状态：显示 `重命名 / 删除 / 保存 / 取消`；全局触发器行出现「选择」按钮，
    点击贴着按钮弹出浮层，**只列该事件白名单内的目录成品**（含「无动效」），选择后
    顶部预览立即更新并写入草稿选择表；没有「新建成品」、程序编辑或多效果组合入口。
    离开 / 取消时若有未保存修改弹「保存预设？」确认。同名 / 保留名校验在对话框和保存时执行。
  - 预设与主题解绑、**一个预设一个文件**：`<support>/motion-presets/<id>.json`；
    状态文件 `<support>/motion-presets.json`（v3）保存按主题的 `bindings`
    （主题 id → 预设 id），没有条目的主题默认「主题默认」。导入 / 新建 / 覆盖主题会清除
    该主题绑定并回到「主题默认」。根节点把生效主题 id 同步给 `MotionPresetStore`，
    运行时通过 `MotionScope.preset` 注入。
- **位置与控件**页（`MotionTargetsPage`）：
  - 顶部固定预览舞台（按当前目标展示示例卡片 / 抽屉 / 点击文字 / 进度条 / 背景）。
  - 「目标位置」列表：每行显示目标名称、层级、当前状态（`当前：成品名` 或
    `当前：跟随默认（成品名）`）与「选择」；浮层只列该目标所属事件白名单内的成品，
    可继承目标额外提供「跟随默认」（写入 `inherit`），选择后立即更新并预览。
  - 不再有「我的动画」程序库、新建成品 / 编辑 / 复制 / 删除或覆盖 / 叠加切换。
- **动画预览**页：
  - 顶部「当前主题 / 动画目录」两个选项；当前主题列出全部全局触发器并显示生效成品名与
    「主题覆盖」标记，点击按当前方案播放一次。动画目录展开单个触发器可试播该事件白名单
    内的全部成品；示例舞台按驱动展示普通卡片、进度条、抽屉、点击文字、背景层与空状态
    视觉预览；减少动画时显示提示不播放。
  - 不再有独立演示卡；空状态动画在「动画目录 → 空状态出现」选择「唱片声波」等成品即可
    试播，「位置与控件 → 音乐空状态」直接预览该特殊位置的实际选择。

## 8. 内置主题

- 浅色（清透）：主题高级 `motionProfile` 覆盖页面 / 浮层 / 删除 / 进度 / 按压 / 拖拽等；
  点按、拖拽等未覆盖项回落到目录默认。
- 深色（沉静流光）、像素（深）（街机）、像素（浅）（纸艺）同样通过高级 `motionProfile`
  覆盖各自事件效果（例如像素深删除撕开、进度小人跑、按压压扁）；用户预设「轻简 / 灵动」
  可选择目录里的对应成品，不改写主题高级程序。
- 仓库 `themes/` 下 4 个内置 `.tooltheme` 与 `SVG 测试.tooltheme` 继续使用高级
  `motionProfile` 格式，不再包含旧 `motionEffects` 字段；主题内 `theme.*` 程序是作者
  自定义程序，不进入用户成品白名单。

## 9. 事件接入契约与覆盖保障

用户选择某个事件的动画后，**App 内所有发生该语义的交互都必须走同一入口**；不能只在
一两个演示页接入。保障分三层：共享组件默认触发、页面标准入口、静态护栏与文档清单。

### 原则

1. **语义全局**：事件代表一种交互语义（例如“底部面板打开”、`surface.open` + `sheet`）。
   所有页面、播放器、设置页只要发生该语义，都必须由对应共享入口触发；不是只给某一个
   页面或某一个控件单独播放。
2. **共享组件负责动画**：页面组合 `lib/ui/` 的组件 / `showPixel*` 入口，动画自动跟随当前
   主题与预设；页面不自己写交互转场、弹层、手写淡入淡出或 `TweenAnimationBuilder`。
3. **页面级语义要用标准包装**：内容替换 / 列表增删 / 结果反馈等无法由单一原子组件判断的
   语义，使用 `MotionReplay`、`PixelMotionExit`、`PixelMessageCard` 等标准包装；确实缺少
   通用结构时先在 `lib/ui/` 扩展组件并接入触发器，再在页面使用。
4. **不绕过 Flutter 原始入口**：`features/` 与 `app/` 禁止直接调用 `showDialog` /
   `showModalBottomSheet` / `showBottomSheet` / `showMenu` / `showGeneralDialog` /
   `showCupertinoModalPopup` / `showCupertinoDialog` / `MaterialPageRoute` /
   `PageRouteBuilder` / `SnackBar`；`test/widgets/motion_integration_test.dart` 会扫描并失败。
5. **没有对应事件时先判断归属**：新增交互先看是否已有事件可表达；若确实需要新事件，
   同步更新 `motion_trigger.dart` 词表、目录与事件白名单、共享触发组件、测试与本文件，
   不能只在页面里写一段独立动画。
6. **减少动画仍然最高**：所有共享入口统一经 `MotionScope` 归零 / 停循环 / 关粒子；
   自定义浮层用 `MotionSurfaceTransition`，不要自己用 `t.motion.fast` 写替代转场。

### 事件接入矩阵

| 事件（全局条目 / 目标） | 标准触发入口 | 禁止绕过 / 说明 |
| --- | --- | --- |
| `route.enter` / `route.exit` | `pixelRoute`（带 `secondaryAnimation` 共享轴）；根页面经 `pixelPageTransitionsTheme()`；首页卡片锚点与单卡实例由 `HomeHub` 的 `MotionReplay(routeEnter)` 驱动 | 页面路由不要写 `MaterialPageRoute` / `PageRouteBuilder`；横向共享轴由程序 `dx` 判定，旧页联动不要手写；卡片目标继承 `route.enter` 白名单 |
| `tab.switch` | `AppShell` 根层 `MotionReplay(tab.switch)` 包住底部 tab 内容 | 页面不再重复包 tab 切换 |
| `theme.change` | `AppShell` 根层 `MotionReplay(theme.change)` 监听主题 id | 主题切换由根层统一处理 |
| `content.swap` | `MotionReplay(content.swap)` 包住空态 / 加载 / 内容分支；`PixelMessageCard(info)` 自动触发 | 分支变化用状态作为 signal，页面不要自己 `AnimatedSwitcher` |
| `surface.open.dialog` / `surface.close.dialog` | `showPixelDialog`、`showPixelChoiceDialog`、`showPixelTextInputDialog`、`showPixelImagePreview` | 禁止 `showDialog`；对话框内部按钮用 `PixelButton` |
| `surface.open.sheet` / `surface.close.sheet` | `showPixelActionSheet`、`showPixelTabbedActionSheet`、`showPixelSheet`（任意自定义底部面板，内置顶部下拉与弹簧落位）；音乐面板 / 歌词覆盖层用 `MotionSurfaceTransition`（`match: sheet`） | 禁止 `showModalBottomSheet` / `showBottomSheet`；视频工具 / 设置等自定义面板全部走 `showPixelSheet` |
| `surface.open.popover` / `surface.close.popover` | `showPixelPopover`、`showPixelPopoverMenu`、`showPixelColorPopover`；播放器内自定义气泡用 `MotionSurfaceTransition`（`match: popover`） | 贴着控件弹出的小面板统一用锚定浮层，不写居中对话框 |
| `surface.open.drawer` / `surface.close.drawer` | `AppShell` 的 `PixelDrawer` + `drawerToggle` / `drawerToggle.close` 目标 | 打开前读取 `drawerOpenMotion`，结束按 `drawerCloseMotion` 反向 |
| `surface.open.toast` / `surface.close.toast` | `showPixelToast`（`MotionAutoDismiss` 驱动进入 / 停留 / 退场）；`PixelToast` 只画静态气泡 | 禁止 `SnackBar`；同一时间只保留一条 |
| `tap` | 根层 `MotionScreenTapLayer` 自动监听未消费的短点击；推荐源点击用 `MotionTapFeedback(target: anchor:recommendSource)` 播放并消费指针 | 普通页面不需要手动包点击；本地作用域绑定消费该次指针，不叠加全局烟花 |
| `press` | `PixelButton`、`PixelPressable`、`PixelIconButton`、`PixelActionButton`、`PixelSelect`、`PixelChoiceChip`、`PixelListRow` / `PixelNavRow` / `PixelInfoRow`、`PixelTabBar`、动作表 / 浮层菜单行；内置按压程序使用 M3 弹簧，自定义可点结构用 `MotionPress` 或 `PixelPressable` | 新增可点控件必须接入 `press`；弹簧只引用 M3 token，不在页面写 stiffness / damping |
| `press` 目标 `parse.submit` / `any.button` | `PixelButton(motionId: 'parse.submit')` 与 `PixelPressable` 默认 `role: button` | 具名按钮通过 `motionId` 命中专属位置 |
| `reorder.lift` | 书签拖拽排序、音乐队列（经典播放队列 / 仿汽水播放列表）使用 `buildMotionReorderLift` 装饰代理 | 拖拽代理由 `ReorderableListView` 回调触发 |
| `reorder.settle` | 书签与音乐队列落位用 `MotionReplay(reorder.settle)`（队列按 `queueEntryKeyAt` 记录落位计数，`reorderUpcoming` 返回是否移动） | 拖拽结束后的落位反馈统一包装 |
| `item.add` | 首屏列表用 `PixelListReveal`（按索引错峰、前 8 项）；单条新增仍用 `MotionReplay(item.add)` | 列表新增 / 入场统一用该触发器；不要只给某一页加或自己写延迟 |
| `item.remove` | 删除退场用 `PixelMotionExit`（书签、任务、解析历史等）；`role.listItem.remove` 是列表项通用目标 | 删除动画结束后再回调页面移除；非 `sizeFade` 方案由组件额外收拢空位，不要在页面里补尺寸动画 |
| `action.success` / `action.fail` | 成功 / 失败 / 信息结果卡用 `PixelMessageCard`（自动映射 `actionSuccess` / `actionFail` / `contentSwap`）；表单失败提示用 `MotionReplay(actionFail, playOnMount: true)` | 操作成功 / 失败的内联结果必须经过对应触发器；Toast 只负责轻提示，不替代结果反馈 |
| `asset.reveal` | `PixelImage`、`PixelThumb`、`PixelImageReveal`（图片首帧挂载时播放一次）；视频缩略图 / 音乐封面 / 媒体查看器 / 主题预览共用 | 新增图片展示组件必须包 `PixelImageReveal`，加载占位保持静态 |
| `progress.change` | `PixelProgressBar`、`MotionProgress` | 任务 / 下载等确定进度条统一走 `PixelProgressBar`；播放器拖动进度是直接操作物理反馈，不套进度事件 |
| `selection.change` | `PixelSegmented`、`PixelCheckbox`、`PixelColorOption`、`PixelChoiceChip`、`PixelChipTabs`、`PixelTopTabs`；`PixelTopTabs` / `PixelSegmented` 的滑动指示器由共享控件内部驱动 | 新选项控件必须复用这些共享控件或自带 `MotionReplay(selection.change)`；不要在页面里另写选中块位移 |
| `loading.loop`（目标 `parseLoading` 等） | `PixelSkeleton` / `MotionLoop(trigger: loading.loop, target: parsingCard)` | 解析中卡片及其它骨架屏使用统一循环组件，不在页面自己写周期动画 |
| `ambient` | `PixelPattern` / `PixelAmbientBackdrop` + 主题 `backgroundMotion` 参数 | 环境背景是持续层，不属于点击或页面交互动画 |

### 目标位置

`motionTargetEntries` 中的特殊位置不产生新事件，只继承父事件白名单：
`homeCardOpen*` 属于 `route.enter`、`drawerToggle*` 属于 `surface.open/close drawer`、
`parseLoading` 属于 `loading.loop`、`recommendSourceTap` 属于 `tap`、`parse.submit` /
`any.button` 属于 `press`、`role.listItem.remove` 属于 `item.remove`、
`role.image.reveal` 属于 `asset.reveal`、`role.selection.change` 属于
`selection.change`。共享组件通过 `MotionTarget` / `MotionTapFeedback` / `PixelButton`
的 `motionId` 自动带上对应目标上下文；页面不要另造一份局部动画。

### 不属于事件动画的微观物理反馈

以下属于直接操作 / 内容本身的可视化，不映射为用户可配置的交互事件，但仍要使用主题
token 并遵守减少动画：

- 视频 / 音频进度拖动、长按滑动、双指缩放、画面拖动等跟手手势；
- 音乐唱片持续旋转、歌词自动滚动、视频缓冲进度等播放器内部视觉；
- `AnimatedSize` / `AnimatedContainer` 这类布局状态过渡（只允许跟随 `t.motion` token，
  不替代交互事件）。

它们仍受 `MotionScope.reduceMotion` 影响；如果新增的是用户可感知的通用交互（例如新的
浮层类型、新的全局点击反馈），应优先登记为事件而不是绕开事件系统。

### 新增页面 / 控件时检查清单

- [ ] 列出本页的所有交互点：进入 / 退出、打开或关闭浮层、点击、按压、选择、进度、加载、增删、拖拽、结果反馈、图片出现、背景动效
- [ ] 每个交互点都能对应到 21 个固定触发器之一；没有对应事件时先评估共享组件或新增事件，不要直接写一段独立动画
- [ ] 路由 / 弹窗 / 底部面板 / 浮层 / 轻提示全部使用 `pixelRoute` / `showPixel*`，没有禁用 API
- [ ] 可点控件使用共享组件或 `PixelPressable` / `MotionPress`；选项控件使用共享控件或 `MotionReplay(selection.change)`
- [ ] 内容切换 / 列表增删 / 结果反馈 / 图片首帧 / 进度变化使用 `MotionReplay` / `PixelMotionExit` / `PixelMessageCard` / `PixelImageReveal` / `PixelProgressBar`；空状态出现用 `PixelEmptyState`，专属位置传 `MotionTarget`，不在页面写素材路径或视觉枚举
- [ ] 自定义 `OverlayPortal` 浮层使用 `MotionSurfaceTransition` 绑定 `surface.open/close`
- [ ] 页面层没有手写交互转场；所有时长 / 曲线 / 参数只来自 `ThemeTokens` 与事件程序
- [ ] 新增共享组件补 trigger 测试；运行 `dart format`、`flutter analyze`、`flutter test`、`flutter build web`

## 10. 测试与护栏

- 模型与目录：`test/media/motion_architecture_test.dart` 覆盖 21 个触发器词表 / 分类 /
  驱动、全局条目与分类、作用域 key / match 解析、程序 JSON 往返（层数、时长、强度、
  步进、曲线、参数夹取、受控 `visual` 与非法路径忽略）、目录与事件白名单完整性（默认值
  在白名单内、效果驱动兼容、视觉成品仅用于 `empty.reveal`、语义排除项）、选择表解析 /
  目标覆盖 / 跟随默认 / 非法值回落 / sanitize、作用域优先级、`replace` / `add` 叠层与
  `none` 静音、主题默认方案与选择表 JSON（旧 `profile` 预设拒绝）、内置预设选择表差异与
  仓库 JSON 一致、主题高级 `motionProfile` 解析 / extends 合并 / 导出（含视觉字段往返）
  与四套内置主题差异。
- 界面：`test/widgets/motion_preset_page_test.dart` 覆盖全局选择器只列白名单成品、无
  「新建成品」、自动绑定与保存选择表；`test/widgets/motion_targets_page_test.dart` 覆盖
  位置选择白名单、跟随默认 `inherit`、无程序库 / 叠加模式；`test/widgets/settings_page_test.dart`
  校验 UI 动画小节位置、动画开关、入口、预览试播与摘要；`test/widgets/pixel_motion_visual_test.dart`
  覆盖内置视觉播放推进 / 主题色实际绘制、空状态全局与特殊位置选择、通用淡入走
  `MotionReplay`、减少动画静态首帧且无 ticker、素材失败回退、语义标签与动画目录试播。
  Golden：`goldens/custom_motion.png`、`goldens/motion_clips.png`、`goldens/motion_clips_tap.png`、
  `goldens/drawer_stagger.png`、`goldens/pixel_toast*.png` 等；Golden 统一在
  `MotionScope(reduceMotion: true)` 下拍静态帧。
- 运行时与主题：`test/widgets/pixel_toast_test.dart` / `motion_toast_close_test.dart` 覆盖
  轻提示选择表与主题高级 `surface.open` / `surface.close` 独立程序、减少动画静态；
  `test/widgets/soda_recommendation_test.dart` 覆盖推荐源 `tap` 默认飘雪并消费指针、其他
  位置全局烟花；`test/widgets/media_page_test.dart` 覆盖解析中卡片 `parseLoading` 选择表；
  `test/widgets/bookmarks_motion_test.dart`、`pixel_pattern_test.dart`、`theme_controller_test.dart`、
  `test/media/theme_ai_prompt_test.dart` 覆盖运行时、背景环境、主题包与 AI 提示词。
- 静态护栏：`test/widgets/design_system_test.dart` 扫描 `ui/` 与 `features/`，禁止硬编码
  颜色 / 字号 / 间距 / 动效时长 / `Icons.x`；`test/widgets/motion_integration_test.dart`
  扫描 `features/` 与 `app/`，禁止绕过统一 `showDialog` / `showModalBottomSheet` /
  `MaterialPageRoute` / `PageRouteBuilder` / `SnackBar` 等入口，并校验事件共享入口、
  `PixelMessageCard` 结果映射、`PixelChoiceChip` 选择动画、`PixelPressable` 按压动画、
  `showPixelSheet` 进出场、M3 spring token / `spring` JSON 往返、`pixelRoute` 弹簧名义
  时长、共享轴新页进入 / 旧页反向错位且保持不透明 / 返回复位 / 减少动画不位移、
  顶部 tab 下划线 / 分段控件选中块滑动与减少动画落位、`PixelListReveal` 首屏错峰 /
  减少动画、`PixelMotionExit` 非尺寸方案收拢空位、`PixelSheetDragSurface` 顶部下拉关闭、
  `package:lottie` 只出现在 `PixelMotionVisual`，`assets/motion/` 路径只出现在
  `MotionVisualKind` 清单（视觉播放 / 主题色 / 减少动画静态首帧 / 素材失败回退见
  `pixel_motion_visual_test.dart`）、
  `PixelSharedThumb` Hero 飞行 / 静态图片不重播入场 / 减少动画与空封面退化、推荐歌单 / 榜单
  封面 tag 一致与两端 provider / `cacheWidth` 相同及详情元数据不换封面、`features/` / `app/`
  禁止裸写 `Hero` 的静态扫描，以及 `MotionSurfaceTransition` 自定义浮层退场回调；音乐迷你条
  退场立即露出与底栏高度 / 安全区稳定性见 `mini_music_player_test.dart` /
  `music_integration_test.dart`；推荐歌单 / 榜单卡片网格、音乐搜索、本地音乐的首屏错峰与
  本地音乐索引测高见各自页面测试，音乐队列拖拽抬起 / 落位见 `music_player_page_test.dart` /
  `soda_music_player_test.dart`。新效果必须发版在
  `effects/` 实现并登记驱动、档位、参数规格、夹取与降级目标；目录成品与白名单在
  `built_in_motion_profile.dart` 固定声明，用户配置只能引用白名单成品 id。
