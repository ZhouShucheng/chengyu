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
- 运行时在 `lib/ui/motion/`：
  - `MotionScope`：统一承载减少动画与预览倍速，`scaleMotionDuration` 换算实际时长
  - `MotionEffect` / `buildMotionEffect`：按配方与进度渲染效果
  - `MotionReplay`：`trigger` 变化时原地重播某个事件的配方（Tab 切换、内容替换、
    提交反馈、主题切换、列表加入）；空闲时直接渲染 child
  - `PixelMotionExit`：列表项退场动画，结束后通知页面移除
  - `buildMotionTransition` / `motionDurationFor`：路由 / 弹窗 / 浮层 / 动作表共用转场
- 页面只通过 `ui/ui.dart` 使用这些组件；组件不写死 `Duration` 或曲线

## 2. 事件词表（共 16 个，全部已接入）

事件由 App 定义、固定枚举（`MotionEvent`）；主题只能映射已有事件，不能新增。
`motionEffects` 里出现未知事件键会被忽略。

| 事件            | 含义       | 默认效果          | 默认时长 | 允许 none | 接入位置                                                 |
| --------------- | ---------- | ----------------- | -------- | --------- | -------------------------------------------------------- |
| `pageEnter`     | 页面进入   | slideFade         | base     | 否        | `pixelRoute` 正向                                        |
| `pageExit`      | 页面退出   | slideFade         | base     | 否        | `pixelRoute` 反向                                        |
| `tabSwitch`     | Tab 切换   | fade              | fast     | 是        | `AppShell` 底部 tab 切换                                 |
| `dialogOpen`    | 弹窗打开   | scaleFade         | fast     | 否        | `showPixelDialog` 打开                                   |
| `dialogClose`   | 弹窗关闭   | scaleFade         | fast     | 否        | `showPixelDialog` 关闭                                   |
| `popoverOpen`   | 浮层打开   | scaleFade         | fast     | 否        | `showPixelPopover` 打开                                  |
| `popoverClose`  | 浮层关闭   | scaleFade         | fast     | 否        | `showPixelPopover` 关闭                                  |
| `sheetOpen`     | 动作表打开 | slideFade（dy=1） | base     | 否        | `showPixelActionSheet` 打开                              |
| `sheetClose`    | 动作表关闭 | slideFade（dy=1） | base     | 否        | `showPixelActionSheet` 关闭                              |
| `toastShow`     | 轻提示出现 | slideFade         | fast     | 是        | `showPixelToast` 进入与退出                              |
| `itemAdded`     | 列表项加入 | sizeFade          | fast     | 否        | 书签列表新增条目                                         |
| `itemRemoved`   | 列表项删除 | sizeFade          | fast     | 否        | 书签列表 / 搜索结果 / 回收站、解析历史清空、下载历史清空 |
| `contentSwap`   | 内容替换   | fade              | fast     | 否        | 书签搜索 / 管理 / 排序切换、解析历史与下载任务空状态切换 |
| `submitSuccess` | 提交成功   | fade              | fast     | 否        | JSON 工具结果卡片出现                                    |
| `submitFail`    | 提交失败   | shake             | fast     | 否        | JSON 错误卡片、账号资料 / 改密 / 登录注册错误提示        |
| `themeSwitch`   | 主题切换   | fade              | base     | 是        | 主题 id 变化时重播                                       |

说明：

- 删除类操作都采用「数据立即删除 + 删除前快照保留播完退场」：书签主列表（普通 /
  管理 / 搜索）、回收站单条与清空、解析历史清空、下载历史清空。后面的项随高度
  收缩让位；减少动画时立即完成。
- 轻提示走 Overlay + `toastShow` 配方，进入正向、退出反向，停留时长读
  `motion.toast`；同一时间只保留一条。
- 底部动作表的默认配方用 `defaultParams: {dy: 1}` 从底部整屏滑入；主题改
  `params.dy` 可调整滑入距离。
- `themeSwitch` 在 `AppShell` 检测主题 id 变化时重播，不是颜色插值。

## 3. 效果词表与预设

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
| `none`      | 无动画（仅装饰事件）         | 无                                                               | —                                                 | none     |

- 别名：`slide` → `slideFade`、`scale` → `scaleFade`、`size` → `sizeFade`、
  `tear` → `split`
- `params` 只接受当前效果白名单里的字段，其余静默忽略；数值越界会被夹到安全范围，
  整数参数（`cols` / `rows`）四舍五入
- 写了 `params` 时先取对应预设档位的默认参数，再用事件 `defaultParams` 与主题
  `params` 覆盖
- 每个效果声明降级目标（`MotionEffectKind.fallback`）。当前 `shatter` 抓取位图失败
  或尚未完成时会自动退回淡出；`split` / `dissolve` 是纯裁剪与 widget 复制，无额外资源
- `shatter` 通过 `RepaintBoundary.toImage` 抓图后切片绘制；`t >= 1` 时始终显示原
  child，抓图在后台完成，不阻塞交互

## 4. 配方格式（`motionEffects`）

`theme.json` 顶层新增可选的 `motionEffects` 段，`motion` 段继续管基础时长与曲线，
两者互不影响。`theme.json` 版本号不变：没有该段的旧包全部用默认配方，新包给旧版
App 时旧版忽略该段。

```json
"motionEffects": {
  "itemRemoved": {
    "effect": "shatter",
    "preset": "strong",
    "params": { "cols": 6, "rows": 3, "spread": 1.2 }
  },
  "pageExit": {
    "effect": "split",
    "preset": "standard",
    "duration": 260,
    "params": { "angle": 0, "gap": 0.2 }
  },
  "contentSwap": { "effect": "dissolve", "preset": "soft", "steps": 8 },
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
| 时长、曲线、步进帧数、方向、距离、透明度 | 页面进入、弹窗 / 浮层 / 动作表开关、列表增删、内容替换、提交结果必须有反馈       |
| 效果类型选择与白名单参数                 | 装饰类（`toastShow` / `tabSwitch` / `themeSwitch`）可设 `none`，其余 `none` 被拒 |
| `extends` 的事件级覆盖                   | 手势跟随型（侧滑返回、拖拽排序、下拉关闭）结构固定                               |
|                                          | 数据驱动型（进度插值、数字滚动、倒计时）结构固定                                 |

手势跟随型与数据驱动型动画是固定实现，只能暴露参数调校，不进入配方词表；
要新增一种效果类型必须发版在效果库实现。

## 6. 减少动画与预览

- 根节点 `main.dart` 用 `MotionScope` 包裹页面：`reduceMotion` 取
  「用户手动设置 > 系统 `MediaQuery.disableAnimations`」，为 true 时所有配方时长
  压到 0，转场、重播与删除立即完成
- 设置 → **UI 动画**（在「外观」标题上方）：`减少动画` 复选框默认跟随系统；
  手动勾选后以用户为准，可点「跟随系统」清除；设置持久化在 `themes.json`
  （v7 增加 `reduceMotion` 字段，null 表示跟随系统）
- 设置 → UI 动画 →「动画预览」顶部有两个选项，共用示例卡片、摘要、慢速 0.5× 与
  减少动画提示：
  - **当前主题**：列出全部 16 个事件，点击按当前主题解析出的实际配方播放一次；
    行内显示事件键、实际效果与预设（带步进时显示帧数），被当前主题
    `motionEffects` 显式覆盖的事件标「主题覆盖」，其余用默认配方
  - **动画库**：同样列出全部 16 个事件，点击事件在本行下方展开全部 8 种可视效果
    （不含 `none`）与柔和 / 标准 / 强硬三档预设；点效果或切预设立即试播，再次点
    事件收起。方向跟随事件（进入型从无到有，退出型从有到无），时长取事件默认
    档位（`fast` / `base`），曲线取主题标准曲线，保留事件自带默认参数（如动作表
    `dy = 1`），不读主题的 `motionEffects` 配方
- 顶部摘要显示 `事件 · 效果 · 预设 · 时长 · [帧数] · 参数`
- 主题作者改 `motionEffects` 后在「当前主题」自查；想比较同一事件换成其他效果
  用「动画库」试播；预览页也遵循减少动画开关

## 7. 内置主题

- 浅色 / 深色：使用默认平滑缓动配方
- 像素（深）/ 像素（浅）：`pageEnter`、`itemRemoved`、`toastShow` 覆盖 `steps: 8`，
  其余事件保持默认；演示离散帧步进与平滑缓动的差异

## 8. 测试

- `test/media/motion_recipe_test.dart`：默认配方、配方字段解析、语义事件 `none`
  拒绝、装饰事件 `none` 允许、白名单参数与越界夹取、步进量化、`extends` 合并、
  像素主题 8 帧、降级目标、16 个事件词表全部接入
- `test/widgets/motion_runtime_test.dart`：`pixelRoute` 读取进出配方与时长、
  减少动画时长归零、`PixelMotionExit` 退场与立即完成、`MotionReplay` 重播、
  动作表读取 `sheetOpen` / `sheetClose` 配方、新效果渲染、轻提示进入与自动消失、
  倍速换算
- `test/widgets/bookmarks_motion_test.dart`：书签加入按 `itemAdded` 入场、删除按
  `itemRemoved` 退场、回收站永久删除退场
- `test/widgets/motion_preview_test.dart`：当前主题列出全部 16 个事件并标出主题
  覆盖；动画库列出全部事件、展开 8 种效果与三档预设、切换效果 / 预设 / 事件并
  试播、收起；减少动画时不播放但仍可展开与切换选项
- `test/widgets/settings_page_test.dart`：UI 动画小节位置在「外观」上方、减少动画
  开关与恢复跟随系统、动画预览打开与试播事件
- `test/media/theme_controller_test.dart`：`reduceMotion` 持久化与恢复跟随系统
- Golden 统一包在 `MotionScope(reduceMotion: true)` 下只拍静态帧，不锁动画中间帧；
  动画正确性由单测与预览页人工检查
