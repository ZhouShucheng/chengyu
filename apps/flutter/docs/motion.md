# UI 动画

动效采用统一的 **Trigger → Target / Scope → Program → Driver → Renderer** 模型：
由 App 固定定义「何时触发」与「触发在哪个作用域」，用户与主题用可复用的
**动画程序（Program）** 组合多个效果层并绑定到触发器与作用域，运行时由驱动
把进度喂给效果渲染器。旧的「事件动画 + 特殊位置动画」双轨、`motionEffects` /
`motionClips` 等旧格式与已保存配置不再兼容。

所有模型、效果实现、解析与运行时都在 `lib/ui/motion/`；页面只触发触发器或使用
统一组件，不写控制器、时长与曲线；主题与预设不能注入代码或新效果。

## 1. 目录与核心组件

```text
lib/ui/motion/
  events/motion_driver.dart           MotionDriver 驱动类型
  model/motion_trigger.dart           20 个固定触发器、分类、全局触发器条目、模板过滤
  model/motion_target.dart            作用域层级、目标上下文、具名锚点与「位置与控件」目标表
  model/motion_program.dart           MotionProgram / MotionLayer、JSON 白名单校验
  model/motion_profile.dart           MotionProfile（程序库 + 绑定表）、作用域解析与叠加
  model/motion_binding.dart           MotionBinding、replace / add
  model/motion_curve.dart             曲线名与 Curve 双向映射
  model/built_in_motion_profile.dart  内置程序与绑定、主题模板补丁辅助
  effects/motion_effect_kind.dart     效果词表、驱动能力、档位、参数白名单与规格、夹取
  effects/motion_effect.dart          buildMotionEffect 与全部效果渲染
  effects/motion_particles.dart       一次性局部粒子：烟花 / 飘雪
  effects/motion_starfield.dart       环境背景层：星点 / 雨滴 / 光点
  recipe/motion_recipe.dart           ResolvedMotion / MotionRecipe 解析与层时间窗口
  recipe/built_in_motion_presets.dart 两个通用内置预设：轻简 / 灵动
  preset/motion_preset.dart           MotionPreset 完整快照与 JSON
  runtime/motion_scope.dart           减少动画、预览倍速、当前预设与方案解析
  runtime/motion_transition.dart      页面 / 弹窗 / 浮层 / 动作表转场
  runtime/motion_replay.dart          MotionReplay / PixelMotionExit / MotionLoop
  runtime/motion_press.dart           MotionPress（按压状态驱动）
  runtime/motion_progress.dart        MotionProgress（数值进度驱动）
  runtime/motion_reorder.dart         拖拽抬起代理装饰
  runtime/motion_auto_dismiss.dart    轻提示进入 / 退出自动退场
  runtime/motion_screen_tap.dart      全局点击层与 MotionTapScope 指针协调
  runtime/motion_tap_feedback.dart    局部点击反馈（消费指针 / 粒子覆盖层）
```

主题层只需提供 `motionProfile { programs, bindings }`；自定义预设保存完整
`MotionProfile` 快照。页面与组件只通过 `ui/ui.dart` 使用动效模型与运行时。

## 2. 模型

### Trigger（触发器）

`MotionTriggerKind` 固定 20 项，按 `MotionTriggerCategory` 分为导航与容器 /
指针与输入 / 手势与滑动 / 数据与内容 / 控件状态 / 持续与环境。触发器语义、
默认效果、默认时长节奏与可用模板由 App 定义；主题 / 预设只能按 key 引用，不能新增。

| 触发器 key            | 标签         | 类别     | 驱动     | 说明 / 默认模板                                               |
| --------------------- | ------------ | -------- | -------- | ------------------------------------------------------------- |
| `route.enter`         | 页面进入     | 导航容器 | enter    | 页面路由正向；默认 `slideFade`                                |
| `route.exit`          | 页面退出     | 导航容器 | exit     | 页面路由反向；默认 `slideFade`                                |
| `tab.switch`          | Tab 切换     | 导航容器 | replay   | `AppShell` 底部 tab；默认 `fade`                              |
| `surface.open`        | 浮层打开     | 导航容器 | enter    | 用 `match: { surface: ... }` 区分 dialog/popover/sheet/drawer/toast |
| `surface.close`       | 浮层关闭     | 导航容器 | exit     | 与打开配对，独立程序与时长                                    |
| `content.swap`        | 内容替换     | 导航容器 | replay   | 空状态 / 内容切换；默认 `fade`                                |
| `theme.change`        | 主题切换     | 导航容器 | replay   | 主题 id 变化；默认 `fade`                                     |
| `tap`                 | 点击         | 指针输入 | replay   | 全局屏幕点击默认 `fireworks`；局部锚点可覆盖                   |
| `press`               | 按压         | 指针输入 | state    | 按下到 1、松开回 0；默认 `press`                              |
| `reorder.lift`        | 拖拽抬起     | 手势滑动 | gesture  | 拖拽代理装饰；默认 `lift`                                     |
| `reorder.settle`      | 拖拽落位     | 手势滑动 | replay   | 松手落位；默认 `pop`                                          |
| `item.add`            | 列表项加入   | 数据内容 | replay   | 新增条目；默认 `sizeFade`                                     |
| `item.remove`         | 列表项删除   | 数据内容 | exit     | 删除退场；默认 `sizeFade`                                     |
| `action.success`      | 提交成功     | 数据内容 | replay   | 默认 `fade`                                                   |
| `action.fail`         | 提交失败     | 数据内容 | replay   | 默认 `shake`                                                  |
| `asset.reveal`        | 图片出现     | 数据内容 | replay   | 图片首帧；默认 `fade`                                         |
| `progress.change`     | 进度变化     | 数据内容 | progress | 进度条数值变化；默认 `fill`                                   |
| `selection.change`    | 选项切换     | 控件状态 | replay   | 复选 / 分段 / 颜色 / 标签切换；默认 `pop`                    |
| `loading.loop`        | 等待循环     | 持续环境 | loop     | 解析中卡片循环；默认 `breathe`                                |
| `ambient`             | 背景动效     | 持续环境 | ambient  | 默认无；可绑定 `starfield` / `rain` / `bubbles`               |

- 没有显式时长时，`route.enter` / `route.exit` / `theme.change` 与 `surface.open` /
  `surface.close` 中的动作表和侧边栏使用主题 `base`，其余触发器使用主题 `fast`。
- `motionGlobalTriggerEntries` 是「自定义动画」页的全局条目：页面进出 / Tab /
  5 种浮层的打开与关闭（`surface.*` + `match.surface`）/ 内容 / 主题 / 点击 / 按压 /
  拖拽 / 列表 / 提交 / 图片 / 进度 / 选项 / 背景。`loading.loop` 只作为
  `anchor:parsingCard` 目标存在，不出现在全局条目里。

### Target / Scope（作用位置）

`MotionTarget` 携带 `instanceId` / `anchorId` / `roleId` / `surfaceId`，按以下顺序
生成作用域候选（越靠前越具体）：

| 作用域 key 示例               | 层级     | 优先级 | 说明                                         |
| ----------------------------- | -------- | ------ | -------------------------------------------- |
| `instance:homeCard.parse`     | instance | 4      | 单个实例                                     |
| `anchor:recommendSource`      | anchor   | 3      | 具名位置（首页卡片 / 侧边栏 / 推荐源 / 解析中卡片 / 解析按钮） |
| `role:button`                 | role     | 2      | 控件类型（button / listItem / image / selection） |
| `surface:dialog`              | surface  | 1      | 由 `match.surface` 自动加入                   |
| `global`                      | global   | 0      | 全局默认                                     |

- 解析顺序：`instance > anchor > role > surface > global`；同一作用域下精确
  `match`（如 `{surface: dialog}`）优先于空 `match` 通配。
- `MotionTargetScope` 可序列化为 `global` / `role:button` / `anchor:recommendSource` /
  `instance:homeCard.parse` 等 key；`MotionAnchorIds` 定义具名目标 id。
- 「位置与控件」统一目标表 `motionTargetEntries`：`homeCardOpen`（首页卡片默认）、
  `homeCardOpen.<parse|music|ledger|notes>`（单卡实例，可继承锚点）、
  `drawerToggle` / `drawerToggle.close`（三横线侧边栏）、`parseLoading`（解析中卡片）、
  `recommendSourceTap`（推荐源点击）、`parse.submit`（解析按钮）、`any.button`（通用按钮）、
  `role.listItem.remove` / `role.image.reveal` / `role.selection.change`（控件角色）。

### Program（动画程序）

`MotionProgram` 是可复用成品：

- `id` / `name`：唯一标识与名称（内置程序 id 以 `builtin.` 开头，用户新建以 `custom-` 开头）。
- `layers[]`：1–6 个 `MotionLayer`；每层包含效果模板 `effect`、白名单参数覆盖 `params`、
  归一化时间窗口 `start` / `end`（默认 0..1，`start < end`）。空 layers 或全部 `none`
  表示无动效。
- `tier`：`soft` 柔和 / `default` 标准 / `strong` 强硬，决定档位默认参数。
- `strength`：0.5–1.5 强度倍率（编辑页提供 0.75 / 1.0 / 1.25）。
- `durationMs`：0–6000 毫秒；为空时按触发器节奏回落主题 `fast` / `base`。
- `curveKey`：曲线名；为空时使用主题 `standard` 曲线。
- `steps`：2–24 帧步进；为空表示平滑。
- `menuMorph`：侧边栏菜单按钮形态（`foldX` / `staggerFold`）。

### Binding 与 Profile

`MotionBinding`：`trigger` + `scope` + 可选 `match` + `programId` + `mode`。
`mode` 默认 `replace`（替换下层命中），`add` 表示在上层叠加，解析时把下层程序在前、
本层程序在后合成一个 `ResolvedMotion`（链顺序全局 → … → 局部）。

`MotionProfile` 包含 `programs`（id → 程序）与 `bindings`（binding key → 绑定）：

- key 格式 `trigger|scope|match...`；`match` 键排序后拼接。
- `merge(overlay)` 按同名程序 / 同 key 绑定覆盖；预设保存的是完整快照。
- JSON：`{ "programs": [program...], "bindings": [binding...] }`；程序层参数只接受
  当前效果白名单字段并夹取，未知字段忽略。

### Driver 与渲染

`resolvedMotionFrom(program, trigger, match, fast, base, standard)` 解析出
`ResolvedMotion`：每层合并档位默认参数 + 覆盖参数 + 夹取 + 强度，按层窗口与曲线 /
步进给出 `layerProgress`；`build(raw, child)` 顺序包裹所有非 none 层，
`buildEased(progress, child)` 用于进度驱动。层窗口内 `raw` 映射到局部 0..1。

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
初始，`1` = 完整 / 静止。`none` 可用于所有驱动的静音程序；每个效果声明
`motionEffectDrivers`，编辑器只展示当前触发器驱动可用的模板。参数规格在
`motionParamSpecs`，解析时再由 `clampMotionParams` 夹到安全范围。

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

- 档位默认参数由 `motionTierParams` 给出（如 `slideFade` dy 柔和 0.04 / 标准 0.10 /
  强硬 0.22）；`params` 覆盖后统一夹取；强度只缩放对应参数（位移、缩放差、粒子数量等）。
- 别名解析：`slide`→`slideFade`、`scale`→`scaleFade`、`size`→`sizeFade`、
  `tear`→`split`、`progressFill`→`fill`、`stars`→`starfield`、`progressRunner`→`runner`、
  `progressBlocks`→`blocks`、`breathing`→`breathe`、`borderGlow`/`borderFlow`→`borderPulse`。
- 粒子由 `MotionParticleLayer` 确定性绘制、颜色取当前主题 `accent` / `text`，不改变布局、
  `IgnorePointer` 不拦截点击；局部反馈通过 `OverlayPortal` 绘制不被顶部裁剪，全局点击画在
  根层全屏 `Stack`（全局 `tap` 只渲染粒子层，其余变换层在局部作用域的 `MotionTapFeedback`
  中作用于控件）。开启减少动画时不绘制。
- 环境效果由 `PixelAmbientBackdrop` 绘制，参数来自主题 `backgroundMotion`（数量 / 闪烁 /
  速度 / 漂移 / 颜色 / 光晕）；主题未配置时使用兜底参数。
- 每个效果有 `fallback` 降级目标；`shatter` 抓图失败或未完成时退回淡出。

## 4. 内置默认方案

`builtinMotionProfile` 包含内置程序库与绑定表，覆盖全部全局触发器与标准目标：

- 全局默认：页面进出 `slideFade`、Tab 切换 / 内容替换 / 主题切换 `fade`；
  弹窗 / 浮层 `scaleFade`、动作表 `slideFade(dy=1)`、侧边栏 `slideFade(dx=-1)`、
  轻提示 `slideFade(dy=0.06)`（打开 / 关闭独立）；
  点击 `fireworks`（700ms）、按压 `press`、拖拽 `lift` / `pop`、列表增删 `sizeFade`、
  提交成功 `fade` / 失败 `shake`、图片 `fade`、进度 `fill`、选项 `pop`、背景 `none`。
- 特殊目标：
  - 首页卡片打开 `anchor:homeCard` → `builtin.card.open.pop`；四张单卡实例继承锚点。
  - 侧边栏打开 / 关闭 `anchor:drawer` + `match: {surface: drawer}` →
    `builtin.drawer.open` / `builtin.drawer.close`（`menuMorph: foldX`）。
  - 解析中卡片 `anchor:parsingCard` + `loading.loop` → `builtin.loading.breathe`
    （`breathe` + `borderPulse`，2200ms linear）；另有 `border` / `shimmer` / `scan` 可用。
  - 推荐源点击 `anchor:recommendSource` + `tap` → `builtin.tap.snow`（900ms），由
    `MotionTapFeedback` 消费该指针，不触发根层全局烟花；设为 `none` 时点击也不回落全局。
  - 解析按钮 `anchor:parse.submit` / 通用按钮 `role:button` 默认通过更宽作用域回落。
- 内置通用预设：轻简（柔和、点击飘雪、150ms base）、灵动（强硬、点击烟花、230ms base）；
  两者的绑定程序都带明确时长并保存在完整快照里。

## 5. 解析、优先级与减少动画

1. **减少动画**最高：`MotionScope.reduceMotion` 为 true（用户「关闭」或系统
   `MediaQuery.disableAnimations`）时所有时长归零、循环停止、粒子不绘制；
   主题 / 预设无法绕过。
2. **当前方案**：`MotionScope.preset` 非空时直接使用预设的完整 `MotionProfile`；
   否则 `builtinMotionProfile.merge(theme.motionProfile)`（主题补丁覆盖内置）。
3. **作用域解析** `profile.resolve(trigger, target, match)`：
   `instance > anchor > role > surface > global`，同作用域精确 `match` 优先；
   命中 `add` 时把本层叠在下层之上（下层层表在前）；`replace` 直接替换下层；
   `none` 程序可静音该触发器；找不到绑定时 `resolveOrDefaultMotion` 回落内置默认。
4. 运行时把程序按触发器默认节奏换算时长，再乘预览倍速（仅预览页）或归零；
   页面 / 弹窗 / 浮层 / 抽屉 / 轻提示各自使用对应进入或退出触发器。

## 6. `motionProfile` 主题与预设格式

`theme.json` 顶层可选的 `motionProfile` 是主题补丁：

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
      "program": "theme.sheet",
      "mode": "replace"
    }
  ]
}
```

- 主题包 `extends` 时在基础主题的 `motionProfile` 上合并：同名程序 / 同 key 绑定覆盖。
- `backgroundMotion` 只提供环境背景参数（`stars` / `twinkle` / `speed` / `drift` /
  `minSize` / `maxSize` / `colors` / `glow`）；要让背景动起来，必须在 `motionProfile`
  里把 `ambient` 绑定到包含 `starfield` / `rain` / `bubbles` 的程序；只看
  `backgroundMotion` 不再隐式启用星点（旧主题的 `motionEffects` 也不再读取）。
- 自定义预设 `MotionPreset`：`{ id, name, color, profile }`，`profile` 是完整
  `MotionProfile` 快照（程序库 + 绑定表）。内置「轻简」「灵动」由代码生成完整快照；
  仓库 `apps/flutter/motion-presets/轻简.json`、`灵动.json` 与代码一致。
- 旧预设缺少 `profile` 会被拒绝；旧主题 `motionEffects` / `motionClips` /
  `motionAssignments` / `motionBindings` 字段不再解析；旧的保存配置不会自动迁移。

## 7. 自定义动画界面

- 设置 → **UI 动画**（在「外观」标题上方）：
  - `动画开关` 三段：跟随系统 / 开启 / 关闭，对应 `reduceMotionOverride` 的
    `null / false / true`，持久化在主题状态 `themes.json`（v11）；减少动画时页面、
    转场、循环、粒子全部停止或归零。
  - 同一行入口：`自定义动画`、`动画预览`。
- **自定义动画**页：
  - 顶部胶囊：固定只读「主题默认」、两个只读通用内置预设「轻简」「灵动」、所有
    自定义预设；胶囊自动换行。选中自定义预设可编辑；切换预设只绑定当前生效主题并持久化。
  - 非编辑状态：下方按类别列出全部全局触发器，每行显示当前程序摘要，点击试播；
    被当前主题 `motionProfile` 显式覆盖的标「主题覆盖」。标题右侧是「位置与控件」、
    新建预设 `+`、选中自定义预设时的编辑按钮。
  - 编辑状态：显示 `重命名 / 删除 / 保存 / 取消`；全局触发器行出现「选择」按钮，
    点击贴着按钮弹出浮层，列出与该触发器兼容的程序 + 「新建成品」（复制当前程序并
    打开编辑器、保存后立即绑定）；浮层不阻断页面，选中后顶部预览立即更新。离开 /
    取消时若有未保存修改弹「保存预设？」确认。同名 / 保留名校验在对话框和保存时执行。
  - 预设与主题解绑、**一个预设一个文件**：`<support>/motion-presets/<id>.json`；
    状态文件 `<support>/motion-presets.json`（v3）保存按主题的 `bindings`
    （主题 id → 预设 id），没有条目的主题默认「主题默认」。导入 / 新建 / 覆盖主题会清除
    该主题绑定并回到「主题默认」。根节点把生效主题 id 同步给 `MotionPresetStore`，
    运行时通过 `MotionScope.preset` 注入。
- **位置与控件**页（`MotionTargetsPage`）：
  - 顶部固定预览舞台（按当前目标展示示例卡片 / 抽屉 / 点击文字 / 进度条 / 背景）。
  - 「目标位置」列表：每行显示目标名称、层级、当前程序与「选择」；浮层只列兼容程序，
    带当前状态（跟随默认 / 当前（叠加））；局部作用域可切换绑定方式「覆盖 / 叠加」，
    可「恢复默认」或「跟随默认」清除本位置绑定回落更宽作用域 / 内置默认；行内
    「新建成品」复制当前生效程序并绑定该位置。
  - 「我的动画」：只读列出 / 编辑 / 复制 / 删除自定义程序；删除程序会清理引用它的绑定，
    相关位置回落到默认；主题默认 / 非编辑自定义预设只读。
- **动画程序编辑页**（`MotionProgramEditorPage`）：
  - 顶部固定预览舞台与摘要，右上角「预览」重播；减少动画时不播放但保留静态示例。
  - 名称、效果层多选（至少保留 1 个、最多 6 层）、分层设置（每层可上移 / 下移、
    逐项调整白名单参数、用滑条设置开始 / 结束时间窗口）、档位、强度（0.75 / 1.0 / 1.25）、
    步进（平滑或 2–24 帧）、时长（0–6000ms 校验）、曲线；侧边栏目标额外提供菜单形态。
  - 修改效果 / 档位 / 强度 / 参数 / 步进 / 曲线 / 菜单形态时按草稿自动试播；
    切换层顺序或拖动窗口后松手重播；保存返回程序对象。
- **动画预览**页：
  - 顶部「当前主题 / 动画库」两个选项；当前主题列出全部全局触发器并显示实际程序摘要与
    「主题覆盖」标记，点击按当前方案播放一次。动画库展开单个触发器可试播该驱动白名单内
    的全部模板与三档位；「慢速 0.5×」只影响预览。示例舞台按驱动展示普通卡片、进度条、
    抽屉、点击文字、背景层；减少动画时显示提示不播放。

## 8. 内置主题

- 浅色（清透）：页面 / 退出 `fade`、弹窗 `scaleFade` 柔和、删除 `dissolve` 柔和、
  拖拽 `hover` / `pop`、进度 `fill`、按压 `press`、背景 `none`。
- 深色（沉静流光）：页面 `slideFade`、弹窗 / 浮层 `scaleFade`、删除 `dissolve` 强硬、
  内容 `scaleFade`、拖拽 `lift` / `pop`、进度 `blocks`、按压 `sink`、背景 `none`。
- 像素（深）（街机）：页面 `slideFade` 强硬、删除 `split`、进度 `runner`、按压 `squish`、
  拖拽 `tilt`、选项 `pop`、图片 `dissolve`、背景 `none`。
- 像素（浅）（纸艺）：页面 `scaleFade`、删除 `dissolve`、进度 `blocks`、按压 `sink`、
  拖拽 `hover`、选项 `pop`、背景 `none`。
- `SVG 测试` 主题包：在深色主题上覆盖页面 / 弹窗 `scaleFade` 强硬、删除 `dissolve`、
  进度 `runner`、按压 `squish`、拖拽 `tilt`、选项 `pop`，并把 `ambient` 绑定到
  `starfield`（配合 `backgroundMotion` 星光参数与极光背景）。
- 仓库 `themes/` 下 4 个内置 `.tooltheme` 与 `SVG 测试.tooltheme` 均写入新
  `motionProfile` 格式；不再包含旧 `motionEffects` 字段。

## 9. 测试与护栏

- 模型单测：`test/media/motion_architecture_test.dart` 覆盖 20 个触发器词表 / 分类 /
  驱动、全局条目与全部内置绑定完整性、模板驱动过滤、作用域 key 与 match 解析、程序 JSON
  往返（层数、时长、强度、步进、曲线、参数夹取）、作用域优先级、replace / add 叠层、none
  静音、预设 JSON 与快照、内置预设节奏与显式时长、主题 `motionProfile` 解析 / extends 合并 /
  导出与四套内置主题差异。
- 编辑与绑定界面：`test/widgets/motion_program_editor_test.dart` 覆盖参数步进、层增删 /
  重排、层时间窗口、步进切换、保存结果与时长校验；`test/widgets/motion_targets_page_test.dart`
  覆盖位置选择、覆盖 / 叠加模式切换、恢复默认与绑定更新；`test/widgets/motion_preset_page_test.dart`
  覆盖全局触发器选择器新建自定义程序、自动绑定、试播摘要与保存预设。
- 运行时与反馈：
  - `test/widgets/pixel_toast_test.dart`、`test/widgets/motion_toast_close_test.dart`：
    轻提示出现 / 退场分别使用 `surface.open` / `surface.close` 程序与独立时长、减少动画保持静态。
  - `test/widgets/soda_recommendation_test.dart`：推荐源点击默认飘雪消费指针不叠加全局烟花，
    其他位置点击播放根层全局烟花；`test/widgets/media_page_test.dart` 覆盖解析中卡片循环
    动画选择 / 减少动画静态；`test/widgets/bookmarks_motion_test.dart` 覆盖列表加入 / 删除 /
    拖拽落位；`test/widgets/pixel_pattern_test.dart` 覆盖 `ambient` + `backgroundMotion`
    星点层与减少动画静态；`test/widgets/theme_controller_test.dart` 覆盖主题包
    `motionProfile`、背景环境参数与主题包导入；`test/media/theme_ai_prompt_test.dart`
    校验 AI 提示词包含触发器清单、模板与参数白名单、`motionProfile` 格式。
- Golden：`goldens/custom_motion.png`（自定义动画页）、`goldens/motion_clips.png` /
  `goldens/motion_clips_tap.png`（位置与控件页）、`goldens/motion_clip_editor.png`
  （程序编辑页）、`goldens/drawer_stagger.png`、`goldens/pixel_toast*.png` 等；Golden 统一
  在 `MotionScope(reduceMotion: true)` 下拍静态帧，动画正确性由单测与预览页人工检查。
- 静态护栏：`test/widgets/design_system_test.dart` 扫描 `ui/` 与 `features/`，禁止硬编码
  颜色 / 字号 / 间距 / 动效时长 / `Icons.x`；新增效果必须发版在 `effects/` 实现并登记驱动、
  档位、参数规格、夹取与降级目标；主题 / 预设只能引用白名单模板与参数。
