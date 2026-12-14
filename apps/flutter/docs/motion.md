# UI 动画

动效层把「发生了什么」和「怎么演」分开：页面只触发事件或调用统一组件，
效果由当前主题的配方决定。主题可以换效果、调参数、设步进；不能注入动画代码。

## 1. 分层

```text
① 逻辑层（features）
   只发事件 / 调用统一组件，不知道动画长什么样
② 动效层（lib/ui/motion + lib/ui/theme/motion_recipe.dart）
   解析配方，唯一持有动画的地方
③ 主题层（.tooltheme 的 motionEffects）
   事件到配方的映射，导入即生效
```

- 配方模型在 `lib/ui/theme/motion_recipe.dart`（属于 token，随 `ThemePalette` 与
  `AppMotion.recipes` 构建）
- 运行时在 `lib/ui/motion/`：`MotionScope`（减少动画 / 倍速）、`MotionEffect` 与
  `buildMotionEffect`（效果渲染）、`PixelMotionExit`（列表项退场）、
  `buildMotionTransition` / `motionDurationFor`（转场）
- 页面只通过 `ui/ui.dart` 使用这些组件；组件不写死 `Duration` 或曲线

## 2. 事件词表（v1，共 14 个）

事件由 App 定义、固定枚举（`MotionEvent`）；主题只能映射已有事件，不能新增。
`motionEffects` 里出现未知事件键会被忽略。

| 事件            | 含义       | 默认效果  | 默认时长 | 已接入 | 允许 none |
| --------------- | ---------- | --------- | -------- | ------ | --------- |
| `pageEnter`     | 页面进入   | slideFade | base     | 是     | 否        |
| `pageExit`      | 页面退出   | slideFade | base     | 是     | 否        |
| `tabSwitch`     | Tab 切换   | fade      | fast     | 否     | 是        |
| `dialogOpen`    | 弹窗打开   | scaleFade | fast     | 是     | 否        |
| `dialogClose`   | 弹窗关闭   | scaleFade | fast     | 是     | 否        |
| `popoverOpen`   | 浮层打开   | scaleFade | fast     | 是     | 否        |
| `popoverClose`  | 浮层关闭   | scaleFade | fast     | 是     | 否        |
| `toastShow`     | 轻提示出现 | slideFade | fast     | 否     | 是        |
| `itemAdded`     | 列表项加入 | sizeFade  | fast     | 否     | 否        |
| `itemRemoved`   | 列表项删除 | sizeFade  | fast     | 是     | 否        |
| `contentSwap`   | 内容替换   | fade      | fast     | 否     | 否        |
| `submitSuccess` | 提交成功   | fade      | fast     | 否     | 否        |
| `submitFail`    | 提交失败   | fade      | fast     | 否     | 否        |
| `themeSwitch`   | 主题切换   | fade      | base     | 否     | 是        |

已接入的 7 个事件：

- `pageEnter` / `pageExit`：`pixelRoute` 的正向与反向转场，可分别设不同时长与效果
- `dialogOpen` / `dialogClose`：`showPixelDialog` 的进入与退出
- `popoverOpen` / `popoverClose`：`showPixelPopover` 的进入与退出
- `itemRemoved`：书签列表删除时的退场动画（`PixelMotionExit`）；数据立即删除，
  删除前的行保留快照播完退场再消失，后面的行随高度收缩让位

未接入的事件在「动画预览」页仍可试播（标「未接入」），主题可以提前写配方，
等后续接入自动生效。底部动作表（`showPixelActionSheet`）暂用原有滑入过渡。

## 3. 效果词表与预设

| 效果        | 说明                 | 可覆盖参数（白名单） | 柔和 / 标准 / 强硬      | 降级目标 |
| ----------- | -------------------- | -------------------- | ----------------------- | -------- |
| `fade`      | 纯淡入淡出           | 无                   | 相同                    | fade     |
| `slideFade` | 淡入 + 位移          | `dx` / `dy`（比例）  | dy: 0.012 / 0.02 / 0.06 | fade     |
| `scaleFade` | 淡入 + 缩放          | `scale`（0.5–1.0）   | 0.99 / 0.98 / 0.93      | fade     |
| `sizeFade`  | 高度收缩 + 淡出      | 无                   | 相同                    | fade     |
| `none`      | 无动画（仅装饰事件） | 无                   | —                       | none     |

- 别名：`slide` → `slideFade`、`scale` → `scaleFade`、`size` → `sizeFade`
- `params` 只接受当前效果白名单里的字段，其余静默忽略；写了 `params` 时先取对应
  预设档位的默认参数，再用白名单参数覆盖
- 每个效果声明降级目标（`MotionEffectKind.fallback`）；当前版本效果都很轻，
  降级字段先作为规则与模型保留，后续重效果（如位图粉碎）按它自动降级

## 4. 配方格式（`motionEffects`）

`theme.json` 顶层新增可选的 `motionEffects` 段，`motion` 段继续管基础时长与曲线，
两者互不影响。`theme.json` 版本号不变：没有该段的旧包全部用默认配方，新包给旧版
App 时旧版忽略该段。

```json
"motionEffects": {
  "pageEnter": {
    "effect": "slideFade",
    "preset": "strong",
    "duration": 260,
    "curve": "easeOutCubic",
    "steps": 8,
    "params": { "dy": 0.04 }
  },
  "itemRemoved": { "effect": "sizeFade", "preset": "soft" },
  "toastShow": { "effect": "none" }
}
```

字段规则：

- `effect`：效果名；未知名字忽略；语义事件写 `none` 直接拒绝（回落到默认效果）
- `preset`：`soft` / `default`（或 `standard`）/ `strong`
- `duration`：毫秒，0–2000；缺省按事件的默认时长（`motion.fast` 或 `motion.base`）
- `curve`：`motion` 支持的曲线名（`linear` / `easeOutCubic` / `easeOutBack` 等）
- `steps`：2–24 的整数；按帧量化进度（像素主题用 8 帧）
- `params`：白名单参数，见上一节
- `extends`：按事件逐个合并，子主题写了的事件整条替换基础主题的同名条目，
  没写的事件继承基础主题
- 缺失事件回落内置默认配方

## 5. 语义 vs 表现

主题改「怎么演」，不改「演不演」：

| 可主题化（表现）                         | 不可主题化（语义）                                                               |
| ---------------------------------------- | -------------------------------------------------------------------------------- |
| 时长、曲线、步进帧数、方向、距离、透明度 | 删除、页面进入、弹窗开关、内容替换、提交失败必须有反馈                           |
| 效果类型选择与白名单参数                 | 装饰类（`toastShow` / `tabSwitch` / `themeSwitch`）可设 `none`，其余 `none` 被拒 |
| `extends` 的事件级覆盖                   | 手势跟随型（侧滑返回、拖拽排序、下拉关闭）结构固定                               |
|                                          | 数据驱动型（进度插值、数字滚动、倒计时）结构固定                                 |

手势跟随型与数据驱动型动画是固定实现，只能暴露参数调校，不进入配方词表；
要新增一种效果类型（如撕开、像素粉碎）必须发版在效果库实现。

## 6. 减少动画与预览

- 根节点 `main.dart` 用 `MotionScope` 包裹页面：`reduceMotion` 取
  「用户手动设置 > 系统 `MediaQuery.disableAnimations`」，为 true 时所有配方时长
  压到 0，转场与删除立即完成
- 设置 → **UI 动画**（在「外观」标题上方）：`减少动画` 复选框默认跟随系统；
  手动勾选后以用户为准，可点「跟随系统」清除；设置持久化在 `themes.json`
  （v7 增加 `reduceMotion` 字段，null 表示跟随系统）
- 设置 → UI 动画 →「动画预览」：列出 14 个事件，点一下按当前主题播放一次；
  可勾选「慢速 0.5×」；顶部显示该事件解析出的
  `事件 · 效果 · 预设 · 时长 · [帧数] · [未接入]`
- 主题作者改 `motionEffects` 后在预览页即可自查；预览页也遵循减少动画开关

## 7. 内置主题

- 浅色 / 深色：使用默认平滑缓动配方
- 像素（深）/ 像素（浅）：`pageEnter`、`itemRemoved`、`toastShow` 覆盖 `steps: 8`，
  其余事件保持默认；演示离散帧步进与平滑缓动的差异

## 8. 测试

- `test/media/motion_recipe_test.dart`：默认配方、配方字段解析、语义事件 `none`
  拒绝、装饰事件 `none` 允许、白名单参数、步进量化、`extends` 合并、像素主题 8 帧、
  降级目标与 14 个事件词表
- `test/widgets/motion_runtime_test.dart`：`pixelRoute` 读取进出配方与时长、
  减少动画时长归零、`PixelMotionExit` 退场与立即完成、倍速换算
- `test/widgets/settings_page_test.dart`：UI 动画小节位置在「外观」上方、减少动画
  开关与恢复跟随系统、动画预览打开与试播事件
- `test/media/theme_controller_test.dart`：`reduceMotion` 持久化与恢复跟随系统
- Golden 统一包在 `MotionScope(reduceMotion: true)` 下只拍静态帧，不锁动画中间帧；
  动画正确性由单测与预览页人工检查
