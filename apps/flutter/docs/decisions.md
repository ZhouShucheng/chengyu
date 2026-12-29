# 决策记录

只记**已经定下、会长期约束实现**的选择。每条包含背景、决定、后果。

---

## ADR-0001 独立 Flutter 工程，不引用旧实现

**背景**
旧移动端由 WebView + Vue / Java 构建。把 Dart 混进同一个 app 目录会让 pnpm workspace、CI 与两套构建产物互相污染，旧组件也容易被顺手复用。

**决定**

- 客户端独立放在 `apps/flutter/`，与旧 Web 零代码引用
- 旧 Android 客户端已移除；旧 Web 冻结，只接受发版级修复
- 新工程只消费 `packages/contract` 的 schema 作为跨目录构建输入；解析逻辑在客户端用 Dart 维护，语义参考 `media-resolver`（见 ADR-0028）
- 新功能一律落在 `apps/flutter`

**后果**

- `apps/flutter` 不 import 旧工程的运行时源码
- 旧实现只保留在 git 历史与 `backup` 分支，不再维护

---

## ADR-0002 解析用 flutter_js，不用 WebView

> 已被 ADR-0028 取代：Flutter 客户端解析器改为 Dart 实现，不再使用 `flutter_js` / parse bundle。

**背景**
现有的 parse bundle 是 100 KB 的 IIFE，被设计成「只依赖注入的 `MediaHost`」。实测它不使用 `fetch`、定时器、`crypto`、`Buffer`、`TextEncoder`，只用到 `URL` 与 `signal.aborted`。用 WebView 跑它需要额外背一个 Chromium/WebKit 渲染栈，体积和内存都不划算，也违背「不用 WebView」的约束。

**决定**

- Android：`flutter_js` 内嵌 QuickJS（约 1 MB）
- iOS：`flutter_js` 走系统 JavaScriptCore（0 增量）
- Web：平台接口不返回 CORS 头，浏览器直连必然失败；解析走同源 `/api/direct`，**不加载 bundle**

**后果**

- 需要一层异步桥：JS 侧 `host.request()` 返回 Promise，Dart 侧用 request id 关联响应（见 `architecture.md`）
- 需要约 2 KB 手写 shim 补齐 `URL` / `URLSearchParams` / `AbortSignal`（QuickJS 没有 Web API）
- Phase 0 必须用**真实网络请求**验证异步桥，不能只跑固定样本
- esbuild 目标是 `es2022`，若 QuickJS 解析失败，追加一个 `target: es2020` 的 bundle 变体（不改现有消费者）

---

## ADR-0003 不做桌面端，但保留能力层结构

**背景**
工具类产品的桌面需求不明确；这台开发机没有显示器，`flutter run -d linux` 无法用于预览；macOS 构建成本高。

**决定**
只生成 `android` / `ios` / `web` 三个 runner。`lib/capabilities/` 的接口保持平台无关，将来加桌面只是「加一个 runner + 一个实现文件」。

**后果**

- `flutter create` 明确传 `--platforms=android,ios,web`
- 任何「顺手支持桌面」的依赖都不引入

---

## ADR-0004 依赖按体积决策，默认不手写平台代码

**背景**
Flutter 引擎会带来体积增量，但为了「省依赖」而手写通知、文件选择、权限这类平台代码，维护成本更高、更容易出平台差异 bug。早期把「不用某依赖」写成硬禁令，属于过度收紧。

**决定**

- 默认使用维护良好的包；判断标准是体积而不是「是否第三方」
- 预估增量 ≤ 2 MB 直接用；> 2 MB 先说明用途、体积、替代方案，**等确认**后再加
- 体积以 CI 实测的 APK / Web 产物体积差为准
- 不提前引入未使用的插件（原生代码会进包）
- 不设 APK 硬上限；CI 报告各 ABI 体积，单次 +5 MB 或较上一版 +20% 需说明原因

**后果**

- 跨端 HTTP 用 `http`；`dart:io HttpClient` 只出现在 native 能力层
- 通知、文件选择这类插件到 Phase 2 / 4 再引入并量体积
- 每个引入依赖的提交附 APK 前后体积对比

---

## ADR-0005 侧载包固定使用仓库内调试 key 签名

**背景**
Flutter 的 release 模板默认沿用 debug 签名，但 CI 的 `~/.android/debug.keystore` 每次 runner 重建，导致每个 APK 的签名都不同；手机上只能先卸载旧包，数据也随之丢失。

**决定**
在 `apps/flutter/android/app/debug.keystore` 放一把固定调试 key，并在 `android/app/build.gradle.kts` 里把 debug signingConfig 指向它；release 继续使用这个 config。`.gitignore` 只放行这一个 keystore。

**后果**

- 本地与 CI 签名一致，后续 APK 可以直接覆盖安装
- 这把 key 是公开的调试 key，不能用于应用商店；将来上架需要另建 release key 和签名流程

---

## ADR-0006 任务用 JSON 落盘 + 原生前台服务，不引通知插件

**背景**：Phase 2 需要「离开页面 / 锁屏继续下载、完成后通知、重启恢复」。

**选择**：

- 未结束任务写 `<support>/tasks.json`，启动时把 `downloading` 转成 `paused`，让用户继续；不静默续跑
- 临时目录按 `<taskId>` 隔离，启动时清理不属于任何已恢复任务的目录
- Android 用 Kotlin `DownloadService` + `Notification.Builder` 直接实现前台服务与通知，Dart 通过 `chengyu/notify` 驱动
- 不引入 `flutter_local_notifications`：只需要一条下载通知，原生实现更可控、无额外插件体积

**代价**：iOS / Web 需要各自实现通知；目前走无操作桩。

## ADR-0007 主题包只接受受控 token 与资源，不执行样式

**背景**：主题包不能执行任意样式；Flutter 没有 CSS，逐条属性执行等于重新造一个样式引擎。

**选择**：

- `.tooltheme` zip 读取 `theme.json`：`ThemePalette` 色板 + `metrics` / `radii` /
  `motion` / `icons`，以及受控资源（字体 / 背景 / 预览图 / 图标位图）
- 布局结构仍由组件决定；主题只改 token 与资源，不能注入代码
- 内置主题也是 `ThemePalette`，与导入包同一条路径
- 内置 id 冲突时导入为 `<id>-custom`，避免遮蔽；同 id 自定义主题再次导入为覆盖

**后果**：主题表达力比 CSS 弱，但不会破坏可读性与布局；字体、背景、预览图与图标位图作为受控资源随主题包分发。

## ADR-0008 账号 / 同步走条件导入的 `SyncApi`，Token 进保险库

**背景**：Flutter 需要和旧 Web 共用云端账号、书签和平台 Cookie；Web 端不能用 `dart:io`。

**选择**：

- `lib/capabilities/sync/`：`SyncApi` 接口 + `sync_io.dart`（`HttpClient` + Bearer）+ `sync_stub.dart`（不支持）
- `AccountStore` 管登录态、rev、冲突与 Cookie 同步；书签文档保持 `{ version: 1, sort, root }`
- 账号 Token、平台 Cookie、第三方密钥都进 `capabilities/vault`；普通状态写 `account.json`，不写明文密钥
- 冲突不自动合并：远端 `rev` 与本地不一致时让用户选「用本机覆盖 / 恢复云端」

**后果**：Web 端账号同步在 Phase 7 接同源 Cookie；iOS 需要 Keychain 实现后才能启用同样的流程。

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

## ADR-0010 主题色是运行时用户覆盖，不写入主题包

**背景**：用户希望像其他软件一样自定义强调色；主题包是纯数据、可分享，把用户颜色写回包会覆盖作者设计，也会在换设备后分不清颜色来源。

**决定**：

- `ThemeController` 按主题 id 保存 `enabled` + `color`，存在本机 `themes.json`（v4 `accents`）
- `PaletteTheme.accentOverride` 只影响 `buildTokens`，`palette` 保持作者原值；导出仍是原色
- 只覆盖强调色体系：`accent` / 派生 `accentDark` / `selection` / `onAccent`；`focus` 只在原本跟随强调色时跟随
- 取色器手写 HSV + 十六进制，不新增依赖；主题包格式不增加字段

**后果**：用户配置不随主题包分享、不跟账号同步；主题包保持 v1 兼容；切换主题时各自记住颜色。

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

## ADR-0014 取色器改为锚定浮层并实时预览

**背景**：居中对话框挡住整个页面，用户调色时看不到实际效果。

**决定**：

- 新增 `showPixelPopover`：用透明遮罩的 `showGeneralDialog` 把小面板贴着触发按钮弹出，上下自动翻转并夹在屏幕安全区内；键盘弹出时避让
- 浮层宽度 / 最大高度进 `AppMetrics`，主题可覆盖
- `showPixelColorPopover` 拖动即回调预览，页面实时变色；关闭时控制器只写一次 `themes.json`
- 浮层内提供预设、对比度提示、自动调整到可读与「恢复默认 / 跟随整体」；点空白、返回键、完成都关闭
- `PixelColorPicker` 支持外部改色同步，预设与自动调整能刷新面板和十六进制输入

**后果**：不再用 `showPixelColorPicker` 居中对话框；需要 widget 测试验证浮层贴锚点、当前页仍可见、实时回传与关闭行为。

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

## ADR-0019 动画第二批次：全事件接入与新效果库

**背景**：ADR-0018 的首批只接入了页面 / 弹窗 / 浮层 / 书签主列表删除，其余事件只能预览；同时需要验证「主题自定义完全不同的删除动画」（如撕开、粉碎）能否落地。

**决定**：

- 事件词表扩到 16 个并全部接入：新增 `sheetOpen` / `sheetClose`（动作表，默认 `dy = 1` 从底部滑入）；接入 `tabSwitch`（AppShell）、`themeSwitch`（AppShell 检测主题 id 变化）、`toastShow`（Overlay 轻提示，替换 Material SnackBar）、`itemAdded` / `itemRemoved`（书签主列表 / 搜索 / 回收站、解析历史、下载历史）、`contentSwap`（书签视图切换、解析历史与下载任务空状态）、`submitSuccess` / `submitFail`（JSON 结果卡片与账号表单错误）
- 效果库新增 `split`（撕开：沿过中心直线裁剪成两半并分开旋转）、`shatter`（粉碎：`RepaintBoundary.toImage` 抓图后按网格切片飞散，抓图失败退回淡出）、`dissolve`（溶解：按固定格子噪声逐格消失）、`shake`（横向衰减抖动）；`submitFail` 默认效果改为 `shake`
- 每个新效果声明三档预设、参数白名单与越界夹取；`shatter` 降级到 `dissolve`，再降级到 `sizeFade`
- 删除类操作统一为「数据立即删除 + 删除前快照播完退场」；新增 `MotionReplay` 承接原地重播型事件（Tab / 主题切换、内容替换、提交反馈、列表加入）
- 轻提示不再使用 `SnackBar`，改为 Overlay + 配方；停留时长仍读 `motion.toast`
- 预览页自动列出 16 个事件与全部效果，不再标记未接入

**后果**：主题包现在可以对 16 个事件选择 9 种效果并调参（包括撕开、粉碎、溶解、抖动）；新增效果类型仍需发版；`shatter` 有抓图开销，低端机手动设置里可开启「减少动画」或由主题改用 `dissolve` / `split`。

## ADR-0020 统一动效目录、事件驱动类型与效果白名单

**背景**：之前只把过渡 / 删除等事件纳入配方，按钮按压、进度条、背景星点、拖拽抬起仍是组件里的固定动画；事件与效果模型也放在 `ui/theme/`。这样后续想给进度条加「小人跑 / 小猫跑」等效果、或把新事件做成可配置动画，都要跨目录修改且缺少兼容性约束。

**决定**：

- 所有 App 自定义 UI 动画代码迁入 `lib/ui/motion/`：`events/`（事件词表、驱动类型、白名单）、`effects/`（效果词表、预设、参数、渲染、星点）、`recipe/`（配方解析与白名单校验）、`runtime/`（范围、转场、进度、按压、自动退场、拖拽抬起）；`theme/` 只保留令牌与原始配置数据
- `MotionEvent` 增加 `MotionDriver`（enter / exit / replay / state / progress / ambient / gesture）和 `allowedEffects` 白名单；主题写白名单外效果会拒绝并回落到事件默认效果
- 事件扩到 20 个并全部接入：新增 `progressUpdate`（进度条，白名单 `fill`）、`buttonPress`（按钮按压，白名单 `press`）、`backgroundAmbient`（背景星点，白名单 `starfield` / `none`）、`reorderLift`（拖拽抬起，白名单 `lift`）；对应效果加入效果库并有预设与参数夹取
- 进度条改用 `MotionProgress` 驱动、按钮改用 `MotionPress`、轻提示改用 `MotionAutoDismiss`、书签拖拽改用 `buildMotionReorderLift`；减少动画统一走 `MotionScope`
- 旧 `backgroundMotion` 继续兼容：未写 `backgroundAmbient` 时自动视为 `starfield`；显式写 `none` 可关闭；星点参数仍读 `backgroundMotion`
- 动画预览页两个选项都列出全部 20 个事件：当前主题每个事件显示唯一生效配方；动画库按事件白名单展开可选效果并试播，按驱动类型显示对应示例
- 主题包格式向后兼容：`motionEffects` 仍是事件 → 单条配方，旧包缺新事件用默认值；主题不能注入代码，新增效果类型仍需发版

**后果**：App 内自定义动画都可通过事件白名单与效果库统一管理和主题化；进度条等数据驱动 / 手势动效也能按事件选择兼容效果，不兼容搭配（如进度条写撕开）会被白名单拒绝；以后新增动画只需在 `ui/motion/effects/` 实现并加入相关事件白名单。

## ADR-0021 动画配方字段 preset 更名为 tier，预览页顶部固定

**背景**：动画预览里用「预设」称呼 `柔和 / 标准 / 强硬` 不准确，主题包 JSON 字段也叫 `preset`；同时预览页整个页面一起滚动，调参时示例卡片与慢速开关容易被滑出屏幕。

**决定**：

- 主题包 `motionEffects` 条目的字段 `preset` 更名为 `tier`（档位），内部 `MotionPreset` 更名为 `MotionTier`、`MotionRecipe.tier`；旧主题包的 `preset` 仍兼容导入，导入时迁移为 `tier`，重新导出只写 `tier`
- 动画预览页顶部（标题、两个选项、示例、摘要、慢速 0.5×）固定，不再随事件列表滚动；只滚动事件列表
- 删除动画库标题副标题的引导提示；摘要未选事件时不显示空提示
- 事件行去掉左侧播放图标；动画库行右侧箭头收起向右、展开向下
- 展开面板改为「档位」（三项一行）在上、「动画效果」（两列）在下

**后果**：界面与主题包字段都用「档位 / tier」；旧主题包无需手动修改即可导入，新导出的包统一使用 `tier`。

## ADR-0022 淡入效果区分、白名单收紧与事件 / 效果扩展

**背景**：`fade` / `slideFade` / `scaleFade` 标准档参数过小（位移 2%、缩放 98%），预览里几乎一样；`split` / `shatter` 的进度方向与退出流程不一致，会在关闭 / 删除时反向拼回；`shake` 被放进所有过渡事件白名单但本身不改变可见性；进度条、按钮按压、拖拽抬起、背景动效各自只有一个效果可选；选项切换、图片出现、拖拽落下还没有独立事件。

**决定**：

- `slideFade` 档位改为 dy 0.04 / 0.10 / 0.22，`scaleFade` 改为 0.96 / 0.90 / 0.80；预览通用示例卡片加高到 `buttonHeight * 2`
- 效果统一方向约定：0 = 消失 / 初始，1 = 完整 / 静止；重写 `split` / `shatter` 让退出真正撕开 / 粉碎，`shatter` 不再在末帧闪回
- 效果增加 `motionEffectDrivers` 能力声明；白名单收紧：进入事件只允许核心 5 种（fade / slideFade / scaleFade / sizeFade / dissolve），退出事件额外允许 `split` / `shatter`，`shake` 只允许 `submitFail`，`none` 只允许装饰事件与背景动效
- 事件扩到 23 个：新增 `selectionToggle`（复选框 / 分段 / 颜色选项，白名单 pop / fade / scaleFade）、`imageReveal`（图片首帧出现，白名单 fade / scaleFade / dissolve）、`reorderSettle`（书签拖拽落位，白名单 pop / fade / scaleFade）
- 新增 9 个效果：`runner`（像素小人跑）、`blocks`（分段填充）、`squish`（压扁）、`sink`（下沉）、`tilt`（倾斜抬起）、`hover`（上浮抬起）、`rain`（雨滴）、`bubbles`（光点）、`pop`（回弹）；环境背景层用 `PixelAmbientBackdrop` 按 `backgroundAmbient` 配方在星点 / 雨滴 / 光点间切换，参数复用 `backgroundMotion`

**后果**：三种淡入实际与预览都明显不同；白名单只保留能正确表现的搭配，并扩展了稀疏事件的可选效果；新增动画事件接入时仍按驱动能力 + 白名单组织。

## ADR-0023 像素主题改回平滑动画，预览页收紧布局

**背景**：内置像素深 / 浅主题给 `pageEnter` / `itemRemoved` / `toastShow` 写了 `steps: 8`，在动画预览里点击默认的 `pageEnter` 或其他被覆盖事件时，以及进入页面时，动画被量化成 8 帧，看起来像卡顿；预览页还有一句“点击事件，按当前主题播放一次。”提示，通用示例卡片因固定高度与内部列撑满导致下方留白远大于上方；慢速复选框固定在顶部却没有下边距，列表滚动上去时内容贴着它被裁切。

**决定**：

- 移除像素深 / 浅主题的 `motionEffects` 8 帧覆盖，四个内置主题统一使用平滑缓动；`steps` 能力保留给主题包显式配置
- 删除动画预览页“点击事件，按当前主题播放一次。”提示（减少动画提示保留）
- 通用示例卡片去掉固定高度与 `Align` 包裹，由面板内边距紧贴内容，上下留白一致
- 慢速复选框下方增加 `metrics.md` 间距，列表滚动视口与固定顶部拉开距离

**后果**：像素主题换肤不再附带卡顿动画；预览页示例卡片更紧凑、列表滚动时不会紧贴复选框被裁切；自定义主题包仍可用 `steps` 获得步进效果。

## ADR-0024 一个主题对应一个 .tooltheme 文件

**背景**：此前自定义主题的色板全部内嵌在 `<support>/themes.json` 的 `custom` 数组里，资源散落在 `<support>/themes/<id>/` 目录；内置主题只有 Dart 常量，没有可直接导入的独立主题文件。虽然界面导入 `.tooltheme` 后能使用，但存储与分发都不是「一个主题一个文件」。

**决定**：

- 自定义主题改为 `<support>/themes/<id>.tooltheme`，每个文件是完整 zip（`theme.json` + 字体 / 背景 / 预览 / 图标资源）；导入 `.tooltheme` 或 JSON 都写成单个主题文件
- 启动时扫描 `themes/*.tooltheme` 恢复自定义主题；`themes.json` 升到 v8，只保存 mode / selected / quickButton / reduceMotion / overrides，不再内嵌 `custom`
- 旧版 v7 的 `custom` 条目启动时自动迁移为独立 `.tooltheme` 文件，并清理旧资源目录
- 内置 4 套主题的对应 `.tooltheme` 文件放在 `apps/flutter/themes/`，与 `SVG 测试.tooltheme` 一起构成现有 5 个主题文件；内置 id 冲突仍自动改成 `<id>-custom`
- 删除自定义主题时同时删除对应 `.tooltheme` 文件

**后果**：主题数据与资源都封装在一个可导入 / 导出的文件里，复制一个文件即可迁移或分享主题；应用状态文件不再随主题资源变大。

## ADR-0025 UI 动画设置改为三段动画开关

**背景**：原来的「减少动画」复选框默认跟随系统，并附带状态文字与「跟随系统」按钮；用户容易把“减少动画”误解为按内存动态降级，也不清楚跟随系统的含义。默认主题已经使用「跟随系统 / 日间 / 夜间」三段选择，交互更直接。

**决定**：

- 设置 → UI 动画去掉复选框、状态说明和「跟随系统」按钮，改为标题「动画开关」+ 三段选择 `跟随系统` / `开启` / `关闭`
- 复用默认主题的 `PixelSegmented` 样式与位置；`跟随系统` 映射 `reduceMotionOverride = null`，`开启` 映射 false（正常播放），`关闭` 映射 true（动效时长归零、背景静止）
- 持久化格式不变，仍为 `themes.json` 的 `reduceMotion` 字段；不迁移旧数据
- 同步更新设置页 golden 与动画设置测试

**后果**：动画开关语义与默认主题一致，用户可直接选择开启动画、关闭动画或跟随 Android 无障碍设置，不再需要理解“减少动画”与额外清除按钮。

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

## ADR-0027 动画预设一预设一文件、通用内置预设与主题内置动画

**背景**：ADR-0026 把全部自定义动画预设内嵌在单个 `motion-presets.json` 中；后来希望统一到一个目录按文件管理，并为 App 提供两套不可编辑的通用内置动画预设，同时给现有 5 个主题包各配一套符合主题气质的 `motionEffects`。

**决定**：

- 自定义动画预设改为一个预设一个文件：`<support>/motion-presets/<id>.json`；`motion-presets.json` 升到 v2，只保存 `selected`；旧 v1 内嵌 `presets` 启动时自动拆分迁移
- 仓库新增 `apps/flutter/motion-presets/`，内置两个通用预设「轻简」「灵动」各占一个 JSON 文件；App 中由 `builtInMotionPresets` 提供，不能编辑 / 重命名 / 删除，可被选中并持久化 `selected`；自定义名称不能与内置名重复
- 通用内置预设出现在「当前主题」之后、自定义预设之前，并参与两行溢出与「更多」胶囊；编辑自定义预设时内置预设不可切走
- 5 个主题包写入各自 `motionEffects`：浅色清透淡入 + 溶解 + 上浮；深色流光分段进度 + 下沉 + 强硬溶解；像素（深）街机小人跑 + 压扁 + 撕开 + 倾斜；像素（浅）纸艺缩放进入 + 分段 + 下沉 + 上浮；SVG 测试极光强硬缩放 + 溶解 + 小人跑 + 压扁 + 保留高清极光背景与原有星点动效
- 同步更新仓库 `themes/` 下 4 个内置 `.tooltheme` 与 `SVG 测试.tooltheme`，并导出到下载目录

**后果**：动画预设与主题一样按目录和单文件管理、便于备份分发；用户开箱即可切换两套通用内置动画，5 个主题切换时自带明显不同的动效风格。

## ADR-0028 客户端解析器从 JS 迁移为 Dart

**背景**：原架构让 Android / iOS 通过 `flutter_js` 运行 `media-resolver` 构建的 parse bundle，以复用服务端 TypeScript 解析器。实际运行中这带来 `flutter_js` 原生库、QuickJS shim、Dart↔JS 异步桥、Node / QuickJS / JSC 多运行时语义差异和只能真机验证的限制；客户端解析源码规模可控（三平台适配器与共享逻辑约 4,700 行 TypeScript），改为 Dart 后可以与 Flutter 其余代码一起测试、调试并在 Android / iOS 间统一。

**决定**：

- Flutter Android / iOS 在 `lib/capabilities/parse/src/` 用纯 Dart 重写三平台解析器、文件名 / 命名 / `MediaPlan` 映射、直链探测与第三方回退；通过 `ParseHost` / `ParseTransport` 注入网络、hash、状态与凭据，纯解析文件不 import `dart:io`
- 移除 `flutter_js` 依赖、`assets/js` 的 parse bundle / shim / 宿主桥、QuickJS 检查脚本与 `quickjs` CI job；设置页自检改为 Dart 解析器、固定样本解析链路与 ffmpeg 三段
- 服务端 `apps/services/media-resolver` 继续保留 TypeScript 解析器，服务 Node / 云端 / 旧 Web；两侧以固定样本、错误码和 `MediaPlan` 契约对齐，平台改版时同步修改
- Web 仍受 CORS 限制，Phase 7 走同源 `/api/direct`，不加载本地 Dart 解析器

**后果**：

- 客户端不再依赖 JS 引擎与异步桥，APK 去掉 `flutter_js` 原生库与约 106 KB parse bundle 资源，解析 bug 可以用 `flutter test` 直接复现
- 解析实现变为 TypeScript（服务端）+ Dart（客户端）两份，需要固定样本与测试防漂移；新增平台或平台改版要同步两边
- `apps/flutter/docs/plan.md`、`architecture.md`、`capabilities.md`、`testing.md` 与仓库/子项目 `AGENTS.md` 同步更新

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

## ADR-0029 解析 / 下载历史迁移到本地 SQLite

**背景**：解析历史与下载历史原本各自写入 `<support>/parse-history.json` / `media-history.json`，每次变更整份重写且最多保留 50 条；后续还要增加音乐下载、记账等会持续增长并需要筛选、汇总、分页的结构化数据，JSON 全量读写与固定条数上限不再合适。

**决定**：

- 新增平台能力 `LocalDatabase`（`lib/capabilities/storage/`），Android / iOS 用 `sqflite` 系统 SQLite，数据库文件 `<support>/chengyu.db`；Web 没有本地 SQLite，工厂返回 null 并退回原 JSON sink
- 表结构由 `PRAGMA user_version` 管理；当前 schema v1 建 `parse_history`（`input` 主键 + 索引）、`media_history`（自增 id + 索引）
- 首次建库在事务内导入旧版 `parse-history.json` / `media-history.json`（保留字段与顺序），旧 JSON 留作备份但不删除；版本号只升一次，清空历史后重启也不会重新导入
- 移除 50 条硬限制：两个 store 每次读取 50 条，列表底部「加载更多」按 offset 继续取；解析历史按 input 去重后置顶，下载历史追加在前
- 数据库后续操作失败或不可用时，解析 / 下载历史 sink 继续使用 JSON 文件兜底；设置、主题、书签、账号与 `tasks.json` 仍保持 JSON，凭据继续走 Keystore / Keychain vault
- `sqflite_common_ffi` 仅作 `dev_dependencies` 在宿主机单测中跑真实 SQLite；记账 / 音乐等新功能后续在同一数据库按功能建表

**后果**：解析 / 下载历史可无限保留并分页查看，旧数据首次启动自动迁移且不丢失；APK 增加 `sqflite` 插件（使用系统 SQLite，不打包额外 native 库）；Web 端仍为无持久化的会话行为，待 Phase 7 处理。

## ADR-0031 首页卡片与三横线侧边栏动画

**背景**：首页卡片点击后页面切换过于生硬；顶部三横线打开侧边栏时按钮仍保持静态图标，缺少与抽屉滑入呼应的形态变化。三横线还要按最终视觉要求把长度比例改为第一根 1、第二根 0.75、第三根 0.5，颜色与模块标题文字一致。

**决定**：

- `PixelMenuButton` 三条横线宽度比例改为 `[1, 0.75, 0.5]`，颜色读取标题文字 token（`type.heading.color`），打开进度由 0 到 1 时上 / 下两条收拢旋转成 X、中间线缩短淡出、颜色过渡到强调色
- 菜单按钮从 `HomeHub` 移到 `AppShell` 叠在 `PixelDrawer` 之上；同一 `AnimationController` 驱动抽屉与三横线，打开 / 关闭分别读取 `drawerOpen` / `drawerClose` 配方时长与进度曲线，关闭后反向恢复三横线；返回键、遮罩与按钮都走同一状态
- `PixelDrawer` 改用 `buildMotionEffect` + 配方进度渲染遮罩与面板；移除旧关闭图标按钮，`drawerHeader` 从菜单按钮下方开始
- 首页磁贴点击增加 `MotionPress` 按压回弹（复用 `buttonPress` 配方），模块页切换改为 `jumpToPage` + `MotionReplay(homeCardOpen)`，默认 `scaleFade` 从当前档位缩放到 1 并淡入
- 新增事件 `drawerOpen`、`drawerClose`、`homeCardOpen`（事件词表共 26 项）；内置预设 JSON、配方测试、文档计数同步更新；减少动画时时长归零，直接切换终态

**后果**：卡片点击与抽屉开合都有可被主题 / 自定义预设覆盖的动画；三横线比例与颜色符合首页标题栏视觉；新增事件进入动画库与自定义预设并可被主题 `motionEffects` 覆盖。

## ADR-0032 整体动画成品与自定义拼装

**背景**：事件级配方一个事件只能选一个效果，无法表达“首页卡片打开 / 三横线侧边栏各内置两套可切换整体动画”，也不能给操作或单个按钮组合多个效果；把内部轨道直接暴露给用户又会造成多动画并存的混乱。

**决定**：

- 新增 `MotionClip` 整体动画成品：范围 `control` / `enter` / `drawer`，1–4 个白名单效果层（`control` 只允许 `press` / `squish` / `sink`，`enter` / `drawer` 只允许核心 5 种进入效果），统一档位、0.75–1.25 强度、时长、曲线与步进；`drawer` 额外带 `menuMorph`（`foldX` 收拢成 X / `staggerFold` 错峰折叠）
- 内置成品：首页卡片打开 `builtin-enter-pop`「弹起缩放」与 `builtin-enter-slide`「上滑淡入」；三横线侧边栏 `builtin-drawer-fold-x`「三线收拢成 X」与 `builtin-drawer-stagger`「三线错峰折叠」；控件按压 `builtin-control-press/squish/sink`
- 操作只选一个成品：`MotionOperation`（`homeCardOpen` / `drawerToggle`）→ 成品 id；`AppShell` / `PixelDrawer` 按成品渲染面板与遮罩，`PixelMenuButton` 按 `menuMorph` 绘制两种顶部形态；`MotionReplay` 在 `homeCardOpen` 时按成品渲染页面进入
- 控件专属绑定：`MotionControlAnchor` 注册表（`home.tile.parse/music/ledger/notes`、`parse.submit`、`any.button`）；`MotionPress` 优先控件专属绑定，其次 `any.button`，未绑定回落 `buttonPress` 事件配方；`PixelButton` 支持 `motionId`
- 「动画成品」页：每个操作 / 控件只展示当前一个成品与兼容成品列表；自定义预设编辑态可复制内置 / 当前成品并调整档位、强度、时长、曲线或增删白名单效果层，也可通过「新建动画」选择范围后从白名单效果拼装新成品；删除成品同时移除引用并回落默认
- 持久化：`MotionPreset` 增加 `clips` / `assignments` / `bindings` 字段（旧预设缺省为空）；`ThemePalette` 支持可选 `motionClips` / `motionAssignments` / `motionBindings` 并解析进 `AppMotion`；内置预设与当前主题未显式配置时由事件配方合成并匹配对应内置成品
- 同步更新 `test/media/motion_clip_test.dart`、`test/widgets/motion_clip_page_test.dart`、`test/widgets/motion_clip_runtime_test.dart`、golden（`motion_clips.png`、`drawer_stagger.png`）与 `docs/motion.md` / `theming.md` / `testing.md`

**后果**：两个操作各有两套可直接切换的内置整体动画；用户能复制内置成品调参，也能从白名单效果拼装新成品并绑定到操作或具体控件；运行时仍统一受减少动画（归零）、白名单与主题 / 预设优先级约束。

## ADR-0033 统一「应用位置」与卡片打开整体动画

**背景**：ADR-0032 把操作动画与控件专属分成两块，且首页卡片行只绑定按下反馈；用户认为二者本质都是给某个位置选一个整体动画，而且首页卡片的特殊动画应当是从按下到打开页面的完整过程，不是只改按下那一下。单独的页面进入与卡片按压分离也不直观。

**决定**：

- 「动画成品」页去掉「操作动画 / 控件专属」两个分区，统一为 `应用位置` 列表：`首页卡片打开（默认）`、四张 `首页卡片 · 解析 / 音乐 / 记账 / 笔记`、`三横线侧边栏`、`解析页 · 解析按钮`、`通用按钮`；每行统一显示角色与当前成品、选择弹窗与复制 / 编辑 / 删除 / 新建入口
- `MotionClipScope` 由 `control / enter / drawer` 改为 `control（按钮按下） / cardOpen（卡片打开） / drawer（侧边栏开关）`；旧 `enter` 成品 JSON 按 `cardOpen` 兼容读取
- `cardOpen` 成品同时包含主体页面进入 `layers[]`（核心 5 种进入效果，必填 1–4 层）与卡片按下动作 `cardLayers[]`（`press` / `squish` / `sink`，可选最多 2 层）；内置 `builtin-enter-pop`「弹起缩放」与 `builtin-enter-slide`「上滑淡入」都包含 `press` 卡片动作
- 首页卡片行写入 `assignments['homeCardOpen.<id>']`，未写时跟随默认 `homeCardOpen`；卡片按下由该卡片生效成品的 `cardLayers` 驱动（为空才回落默认按钮按下），目标页进入由同一成品的 `layers` 驱动；点击顶部标题仍用默认成品
- `motionClipRuntime` 增加 `effectiveCardOpenClip` / `effectiveCardOpenClipFromConfig` / `cardPressClipFor`，`MotionReplay` 支持 `cardOpenTileId`、`MotionPress` 支持直接 `motionClip`；`HomeOverviewPage` / `HomeHub` 传递来源卡片 id 以按卡片成品打开对应页面
- 动画成品编辑器按播放方式展示：卡片打开可编辑卡片按下动作与页面进入效果；按钮按下名为按下动画；复制 / 调档位 / 强度 / 时长 / 曲线 / 拼装 / 主题与预设持久化能力保留
- 同步更新 395 项测试、动画成品页 golden、文档与 `AGENTS.md` 状态

**后果**：首页卡片位置选择的动画就是完整的“卡片按下 + 打开页面动画”，默认与单卡覆盖语义清晰；操作与按钮在同一个应用位置列表中管理，内部仍按播放方式校验可用效果白名单。

## ADR-0034 合并新建拼装、必选多选组合与就近选择浮层

**背景**：应用位置行同时提供「复制并调整」与「新建拼装」，两者只是初始草稿来源不同，入口重复；卡片按下被写成「（可选）」，但留空会暗中回落默认按钮按下，与完整卡片打开动画的语义不一致；页面进入允许临时全部取消，只在保存时报错；应用位置「选择」使用中心弹窗，点选后立即关闭，无法连续比较各成品在页面顶部预览里的效果。

**决定**：

- 行内合并为「新建拼装」：默认复制该位置当前生效成品（未绑定按钮用该范围默认模板），生成新 id / 名称并进入编辑页，保存后加入「我的动画成品」并绑定当前位置，原成品不变；右上角「新建动画」保留为不绑定位置的独立创建入口，「我的动画成品」保留编辑 / 复制 / 删除
- 编辑器保持白名单效果的多选组合（主体 1–4 层、卡片按下 1–2 层），但每组至少保留 1 个：只选中一个时再次点击不能取消选中；卡片打开去掉「（可选）」，旧预设 `cardLayers` 为空时读取兼容、编辑时默认补 `press`，保存校验卡片动作与页面进入均非空
- 应用位置「选择」改用 `showPixelPopover` 贴按钮弹出透明浮层（同层，当前页与顶部预览完整可见）；点选选项只更新当前选择与顶部预览试播，不关闭浮层，点击浮层外区域才关闭；浮层内高亮随选择即时切换
- 同步更新 `test/widgets/motion_clip_page_test.dart`、`motion_clips.png` / `motion_clip_editor.png` golden、`docs/motion.md` / `testing.md` 与 `AGENTS.md`

**后果**：应用位置行只有一个「新建拼装」入口，默认以当前生效成品为起点；多选组合仍可叠加，但不会保存空组；选择成品时可以在浮层不关闭的情况下连续切换并观察页面顶部预览。

## ADR-0035 「特殊位置动画」与「新建拼装」命名统一

**背景**：「动画成品」标题偏实现结果，和上一级给事件绑定动画效果的自定义动画页不够区分；这一页实际是给具体应用位置配置特殊动画。右上角 `+` 与行内「新建拼装」都是创建一个拼装动画，分开叫「新建动画」不够一致；编辑器里的「播放方式」实际选择的是按钮按下 / 卡片打开 / 侧边栏开关这类组件动画范围。

**决定**：

- 预设页入口和页面标题统一为「特殊位置动画」，「我的动画成品」改为「我的拼装」，空状态与删除确认同步使用拼装措辞
- 右上角独立创建入口和编辑器标题改为「新建拼装」，与行内复制当前位置成品的「新建拼装」保持一致；独立创建仍可选择组件动画且不绑定位置
- 编辑器范围标签「播放方式」改为「组件动画」，选项保持按钮按下 / 卡片打开 / 侧边栏开关
- 内部类名、字段与 JSON 结构不变；同步更新测试、golden 与文档

**后果**：界面文案直接对应用途，减少“动画成品 / 动画预设 / 播放方式”之间的歧义，已保存预设与主题包无需迁移。

## ADR-0036 动画预设按主题独立绑定

**背景**：动画预设原先只保存一个全局 `selected`，在「浅色」手动选择预设后切到「深色」、或导入 / 新建主题，仍沿用同一个全局选择；用户希望每个主题默认「当前主题」，只有手动切换预设后才把该主题与该预设绑定，切回该主题时恢复之前的选择。

**决定**：

- `motion-presets.json` 升级 v3，保存 `bindings: { themeId: presetId }`；未绑定的主题一律解析为「当前主题」，不写显式条目。`MotionPresetStore.selectedId` 改为当前生效主题的绑定结果，新增 `activateTheme` / `clearThemeBinding` / `bindingFor` / `bindings`
- 首次安装所有内置主题均无绑定（当前主题）；手动 `select` 或保存新预设只绑定当前生效主题；手动选回「当前主题」移除该主题绑定；删除预设清理所有引用它的绑定，删除主题清理该主题绑定
- 新建 / 导入 / 覆盖主题时 `ThemeController._installPalette` 选中新主题，并通过 `onThemeInstalled` 回调清除该主题旧绑定；删除主题通过 `onThemeUninstalled` 清理；根节点监听 `ThemeController` 与系统明暗变化，把当前生效主题 id 同步给 `MotionPresetStore`，导入 / 删除回调中同步激活新主题
- 旧版 v2 全局 `selected` 迁移为升级时当前生效主题的绑定；v1 内嵌预设继续拆分迁移。主题包与导出文件不包含本机绑定
- 同步更新单元测试、文档与 `AGENTS.md`

**后果**：每个主题独立保持自己的动画偏好，首次安装与新建 / 导入主题都从「当前主题」开始；手动切换后的绑定跨主题切换与重启保留。

## ADR-0037 可配置日间 / 夜间主题与删除确认

**背景**：默认主题解析原先固定日间使用「浅色」、夜间使用「深色」，用户无法把自定义或其他内置主题设为跟随系统的日间 / 夜间主题；主题设置页删除按钮对自定义主题直接执行删除，缺少二次确认，内置主题虽然被拦截但提示不够明确。

**决定**：

- `ThemeController` 增加 `dayThemeId` / `nightThemeId` 与 `setDayTheme` / `setNightTheme`，默认分别为 `light` / `dark`；`themes.json` 升级 v9 保存 `dayTheme` / `nightTheme`，旧状态缺省使用默认值，无效 id 自动回落并持久化
- 默认解析（跟随系统、固定日间、固定夜间、显式选择清空后的回落）统一使用日间 / 夜间绑定；显式选择的当前主题仍优先；删除自定义主题时清理相关绑定
- 主题设置页标题下方直接提供「日间主题」「夜间主题」两行（不再增加「跟随系统模式」标题，避免重复且覆盖固定日 / 夜模式），点击复用主题选择弹窗（不含「跟随默认」动作）；下方显示当前主题、操作按钮与主题色面板
- 删除主题改为二次确认弹窗；内置主题仍拒绝删除并提示「内置主题不能删除」
- 同步更新主题控制器 / 页面测试、主题设置页 golden 与文档

**后果**：跟随系统与固定日 / 夜模式都能使用用户选择的主题；删除自定义主题需明确确认，避免误删。

## ADR-0038 轻提示原子组件与就近锚点提示

**背景**："轻提示"原先直接在 `pixel_states.dart` 里拼 Overlay 气泡并固定在屏幕底部居中；用户操作页面中部按钮时视线也在中部，底部弹出的提示很难被发现，同时气泡样式和动画只能在内部写死或依赖全局 `toastShow`，无法作为通用原子组件复用。

**决定**：

- 新增 `lib/ui/primitives/pixel_toast.dart`：`PixelToast` 是纯视觉原子组件（消息 / 自定义内容、可选前后附件、可点按），默认颜色 / 圆角 / 内边距 / 文字全部来自 `ThemeTokens`，可通过 `PixelToastStyle` 逐项覆盖背景、前景、描边、圆角、内边距、文字、最大宽度与投影，未填字段回落主题
- `PixelToastAnimation` 可覆盖事件、`MotionRecipe` 配方与停留时长；`MotionAutoDismiss` 支持显式配方与停留时长，并修复减少动画时进度停在 0 导致不可见的问题（无动画时直接置为终态）
- `showPixelToast(context, message, anchorKey / anchorContext, style, animation)` 成为浮层宿主：解析锚点 `RenderBox` 相对 Overlay 的矩形，在锚点行正下方居中显示，底部空间不足自动翻到上方，始终夹在安全区并支持键盘避让；无锚点或锚点失效时回落到屏幕底部居中；同一时间仍只保留一条提示
- 主题设置页的 `新建 / 导入 / 导出 / 删除` 行作为锚点（点击删除内置主题的提示贴近按钮行）；设置页下载目录操作行、账号页资料 / 安全操作行、解析结果卡、书签页头部 / 管理行 / 单行操作、自定义动画编辑操作行等现有轻提示均绑定最近操作区域
- 同步更新 `docs/theming.md` / `motion.md` / `testing.md` / `AGENTS.md`、新增/更新 widget 测试与 `pixel_toast_pixel.png` golden

**后果**：轻提示成为可复用、可自定义样式与动画的原子组件；操作反馈出现在操作位置附近，一眼可见且不阻挡底层点击。

## ADR-0039 移除默认页面底部大留白并按需避让悬浮快捷按钮

**背景**：内置主题与兜底主题的 `pagePadding` 底部固定为 120dp，各页面把它作为 `ListView` / `PixelPageList` 的内边距。Flutter 会把底部 padding 算进滚动范围，导致首页、设置、自定义动画、自定义主题等页面内容结束后仍可向上滑出一大片空白；该留白原为底部标签栏 / 悬浮按钮预留，但标签栏现已放在滚动内容之外，二级页面也没有标签栏。

**决定**：

- `ThemePalette` 默认与 `AppMetrics` 兜底的 `pagePadding` 改为 `[16, 24, 20, 24]`，移除默认 120dp 底部预留
- 右下角悬浮快捷主题按钮的避让改为按需追加：`AppShell` 在 `quickButtonVisible` 为 true 时计算 `quickButton + lg`，通过 `bottomInset` 传给首页模块容器、书签页与工具页；各页把它作为列表底部的**最小总避让**（`max(基础底部内边距, bottomInset)`），不再叠加在基础 padding 上，避免放大滚动空白；按钮隐藏时为 0，设置页与主题设置、自定义动画等二级页面不追加
  - 该避让在 ADR-0040 中取消：快捷主题按钮改为真正悬浮并支持拖动后，列表恢复普通底部边距
- 首页模块通过 `HomeModuleScope.bottomInset` 把避让传给首页磁贴、解析页等滚动页面；`HomeHub`、`BookmarksPage`、`ToolsPage`、`MediaPage` 新增可选 `bottomInset` 参数，默认 0，保持独立使用与旧测试兼容
- 同步更新 `docs/theming.md`、`docs/testing.md`、新增 `test/widgets/page_scroll_test.dart`，并重出受底部内边距影响的解析结果 golden

**后果**：所有页面底部只保留正常 24dp 页边距，不再滑出大块空白；悬浮快捷按钮显示时仍能滚过最后一项，不会遮挡内容。

## ADR-0040 快捷主题按钮改为真正悬浮并支持拖动

**背景**：快捷主题按钮虽然使用 `Positioned` 浮在页面上，但为了避开按钮，列表底部仍保留 56dp 的快速主题按钮避让，内容不足时也会产生滚动空白；用户希望按钮真正悬浮，并允许长按拖到任意位置。

**决定**：

- 移除 `AppShell` / `HomeHub` / `HomeModuleScope` / 首页 / 解析页 / 书签页 / 工具页的 `bottomInset` 与快捷按钮避让；滚动列表恢复普通底部边距，内容不足时不再产生滚动空白
- 快捷主题按钮保持 `Stack + Positioned` 悬浮，始终显示，允许轻微遮挡最后一行；点击仍循环切换主题
- `PixelFloatingButton` 增加长按开始 / 移动 / 结束回调；快捷按钮包裹层按安全内容区计算边界，长按后跟随手指移动，越界时夹回可见区域
- `themes.json` 升级 v10，新增归一化 `quickButtonX` / `quickButtonY`（0–1），默认右下角；重启、切换标签和隐藏后重新开启均恢复保存位置，屏幕尺寸变化时重新夹取
- 同步更新 `test/widgets/page_scroll_test.dart`、新增 `test/widgets/quick_button_test.dart`、`theme_controller` 位置持久化测试与文档

**后果**：快捷主题按钮不再影响滚动与页面留白，用户可以长按把它拖到顺手的位置并跨重启保留。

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

## ADR-0042 首页透明底编辑按钮与多选首页编辑入口

**背景**：首页内容右上角的铅笔按钮带独立底色与描边，与带底纹的页面背景不一致；首页只能通过图标或长按进入编辑，缺少下拉进入方式；设置项需要同时启用多种入口，但不能全部关闭。

**决定**：

- `PixelIconButton` 增加可复用的 `transparent` 样式：不画底色与描边、保留标准图标尺寸和命中区域；首页铅笔 / 完成按钮使用透明底，让页面底纹透出，编辑态勾号仍用强调色
- 设置页新增「首页编辑」小节，标题直接为「首页编辑」；三个多选项：`显示图标` / `下拉编辑` / `长按编辑`；支持多选和三项全选，至少保留一项，最后一项再点不取消；默认仅选中 `显示图标`
- 三个选项保存在 `<support>/home-layout.json` 的 `editMethods[]`（与 `tiles[]` 同文件、v1 兼容）；旧配置缺失、未知或为空时回退为 `{icon}`；「重置布局」只重置磁贴，不修改编辑入口
- 首页行为：未编辑时只有开启「显示图标」才显示右上角铅笔，进入编辑后完成按钮始终显示；「下拉编辑」开启时仅首页模块列表已在顶部并真实向下拖动超过 `buttonHeight × 1.5` 才进入编辑，短内容也可下拉，编辑态与惯性滚回顶部不触发；「长按编辑」开启时长按磁贴进入并选中该磁贴
- 同步更新布局 / 首页交互 / 设置页测试、`home.png` / `home_edit.png` / `settings.png` / 侧边栏 golden 与文档

**后果**：编辑按钮融入页面底纹；首页入口可按习惯组合且始终至少可用一种；默认保持仅显示图标，下拉与长按需要用户到设置页开启；无需新增依赖。

## ADR-0043 解析页提示上移、轮廓卡与「解析中卡片」持续循环动画

**背景**：解析页顶部沿用整页顶部内边距，提示行与模块标题栏间距偏大；点击解析后结果区空白，只有按钮文案变化，等待反馈不足；轮廓卡原有固定呼吸节奏无法配置，需要把解析过程中的持续动效纳入「特殊位置动画」，而不是给正式结果卡添加入场动画。

**决定**：

- 解析页列表顶部内边距从 `pagePadding.top` 收到 `sm`，左右 / 底部不变
- 新增 `PixelSkeleton` / `PixelSkeletonBlock` 设计系统原子组件：占位块使用 `sunk` 底色与 `frame` 细描边；`PixelSkeleton` 不内置固定动画，通过 `MotionLoop` 按操作位置持续循环播放循环成品，用户 / 系统减少动画时直接显示静态占位
- 效果词表新增循环效果 `breathe`「呼吸」（`depth`）、`shimmer`「流光扫过」（`width`）、`scan`「扫描线」（`thickness`）、`borderPulse`「边框流光」（`length` / `thickness`）与驱动类型 `loop`；首尾周期一致，由 `MotionLoop` 重复播放；只允许用于解析中卡片成品，不进入 26 个事件配方的白名单
- 呼吸默认强度提高（标准 `depth = 0.55`，整张轮廓卡参与明暗呼吸）；`borderPulse` 沿卡片边框绘制强调色高亮段，越靠近头部越粗越亮，并沿圆角矩形周长匀速循环绕行；起点 / 角点 / 跨接缝按真实弧长连续采样，消除圆角毛刺和断段
- `MotionClipScope` 新增 `parsingCard`「解析中卡片」，`MotionOperation` 新增 `parseLoading`「解析中卡片」（应用位置写入 `assignments.parseLoading`）；内置四套循环成品：`builtin-loading-breathe`「呼吸」（默认，呼吸 + 边框流光，2200ms）、`builtin-loading-border`「边框流光」（2600ms）、`builtin-loading-shimmer`「流光扫过」（2200ms）、`builtin-loading-scan`「扫描线」（1300ms），可在自定义预设的特殊位置动画里选择，也支持主题 / 预设自建拼装组合多种循环效果
- `ParsePhase.parsing` 时在输入面板下方显示 `MediaResultSkeleton`（通用结果卡轮廓，不展示平台细节、不可交互），由 `MotionLoop(operation: MotionOperation.parseLoading)` 持续循环播放所选成品；解析成功替换为正式 `MediaResultCard` 并立即显示，失败 / 取消移除轮廓、停止循环
- 旧版 `resultCard` 作用域与 `parseResult` 应用位置（上浮显现 / 弹入显现）移除；旧预设里的遗留选择不再生效并安全回落默认呼吸循环，不影响加载
- 同步更新解析页 / 特殊位置动画测试、`media.png`、`media_result_skeleton.png`、`motion_clips.png` golden 与文档

**后果**：解析页提示更紧凑，等待解析期间卡片持续播放可配置的循环动效并在结果返回时消失；正式结果卡不再有额外入场动画；循环效果不进入事件配方表，减少动画时静态展示。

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

## ADR-0046 书签多选与 HTML 分享导入

**背景**：Android 不允许普通应用读取其他浏览器 App 的私有书签数据，也没有统一的系统书签接口；书签页原先只能通过系统文件选择器导入单个浏览器导出的 HTML。每次从不同浏览器导出后都要回到成屿手动找文件，导入入口也缺少多文件汇总。

**决定**：

- 在 `chengyu/files` 增加可选能力 `MultiFilePicker.pickFiles` 与 `SharedFileSource.takeSharedFiles`，返回带文件名与读取错误的 `PickedFile`；现有 `pickFile` 保持不变，不支持多选的平台退回单选
- Android 多选复用 `ACTION_OPEN_DOCUMENT` + `EXTRA_ALLOW_MULTIPLE`，从 `ClipData` / `data` 提取 URI；单批最多 20 个文件、批量合计 16 MB，单文件读取失败或超限只标记该文件失败，不阻断其他文件
- 成屿注册为 `text/html` / `application/xhtml+xml` 的 `ACTION_SEND` 与 `ACTION_SEND_MULTIPLE` 分享目标，只接收 `content://` 临时授权 URI，不注册为 HTML 打开方式；`MainActivity` 在冷启动和 `onNewIntent` 时暂存 URI，由 `takeSharedFiles` 消费一次，Flutter 在书签加载完成与 App 回到前台时拉取
- 书签导入新增批量汇总：逐个文件解码并调用 `BookmarkStore.importHtml`，跨文件继续按同名文件夹合并、重复书签跳过，单个失败不影响其他文件；单文件成功沿用原有轻提示，多文件 / 有失败文件时弹「导入结果」列出新增、重复与失败文件名，分享导入始终弹结果（全部失败为「导入失败」）
- 不新增存储权限，不读取其他 App 私有目录；不引入 WebView / HTML 渲染，导入仍只解析 Netscape HTML 数据
- 同步更新通道契约、单元 / Widget 测试与文档

**后果**：用户可以一次选择多个浏览器导出的 HTML，或在文件管理器把 HTML 直接分享到成屿并看到汇总结果；受 Android 沙箱限制，仍然需要浏览器自身支持导出 HTML，不能静默抓取所有浏览器书签。

## ADR-0047 书签「更多」菜单改为锚定浮层

**背景**：书签页顶部的「更多」（导入 / 导出 / 回收站）和每条书签 / 文件夹行尾的「更多操作」都使用底部动作表，菜单从屏幕底部弹出，离触发按钮远，操作时需要来回移动视线和手指。

**决定**：

- 在 `lib/ui/components/pixel_popover.dart` 新增 `PixelPopoverAction` 与 `showPixelPopoverMenu`，基于 `PixelPanel` 与 `showPixelPopover` 复用主题 token、透明遮罩、上下自动翻转、安全区夹取、`popoverOpen` / `popoverClose` 动效与减少动画行为
- `PixelHeaderAction` 增加可选 `anchorKey`，用 `KeyedSubtree` 包住对应图标按钮作为锚点；书签页顶部「更多」绑定固定锚点
- 书签页顶部「更多」与单条书签 / 文件夹行尾「更多操作」改用 `showPixelPopoverMenu`，锚点为当前按钮；搜索结果行同样生效，靠近底部的条目自动向上翻转
- 菜单行样式沿用动作表的图标 / 文字 / 危险色与间距；点菜单项后先关闭浮层再执行原动作；点外部或返回关闭浮层
- 书签页内所有「更多」相关菜单统一改为锚定浮层：顶部「更多」、单条书签 / 文件夹行尾「更多操作」，以及「导入 HTML 书签」后的「粘贴 HTML / 选择 HTML 文件」来源选择（同样锚定顶部「更多」按钮）；其他页面的底部动作表不变
- 同步更新组件 Widget 测试与文档

**后果**：书签页的更多菜单与导入来源选择都紧邻触发按钮出现，减少视线与手指移动；新增锚定菜单组件可供后续其他「更多」菜单复用。

## ADR-0048 书签目录返回与全局二次返回回桌面

**背景**：安卓系统返回手势 / 返回键在书签子文件夹里会直接退出应用或落到上一层，无法回到上一级目录；在四个底部标签的根页面误触一次返回也会立刻离开应用。

**决定**：

- `BookmarksPageState.handleSystemBack` 按优先级处理返回：关闭搜索 → 退出批量管理 → 返回上一级文件夹；已在书签根目录时返回 false 交给外层
- `AppShell` 用单个 `PopScope` 统一分发系统返回：抽屉打开先关抽屉 → 书签标签交给 `BookmarksPageState` → 根页面二次返回确认；浮层、对话框与设置子页由各自路由先消费返回
- 新增系统能力 `SystemNavigation`：Android 实现 `supportsDoubleBackToHome = true`，`moveToBackground` 通过 `chengyu/app` 调用 `Activity.moveTaskToBack(true)` 把任务切到后台（不结束进程、不丢页面状态）；Web / iOS 使用不支持实现并保持系统默认返回
- Android 根页面第一次系统返回在屏幕中间弹出复用轻提示「再返回一次回到桌面」并进入 2 秒确认窗口；窗口内第二次返回才切到后台；触碰屏幕会立即收起提示并取消本次确认（下一次返回重新提示），超时、切换底部标签、打开抽屉、路线离开根页面或前后台变化也会重置确认并收起提示
- 仅 Android 启用根页面返回拦截，避免影响 Web 浏览器后退；`dismissPixelToast` 支持在取消确认时立即收起轻提示；`showPixelToast` 新增 `PixelToastPlacement.bottom / center`，返回确认使用居中落点，其他轻提示保持原回落规则
- 同步更新原生通道契约、Widget 测试与文档

**后果**：安卓系统返回手势可逐级退出书签目录，所有底部标签在根页面都需要连续两次返回才离开应用，减少误触；第二次返回只是切到后台，返回应用时仍停留在原页面和状态。

## ADR-0049 应用显示名改为「成屿」，默认下载目录改为拼音 `chengyu`

**背景**：应用原显示名与仓库代号都是通用名称，缺少辨识度，也与开发者的个人名字没有联系；默认下载目录使用中文通用名，与新显示名不一致。

**决定**：

- 对外显示名统一为「成屿」：`MaterialApp.title`、Android launcher / 分享目标 `android:label`、iOS `CFBundleDisplayName`、Web `<title>` / `apple-mobile-web-app-title` / PWA manifest 的 `name` 与 `short_name`，以及主题 AI 提示词和 JSON 示例中的应用名；pubspec / Web 描述同步更新
- 默认下载目录改为拼音 `chengyu`（Android 为 `Download/chengyu/`，iOS 计划为 `「文件」App/chengyu/`）；当时在读取旧默认目录时做过静默迁移，并保留过旧临时目录兼容清理，这些兼容逻辑已由 ADR-0054 移除
- 内部标识当时暂保持不变（Dart 包名、applicationId、原生通道、数据库、主题格式标识、临时目录与既有签名），这些旧标识已由 ADR-0054 全部改为 `chengyu` 命名
- 本轮不更换桌面图标（后续图标设计见 ADR-0050）；同步更新测试与 Flutter 文档

**后果**：桌面与系统分享入口显示新名字「成屿」，默认下载路径变为纯英文 `Download/chengyu/`；旧安装可直接覆盖升级，旧设置与旧下载不丢失，后续改名只需要改显示层与文案。

## ADR-0050 应用图标改为「小岛播放键」

**背景**：应用改名为「成屿」后仍使用 Flutter 模板默认图标，既不能体现「屿」，也不体现影音与多工具收纳能力；需要一套统一的品牌图标并覆盖各平台启动器与 PWA。

**决定**：

- 主图标采用「小岛播放键」：深海蓝绿径向渐变底（`#1D5E67 → #082228`），奶油色层叠台地与浅沙色阶梯岛体（带克制的切角 / 像素阶梯），岛心珊瑚橙圆角播放三角，右上珊瑚色圆日兼硬币意象，底部两道浅青海浪线（`#54B9B1` / `#2F8587`）；不放文字或更多功能小图标，图标为固定品牌视觉，不随主题切换
- Android：替换各密度 `ic_launcher.png`，新增 `mipmap-anydpi-v26/ic_launcher.xml`（背景、前景、单色）及对应密度的 `ic_launcher_background` / `ic_launcher_foreground` / `ic_launcher_monochrome`；前景与单色内容按 108dp 画布中央 72dp 可视区留安全边距，单色层保留岛屿、海浪、圆日并以透明镂空播放三角
- iOS：替换 `AppIcon.appiconset` 全部尺寸，不透明无 alpha；Web / PWA：替换 favicon、192 / 512 普通与 maskable 图标，`manifest.json` 的默认蓝色 `theme_color` / `background_color` 改为品牌海色 `#0E3A42` / `#0A2930`
- 不改包名、签名、显示名、下载目录与业务代码；同步更新文档；预览图交付到 `Download/OpenCode/`

**后果**：桌面、系统分享选择器与 PWA 安装入口都显示统一的「成屿」品牌图标；小尺寸下仍能辨认小岛、播放三角与海浪，Android 13+ 支持单色主题图标。

## ADR-0051 清理旧内部命名并迁移到 `chengyu` 根目录

**背景**：应用显示名与默认下载目录已改为「成屿」/ `chengyu`（ADR-0049），但 Dart 包名、类名、原生通道、主题格式标识、monorepo 包名、旧 Web 显示文案与本地根目录仍沿用旧名，与新名称不一致。

**决定**：

- Flutter：Dart 包名改为 `chengyu_app`，应用根组件改为 `ChengyuApp`；原生通道改为 `chengyu/files`、`chengyu/notify`、`chengyu/vault`、`chengyu/ffmpeg`、`chengyu/app`（Dart、Kotlin、通道契约测试与文档同步）；主题 JSON 写出 `chengyu-theme`，当时继续兼容读取旧主题格式（兼容逻辑已由 ADR-0054 移除），仓库内置 `.tooltheme` 与新导出统一写 `chengyu-theme`；普通测试夹具中的旧名一并清理
- Monorepo：根包名改为 `chengyu`，工作区 scope 改为 `@chengyu/*`；原共享核心包迁移为 `packages/core`（`@chengyu/core`），同步脚本、import、lockfile 与文档；服务端解析 bundle 检查全局名改为 `ChengyuParse`；`MediaPlan` schema 的 `$id` 改为 `https://chengyu.local/schema/media-plan.schema.json`
- 冻结旧 Web：显示文案、页面标题与 manifest 名称改为「成屿」，包名改为 `chengyu-web`，`CACHE_NAME` 升至 `chengyu-v8`；localStorage 键、线上地址、Cloudflare Pages / Render 项目名与部署配置保持不动
- 本地工作目录直接移动到 `/root/projects/chengyu`（不保留旧目录）；推送前旧版本保留在 GitHub 历史与备份分支中
- 兼容保留：当时保留的旧 Android / iOS 包名、Kotlin 包路径、侧载签名、数据库、保险库、下载目录迁移、旧临时目录清理、`.tbx-` / `.tooltheme`、旧主题格式读取、会话 Cookie、旧 Web 存储键、Pages / Render 地址与项目名及 APK 交付命名；除 `.tbx-` / `.tooltheme` 与侧载签名外，其余旧标识与兼容逻辑均已由 ADR-0054 改名或移除
- GitHub 仓库迁移到 `ZhouShucheng/chengyu`，旧版本保留在 GitHub 历史与备份分支中；新仓库的 `main` 与 `feat/flutter-rewrite` 同步最新代码

**后果**：覆盖安装、历史数据、旧主题包、旧 Web 本地数据与线上入口继续保持兼容；代码、主题格式、文档与本地根目录统一到「成屿」/ `chengyu`。ADR-0049 中关于内部标识保持不变的约定由本 ADR 更新，兼容项以上述保留清单为准。

## ADR-0052 用 Flutter Web 重写旧 Vue Web，客户端收敛为纯 Flutter

**背景**：旧 Vue Web（`apps/web`）与 Android Flutter 客户端是两套独立前端；用户希望仓库只长期保留一套客户端代码，Web 端由 `apps/flutter` 直接构建，交互、页面与主题以 Android Flutter 版为基准，而不是继续维护旧 Vue 页面。浏览器直连平台分享页 / 接口会被 CORS 拦截，Web 解析仍需同源 `/api/direct`；旧 Web 已积累的账号 Cookie、书签、主题模式等本地数据与线上入口也需要平滑衔接。

**决定**：

- **单一 Flutter 客户端**：Web 作为 `apps/flutter` 的 Flutter Web 构建复用同一套页面、主题、书签 / JSON / 设置 / 账号逻辑与 `lib/capabilities/` 接口；平台差异只加在能力层的条件导出实现里，`features` / `core` 不做平台判断。旧 Vue Web 暂留仓库并冻结，仅作为旧 localStorage 键参考、线上回滚与切换前备份，新功能与修复只进 Flutter。
- **Web 解析**：新增 `DirectApiParseEngine`（`parse_engine_web.dart` + 纯 Dart `direct_plan.dart`）调用同源 `POST /api/direct`，请求带同源 Cookie（首版曾兼容旧本地 Token 键，已由 ADR-0054 移除），响应 `DirectResult` 映射为现有 `MediaPlan`；错误码、超时、取消语义与 Android 一致。不加载本地 Dart 解析器、不引入 WebView 或本地 JS 解析引擎。
- **Web 持久化**：`WebAppFiles` 提供虚拟 `/app/...` 路径，实现 `AppFiles` / `BinaryAppFiles` / `DownloadStorage` / `MultiFilePicker` / `SharedFileSource`；优先 OPFS，浏览器不支持或无权限时回退 IndexedDB，再回退会话内存。设置、书签、回收站、JSON 草稿、主题状态 / `.tooltheme` / 字体背景资源、任务与解析历史都走同一虚拟文件层；主题字体与二进制继续存文件而不塞进 SQLite。首版不引入 `sqflite_common_ffi_web`，`LocalDatabase` 在 Web 继续返回 null，解析 / 下载历史使用现有 JSON sink（`parse-history.json` / `media-history.json`）。
- **旧 Web 数据迁移**：首版曾在首次启动读取旧 localStorage 键并转换为 Flutter 虚拟文件格式（`addDate` / `lastModified` 转换为 `createdAt` / `updatedAt`，旧键保留，迁移标记为 `chengyu:legacy-migration-v1`）；该兼容逻辑已由 ADR-0054 移除，新 Pages 站点为独立 origin，不承接旧站数据。
- **Web 下载**：新增 `BrowserDownloader` 能力。Web 上隐藏后台下载任务入口，点击「开始下载」直接由浏览器处理：有 `fetchUrl` 且大小不超过 64 MB 的资源 fetch 成 Blob 后 `<a download>` 保存；已知 / 实际超过 64 MB 或只有 `url` 的资源新标签打开（`rel=noreferrer noopener`）；抖音 play 地址没有 CORS 时先请求同源 `/api/edge-redirect` 跟一次 302；多张可跨域图片支持打包 ZIP；结果卡标注「将打开链接」与不可保存原因，并在保存中禁用按钮。设置页隐藏下载并发 / 下载目录并说明直接保存；不提供后台下载、暂停续传、合流 / 抽轨、通知或文件夹选择。
- **Web 账号与同步**：新增 `CookieSyncApi` 使用同源 `fetch` + `credentials: include`、`client: 'web'`，不把 Token 写入 localStorage / OPFS；`SyncApi` 增加 `supported` / `cookieSession` / `defaultBaseUrl` / `restoreSession`，`AccountStore` 支持 Cookie 会话恢复与跳过保险库持久化，登录框在 Cookie 平台隐藏服务地址；同源注册 / 登录仍由服务端设置 HttpOnly 会话 Cookie（现为 `chengyu_sid`）。平台 Cookie 与第三方密钥仍只存原生保险库，Web 隐藏相关录入并禁用 Cookie 同步。
- **依赖**：把原本作为传递依赖的 `web`（`package:web` + `dart:js_interop`）列为直接依赖，用于浏览器 fetch / OPFS / IndexedDB / Blob / 文件选择 / localStorage 绑定；纯 Dart 绑定，APK 不打包且无新增体积。没有新增 WebView、UI 组件库或本地 JS 引擎。
- **PWA 与部署**：Flutter 3.50 生成的 `flutter_service_worker.js` 已变为注销桩，因此提供自定义 `web/sw.js`（应用壳预缓存、入口网络优先、静态资源 stale-while-revalidate、清理旧缓存）与自定义 `web/flutter_bootstrap.js`（不注册 Flutter 旧 SW），沿用旧 Web 的 `/sw.js` 路径实现平滑接管；`web/_worker.js` 继续负责同源 `/api/*` 转发与 `/api/edge-redirect`；`web/manifest.json` 补齐 id / scope / lang；构建使用 `--no-web-resources-cdn` 将 CanvasKit 放在本地以支持离线，并同步生成体积报告。`.github/workflows/deploy-web.yml` 切换为构建 Flutter Web 并部署到原 Cloudflare Pages 项目（域名不变，当时保留同源 Cookie 与旧数据迁移；后续迁移见 ADR-0053）。
- **兼容保留**：当时保留的 Pages / Render 线上地址与项目名、会话 Cookie、旧 Web localStorage 键、Android / iOS 包名与签名、数据库、保险库、旧默认目录迁移、`.tooltheme`、旧主题格式读取、APK 交付命名与备份分支；线上与兼容项已由 ADR-0053 / ADR-0054 更新或移除。
- **后续收口**：浏览器与真机验收通过后删除旧 Vue Web、旧 Web 专用 TS 共享包与旧发布配置，把解析后端迁出为独立仓库 / 部署，只保留 Flutter 客户端与必要的同源 Web 部署配置；届时再评估是否接入 `sqflite_common_ffi_web`（解析后端拆分方向已由 ADR-0055 改为保留单仓）。

**后果**：Web 与 Android 共用同一套 Flutter 业务与界面，仅能力层保留平台实现；旧线上用户在原域名升级后可保留登录态并迁移书签、草稿与主题模式。Web 暂不支持的下载任务队列、合流 / 抽轨、后台通知、平台 Cookie 保险库与本地 SQLite 均有明确降级；Flutter 引擎（CanvasKit 本地 wasm + JS）使首屏 gzip 高于此前 2 MB 观察线，需在 CI 体积报告中持续观察并按需优化，但不再靠引入第二套前端规避。

## ADR-0053 迁移 Cloudflare Pages 到 chengyu 并移除旧 Vue Web

**背景**：Flutter Web 已通过本地 Playwright Chromium 冒烟，用户确认旧 Pages 站点不需要保留数据，希望 Cloudflare Pages 项目也迁移到 `chengyu`，并彻底退休旧 Vue Web 与只服务于它的 TypeScript 包。

**决定**：

- **Pages 项目迁移**：Cloudflare Pages 新建 Direct Upload 项目 `chengyu`，`.github/workflows/deploy-web.yml` 在部署前自动执行 `wrangler pages project create chengyu --production-branch main`（已存在则忽略），再部署 `build/web` 到 `chengyu`。旧 Pages 项目不再部署，并在新站验证后删除；新站地址为 `https://chengyu-9of.pages.dev`。
- **放弃旧站数据**：新 Pages 站点是独立 origin，不迁移旧站点域名的 Cookie / localStorage；当时保留的旧 Web localStorage 兼容读取代码已由 ADR-0054 移除。
- **移除旧 Vue Web**：删除 `apps/web/` 与 `packages/core/`，清理根 `package.json` 旧脚本、`pnpm-workspace.yaml`、lockfile、`.github/workflows/ci.yml`、Dockerfile、`.prettierignore`、`opencode.jsonc` 及文档里的旧 Vue 入口。旧源码保留在 `backup/2026-12-18-pre-vue-removal` 分支与 Git 历史。
- **后端当时保持不变**：`apps/services/media-resolver`、`packages/contract`、`packages/media-core`、`/api/direct`、Render 服务名与 `_worker.js` 默认代理地址不变（服务名与代理地址已由 ADR-0054 更新为 `chengyu-resolver`）；Render 的 `ALLOWED_ORIGINS` 与 `DIRECT_PROBE_ORIGIN` 已更新为 `https://chengyu-9of.pages.dev`。解析服务端默认本地 CORS 来源更新为 Flutter Web 的 `5199` 端口。
- **后续收口**：本轮只完成旧 Vue 退役与 Pages 项目迁移；`media-resolver` 及其 TS 契约包后续再拆到独立后端仓库，届时把当前仓库收敛为纯 Flutter 客户端（该方向已由 ADR-0055 改为保留单仓，目录、构建与部署隔离）。

**后果**：Cloudflare Pages 项目与最终站点统一到 `chengyu`，旧域名和数据不保留；仓库只保留一套 Flutter Web 实现，Node 解析后端仍与 Flutter 同仓维护（拆分方向已由 ADR-0055 取消）。ADR-0051 / ADR-0052 中关于旧 Pages 项目、旧 Web 域名及旧 Web 暂留仓库的兼容约定由本 ADR 取代。

## ADR-0054 全面改用「成屿」/ `chengyu` 命名并移除旧命名兼容

**背景**：ADR-0049 / ADR-0051 曾为覆盖安装与历史数据保留一批旧品牌内部标识、兼容键和线上服务名。用户确认当前应用没有需要保留的本地数据，决定把外部可见旧名与内部兼容标识全部改为「成屿」/ `chengyu`。

**决定**：

- **应用标识**：Android `namespace` / `applicationId` 与 Kotlin 包路径改为 `com.chengyu.app`，下载服务 action 同步更新；iOS bundle id 改为 `com.chengyu.app`（测试 target 为 `com.chengyu.app.RunnerTests`），`CFBundleName` 改为 `chengyu_app`；显示名仍为「成屿」，侧载签名沿用同一把 key。
- **本地数据**：本地 SQLite 数据库改为 `chengyu.db`；保险库 SharedPreferences 名与 Keystore 别名改为 `chengyu_vault` / `chengyu-vault-key`。
- **服务端与部署**：会话 Cookie 默认名改为 `chengyu_sid`（可由 `SESSION_COOKIE` 覆盖）；Render 服务更名为 `chengyu-resolver`，访问地址为 `https://chengyu-resolver.onrender.com`；Cloudflare Worker 回退地址、`render.yaml` 与服务文档同步。
- **移除旧命名兼容**：删除旧默认下载目录迁移、旧临时目录清理、旧主题格式读取、旧 Web localStorage 迁移与旧本地解析 Token 读取（含对应迁移模块、测试与文档），并移除 Service Worker 中旧缓存前缀清理逻辑。
- **交付与文档**：APK 交付命名改为 `chengyu-flutter-arm64.apk` / `chengyu-flutter-<abi>.apk`；文档示例路径、IDE 工程文件名与历史 ADR 中的旧品牌字面名称统一改写为当前命名或描述性表述；Git 历史与备份分支保持原样。

**后果**：代码、配置、文档与线上服务标识统一到「成屿」/ `chengyu`。新 Android / iOS 包名与旧版不互通，需要先卸载旧版再安装；旧本地数据与旧登录会话不迁移，云端账号数据不受影响；备份分支与 Git 历史仍保留旧版本源码。

## ADR-0055 保留单仓，不拆分后端仓库

**背景**：旧 Vue Web 与旧 Android 客户端退役后，仓库只剩 Flutter 客户端（`apps/flutter`，一套代码覆盖 Android / iOS / Web）、解析服务（`apps/services/media-resolver`）与共享契约包（`packages/contract`、`packages/media-core`）。ADR-0052 / ADR-0053 曾计划把解析后端迁出为独立仓库，把当前仓库收敛为纯 Flutter 客户端；但所有端本来就在同一仓库，拆分会增加跨仓库契约同步、发布版本与 CI 协调成本。

**决定**：

- 保留单一 monorepo（GitHub `ZhouShucheng/chengyu`）：前端在 `apps/flutter`，后端在 `apps/services/media-resolver`，共享契约与 TS 类型在 `packages/contract` / `packages/media-core`，各自维护自己的文档；客户端不 import 后端源码，后端不依赖 Flutter，只通过 HTTP JSON 与 `MediaPlan` 契约对齐。
- 构建隔离：`.dockerignore` 排除 `apps/flutter`，`apps/services/media-resolver/Dockerfile` 只拷贝后端与共享包；`render.yaml` 与线上 Render 服务配置 `buildFilter`（范围仅后端、共享包与根构建文件），Render 自动部署关闭。
- CI 隔离与部署触发：根 `.github/workflows/ci.yml` 只监听后端、共享包与根构建文件，在 `main` 上质量门通过后使用仓库 secret `RENDER_API_KEY` 调用 Render API 触发后端部署；`deploy-web.yml` 只监听 `apps/flutter/**`；Flutter 工作流保留解析器语义相关的后端与契约路径，用于两侧同步校验。
- 不移动现有目录，不新建后端仓库。

**后果**：改契约、服务端与 Dart 客户端可以在同一次提交内完成并一起验证；Flutter 或文档改动不再触发 Render 重建。`apps/flutter/docs/compatibility.md` 等文档里的「后端拆分」待办由本 ADR 关闭。

## ADR-0056 只下载其中一段：Dart 本机 Range 代理 + 原生无损裁剪

**背景**：用户希望在解析结果卡上只下载视频 / 音频的一段时间，并尽量只读取片段字节，而不是先把完整视频下载到设备再裁剪；同时要求尽量用一套 Dart 代码覆盖 Android / iOS，Web 不引入 `ffmpeg.wasm`，暂停 / 重启恢复和已有合流 / 抽轨流程不能退化。

**决定**：

- **入口与模型**：结果卡把「开始下载」改为「下载」，在「全选」与「下载」之间加剪刀按钮（`AppIcons.cut`）；仅当平台支持分段、非实况动图且已勾选视频 / 音频项时显示并可用。点击打开「只下载其中一段」弹窗：总时长、开始 / 结束的时 / 分 / 秒输入、`将下载 m:ss ~ m:ss，共 m:ss` 摘要、画质不变 / 开头可能提前几秒的提示、校验顺序与总时长 / 分秒范围、`取消` / `下载这一段`。新增纯 Dart `MediaClip`（`startMs` / `endMs`）、`clipClock*` 与 `clipFileName`；任务持久化可选 `clip`，文件名在扩展名前插入 `_片段_<start>-<end>`（如 `_片段_1m23s-2m05s`），任务卡显示片段范围。只作用于视频 / 音频下载项，图片与封面完整下载，实况动图暂不参与。
- **共享 Dart 网络层**：新增 `capabilities/clip/` 的 `ClipRangeProxy` / `ClipProxySession` / `ClipSource` 与 `IoClipRangeProxy`。先用 `Range: bytes=0-0` + `Content-Range` 探测主地址与备用地址是否支持 Range 并取得总大小；再在 `127.0.0.1` 随机端口启动一次性 32 位 hex 路径令牌的本机 HTTP Range 代理，将 ffmpeg / AVFoundation 的 Range 请求按需转发到已解析的媒体地址并透传平台请求头，支持 `Accept-Ranges` / `HEAD` / `416`、容量上限、取消与已转发字节进度。上游按 256 KB（测试可调小）分块请求，完整读完块后把连接还给 `HttpClient` 复用，提前断开时销毁上游 socket；只监听回环地址，令牌路径不匹配返回 404，不代理任意 URL，也不经服务端中转媒体字节。Web / stub 返回 `supported = false`。
- **平台裁剪能力**：`MediaMerger` 增加 `trim({input, output, startMs, endMs})`。Android 通过现有 `chengyu/ffmpeg` 执行 `-ss <start> -i <input> -t <duration> -map 0:v:0? -map 0:a:0? -sn -dn -c copy -avoid_negative_ts make_zero -movflags +faststart`（无损复制，不转码）；iOS Phase 6 用 AVFoundation 实现同一接口，Dart 代理 / 模型 / 任务 / 弹窗直接复用。`third_party/ffmpeg/configure.args` 移除 `--disable-network`，FFmpeg 构建保留默认组件与回环 HTTP 协议（不启用 TLS / 外部地址）；`FfmpegChannel.kt` 只放行匹配 `http://127.0.0.1:<port>/clip/<32位hex>/input.<ext>` 的 URL。`trim` 对 HTTP(S) 输入传 `-recv_buffer_size 65536`：设备默认 TCP 接收缓冲（实测可达数 MB）会让 ffmpeg 把片段前的 seek 当作顺序读取并丢弃，缩小接收缓冲后 ffmpeg 直接发起 Range 跳转。`-recv_buffer_size` 只对 HTTP 输入添加，本地文件回退裁剪不传，避免不识别该协议选项。
- **任务编排与回退**：`MediaTaskRunner` 新增 `supportsClip`。视频 / 音频经本机代理交给 `trim`，裁剪结果先写隐藏临时名 `.trim-<index>-<fileName>`，避免进程中断遗留半截文件被恢复逻辑当作完整下载项复用；DASH 视频 / 音频分别裁同一范围后合流，抽轨音频从裁剪后的源视频提取，封面 / 图片仍走普通下载。代理探测失败、服务器不支持 Range、ffmpeg 读代理失败或裁剪失败时，自动回退为完整下载后用同一 `trim` 在本地裁剪并记任务警告；取消 / 暂停明确抛出 `CanceledException`，不误触发回退。任务进度包含代理转发字节（按计划时长与体积估算片段大小并夹取 0.95），完成 / 保存步骤与既有流程一致。
- **Web 与测试**：Web 不引入 `ffmpeg.wasm`，结果卡隐藏剪刀；不新增 Dart 依赖。新增 `clip_test` / `clip_proxy_test` / `clip_ffmpeg_test`（真实 ffmpeg + 本机代理：生成 60 秒样本、从 45 秒起裁 1.5 秒，断言上游请求范围跳到片段附近且总请求字节小于文件一半）/ `media_clip_dialog_test`，任务执行器测试覆盖直接裁剪、回退与 DASH / 抽轨同范围，结果卡测试覆盖按钮位置与禁用 / 隐藏；golden 增加「解析结果（可裁剪视频）」与「只下载其中一段弹窗」并更新结果卡文案基线。

**后果**：支持的服务器上片段下载只读取头部与目标 Range 附近字节（FFmpeg 短距离 seek 受接收缓冲与分块预读影响会有少量额外字节，最坏回退为完整下载后裁剪），所有网络、进度、取消与 UI 逻辑留在共享 Dart；Android 仅增加 ffmpeg 裁剪调用与网络编入，iOS 以后只需实现 `trim` 平台能力。FFmpeg 重新编译后的原生库体积变化由 CI `apk` job 报告，不引入额外运行库；Web 入口按能力隐藏。

## ADR-0057 结果卡展示全部视频画质与音频格式并默认随视频保存音频

> 结果卡的下载项结构、默认音频勾选与「仅音频」选项已由 ADR-0058 修正。

**背景**：解析服务与 Dart 解析器此前每个视频作品只返回一个按画质上限选出的视频项和一条音频项，设置里的「画质上限」一旦保存就会过滤掉更高档位；结果卡顶部用「全选 / 全不选」控制所有资源，音频还需用户手动勾选。用户希望看到平台实际返回的全部视频画质和全部音频格式（不做转码或伪造格式），在卡片上直接改选；视频每次都要同时保存一份音频，并可选「仅音频」；分辨率设置只做默认选中；去掉顶部「全选 / 全不选」，但必须保留图片区「图片 N 张」整组全选与单张图片勾选。

**决定**：

- **契约与模型**：`MediaAsset` 增加可选 `bitrate`（bps），视频 / 音频候选统一填充 `width` / `height` / `codec` / `bitrate`；同步 `packages/contract` schema、`packages/media-core` 类型、TS `src/plan.ts` / `src/direct.ts`、Dart `plan.dart` / 解析器模型与 `/api/plan`、`/api/direct` 字段。`/api/direct` 与 `/api/plan` 返回平台实际可用的全部视频档位与音频流，`maxHeight` 不再裁剪候选，`/api/direct` 与 `/api/plan` 的请求枚举补充 `480`；`/api/resolve` 的 `selectForJob` 与旧下载逻辑同规则只选默认档位，全部高于上限时选最低可用档，不再抛 `QUALITY_NOT_AVAILABLE`。
- **解析器枚举全部档位（TS / Dart 同步）**：抖音直链 / 计划模式探测 `1080p / 720p / 540p` 并全部列出，探测失败仍保留播放地址；快手列出 manifest 全部 representation（分辨率 / 编码 / 大小），无 manifest 回退主地址；B 站直链枚举匿名渐进式 `qn=64/32/16`，带凭据 DASH 请求 `qn=120` 列出 `dash.video` 全部档位与 `dash.audio`、`dash.dolby.audio`、`dash.flac.audio` 全部音轨（AAC / E-AC-3 / FLAC），无凭据或 DASH 失败回退渐进式；百度列出 `clarityArr` 全部清晰度 + `play_url`，微博列出 `urls` / `stream_url` 全部不同分辨率（按 `template` 去重）；音频按平台提供直链（快手 `soundTrack`、B 站 DASH）或无损抽轨项，文件名跟随首个视频模板主体。
- **结果卡与设置**：非实况视频计划的结果卡顶部不再放「全选 / 全不选」，操作行改为两个 `PixelSelect`：「视频画质」（全部视频档位 + `仅音频`）与「音频格式」（全部可选音频格式），点开复用新增的 `showPixelChoiceDialog` 单选列表弹窗，选项显示编码 / 码率 / 大小 / 容器；图片区保留「图片 N 张」整组复选框与单张勾选，实况保持逐项勾选。设置里的默认画质只决定初始默认选中：选不超过上限的最高档，同分辨率编码优先 AVC > HEVC > AV1 > VP9 > VP8，再比码率 / 大小；全部高于上限时选最低可用档；默认音频选最佳格式（可直链优先，其次码率 / 大小）；卡片改选或选中「仅音频」后优先于设置，不再被设置变更覆盖。
- **任务编排**：视频默认总是同时保存所选音频。DASH 用所选音频合流为视频并另存一份独立音频文件；仅音频时不下载视频直接保存所选音轨。渐进式抽轨跟随所选视频档位，仅音频时临时用最高可用视频提取且不保存视频；DASH 多音轨默认取最高码率、旧任务只有视频时临时取最高码率音轨合流且不另存（兼容旧 JSON）。恢复任务时若源视频已保存而抽轨未完成，会临时重取源视频补抽音频（不重复计入完成项）。Web 没有 ffmpeg：隐藏抽轨音频 / 合并提示 / 仅音频，只列浏览器可直接保存或打开的渐进式视频档位。
- **测试与交付**：更新 TS / Dart 固定样本与契约测试，新增多档位 / 多音轨 / 仅音频 / 设置默认与卡片覆盖 / 恢复抽轨 / 回退逻辑测试；golden 新增「选择视频画质弹层」，更新结果卡基线并人工检查；同步文档。提交后按固定流程推送两分支、等 CI 构建并只更新交付的 arm64 APK。

**后果**：用户可在卡片看到并改选平台实际提供的所有视频档位与音频格式，不再因设置上限丢弃候选或遇到低上限报错；每次下载视频都会同时保留一份音频，B 站 DASH 可按所选音轨合流。解析请求数量增加（B 站多档渐进式 / 抖音三档探测、DASH 多音轨），但不新增依赖、不转码；旧任务 JSON 与旧服务端计划继续兼容。

## ADR-0058 结果卡恢复视频 / 音频下载项独立勾选，选择器只控制类型

**背景**：ADR-0057 把非实况视频计划原来的「视频」「音频」两个下载项合并进了「视频画质 / 音频格式」选择器，并让音频强制随视频保存、在视频画质里提供「仅音频」。这与「下载项控制是否下载、选择器控制下载类型」的交互模型不符：用户希望恢复原来两个独立勾选的下载项，并明确视频画质选择器中不应有「仅音频」。

**决定**：

- **结果卡**：非实况视频计划保留上方的「视频画质」「音频格式」两个 `PixelSelect`，下方恢复「视频」「音频」两个带独立复选框的下载项（分别显示当前所选类型的标签与大小）；只有勾选的下载项才会下载。选择器只改对应下载项的类型：对应项已勾选时替换所选资源索引并保持勾选，未勾选时只记住选择、不自动勾选；改画质不会自动勾选音频，改音频格式不会自动勾选视频。视频画质弹窗移除「仅音频」，只列平台视频档位；顶部仍无「全选 / 全不选」，图片整组全选 / 单图勾选、封面独立勾选与实况逐项勾选保持不变。
- **默认状态与音轨**：解析完成默认勾选视频（设置默认画质只决定初始视频档位，规则不变）与图片；音频下载项默认不勾选，但音频格式选择器默认指向最佳格式（可直链优先，其次码率 / 大小）。只要勾选视频，视频必须带音轨：渐进式自带音轨，B 站 DASH 自动把音频格式选择器当前选中的音轨临时合入视频（音频下载项未勾选时不另存独立音频）；勾选音频下载项后才额外保存所选音频格式。视频未勾选只勾音频时：直链音频直接保存；抽轨平台按视频画质选择器当前档位（缺失时退回最高档）临时下载提取，不保存视频。
- **任务与兼容**：`MediaTask` 增加可选 `videoVariantIndex` / `audioVariantIndex` 并随任务 JSON 持久化，记录结果卡选择器当前指向的资源下标；`MediaTaskStore.submit` 与 `MediaPage` 提交时传入。`DefaultMediaTaskRunner` 的 DASH 合流优先使用已勾选音频，其次任务记录的音频选择，旧任务缺失时取最高码率直链音轨；抽轨源视频优先已勾选视频，其次任务记录的视频选择，缺失时退回最高可用视频。只有 `selectedIndices` 内的资源会输出成品，DASH 合流 / 抽轨的临时音视频源不保存；暂停恢复、片段裁剪与进度统计沿用原逻辑。Web 无 ffmpeg：抽轨音频不可选，隐藏对应项，只列可直接保存 / 打开的渐进式档位与直链音频。
- **测试与交付**：更新 `media_format`、结果卡 / 解析页 widget、任务执行器与任务存储测试，覆盖选择器不改勾选、视频 / 音频独立勾选、默认音频不勾选、DASH 未勾选音频仍按所选音轨合流、旧任务最高码率回退、未勾选视频按所选档位抽轨；更新结果卡与画质弹窗 golden 并人工检查；同步修正文档。服务端、`MediaPlan` 契约与解析器无需改动，不新增依赖；提交后按固定流程推送两分支、等 CI 构建并只更新交付 arm64 APK。

**后果**：下载与否重新由下载项复选框决定，类型选择不再隐式改变下载状态；视频始终带音轨，音频可按需额外保存或单独保存；旧任务 JSON 与旧 / 新服务端计划继续兼容。

## ADR-0059 文件名截断保留模板后缀，文件夹发布对重名成品去重

**背景**：抖音图文作品常有很长的标题（实测某条作品标题约 2215 字节），而默认图片文件名模板以 `_{resolution}_{index}` 结尾。原实现先生成最多 200 字节的文件名主体，再按扩展名整体截到 196 字节，第二次截断从末尾砍掉了分辨率和序号后缀，导致多张同分辨率图片重名；多张图片放进同名文件夹时依次改名到相同目标路径，后一张覆盖前一张，看起来只下载了一张。封面名、抽轨音频名也有类似的末尾后缀被截掉问题，自定义模板缺少 `{index}` 或旧任务带重复文件名时文件夹发布也会覆盖。

**决定**：

- **标题截断预算**：Dart 与 TS 文件名渲染函数支持传入最大字节数；生成媒体文件名时直接按 `MAX_FILE_BASE_BYTES - 扩展名字节数` 计算预算，标题过长只在预算内截断标题，保留日期、分辨率、序号、`_liveN` 等后缀，不再生成后从末尾盲截。封面名预留 `_封面` 与扩展名，抽轨音频名预留 `_音频` 与扩展名。服务端 `/api/resolve` 最终改名也按相同预算处理，保持两侧命名语义一致。
- **计划内重名去重**：`nameMediaAssets`（Dart / TS）在生成计划资源文件名时记录已用名称；若自定义模板导致重名（例如图片模板缺少 `{index}` 或多视频档位同分辨率），自动在扩展名前追加 `_2`、`_3`，封面若重名也按同规则处理。
- **文件夹发布兜底**：Flutter 任务执行器在 `publishFolder` 前对同批输出文件名去重（`uniqueOutputFileNames`）；`IoAppFiles.publishFolder` 与原生回退入口也防御性去重，兼容旧任务或外部传入的重复文件名，不再覆盖。
- **测试与交付**：Dart 与 TS 各补超长标题、同分辨率多图、封面 / 音频后缀、自定义模板去重测试；Flutter 补同批输出重名与存储层同名文件夹去重测试。无 UI / golden 变化，不新增依赖、不改契约；提交后按固定流程推送两分支、等 CI 并只更新 arm64 APK。

**后果**：超长标题作品的多张图片会保留各自的 `_{resolution}_{index}` 后缀并能全部下载；即使自定义文件名模板或旧任务产生重名成品，也不会互相覆盖。文件名仍控制在 200 字节以内，标题优先截断，模板其余字段尽量完整保留。

## ADR-0060 下载历史点击回放：平台播放插件 + 历史保存位置

**背景**：下载历史此前只记录标题、平台、文件数与大小，任务里的“已保存路径”也只是展示文案；用户点击已完成记录无法打开对应的视频、图片或音频。需要在应用内提供回放，同时遵守禁止 WebView、平台差异只进能力层与插件体积规则；用户选择应用内插件播放，而不是调起系统外部播放器或内置 libmpv 等大引擎。

**决定**：

- **播放能力**：新增 `capabilities/playback/`（`PlaybackEngine` / `MediaPlaybackController`，按 `playback_io.dart` / `playback_stub.dart` 条件导出）。视频用 `video_player`（Android Media3 / ExoPlayer，iOS AVPlayer），音频用 `just_audio`；图片直接用 Flutter 本地解码，Android MediaStore 图片经 `chengyu/files.readMediaBytes` 读取字节。页面不 import 插件，播放器 UI、进度条与视频画面容器由 Flutter 自绘；不使用 ffmpeg、WebView 或本地 JS 引擎做播放，不引入 `media_kit` / libmpv。Web 的 `playback_stub` 返回不支持。
- **保存位置**：新增可选能力 `PlayableDownloadStorage.publishPlayable` / `publishPlayableFolder` 与 `DownloadLocation`（真实文件路径或 Android MediaStore `content://` URI）。`IoAppFiles` 直写成功时返回改名后的真实绝对路径与实际文件名；回退 `MediaStore` 时通过新增原生方法 `saveToDownloadsDetailed` / `saveFolderToDownloadsDetailed` 返回每个成品的 `content://` URI；文件夹成品按输出顺序记录。`MediaTask.playables` 随任务落盘，完成时写入 `MediaHistoryEntry.playables`；SQLite `media_history` 升到 schema v2，新增可空 `playables` 列，版本 1 库用 `ALTER TABLE` 迁移且不重新导入旧 JSON；旧记录 / 反序列化失败条目忽略。
- **查看器**：下载历史里已完成且 `canPlay`（`playables` 非空）的行可点击进入 `MediaViewerPage`，行尾显示播放图标；旧记录、失败记录与 Web 保持不可点。查看器支持多图 `PageView` 左右滑动与双指缩放、视频播放 / 暂停 / 拖动 / 全屏（沉浸式系统栏）、音频播放 / 暂停 / 拖动，多成品时顶部用 `PixelChoiceChip` 切换；同一时间只保留一个播放控制器，离开页面或切后台暂停并释放，文件被移动 / 删除时显示“文件已不存在或无法打开”并可重试。新增 `PixelSlider` 与 `PixelChoiceChip` 原子组件、`pause` / `fullscreen` / `fullscreenExit` 主题图标，均走 token。
- **测试与交付**：新增查看器 widget 测试、媒体查看器 golden、存储与原生通道可播放位置测试、任务 / 历史 JSON 往返与 SQLite v1→v2 迁移测试；新增依赖 `video_player` 与 `just_audio`，APK / Web 体积变化由 CI 报告。Android 不新增存储权限；文件位置只在安装期内由本应用读取。

**后果**：升级后新完成的下载任务可从历史直接回放视频、图片与独立音频，旧记录因没有保存位置仍不可回放，Web 不提供回放入口；若用户在文件管理器移动或删除成品，查看器会提示缺失而不是崩溃。APK 体积因 Media3 / ExoPlayer 库有所增加（CI 实测），但解码复用系统 / 平台播放器，不额外打包 libmpv 或转码器。

## ADR-0061 下载任务卡统一解析结果头部并按已下载类型显示按钮

**背景**：下载任务页的进行中 / 已暂停卡片只有标题、平台等文字与进度条，已结束历史是面板内的紧凑列表行；解析结果卡已有封面、类型 / 平台 / 时长徽标、标题与作者的完整头部。用户希望所有下载任务卡统一使用解析结果的头部，底部左侧显示下载文件数与总体积，底部右侧只显示已下载的 `图片` / `音频` / `视频` 按钮；并明确一个视频 / 音频 / 图片各算一个文件，几张图片算几个文件。历史记录此前没有保存封面、作者、时长，文件夹任务的历史文件数也只记录了文件夹路径（显示 1 个文件）。

**决定**：

- **共享头部**：把 `MediaResultCard` 的头部抽成 `MediaSummaryHeader`（`PixelThumb` 封面、`PixelBadge` 类型 / 平台 / 时长、标题、作者），解析结果卡、进行中 / 已暂停任务卡、已完成 / 失败 / 取消历史卡共用；封面尺寸、徽标、标题层级与作者样式全部沿用主题 token。
- **历史快照与迁移**：`MediaHistoryEntry` 增加可选 `author` / `durationMs` / `cover` / `coverHeaders`，任务完成时从 `task.plan` 与 `imageHeadersFor(plan)` 快照；SQLite `media_history` 升到 schema v3，新增可空 `author` / `duration_ms` / `cover` / `cover_headers` 列，v1 / v2 库 `ALTER TABLE` 迁移且不重导旧 JSON；旧记录缺字段时以占位封面、无作者 / 时长兜底，仍用现有标题 / 平台 / 类型展示。
- **文件计数**：新增 `MediaTask.savedFiles`（随任务 JSON 持久化）并在单个发布加 1、文件夹发布加实际成品数；`downloadedFileCount` 与历史 `downloadedFileCount` 优先使用实际成品数（旧记录有 `playables` 时按 `playables.length`，否则回退 `files`），保证视频 + 音频 + 封面显示 3 个文件、多张图片按张计数，而不是文件夹只显示 1 个文件。
- **任务卡布局**：
  - 进行中 / 已暂停：共享头部 + 进度条 + 状态 / 片段范围 / 警告 + 已有文件统计（如有）+ 暂停 / 继续 / 取消，不再显示逐个文件路径。
  - 已完成历史卡改为独立 `PixelPanel`（不再是单面板内的 `PixelListRow`）：头部下方左侧 `PixelWell` 显示 `N 个文件 · X MB`，右侧按截图顺序只显示已下载类型的紧凑 `PixelButton`（`图片` / `音频` / `视频`，通过 `PixelButton.compact` 收窄水平内边距）；点击类型按钮打开 `MediaViewerPage` 的新增 `initialIndex` 定位到该类型第一个成品，点击卡片其他区域打开默认首个成品；无 `playables` 的旧记录只显示统计、不显示类型按钮也不可点。
  - 失败 / 取消：同头部并显示 `失败` / `已取消` 状态文案，已有统计保留，不显示类型按钮。
- **测试与文档**：新增 `tasks_page_test.dart` 覆盖头部 / 统计 / 类型按钮顺序与过滤 / 按类型打开 / 文件夹计数 / 旧记录 / 失败取消 / 进行中卡片；更新 SQLite v1→v3、v2→v3 迁移与历史 / 任务 JSON 往返测试；更新 `docs/testing.md`、架构、兼容性与 golden（更新 `tasks.png` 并人工确认）。

**后果**：下载任务页视觉与解析结果卡一致，完成卡可直接看到文件数与体积并通过类型按钮直达对应播放器；文件夹任务的显示文件数修正为实际成品数，旧记录通过占位信息自然降级。新增字段均为可选列 / 字段，旧数据库与旧 JSON 兼容，不新增依赖。

> 后续调整：ADR-0062 把底部统计改为纯文本小字，并让类型按钮只传入对应类型、移除播放页的跨类型选项。

## ADR-0062 任务卡统计改为纯文本，播放页按类型单一展示

**背景**：ADR-0061 把下载任务卡底部统计做成 `PixelWell`（有边框和底色，视觉上像按钮），并使用 `t.type.body`，与右侧紧凑按钮字号相同；用户希望统计只是说明文字，字号比按钮小一级，不要做成按钮图样。同时，类型按钮打开查看器时仍传入完整 `playables` 列表，播放页顶部显示跨类型的 `视频` / `音频` / `图片` 选项；用户希望点击哪个类型按钮就只看该类型内容，播放页不再出现跨类型选项。

**决定**：

- **底部统计**：`_DownloadFooter` 去掉 `PixelWell`，只保留一个左对齐 `Text`；样式用 `t.type.caption`（按钮 `t.type.button` 的下一级 L5），颜色用 `t.colors.label`，单行显示 `N 个文件 · X MB`，不加边框、底色或按钮内边距。进行中 / 已完成 / 失败 / 取消卡片共用。有类型按钮时统计占左侧剩余宽度，按钮组整体贴卡片右边缘（`视频` 靠最右，`音频` / `图片` 依次向左），不再紧跟统计文字。
- **类型过滤**：任务卡点击 `图片` / `音频` / `视频` 按钮时，先按 `kind` 筛选 `playables`，只把同类型成品传给 `MediaViewerPage`；卡片空白区域仍打开默认首项所属类型。`MediaViewerPage` 移除 `initialIndex`，不再依赖完整列表定位。
- **查看器**：删除顶部跨类型 `PixelChoiceChip` 切换条；多图继续用 `PageView` 左右滑动 + 双指缩放，同一类型有多个视频 / 音频时显示紧凑的「上一项 / 下一项」和 `1 / N` 计数。查看器只接收单一类型列表，旧记录 / 失败 / 取消仍不提供入口。
- **测试与文档**：更新 `tasks_page_test.dart` 与 `media_viewer_page_test.dart`，覆盖统计纯文本 / 字号、类型过滤、无跨类型选项、同类型多视频切换与多图翻页；更新 `tasks.png` / `media_viewer.png` golden，并同步架构、测试、兼容性、计划与 AGENTS 文档。

**后果**：底部统计回到辅助信息层级，不再与右侧按钮争夺视觉重量；类型按钮的语义变成“只看这一类”，查看器不再出现混合类型切换。同类型多视频 / 音频仍可逐项切换，多图仍可滑动，不新增依赖或存储字段。

## ADR-0063 公共沉浸式视频播放器与独立本地视频库

**背景**：用户对下载历史里原有视频查看器（普通页面标题栏 + 视频卡片框 + 常驻控制栏）的 UI 和功能不满意，希望按主流本地视频播放器的体验重做：沉浸式画面、自动隐藏浮层、手势、倍速、锁屏、画面比例、方向自适应、队列与续播；同时希望做一个独立的本地视频库，播放器抽成公共组件，不再与下载历史耦合。

**决定**：

- **公共播放器**：新增 `features/player/`，`VideoPlayerPage` 只接收通用 `VideoPlayerItem` 列表与 `PlaybackEngine` / `PlayerSystem` / `VideoProgressStore`，不依赖任务、下载历史或视频库模型。下载历史视频和本地视频库都通过它播放；`MediaViewerPage` 随后改为仅保留图片查看（音频迁至公共音乐播放器，见 ADR-0064）。
- **播放器体验**：`PixelMediaStage` 全屏舞台 + 默认深色半透明 `AppPlayerTokens` 浮层；顶部返回 / 标题 / 更多，中央播放暂停与队列上一项 / 下一项，底部进度条 / 时间 / 倍速 / 画面比例 / 锁定；更多面板放文件信息、屏幕方向（自动 / 竖屏 / 横屏）与播放队列。播放中 3 秒自动隐藏，暂停 / 手势 / 面板保持显示；锁定只保留解锁入口。手势支持单击显隐、双击左右 ±10 秒、左右滑动调进度、左半屏上下亮度、右半屏上下音量、长按临时 2x；倍速 `0.5x–2.0x`；画面比例适应屏幕 / 填充裁剪 / 原始比例 / 16:9 / 4:3；打开自动播放，续播提示 `已从 mm:ss 继续`（接近结尾 / 已播完从头），播完自动下一项。
- **本地视频库**：新增 `features/video_library/` 与 `capabilities/video_library/`，Android 通过 MediaStore 读取系统视频（Android 13+ `READ_MEDIA_VIDEO`，Android 10–12 `READ_EXTERNAL_STORAGE`，Android 14+ 兼容部分授权），只读、不删除 / 不重命名；2 列缩略图网格 + 搜索 + 时间 / 名称 / 时长 / 大小排序 + 刷新 / 下拉刷新 + 文件信息。首页新增「本地视频」模块与默认磁贴，点击时把当前筛选排序列表作为播放器队列。Web / 不支持平台隐藏模块与磁贴。
- **能力层**：`MediaPlaybackController` 增加倍速、音量、缓冲与完成状态；新增 `capabilities/player_system`（`chengyu/player_system` 窗口亮度与系统媒体音量）与 `capabilities/video_library`（`chengyu/video_library` 权限 / 扫描 / 缩略图）；`VideoLibraryChannel`、`PlayerSystemChannel` 在 `MainActivity` 注册并转发权限回调；Android Manifest 新增视频读取权限。不新增第三方依赖。
- **数据与主题**：播放位置存 `<support>/video-progress.json`（来源 key → 位置 / 时长），下载历史与视频库按同一位置 key 共享续播；新增 `ThemeTokens.player`（`AppPlayerTokens`），默认深色半透明，主题包可通过 `colors` 的 `player*` 额外键覆盖，`playerPlayed` 缺省跟随强调色；新增锁 / 解锁 / 倍速 / 画面比例 / 旋转 / 音量 / 亮度 / 回退 10 秒 / 前进 10 秒图标，全部走 `ThemeTokens.icons`。
- **测试与文档**：新增 `video_player_page_test.dart`、`video_library_page_test.dart`、`video_progress_store_test.dart` 与通道契约测试；更新任务卡 / 历史入口、首页、媒体查看器测试与 golden（新增竖屏 / 横屏播放器与本地视频库，更新首页 / 媒体查看器）；更新架构、能力矩阵、主题、测试、兼容性、计划、AGENTS 与 ADR 文档。

**后果**：视频播放器与下载历史解耦，后续视频来源只需传入通用视频列表即可复用；播放器具备主流本地播放器的核心体验，但字幕、音轨、画中画、后台音频与进度条缩略图预览仍留待二期。本地视频库首版只支持 Android 系统媒体库，iOS 到 Phase 6 接同一接口，Web 不提供入口。

## ADR-0064 公共音乐播放器与下载音频列表

**背景**：下载音频此前由页面内的 `MediaViewerPage` 播放，没有全局播放状态、队列、循环 / 随机、续播与跨页面持续播放；用户希望按主流音乐播放器重做，并把播放器抽成不依赖下载历史的公共组件，后续可接更多音源与功能（歌词、歌单、本地音乐库、后台播放等）。

**决定**：

- **公共播放器边界**：新增 `features/music/`。`MusicTrack` 只包含标题、位置、作者、来源、文件名、时长、封面与 headers，不依赖媒体任务模型；`MusicPlaybackSession` 是应用内全局会话（队列、当前曲、循环 / 随机、倍速、续播、持久化、音频焦点、生命周期），不依赖任何页面；`MusicPlayerPage` 与 `MusicMiniPlayer` 只观察和操作会话。下载历史通过 `features/media/audio_tracks.dart` 把音频成品适配成 `MusicTrack`。
- **会话与持久化**：`<support>/music-progress.json` 保存逐曲进度（key 为 `file:` / `contentUri:` + 位置），`<support>/music-session.json` 保存队列 / 当前索引 / 位置 / 循环 / 随机 / 倍速 / 随机前原队列（暂停态冷启动恢复，不自动出声）；进度规则与视频一致（有记录续播并提示「已从 mm:ss 继续」，剩余不足 5 秒或播完从头，播完清除该曲进度）。「关闭播放」清空会话与快照并移除迷你条，保留逐曲进度。播放进度与队列变更串行落盘，读写失败静默降级。
- **播放行为**：打开自动播放；上一首在当前曲超过 3 秒时先回到开头；顺序 / 列表循环 / 单曲循环与独立随机开关；随机开启保留当前曲并打乱其余队列，关闭恢复原顺序；队列支持下一首播放、移除（当前曲不可移除）、待播重排与点选跳转；倍速 `0.5x–2.0x`；缺失曲目在用户主动打开 / 手动切歌时显示错误并可重试，自动连播时跳过并轻提示，整队不可播停在错误态；播完后再点播放从当前曲 0 秒开始。
- **UI**：全屏播放页使用 `PixelMediaStage`、竖屏锁定（退出恢复）、顶部收起 / 来源 / 更多、大封面与主题化占位、标题与作者 / 来源、可拖动进度条与时间、随机 / 上一首 / 播放暂停 / 下一首 / 循环、底部倍速 / 队列 / 更多；面板含倍速档位、完整队列（当前高亮、待播拖动 / 下一首播放 / 移除）与曲目信息 / 关闭播放；左上收起、下滑收起、系统返回都保持播放。迷你播放条显示封面、标题、提示 / 作者、播放暂停、下一首与细进度条，根级 `MusicOverlayHost` 在二级页面浮在底部并让出安全区，在根路由由 `AppShell` 放在底部导航上方；`PixelMediaStage` 通过 `MediaStageScope` 隐藏迷你条，弹窗 / 底部动作表通过 `AppRouteTracker` 隐藏。页面全部视觉走现有 `ThemeTokens.player`（`AppPlayerTokens`）与 `icons`，不新增独立主题组（后续改版改用独立音乐令牌与 QQ 音乐式布局，见 ADR-0065）；新增随机 / 循环 / 单曲循环 / 上一首 / 下一首图标 token。V1 不做歌词入口、视频式半屏手势、滑走迷你条关闭。
- **首页与下载历史入口**：首页「音乐」模块改为 `DownloadedMusicPage`，汇总已完成历史记录中的音频成品（历史快照元数据、旧记录回退文件名、未知作者 / 主题占位封面兜底），点击以当前可见列表为队列播放并留在列表，行尾「⋮」提供下一首播放；`PlaybackEngine.supported == false`（Web / 桌面）时隐藏模块与磁贴。下载历史点「音频」按钮（或默认音频的卡片）用该任务全部音频替换队列、从第一首开始播放并打开全屏播放页；`MediaViewerPage` 只处理图片，不再播放音频。
- **能力与联动**：复用 `PlaybackEngine.openAudio` / `just_audio`，补全音频控制器的倍速、音量、缓冲、完成状态与非阻塞 `play()`；`capabilities/playback/audio_focus*.dart` 封装 `audio_session`（直接声明已在 `just_audio` 中传递携带的依赖，无新增原生包），处理短暂打断暂停后恢复 / duck 压低恢复、永久丢失焦点与耳机拔出暂停；切后台 / 锁屏暂停，回前台保留位置。`VideoPlayerPage` 增加可选的 `onPlaybackStarted` 回调，`AppShell` 用它暂停音乐会话且视频结束后不自动恢复。`MediaTaskStore` 提升到 `AppShell` 共享给解析页与音乐页，并增加加载全部分页供下载音频列表汇总。
- **测试与文档**：新增 `music_stores_test.dart`、`music_session_test.dart`、`music_player_page_test.dart`、`downloaded_music_page_test.dart`、`mini_music_player_test.dart`、`music_integration_test.dart`；重写 `media_viewer_page_test.dart` 为图片查看，更新 `tasks_page_test.dart` 与音频入口 / 视频暂停音乐测试；golden 新增音乐播放器、迷你播放条、下载音频列表并更新媒体查看器，共 29 张；同步架构、能力矩阵、主题、测试、兼容性、计划与 AGENTS 文档。

**后果**：音乐播放器与下载历史、任务和视频播放器解耦，后续新增音源只需提供 `MusicTrack`；应用内播放、队列、续播、迷你条与视频互斥完整可用，但后台播放 / 通知栏 / 锁屏 / 蓝牙线控、歌词、睡眠定时器、均衡器、收藏 / 歌单、本地系统音乐库、在线音源与无缝播放仍留二期。

## ADR-0065 音乐播放器主题化与 QQ 音乐式视觉改版

**背景**：首版音乐播放器复用视频的三段深色渐变与 `ThemeTokens.player`，日间主题下仍是全黑舞台，且布局是普通居中封面 + 底部胶囊按钮，与用户期望的主题绑定和有辨识度的音乐播放器界面差距明显。用户要求不要全黑、跟随主题提供浅色与深色、界面参考 QQ 音乐，同时保留现有功能与交互。

**决定**：

- **独立令牌**：新增 `ThemeTokens.music`（`AppMusicPlayerTokens`），按当前 `ThemeKind` 从色板派生：日间主题为低饱和强调色到页面色的柔和渐变，夜间主题为带强调色倾向的深色渐变（像素深也避免纯黑）；唱机卡片、面板、按钮、进度条、黑胶唱片 / 纹路 / 边缘、唱臂 / 配重、提示条与投影全部走 token。可选 `music*` 额外颜色键加入 `ThemePalette.extraColors` 白名单，旧主题包缺省时使用派生默认值；`musicPlayed` 缺省跟随主题强调色。视频播放器继续使用固定深色的 `ThemeTokens.player`，不被日/夜间主题改浅。
- **QQ 音乐式布局**：全屏页仍是竖屏锁定、沉浸式舞台，顶部收起 / 正在播放与来源；中心唱机卡片内绘黑胶唱片与固定唱臂，唱片中心圆形嵌封面 / 主题占位；下方大标题、作者与来源 / 时长信息行；进度条上方为倍速 / 队列 / 更多操作行，细进度条、时间与随机 / 上一首 / 大号圆形播放暂停 / 下一首 / 循环在下方；底部轻提示区域替代顶部提示（续播、自动跳过等），不显示歌词 / 评论 / 收藏 / 下载 / VIP 等不存在的功能。倍速 / 队列 / 更多仍为底部抽屉面板，跟随浅 / 深主题底色与圆角；「更多 → 关闭播放」保留。
- **动效与边界**：唱片在播放时缓慢旋转、暂停停住、系统或用户减少动画时保持静止；不按封面动态取色；不新增第三方依赖，不引入原生通道。交互逻辑保持不变（收起 / 下滑 / 系统返回继续播放、进度拖动、队列重排 / 下一首播放 / 移除 / 跳转、错误重试、提示与续播规则）。
- **迷你播放条**：改为跟随主题浅 / 深色的圆角卡片，保留封面、标题、提示 / 作者、播放暂停、下一首与底部细进度条；高度随主题字号与控件高度自适应，根级位置、浮层避让与隐藏规则不变。首页下载音频列表保持现有主题组件，不在本次改动范围。
- **测试与文档**：新增 `music_theme_test.dart` 校验日/夜间派生、视频保持深色、`music*` 覆盖与旧包回退；`music_player_page_test.dart` 增加唱片旋转 / 暂停 / 减少动画断言；golden 新增音乐播放器的浅色 / 夜间与迷你播放条的浅色 / 夜间变体（共 33 张），并在像素深下复核；同步主题、规则、架构、能力矩阵、测试、兼容性、计划与 AGENTS 文档。

**后果**：音乐播放器在四套内置主题与自定义主题包下都有浅 / 深对应的柔和视觉，与视频播放器的深色沉浸控制层解耦；未来新增歌词、收藏等能力时可继续沿用同一套主题令牌与 QQ 式版式。封面取色、歌词、后台播放等仍留二期。

## ADR-0066 音乐播放页布局细化：六操作入口、贴底实心播放键与四态播放模式

**背景**：首版主题化音乐播放页上线后，真机查看发现歌名过大、传输行离底部太远、侧边按钮偏小且播放键是描边圆不够醒目；同时随机与循环分成两个按钮、倍速单独占一个入口，与用户提供的参考布局不一致。用户要求按参考图重排下半部分：六个操作入口（没有的功能先占位）、循环 / 单曲 / 随机合并成一个按钮、队列移到原循环位置、倍速并入「更多」。

**决定**：

- **曲目信息与底部**：曲名从 `display` 降为 `heading`；传输行下方不再预留空提示条高度，轻提示改为不占布局高度的浮层（位于传输行上方），传输行以固定底部内边距贴底。
- **六操作入口**：进度条上方改为六个等宽无底框图标 + 文字入口：收藏 / 已下载 / 评论 / 高音质 / 音效 / 更多。前五项暂无真实功能，常态使用 `music.muted`、不高亮，点击在轻提示浮层显示「暂未支持」并自动消失；只有「更多」打开面板。新增 `favorite` 图标 getter 与 `comment` 图标（`comment_outlined`），音效复用 `tune`，不伪造收藏 / 评论 / 音质状态。
- **传输行**：左侧四态单按钮（顺序播放 → 列表循环 → 单曲循环 → 随机播放 → 循环），激活态用 `music.played`；队列移到最右；侧键触控区 `buttonHeight + md`、图标 `icon + sm`；播放键改为实心强调色圆盘、`music.playForeground` 图标与 `music.playGlow` 光晕，尺寸 `buttonHeight * 2`，错误态保留描边重试键。新增 `musicPlayForeground` / `musicPlayGlow` 额外颜色键，默认按 `musicPlayed` 亮度与夜间 / 日间强调色派生。
- **模式与会话**：新增 `MusicPlayMode` 四态视图与会话 `playMode` / `cyclePlayMode()`，底层继续使用 `shuffle` + `repeatMode`（随机档 = `shuffle=true` + `repeatMode=all`）以兼容持久化与既有逻辑。
- **更多面板**：移除独立倍速面板，更多面板改为「播放速度（6 档）」→「曲目信息」→「关闭播放」。
- **进度条**：轨道粗细保持 `metrics.xs`，滑块改为实心强调色并加 `music.playGlow` 光晕。
- **测试**：新增会话四态循环测试与占位提示测试，更新播放页模式 / 倍速测试，重出 3 张音乐播放器 golden（仍为 33 张）；同步架构、主题、能力矩阵、测试、兼容性、计划与 AGENTS 文档。

**后果**：播放页下半部分与参考布局对齐，后续实现收藏 / 评论 / 音效等能力时只需替换占位回调，不需要重排布局；`MusicPlayerPage` 不再有独立倍速面板入口。

## ADR-0067 音乐播放页传输行图标放大与圆角变体

**背景**：ADR-0066 重排后传输行位置正确，但对照参考图，四个侧边按钮实际墨迹只有播放圆盘的 15–25%，播放三角形也偏小，且直角细线图标与参考图的圆角饱满风格不一致。

**决定**：

- **尺寸**：播放圆盘保持 `buttonHeight * 2`（72）；侧键触控区从 `buttonHeight + md` 放大到 `actionButtonHeight`（56）；侧键与播放 / 重试图标从 `icon + sm`（24）与 `icon + icon / 2`（27）统一放大到 `buttonHeight + md`（46），全部从 `metrics` 派生。
- **图标风格**：音乐页改用 Material rounded 变体，通过 `AppIcons` 新增的 `playRounded` / `pauseRounded` / `skipPreviousRounded` / `skipNextRounded` / `repeatRounded` / `repeatOneRounded` / `shuffleRounded` / `queueMusicRounded` getter 暴露，并在 `themeIconCatalog` 注册对应名称供主题包替换；视频播放器继续使用原有直角图标 getter。
- **队列图标**：由 `playlist_play` 换成参考图样式的 `queue_music_rounded`，功能与无障碍标签不变。
- **激活态**：播放模式按钮在非「顺序播放」时继续用 `music.played` 高亮，其余图标保持 `music.foreground`，不照搬参考图的全单色。
- **测试与文档**：播放页测试增加图标尺寸与触控区尺寸断言，重出 3 张音乐播放器 golden；同步架构与主题图标文档。

**后果**：传输行图标与参考图比例接近，且仍受 `metrics` 与 `icons` 主题覆盖控制；视频播放器外观不受影响。

## ADR-0068 音乐播放页传输行图标回调到适中尺寸

**背景**：ADR-0067 把侧键与播放图标统一放大到 `buttonHeight + md`（46）后，侧键图标实际墨迹达到播放圆盘的 32–50%，线宽随字号等比变粗到约 3.8pt，对照参考图显得又大又粗；同时触控区放大到 56 后外侧按钮被推得比参考图更靠内。

**决定**：

- **侧键缩小**：四个侧键图标名义尺寸从 `buttonHeight + md`（46）回调到 `icon + md + sm`（34），实际墨迹约为循环 24×26、上一 / 下一首 17×16、队列 26×19，相对 72 圆盘约 24–36%，线宽相应降到约 2.8pt。
- **播放键保持**：播放 / 重试图标维持 `buttonHeight + md`（46，实际三角约 24×26）、圆盘维持 `buttonHeight * 2`（72），让播放键继续作为视觉主控件。
- **触控与间距**：侧键触控区保持 `actionButtonHeight`（56）不缩；传输行左右内边距从 `lg`（16）收到 `md`（10），让外侧按钮向屏幕边缘靠拢，更接近参考图的疏密。
- **图标样式**：继续使用 Material rounded 变体与既有 `AppIcons` getter，不引入自绘 SVG；若后续仍不满意形状再考虑内置矢量兜底。
- **测试与文档**：播放页测试区分侧键与播放图标尺寸断言，重出 3 张音乐播放器 golden；同步架构文档。

**后果**：传输行侧键轻重与参考图更接近，同时保留 56 的触控热区；播放圆盘与播放图标不变。

## ADR-0069 仿 MusicFree 的音乐首页、本地音乐扫描与最近播放

**背景**：用户希望把首页「音乐」模块从单一「已下载音频列表」改成 MusicFree 安卓端首页的结构：搜索栏、最近播放、四宫格磁贴、「我的 / 收藏」标签与歌单行；同时要求「本地音乐」能扫描手机里全部音乐或指定文件夹。

**决定**：

- **页面结构**：新增 `MusicHomePage`（音乐模块首页），保留 AppShell 顶部模块标签与侧边栏汉堡，不重复画汉堡；全屏播放页与全局迷你播放条保持不变。视觉走 `ThemeTokens.music` 与主题派生，不写死橙色；新增 `music.accentSoft`（`musicAccentSoft` 可覆盖）作为图标底块与当前曲目高亮；新增 `trophy` / `flame` 图标名。
- **真实内容与占位**：最近播放接入全局会话，成功开始播放才记录，同文件去重前置，最多 100 首，存本机 `music-recent.json`，卡片副标题显示最近一首，最近播放页支持倒序列表、下一首播放与二次确认清空。本地音乐磁贴进入 `LocalMusicPage`；下载管理进入现有 `TasksPage`；榜单、推荐歌单、收藏标签、`+`、`⋮` 显示「暂未支持」占位；「我的」只展示真实自动入口「已下载音乐」（打开现下载音频列表二级页）。
- **本地音乐能力**：新增 `capabilities/music_library` 与 Android `MusicLibraryChannel`（`chengyu/music_library`）；「全部音乐」走 MediaStore 全部音频且不过滤（用户明确要求），Android 13+ 申请 `READ_MEDIA_AUDIO`、10–12 使用 `READ_EXTERNAL_STORAGE`；「指定文件夹」用 SAF 目录树选择任意目录、持久只读授权、递归扫描常见音频格式，移除只释放授权；首次进全部音乐自动请求一次权限并记住已请求，之后拒绝显示去授权 / 打开设置；内嵌封面按需读取压缩并内存缓存。
- **缓存、去重与搜索**：模式、文件夹与扫描缓存持久化到 `music-library.json`；先显示缓存再后台刷新；同一文件按规范路径 / URI 去重，`MusicTrack.filePath` 让本地音乐与已下载音频共享 `progressKey`（续播进度与最近播放）；搜索页合并已下载与本地音乐，优先保留已下载条目，匹配标题 / 作者 / 来源 / 文件夹；本地音乐未授权时不主动弹权限。
- **平台**：Android 真实扫描；其他平台磁贴提示「暂未支持」。
- **测试与文档**：新增音乐首页、搜索、本地音乐、最近播放与本地音乐库 / 通道测试，更新已下载列表与首页集成测试；golden 新增音乐首页（像素深 / 浅色 / 夜间）与本地音乐并更新已下载音乐 golden（共 37 张）；同步架构、主题、能力矩阵、兼容性、测试与 AGENTS 文档。

**后果**：音乐首页具备真实本地筛选、最近播放与本地扫描能力，缺失的在线 / 歌单功能以占位保持诚实；现有全屏播放器与迷你播放条零回归，本地扫描只读且不新增依赖。

## ADR-0070 仿汽水竖滑播放器、两种听歌模式与底部「音乐」tab

**背景**：现有音乐播放器是 QQ 音乐式经典唱机皮肤；希望新增仿汽水音乐的竖向滑动换歌播放器，并能在经典模式与仿汽水音乐之间切换，同时把「音乐」提升为底部中间 tab、在侧边栏提供「听歌模式」配置，且避免两套播放器把代码搅乱。

**决定**：

- **目录结构**：先把 `features/music/` 按职责拆成 `pages/`（首页 / 本地 / 最近 / 搜索 / 已下载）、`player/`（模式分发壳 + `shared/` 共享面板与控件 + `classic/` 唱机 + `soda/` 竖滑）、`session/`（会话 / 模型 / 存储 / 本地库控制器 / 听歌模式）与 `widgets/`（迷你条 / 浮层 / 封面 / 曲目行），先做纯搬家提交再在其上加功能。
- **听歌模式**：`MusicPlayerMode` 经典 / 仿汽水，默认经典；`MusicPlayerModeController` 全局持有并持久化到 `music-player-mode.json`，由 `MusicPlayerModeScope` 注入；侧边栏内置「听歌模式」两个单选项，全屏播放页顶栏提供快捷切换按钮，两处双向同步、立即换皮不打断播放。经典与汽水共用 `MusicPlayerStage` 与同一个 `MusicPlaybackSession`，不复制会话逻辑。
- **导航**：底部 5 tab 为 首页 / 书签 / 音乐 / 工具 / 设置（中间音乐用普通 `PixelTabItem`；不支持本地播放时隐藏音乐 tab 与磁贴）。经典模式下「音乐」tab 显示现有仿 MusicFree 音乐首页，仿汽水音乐下直接显示竖滑播放器常驻实例；首页顶部模块条去掉音乐模块，保留音乐磁贴并点击切到音乐 tab。列表点歌、搜索、最近播放、已下载、迷你条点击仍统一 push 全屏播放页并按当前模式渲染皮肤；在仿汽水音乐 tab 上隐藏迷你条。
- **仿汽水播放器**：feed 只用当前会话队列，不伪造推荐源；向上滑下一首、向下滑上一首，沿用会话四态模式（单曲循环仍切下一首，顺序模式边界回弹，循环 / 随机模式边界回绕）；取消整页下滑收起，用顶栏收起 + 系统返回；路由锁竖屏，tab 内自适应。顶栏左：tab 内「音乐库」/ 路由内「收起」，右：模式切换（tab 内另有搜索按钮）。封面下两行显示真实队列信息与续播 / 跳过提示，不伪造歌词；歌名 + 来源标签、作者；操作行喜欢 / 评论 / 分享为「暂未支持」占位且不显示计数 + 真实「更多」面板；底栏为进度条与时间、播放模式、播放 / 暂停、队列。无歌空态给「本地音乐」「已下载音乐」真实入口。
- **主题**：新增独立 `AppSodaPlayerTokens`（`ThemeTokens.soda`）与 `soda*` 主题包覆盖键，经典 / 仿汽水分别配色；两者都按主题日 / 夜间派生、不按封面动态取色；新增 `share` 图标令牌。
- **测试与文档**：新增听歌模式存储 / 控制器、仿汽水播放器、AppShell 音乐 tab 与侧边栏测试；golden 新增仿汽水（像素深 / 浅色 / 夜间 / 空态）并更新 5 tab、首页模块、侧边栏与经典播放器基线（共 41 张）；同步架构、主题、规则、能力矩阵、兼容性、测试、计划与 AGENTS 文档。

**后果**：两套播放器皮肤共用同一会话与舞台，目录按职责清晰分层；仿汽水音乐具备竖滑切歌、主题 token 化与持久化切换，缺少的歌词 / 推荐 / 互动以占位保持诚实；Web 与不支持本地播放的平台继续隐藏音乐 tab 与磁贴。

## ADR-0071 仿汽水音乐局部封面取色、整屏无缝布局与播放器 / 更多面板改版

**背景**：仿汽水音乐播放器第一版把播放模式、队列放在底栏，更多面板复用了经典模式布局；希望名称改为「仿汽水音乐」、播放 / 暂停键覆盖底部音乐 tab、循环与播放列表收进更多面板，并且封面主色驱动播放器所在页面变色、播放器上下滑时整屏背景跟随滑动，同时更多面板里的播放速度与曲目信息只显示标题、点击展开。后续修订：封面取色只作用于仿汽水音乐「音乐」tab 与全屏仿汽水播放页，其它页面回归主题控制；「音乐」tab 整屏铺满、去分割线、底部 tab 栏透明悬浮，PageView 从屏幕顶部到底部整屏滑动。第二阶段修订：播放页整屏渐变方向不再固定，改为按封面网格亮度拟合出的暗→亮方向确定起点 / 终点（纯色回落默认纵向）；渐变明度差压缩为小幅过渡并去掉固定角光晕。第三阶段修订：播放页配色不再用最鲜艳主色 + 日间白底混合，改为整张封面面积平均氛围色，压成低饱和中等偏深底色并统一浅色文字 / 图标（日间 / 夜间播放页都接近汽水式沉浸氛围，其它页面仍由主题控制）。

**决定**：

- **改名**：听歌模式第二项由「仿汽水模式」改为「仿汽水音乐」（内部枚举 / 持久化键仍为 `soda`，`parse` 兼容旧文案）。
- **底栏与 tab 覆盖**：仿汽水音乐播放器底栏只保留进度条与时间；tab 内由 `PixelTabBar.overrides` 在选中仿汽水音乐「音乐」tab 时把中间「音乐」tab 覆盖为播放 / 暂停圆键，其它 tab 恢复普通 tab；push 的全屏页底部居中保留同款播放 / 暂停圆键。播放模式与队列移出底栏。
- **更多面板**：仿汽水音乐更多面板按附图做 5 个圆形按钮（加歌单 / 播放模式 / 定时关闭 / 下载 / 少推荐，只有播放模式真实四态循环，其余「暂未支持」不伪造计数）+ 播放列表卡片（默认 4 首、查看更多展开全部，当前曲目高亮与播放条，点按跳转，保留下一首播放 / 移除 / 拖动排序，右上模式胶囊同步并可选）+ 默认收起、点击独立展开的「播放速度」「曲目信息」+ 关闭播放；经典模式更多面板也只保留折叠的播放速度 / 曲目信息 + 关闭播放，经典底栏传输行不变。新增 `thumbDown` 图标令牌。
- **封面取色**：新增 `MusicCoverColorCache`（`features/music/session/music_cover_color.dart`）：本地内嵌封面经 `MusicArtworkCache`、网络封面经带 headers 的 `NetworkImage` + Flutter `ui.Image.toByteData` 取样，按饱和度加权量化主色、按面积加权求模糊平均氛围色、并用网格亮度最小二乘拟合明暗方向，结果整体内存缓存；失败 / 无封面返回 null。新增 `ui/theme/cover_tint.dart`：由封面面积平均氛围色通过 `ThemePalette.recolor(kind: night)` 重算完整 `ThemeTokens`（保留字体 / 尺寸 / 圆角 / 动效 / 图标，重算 `colors` / `patterns` / `player` / `music` / `soda`），氛围色限制饱和度并二分压到目标中等偏深亮度（0.125–0.16 相对亮度），局部统一浅色文字 / 图标与半透明表面，文字与强调色经对比度保护，清空主题包额外颜色覆盖；日间 / 夜间主题下播放器都呈封面氛围底而非浅底深字。根节点 `main.dart` 不再做全局封面覆盖，始终使用用户主题。新增 `MusicCoverTheme`（`features/music/widgets/music_cover_theme.dart`）在仿汽水音乐「音乐」tab（需选中且当前有歌曲）与全屏仿汽水播放页局部套用 `coverTintedTheme`，切到其它 tab / 二级页 / 全局弹窗 / 经典模式 / 无封面 / 取色失败时立即恢复主题原色并回退 `ThemeTokens.soda`；页面仍只读 `ThemeTokens`。整屏布局上，仿汽水音乐 tab 的 PageView 与每首歌的封面渐变背景铺满整个屏幕（状态栏到系统导航栏），顶栏 / 进度条 / 透明无边框的底部 tab 栏固定悬浮，去掉顶栏与底栏的分割线、阴影、面板底色与棋盘格；上下滑时背景与内容从屏幕顶 / 底整屏滑动，tab 栏使用封面派生汽水配色。
- **测试与文档**：新增封面取色缓存 / 量化 / 主题派生、仿汽水音乐更多面板与背景滑动、tab 播放键覆盖测试；golden 新增仿汽水音乐更多面板、封面取色播放器、tab 播放键覆盖并重出仿汽水音乐空态与侧边栏（共 44 张）；同步架构、主题、规则、能力、兼容性、测试、计划与 AGENTS 文档。

**后果**：仿汽水音乐更接近汽水交互（模糊平均氛围底 + 浅色文字、更多面板、tab 播放键、封面氛围色与滑动背景），同时保留可读性与无封面回退；经典模式与其它页面保持用户主题日 / 夜配色，无封面时播放器回退主题 `soda` 令牌。

## ADR-0072 仿汽水音乐更多面板宿主、独立倍速 / 曲目信息弹窗与临时倍速

**背景**：仿汽水音乐「音乐」tab 的更多面板渲染在舞台自己的 `Stack` 内，被 `AppShell` 的底部 tab 栏盖住；更多里的播放速度 / 曲目信息仍是折叠区块，倍速只有 6 个固定档位。希望底部面板弹出时能覆盖 tab 栏；播放速度 / 曲目信息点击后先收起更多再各自从底部弹出；倍速改为 0.5x–2.0x、0.1x 步进滑杆并带「应用到全部音乐」。

**决定**：

- **每页进度条**：仿汽水音乐「音乐」tab 内的播放时间进度条（进度条 + 当前时间 / 总时长）从固定底栏移入 `_SodaTrackPage` 所在的每首歌页面，位于底部 tab 栏上方并随整屏 PageView 一起滑动；当前页使用会话实时进度与拖动手势，非当前页只显示该曲 `track.duration` 与 `00:00` 且禁用拖动。全屏路由仍是固定底栏（进度条 + 播放键），页面让出固定底栏高度。
- **面板宿主**：`MusicPlayerStage` 用 `OverlayPortal` 把 `MusicPlayerPanelSheet` 挂到最近的 `Overlay`（页面路由之上、`AppShell` tab 栏之上），仍在舞台上下文内构建以沿用封面取景局部主题；遮罩与面板表面盖住底部 tab 栏。仿汽水音乐 tab 内打开面板时加 `LocalHistoryEntry`，系统返回先关面板；全屏页沿用 `PopScope`。经典模式队列 / 更多面板行为不变。
- **更多 → 独立弹窗**：仿汽水音乐更多面板的「播放速度」「曲目信息」从折叠区块改为入口行（播放速度行右侧显示当前倍速与右箭头）；点击后在同一宿主内切换为独立底部弹窗，更多立即取消。倍速弹窗为大标题 `倍速播放 1.1x` + 胶囊刻度滑杆 + `0.5x / 1.0x / 1.5x / 2.0x` 刻度 + 「应用到全部音乐」勾选；曲目信息弹窗沿用标题 / 作者 / 平台 / 文件名 / 时长。滑杆颜色与尺寸全部读取 `ThemeTokens` / `MusicPlayerPalette`，不写死颜色、不新增依赖。
- **倍速模型**：`MusicPlaybackSession` 保留全局持久化倍速 `globalSpeed`（写入会话快照）；新增按 `progressKey` 绑定当前曲目的临时倍速。`setSpeed(value, applyToAll, persist)`：勾选「应用到全部音乐」写全局并清临时；取消勾选后只改当前曲临时值且不写快照，切歌 / 重新打开其它曲目即回落全局并在打开曲目时应用全局倍速；再次勾选会把当前倍速提升为全局值。滑杆按 0.1 步进吸附并夹在 0.5–2.0（非整步的经典预设仍可显示在刻度之间，拖动时吸附），拖动中实时生效、松手后持久化。经典模式 6 档预设保持默认全局行为。
- **测试与文档**：新增临时倍速 / 切歌回落 / 全局提升与倍速格式化吸附单测；仿汽水更多入口 → 独立弹窗 / 滑杆步进 / 「应用到全部音乐」切换测试；tab 内面板盖住 tab 栏的几何与命中测试、系统返回先关面板测试；更新更多面板 golden，新增倍速弹窗与 tab 更多面板 golden（共 47 张）；同步架构、能力、兼容性、测试、计划与 AGENTS 文档。

**后果**：仿汽水音乐底部面板、倍速与曲目信息交互更接近汽水音乐；倍速可任意 0.1x 调节且可选全局 / 仅当前曲；经典模式与其它页面行为不变。\n

## ADR-0073 授权在线推荐音源与仿汽水推荐流

**背景**：希望在仿汽水音乐 tab 像汽水 App 一样上下滑推荐歌曲。汽水音乐没有可直接调用的公开推荐 API，非官方接口涉及登录签名 / 风控 / 音频解密，不稳定且存在版权与合规风险；客户端也不应内置抓取或解密。

**决定**：

- **契约与接入**：在 `packages/contract/schema/music-recommendation.schema.json` 与 `docs/music-recommendation.md` 定义授权音源契约：`POST /v1/recommendations` 分页推荐（Bearer Token、游标、limit、excludeIds、recentTrackIds、likedTrackIds）与 `POST /v1/tracks/{id}/playback` 刷新播放地址；只接受 HTTPS（本机联调允许 localhost / 127.0.0.1）的播放 / 封面地址，校验字段、请求头数量与换行。客户端不实现任何非官方抓取或解密。
- **配置与隐私**：设置页新增「在线推荐」子页（`MusicRecommendationSettingsPage`），保存开关 / 服务地址到 `media-settings.json`，访问 Token 只存 `CredentialVault` 的 `music_feed` 键（不写 JSON、不回显、不进日志），支持测试连接（`limit=1`）与清除配置；未配置或平台不支持安全保存时仿汽水 tab 不发请求并保留本地空态与「配置推荐音源」入口。
- **播放能力**：`PlaybackEngine` 保持原接口，新增可选 `RemoteAudioPlaybackEngine.openRemoteAudio(RemoteAudioSource)`；Android / iOS 的 `just_audio` 实现用 `AudioSource.uri` 附加请求头播放远程流，测试 fake 实现同一能力，不支持远程流的平台仍可编译。`MusicTrack` 新增可选 `RemoteMusicInfo`（id / 播放地址 / 专辑 / 过期时间 / 请求头），`progressKey` 使用 `remote:<id>`；远程曲目跳过本地进度读写、最近播放与会话快照持久化。
- **控制器与会话**：`MusicRecommendationController` 负责分页、已见 id 去重 / 排除、距队尾 3 首预取下一页、失败保留当前播放并在末尾点按重试、向会话注入播放地址刷新回调；`MusicPlaybackSession` 新增 `playRecommendationQueue`（固定顺序、清空旧本地快照）、`appendToQueue`（追加不打断当前曲、自然播完可接续）、`isRecommendationQueue`；`_openTrackAudio` 在地址过期前 30 秒或首次打开失败时刷新一次再重试。
- **仿汽水 UI**：配置后 tab 顶栏显示「为你推荐 / 换一批推荐」，空态显示「为你推荐」；进入 tab 且无歌时自动加载首批；曲目信息弹窗对远程曲目显示标题 / 作者 / 专辑 / 平台 / 时长；更多面板在推荐流固定顺序播放，模式按钮不改队列顺序；预取失败 / 加载中 / 没有更多提示显示在末页提示行，失败时点按重试；未配置时保留本地音乐 / 已下载入口。
- **测试与文档**：新增音源客户端、设置保险库、控制器 / 会话、设置页、仿汽水推荐流 widget 测试与契约文档；新增推荐流与在线推荐设置页 golden（共 49 张），同步架构、能力、兼容性、测试、计划、ADR 与 AGENTS。总测试 696 个。

**后果**：仿汽水音乐推荐流体验与汽水 App 一致且可对接任意符合契约的授权后端；未配置时行为与本地播放完全兼容；客户端不承担第三方平台抓取 / 解密风险。远程流只播放不下载，推荐歌曲不写入本地历史 / 会话快照；Web 音乐播放当前不启用，远程流网络层保留桩实现。

## ADR-0074 内置无服务器汽水公开推荐与多平台音源目录

**背景**：用户希望无需部署 Go 服务，直接加载汽水热歌和推荐歌单并支持上下滑、预取与刷新播放地址；并希望音源代码集中在一个目录、按平台分文件管理，便于以后新增 QQ 音乐、网易云音乐。项目规则禁止移植 Cookie、官方客户端签名器、VIP 整曲或音频解密；参考过的 `guohuiyuan/music-lib` 采用 AGPL-3.0，不把其 Go 代码复制进客户端。

**决定**：

- **目录与接口**：`lib/capabilities/music_feed/` 按「共享层 + `sources/<platform>/`」组织：`music_feed_types.dart` / `music_feed_source.dart` 定义通用 DTO 与 `MusicFeedSource`，`music_feed_registry.dart` 登记内置音源与创建；`shared/music_feed_pool.dart` 统一候选池 10 分钟缓存、轮转游标、排除 id 过滤，`shared/music_feed_validation.dart` 统一地址 / 请求头 / 错误映射；`music_feed_http*.dart` 保留条件导出的设备端匿名 JSON 网络层。每平台目录只放 endpoints / models / source；以后新增 QQ / 网易云只需新增目录、登记注册表与固定样本单测，不改播放器或其他平台。
- **内置汽水公开推荐**：默认音源 `soda`（设置页「汽水音乐」），无需服务器、Token 或 Cookie。`SodaMusicFeedSource` 匿名请求公开热歌榜、发现页 `discover/mix` 推荐歌单及歌单详情，多源去重混合进候选池；推荐列表只返回元数据、不预取 `streamUrl`。播放时才匿名请求 `seo_track`（失败回退 Web `track_v2`）及 `url_player_info` 的 `PlayInfoList`；只选择 `PlayAuth` 为空的候选，免费歌曲播放公开完整流，会员歌曲返回 `preview: true` 并由界面标记「试听」，全部候选需 `PlayAuth` 时抛出「该歌曲需要会员，暂不支持播放完整版本」，绝不请求 App 整曲接口或调用解密。
- **自定义授权音源**：原有 HTTPS 地址 + Token 服务保留为可选来源 `custom`；`media-settings.json` 新增 `musicFeedSource`（默认 `soda`，旧版已启用自定义配置自动迁移为 `custom`），Token 仍只存保险库 `music_feed` 键。设置页提供来源切换、内置源测试连接、自定义源配置 / 测试 / 清除；自定义源未配置完整时保留本地空态与配置入口。
- **延迟播放与试听**：契约与客户端放宽推荐条目的 `streamUrl` 为可选，播放器打开时若地址为空或过期则调用 `resolvePlayback`；播放结果增加可选 `preview`，写入 `RemoteMusicInfo`，曲目进度 key 纳入音源 id（`remote:<sourceId>:<id>`）；试听片段在仿汽水来源标签与曲目信息平台行显示「· 试听」。`MusicRecommendationController` 通过注册表选择音源，保留分页预取、失败重试、固定顺序、不写本地历史等行为。
- **测试与文档**：新增 `test/fixtures/music_feed/soda/` 固定 JSON 样本与 `soda_source_test.dart`、自定义源延迟取流 / preview 测试、设置来源持久化与迁移测试、设置页与仿汽水默认汽水源 widget 测试；更新 Golden（在线推荐设置页与 tab 顶栏入口，共 49 张）；同步更新 `music-recommendation.md`、契约 schema、架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档；`flutter test` 共 706 个全部通过。

**后果**：装上 APK 后无需任何服务器即可在仿汽水音乐 tab 上下滑汽水热歌与推荐歌单歌曲；免费歌曲播放公开完整流，会员歌曲只播放公开试听片段；客户端不承担 Cookie / 签名 / 解密风险。平台公开接口若改版或限流，会降级为可重试错误并保留本地入口；音源目录结构让后续 QQ / 网易云接入保持隔离。

## ADR-0075 在线音频关闭本机明文代理，直接由平台播放器发送请求头

**背景**：1.0.66 的汽水推荐流可以正常加载列表，但所有歌曲播放都提示「播放失败，请稍后重试」。排查发现播放地址本身有效（CDN 返回 `HTTP 206`、`audio/mp4`，`ffprobe` 识别为 AAC 44.1kHz 立体声），问题在 `just_audio`：`AudioSource.uri` 带 `headers` 时默认开启 `useProxyForRequestHeaders`，把地址改写成 `http://127.0.0.1:<port>/...` 的本机 HTTP 代理；应用 `minSdk = 29` 且 release 清单未允许明文流量，Android 直接拦截该代理请求，ExoPlayer 尚未连接 CDN 就失败。

**决定**：`IoPlaybackEngine.openRemoteAudio` 创建 `AudioPlayer(useProxyForRequestHeaders: false)`，由 Android ExoPlayer / iOS AVPlayer 原生直接发送请求头，不启用全局明文流量，也不改动本地音频播放路径；汽水播放地址继续携带桌面 UA，同时兼容自定义音源的请求头。

**后果**：在线音频不再依赖本机 HTTP 代理，修复 release 包全部远程歌曲无法播放的问题；以后新增需要请求头的在线音源直接复用该能力，不引入明文网络配置。

## ADR-0076 默认本地推荐源与顶部居中推荐源切换

**背景**：希望首次安装默认推荐源为本地，后续切换记住并在下次打开软件时自动沿用；仿汽水音乐「音乐」tab 顶部右侧的推荐按钮改为顶部居中的「推荐源」文字按钮，下方显示当前来源，点击可切换。用户确认「本地」为本地音乐库与已下载音频合并去重。

**决定**：

- **来源与默认**：`MusicFeedRegistry` 新增 `local` 描述（名称「本地」，不发起网络请求）；`MediaSettings.musicFeedSource` 默认值改为 `local`，旧版已启用自定义配置继续自动迁移为 `custom`，已有保存的 `soda` / `custom` 保持原值，未知或空值回退 `local`；`MediaSettingsStore` 增加 `loaded` 标记，推荐控制器等设置读取完成后再自动加载，避免启动时用默认来源抢跑。
- **本地推荐**：`MusicRecommendationController` 增加 `localTracksLoader`，由 `AppShell` 注入：加载 `MusicLibraryController.items` 与 `MediaTaskStore` 已下载音频，通过 `mergeLocalMusicTracks` 按 `progressKey` 去重（本地优先）组成普通本地队列，保留进度 / 最近播放 / 会话恢复；无权限或空库时不弹权限、保留空态与本地 / 已下载入口，从本地音乐页授权返回且队列为空时自动刷新。`switchSource` 持久化来源并立即重载；设置页外部修改来源也会触发重载。
- **顶部入口**：移除仿汽水音乐 tab 顶部右侧的推荐按钮，改为顶部居中 `MusicPlayerSourceButton`（上行「推荐源」、下行当前来源名），点击用统一 `showPixelActionSheet` 展示 本地 / 汽水音乐 / 自定义授权音源（当前项标注「当前」）；选择后立即切换并持久化，重复选择当前在线来源即换一批；本地空态不显示在线「为你推荐」按钮；全屏仿汽水播放页不新增该入口。
- **设置页与测试**：设置页「在线推荐」加入本地选项、本地时不显示测试连接，清除自定义配置后回到本地。新增本地合并 / 控制器 / 默认来源 / 启动竞态 / 顶部切换与持久化测试；更新仿汽水 tab、推荐流与设置页 golden（共 49 张）；`flutter test` 共 712 个全部通过；同步 `music-recommendation.md`、架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档。

**后果**：新装默认不联网、直接使用本地音乐与已下载音频；用户可随时从音乐 tab 顶部切换到汽水公开推荐或自定义源，选择会被记住并在下次启动自动加载。

## ADR-0077 推荐源目录统一收拢、顶栏文字同色与更多面板推荐源入口

**背景**：顶栏「推荐源」文字使用强调色 / 次要色，会随封面取色变化，和旁边按钮不一致；部分用户不知道它可以点击。同时本地推荐源此前分散在控制器、AppShell 与 `music_sources.dart`，没有像汽水 / 自定义源一样放进独立子目录，后续新增 QQ 音乐、网易云音乐容易混乱。

**决定**：

- **目录统一**：新增 `lib/capabilities/music_feed/sources/local/local_source.dart`（`LocalMusicFeedSource`）负责本地音乐与已下载音频合并去重；`MusicFeedLocalItem` 加入通用 DTO，本地库 / 下载历史通过 `AppShell` 注入回调提供，能力层不反向依赖 features；注册表统一登记 `LocalMusicFeedSource.info`。`music_feed/sources/` 下每个推荐源一个子目录（`local/`、`soda/`、`custom/`），以后 QQ / 网易云照此新增并登记。
- **文字颜色**：`MusicPlayerSourceButton` 的「推荐源」与下方当前来源名统一使用 `palette.foreground`，与旁边图标按钮同色，不再随封面取色强调色变化。
- **更多面板入口**：提取共享 `pickMusicFeedSource` / `showMusicFeedSourcePicker`（`player/shared/music_player_source_picker.dart`）；仿汽水「更多」面板圆形操作行第一位新增「推荐源」按钮（`soda-more-source`），点击打开同一来源选择面板，选中后关闭更多面板并持久化切换，取消回到更多面板。经典模式折叠更多不变。
- **测试与文档**：更新本地源合并 / 转换 / 控制器测试、顶栏颜色断言、更多面板第一位推荐源切换测试；更新仿汽水 tab / 推荐流 / 更多面板 golden（共 49 张）；`flutter test` 共 714 个全部通过；同步 `music-recommendation.md`、架构 / 能力 / 兼容性 / 测试 / AGENTS 文档。

**后果**：推荐源代码结构清晰，新增来源只需新增 `sources/<id>/` 子目录并登记；「推荐源」在顶栏与更多面板都有明确入口，文字颜色与播放器其它按钮一致。

## ADR-0078 本地个性化推荐算法与收藏 / 本地歌单 / 播放统计

**背景**：本地推荐源原本只是把本地音乐与已下载音频按顺序合并，缺少商业音乐 App 那种“根据收藏、歌单、播放次数等因素推荐”的体验；同时喜欢 / 收藏、加歌单、少推荐还是占位按钮，没有真实数据来源。

**决定**：

- **口味数据**：新增 `MusicTasteStore` / `JsonMusicTasteStore` / `MemoryMusicTasteStore`（`<support>/music-taste.json`）与 `MusicTasteController`，保存收藏列表、本地歌单（id / 名称 / 创建时间 / 曲目快照）与按 `progressKey` 记录的播放次数 / 完播次数 / 跳过次数 / 最近播放 / 最近跳过 / 少推荐；`MusicPlaybackSession` 增加可选 `tasteStore`，在本地 / 已下载曲目真正开始播放时计一次播放（暂停继续不重复），自然播完记完播，播放不到 30% 手动切歌记跳过，远程曲目不记录。
- **推荐算法**：`sources/local/local_recommender.dart` 纯 Dart 实现 `localRecommendationWeight` 与 `recommendLocalTracks`。权重：基础 `1.0`、收藏 `+4.5`、每个歌单 `+1.2`（最多 3 个）、播放次数 `log2(1+n)` 封顶 `+4.0`、完播率 `+1.5×完播/播放`、跳过率 `-2.0×跳过/(播放+跳过)`、少推荐 `×0.08`、最近播放 6h/24h/7d 分别 `×0.35/0.55/0.8`、从未播放 `+1.2`、超过 30 天未播 `+0.5`，再乘 `0.6–1.4` 随机扰动；按指数竞赛 `-ln(U)/weight` 升序做加权随机排列（无放回）。每次打开软件 / 切换来源 / 重新选择本地源都会生成新的加权随机顺序，收藏与常听歌曲更靠前但不固定。
- **收藏与本地歌单 UI**：仿汽水「喜欢」与经典「收藏」对本地 / 已下载曲目真实切换（新增 `favoriteFilled` 图标 token，实心 + 强调色），在线曲目仍占位；仿汽水「更多」面板「加歌单」支持选择已有本地歌单或新建歌单并去重加入，「少推荐」切换负反馈；首页「收藏」标签展示收藏列表并可播放 / 取消收藏，「我的」标签展示本地歌单，`+` 新建歌单，点击进入 `MusicPlaylistPage` 查看 / 播放 / 移除歌曲 / 删除歌单。
- **测试与文档**：新增 `local_recommendation_test.dart`（权重、加权随机可复现与倾向性、本地源接入口味）、`music_taste_test.dart`（状态 / JSON 持久化 / 会话统计），更新首页与播放器 widget 测试；更新在线推荐设置页 golden（共 49 张）；`flutter test` 共 721 个全部通过；同步 `music-recommendation.md`、架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档。

**后果**：本地源从“顺序播放本地库”升级为带权重的个性化随机推荐；收藏、歌单、播放次数、完播、跳过、最近播放与少推荐都有真实数据支撑，后续新增推荐因素只需扩展口味信号与权重公式。

## ADR-0079 仿汽水推荐流 9 首滑动窗口队列

**背景**：仿汽水推荐流此前把每次拉取（20 首）累积成不断变长的固定队列，已播歌曲不会从当前播放列表移除，向下滑只是把下标往回挪；与汽水音乐「当前播放列表随时变化」的体验不一致。用户确认：首次取 9 首；向上滑切下一首时当前曲移出当前播放列表，下一首顶到第一位，滑到倒数第三首（当前播放列表剩 3 首）时再取 6 首追加到末尾补回 9 首；向下滑切上一首时把历史歌曲重新插到当前播放列表第一位，数量不设上限；规则应用到仿汽水音乐 tab 的全部推荐源（本地 / 汽水 / 自定义），经典播放器与普通本地队列不变；本地曲库全部出现过后按最新口味重新加权随机循环。

**决定**：

- **会话窗口模型**：`MusicPlaybackSession` 增加 `isFeedQueue` 与 `activeQueue` / `activeQueueStart` / `activeQueueLength`。仿汽水推荐流通过 `playFeedQueue` 启动：完整队列保留历史前缀，当前播放列表是当前曲及之后；向上滑 / 下一首 / 自然播完使下标前进（当前曲离开当前播放列表），向下滑使下标后退（历史曲目自动回到第一位，列表可超过 9 首且无上限）；不写会话快照。队列条目分配出现序号，`queueEntryKeyAt` 在同一首歌因本地循环同时出现在历史与当前列表时返回唯一键。
- **9 / 6 补歌**：`MusicRecommendationController` 首批请求 `limit: 9`，当前播放列表剩 3 首（倒数第三首）时补 `limit: 6`；在线源维护游标与已见 id，失败保留当前播放并支持在倒数第三首 / 末尾点按重试；`appendToQueue` 在推荐流中只与当前播放列表去重，允许历史保留旧位置，自然播完停在末尾时追加后可自动接续。本地源新增 `loadCatalog` / `loadBatch`，按当前播放列表排除后使用最新口味加权随机取 6 首，曲库耗尽后重新生成一轮循环，只有一首歌时允许循环该曲。
- **播放列表与显示**：仿汽水「更多」面板的播放列表卡片与经典队列面板在推荐流中只展示当前播放列表（当前曲 + 后续），不显示已滑走历史；序号按当前播放列表计算，点选跳转与待播操作沿用绝对队列下标。仿汽水竖向 PageView 保留完整队列页，下滑可自然回到历史页，上滑在末页等待补歌；推荐流固定顺序播放，不循环回绕。
- **测试与文档**：新增/扩展 `music_recommendation_test.dart`（9/6 滑动窗口、下滑历史无上限、自然播完补歌）、`local_music_feed_test.dart`（本地 9/6 循环与当前列表去重）、`local_recommendation_test.dart`（分批排除与单曲循环）、`soda_recommendation_test.dart`（倒数第三补 6 首、播放列表只显示当前及后续、下滑加回历史）；`flutter test` 共 726 个全部通过；同步更新 `music-recommendation.md`、架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档。

**后果**：仿汽水推荐流改为类似商业音乐 App 的滑动窗口播放列表，当前播放列表在纯向上滑时最多 9 首，向下滑可无限回看历史；本地与在线来源共享同一套窗口交互，后续新增推荐源只需实现分批拉取 / 补歌接口。

## ADR-0080 仿汽水推荐流不恢复上次会话快照，进入音乐 tab 始终重新生成 9 首

**背景**：1.0.71 把仿汽水推荐流改成 9 首滑动窗口后，用户反馈播放列表仍有上百首本地歌曲。排查发现：1.0.70 本地推荐用普通队列播放并把全量本地歌曲写入 `music-session.json`；1.0.71 启动时 `MusicPlaybackSession.init()` 先恢复了这份旧快照，`SodaMusicPlayerBody._maybeAutoStart()` 又因 `session.hasTrack == true` 跳过 `startFresh()`；控制器要求 `session.isFeedQueue` 才生效，于是推荐流未启动，更多面板按普通队列展示了全部 100+ 首。用户确认：每次打开 app、点音乐 tab 时都重新生成 9 首推荐流，推荐播放列表不存上一次 app 的播放状态。

**决定**：

- **旧快照不进入推荐流**：`MusicPlaybackSession` 增加 `restoredFromSnapshot`（启动快照恢复时置真，新队列 / 关闭时清除）与队列操作代次 `_queueEpoch`（防止异步读取旧快照晚于新队列操作后恢复旧状态）。仿汽水推荐流继续不写会话快照，`playFeedQueue` 清空旧快照。
- **进入 tab 重新生成**：`AppShell` 将「当前选中音乐 tab 且没有二级页面遮挡」作为 `active` 传给嵌入的 `MusicPlayerStage` / `SodaMusicPlayerBody`。仿汽水 tab 可见且推荐源已读取、已配置时，如果当前无歌或队列来自上次快照恢复，会先 `session.close()` 清空旧队列 / 取消启动恢复，再 `startFresh()` 重新生成 9 首；不再被 `session.hasTrack` 阻止。未配置完整的自定义源保持原行为（不自动请求，补全配置后等用户点按或重新进入 tab）。
- **边界**：同一轮 app 内切去其它底部 tab 再回来且当前已经是推荐流时保留当前 9 首窗口；本次会话中手动播放的普通队列保持「只换皮不打断播放」；二级页面（本地音乐 / 全屏播放页等）遮挡时不在后台替换队列。
- **测试与文档**：新增 widget 测试覆盖旧 120 首快照进入仿汽水 tab 被丢弃并生成 9 首本地推荐、更多面板不再显示旧队列、tab 不可见不替换、可见后才生成、本次手动普通队列保留；新增 AppShell 集成测试覆盖打开 app 后点音乐 tab 丢弃上次快照并生成 9 首、切走再回保留当前推荐流；扩展本地源不写会话快照与 `restoredFromSnapshot` 测试；`flutter test` 共 730 个全部通过；同步更新 `music-recommendation.md`、架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档。

**后果**：升级后旧的本地全量队列快照不会再出现在仿汽水推荐播放列表；每次打开 app 后进入音乐 tab 都会得到新的 9 首推荐流（本地按当前口味加权随机），不再显示上百首旧队列。

## ADR-0081 推荐流播放列表去掉序号与来源，第二行改为「作者 · 专辑」，模式只留顺序 / 单曲循环

**背景**：仿汽水推荐流的更多面板里，播放列表沿用经典队列的行样式：行首有序号，第二行取 `MusicTrack.secondaryLine`（`作者 · 来源`），所以本地曲目会显示「Birdy · 本地音乐」；标题用 L4（行高 1.5）、副标题用 L5（行高 1.6），主题放大字号后两行之间的空白明显偏大。推荐流还把播放模式写死为「顺序播放」且不可点，用户无法切到单曲循环。

**决定**：

- **推荐流行去掉序号**：`_queueRow` 在 `session.isFeedQueue` 为真时不再渲染序号列，经典队列面板仍保留序号。
- **第二行只显示作者与专辑**：`MusicTrack` 增加可选 `album`；本地音乐扫描的 `LocalMusicItem.album` 经 `MusicFeedLocalItem.album` 带到推荐流，在线歌曲继续用平台专辑（`displayAlbum` 优先 `remote.album`）。推荐流第二行改为 `artistAlbumLine`（`作者 · 专辑`，无专辑只显示作者），不显示「本地音乐 / 抖音 / 下载音频」等来源；紧凑样式用 L5 的 `micro` 变体并去掉两行间的固定间隔，行高约 57 → 46。
- **模式只留两态**：推荐流新增 `cycleFeedPlayMode()`，只在「顺序播放」（`MusicRepeatMode.off`）与「单曲循环」（`one`）之间切换；播放列表胶囊与更多面板圆形按钮都改为可点，经典模式仍是四态。`playFeedQueue` 保留本次 app 内已选的单曲循环，否则回到顺序播放；推荐流不写会话快照，下次打开 app 回到默认。
- **边界保护**：推荐流在单曲循环下上下滑到头、PageView 回弹、`skipNext` / `skipPrevious` 与播完回绕都不再跳到整段会话历史（避免列表重新出现上百首）；顺序播放到末尾仍交给滑动窗口继续补歌。
- **测试与文档**：新增推荐流播放列表 golden（`soda_recommend_playlist.png`），扩展 `soda_recommendation_test`（无序号、作者 · 专辑、不显示来源、两态切换）、`music_session_test`（单曲循环重播、上下首不跳历史、重新生成保留模式）、`music_stores_test` / `local_music_feed_test`（专辑字段与第二行），`flutter test` 共 732 个全部通过；同步更新 `music-recommendation.md`、架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档。

**后果**：推荐流播放列表不再出现序号和推荐来源，第二行只保留作者与专辑，行距明显收紧；播放模式可以在顺序播放与单曲循环之间切换，且不会因为切歌把历史队列重新拉回当前列表。

## ADR-0082 仿汽水模式拆分推荐流与普通两个独立播放器，互斥播放并区分状态记忆

**背景**：仿汽水模式下只有一个全局 `MusicPlaybackSession`，从音乐 tab 首页（音乐库）点本地音乐 / 已下载 / 歌单歌曲会直接替换同一会话队列，推荐流播放状态与 9 首窗口随之丢失；返回音乐 tab 又会因为不是推荐流队列重新生成推荐流。用户期望像汽水音乐一样：推荐流播放器独立存在，暂停时记住当前曲与位置；歌单 / 本地 / 已下载等走另一个播放器，点歌进入它的全屏播放页，退出显示迷你条，点迷你条回全屏；两个播放器互斥，推荐流播放时关闭普通播放器并隐藏迷你条，推荐流播放期间任何页面都不显示迷你条；普通播放器在播时仿汽水 tab 底部 tab 栏上方显示它的迷你条；仿汽水模式下普通播放器不保存 / 恢复上次 app 状态；切回经典模式时推荐流暂停并记住状态。

**决定**：

- **双独立会话**：`AppShell` 持有普通播放器 `MusicPlaybackSession`（歌单 / 本地 / 已下载 / 搜索 / 最近 / 收藏 / 任务音频 / 经典模式，负责全屏播放页与迷你条）和推荐流播放器 `MusicPlaybackSession`（只给仿汽水音乐 tab、底部 tab 播放键、封面取色与推荐控制器；使用内存会话存储、`snapshotEnabled: false`，暂停后保留队列 / 当前曲 / 位置 / 窗口 / 单曲循环）。`main.dart` 在生产环境创建两个会话并注入，`AppShell` 在独立渲染时自建推荐流会话；测试可注入 `musicFeedSession`。
- **共享存储**：新增共享 `MusicRecentController`（`music_recent_controller.dart`）统一最近播放列表与 `music-recent.json` 写入；两个会话共享同一个口味控制器 `MusicTasteController`、最近播放控制器与逐曲进度 `MusicProgressStore` 实例，避免互相覆盖 `music-taste.json` / `music-recent.json` / `music-progress.json`；会话快照仍各自独立。
- **互斥协调**：`AppShell` 监听两个会话：普通播放器 `playing` 时若推荐流在播则 `pause()`（保留状态）；推荐流 `playing` 时若普通播放器有歌则 `close()`（停止、清空队列与快照，迷你条消失）；视频播放暂停两者。`MusicRecommendationController` 增加 `shouldAutoPlay` 回调与 `startFresh(autoPlay:)`，`playFeedQueue` 增加 `autoPlay` 参数：进入仿汽水 tab 自动加载时若普通播放器有歌只加载暂停态，用户点推荐流播放 / 滑动切歌 / 空态「为你推荐」才播放并关闭普通播放器。
- **全屏页与迷你条**：新增 `playMusicQueue`（`music_navigation.dart`），本地音乐 / 已下载 / 歌单 / 搜索 / 最近 / 收藏点歌在仿汽水模式下播放普通队列后自动打开 `MusicPlayerPage`（仿汽水皮肤）；退出后 `MusicOverlayHost` 显示普通播放器迷你条，点迷你条回全屏。迷你条只绑定普通播放器；`AppShell` 在仿汽水 tab 底部透明 tab 栏上方显示普通播放器迷你条，并通过 `bottomOverlayInset` 让推荐流进度条与内容上移让出空间；推荐流播放时普通播放器为空，任何 tab / 二级页都没有迷你条。
- **会话快照策略**：`MusicPlaybackSession` 增加 `snapshotEnabled` 与 `setSnapshotEnabled`；仿汽水模式下普通播放器关闭快照读写并清理旧快照（`init` 不恢复旧队列），经典模式保留原恢复 / 保存行为。`main.dart` 先读取听歌模式再初始化普通会话；`AppShell` 在模式切换时同步策略：切到经典时暂停推荐流并保留状态，切回仿汽水时停在上次那首与位置等待用户播放。
- **测试与文档**：新增推荐流播放列表 / 仿汽水 tab 迷你条 golden（`soda_music_tab_mini_player.png`，共 51 张），重出受推荐流播放列表行样式影响的 `soda_music_tab_more.png`；新增 widget 集成测试覆盖双播放器互斥、点歌自动进全屏页、退出迷你条与点回全屏、仿汽水 tab 迷你条位置与进度条避让、普通播放器在播时推荐流加载暂停态、切回经典暂停保留状态；新增会话测试覆盖 `snapshotEnabled`、关闭时 `init` 不恢复旧快照、共享口味 / 最近播放且队列独立；`flutter test` 共 739 个全部通过；同步更新架构 / 能力 / 兼容性 / 测试 / 计划 / 推荐流 / AGENTS 文档。

**后果**：仿汽水模式下推荐流与歌单等播放互不破坏队列；普通播放器被推荐流接管即消失且不记忆；仿汽水模式重启不会恢复上次普通队列；经典模式行为保持不变。

## ADR-0083 汽水公开推荐改用发现页电台 + 电台歌曲流，并持久化匿名设备参数与轮换

**背景**：原内置汽水源只用固定热歌榜加 PC `discover/mix` 前两个通用编辑歌单，按 2:1 交错，且每次请求都用当前毫秒时间戳生成 `device_id` / `iid` / `fp`；结果是推荐内容固定、刷新只是在同一池里轮转，也没有使用官方发现页的电台和电台连续推荐歌曲流。对照 `guowenye/qishui-api` 的公开匿名接口后确认：App 端 `/luna/discover` 返回 `discover_radio` 电台与 `discover_playlist` 歌单，`/luna/feed/radio/tracks` 匿名可返回带 `has_more` 的推荐歌曲 Feed，`/luna/playlist/detail` 可匿名取歌单歌曲；而 `/luna/feed/song-tab`（DailyMix）裸调返回 `1000006 当前设备无法访问`，账号个性化仍需登录，VIP 完整播放需要解密，均不在本次匿名增强范围内。

**决定**：

- **App 公开发现页与电台优先**：`SodaMusicFeedSource` 先请求 `POST https://beta-luna.douyin.com/luna/discover`（`Luna/19.1.0 Android`，`first_request=true`）解析电台与歌单资源；按当前轮换选择最多 2 个电台请求 `POST /luna/feed/radio/tracks`（`radio_id` + `count` + `cursor`）并选择最多 1 个发现页歌单请求 `POST /luna/playlist/detail`（`count=100`）；电台歌曲与歌单歌曲按 2:1 去重混合，不再以热歌榜为主内容。
- **逐级降级**：App 发现页失败时回退公开 PC `POST /luna/pc/discover/mix` 取歌单；App 歌单详情失败时回退 PC `GET /luna/pc/playlist/detail`；电台与歌单全部失败时回退公开热歌榜 `GET /luna/pc/charts/7036274230471712007`；全部失败返回「汽水音乐暂时不可用，请稍后重试」。
- **稳定匿名身份与轮换**：新增 `soda_identity.dart`：`JsonSodaIdentityStore` 在 `<support>/soda-anonymous.json` 首次生成随机 16 位数字 `deviceId` / `installId` / `fp` 并持久化，后续复用；`rotation` 每次重新加载推荐池递增，用于轮换下一组电台与歌单（「换一批」不再只是同一池轮转）。`MusicFeedRegistry.create` 与 `MusicRecommendationController` 支持注入 `SodaIdentityStore`，`AppShell` 传入 `JsonSodaIdentityStore(files: _files)`；测试注入 `MemorySodaIdentityStore`。只保存随机匿名参数与计数，不保存账号、Cookie 或 Token。
- **保持边界**：播放地址解析仍走公开匿名 H5 SEO / PC `track_v2`，只选择无需 `PlayAuth` 的流，会员歌曲仅试听片段并标记 `preview`，不携带 Cookie、不使用签名头、不调用 App 整曲接口、不移植解密；音源描述与设置页文案改为「发现页电台与推荐歌单」。
- **测试与文档**：新增 `discover.json` / `radio_radio-*.json` 固定样本，重写 `soda_source_test.dart` 覆盖发现页电台 + 歌单混合分页、轮换下一组电台 / 歌单、匿名身份持久化与 PC 兜底复用稳定设备参数、App 发现页 / 歌单 / 电台逐级降级、全部失败提示与原有播放解析边界；更新设置页测试验证发现页请求与 App UA；`flutter test` 共 740 个全部通过；同步更新推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档；版本升 `1.0.75+76`。

**后果**：汽水推荐源的内容从固定热歌榜 + 通用编辑歌单变为官方发现页电台与歌单 + 电台连续歌曲流，换一批会切换电台 / 歌单，匿名设备参数稳定；仍不是账号个性化推荐，DailyMix 与 VIP 完整播放不在范围内。

## ADR-0084 公共平台登录能力与汽水音乐车机 OAuth 扫码登录

**背景**：汽水音乐需要可选登录态与官方推荐流，但旧的网页通行证二维码通道（`ucenter_web/app/sdk-next` / `light/invoke/scan_login`）已失效，手动导入 Cookie 又要求用户从 PC 客户端提取、普通手机用户不可用。抖音开放平台车机 OAuth 可下发抖音 App 可直接识别的 `aweme://authorizedy?...` 深链二维码，确认后换取 access_code、P-256 ticket-guard 证书与 ticket，并用同一车机协议读取官方 `feed/song-tab` 推荐流。扫码、轮询、账号管理与凭据存储应作为公共组件，不绑死在推荐源或播放器上。

**决定**：

- **公共登录能力层**：新增 `lib/capabilities/platform_login/`：`platform_login_types.dart` 定义 `PlatformLoginProvider`（二维码创建 / 状态轮询 / 资料读取 / 凭据格式校验）、`PlatformQrLogin`、`PlatformQrStatus`、`PlatformAccountProfile`、`PlatformLoginResult` 与二维码图片 data URL 解码；`platform_login_registry.dart` 登记平台提供方；`providers/soda/soda_login_provider.dart` 实现汽水音乐抖音开放平台车机 OAuth：`GET /oauth/get_qrcode/` → `GET /oauth/check_qrcode/` → `GET /api/luna/v1/platform/access/code/get/` → `POST /passport/open/get_access_ticket/` → `POST /api/luna/v1/platform/me/info/`；`soda_car_crypto.dart` 用纯 Dart BigInt 实现 P-256 密钥生成、PKCS#10 CSR、ECDSA SHA-256 DER 签名与 ticket-guard 请求头，不新增依赖。`MusicFeedHttpResponse` 增加通用 `headers`，IO 网络层收集响应头供换票读取 `bd-ticket-guard-server-data`。
- **公共界面与控制器**：新增 `lib/features/platform_login/`：`PlatformLoginController` 按提供方管理账号，把车机登录凭据 JSON（`ticket` / `guardKey` / `guardCert` / `guardTsSign` / `accessCode` / `openId` / `userId` / `deviceId` / `expiresAt`）与账号资料存入 `CredentialVault` 的 `platform_login:<平台 id>` 键（当前 `platform_login:soda`），不写 `media-settings.json` 并从平台解析 Cookie 映射排除；初始化时清理旧版不兼容凭据，刷新资料遇到失效时自动退出；`qr_login_dialog.dart` 为通用扫码弹窗：直接显示服务端下发 PNG、约 5 分钟有效期倒计时、每 2 秒只查询状态、后台暂停 / 回前台立即查询、过期显示「二维码已过期」与手动刷新按钮且不自动刷新、关闭停止轮询并清理临时状态；`platform_login_page.dart` 为「平台登录管理」子页，显示昵称 / 账号 ID / 会员标记，可扫码登录、刷新资料、确认退出。
- **入口**：设置 tab 新增「平台登录管理」；仿汽水「推荐源」选择面板在汽水音乐下方增加账号状态行（未登录点击登录 / 已登录点击管理）；在线推荐设置页选中汽水音乐时显示「汽水音乐账号（可选）」区块（扫码登录 / 账号管理 / 退出登录）；`AppShell` 创建并注入同一个控制器，仿汽水「更多」面板 5 个圆形按钮保持不变。
- **推荐源接入**：`SodaIdentityStore` 持久化稳定 19 位 `carDeviceId` 供登录与车机推荐流共用；新增 `soda_car_protocol.dart` / `soda_car_api.dart`，默认先请求 `client/token/get/` 获取公开 `client_token`，再调用 `feed/song-tab/`（`err_no=28001008` 时刷新 token 重试一次；登录后只在 `common_params.user_id` 附带账号标识）；解析 `track_entity` 为现有 `SodaTrack` / `MusicFeedItem`；车机推荐流失败时回退现有发现页电台 / 推荐歌单 / 热歌榜，`MusicFeedPool` 继续负责分页与换一批。本轮不做熟悉 / 新鲜 / 场景选择器，也不混入账号歌单 / 喜欢。
- **播放解析保持匿名**：`resolvePlayback` 继续走公开 H5 SEO / Web `track_v2`，不携带 Cookie 或登录凭据、不调用 App 整曲接口、不移植解密；会员歌曲仅返回公开试听片段并标记 `preview`，带 `PlayAuth` 的候选直接拒绝。旧的网页扫码与手动导入入口、代码及无用 Cookie 规范化代码全部移除。
- **测试与文档**：新增 `soda_car_crypto_test.dart`、重写 `test/media/platform_login_test.dart` 与 `test/widgets/platform_login_test.dart`，扩展 `soda_source_test.dart` 覆盖车机推荐流、登录后 `user_id`、token 刷新重试、失败回退与播放匿名；`flutter analyze` 0 issue、`flutter test` 共 757 个全部通过；同步更新推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档；版本升 `1.0.78+79`。

**后果**：汽水登录重新使用可用的官方车机 OAuth 扫码，二维码可由抖音 App 直接确认并截图使用；车机登录凭据只在本机保险库，推荐流默认使用官方推荐流并在失败时自动回退匿名发现页（取代 ADR-0083 中以发现页电台 / 推荐歌单为默认来源的行为，发现页改为兜底）；播放解析保持匿名，后续 QQ 音乐 / 网易云可复用公共平台登录组件。

## ADR-0085 平台登录管理按全部 / 解析 / 音乐分类并迁入平台 Cookie

**背景**：平台登录管理页此前只显示扫码登录账号；平台 Cookie 留在「设置 → 解析」页，与账号凭据分散在两处。同时登录卡里的「汽水音乐」容易和推荐源名称混淆，需要标明车机版 OAuth；已登录卡片的「刷新资料」与「退出登录」在窄宽度下可能换行，需要固定在同一行。

**决定**：

- **分类模型**：`PlatformLoginProvider` 增加 `PlatformLoginCategory`（`parse` / `music`）；汽水 provider 的分类为 `music`，显示名改为「汽水音乐·车机版」。推荐源名称仍保留「汽水音乐」，与登录平台名区分；扫码弹窗、退出确认、在线推荐设置页账号区块和推荐源面板账号行使用车机版名称。
- **顶部 Tab**：`PlatformLoginPage` 顶部复用 `PixelTopTabs` 提供「全部 / 解析 / 音乐」三个 Tab（默认「全部」）；「全部」显示全部登录账号卡与解析平台 Cookie 卡（登录账号在前），「解析」只显示解析类登录账号与平台 Cookie 卡，「音乐」只显示音乐类登录账号卡；切换 Tab 清空页内操作提示；无内容时显示「暂无可登录平台」。
- **平台 Cookie 迁入**：新增 `features/platform_login/platform_cookie_panel.dart`，按抖音 / 快手 / B 站三张卡展示已配置 / 未配置、密文输入、保存 / 清除与用途帮助；从 `MediaSettingsPanel` 移除平台 Cookie 输入区，解析页只保留默认画质、文件名模板与第三方解析兜底。Cookie 继续通过 `MediaSettingsStore.saveCookie` / `removeCookie` 使用原保险库键保存，同步与备份、旧数据均不受影响；安全存储不可用时分别提示平台 Cookie 或第三方兜底不可用。
- **入口传参**：`PlatformLoginPage` 增加必填 `MediaSettingsStore settings`；设置页、在线推荐设置页与推荐源面板打开管理页时都传入同一 store，保证任意入口看到相同的三个 Tab 与 Cookie 数据。
- **卡片按钮**：已登录账号的「刷新资料」与「退出登录」改为 `Row` + 两个等宽 `Expanded` 按钮，固定同一行不换行；忙碌时一起禁用；未登录仍显示「扫码登录」。
- **测试与文档**：新增 / 扩展 `test/widgets/platform_login_test.dart`（Tab 过滤、按钮同一行、Cookie 保存 / 覆盖 / 清除、安全存储不可用提示）、更新 `media_settings_copy_test.dart` / `settings_page_test.dart`；新增平台登录管理「全部 / 解析」两张 golden；`flutter test` 共 761 个全部通过；同步更新推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档；版本升 `1.0.79+80`。

**后果**：设置里的账号与平台凭据集中到「平台登录管理」，按解析 / 音乐分类浏览；平台 Cookie 存储与同步链路不变，汽水音乐登录以「汽水音乐·车机版」与推荐源区分，已登录操作按钮在窄屏也保持一行。

## ADR-0086 汽水推荐曲目显示匿名 KRC 歌词

**背景**：仿汽水播放器此前明确不伪造歌词；实际检查发现播放解析已经使用的公开匿名 `h5/seo_track` 响应顶层就带 `lyric.content`（KRC 逐字格式），无需登录、Cookie、签名或第三方歌词源即可拿到汽水推荐曲目的歌词。用户希望先在仿汽水播放器内显示当前歌词行，点按打开全屏歌词面板。

**决定**：

- **歌词来源与解析**：`soda_lyrics.dart` 从 `seo_track`（兼容 `seo_track.lyric` 与普通 LRC 行）解析 KRC 为行级时间轴（起始 / 时长 / 去掉 `<...>` 逐字标签的正文），没有正文返回 null；不引入第三方歌词源。`SodaMusicFeedSource` 实现可选 `MusicFeedLyricsSource`，并在音源实例内缓存 `seo_track` 结果，让播放解析与 `fetchLyrics` 共享一次匿名请求；`MusicFeedSourceInfo.supportsLyrics` 标记音源是否支持歌词，本地 / 自定义源为 false。
- **控制器状态**：`MusicRecommendationController` 在当前曲目为支持歌词的在线源时自动加载，按 `sourceId:trackId` 在内存会话内缓存 `MusicLyricsState`（idle / loading / ready / empty / error），切歌不重复请求，失败可 `retryLyrics`，切换来源 / 重新生成队列清空缓存；歌词不写磁盘、不导出。
- **仿汽水播放页**：`SodaLyricStrip` 在汽水在线曲目封面下方显示当前歌词行（加载中 / 暂无歌词 / 失败点按重试），随播放位置推进；本地 / 自定义曲目和经典模式不显示歌词区。
- **全屏歌词面板**：`SodaLyricsOverlay` 通过 `MusicPlayerStage` 的 OverlayPortal 全屏展示（覆盖底部 tab 栏），复用仿汽水封面氛围色与 `ThemeTokens`；顶部关闭 + 标题 + 歌名 / 歌手，歌词列表当前行高亮并使用更大文字层级、自动滚动到当前行、点按行跳到行起始时间（试听曲目超过可播放时长的行不跳转）；关闭按钮与系统返回先关闭面板（tab 内使用局部历史记录）。
- **第一版边界**：只做汽水在线曲目的行级滚动高亮；不做逐字卡拉 OK 动画、翻译歌词、歌词导出、本地 `.lrc` 导入、经典播放器歌词和第三方歌词源兜底。
- **测试与文档**：新增 `soda_lyrics_test.dart`（解析）、`music_lyrics_test.dart`（控制器状态 / 缓存 / 重试）、`soda_lyrics_test.dart`（widget：歌词行、面板、跳转、返回、自动滚动、空态 / 错误重试、非汽水源隐藏），扩展 `soda_source_test.dart` 与 golden（`soda_recommend_lyrics.png` / `soda_lyrics_overlay.png`）；`flutter test` 共 777 个全部通过、golden 55 张；同步更新推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档；版本升 `1.0.80+81`。

**后果**：汽水推荐曲目在仿汽水播放页有真实行级歌词与全屏歌词面板，歌词数据复用现有匿名播放解析请求，不增加登录 / 签名 / 第三方依赖；后续可在同一数据模型上扩展逐字高亮与翻译。

## ADR-0087 仿汽水歌词移到歌名上方并改为两行滚动

**背景**：首版仿汽水歌词在歌名上方只显示一行，且歌名上方还保留「汽水音乐 · 推荐 n」队列信息与临时提示行，与官方 App 的布局不一致。用户要求学习官方 App：歌词放在歌名正上方、显示两行并自动滚动；去掉歌名上方的来源 / 推荐序号文字；试听曲目只标记「试听」。

**决定**：

- **布局**：`SodaLyricStrip` 固定占两行高度，移到歌名正上方；当前行用 `heading` + 前景色，下一句用 `body` + 弱化色。`_SodaTrackPage` 移除 `soda-queue-info`（在线推荐序号与本地队列序号），临时提示 / 推荐预取状态移到歌手下方且仅在有内容时占位；队列信息仍可在播放列表与全屏歌词面板查看。
- **两行自动滚动**：`SodaLyricStrip` 改为有状态滚轮，用无界 `AnimationController` 按当前歌词下标驱动两行向上滑动，行样式随位置在两套 token 样式间插值；动画时长 / 曲线取 `ThemeTokens.motion`，`MotionScope` 减少动画或系统关闭动画时直接跳转；大跨度 seek 直接定位。无歌词 / 加载中 / 失败状态沿用占位与重试。
- **试听标记**：`preview == true` 时歌名旁标签只显示「试听」，不再拼接「来源 · 试听」；非试听仍显示来源名。全屏歌词面板不变。
- **测试与文档**：更新 `soda_lyrics_test.dart`（两行展示、样式层级、位于歌名上方、无队列文字、向上滚动过渡）、`soda_recommendation_test.dart`（移除队列文字断言、试听标签仅「试听」）；重出受影响的仿汽水 golden 并人工检查；`flutter test` 共 778 个全部通过、golden 55 张；同步更新推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划 / AGENTS 文档；版本升 `1.0.81+82`。

**后果**：仿汽水播放页更接近官方 App：歌词位于歌名上方、两行自动滚动，歌名上方不再出现来源 / 推荐序号；试听曲目用简洁的「试听」标签提示。全屏歌词面板、歌词请求 / 缓存与边界不变。

## ADR-0088 仿汽水歌词左对齐、独立字号字重与封面虚化磨砂背景

**背景**：首版两行歌词居中、直接套用 `heading` / `body`，当前行与歌名一样粗，下一句 12sp 偏小，背景只有不透明氛围色渐变，缺少官方 App 的封面虚化与磨砂质感。用户要求两行歌词与歌名左对齐、第一行不要和歌名一样粗、第二行不要太小，歌词可使用不遵循五级文字层级的专属样式，并参考封面虚化背景。

**决定**：

- **左对齐**：`SodaLyricStrip` 两行正文、加载中 / 暂无歌词 / 失败占位全部左对齐，和歌名共用 `t.metrics.xl` 左边距。
- **专属歌词 token**：新增 `AppSodaLyricTokens` 挂在 `AppSodaPlayerTokens.lyric`，不再读取 `t.type.heading` / `body`；默认当前行 16sp / w500、下一句 15sp / w400、行高 1.35、字距 0.2，随主题 `fontScale` / `dense` 缩放；颜色从前景 / 次级文字派生（`sodaLyricCurrent` / `sodaLyricNext` / `sodaLyricScrim` 可覆盖），字号 / 行高 / 字距 / 字重 / 模糊半径支持 `metrics` 的 `sodaLyric*` 键覆盖；旧主题缺省回退派生默认值。
- **封面虚化底与磨砂层**：`MusicCoverProfile` 在取色时额外缓存 48px 左右的低清封面 PNG（不落盘）；`_SodaPageBackdrop` 在存在纹理时先铺封面虚化纹理再叠半透明氛围色渐变（`coverBackdropLayerColors`），无纹理保持原不透明三段渐变；`SodaLyricStrip` 背后用局部 `BackdropFilter` + 径向渐隐的 `lyric.scrim`，无硬边框；歌词颜色继续由封面氛围色派生的局部主题提供。
- **保留边界**：自动向上滚动、减少动画直接切换、全屏歌词面板、歌词请求 / 缓存、试听仅标记「试听」与移除队列文字保持不变。
- **测试与文档**：更新 `soda_lyrics_test.dart`（左对齐、专属字号 / 字重、磨砂层、占位左对齐）、`music_theme_test.dart`（歌词 token 覆盖与旧包回退）、`music_cover_tint_test.dart`（封面 PNG 纹理缓存与蒙层颜色）、新增仿汽水歌词封面虚化 golden（`soda_recommend_lyrics_cover.png`，浅色基础主题 + 封面取色）；`flutter test` 共 782 个全部通过、golden 56 张；同步更新架构 / 能力 / 兼容性 / 推荐流 / 测试 / 计划 / 主题文档与 AGENTS；版本升 `1.0.82+83`。

**后果**：仿汽水歌词与歌名左边缘对齐、两行字号接近且当前行不再与歌名同粗；封面虚化背景与局部磨砂层让歌词更接近官方 App 的视觉层次，同时仍完全由 token 驱动、可被主题覆盖。

## ADR-0089 仿汽水恢复纯色氛围渐变背景并隐藏普通在线曲目来源标签

**背景**：ADR-0088 在仿汽水背景中叠加了 48px 低清封面纹理与半透明氛围色渐变，并在歌词区加了局部 `BackdropFilter` 磨砂层；实际效果会让封面图透出来、背景看起来微透明，与官方 App「封面面积平均色压成纯色模糊底」不一致。同时普通汽水推荐曲目歌名右侧仍显示「汽水音乐」来源标签，用户希望正常在线曲目只显示歌名，仅在试听片段旁显示「试听」。

**决定**：

- **背景回退**：移除 `MusicCoverProfile.textureBytes`、PNG 纹理生成、`coverBackdropLayerColors` 与 `_SodaPageBackdrop` 的封面纹理 / 半透明叠层，恢复封面面积平均色派生的不透明三段氛围渐变（按封面明暗方向，无封面回退主题 `soda` 背景）。
- **移除歌词磨砂层**：删除 `SodaLyricStrip` 的局部 `BackdropFilter` 与径向渐隐遮罩，以及 `AppSodaLyricTokens.scrim` / `blurSigma`、`sodaLyricScrim`、`sodaLyricBlur`；歌词直接显示在纯色模糊背景上，保留 ADR-0088 的左对齐、专属字号 / 字重与自动向上滚动。
- **来源标签**：普通在线推荐曲目（汽水 / 自定义在线源）歌名右侧不再显示来源标签；`preview == true` 时只显示「试听」；本地曲目保留原有来源标签（如「抖音」）。
- **测试与文档**：移除封面纹理与蒙层测试及 `soda_recommend_lyrics_cover.png` golden；更新推荐流与歌词测试断言普通在线曲目无 `soda-source-tag`、试听标签仅「试听」；重出受影响的 `soda_recommend_feed.png` / `soda_recommend_lyrics.png`；`flutter test` 共 779 个全部通过、golden 55 张；同步更新主题 / 架构 / 能力 / 兼容性 / 推荐流 / 测试 / 计划文档与 AGENTS；版本升 `1.0.83+84`。

**后果**：仿汽水播放页背景恢复为不透明、与封面氛围色关联的纯色渐变，不再透出封面图或出现半透明磨砂层；普通在线曲目歌名右侧保持干净，只有试听片段显示「试听」。

## ADR-0090 汽水音乐·车机版官方账号库接入音乐首页与播放页收藏 / 歌单同步

**背景**：车机 OAuth 登录此前只用于车机推荐流 `common_params.user_id`。用户希望登录后在音乐首页查看和管理官方账号的「我喜欢的音乐」与歌单，并让仿汽水播放页的收藏、更多面板的「加歌单」真正同步到官方账号；明确要求不改现有「我的 / 收藏」内容，而是在「收藏」右侧新增第三个 tab「汽水音乐·车机版」；未登录时先提示并打开扫码登录，收藏与歌单数据以官方接口为准，不把本地歌单伪装成官方同步。

**决定**：

- **共享凭据与强制换票**：把 `SodaCarCredential` 从登录 provider 抽到 `soda_car_credential.dart`，`PlatformLoginProvider.fetchProfile` 与 `PlatformLoginController.refreshProfile` 增加 `forceRefresh`；账号接口遇到登录失效错误码（`28001003 / 28001007 / 28001008 / 10007 / 28003048`）时强制刷新资料换票并重试一次，仍失败提示重新扫码。
- **官方账号接口**：新增 `capabilities/music_feed/sources/soda/soda_car_account.dart` 的 `SodaCarAccountApi`，复用 ticket-guard 签名头与 `common_params.user_id` 调用 `me/playlist/`（含系统「我喜欢的音乐」`type == 1`）、`me/collection/mixed/`（只读收藏歌单）、`playlist/detail/`（喜欢歌单 `type: 1`）、`media/collect/`、`media/cancel/collect/`、`playlist/append/`、`playlist/delete/` 与 `playlist/create/`；`28035006` 映射 `UNSUPPORTED`。`playlist/create` 按 `{name}` 发送并兼容解析 `playlist` / `playlist_info` / `playlist_id`，字段与权限尚未用真实账号验证，失败时抛错提示，不伪装成功。
- **曲目与收藏状态解析**：`soda_models.dart` 抽出 `parseSodaCarTrack` 兼容推荐流、歌单详情与 App 曲目结构，读取 `media_state.is_collected` 为 `SodaTrack.collected`，经 `MusicFeedItem.collected` → `RemoteMusicInfo.collected` 作为播放页红心初始状态；`soda_car_api.dart` 复用同一解析器。
- **会话内存账号库**：新增 `features/music/session/soda_account_library_controller.dart` 的 `SodaAccountLibraryController`：只在内存缓存歌单、喜欢歌曲与歌单曲目分页，不写 `music-taste.json`；登录后自动加载、退出登录立即清空；收藏采用乐观更新，失败回滚并抛出可读错误；加歌单 / 移出 / 新建歌单直接调用官方接口并更新数量与缓存；`SodaAccountLibraryScope` 在 `main.dart` 的 `MaterialApp.builder` 包裹全应用，`AppShell` 创建并注入。
- **音乐首页第三个 tab**：`pages/music_home_page.dart` 的标签行改为可横向滚动，在「我的 / 收藏」右侧新增「汽水音乐·车机版」tab；不改现有「我的 / 收藏」。未登录显示登录空态与扫码登录按钮；登录后 `widgets/soda_account_tab.dart` 提供「收藏 / 歌单」`PixelSegmented` 二级切换与刷新按钮，右上 `+` 在该 tab 新建官方歌单（其他 tab 仍新建本地歌单）。收藏列出官方「我喜欢的音乐」曲目（播放、下一首播放、取消收藏、加载更多、重试）；歌单列出「我喜欢的音乐」入口、「我创建的歌单」与只读「收藏的歌单」；点击进入 `pages/soda_playlist_page.dart` 查看 / 播放 / 加载更多 / 移除自建歌单歌曲 / 喜欢歌单取消收藏。
- **播放页同步**：`widgets/soda_account_dialogs.dart` 统一未登录提示与扫码登录。仿汽水播放页收藏按钮对汽水远程曲目调用官方收藏 / 取消收藏（未登录先扫码，初始状态取 `collected`，失败回滚并提示），本地曲目仍走本地口味收藏；「更多 → 加歌单」对汽水远程曲目打开官方歌单面板，可选择已有自建歌单或「新建歌单」后加入，本地曲目仍走本地歌单。经典模式与自定义远程曲目行为不变。
- **匿名播放**：`MusicRecommendationController.resolveLibraryPlayback` 用独立音源实例为普通播放器里的汽水账号收藏 / 歌单曲目解析匿名播放地址，`AppShell` 将其设为普通会话的 `refreshRemoteTrack`；不写本地进度 / 最近播放 / 会话快照 / 下载历史。
- **测试与文档**：新增 `test/fixtures/music_feed/soda/car_account_*.json` 固定样本与 `soda_account_api_test`（6）、`soda_account_library_test`（4）、`soda_account_test`（5）；`soda_source_test` 校验推荐流 `collected` 透传；重出受影响的 `music_home.png` / `music_home_light.png` / `music_home_dark.png` 与 `tools.png`（实际渲染底部音乐 tab）golden；`flutter test` 共 794 个全部通过、golden 55 张；同步更新推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划文档与 AGENTS；版本升 `1.0.84+85`。

**后果**：登录车机账号后可在音乐首页第三个 tab 直接查看与管理官方收藏和歌单，播放汽水推荐曲目时的收藏与加歌单同步到官方账号，未登录先引导扫码；本地「我的 / 收藏」与本地口味数据保持独立，退出登录清空官方账号缓存；播放解析仍保持匿名。`playlist/create` 等写接口字段仍需真实登录账号回归验证，若平台不支持会在界面明确提示失败而不伪造成功。

## ADR-0091 修复汽水账号库收藏加载闪烁与收藏不同步

**背景**：车机账号库在真机使用中出现两个问题：在汽水推荐源收藏歌曲后进入音乐首页「汽水音乐·车机版」的收藏页，一直停在「正在加载收藏歌曲…」且页面持续闪烁，看不到刚收藏的歌曲。排查发现多个原因叠加：`SodaAccountTab.build()` 每次重建都注册 post-frame 自动加载，收藏加载失败后 `ensureFavoritesLoaded()` 自动再次 `loadFavorites(refresh: true)`，形成 error → 重建 → 再请求的无限重试循环（`SodaPlaylistPage` 同样存在）；`ensureLoaded()` 在 `loading` 时立即返回、不等待进行中的刷新，导致 `loadFavorites()` 可能提前把收藏标成空；收藏 / 取消收藏 / 歌单写入接口成功时平台可能不返回 `data`，旧 `_post` 将其判为 `BAD_RESPONSE` 导致收藏被回滚；喜欢歌单 `/playlist/detail/` 首屏按参考实现应使用空字符串 `cursor`（普通歌单用 `'0'`），且应始终发送 `owner_id`、兼容 `track_count / track_cnt / media_count`。

**决定**：

- **移除 build 内加载副作用**：`SodaAccountTab` 与 `SodaPlaylistPage` 改为在 `initState` / `didUpdateWidget` / 监听登录变化与二级 tab 切换时调度一次加载，加载失败停留在错误态并提供手动「重试」按钮，不再自动循环重试；`SodaPlaylistPage` 歌单所属账号加载失败也显示错误与重试。
- **控制器并发与错误态**：`ensureLoaded()` 等待进行中的 `_refreshing`，`ensureFavoritesLoaded()` / `ensurePlaylistTracks()` 只在 `idle` 时自动加载，`error` 时等待用户手动刷新；收藏与歌单曲目加载增加 in-flight Future 去重；收藏列表刷新时过滤本会话已取消收藏的曲目。
- **写操作空 data 兼容**：`SodaCarAccountApi._post` 增加 `allowEmptyData`，`media/collect`、`media/cancel/collect`、`playlist/append`、`playlist/delete` 允许平台成功响应不带 `data`；`playlist/create` 仍要求返回歌单信息。
- **喜欢歌单请求修正**：`fetchPlaylistTracks` 喜欢歌单首屏默认 `cursor: ''`、普通歌单默认 `'0'`，始终发送 `owner_id`；歌单曲目数兼容 `track_count / track_cnt / media_count / count_tracks`。
- **新收藏合并展示**：`toggleFavorite` 成功后记录到会话内 `_favoriteAdditions`，`loadFavorites` 成功后把服务端列表与本次会话成功收藏的歌曲合并（已存在则不重复），取消收藏时移除；退出登录仍清空全部账号库缓存。
- **测试与文档**：`soda_account_api_test` 更新喜欢歌单空游标 / `owner_id` 断言并让写操作响应不带 `data`；`soda_account_library_test` 新增写操作无 `data` 成功、未加载收藏列表也能看到新收藏、收藏 / 歌单加载失败不自动重试且显式刷新恢复、并发 `ensureLoaded` 等待刷新 4 个测试；`soda_account_test` 新增失败停留错误态不自动重试与播放页收藏后进入 tab 可见 2 个 widget 测试；`flutter test` 共 800 个全部通过、golden 55 张不变；同步更新推荐流 / 架构 / 能力 / 兼容性 / 测试文档与 AGENTS；版本升 `1.0.85+86`。

**后果**：收藏 / 歌单加载失败会稳定显示错误与重试入口，不再闪烁或无限请求；收藏接口无 `data` 不再误判失败，刚收藏的歌曲进入汽水 tab 即可看到；喜欢歌单首屏请求与真实车机接口一致。`playlist/create` 字段与权限仍需真实账号验证。

## ADR-0092 汽水账号库歌单曲目改用公开 client_token 读取

**背景**：登录汽水音乐·车机版后进入音乐首页「汽水音乐·车机版」收藏页，账号歌单已加载但收藏歌曲显示「登录状态已失效，请重新扫码」。排查发现 `/me/playlist/` 与 `/me/collection/mixed/` 使用账号 ticket-guard 可以正常返回，而 `/playlist/detail/` 在车机开放平台属于公开 `client_token` 读取接口；旧实现用 ticket-guard 的 `access-token: ticket` 请求它，被平台拒绝后映射为 `AUTH_EXPIRED`，控制器又尝试账号换票重试，最终误报登录失效。

**决定**：

- **公开令牌读取路径**：`SodaCarAccountApi` 增加 `_postWithClientToken` 与 `_getClientToken`：先 `GET https://open.qishui.com/api/luna/v1/platform/client/token/get/`（车机公共参数 + `trigger_type=cold_start`）获取并缓存 `client_token`，再以 `access-token: client_token`、车机公共参数与 `common_params.user_id` 请求 `/playlist/detail/`，不携带 ticket-guard 头；`fetchPlaylistTracks` 改走该路径。
- **令牌过期与错误隔离**：公开令牌请求遇到 `28001008`（以及 `28001003 / 28001007 / 10007`、HTTP 401 / 403）时清空缓存并刷新重试一次；重试仍失败映射为 `UPSTREAM`「汽水音乐暂时不可用」，不触发账号重新扫码或退出登录。账号 ticket-guard 接口（`me/playlist`、`me/collection/mixed`、收藏 / 歌单写操作）保持原逻辑，只有这些接口真正的登录失效才强制换票 / 提示重新扫码。
- **测试与文档**：`soda_account_api_test` 更新歌单曲目 / 喜欢歌单测试断言公开 `client_token` 请求头、查询参数、`common_params.user_id` 与实例内缓存，并新增「公开令牌过期 28001008 刷新重试」「重试仍失败映射 UPSTREAM 不误报登录失效」2 个测试；账号库与 widget 测试的假传输补上 `client/token/get/` 响应；`flutter test` 共 802 个全部通过、golden 55 张不变；同步更新推荐流 / 架构 / 能力 / 兼容性 / 测试文档与 AGENTS；版本升 `1.0.86+87`。

**后果**：登录状态下收藏歌曲与歌单曲目通过公开 `client_token` 正常读取，不再误报「登录状态已失效」；公开令牌失效只影响当前读取并自动重试一次，不会清空或要求重新扫码登录账号。

## ADR-0093 汽水账号库系统歌单只读与移除官方新建歌单入口

**背景**：真机反馈「加入歌单和新建歌单不行」。排查发现两个问题：账号库只把 `base_info.type == 1` 的「我喜欢的音乐」标为只读，其余 `isOwned` 歌单都当成可编辑自建歌单，导致系统歌单「抖音收藏的音乐」（非 `type == 0`）被放进加歌单面板并尝试 `/playlist/append/`，被平台拒绝后兜底提示「汽水音乐暂时不可用」；同时车机开放平台没有新建歌单端点，旧实现调用的 `/playlist/create/` 不存在，PC 端创建需要额外应用签名，不在本项目可移植范围。

**决定**：

- **歌单可写判定**：`SodaAccountPlaylist` 保留 `type`，只有 `isOwned && !isLiked && type == 0` 的用户自建歌单可编辑；`type == 1` 为喜欢歌单（走收藏接口），其余 `isOwned` 歌单为只读系统歌单。控制器提供 `editablePlaylists` 与 `systemPlaylists`，`addToPlaylist` / `removeFromPlaylist` 对只读歌单直接抛出 `UNSUPPORTED`，不发写请求。
- **移除新建歌单入口**：删除 `SodaCarAccountApi.createPlaylist` 与控制器 `createPlaylist`，音乐首页汽水 tab 不再显示 `+`，加歌单面板不再出现「新建歌单」；汽水 tab 在无自建歌单时提示在汽水音乐 App 创建后刷新。
- **加歌单面板只列可写目标**：面板列出「我喜欢的音乐」（走已正常工作的收藏接口）与 `type == 0` 的自建歌单，不列出系统歌单与收藏歌单；没有可写目标时提示去汽水音乐 App 创建。
- **系统歌单展示**：音乐首页汽水 tab 增加「系统歌单」分组并标注「只读」；歌单详情页只对可编辑自建歌单显示「从歌单移除」。
- **写操作不自动重放**：`_withAccount` 增加 `retryOnAuthExpired`，收藏 / 加歌单 / 移出歌单等写操作遇到 `AUTH_EXPIRED` 直接提示，不自动换票重放；读取仍保留换票重试。
- **测试与文档**：固定样本新增系统歌单 `pl-system`（`type: 2`）；`soda_account_api_test` 校验系统歌单只读并移除新建歌单用例；`soda_account_library_test` 新增系统歌单只读不发写请求、写操作登录失效不自动换票重放 2 个测试；`soda_account_test` 更新为系统歌单只读分组、汽水 tab 无 `+`、加歌单面板只列可写目标且无「新建歌单」；删除 `car_account_create.json`；`flutter test` 共 804 个全部通过、golden 55 张不变；同步更新推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划文档与 AGENTS；版本升 `1.0.87+88`。

**后果**：加歌单面板不再把只读系统歌单伪装成可写目标，系统歌单与收藏歌单只读；车机版不再提供无法工作的新建歌单入口，需要新歌单时在汽水音乐 App 创建后刷新；「我喜欢的音乐」和自建歌单可正常加入。`/playlist/append/` 对真实自建歌单的可用性仍需用户创建自建歌单后真机回归确认。

## ADR-0094 修正汽水自建歌单类型判定

**背景**：用户在汽水音乐 App 新建歌单后，音乐首页「汽水音乐·车机版」→「歌单」刷新能看到它，但它出现在「系统歌单（只读）」分组，播放页「更多 → 加歌单」里也看不到。排查确认上一版把可写自建歌单类型写成了 `base_info.type == 0`，而官方实际把用户自建歌单标记为 `2 / 3 / 11`：`type == 1` 为「我喜欢的音乐」，`type == 4`（以及部分账号的 `10`）为「抖音收藏的音乐」等系统歌单，未知类型也不应授予编辑权限。

**决定**：

- `SodaAccountPlaylist.isEditable` 改为 `isOwned && !isLiked && const {2, 3, 11}.contains(type)`；`type == 1` 走收藏接口，`4 / 10 / 0 / 缺失 / 未知类型` 均按只读系统歌单展示。
- 固定样本更新：`pl-1` 改为 `type: 2`、`pl-2` 改为 `type: 3`、`pl-system` 改为 `type: 4`、歌单详情样本改为 `type: 2`；`soda_account_api_test` 新增类型判定测试，覆盖 `2 / 3 / 11` 可编辑与 `1 / 4 / 10 / 0 / 缺失` 只读。
- 更新推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划文档与 AGENTS；版本升 `1.0.88+89`。

**后果**：汽水音乐 App 创建的歌单会出现在「我创建的歌单」分组与「更多 → 加歌单」面板，系统歌单与未知类型继续保持只读。若自建歌单加歌仍被平台拒绝，再按实际错误码适配 `/playlist/append/`。

## ADR-0095 修复汽水账号库歌单歌曲数量不正确

**背景**：真机反馈在仿汽水推荐源里一首首把歌曲加入歌单时，「更多 → 加歌单」面板里的歌曲数量从 1 开始往上加，没有包含歌单原有的歌曲；回到音乐首页「汽水音乐·车机版」刷新歌单后，歌单数量又变成 0。排查确认 `/me/playlist/` 列表响应没有提供当前解析能识别的歌曲数字段（或返回 0），旧实现把未知计数直接回退为 0；控制器在 0 的基础上本地 `+1`，刷新重新拉列表后又被重置为 0；同时 `/playlist/detail/` 返回的 `playlist` 元数据被丢弃，曲目全部加载完后也没有用实际曲目数校正。

**决定**：

- `SodaAccountPlaylist.trackCount` 改为可空，`null` 表示未知而非 0 首；`_parsePlaylist` 扩展解析 `track_count / track_cnt / count_tracks / media_count / song_count / song_cnt` 及 `resource_cnt` / `stats_info` / `stats` 等嵌套字段，避免把未知计数当成 0。
- 刷新歌单列表时合并本会话已知 / 已验证的计数，避免刷新后归零；对计数缺失、为 0 且尚未验证的歌单顺序请求 `/playlist/detail/` 首屏补齐，详情元数据优先，其次在无更多页时用实际曲目数，仍无法确定时保持未知，界面不显示误导性的 0 首。
- 加载 / 刷新歌单详情或收藏列表时把详情元数据与实际曲目数回写到歌单列表；加歌 / 移出 / 收藏只在计数已知且确有变化时本地调整，计数未知或为 0 时写成功后向详情校正；重复加入已在列表里的歌曲直接提示已在歌单中且不增加计数；加歌单面板、歌单列表与详情页统一按已知计数展示。
- 固定样本与测试新增嵌套计数、缺计数、列表明确返回 0、详情缺计数按实际曲目数校正、刷新保持、加歌从正确总数递增、重复加歌不增加、widget 列表 / 详情展示与刷新不归零；更新推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划文档与 AGENTS；版本升 `1.0.89+90`。

**后果**：歌单歌曲数量以详情 / 实际曲目为准，加歌面板与歌单列表不再从 1 开始或刷新归零；详情补齐会对计数缺失或为 0 的歌单额外发一次首屏请求，已验证计数在会话内复用，不改变播放解析匿名与写操作失败回滚策略。

## ADR-0096 仿汽水更多面板主题化与统一汽水音乐名称

**背景**：真机反馈仿汽水音乐模式下「更多」面板使用封面取色 / 仿汽水配色，与应用当前主题不一致；点击更多面板顶部圆形操作按钮后更多面板仍停留在背后；推荐源、加入歌单等弹出动作面板也需要与主题一致。同时音乐首页「汽水音乐·车机版」tab、平台登录管理账号卡与相关文案均带「车机版」，但汽水音乐账号数据全平台通用同步，只是登录与账号接口调用走车机开放平台，界面没有必要区分车机版。

**决定**：

- **面板跟随外层主题**：`MusicCoverTheme` 新增 `MusicBaseThemeScope` 保留封面取色前的 App 主题；`MusicPlayerStage` 为底部面板使用外层主题的 `MusicPlayerPalette.fromMusic(base.tokens.music)`，不再使用封面取色 / 仿汽水配色，覆盖更多、播放速度、曲目信息面板及播放列表卡片 / 圆形按钮 / 入口行；弹出动作面板沿用基础主题的 `showPixelActionSheet` 样式。
- **顶部操作按钮自动关闭更多面板**：推荐源 / 加歌单由 `MusicPlayerStage` 先关闭更多面板再用仍挂载的舞台上下文弹出选择 / 歌单面板；播放模式 / 定时关闭 / 下载 / 少推荐执行后关闭更多面板；顶栏按钮回调也在面板打开时先关闭面板再执行动作。
- **统一名称**：`SodaLoginProvider.name` 改为「汽水音乐」，音乐首页第三个 tab、未登录空态与登录按钮、歌单页未登录提示、控制器未登录操作提示、在线推荐设置页账号区块与退出 / 登录提示、推荐源面板账号行等所有用户可见文案统一为「汽水音乐」；代码注释与文档保留「接口来自车机开放平台」的技术说明。
- **测试与文档**：更新面板关闭行为与名称断言；新增外层主题面板 / 弹出动作面板配色测试；重出 `soda_more_sheet` / `soda_speed_sheet` / `soda_recommend_playlist` / `soda_music_tab_more` / `music_home*` / `platform_login_all` 等 golden 并人工检查；同步更新推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划文档与 AGENTS；版本升 `1.0.90+91`。

**后果**：仿汽水音乐播放器的底部面板与弹出动作面板跟随当前主题，封面取色只影响播放器主体；点击更多面板顶部按钮不再残留面板；界面统一显示「汽水音乐」，账号数据仍通过车机开放平台接口读取 / 写入并与全平台账号同步。

## ADR-0097 新增 QQ 音乐推荐源、QQ 登录与账号库

**背景**：推荐流架构已按平台分目录预留 QQ / 网易云扩展点，但 QQ 音乐与汽水公开源存在两点差异：匿名只能读取推荐歌单、新歌、热歌榜与公开歌词，vkey 播放地址接口匿名请求返回 code 1000（必须登录才能取普通音频 / 试听地址）；QQ 账号库的红心写接口需要网页端 zzc 请求签名与 ag-1 请求加密。用户确认按「可选 QQ 登录 + 完整账号库」实现，并允许纯 Dart 请求签名仅用于 QQ 账号写接口。

**决定**：

- **推荐源**：新增 `capabilities/music_feed/sources/qq/`（`qq_source.dart` / `qq_models.dart` / `qq_protocol.dart` / `qq_identity.dart` / `qq_endpoints.dart` / `qq_lyrics.dart`），注册表登记 `qq`（显示「QQ 音乐」，`supportsLyrics: true`，无需配置）。匿名推荐池由公开推荐歌单 + 推荐新歌按 2:1 去重混合、热歌榜兜底，`<support>/qq-anonymous.json` 保存匿名 `guid` 与轮换计数；登录后优先尝试猜你喜欢并回退公开池；播放仅在登录后请求 `music.vkey.GetVkey/UrlGetVkey`（回退 `CgiGetVkey`），按 `M500` / `C400` 尝试普通音频流，返回试听流时标记 `preview`，无地址提示需要会员 / 暂无版权，不调用 VIP 整曲或加密格式接口；歌词走 `PlayLyricInfo/GetPlayLyricInfo`（兼容 Base64 LRC）并回退公开旧 CGI，解析为行级 LRC，复用仿汽水播放页两行歌词与全屏歌词面板。
- **登录**：新增 `capabilities/platform_login/providers/qq/qq_login_provider.dart`，实现 QQ 扫码（`ptqrshow` → `ptqrlogin` → `check_sig` → OAuth code → `QQConnectLogin.LoginServer/QQLogin`）与资料读取；凭据模型 `QqCredential` 只存保险库 `platform_login:qq`，二维码约 2 分钟有效、2 秒只查状态、过期手动刷新；第一版仅 QQ 扫码。设置页「平台登录管理」全部 / 音乐、推荐源面板账号行与在线推荐设置页显示 QQ 音乐账号入口。
- **账号库**：`qq_account.dart` 读取自建歌单、收藏歌单、我喜欢（`CgiGetDiss dirid=201`）、普通歌单曲目与收藏状态；红心 / 取消红心走 `musics.fcg` 的 `PlaylistDetailWrite/AddSonglist|DelSonglist`（`dirId=201`），自建歌单增删走登录态 `musicu.fcg`；`qq_crypto.dart` 用纯 Dart 实现 zzc 签名与 ag-1 AES-128-GCM 请求加密（固定向量验证，不新增依赖），只用于账号写接口、不用于音频解密；`QqAccountLibraryController` 会话内存缓存、不写本地口味文件，支持刷新去重 / 加载更多 / 手动重试 / 收藏乐观回滚 / 歌单数量校正 / 写失败不自动重试；音乐首页新增第四个 tab「QQ 音乐」（收藏 / 歌单二级切换、歌单详情、自建歌单移除、喜欢歌单取消收藏、收藏歌单只读；App 内不新建歌单）；仿汽水播放页收藏与更多面板加歌单对 QQ 曲目同步账号（未登录先扫码）；普通播放器播放 QQ 账号库曲目用当前登录凭据解析且不写本地历史 / 会话快照；播放页进入 QQ 曲目时补查收藏状态。
- **基础设施**：`MusicFeedHttpResponse` 保留原始响应字节与多条 `Set-Cookie`，请求支持关闭自动跳转，供 QQ 二维码 PNG、OAuth 302 与 ag-1 响应解码复用；`MusicRecommendationController` 通过凭据回调让 QQ 音源在登录 / 退出后无需重建即可读取最新凭据。
- **测试与文档**：新增 QQ 源 / 账号 API / 登录 provider / 密码学向量 / 控制器 / widget 测试与 `test/fixtures/music_feed/qq/` 固定样本；新增 `qq_account_tab.png` golden 并更新音乐首页、在线推荐设置页、平台登录管理与工具页 golden；同步推荐流 / 架构 / 能力 / 兼容性 / 测试 / 计划文档与 AGENTS；版本升 `1.0.91+92`。

**后果**：仿汽水推荐源新增「QQ 音乐」且匿名可浏览推荐与歌词，播放需 QQ 登录；QQ 账号收藏 / 歌单与播放页互动在会话内同步，退出登录清空；请求签名边界仅限 QQ 账号写接口，不涉及 VIP 音频解密或绕过付费；真实 QQ 扫码、登录后 vkey 播放与账号写操作仍需真机验证。

## ADR-0098 QQ 音乐匿名播放免费歌曲与公开试听片段

**背景**：ADR-0097 记录 QQ 播放 vkey 匿名请求返回 code 1000，因此将播放限制为登录。后续实测确认当时使用了会被平台拒绝的测试 `guid`（`1234567890`）；使用正常持久化的 10 位匿名 `guid`、`comm.uin=0`、`param.uin=0`、`loginflag=0` 且不带 Cookie 时，公开 vkey 可返回免费歌曲完整 `M500` / `C400` 音频（CDN 实测 206）；会员或无权益歌曲完整音频返回 `result=104003` 且 `purl` 为空，改用公开试听文件 `RS02{media_mid}.mp3`（单个 `media_mid`）可拿到 60 秒试听流并实测 206。

**决定**：

- **匿名播放**：`qq_source.dart` 移除未登录播放拦截：匿名请求使用 `uin=0`、`loginflag=0`、不带 Cookie；登录后附加 Cookie 与 `comm.uin/authst`。完整音频仍按 `M500` / `C400` 尝试，无地址时回退 `RS02{media_mid}.mp3` 并标记 `preview: true`；`size_try == 0` 时跳过试听；仍无地址提示「该歌曲需要会员或暂无版权，暂不支持播放」。只请求普通音频 / 公开试听流，不调用 VIP 整曲、加密格式或签名 / 解密接口。
- **匿名身份与错误**：`qq_identity.dart` 生成 / 读取匿名身份时避开 `1234567890` 等被平台拒绝的测试 `guid`，内存默认值改为可用值；`qq_protocol.dart` 未登录时不把平台鉴权码映射成登录失效，`104003` 映射为无播放权限；`qq_models.dart` 解析 `file.size_try`。
- **界面与文案**：`soda_music_player.dart` 未登录 QQ 曲目不再显示「请先登录 QQ 音乐」，无可用地址显示「重试」；在线推荐设置页文案更新为匿名可播放免费歌曲与试听片段；试听片段沿用现有「试听」标记。
- **测试与文档**：覆盖匿名完整播放 / 匿名试听 / 匿名无可用地址 / 登录后播放与试听回退；同步推荐流、架构、能力、兼容性、测试、计划文档与 AGENTS；版本升 `1.0.92+93`。

**后果**：QQ 音乐推荐流匿名与登录状态都可直接刷歌播放：免费歌曲完整播放，会员 / 无权益歌曲播放 60 秒公开试听并显示「试听」；账号库与账号权益内完整歌曲仍由可选 QQ 扫码登录提供；不新增第三方代理解析或音频解密。

## ADR-0099 QQ 音乐扫码登录改用官方 xui 通道

**背景**：真机反馈 QQ 音乐扫码登录不可用：App 用直连 `https://ssl.ptlogin2.qq.com/ptqrshow` 生成的二维码，手机 QQ 扫码提示「糟糕发送错误了，点击屏幕重新尝试」，截图扫码打开 QQ 下载页。对照测试中 QQ 空间二维码同样失败，但用官方 QQ 登录页（`xui.ptlogin2.qq.com/cgi-bin/xlogin` + `https://xui.ptlogin2.qq.com/ssl/ptqrshow` / `/ssl/ptqrlogin`，带 `xlogin` 会话 Cookie 与 `login_sig`）生成的二维码可以正常确认。

**决定**：

- **官方通道**：`qq_login_provider.dart` 取码前先请求官方 `xlogin` 页面，保存 `pt_login_sig` / `pt_local_token` 等 `.ptlogin2.qq.com` 会话 Cookie；二维码改用 `https://xui.ptlogin2.qq.com/ssl/ptqrshow`，轮询改用 `https://xui.ptlogin2.qq.com/ssl/ptqrlogin`，补齐 `login_sig`、`pt_uistyle=40`、`js_ver=26111016` 等官方参数，并按域名过滤 Cookie。
- **换票校验**：确认后直接使用回调的 `check_sig` 地址（校验 HTTPS、主机与路径），跟随 302 到 `graph.qq.com/oauth2.0/login_jump` 收集 `p_uin` / `p_skey` / `pt_oauth_token`；忽略 `Set-Cookie` 中空值与 `Max-Age=0` 的删除项（`check_sig` 会返回 `Domain=qq.com` 的空 `p_skey` 覆盖项，不能覆盖 `Domain=graph.qq.com` 的有效值）；OAuth authorize 使用随机 `state` 并校验回调 `state`，表单编码保留空值（`switch=`，`Uri(queryParameters:)` 会丢掉等号导致 QQ 跳回登录页），随后沿用 `QQConnectLogin.LoginServer/QQLogin` 换 `musicid` / `musickey`。
- **测试与文档**：`qq_login_provider_test.dart` 覆盖 `xlogin` → `xui /ssl/ptqrshow` / `/ssl/ptqrlogin` → `check_sig` → `login_jump` → `authorize` → `QQLogin` 全链路、空值 / 过期 Cookie 覆盖、`switch=` 表单编码、过期 / 取消与缺少会话参数失败；同步推荐流、架构、能力、兼容性、测试、计划文档与 AGENTS；版本升 `1.0.93+94`。

**后果**：QQ 音乐扫码登录恢复可用；登录协议继续只走 QQ 官方接口，不引入第三方代理、Cookie 或音频解密；真实账号已通过 Dart 版 `QqLoginProvider` 端到端验证取码、扫码确认、`check_sig` / `login_jump`、OAuth code、`QQLogin` 换票与资料读取成功。

## ADR-0100 QQ 音乐收藏写接口改用 `u.y.qq.com` 签名网关

**背景**：真机登录后歌单数据可以同步，但收藏 / 取消收藏均提示「无法建立安全连接，请检查服务地址」。排查确认读取接口走 `u.y.qq.com` / `c.y.qq.com`，而红心写接口走 `u6.y.qq.com/cgi-bin/musics.fcg`；当前网络下 `u6.y.qq.com` 解析到不可用节点，TLS 握手直接失败（Dart `HandshakeException`），同一域名的其他解析结果与 `u.y.qq.com` 均正常。

**决定**：

- **网关**：`qq_endpoints.dart` 的 `qqMusicSignedGateway` 改为 `https://u.y.qq.com/cgi-bin/musics.fcg`；该官方域名同时承载 `musicu.fcg` 与支持签名 / ag-1 的 `musics.fcg`，与账号读取共用域名，避免依赖 `u6` 的解析节点。
- **边界**：签名、ag-1 请求加密、Cookie 与错误处理保持不变；写操作仍不自动重试，避免重复收藏 / 取消。
- **测试与文档**：`qq_account_api_test.dart` 断言红心写请求使用 `u.y.qq.com`；同步推荐流、兼容性与测试文档；版本升 `1.0.94+95`。

**后果**：收藏 / 取消收藏不再经过当前网络不可达的 `u6.y.qq.com`；签名与加密通道不变，待真机复测写操作成功。

## ADR-0101 QQ 音乐登录后猜你喜欢按多批取歌并持续补货

**背景**：真机反馈 QQ 音乐推荐源最多刷 5 首就没有推荐。排查确认登录后走的 `music.radioProxy.MbTrackRadioSvr/get_radio_track` 单次最多返回 5 首且无分页游标（传 `num=20` 仍只返回 5 首），每次调用返回新的一批；原实现只调用一次并把 5 首直接设为完整候选池，`hasMore` 立即为 false，滑到第 5 首后不再补歌。匿名公开池数量足够，所以问题在登录后触发。

**决定**：

- **猜你喜欢多批取歌**：`qq_source.dart` 将猜你喜欢从公开池 `_loadPool` 拆出，按请求数量（首批 9 / 补歌 6）循环调用 `get_radio_track`（`num=5`），按 MID 去重并排除已看过歌曲；未消费完的批次余量留在内存缓冲，后续补歌优先使用。
- **持续补货**：猜你喜欢模式返回 `hasMore: true`，播放器在剩 3 首时继续自动补 6 首；单次页面最多尝试 8 批，避免重复 / 空批次无限请求；首次拿不到足够歌曲或接口失败时回退公开池，后续补歌失败抛错保留当前队列并走重试。
- **测试与文档**：`qq_source_test.dart` 覆盖每批 5 首多批去重凑够 9 首与连续补歌、重复批次有界回退公开池；`music_recommendation_test.dart` 覆盖登录后推荐流首批 9 首、滑过第 5 首后自动补到 15 首；同步推荐流、能力、兼容性、测试文档与 AGENTS；版本升 `1.0.95+96`。

**后果**：QQ 音乐登录后的猜你喜欢不再停在 5 首，按滑动窗口持续取新歌；匿名模式与公开池兜底保持不变，不新增第三方接口或凭据使用。

## ADR-0102 新增网易云音乐匿名推荐源

**背景**：推荐流架构已按平台分目录预留网易云扩展点，用户希望先实现与汽水 / QQ 一致的匿名推荐流。实测网易云公开匿名接口：`/api/v3/discovery/recommend/songs` 返回 32 首每日推荐，`/api/personalized/newsong?limit=100` 返回 100 首新歌，`/api/v6/playlist/detail` 可读取榜单 100 首（普通推荐歌单详情匿名只返回前 10 首，因此不用于主池）；`/api/song/enhance/player/url` 对免费歌曲返回完整 128k MP3，附带静态客户端参数 `os=pc; appver=8.9.70` 时对会员歌曲返回 30 秒试听片段并带 `freeTrialInfo`，付费专辑无地址；`/api/song/lyric` 返回标准 LRC。平台接口不需要登录、签名或解密。

**决定**：

- **音源与推荐池**：新增 `capabilities/music_feed/sources/netease/`（`netease_source.dart` / `netease_endpoints.dart` / `netease_models.dart` / `netease_protocol.dart` / `netease_lyrics.dart` / `netease_identity.dart`），注册表登记 `netease`（显示「网易云音乐」，`supportsLyrics: true`，无需配置）。每日推荐 + 推荐新歌 + 按轮换计数切换的榜单按 2:1:1 去重混合，过滤付费专辑（`fee=4`），保留免费与可试听会员歌曲；`<support>/netease-anonymous.json` 只保存轮换计数，用于切换榜单并按 `rotation × 9` 旋转推荐池起点实现「换一批」；复用 `MusicFeedPool` 分页与过滤。
- **播放与试听**：`resolvePlayback` 请求公开 `song/enhance/player/url`，只附带桌面 UA / Referer 与静态客户端参数 `os=pc; appver=8.9.70`（非账号 Cookie），不发送账号 Cookie、签名或解密参数；免费歌曲返回完整 128k MP3，会员歌曲返回 30 秒试听并标记 `preview: true`，无地址 / `code=-110` 提示需要会员或暂无版权；媒体地址统一 `https` 并校验 `.music.126.net` 白名单，按 `expi` 设置过期时间。
- **歌词**：调用公开 `song/lyric` 读取 `lrc.lyric`，把 QQ 通用 LRC 解析抽到 `shared/music_feed_lrc.dart` 复用，按曲目缓存最近 24 首；无歌词返回 null，错误抛 `MusicFeedException`。
- **界面与边界**：推荐源面板与在线推荐设置页新增「网易云音乐」，设置页显示匿名说明、不显示账号区块；试听标记 / 歌词 / 曲目信息沿用通用播放器逻辑；本期不做网易云登录、账号库、收藏同步，收藏 / 加歌单保持占位提示；不调用 VIP 整曲接口、不移植签名器或音频解密。
- **测试与文档**：新增 `test/fixtures/music_feed/netease/` 与 `netease_source_test.dart` 覆盖混合去重 / 轮换 / 降级 / 免费完整播放 / 会员试听 / 付费无地址 / 非法地址 / 歌词解析缓存；补充推荐流控制器与设置页测试；更新 `music_recommendation_settings.png` golden 并同步推荐流、架构、能力、兼容性、测试、计划文档与 AGENTS；版本升 `1.0.96+97`。

**后果**：推荐源新增「网易云音乐」匿名选项，可连续刷歌、播放免费歌曲、试听会员歌曲并显示 LRC 歌词；不需要登录或额外配置，不涉及账号 Cookie、请求签名或音频解密；平台接口改版或限流时按现有降级 / 重试规则处理。

## ADR-0103 音乐封面改用可覆盖请求头的图片 provider

**背景**：网易云音乐推荐源上线后真机播放页没有封面。实测网易云封面 CDN（`p1/p2.music.126.net`）对 `Dart/3.x (dart:io)` 默认 UA 返回 403，浏览器 UA 返回 200；Flutter 内置 `NetworkImage` 在 IO 平台用 `request.headers.add` 写请求头，而 `user-agent` 是单值 header，直接传 `User-Agent` 会抛 `HttpException: More than one value for header user-agent`，同样只能回退占位图。

**决定**：

- 新增 `capabilities/music_artwork/`（条件导出）：IO 实现 `MusicNetworkImage` 用 `HttpClient` + `headers.set` 覆盖默认 UA 并解码，Web 委托浏览器 `NetworkImage`；`MusicArtwork` 与 `MusicCoverColorCache` 统一通过 `musicArtworkImage(url, headers: ...)` 加载封面。
- `MusicFeedItem` 增加可选 `coverHeaders`，网易云 `toFeedItem()` 附带 `{'User-Agent': neteaseUserAgent}`，推荐流控制器透传到 `MusicTrack.coverHeaders`；播放页、队列、迷你条与封面取色 / 氛围底一并恢复。
- 测试：`test/media/music_artwork_image_test.dart` 用本地 `HttpServer` 模拟拒绝 Dart UA 的 CDN，验证覆盖 UA 可加载、未覆盖时失败；网易云源与推荐流测试断言封面请求头透传。

**后果**：网易云推荐曲目在 Android / iOS 正常显示封面并可提取氛围色；平台差异收敛在 `capabilities/music_artwork/`，后续其他需要自定义请求头的封面可直接复用。

## ADR-0104 网易云音乐扫码登录、账号库与 weapi 边界

**背景**：网易云推荐源上线后，用户要求补齐登录相关能力，对齐 QQ 音乐的扫码登录、账号库与播放页同步。实测匿名接口 `/api/login/qrcode/unikey`（`type=1`）可返回 `unikey`，轮询 `/api/login/qrcode/client/login` 返回 `801` 等待扫码；二维码没有直接 PNG 接口，官方网页使用登录页地址由客户端生成二维码；账号只读接口可用登录 Cookie 普通 GET，写接口（红心 / 歌单增删 / 新建歌单）走网页端 `weapi` 加密。

**决定**：

- **扫码登录**：新增 `capabilities/platform_login/providers/netease/netease_login_provider.dart`；`unikey` + 本地二维码内容 `https://music.163.com/login?codekey=...`，新增纯 Dart `qr` 依赖（无原生代码，体积远小于 2 MB）生成矩阵，并用现有 `archive` zlib 写极简 PNG 编码器，复用现有扫码弹窗；轮询 `800/801/802/803`，成功提取 `MUSIC_U` / `__csrf`（缺失补生成）并读取 `/api/nuser/account/get` 资料；凭据 JSON 只存保险库 `platform_login:netease`，扫码 Cookie 不走 `/login/refresh`，失效重新扫码。
- **账号库与请求加密**：`netease_account.dart` 读取 `/api/user/playlist`（`specialType == 5` 喜欢歌单、`creator.userId` 区分自建 / 收藏）、`/api/v6/playlist/detail` 的完整 `trackIds` + `/api/v3/song/detail` 每批 100 首补详情、`/api/song/like/get` 红心集合；写接口 `/weapi/radio/like`、`/weapi/playlist/manipulate/tracks`（512 重复 id 重试一次，502 视为已存在）、`/weapi/playlist/create` 使用 `netease_crypto.dart` 的 weapi 加密（AES-128-CBC 两次 + RSA，固定向量单测）；**仅用于账号读写请求，不用于音频解密**，边界与 QQ zzc / ag-1 一致。写操作登录失效不自动重放；错误映射 301/302 登录失效、405 频繁、400/401 不可操作、502 已存在。
- **播放策略（用户确认）**：未登录 / 账号无权益继续匿名静态参数 30 秒试听；登录后播放请求携带本人账号 Cookie，账号权益内歌曲走官方普通 `/api/song/enhance/player/url` 完整播放，无权益 / 失效 / 无地址回退一次匿名静态参数请求；不调用特殊 VIP 整曲接口，不移植签名器或音频解密。登录后推荐池每日推荐优先携带账号 Cookie，失败 / 为空回退匿名每日推荐。
- **界面与账号库**：`NeteaseAccountLibraryController` 仅会话内存缓存，退出登录清空，不写 `music-taste.json`；音乐首页新增第五个 tab「网易云音乐」（收藏 / 歌单 / 歌单详情 / 新建歌单），仿汽水播放页收藏与加歌单同步账号（未登录先扫码，加歌单含「我喜欢的音乐」、自建歌单与新建歌单，收藏歌单只读）；普通播放器播放账号库曲目通过 `neteaseCredentialProvider` 解析；平台登录管理、推荐源面板与在线推荐设置页自动 / 增量接入网易云账号入口。
- **测试与文档**：新增 `netease_crypto_test.dart`、`netease_login_provider_test.dart`、`netease_account_api_test.dart`、`netease_account_library_test.dart`、`widgets/netease_account_test.dart`、账号 fixtures 与 `netease_account_tab.png` golden；补充源测试的登录播放 / 每日推荐回退；更新推荐流、能力、兼容性、测试、架构、计划文档与 AGENTS；版本升 `1.0.98+99`。

**后果**：网易云音乐支持扫码登录、账号收藏与歌单读写、播放页同步与登录后账号权益内完整播放；账号凭据只进保险库，账号库不落盘；weapi 仅用于账号请求，不引入音频解密或 VIP 绕过；真实账号的扫码确认、写接口与账号权益播放仍需真机联调确认。

## ADR-0105 网易云扫码登录切换新版 eapi 协议与粘贴 Cookie 兜底

**背景**：ADR-0104 使用 `music.163.com/api/login/qrcode/*` + `type=1` 的旧网页扫码协议。真机扫码并确认后，轮询返回网易风控码 `8821` 与「请切换其他登录方式或升级新版本再试」（部分网络为 `-462`），登录 Cookie 未下发；手机端授权成功但客户端被拒绝。网易云 PC 客户端已改为 `interfacepc.music.163.com` 的 eapi 加密扫码（`type=5`）并使用带 `chainId` 的 `st.music.163.com/st/platform/scanlogin` 二维码内容；同时网易风控为 IP / 账号级别，新版协议仍可能被拦截，而项目硬约束禁止 WebView，无法内嵌网页登录。

**决定**：

- **扫码协议**：`netease_login_provider.dart` 改用 `interfacepc.music.163.com/eapi/login/qrcode/unikey` 与 `.../client/login`，请求通过 `netease_crypto.dart` 新增的 eapi 加密（AES-128-ECB + MD5 digest，密钥 `e82ckenh8dichen8`，`e_r=false` 取明文 JSON）发送，参数 `type=5`，带 PC 客户端静态参数与每次 provider 实例内存随机生成的 52 位 `deviceId`（不落盘）；二维码内容改为 `https://st.music.163.com/st/platform/scanlogin?codekey=...&chainId=v1_<deviceId>_pc_login_<ts>&hdw_device=pc&hdw_appid=pc&hitExp=1`；保留 800/801/802/803 与 `cookie` / `Set-Cookie` 解析。eapi 仅用于登录请求，不用于音频解密或 VIP 绕过。
- **风控提示**：`8821` / `-462` / `8810` / `-460` 统一映射为「网易云音乐暂时拦截了本次登录，请稍后重试或切换网络，也可使用粘贴 Cookie 登录」并清理二维码会话、停止轮询，不直接透传网易的「升级新版本」文案。
- **粘贴 Cookie 兜底**：新增可选 `PlatformManualLoginProvider` 能力接口；`NeteaseLoginProvider` 实现 `loginWithManualCredential`，接受浏览器登录 `music.163.com` 后的 `MUSIC_U` 值或完整 Cookie 字符串（提取 `MUSIC_U` / `__csrf`，缺失 `__csrf` 补生成），经 `/api/nuser/account/get` 校验并读取资料后写入同一保险库 `platform_login:netease`；无效 / 过期提示「Cookie 无效或已过期，请重新获取」。通用扫码弹窗对实现该能力的 provider 显示「粘贴 Cookie 登录」按钮与密文输入弹窗，覆盖平台登录管理、推荐源面板、在线推荐设置与账号 tab 等所有登录入口。
- **测试与文档**：`netease_crypto_test.dart` 增加 eapi 固定向量；`netease_login_provider_test.dart` 更新为新版 eapi 请求与 `scanlogin` / `chainId` 断言，新增风控码与手动 Cookie 登录测试；`widgets/platform_login_test.dart` 增加扫码弹窗粘贴 Cookie 失败重试与成功登录测试；更新推荐流、能力、兼容性、测试、架构、计划文档与 AGENTS；版本升 `1.0.99+100`。

**后果**：扫码登录走新版 PC 客户端协议，降低旧接口被风控直接拦截的概率；即使网易继续按网络 / 账号风控，也能通过粘贴 Cookie 完成登录并继续使用账号库与账号权益内播放。手动凭据仅存保险库、不打印不回显；仍需真机验证新版扫码确认、真实账号写接口与账号权益播放。

## ADR-0106 网易云账号写接口对齐现代网页目标与 Web 身份

**背景**：用户登录后反馈推荐流播放页点收藏失败，界面显示「检测到你的网络环境存在风险，请稍后再试」。该文案来自网易业务码 `-460`（风控），并非登录失效或本地解析错误。排查 `netease_account.dart` 发现两处与当前网易网页不一致：收藏仍调用旧路径 `/weapi/radio/like`（当前官方网页为 `/weapi/song/like`，已有第三方项目同样在旧路径触发 `-460` 后通过迁移恢复）；写请求 Cookie 只有 `MUSIC_U` 与 `__csrf`，缺少现代网页身份字段 `os=web` / `_ntes_nuid` / `_ntes_nnid` / `WEVNSM` / `WNMCID` / `deviceId` / `NMTID` / `__remember_me`，UA 与 payload（缺少 `e_r=false`）也不一致。歌单加 / 删仍使用旧路径 `/weapi/playlist/manipulate/tracks`（当前网页为 `/weapi/v1/playlist/manipulate/tracks`）。

**决定**：

- **红心接口**：`NeteaseAccountApi.setLiked` 改为 `/weapi/song/like`，参数 `alg=itembased`、`trackId`、`userid`（账号 uid）、`like`（布尔）、`time=3`。
- **Web 身份**：`_postWeapi` 统一使用现代浏览器 UA（`neteaseWebUserAgent`）与 `os=web` Cookie，按现代网页补齐 `__remember_me` / `_ntes_nuid` / `_ntes_nnid` / `WEVNSM` / `WNMCID` / `deviceId` / `ntes_kaola_ad` / `NMTID`，payload 增加 `csrf_token` 与 `e_r=false`；登录 provider 将 52 位 `deviceId` 写入 `NeteaseCredential`，旧凭据缺失时由 `MUSIC_U` 的 SHA-256 稳定派生 52 位十六进制标识，无需重新登录。
- **歌单写接口**：加 / 删歌曲（含 512 重复 id 重试）改用 `/weapi/v1/playlist/manipulate/tracks`；新建歌单保持 `/weapi/playlist/create`。
- **错误处理**：业务码 `-460` / `-462` 映射为 `RISK_CONTROL` 与「网易云音乐暂时拦截了本次操作，请稍后再试或切换网络」；写操作不自动重试，避免加重风控。
- **测试与文档**：`netease_account_api_test.dart` 校验新路径、payload 字段（固定 secretKey 加密向量）、`os=web` Cookie、`-460` 不自动重试与 deviceId 迁移；同步账号库 / widget fake transport 路径；更新推荐流、能力、兼容性、测试、架构、计划文档与 AGENTS；版本升 `1.0.100+101`。

**后果**：账号写请求对齐当前网页目标与身份，降低旧接口 / 身份不一致触发 `-460` 的概率；歌单加删也同步现代路径。`-460` 仍属网易按 IP / 账号行为的实时风控，协议对齐后若偶发被拦仍需切换网络或稍后重试，不做绕过或自动重放。

## ADR-0107 最近播放与在线缓存（SQLite、后台缓存、设置与离线播放）

**背景**：用户希望在线播放过的歌曲能够离线回听，并在音乐首页「最近播放」下方新增「在线缓存」入口；设置页新增「音乐」配置，可调整最近播放记录上限（默认 500）、在线缓存保存上限（默认 100）与缓存目录（默认 `Download/chengyu/Cache`，支持手动填写 Download 下相对路径自动创建或文件夹选择）。现有最近播放只记录本地 / 已下载曲目、上限写死 100 并存在 `music-recent.json`，在线歌曲只由 `just_audio` 直接流式播放，不落盘。

**决定**：

- **存储**：最近播放与在线缓存使用独立 SQLite `<support>/music.db`（`MusicDatabase`：`music_recent` / `online_cache` / `music_meta`），不复用解析 / 下载历史的 `chengyu.db`，避免共用 `PRAGMA user_version`；首次建库把旧 `music-recent.json` 一次性导入最近播放表，旧文件保留但不再写入。设置存 `media-settings.json`：`recentLimit`（默认 500）、`onlineCacheLimit`（默认 100）、`cacheFolder`（默认 `chengyu/Cache`），只接受 0–9999 整数，0 表示关闭对应功能；调小最近播放上限立即截断最旧记录。
- **最近播放**：`MusicRecentController` 记录所有成功开始播放的曲目（本地 / 已下载 / 在线推荐流 / 账号库在线曲目），按 `progressKey` 去重前置，上限读取设置；在线曲目只保存来源 / 曲目 id / 专辑 / 试听 / 收藏状态，不保存播放直链、过期时间与请求头 / 凭据；未缓存在线记录点开时按来源重新解析在线播放，离线时提示「当前离线，该歌曲尚未缓存」。退出登录不清空最近播放与在线缓存；最近播放与在线缓存的上限 / 清空互不影响。
- **在线缓存能力与流程**：新增 `capabilities/music_cache/`（`MusicCacheStorage`，Android IO 实现 / Web stub），在公共 Download 相对目录创建 / 探测目录、流式下载音频、写 / 移 / 删音频 / 封面 / 歌词文件；Android 10 首次写入申请公共存储权限，权限拒绝 / 目录不可写时不缓存并提示，不静默回退私有目录；Android 11+ 直写 Download；第一版仅 Android 启用，Web 隐藏音乐模块，iOS 留接口后续接。`MusicOnlineCacheController` 只缓存在线曲目（覆盖汽水 / QQ / 网易云 / 自定义源及公开试听并保留「试听」标记），在线曲目成功开始播放后边播边后台下载完整音频，同一时间只缓存当前播放的一首；切歌 / 关闭播放取消未完成下载，完整下载后才入索引。已缓存曲目再次播放直接读本地文件、不解析远程地址；文件缺失 / 损坏时自动清理索引并回退在线。音频、封面、歌词同放缓存目录并共用基础名（`作者 - 标题.<ext>` / `.cover.<ext>` / `.lrc`，重名 / 过长统一追加短 id）；音频完整后先入索引，再主动请求封面与歌词（支持歌词的音源），封面 / 歌词失败不影响音频；下载时使用的请求头 / 凭据不写数据库；只删除数据库记录过的文件，不清空目录中的其他文件。
- **淘汰、目录与提示**：超过上限或调小上限时按最近播放时间 LRU 淘汰最久未播放条目并删除对应文件与数据库记录；在线缓存页按最近播放优先、其次缓存时间倒序，播放后置顶。缓存目录独立于下载目录；手动填写 Download 下相对路径（不存在自动创建）或文件夹选择器（仅 Download 内），拒绝空值 / 绝对路径 / `..` / 非法字符；修改目录时移动现有缓存文件失败回滚，正在播放缓存歌曲时拒绝修改并提示先停止播放；外部删除文件在打开缓存页 / 播放时自动清理索引。网络失败 / 磁盘满 / 写入失败不打断播放、不自动重试，仅轻提示一次；缓存成功静默。
- **界面**：音乐首页「最近播放」下方新增「在线缓存」行（显示缓存首数与占用大小），进入 `OnlineCachePage` 查看 / 离线播放 / 单首删除 / 清空全部；设置页新增「音乐」入口进入 `MusicSettingsPage`（两个数值输入框 + 缓存目录 + 恢复默认）；缓存封面通过 `cachefile:` 前缀交给 `MusicArtwork` / `MusicCoverColorCache` 使用本地文件 provider 渲染，缓存歌词由 `MusicRecommendationController` 优先读取。
- **测试与文档**：新增 `test/media/music_database_test.dart`、`test/media/music_online_cache_test.dart`、`test/widgets/music_cache_ui_test.dart` 与 `test/support/fake_music_cache.dart`，更新最近播放 / 媒体设置 / 设置页 / 音乐首页 / 推荐测试，重出音乐首页（像素深 / 浅色 / 夜间）与工具页 golden（共 57 张）；`flutter test` 共 876 个测试全部通过；同步推荐流、架构、能力、兼容性、测试、计划文档与 AGENTS；版本升 `1.0.101+102`。

**后果**：在线播放过的歌曲可在后台缓存为本地文件并离线播放，最近播放与在线缓存上限 / 目录可配置；音频 / 封面 / 歌词都落在用户选择的缓存目录，数据库只保存索引与不含凭据的元数据；不引入新的第三方依赖，不绕过登录 / 付费 / DRM，缓存内容仍仅来自平台已允许播放的在线流与试听片段。

## ADR-0108 仿汽水全屏播放页接入歌词控制器与普通会话歌词读取

**背景**：在线缓存已保存 `.lrc` 且 `MusicRecommendationController.lyricsFor` 支持读取缓存歌词，但从在线缓存列表点歌在仿汽水模式下没有歌词。排查发现 `playMusicQueue` → `openMusicPlayer` → `MusicPlayerPage` → `MusicPlayerStage` 未传递 `MusicRecommendationController`，仿汽水页 `lyricsCapable = rec?.supportsLyricsFor(item) ?? false` 恒为 false；同时控制器只监听推荐流会话 `_feedSession`，普通会话 `_musicSession` 播放在线缓存 / 账号库曲目不会触发歌词读取，且 `_maybeLoadLyrics` 依赖 `_activeSource` 与曲目 `sourceId` 一致，否则直接返回。

**决定**：

- 新增 `MusicRecommendationScope`（`ValueNotifier<MusicRecommendationController?>` 的 `InheritedNotifier`），由 `ChengyuApp` 在 `MaterialApp.builder` 层提供给 Navigator 之上的所有路由；`AppShell` 创建控制器后写入注册槽、销毁时清空。`openMusicPlayer` / `openMusicPlayerFromNavigator` / `playMusicQueue` / `MusicPlayerPage` / `MusicOverlayHost` 支持显式 `recommendations` 参数并默认从 scope 解析，`MusicPlayerStage` 拿到控制器后恢复歌词区、全屏歌词面板与重试入口。经典模式保持不显示歌词。
- `MusicRecommendationController` 增加可选 `normalSession`，监听普通会话曲目变化；`_maybeLoadLyrics(track)` 支持指定曲目，`retryLyrics` 重试对应曲目。歌词状态优先返回 `onlineCache.cachedLyricsFor`（离线优先），监听 `onlineCache` 变化在缓存写入歌词后刷新；歌词抓取按 `sourceId` 使用推荐流当前音源或独立的 `_lyricsSources` 缓存，不覆盖 / 不依赖 `_activeSource`，`fetchLyricsFor` 复用同一音源缓存；`dispose` 关闭独立歌词音源。
- **测试与文档**：`test/widgets/music_cache_ui_test.dart` 新增仿汽水模式从在线缓存页点歌进入全屏播放页显示缓存歌词 / 离线打开歌词面板测试；`test/media/music_lyrics_test.dart` 新增普通会话按音源独立读取歌词测试；更新测试、架构、能力、计划文档与 AGENTS；版本升 `1.0.102+103`。

**后果**：从在线缓存、最近播放、歌单、账号库与迷你播放条进入全屏仿汽水播放页都能显示歌词；已缓存歌词离线可用，普通会话在线曲目可按音源加载歌词；不引入新依赖，不影响经典模式与推荐流队列逻辑。

## ADR-0109 在线缓存封面大图下载、缺失封面补抓与公开请求头回退

**背景**：用户缓存的 5 首网易云推荐歌曲中有一首在线缓存列表里没有封面，但在线播放时封面正常。排查发现 `MusicOnlineCacheController._cacheCover` 使用 `MusicFeedTransport` 下载封面，而 `IoMusicFeedTransport` 对所有响应统一限制 2 MB（原本给 JSON 接口使用），大封面会抛 `BAD_RESPONSE` 并被 `_cacheCover` 吞掉；封面下载失败 / 被切歌取消后，已有条目 `coverFile` 为空且不会重试；同时存库会剥离 `coverHeaders`，网易云封面 CDN 需要浏览器 UA，缺封面文件时回退远程地址也加载失败；另外网易云封面解析对空字符串 `picUrl` 不会继续回退 `blurPicUrl`。

**决定**：

- **响应体上限按请求配置**：`MusicFeedHttpRequest` 增加可选 `maxBodyBytes`，`IoMusicFeedTransport` 默认仍为 2 MB，`_cacheCover` 使用 10 MB 上限下载封面原图。
- **公开封面请求头不落库**：`MusicFeedSourceInfo` 增加公开静态 `coverHeaders`（网易云为浏览器 UA），`_cacheCover` 与 `decorateTrack` 在曲目没有 `coverHeaders` 时按 `sourceId` 回退使用；数据库继续不保存请求头 / 凭据。
- **缺失封面自动补抓**：`MusicOnlineCacheController.refreshMissingCovers` 在启动 `pruneMissing` / 打开在线缓存页 / 播放缺封面缓存曲目时后台运行，按原封面地址补抓并写入 `$基础名.cover.<ext>`，更新数据库 `cover_file` 与内存索引并通知界面；失败静默、下次打开重试，跳过正在缓存中的条目并处理补抓期间条目被删除 / 淘汰的情况。
- **网易云封面字段解析**：按 `al.picUrl` → `al.blurPicUrl` → 顶层 `picUrl` → 顶层 `blurPicUrl` 顺序选择第一个非空且合法的 HTTPS 地址。
- **测试与文档**：`test/media/music_feed/music_feed_http_test.dart` 校验默认 2 MB 限制与 `maxBodyBytes` 放宽；`music_online_cache_test.dart` 校验缺失封面补抓、数据库更新、公开 UA 回退与封面请求上限；`netease_source_test.dart` 校验空 `picUrl` 回退 `blurPicUrl` / 顶层字段；更新测试、架构、能力、计划文档与 AGENTS；版本升 `1.0.103+104`。

**后果**：大封面可正常缓存，已有缺封面条目升级后自动补齐，缺封面时远程回退也能带公开 UA 正常显示；不引入新依赖，数据库仍不保存任何请求头或凭据。

## ADR-0110 在线缓存列表点歌空播放器竞态与失效缓存封面回退

**背景**：用户反馈仿汽水音乐 tab 推荐流播放时，从在线缓存列表点歌，部分歌曲第一次打开显示「还没有可播放的歌曲」，第二次打开没有封面。排查发现两个问题：`AppShell._onFeedSessionChanged` 在推荐流播放中每次通知都检查 `_musicSession.hasTrack` 并关闭普通会话，而普通会话 `playQueue` 先写入队列再异步打开本地音频，此时 `hasTrack=true` 但 `playing=false`；推荐流在加载期间的位置 / 状态通知会误把普通会话清空，随后全屏播放器拿到空队列显示空态。另一个问题是缓存列表曲目会带 `cachefile:` 本地封面路径，缓存封面文件缺失或缓存音频打开失败删除条目后，会话队列仍保留失效 `cachefile:` 路径，`decorateTrack` 未回退数据库保存的远程封面，播放页只能显示占位图。

**决定**：

- **会话切换竞态**：`AppShell` 记录 `_feedWasPlaying`，`_onFeedSessionChanged` 只在推荐流从暂停变为播放时关闭普通会话；`_onMusicSessionChanged` 在普通会话一建立队列（`hasTrack`）且推荐流仍在播放时立即暂停推荐流，不等 `playing=true`；`playMusicQueue` 在仿汽水模式打开全屏播放器前检查 `session.hasTrack`，避免打开空播放器。
- **失效缓存封面回退**：`MusicOnlineCacheController.decorateTrack` 在条目缺失、`coverFile` 为空或曲目仍带 `cachefile:` 时回退 `entry.track.cover` 的远程封面并补公开静态请求头；`cachedAudioPathFor` 同时校验封面文件存在且非空，失效时清空索引 `cover_file` 并触发补抓；`MusicPlaybackSession._openTrackAudio` 在缓存音频打开失败 / 条目缺失回退在线解析前，保存并恢复数据库曲目的远程封面，清除失效 `cachefile:`。
- **推荐流切歌缓存**：确认推荐流 `_feedSession` 与普通会话共享 `onlineCache`，`skipNext` / `skipPrevious` / `jumpTo` 最终经 `_openTrackAudio` 先查 `cachedAudioPathFor`；新增测试锁定该行为，不请求远程音频。
- **测试与文档**：`test/media/music_online_cache_test.dart` 新增封面缺失 / 缓存音频打开失败回退远程封面测试与推荐流上下滑切歌命中缓存测试；`test/widgets/music_integration_test.dart` 新增推荐流播放中普通会话加载不被清空测试；更新测试、架构、能力、计划文档与 AGENTS；版本升 `1.0.104+105`。

**后果**：从在线缓存列表点歌不会再出现偶发空播放器；缓存封面缺失或音频打开失败回退在线时仍能显示远程封面；推荐流上下滑切歌稳定优先使用缓存本地文件。

## ADR-0111 推荐源面板拆成「推荐源 / 登录可选」两个 tab

**背景**：仿汽水「更多」面板与播放页顶部的「推荐源」选择面板把 5 个来源和 3 个账号入口平铺在同一个动作表里，账号行跟在对应来源下方，信息混杂、扫码入口不突出；来源多时列表也偏长。

**决定**：

- **通用分组动作表**：`lib/ui/components/pixel_dialog.dart` 新增 `PixelSheetTab<T>` 与 `showPixelTabbedActionSheet`，复用同一个 `_PixelSheetRoute`、开合动画与标题样式；`PixelSheetAction` 增加可选 `trailing`（右侧状态文字，`t.type.caption` + `t.colors.label`）。tab 切换用 `PixelSegmented`，不新增硬编码颜色 / 字号，符合主题化规则；`showPixelActionSheet` 行为与签名不变。
- **面板结构**：`pickMusicFeedSource` 组装两组动作：`推荐源` tab 只列本地 / 汽水音乐 / QQ 音乐 / 网易云音乐 / 自定义授权音源（当前项标「（当前）」）；`登录可选` tab 列三个平台账号行，行名为平台名、右侧显示「未登录」或已登录昵称。默认停在「推荐源」，不记忆上次 tab；切换 tab 不关闭面板，点击动作行直接返回并关闭。账号行点击后在面板关闭后再打开扫码弹窗（未登录）或平台登录管理页（已登录），保持原有流程。
- **边界**：没有平台登录控制器或没有可用账号行时不显示「登录可选」tab；不改变推荐源切换、持久化与重复选择当前在线源换一批的行为；不改「更多」面板 5 个圆形按钮与顶部「推荐源」文字按钮的入口。

**后果**：来源与账号入口分开展示，面板更短更清晰；分组动作表可在其它需要「分类动作」的面板复用；无新增依赖，主题仍完全由 `ThemeTokens` 控制。

## ADR-0112 分组动作表固定高度与更多面板圆形入口调整

**背景**：推荐源面板拆成两个 tab 后，切到行数较少的「登录可选」时面板会变矮，弹窗高度跳变；仿汽水「更多」面板里「播放速度」「曲目信息」仍是底部链接行，与顶部圆形操作行的入口风格不一致。

**决定**：

- **固定高度**：`_PixelSheetBody` 在多 tab 时把动作区从 `Column` 换成 `IndexedStack`，所有 tab 都参与布局但只绘制当前 tab，面板按最高一组定高，切换 tab 高度不变；外层 `ConstrainedBox` 限高为屏高 80%，每个 tab 内部可滚动，避免大字号溢出。`IndexedStack` 本身排除非选中项的命中测试、焦点与读屏语义。单 tab / 无 tab 的 `showPixelActionSheet` 仍按内容自适应。
- **更多面板圆形入口**：圆形操作行顺序改为推荐源 / 加歌单 / 播放速度 / 曲目信息 / 播放模式 / 定时关闭 / 下载 / 少推荐（横向可滑动），倍速按钮文字直接显示当前倍速；底部删除播放速度 / 曲目信息链接行，只保留「关闭播放」，`_SodaLinkRow` 一并移除。播放速度 / 曲目信息沿用原有 key `soda-more-speed` / `soda-more-info`，点击在同一面板宿主内切到独立弹窗；推荐源 / 加歌单 / 播放模式 / 少推荐仍在关闭更多面板后执行。经典模式的更多面板不变。
- **测试**：`design_system_test` 增加切换 tab 后高度一致的断言，隐藏 tab 的断言改用 `.hitTestable()`；`soda_music_player_test` 断言圆形行包含两个新按钮、倍速按钮显示当前值、底部不再有播放速度 / 曲目信息链接行；重出 `soda_more_sheet`、`soda_music_tab_more` 与两张推荐源面板 golden。

**后果**：推荐源面板切 tab 不再跳高度；更多面板入口风格统一，倍速与曲目信息在首屏可见（占位按钮排到后面需要横滑）；无新增依赖与主题 token。

## ADR-0113 音乐首页推荐歌单：三平台公开匿名推荐 + 只读歌单详情

**背景**：音乐首页「推荐歌单」磁贴一直是占位。汽水 / QQ / 网易云三个在线音源已经接入推荐流与账号库，但都只把歌单当作推荐池原料，没有面向用户的「发现推荐歌单 → 打开歌单 → 播放整张歌单」路径。

**决定**：

- **能力层**：新增 `capabilities/music_feed/music_feed_playlists.dart`，定义可选接口 `MusicFeedPlaylistSource`（`fetchPlaylists` / `fetchPlaylistTracks`）与 `MusicFeedPlaylist` / `MusicFeedPlaylistPage` / `MusicFeedPlaylistTrackPage`。汽水 / QQ / 网易云三个源各自实现，不改现有 `MusicFeedSource` 签名；本地与自定义源不实现，界面按不可用处理。
- **数据来源（只读公开匿名）**：汽水用 PC `discover/mix` 的 `discover_playlist_mix` 块（8 张 / 次，`has_more`，失败回退 App 发现页歌单），歌曲走 App `playlist/detail` 游标翻页；QQ 用 `PlaylistSquare/GetRecommendFeed`（只有 id + 标题）加 `uniform_get_Dissinfo` 的 `dirinfo` / `songlist`（`song_begin` / `song_num`）；网易云用 `/api/personalized/playlist?limit=&offset=` 与 `/api/v6/playlist/detail` 的 `trackIds` + `/api/v3/song/detail`（每批 100 首，客户端按 100 首切片，因为接口忽略 `offset`）。
- **控制器与状态**：`MusicRecommendationController` 为推荐歌单分配独立音源实例（与推荐流、账号库播放解析分开），提供 `fetchRecommendedPlaylists` / `fetchPlaylistTracks`；`session/music_playlists_controller.dart` 管理三个 tab 的加载 / 换一批整批替换 / 重复批次检测 / 会话内缓存 / QQ 封面并发 2 张后台补抓，并把上次 tab 写入 `<support>/music-playlists-tab.json`（失败静默）。
- **播放**：歌单曲目转成带空 `streamUrl` 的在线 `MusicTrack`，播放时沿用普通播放器的 `refreshRemoteTrack`（`resolveLibraryPlayback`）匿名解析与过期刷新；试听标记、最近播放、在线缓存沿用现有在线曲目规则，不新增例外、不写本地进度 / 会话快照。
- **界面**：`pages/recommended_playlists_page.dart`（`PixelSegmented` 三平台 tab、2 列封面网格、换一批、错误重试、会话内缓存、tab 记忆）与 `recommended_playlist_page.dart`（头部信息 + 播放全部 + 曲目「下一首播放」+ 加载更多），只组合设计系统组件、全走 tokens；首页「推荐歌单」磁贴接线，「榜单」磁贴保持占位。
- **边界**：不读账号私有歌单、不做收藏 / 关注 / 下载歌单、不跨源回退、不伪造数量；汽水歌单数量由平台决定，可能只有个位数，换一批可能提示「暂时没有更多歌单」。

**后果**：音乐首页多了一条公开歌单发现路径，歌单曲目仍复用既有在线播放 / 缓存链路；代价是 QQ 卡片需要额外的详情请求补封面，失败时卡片仅保留标题与占位封面，不影响打开歌单。无新增依赖与主题 token。

## ADR-0114 推荐歌单封面修复：道次请求头与 QQ 封面来源

**背景**：真机实测推荐歌单里网易云歌单卡片无封面但歌曲有封面，QQ 歌单部分无封面且歌曲全部无封面，汽水正常。

**原因**：

- 网易云歌单卡片走 `PixelThumb` → `PixelImage` → `Image.network(headers: ...)`，Flutter 内置 `NetworkImage` 用 `HttpHeaders.add` 写 `User-Agent`，与 Dart 默认 UA 冲突后被网易云 CDN 403（不带 UA 同样 403）；曲目走 `MusicArtwork` 的 `MusicNetworkImage`（`headers.set`）所以正常。
- QQ 歌单广场列表的 `basic.cover` 是对象（`medium_url` 等，且是 `http://`），旧实现按字符串读导致初始封面恒为空；后台补封面又用递增游标去索引不断缩短的待补列表，隔批漏项并提前结束。
- QQ 曲目封面 `album.mid` 数据齐全，但旧地址走 `y.gtimg.cn` 且不带 UA / Referer，在手机网络上该 CDN 边缘节点可达性不稳定。

**决定**：

- `PixelImage` 改走 `musicArtworkImage`（IO 用 `headers.set` 覆盖请求头、Web 仍委托浏览器 `NetworkImage`），`cacheWidth` 通过 `ResizeImage.resizeIfNeeded` 包装；网易云歌单封面恢复，所有 `PixelThumb` 带请求头的场景一并修复。
- QQ 列表直接解析 `basic.cover`（优先 `medium_url` / `big_url`，统一 `http://` → `https://`）、`song_cnt`、`creator.nick`；`dirinfo.picurl` 同样升级 HTTPS；补封面改为固定待补 id 列表按并发 2 分批，只作缺封面兜底，列表首屏不再依赖 20 次详情请求。
- QQ 专辑封面地址改用 `https://y.qq.com/music/photo_new/T002R300x300M000{album.mid}.jpg`，QQ 封面统一带浏览器 `User-Agent` + `Referer: https://y.qq.com/`；`music_cover_fallback.dart` 提供 `/music/photo_new/` 路径的 `y.qq.com` ↔ `y.gtimg.cn` 双域名自动回退，由 `MusicNetworkImage` 在请求失败时重试备用地址。
- 测试：新增 `pixel_image_test.dart`（拒绝 Dart UA 的本机 HttpServer 验证自定义 UA 生效）、`music_cover_fallback_test.dart`、QQ 列表 `basic.cover` 解析用例、控制器 6 张卡片补全用例，更新 QQ 源封面地址期望。

**后果**：QQ 歌单列表首屏即有封面与歌曲数；网易云歌单封面恢复；QQ 曲目封面走主站同域并具备双域名回退。无新增依赖与主题 token。

## ADR-0115 推荐歌单查看更多、平台歌单搜索与固定顶栏

**背景**：推荐歌单首版每个平台只提供固定一页（汽水 PC `discover/mix` 约 8 张，QQ / 网易云 20 张），无法继续浏览；需要不局限于已加载推荐、按当前平台搜索平台全部公开歌单，并把顶部操作区固定。

**决定**：

- 接口 `MusicFeedPlaylistSource` 新增 `searchPlaylists(query, offset, limit, cursor)`，`MusicFeedPlaylistPage` 新增可选 `nextCursor`；三个平台走各自匿名公开歌单搜索接口（汽水 `luna/pc/search/playlist`、QQ `SearchCgiService/DoSearchForQQMusicDesktop` 搜索专用 PC comm、网易云 `/api/search/get/web?type=1000`），只搜公开歌单、不读账号私有数据。
- 控制器把每个 tab 状态拆成推荐列表与搜索状态（关键词 / 结果 / 翻页 / 加载更多 / 错误），按会话内存独立保留；搜索与推荐共用底部「查看更多」追加去重；汽水推荐无游标，按「再取一批随机并去重、空批重试一次后提示但不标记到底」处理；清搜索只回到推荐，不动推荐已加载页；换一批只作用于推荐并整批替换，搜索模式隐藏；QQ 缺封面补抓覆盖推荐与搜索结果。
- 页面改为固定顶栏（标题栏 / 搜索行 / 平台 tab）+ 下方独立滚动内容区；搜索按钮与回车触发、不实时搜索，空关键词提示，清除 × 恢复推荐；切换 tab / 新搜索 / 换一批回顶；错误 / 空态在内容区且不影响推荐状态。

**后果**：三个平台可继续加载更多推荐与搜索结果，搜索覆盖平台全量公开歌单；状态复杂度上升但集中在控制器；汽水推荐并非严格分页，可能偶尔查不到新条目。无新增依赖、无新增主题 token。

## ADR-0116 音乐首页榜单：全量目录分批展示、平台差异与名次详情

**背景**：音乐首页「榜单」磁贴原为占位。需要打开独立页面，用三个平台 tab 获取各自公开榜单目录，每次展示 8 个并支持底部「查看更多」追加；官方榜优先；点开榜单可查看带名次的曲目并播放。实测：网易云 `/api/toplist` 一次返回 66 个、QQ `fcg_myqq_toplist.fcg` 一次返回 25 个（其中「巅峰榜·MV」201、「有声榜」75 详情没有歌曲）、汽水没有公开榜单目录接口，只有已知官方榜可匿名取详情且详情不返回封面。

**决定**：

- 新增可选接口 `MusicFeedChartSource`（`fetchCharts` / `fetchChartTracks`）与 `MusicFeedChart` / `MusicFeedChartPage` / `MusicFeedChartTrackPage`；三个平台源各自实现，`MusicRecommendationController` 用独立音源实例转发目录与详情。
- 目录一次取全量、客户端每批展示 8 个；「查看更多」只从内存追加下一批 8 个，不重复请求；退出榜单页再进重新拉目录；每 tab 会话内独立保留已展开批次，上次 tab 单独存 `<support>/music-charts-tab.json`；不做搜索 / 换一批 / 下拉刷新。
- 排序与过滤：网易云把飙升 / 新歌 / 原创 / 热歌置顶，其余 66 个原顺序全保留；QQ 把热歌 / 流行指数 / 新歌 / 飙升置顶，过滤非歌曲的 MV 榜与有声榜后剩 23 个；汽水内置热歌 / 新歌 / 欧美 / 音乐人歌曲榜 4 个官方榜与实测可用的官方封面静态地址（失败回退占位），直接到底不显示「查看更多」。
- 页面 `ChartsPage` 固定顶栏（标题栏 + 平台 tab）+ 2 列封面网格 + 底部「查看更多」/「没有更多榜单了」/ 错误重试 / 空态；`ChartDetailPage` 显示名次序号（前 3 名强调色，不展示平台不统一的升降 / 周数）、播放全部 / 从某首播放 / 下一首播放、首屏 100 首 + 加载更多；只读不收藏；播放复用普通播放器在线解析 / 试听 / 最近播放 / 在线缓存规则。
- 新增三平台榜单源固定样本测试、控制器与 widget 测试，并新增 `charts.png` / `chart_detail.png` golden。

**后果**：音乐首页四个磁贴全部有真实功能；榜单目录与详情走现有在线音频链路。汽水因平台无公开目录只能内置 4 个官方榜，网易云 / QQ 为全量目录分批展示。无新增依赖、无新增主题 token。

## ADR-0117 音乐在线平台接入 B 站：视频当歌曲、纯音频流与收藏夹账号库

**背景**：音乐首页与在线推荐需要新增第四个在线平台「B 站」。B 站音乐内容以视频 / MV 为主，没有独立音频曲库与歌曲 LRC；公开接口可拿到音乐区排行榜、最新 / 相关推荐、视频详情与 `playurl` 的 DASH 纯音频流，登录后可读取账号收藏夹；B 站没有公开的推荐歌单目录与合集搜索接口。

**决定**：

- 新增 `capabilities/music_feed/sources/bilibili/` 独立目录实现 `MusicFeedSource`、`MusicFeedPlaylistSource`、`MusicFeedChartSource`；`MusicRecommendationController` 与 `MusicFeedRegistry` 登记为第四个内置在线源，名称「B 站」。
- 一个视频（`bvid`）对应一首歌，多 P 只播放第一 P，不按时长过滤；标题 / UP 主 / 封面 / 时长作为曲目信息，来源显示「B 站」；`supportsLyrics: false`，不接第三方歌词。
- 匿名推荐池 = 音乐区排行榜 + 音乐区最新 + 相关推荐按 2:1:1 去重混合，复用 `MusicFeedPool` 轮换与 10 分钟缓存；登录后优先尝试首页推荐过滤音乐区视频，失败回退匿名池，不混入账号收藏夹。匿名 `buvid3` / `buvid4` 存 `bilibili-anonymous.json`，412 刷新重试一次。
- 播放走 `playurl`（`fnval=4048`）：优先 FLAC / 杜比，其次最高码率 DASH 音轨，无 DASH 回退 `durl` 渐进 MP4；播放头带浏览器 UA 与视频 Referer，按 `deadline` 设过期时间。登录后带账号 Cookie，失败回退匿名公开流；不绕过会员 / 充电专属 / 地区限制，不提供试听片段，不调用 ffmpeg，不写下载历史。
- 推荐歌单用公开视频合集（`ugc_season`）：从音乐区排行榜 / 最新 / 相关视频抽样读取详情提取合集并去重，详情走 `seasons_archives_list` 分页；B 站 tab 保留搜索框，提交搜索提示「B 站暂不支持搜索歌单」且不发请求。
- 榜单内置音乐区总榜 + 11 个音乐子分区榜（原创 / 翻唱 / VOCALOID·UTAU / 演奏 / 音乐现场 / 音乐综合 / MV / 乐评盘点 / 电台 / AI 音乐 / 音乐教学）；总榜走 `ranking/v2`，子分区走 `ranking/region?day=7`；目录不预取封面，详情取首曲封面。
- 登录独立于解析页 B 站 Cookie：`platform_login/providers/bilibili/` 使用官方网页扫码（本地 `qr` + `archive` 生成 PNG）+ 粘贴完整 Cookie 兜底（必须含 `SESSDATA` 与 `bili_jct`），凭据只存 `platform_login:bilibili`。
- 账号库读取收藏夹列表与收藏夹曲目，默认收藏夹按标题「默认收藏夹」识别并排第一（否则列表第一个，无收藏夹时首次收藏自动创建）；红心 = 加入 / 移出默认收藏夹，加歌单 = 选择或新建收藏夹；写操作走 `fav/resource/deal` 与 `fav/folder/add`（CSRF），失败回滚且不自动重放；不做点赞、稍后再看、他人合集。
- 音乐首页新增第六个 tab「B 站」、推荐歌单与榜单新增第四个平台 tab、推荐源面板 / 在线推荐设置页 / 平台登录管理「音乐」同步接入；播放页红心与更多面板加歌单对 B 站曲目同步收藏夹；新增固定样本源 / 登录 / 账号库 / widget 测试并更新三张受影响 golden。

**后果**：B 站与汽水 / QQ / 网易云共用推荐流、推荐歌单、榜单、普通播放器、最近播放与在线缓存；无新增依赖与主题 token。B 站推荐歌单依赖合集抽样发现，数量受可发现合集影响；榜单目录卡片无官方封面使用主题占位；B 站接口均为公开网页接口，平台改版时需同步更新固定样本测试。

## ADR-0118 音乐在线平台接入 YouTube：公开 InnerTube、主题搜索与 Cookie 账号库

**背景**：音乐 tab 需要新增第五个在线平台「YouTube」。YouTube 官方 Data API 不提供音频流，播放只能走非官方 InnerTube；项目硬约束禁止 WebView / 本地 JS 引擎，在线播放不调用 ffmpeg、不中转媒体字节，也不绕过会员 / 年龄 / 地区限制。

**决定**：

- 新增 `capabilities/music_feed/sources/youtube/` 独立目录实现 `MusicFeedSource`、`MusicFeedPlaylistSource`、`MusicFeedChartSource`，在 `MusicFeedRegistry` 登记为 `youtube`，名称「YouTube」。
- 一个视频（`videoId`）对应一首歌，不按时长过滤、Shorts 计入；标题 / 频道名 / 缩略图作为曲目信息，来源显示「YouTube」；`supportsLyrics: false`。
- 匿名推荐池 = 主题榜单搜索 + 主题新歌搜索 + 相关推荐按 2:1:1 去重混合，复用 `MusicFeedPool` 10 分钟缓存与轮换；发现列表过滤直播 / 首播。登录后优先用账号喜欢视频 + 播放列表作种子拉相关推荐，失败或为空回退匿名池。匿名 `visitorData` 与轮换计数存 `youtube-anonymous.json`；接口返回 400 时从首页刷新公开 API Key / 客户端版本重试一次。
- 播放请求公开 `player` 接口（`ANDROID_VR` 上下文 + 浏览器 UA + `visitorData`），优先 `audio/mp4`（AAC）最高码率，其次 `audio/webm`（Opus），只接受直链 `url`；按 URL `expire` 设过期时间，带客户端 UA / Referer / Origin；登录后带账号 Cookie 与 `SAPISIDHASH`，失败回退匿名公开流。直播 / 会员 / 年龄 / 地区 / 首播限制映射为可读错误，不提供试听片段，不调用 ffmpeg、不写下载历史。
- 推荐歌单使用公开播放列表搜索（主题轮换 + 关键词搜索 + continuation 分页），详情走 `browse` `VL<playlistId>`；B 站 tab 保留“暂不支持搜索歌单”，YouTube tab 支持搜索。
- 榜单内置 12 个主题榜单（音乐热门 MV / 华语流行 / 欧美流行 / 日韩流行 / 说唱 / 电子 / 摇滚 / 民谣 / 现场 / 新歌 / 经典 / 纯音乐），由公开搜索 + 相关推荐结果生成并缓存，不标榜官方实时榜；目录卡片使用主题占位，详情头部取首曲封面。
- 登录只支持粘贴浏览器 Cookie（必须含 `SAPISID`，保留认证相关最小 Cookie 集），通过 `PlatformManualOnlyLoginProvider` 在登录管理与弹窗中直接提供「粘贴 Cookie 登录」，不显示扫码；保存前请求 `account/account_menu` 校验并读取频道资料，凭据只存 `platform_login:youtube`。
- 账号库使用 Cookie + `SAPISIDHASH`：喜欢视频（`VLLL`）与 `FEplaylists` 播放列表、`VL<playlistId>` 歌单曲目分页；写操作走 `like/like` / `like/removelike`、`playlist/create`、`browse/edit_playlist`（加 / 移除视频），失败回滚且不自动重放；不做稍后再看、订阅、评论，不删除 / 重命名歌单。
- 音乐首页新增第七个 tab「YouTube」、推荐歌单与榜单新增第五个平台 tab；推荐源面板 / 在线推荐设置页 / 平台登录管理同步接入；播放页红心与更多面板加歌单对 YouTube 曲目同步喜欢视频与歌单。YouTube 参与最近播放与自动在线缓存。
- 新增固定样本源 / 登录 / 账号库 / widget 测试并更新三张受影响 golden；无新增依赖与主题 token。

**后果**：YouTube 与现有在线平台共用推荐流、推荐歌单、榜单、普通播放器、最近播放与在线缓存；推荐列表 / 播放依赖非官方 InnerTube 接口，平台改版或机器人校验时可能失效，需要在 `sources/youtube/` 内更新固定样本与解析；匿名播放遇到机器人登录验证时提示粘贴 Cookie；账号写接口需用真实账号在真机回归。Web 端按现有规则隐藏音乐模块与登录。

## ADR-0119 修复 YouTube 播放客户端链、visitorData 与账号歌单入口

**背景**：YouTube 上线后真机反馈匿名 / 登录均无法播放，登录后账号歌单不同步。排查发现：播放只使用 `ANDROID_VR 1.60.19` 且从未保存或携带 `visitorData`，容易被 YouTube 机器人校验拦截；登录后仍用同一个不认网页 Cookie 的客户端，所以登录态不改善播放；账号歌单请求使用错误的 `FEplaylists`（返回 401），实际 `/feed/playlists` 使用 `FEplaylist_aggregation`。

**决定**：

- `YoutubeClient` 支持可切换的客户端配置（`YoutubeClientProfile`）：网页、`VISIONOS`、`IOS_PRODUCER`、`ANDROID_VR`；首页刷新解析 `VISITOR_DATA`，任意接口响应里的 `responseContext.visitorData` 同步写回 `youtube-anonymous.json`，所有请求携带 `visitorData` 与 `X-Goog-Visitor-Id`。
- 播放改为多客户端回退链：登录时先试 `WEB`（Cookie + `SAPISIDHASH`，只接受直链音频），再试 `VISIONOS`、`IOS_PRODUCER`、`ANDROID_VR`；匿名直接 `VISIONOS` → `IOS_PRODUCER` → `ANDROID_VR`。直播 / 会员 / 年龄 / 地区 / 版权 / 首播错误立即终止，机器人校验或无直链则继续尝试下一个客户端；播放头使用获胜客户端的 UA + Referer。已实测 `VISIONOS` / `IOS_PRODUCER` 返回直链音频，`googlevideo` Range 请求返回 `206 audio/mp4`。
- 账号歌单改用 `browse` `FEplaylist_aggregation`，保留 continuation 分页；播放列表解析兼容 `lockupViewModel`、`playlistRenderer`、`gridPlaylistRenderer`，并在缺少顶层 `playlistId` 时从 `browseEndpoint` 兜底提取。
- 新增固定样本测试覆盖客户端回退、网页直链格式失败继续回退、登录态全部失败提示、visitorData 首页获取 / 响应更新 / 持久化与 `FEplaylist_aggregation` 请求。

**后果**：播放不再依赖单一 `ANDROID_VR` 客户端，匿名可用性提升；登录 Cookie 仍只用于账号接口与 `WEB` 播放尝试，不绕过 PO Token / 会员 / 年龄 / 地区限制。账号歌单接口需在真机用真实 Cookie 回归；若 YouTube 调整客户端配置或风控策略，需要更新 `sources/youtube/` 的客户端配置与固定样本。

## ADR-0120 修复 YouTube 登录态播放会话、SABR-only 回退与机器人校验处理

**背景**：YouTube 上线推荐与歌单后真机仍播放失败：账号收藏 / 歌单已同步但点击播放显示“要求验证当前网络”。排查确认：当前 YouTube `WEB` 客户端播放响应即使 `OK` 也主要只有 SABR（`serverAbrStreamingUrl`），没有直链 `audio/*`；我们的解析器只接受直链，因此登录态 `WEB` 尝试必然失败；随后回退的 `VISIONOS` / `IOS_PRODUCER` / `ANDROID_VR` 不带 Cookie，且在当前网络/会话上被 YouTube 以 `LOGIN_REQUIRED`“请登录，以便我们确认你不是聊天机器人”拦截，最终错误被统一翻译成网络提示。另外登录态 `WEB` 使用的仍是匿名 `visitorData`，网页上下文 / UA 不完整，Cookie 白名单缺少 `__Secure-1PSIDTS` / `__Secure-3PSIDTS` 等较新会话 Cookie。

**决定**：

- `YoutubeClient` 增加用 Cookie 读取 YouTube 首页 `ytcfg` 的 `fetchWebSession` / `parseYoutubeWebSession`：提取会话 `VISITOR_DATA`、完整 `INNERTUBE_CONTEXT.client`、客户端版本、`STS`、`SESSION_INDEX` 与 `DELEGATED_SESSION_ID`；登录态播放请求携带当前会话 `visitorData`、Cookie、`SAPISIDHASH`、`X-Goog-AuthUser` / `X-Goog-PageId` 与 `X-Youtube-Bootstrap-Logged-In`；Cookie 白名单补充 `__Secure-1PSIDTS` / `__Secure-3PSIDTS` / `OSID` / `CONSENT` / `SOCS` / `YSC`。
- 播放客户端链调整：登录态先试 Cookie-capable 的 `WEB_EMBEDDED_PLAYER`（Safari UA + `thirdParty.embedUrl`，允许嵌入视频返回直链）与 `WEB_SAFARI`（返回 `hlsManifestUrl` 时解析 `#EXT-X-MEDIA:TYPE=AUDIO` 与 `#EXT-X-STREAM-INF`，选择最高码率视频关联的音频子清单），再回退匿名 `VISIONOS` → `IOS_PRODUCER` → `ANDROID_VR`；`WEB` 不再作为播放尝试（当前只返回 SABR）。所有播放请求带 `playbackContext`（含 `signatureTimestamp`）、`contentCheckOk`、`racyCheckOk`。
- 新增 `youtube_hls.dart` 纯 Dart HLS 主清单解析（拒绝非 `googlevideo` 地址；路径 `/expire/<秒>/` 参与过期时间）；在线缓存跳过 `.m3u8` / `hls_playlist` 地址，避免把清单当音频缓存。
- 机器人校验在所有客户端失败后：匿名状态按 10 分钟节流刷新 `visitorData`，登录态与匿名均设置短时（2 分钟）播放冷却，错误改为“YouTube 要求登录验证，请重新粘贴当前浏览器的完整 Cookie，或切换网络后重试”。
- 新增固定样本测试覆盖登录首页会话读取 / 缓存、会话 `visitorData` 与完整上下文 / 请求头、`WEB_EMBEDDED` 直链、`WEB_SAFARI` HLS 音频子清单与路径过期、HLS 解析边界、冷却不重复请求；更新 Cookie 白名单测试。

**后果**：登录态播放不再依赖只返回 SABR 的 `WEB`，Cookie 会话与 `visitorData` 保持一致，允许嵌入或具备可信 HLS 的视频可在不使用 WebView / 本地 JS 引擎的前提下播放；若网络出口被 YouTube 整体 botgate（所有客户端均返回机器人校验），仍需更换网络 / 重新粘贴当前浏览器完整 Cookie 才能恢复，项目不引入 WebView、本地 JS 引擎或自动 PO Token 绕过。账号歌单接口仍需真机用真实 Cookie 回归。

## ADR-0121 修正 YouTube embed 页会话参数、补充 TVHTML5 Cookie 回退与会话缓存键

**背景**：ADR-0120 后真机登录态仍提示“要求登录验证”，但账号资料 / 收藏 / 歌单正常且浏览器可正常播放。排查发现当前 `WEB_EMBEDDED_PLAYER` 直接复用了首页登录会话的 `visitorData`，没有请求视频 embed 页，也没有携带该页签发的 `encryptedHostFlags` 与 embedded 客户端上下文；参数不匹配时 YouTube 返回“此视频不能观看 / Error 152-18”，不会给直链。同时缺少带 Cookie 的 TVHTML5 备用路径；登录态会话缓存与冷却只按 `SAPISID` 区分，重新粘贴同一浏览器 Cookie 时可能不刷新旧会话；错误汇总又只要匿名回退出现机器人校验就覆盖为登录验证提示。

**决定**：

- `YoutubeClient` 增加 `fetchEmbedSession`（Cookie + Safari UA 请求 `embed/<videoId>?html5=1`，解析 embed 专属 `VISITOR_DATA`、embedded 客户端上下文、`encryptedHostFlags` 与 `playerJsUrl`）与 `fetchTvSession`（Cookie + Samsung/Tizen UA 请求 `/tv`，解析 TVHTML5 会话）；新增 `fetchSignatureTimestamp` / `parseYoutubeSignatureTimestamp`，只下载播放器 JS 并正则提取 `signatureTimestamp`，不执行 JS。
- 登录态播放链：`WEB_EMBEDDED_PLAYER`（embed 页 visitor / 上下文 / `encryptedHostFlags` + `thirdParty.embedUrl`，embed 页失败回退首页会话）→ `WEB_SAFARI`（HLS 音频子清单，并兼容 `streamingData.formats` 中的 HLS 清单）→ `TVHTML5`（`/tv` 会话 + player JS STS + Cookie + `SAPISIDHASH` + `X-Youtube-Bootstrap-Logged-In`，只接受直链 / HLS，跳过 DRM / SABR / cipher）→ 匿名 `VISIONOS` / `IOS_PRODUCER` / `ANDROID_VR`。
- 登录态会话缓存键改为完整 Cookie 摘要，重新粘贴 Cookie 后刷新首页 / embed / TV 会话并清除旧播放冷却；embed 页会话按视频缓存、player JS STS 按 URL 缓存。
- 错误处理改为：只有全部 Cookie-capable 客户端都返回机器人校验时才提示重新粘贴 Cookie / 切换网络；若 Cookie 客户端返回非机器人错误（如未拿到直链 / 视频不可嵌入），优先抛该错误，避免误导。
- 新增固定样本测试覆盖 embed 页 visitor + `encryptedHostFlags` + STS、TV `/tv` 会话 + player JS STS 直链回退、重新粘贴 Cookie 清除冷却，以及原有 HLS / 登录态测试。

**后果**：登录态播放优先走参数完整的 embed 播放器，并在不允许嵌入或 SABR 实验中回退 TVHTML5；仍不引入 WebView、本地 JS 引擎或自动 PO Token 绕过。若网络出口被 YouTube 整体 botgate（所有 Cookie-capable 客户端都返回机器人校验），仍需更换网络或重新获取当前浏览器完整 Cookie；账号与播放接口需真机用真实 Cookie 回归。

## ADR-0122 播放地址预检、DRM 过滤与播放器异步失败重试

**背景**：ADR-0121 后真机不再提示登录验证，但出现两种新现象：有时“播放失败，请稍后重试”，有时封面正常但始终不出声且进度停在 0:00 / 0:00。排查发现 `resolvePlayback` 拿到首个带 `url` 的格式就直接返回，未检查媒体地址是否真的可访问，也未检查 YouTube 可能返回的 `drm` / `licenseInfos` 或加密 HLS；例如 `TVHTML5` 在部分账号实验中只返回 DRM 格式时，会截断后面的匿名可用直链。另一方面 `_AudioPlaybackController.play()` 以 `unawaited(_player.play())` 调用且未监听 `just_audio` 的 `errorStream`，ExoPlayer 异步失败被吞掉，播放会话停在未知时长的加载完成态。

**决定**：

- YouTube 候选提取拆成直链与 HLS：跳过带 `drm` / `licenseInfos` 的格式、SABR / cipher 与无效 URL；直链按 AAC 优先 / 码率排序。
- 返回前用与播放器一致的 UA / Referer 对直链发 `Range: bytes=0-1023` 探测，只接受 200/206 且音频内容类型；403 / 404 / 410 / 其它状态继续下一个格式或下一个客户端，不把坏地址交给播放器。
- HLS 校验主清单与音频子清单：必须是 `#EXTM3U`，媒体清单需含 `#EXTINF`；允许未加密 / `AES-128`，拒绝 `SAMPLE-AES` 等 DRM 加密。`TVHTML5` 只返回 DRM 格式时回退后续客户端。
- 所有候选失败时区分并返回明确中文错误：`YouTube 音频地址无法访问，请切换网络后重试`、`YouTube 音频地址暂时不可用，请稍后重试`、`该视频的音频受保护，暂不支持播放`、`YouTube 当前未返回可播放的音频，请稍后重试`，保留原机器人校验提示。
- 登录态 embed / TV 会话缺少 `SESSION_INDEX`、`DELEGATED_SESSION_ID` 或 `STS` 时从首页登录会话补齐，但播放器自身 JS 地址提取的 STS 优先于首页 STS。
- 播放能力层新增 `MediaPlaybackFailure` 与 `MediaPlaybackController.failure`；`_AudioPlaybackController` 监听 `just_audio.errorStream` 并捕获 `play()` 异步异常，`setAudioSource` 增加 20 秒超时。
- 播放会话收到异步失败后刷新地址（通过可选接口 `MusicFeedPlaybackFeedback.reportPlaybackFailure` 把失效地址反馈给音源，音源在 10 分钟内跳过该地址）并重开一次，仍失败则清空加载态、释放控制器并显示“音频加载失败，请稍后重试”，不再停在 0:00 / 0:00；手动重试同样强制刷新并继续跳过已失效地址。

**后果**：只有实际可访问、非 DRM 的音频地址会进入播放器，TV DRM / 坏直链 / 加密 HLS 不再截断可用回退；播放器异步失败会触发一次刷新重试并给出明确错误。仍不引入 WebView、本地 JS 引擎、ffmpeg 或新依赖；若网络出口整体拒绝所有媒体地址或 YouTube 要求 PO Token，则会显示“音频地址无法访问 / 暂时不可用”，不会伪装成登录失效。

## ADR-0123 所有 Dart 网络请求按 Android 系统代理路由，细化播放失败诊断

**背景**：ADR-0122 后真机播放 YouTube 仍出现无进度条时长并显示“音频加载失败，请稍后重试”。排查发现存在两层不一致：所有非媒体 Dart 请求（推荐列表、`player` 取流、Range 预检、封面、下载、解析、同步、缓存、裁剪代理）使用 `dart:io HttpClient`，其默认 `findProxyFromEnvironment` 在 Android 无 `http_proxy` 环境变量时等价于直连，会绕过 Android 系统 HTTP 代理；播放侧 `just_audio` 的 `useProxyForRequestHeaders: false` 只是关闭 just_audio 自己的 `127.0.0.1` 明文头代理，并不是强制直连，ExoPlayer 的 `HttpURLConnection` 按 Android 系统网络 / 系统代理 / VPN 发送。结果预检与播放器可能走不同路径，且播放器打开失败与异步失败都被统一兜底为同一提示；首次解析地址后打开失败还会被当作已重试而不再刷新地址。

**决定**：

- 新增 `lib/capabilities/network/system_proxy.dart` 与 Android `NetworkProxyChannel`（`chengyu/network_proxy`，Manifest 增加 `ACCESS_NETWORK_STATE`）：优先读取当前活动网络 `LinkProperties.httpProxy`，否则调用系统 `ProxySelector.getDefault().select(uri)`，按 Android 的决定返回 `DIRECT` 或 `PROXY host:port`；支持代理排除列表与 IPv6 地址格式化，不在应用内写死直连或某个代理。
- `SystemHttpClients` / `createSystemHttpClient` 先异步解析目标 URI 的系统规则，再按规则创建 / 复用独立 `HttpClient` 并设置 `findProxy`；规则变化后切换新客户端。所有 `HttpClient` 调用点（`music_feed_http_io`、`parse_transport_io`、`probe_io`、`download_io`、`sync_io`、`range_proxy_io`、`music_artwork_image_io`、`music_cache_storage_io`）统一接入；非 Android IO 平台沿用环境代理，Web 由浏览器决定。
- 媒体播放继续使用 `AudioPlayer(useProxyForRequestHeaders: false)` 仅关闭本机明文 loopback 请求头代理，请求由 ExoPlayer / AVPlayer 按 Android 系统网络 / 系统代理 / VPN 发送，不增加应用内代理开关；Dart 预检与播放器统一使用系统决定的网络路径。
- `MediaPlaybackFailure` 增加失败类别（网络 / 超时 / HTTP / 格式 / 受保护 / 未知），按 ExoPlayer 错误码与错误信息归类；`openRemoteAudio` 与 `errorStream` / `play()` 异步异常都转换为该失败信息，播放会话按类别显示可读错误。
- 拆开“首次解析地址”与“失败后重试”：首次解析后打开失败仍刷新一次地址并重试；播放中异步失败同样刷新地址重试一次，仍失败才释放控制器并显示错误（失败地址继续通过 `MusicFeedPlaybackFeedback` 在 10 分钟内跳过）。

**后果**：Android 系统代理（Wi-Fi / 系统 HTTP 代理）与 VPN 对所有 Dart 请求和媒体播放保持一致；应用内不再出现“预检直连通过但播放器走系统路径失败”的分裂；失败时能区分网络 / 超时 / HTTP / 格式 / 受保护原因。仍不引入 WebView、本地 JS 引擎、ffmpeg 或新依赖；若系统代理 / 网络本身拒绝媒体地址，预检会直接显示对应的 YouTube 错误或播放器网络错误，便于继续定位。

## ADR-0124 在线音频经本机回环网关统一网络与错误，YouTube 补齐 WEB_CREATOR 并预检 HLS 真实分片

**背景**：ADR-0123 后真机 YouTube 推荐流仍显示“音频加载失败，请稍后重试”，且切歌时几乎没有音频下载流量。核对网络与代码发现：当前代理 / VPN 出口下匿名客户端均返回机器人校验，登录态实际走到 `WEB_SAFARI` 的 HLS 分支；YouTube 对 `googlevideo.com` 媒体分片启用 `poToken` 限制时，两级 `manifest.googlevideo.com` 的 `.m3u8` 清单仍返回 200，但真实音频分片返回 403，而 `_resolveHlsPlayback` 只校验了清单文本未探测分片，导致该分支假阳性通过且每次刷新出新的签名地址绕过单 URL 黑名单；`_probeMediaUrl` 也接受 0 字节 200（SABR 空响应），媒体头缺少 `Origin`。同时 `just_audio` Android 原生端把 `ExoPlaybackException` 只传 `exoError.type` 与 `"Source error"`，真实的 403 / 网络 / 超时全部被压成 `(0) Source error`，Dart 侧只能兜底同一句提示；Dart 预检走 `SystemHttpClients` 而 ExoPlayer 走 Java `HttpURLConnection`，两者网络栈与错误可见性不一致。

**决定**：

- 登录态播放阶段新增优先项 `WEB_CREATOR`（客户端名 `WEB_CREATOR`、客户端号 `62`、独立 `1.x` 客户端版本 `youtubeWebCreatorClientVersion` + Safari UA，携带 Cookie / `SAPISIDHASH` / 会话 `visitorData`），随后 `WEB_EMBEDDED_PLAYER` → `WEB_SAFARI` → `TVHTML5` → 匿名 `VISIONOS` → `IOS_PRODUCER` → `ANDROID_VR`；`SAPISIDHASH` 同时生成 `SAPISID1PHASH` / `SAPISID3PHASH` 并兼容 `__Secure-3PAPISID`；仅 `WEB_CREATOR` 返回通用“该视频需要登录后观看”不记入账号级错误；`UNPLAYABLE` 的机器人校验同样映射为验证错误，内嵌限制映射为可继续回退的提示而非终止性错误。
- 所有播放 / 媒体请求头补齐 `Origin: https://www.youtube.com`。`_probeMediaUrl` 要求 200/206 且响应体非空、内容类型为音频 / `video/mp2t` / `video/mp4` / 八位字节 / HLS，拒绝 SABR 0 字节与 HTML / JSON / UMP 错误页；`youtube_hls.dart` 增加 `parseYoutubeHlsProbeTargets` 提取 `#EXT-X-MAP` 初始化片段与首个媒体分片（支持 `#EXT-X-BYTERANGE` 并限制在 `googlevideo.com`），`_resolveHlsPlayback` 对每个目标做 Range 探测，首分片 403 立即淘汰该客户端阶段。近期失败阶段按账号凭据在 10 分钟内排到阶段列表末尾，避免切歌重复先试不可用路径。
- 新增 `lib/capabilities/playback/remote_audio_proxy_io.dart` 的 `RemoteAudioLoopbackProxy`：随 `openRemoteAudio` 启动、随控制器关闭销毁，仅绑定 `127.0.0.1` 随机端口，纯流式转发不落盘；直链透传 `Range` / `If-Range` 与响应头，HLS 清单把 `#EXT-X-MEDIA` / `#EXT-X-MAP` / 变体 / 分片地址重写回本机网关并拒绝受保护 Key；所有上游请求统一经 `SystemHttpClients`（遵循 Android 系统代理 / VPN 决定，保留 `User-Agent` / `Referer` / `Origin` 等请求头并手动处理最多 5 次重定向，跨域重定向剥离 Cookie / Authorization），直接用 Dart 捕获 403 / 空响应 / HTML / DRM / 连接失败 / 超时并写入精确 `MediaPlaybackFailure`。
- `IoPlaybackEngine.openRemoteAudio` 改为播放本机回环网关地址（仍关闭 `just_audio` 自带请求头代理），初始化或 `errorStream` / `play()` 异步失败优先取网关记录的精确失败；Android 新增 `network_security_config.xml` 仅对 `127.0.0.1` / `localhost` 放行明文 HTTP，`MainActivity.onCreate` 安装 `LoopbackProxySelector` 仅让本机回环绕过系统代理、其它外部地址仍委托原系统 `ProxySelector`；iOS `Info.plist` 开启 `NSAllowsLocalNetworking`。`MediaPlaybackFailure` 将 `ExoPlaybackException.TYPE_RENDERER (1)` 归类为格式失败，`music_online_cache_controller` 将 `hls_variant` 一并视为 HLS 不按单文件缓存。
- 新增 / 扩展测试：`test/media/remote_audio_proxy_test.dart`（直链系统代理与 Range 头透传、上游 403 / 0 字节 / HTML 分类、HLS 两级清单改写与分片 Range 拉取、DRM 拒绝、连接失败 / 超时）、`test/media/music_feed/youtube_source_test.dart`（`WEB_CREATOR` 优先与请求头、SABR 空响应跳过、HLS 首分片 403 回退与失败阶段排后、内嵌限制继续回退）、`youtube_hls_test.dart`（初始化片段 / 首分片预检目标）、`playback_failure_test.dart`（TYPE_RENDERER 归类）。

**后果**：预检通过的地址与播放器实际拉取使用同一套 Dart 网络 / 系统代理路径和请求头，HLS 分片 403 或 SABR 空响应不会被误判可播放，坏客户端阶段自动降权，播放失败可准确区分网络 / 超时 / HTTP / 格式 / 受保护原因并显示对应中文提示。仍然不引入 WebView、本地 JS 引擎、ffmpeg、签名器或新依赖；若当前网络出口对所有客户端都要求 `poToken` 或登录验证，仍会明确提示地址不可访问或需要登录，不会伪装成成功播放。

## ADR-0125 YouTube 播放诊断与失败时转入浏览器的兜底

**背景**：ADR-0124 已让失败原因可读，但真机仍停在「音频地址无法访问」。用同一台设备做对照实验后确认，问题不在客户端实现：`yt-dlp`（同类软件的核心）在同一网络下对同一首歌报 `Sign in to confirm you're not a bot`，而公开可用的视频能正常取流；本项目 Dart 探测结果与之一致。也就是说，YouTube 对「音乐类内容 + 该网络出口 + 匿名身份」单独设了登录 / 反机器人门槛，登录态拿到的 HLS 清单还能读，但真实音频分片被 403 拒绝（分片需要 `poToken`，而生成它必须执行 YouTube 的反机器人 JS）。继续盲改客户端线路只会反复让你装包重试。

**决定**：

- 新增 `lib/capabilities/music_feed/sources/youtube/youtube_diagnostics.dart`：定义诊断目标、线路记录与纯文本格式化。固定用一首官方音乐视频（`jBNw6ojz_Ps`）与一首公开可用视频（`dQw4w9WgXcQ`）作对照，便于区分「内容限制」与「网络 / 登录问题」。
- `YoutubeMusicFeedSource.diagnosePlayback()` 用当前凭据把每条线路各跑一次（`WEB_CREATOR` → `WEB_EMBEDDED` → `WEB_SAFARI` → `TVHTML5` → `VISIONOS` → `IOS_PRODUCER` → `ANDROID_VR`），记录 `player` 是否 2xx、可播放状态与原因、音频直链 / 仅签名 / 受保护格式数量、HLS 主清单与音频子清单状态、初始化片段与首个音频分片的 HTTP 状态与字节数。某条线路拿到非空媒体字节即停止后续线路，避免诊断本身过慢。线路身份组装抽成 `_attemptForStage`，播放与诊断共用，避免两套逻辑漂移；`_requestPlayerRoot` 让诊断能读取未抛异常的原始响应。
- 隐私：诊断只写线路名、状态码、字节数、格式数量与媒体**域名**，并只标记地址里是否存在 `pot` / `n`；不写 Cookie、`Authorization`、签名参数值或完整地址，日志可以直接分享。
- 设置 →「平台登录管理」→ 音乐分类的 YouTube 卡片新增「播放诊断」，结果写入应用目录后交给下载目录（`saveToDownloads`），页面显示保存位置。
- Android `AppChannel` 新增 `openUrl`（`ACTION_VIEW`，仅接受 http / https），`SystemNavigation` 增加 `openExternalUrl`；仿汽水播放页对 YouTube 曲目在播放失败卡片上提供「在浏览器打开」，不再只给一个反复失败的重试。

**后果**：下次真机失败可以拿到「哪条线路、哪个分片、什么状态码」的确切记录：若登录态某条线路的直链探测是 206 且字节非空，只需调整线路优先级即可真正修好；若全部线路都是 403 且地址里没有 `pot`，则确认客户端无解，只能走服务端 `poToken` 解析桥或自建 yt-dlp 音源。仍然不引入 WebView、本地 JS 引擎、ffmpeg 或新依赖。

## ADR-0126 用「签名服务」解开 YouTube 音频 403，客户端保持纯 Dart

**背景**：ADR-0125 拿到诊断后发现真实瓶颈只有一处：客户端（含登录态 `WEB_CREATOR`）拿到的音频直链带**未解的 `n` 挑战**，探测一律 `403 text/plain`；HLS 那条路的真实分片同样 403。服务端方案原本想整段解析，但实测确认 Render 这类机房 IP 会被 YouTube 整体拒绝（同一份 Cookie 在本机 `LOGGED_IN:true`、在 Render `loggedIn:false`），整段解析必然失败。反过来验证：把同一个地址的 `n` 解掉之后，**同一份地址从手机直连就能拿到 206 + 真实音频字节**，不需要 `poToken`、不需要把 Cookie 放服务器、也不需要干净出口。

**决定**：

- 服务端新增 `src/youtube-nsig.ts` 与 `POST /api/youtube/nsig`：接收客户端已拿到的 `jsUrl`（播放器脚本）与带未解 `n` 的媒体地址，执行 YouTube 播放器 JS（`yt-dlp-ejs` 的 `lib` + `core` 驱动）算出真正的 `n`，返回替换后的地址。**纯计算**：不访问播放接口、不接收 Cookie、不转发媒体字节；只允许 `www.youtube.com/s/player/...` 的脚本与 `*.googlevideo.com` 的地址，避免变成任意 URL 代理。播放器脚本与解按 `jsUrl` 缓存 30 分钟。
- 客户端 `YoutubeMusicFeedSource` 增加 `youtubeSignUrl` / `youtubeSignToken`：候选直链里带 `n` 的先批量（≤8 条）交给签名服务换地址，再按原逻辑探测与播放；服务不可用时 2 分钟熔断并沿用原有失败提示，不阻塞其它音源。
- 设置项：地址写设置文件，Token 只进本机保险库；入口在「平台登录管理 → 音乐 → YouTube」卡片的「YouTube 签名服务」。
- 服务端 Dockerfile 由 `yt-dlp[default,deno]` 提供 EJS 求解脚本并导出到 `/opt/ejs`（`EJS_SOLVER_DIR`）；`/api/youtube/audio`（整段解析）保留为备用能力，但不再依赖它做应用内播放。

**后果**：应用内播放不再依赖机房出口，播放链路回到「设备直连 CDN」，服务端只承担一次几毫秒的纯计算，媒体流量为零、Cookie 不出本机。代价是签名算法随 YouTube 播放器改版会失效（更新 `yt-dlp-ejs` 即可），以及设置里需要填一次服务地址与 Token。

## ADR-0127 YouTube 会话 STS 与签名服务覆盖 `signatureCipher`

**背景**：ADR-0126 的签名服务上线后仍然不能播放。用同一份 Cookie 在设备上复现后确认：YouTube 首页 HTML 已经 2.4 MB，而客户端传输层给普通请求的响应体上限是 2 MiB，`fetchWebSession` 直接抛 `BAD_RESPONSE` 后静默返回 `null`，于是登录态播放请求没有带 `signatureTimestamp`；对同一个视频，带 `STS` 返回 `OK` + 4 条直链，不带则返回 `UNPLAYABLE / 需要重新加载页面。` —— 与诊断日志完全一致。另一个独立问题：YouTube 现在对多数视频只给 `signatureCipher`（`s` 需要执行播放器 JS 解密），抽样 9 首里 8 首如此，客户端此前直接丢弃这类格式；同时 `PLAYER_JS_URL` 是 `/s/player/...` 相对路径，签名服务白名单只认绝对地址。

**决定**：

- 客户端页面请求（首页 / embed / tv / 配置刷新）单独放宽到 8 MB（`youtubeHtmlMaxBytes`），JSON 接口仍保持 2 MiB 默认上限；HLS 清单读取也用同一上限。
- `parseYoutubeWebSession` 把相对 `PLAYER_JS_URL` 补成绝对地址，STS 提取与签名服务都拿到合法 URL。
- 会话被判「需要重新加载页面」（STS 过期）时丢掉缓存会话、重取一次并重试同一线路。
- 签名服务扩展为同时解 `s` 与 `n`：客户端把 `signatureCipher` 也当候选，`POST /api/youtube/nsig` 接收 `ciphers[{url,s,sp}]`，一次 EJS 运行算完两类挑战，返回拼好 `sp` 与 `n` 的完整地址；换不出来的候选**跳过探测**，避免把「没配置签名服务」误报成「网络问题」，缺配置时抛出 `SIGN_REQUIRED` 并给「去设置」入口跳到平台登录管理。
- 诊断补「签名服务」状态行与每条线路的 `STS` 有无，并把「可播放」判定改成必须真实媒体字节 200/206（HLS 主清单 200 不算），避免诊断提前收尾掩盖后续线路。

**后果**：登录态 `WEB_CREATOR` 重新成为主线路，直链与 `signatureCipher` 都能换出可播放地址，公开视频也不再依赖匿名兜底线路；代价是签名服务必须把 `s` 也一起解（失败时客户端仍然安全跳过）。YouTube 再次改版时只需更新镜像里的 `yt-dlp-ejs`，客户端不必重装。

## ADR-0128 在线音频与缓存改走有界分段，绕开 googlevideo 整段流限速

**背景**：ADR-0127 之后能播了，但很慢：手机实测下载只有 6~16 KB/s、断断续续，而同一网络 Cloudflare 测速 2544 KB/s，YouTube App 播放正常。对照测试（同一首歌、同一个已解签名的地址）发现瓶颈是**请求形态**：

| 请求                                          | 实测          |
| --------------------------------------------- | ------------- |
| 不带长度上界的整段流（当时的播放 / 缓存行为） | 6~16 KB/s     |
| `Range: bytes=0-3MB`                          | 983~1477 KB/s |
| `Range: bytes=0-8MB`                          | 1905 KB/s     |
| `Range: bytes=0-12MB` / `16MB`                | 掉回 8~9 KB/s |
| 顺序 5×4MB 分段                               | 1991 KB/s     |
| 2 路并行 4MB                                  | 5543 KB/s     |

也就是说 `googlevideo` 对超过约 8~10 MB 的整段请求限速，带上界的短分段是满速；这与出口 IP、`n` / `poToken` 都无关（匿名 `VISIONOS` / `IOS_PRODUCER` / `ANDROID_VR` 的直链同样被限速）。整段流下这首 35.7 MB 的 AAC 音轨需要约 16 KB/s 才能播，正好卡在限速边缘，于是断断续续；在线缓存更是几乎永远下不完。

**决定**：

- 本机回环网关（`RemoteAudioLoopbackProxy`）不再把播放器的整段请求原样转给上游，而是**按有界区间续取**：首段 512 KB 便于起播，之后每段 4 MB（按总长度收尾），边到边写回播放器；从首段 `Content-Range` 得到总长度，据此回写本地 `Content-Range` / `Content-Length`，播放器拖动仍从新位置重新分段。上游不支持 `Range`（回 200 整段）或长度未知时保持原来的直通行为。
- 在线缓存 `MusicCacheStorageIo.downloadFile` 同样按 4 MB 有界分段顺序写盘。
- 断流时按剩余字节重试（最多 2 次）；403 等仍按原分类上报，交给会话刷新地址。
- 播放诊断的直链探测改成 512 KB 有界请求并记录耗时，输出「X 秒（Y KB/s）」，以后限速类问题一眼可辨。

**后果**：播放可用带宽从 6~16 KB/s 提升到 0.1~2 MB/s（实测经网关 137~2014 KB/s），起播后不再卡顿；35 MB 的在线缓存从「一小时都下不完」变成十几秒落盘，之后重播直接读本地文件。代价是首段要等上游头部与首批字节（起播仍有 1~4 秒，与之前同一量级），以及播放时代理会保留 4 MB 级的分段缓冲。YouTube 若再调整限速阈值，只需调小分段大小。

## ADR-0129 签名求解串行化与客户端重试，避免 512 MB 实例被 OOM 杀掉

**背景**：ADR-0128 之后播放速度正常，但偶发「YouTube 播放暂时无法完成签名计算」。查 Render 事件日志：

```
server_failed  reason: { oomKilled: { memoryLimit: "512Mi" } }
```

用线上同一份求解程序 + 真实 2.9 MB 播放器 JS 在本机量：**一次 EJS 子进程峰值 RSS 约 300 MB**（`--jitless` 只降到 283 MB，堆上限调到 128 MB 甚至直接崩），叠加服务进程后已经逼近 512 MB；只要两个求解叠在一起（播放重试与诊断 / 切歌前后各解析一次）就会 OOM，容器被杀 → 请求拿到 5xx → 客户端把签名服务熔断 2 分钟，于是连续几次都报这句话。

**决定**：

- 服务端加**串行闸门**（`src/serial-queue.ts`）：同一时刻只跑一个 EJS 子进程，其余排队；排队超过 4 个直接返回可重试的 `NSIG_FAILED`，避免请求在队列里等到客户端超时。拿到闸门后重新检查缓存，排队期间别人算完的直接复用。
- 播放器 JS 缓存 30 分钟 → **6 小时**、条目 6 → 2（键是 `jsUrl`，播放器改版地址会变，不会串）；求解结果写回缓存。
- **复用 EJS 预处理脚本**：原始播放器脚本第一次求解时顺带返回 `preprocessed_player`，之后同一 `jsUrl` 的挑战改用 `type: 'preprocessed'` 直接喂给它。实测同一份播放器：原始脚本 307 MB / 1.28 秒，复用预处理脚本 **94 MB / 0.29 秒**——内存降到三分之一、时延降到四分之一，第二个播放器起基本不再有 OOM 风险。
- 子进程不再回吐 `output_preprocessed`（父进程少解析 3 MB），并加 `--max-old-space-size=256` 兜底：真撑不住时它自己报错退出，而不是拖垮整个容器。
- 客户端把失败分成两类：`401/403` 是 Token 问题，冷却 10 分钟并提示「签名服务鉴权失败」；`5xx / 408 / 429 / 网络 / 超时` 自动**重试一次**，只冷却 20 秒。每批候选 8 → 4。
- 解析播放时后台预热 `GET /api/config`（10 分钟节流），把会休眠的免费实例提前叫醒。
- 修掉上一轮诊断的回归：直链探测要拉 512 KB 量吞吐，但响应体上限还是 64 KB，导致所有探测都被判 `BAD_RESPONSE`、日志结论不可信；上限改为 1 MB。

**后果**：单次求解仍在 ~300 MB，但不再叠加；512 MB 免费实例够用，播放不再因容器被杀而误报「无法完成签名计算」。代价是并发请求要排队（单次求解约 1~3 秒），以及鉴权错误与瞬时错误的提示 / 冷却策略不同。若再出现 OOM，下一步是常驻 worker（播放器只解析一次）或升级到 1 GB 实例。

## ADR-0130 平台 tab 改为可横向滑动的独立标签，不再压缩文字塞进一屏

**背景**：推荐歌单与榜单两页都是 5 个平台（汽水音乐 / QQ 音乐 / 网易云音乐 / B 站 / YouTube），原先用 `PixelSegmented`：`Row` + `Expanded` + `FittedBox(scaleDown)`，永远把 5 项塞进一屏，代价是**文字被等比缩小**，390dp 屏上已小到低于 `caption` 级，既挤又违反 `docs/typography.md`（字号只允许五级）。`PixelChoiceChip`（独立标签、图标 + 文字、选中 `shade` + `accent` 描边）当时已在设计系统里但零使用。

**决定**：

- 新增 `lib/ui/primitives/pixel_chip_tabs.dart` 的 `PixelChipTabs`：横向 `SingleChildScrollView` + 独立 `PixelChoiceChip`，每项按内容宽度展开；选中切换回放 `MotionEvent.selectionToggle`，主题动画照旧生效。
- **只保证选中项完整可见**：恢复上次 tab（`music-playlists-tab.json` / `music-charts-tab.json`）或程序化切换时，用 `RenderAbstractViewport.getOffsetToReveal` 算出最小滚动量并 `jumpTo`；用户点按引发的切换不滚动（点得到就说明够用）。
- **布局**：tab 条移出标题 / 搜索行的横向内边距，自身铺满宽度，左右留白改由内容内边距（`contentPadding` = `pagePadding` 左右）提供，因此滚动中下一项会露在屏幕边缘提示可继续滑；左端仍内缩，避开 Android 边缘返回手势。
- `PixelSegmented` 保持原样：它是 18 处 2~4 个短选项的「一眼看全」分段控件，改成可滚动反而破坏这些页面。

**后果**：5 个平台不再被压字，390dp 上一屏看到 4 个 + 半个 YouTube；代价是不能一眼看全所有平台，需要滑一下，且两份 golden（推荐歌单 / 榜单）随之更新。新增 `test/widgets/pixel_chip_tabs_test.dart` 覆盖「可滑动到最后一个 / 挂载时滚进视野 / 点按不滚动」，页面测试改为按 tab key 断言固定顶栏仍可点击。

## ADR-0131 本地音乐页收成一行，中文按拼音排序并加右侧字母索引

**背景**：本地音乐页顶部原有三行：分段控件 / 搜索框 + 排序 / 总数 + 播放全部。三个问题：① 总数与播放全部各占一整行，833 首的列表里白白占掉一行高度；② 「播放全部」与「点列表任意一行」等价（两者都是 `playMusicQueue(visible, startIndex)`），它的实际作用更多是误触一次入队 833 首；③ 排序用 `toLowerCase().compareTo()`，中文按 Unicode 码位排，既不符合直觉，也没法做字母索引。

**决定**：

- 删除「播放全部」按钮；「共 N 首音频」移到 `PixelPageHeader.subtitle`；顶部只留「搜索框 + 排序」一行。
- 新增 `pinyin 3.3.0`（纯 Dart 字典表，源包 1.3 MB、零传递依赖）：按名称 / 按作者的排序键改为「分组桶 → 拼音串 → 身份」；排序键去掉空格与标点（`A 示例曲目` 不能排在 `安静` 前面）。
- 新增 `lib/features/music/session/local_music_index.dart`（纯函数，页面只做组合）：分组桶 `0-9 / A–Z / #`，中文取首字拼音首字母，开头标点会被跳过（《七里香》归 Q）；搜索保留原有关键词包含，另支持拼音（含前缀）与首字母缩写；每条的拼音与桶在页面生命周期内缓存一次。
- 新增 `lib/ui/primitives/pixel_index_bar.dart`（`PixelIndexBar`）：右侧竖排字母，`onPanDown` 立即回调（点按不延迟）、拖动逐格回调；页面用「实测首行高度 × 行数」把分组换算成准确滚动位置，点按走 `t.motion.fast` 动画、拖动直接跳；索引条宽度进 `AppMetrics.indexBarWidth`（主题可覆盖）。
- 显示条件：按名称 / 按作者 + 无搜索关键词 + 条目 ≥ 30；其余情况（时长 / 最近修改 / 搜索结果）保持普通列表。

**后果**：顶部少一行、少一个误触按钮；「按名称 / 按作者」的中文顺序从码位序变成拼音序（可见行为变化，多音字首字母偶有不准）。索引条依赖行高一致来换算位置——曲目行本来就等高（`maxLines: 1`），首帧后实测一次即可，文字放大时也跟着实测值走，不写死数字。新增 `local_music_index_test.dart` / `pixel_index_bar_test.dart` 与 `local_music_indexed.png` golden。

## ADR-0132 索引条加轻震与屏幕居中的大字母提示

**背景**：ADR-0131 的字母索引条只有颜色高亮，手指压在条上时既没有触感反馈，也看不清当前停在哪个字母——字母本身只有 `micro` 大小，拖动时手指还会盖住索引条。

**决定**：

- 每跨过一格调一次 `HapticFeedback.selectionClick()`（系统级轻震），同一格反复移动不重复震，松手不额外震；不做 App 内开关，跟随系统「触摸振动」设置，Web / 桌面自动无效。
- 新增 `PixelIndexBubble`（与索引条同文件）：`PixelPanel` 风格方块 + `t.type.display` 大字母，`IgnorePointer` + `ExcludeSemantics`（不挡手势、不被读屏重复播报）。
- 位置固定在**页面垂直正中**、索引条左侧一个手指宽处；不跟手指上下移动，只随字母变化。宽度 / 间距进 `AppMetrics.indexBubbleSize`（72）/ `indexBubbleGap`（44），主题可覆盖。
- 松手后停留 `t.motion.base`（200ms）再以 `t.motion.fast`（120ms）淡出，让点按也能看清跳到哪一组；按住时立即出现。
- 索引条消失（切到时长 / 最近修改、开始搜索）时一并清掉按压状态与气泡。

**后果**：滑动时有明确的触感与大字反馈，代价是多了两条位置 token 与两个定时器；震动强度由系统决定，部分 Android 定制系统关闭触感时表现为无振动（符合预期，不作为故障处理）。

## ADR-0133 本地音乐拆出艺术家 / 专辑视图，各自记住来源

**背景**：本地音乐只有「全部音乐 / 指定文件夹」两种来源和一张曲目表，833 首里想按人听或按专辑听只能靠搜索。把它们塞进同一个来源记忆里会互相干扰：歌曲列表切到文件夹，艺术家视图跟着变，用户并不知道为什么。

**决定**：

- 顶部一行改为四个可滑动标签：`全部音乐 / 指定文件夹 / 艺术家 / 专辑`。前两个是歌曲列表的两种来源（沿用 `mode`），后两个是独立视图。
- 艺术家 / 专辑视图**各自**持久化来源（`music-library.json` 的 `artistSource` / `albumSource`），并在视图内用两格 `PixelSegmented` 切换，互不影响歌曲列表。
- 控制器新增 `itemsFor(source)` 与 `refreshSource(source)`：只扫某一路来源、只更新那一路缓存，`refresh()` 仍跟随 `mode`；进入视图时如果还没扫过就自动扫一次（未授权显示授权卡）。
- 分组：艺术家按 trim + 忽略大小写归并，缺名字 → 「未知作者」；专辑按 (专辑名, 艺术家) 拆分，缺专辑名 → 「未知专辑」；两者缺标签都落 `#`（排在字母之后），避免「未知专辑」把 W 段塞满。
- 艺术家行 = 封面 + 名字 + 首数 + 右侧 chevron；专辑 = 2 列方形封面 + 名字 + 「艺术家 · N 首」。专辑网格**不插字母小节头**：分组内两两一行会让只有一张专辑的字母留出半个空格，整行填满更重要；索引条仍按「该组第一张所在行」精确跳转。
- 点开进入 `LocalMusicGroupPage`：艺术家给曲目列表，专辑额外有封面头图；两者都有「播放全部」与行内「下一首播放」。
- 新增 `t.icons.album`（默认 `Icons.album`，主题可覆盖）。

**后果**：三个独立的来源记忆（歌曲 / 艺术家 / 专辑）需要每个视图都显示当前来源，否则会被误以为是全局设置——这是视图内两格控件存在的理由。缺点是完整扫描同一份库最多要看三次（每路来源一次），换来的是一处来源变化不会悄悄影响另一处。

## ADR-0134 本地音乐艺术家 / 专辑的来源改成列表选择

**背景**：ADR-0133 给艺术家 / 专辑两个视图各配了一个 `PixelSegmented`，只有「全部 / 文件夹」两格。它只能表达「全部音乐」和「所有已添加文件夹的合集」，一旦加过两个以上文件夹，就**选不到单个文件夹**——想只看 `Music/周杰伦` 做不到。两格控件还把「浏览来源」和「当前视图」混在一行里，读起来像视图切换的第三、第四格。

**决定**：

- 两格控件换成搜索框下方一个 `PixelChoiceChip`（`来源 ｜ ♪ 全部音乐 ⌄`）：图标随来源变（`music` / `folder`），文案就是当前来源，尾部 `expandMore` 表示可下拉。点开走现成的 `showPixelChoiceDialog`（和排序弹窗同一个组件）：第一项 `全部音乐`，后面是每个已添加文件夹；该路缓存已经扫过时在 `detail` 显示「N 首」（不会为了显示数字额外扫盘）。
- 数据模型从「来源模式」换成「来源文件夹」：`music-library.json` 的 `artistSource` / `albumSource` 改为 `artistFolder` / `albumFolder`（存 folder uri，`null` = 全部音乐）。旧文件里的未知键自然忽略，旧值回落成全部音乐。
- 扫描仍然只有两路：选了文件夹就走文件夹那一路（`refreshSource(folders)`，依旧一把扫完全部已添加文件夹），之后**在同一路缓存里按 `item.folder` 前缀过滤**（`itemsInFolder(uri)`）。切换文件夹瞬时完成、不重复扫盘，也不用给 Android 通道加字段。
- 前缀匹配按路径段：`folder == 根名 || folder.startsWith('根名/')`，`Music` 不会误伤 `Music2`。已知限制：两个**显示名相同**的根目录会被合并（SAF 扫描结果只带显示名，不带树 id）；写在这里而不是为它加通道字段。
- 文件夹被移除、或载入时已不在授权列表里 → 该视图回落「全部音乐」。空文件夹的空态文案与「整库没有艺术家 / 专辑」区分开。
- 歌曲列表不动：`mode` / `items` / `refresh()` 语义保持原样（首页本地推荐流读的就是 `items`，不能让视图来源悄悄改窄它）。歌曲列表仍用顶部 `全部音乐 / 指定文件夹` 两个标签。
- `PixelChoiceChip` 增加可选 `trailing`：宽度被父级限住时文案单行省略，无限宽（靠内容撑开）时行为与原来一致，避免破坏既有调用。

**后果**：艺术家 / 专辑的来源从「两种状态」变成「N+1 个选项」，代价是切来源多一次点按；换来的是单个文件夹可选、每个来源能带首数、三个视图的来源控件不再互相冒充。缺标签仍然落 `#`，字母索引与居中气泡不受影响。

## ADR-0135 底部「书签」tab 换成「视频」，书签降级为磁贴与工具卡

**背景**：底部只有五个位置，视频要进来就必须有东西让位。书签是「低频但长期需要」的功能：每次用都要找，但不值得一直占一个 tab。

**决定**：

- 底部改为 `首页 / 视频 / 音乐 / 工具 / 设置`，第 2 个 tab 是视频，图标沿用 `t.icons.movie`；Web 与不支持本地播放的平台整条隐藏（和音乐同规则）。
- 书签改成两个入口：首页一颗**胶囊形磁贴**（`HomeTileShape.pill`，宽 2×1，默认排在音乐后面）与工具页一张卡片。首页磁贴是默认布局的一部分，老用户的布局在 `init()` 合并新默认项时自动补到末尾。
- 书签页加 `showBack` / `onBack`：作为二级页打开时头部多一个返回键，系统返回先按「退出搜索 → 退出批量管理 → 上一级文件夹」的顺序处理，都不适用才关闭页面；`openBookmarksPage` 统一封装这条路由。
- 从其他 App 分享 HTML 书签进来时不再切 tab，而是直接打开书签页路由。

**后果**：底部少一个常驻入口，书签要多一步；换来视频能占一个一级位置。分享导入的落点从「切 tab」变成「压一层路由」，返回即回到原页面，符合「临时看一眼」的心智。

## ADR-0136 视频 = 竖滑剧集流，本地视频按「单集剧」处理

**背景**：要的是红果短剧那种「一屏一部、上下滑换剧、点进去看分集」的形态。而本地视频库只有平铺的文件，没有剧集概念；红果在线源又受签名 / CENC 与仓库「不绕 DRM」规则限制，本轮不能接。

**决定**：

- 推荐流沿用仿汽水音乐的结构：`PageView(Axis.vertical)` 一屏一项，队列保留历史前缀，上滑不循环；首批 9 部，剩 3 补 6（本地小目录剩 1 也补）。
- 引入 `VideoSeries`（剧）+ `VideoEpisodeInfo`（集）两层模型：本地每个文件 = 一部单集剧，`episodes` 只有一条；在线来源接入后同一套播放器直接支持多集，选集面板 ≤1 集时整条隐藏。
- 收藏与最近播放按「剧」记一条（不是按文件），存 `video-collection.json`；续播位置按 `<剧 id>#<集下标>` 存进已有的 `video-progress.json`。
- 来源抽象放在 `capabilities/video_feed/`，注册表里本轮只有 `local`；红果短剧只登记一个 `available: false` 的描述，面板里灰态显示「即将支持」，不写任何网络代码。

**后果**：本地视频在推荐流里是「单集短剧」，用户不会看到假的集数；模型已经为多集留好位，接红果时只改来源与播放地址解析，不动播放器与页面。

## ADR-0137 红果短剧先只留占位：需要用户自建网关，App 不做签名与解密

**背景**：红果短剧的数据与播放地址都在 App 侧签名（6 个签名头 + 设备指纹），片源是 CENC 加密分片，新分集还只有 ByteVC2（H.266）；匿名设备取几次播放地址后上游就返回空响应。可行路径只有用户自建的 `hongguo-web` 网关（Node，零依赖）——它替客户端完成签名、`spade` 取 key、剥 CENC 信令并按 Range 输出 mp4。

**决定**：

- App 不内置任何签名、解密或媒体中转逻辑，也不把红果塞进解析服务：这既违反 `apps/services/AGENTS.md` 的「不绕过登录、付费或 DRM / 媒体字节不中转」，也会把签名维护成本带进客户端。
- 本轮只保留 `VideoFeedSource` 契约与灰态入口；接入时由用户填写自建网关地址与密钥，App 只当普通 HTTP 视频源使用（届时补 `openRemoteVideo` + 本机回环代理透传 Range / 请求头）。
- 解析页对红果分享链接给出「识别到，但还没有接通在线视频源」的明确文案，不假装解析成功。

**后果**：这一版只有本地视频，推荐流不会「刷出新东西」；但边界干净、可随时删掉占位，不会因为上游改签名把客户端拖进维护泥潭。

## ADR-0138 视频只留一套播放器：删掉旧的 `VideoPlayerPage`

**背景**：仓库原来有两套视频播放体验，旧播放器是全屏单条 + 队列 + 亮度 / 音量垂直拖；新需求要的是竖滑流。并存两套会让下载历史、本地视频库、搜索三处入口行为不一致。

**决定**：

- 删除 `features/player/video_player_page.dart`，下载历史、本地视频库、搜索、收藏统一通过 `openVideoSeriesPlayer` 进竖滑播放器（队列就是入口列表）。
- 手势重新分工：上下滑翻页归 `PageView`，单击显隐控件、双击左右 ±10 秒、水平拖进度、长按临时 2x 归页面手势；**取消垂直拖亮度 / 音量**（会和翻页抢手势），亮度 / 音量移到更多面板的滑杆。
- 保留画面比例（适应 / 铺满 / 拉伸）、横屏全屏（锁横屏 + 沉浸式，退出恢复）与文件信息；取消独立队列面板（竖滑本身就是队列）。
- 播放器只保留当前一项的控制器，切页先释放旧的；进度用时间节流写盘而不是周期定时器，避免后台常驻计时器。

**后果**：播放器只有一套实现、一套 golden、一套测试；代价是旧的全屏「队列 + 亮度手势」交互消失，横屏视频靠「横屏全屏」而非自动旋转。

## ADR-0139 视频播放器：推荐流与整剧分离，竖屏三级清屏 + 显式横屏

**背景**：ADR-0138 后只有一套竖滑播放器，下载历史 / 本地视频库 / 搜索 / 收藏把入口列表当竖滑队列，播放页也只有「点击显隐控件 + 更多面板里横屏全屏」。实际使用里推荐流更像红果短剧的刷剧流，而整部剧需要独立的竖屏播放页、三级清屏、分集滑动和显式横屏全屏；两者交互目标不同，混在一个组件里会互相打架。

**决定**：

- **两套竖屏形态共用舞台与会话**：`VideoFeedPlayer` 只给视频 tab 推荐流（一屏一部、上下滑换剧、竖屏控件常驻、单击暂停 / 继续、顶部居中两行「推荐源 / 当前来源」文字按钮、紧凑透明操作列、点标题进整部剧）；`VideoSeriesPlayer` 是其余全部入口的默认播放器（只播选中这一部，同一部剧上下滑切集）。两者共用 `VideoFeedSession`、`VideoPlaybackStage`、进度 / 面板 / 横屏叠层；从推荐流进整剧直接共用会话与控制器，不重载、不双解码。
- **整剧三级清屏**：完整（顶栏 / 右侧收藏分享 / 标题信息 / 进度 / 选集 / 清屏）→ 精简（只留顶栏 / 视频 / 进度 / 选集 / 清屏）→ 全清（只剩视频）；等级 1、2 单击暂停继续，全清单击只弹「退出全屏」并回完整级。等级只在本次整剧页内保留：切集与横屏往返保留，退出 / 重启重置为完整级。系统返回在竖屏任意等级一键退出整剧页。
- **朝向与横屏**：所有视频先锁竖屏 + 沉浸式进入，不按片源自动旋转；用首帧显示宽高比识别横屏片（>1.02），完整 / 精简级画面下方显示「全屏观看」，用户点击才锁横屏。横屏只由退出按钮 / 系统返回退出，不跟手机物理旋转。推荐流进入的横屏上下滑不切剧；整剧进入的横屏上下滑切集并短暂显示「第 N 集」提示（控件保持隐藏）。横屏点击只显隐控件，播放中无操作 3 秒自动隐藏，暂停 / 缓冲 / 拖动 / 面板打开时保持；退出回竖屏原集与原清屏等级。
- **播放与返回**：竖屏上下滑切集首尾不跨剧，保留播放 / 暂停态与清屏等级；多集播完自动下一集（横屏里继续横屏），单集 / 末集停在重播 / 返回。推荐流进入的视频首页带返回键，返回回到推荐流并保留队列 / 位置 / 播放态；推荐流自身按根返回处理。搜索打开时暂停推荐流，关闭后按打开前状态恢复；顶部来源 / 更多面板不中断播放。
- **能力与令牌**：`PlayerSystem` 增加锁竖屏 / 锁横屏 / 恢复默认朝向 / 沉浸式系统栏，页面不再直接调用 `SystemChrome`；新布局全部使用 `ThemeTokens.player` 与既有 `metrics` / `type`，更多面板在整剧页去除重复的清屏 / 横屏入口。

**后果**：推荐流和整剧播放器各自只做一件事，整剧页不再在不同剧之间竖滑；同时多一个三级清屏状态机与两套横屏入口行为（推荐流不切集、整剧切集），测试与 golden 按两种形态分别覆盖。红果在线源仍是占位，未来接入只扩展来源与播放地址解析，不改这两套交互。

## ADR-0140 视频 tab 永远直接落在推荐流，视频首页改为二级页

**背景**：ADR-0139 把推荐流和视频首页做成视频 tab 内可切换的两个表面，并把「上次表面」写进 `video-feed.json`。只要用户点进过视频首页并在首页离开或退出 App，下次进入视频 tab 就会直接落在首页而不是推荐播放流；首页此时没有「从推荐流进入」的上下文，连返回键也不显示，只能再点「开始刷剧」，和音乐 tab「进 tab 就是仿汽水推荐流、音乐库从播放页打开」的操作逻辑不一致。

**决定**：

- 视频 tab 只有推荐流一个根表面，进 tab / 启动永远直接显示 `VideoFeedPlayer`；删除 `VideoSurface` 与 `VideoPrefs.surface`，不再持久化「上次表面」，旧 `video-feed.json` 中的 `surface` 字段读取时直接忽略。
- 视频首页与音乐库一致，改为从推荐流左上角按钮 push 打开的带返回键二级页（`PixelPage` + `VideoHomePage`，二级页标题栏样式），不再作为 tab 内容替换推荐流。
- 打开视频首页时暂停推荐流；点返回键 / 系统返回 / 首页右上角「开始刷剧」都 pop 回推荐流；若打开前正在播放则恢复播放，队列、位置与会话控制器保持不变。
- 返回层级测试补覆盖：首页二级页暂停 / 返回 / 开始刷剧恢复播放、首页无底部 tab 栏、旧版 `video-feed.json` 记录 `surface: home` 时仍直接进推荐流。

**后果**：视频 tab 和音乐 tab 的「tab 根内容 + 二级首页」关系一致，用户不会再被旧偏好困在视频首页；`video-feed.json` 只保留推荐源、倍速、画幅、定时关闭等真正的偏好。

## ADR-0141 视频播放器参考红果：竖屏铺满 + 系统无衬线纯白浮层

**背景**：竖屏视频默认按「适应（contain）」居中显示，手机屏幕比 9:16 更长时上下各留黑边，顶部「推荐源 / 当前来源」与首页 / 搜索按钮正好落在上黑边里，看起来像顶部 tab 把视频画面往下挤；同时播放器浮层沿用全局点阵字体（标题 15px、标签与时间 10–12px），压在亮色视频上看不清，右侧按钮是细线小图标 + 10px 灰小字，进度条跟主题强调色走（截图里是蓝色），与红果短剧的满屏视频 + 纯白大按钮 + 粗白字差距明显。

**决定**：

- **竖屏片默认铺满**：`VideoPrefs.fit` 默认改为 `cover`，视频延伸到顶部控件、底部 tab 栏后面，顶部 / 底部控件真正浮在画面上；`video-feed.json` 升到 v2，旧版 v1 默认的 `contain` 读取时迁移为 `cover`，之后用户在更多面板手动选的「适应 / 铺满 / 拉伸」正常保存生效。横屏片在竖屏页保持 `contain` 完整显示（不裁两侧），继续给「全屏观看」。
- **播放器专属字体与纯白按钮**：`AppPlayerTokens` 新增 `AppPlayerType`（系统无衬线、纯白、带阴影的标题 / 元信息 / 操作标签 / 顶栏 / 标签 / 时间 / HUD / tab 标签样式）与尺寸 / 颜色令牌（图标与触控尺寸、中央播放三角、遮罩高度、标签底、图标阴影、纯白已播进度与滑块、视频 tab 未选中色）。顶部两行来源按钮放大加粗；右侧操作列改为 32px 纯白实心大图标（实心心形 / 实心分享 / 更多）+ 13sp 半粗纯白标签，触控区 60px；中央播放键改为纯白实心播放三角（去掉深色圆底和描边）；进度条统一纯白（轨道半透明白），不跟主题强调色；视频 tab 底栏改用播放器纯白字体 / 图标与底部渐变托底。
- **只影响视频浮层**：其他页面继续沿用全局点阵字体与主题色；更多面板 / 选集面板等仍跟随 App 主题。顶部遮罩覆盖状态栏与顶栏，底部遮罩覆盖标题、元信息、进度与 tab 栏；竖屏遮罩用 `Positioned` 贴边避免矮窗口溢出。
- **验证**：更新视频推荐流 / 更多面板 / 整剧完整 / 精简 / 全清 / 横屏 golden，补画幅迁移单测与铺满 / 横屏完整 / 纯白字体与实心按钮断言，更新文档与主题令牌说明。

**后果**：竖屏视频不再出现顶部黑边把画面挤下去，浮层文字和按钮在亮色画面上也清晰可读，视觉与红果短剧一致；代价是竖屏 9:16 视频在更长屏幕上会裁掉左右少量边缘（用户仍可在更多面板改回「适应」），且播放器浮层字体不再跟随全局点阵主题。

## ADR-0142 视频播放器图标修正与可交互进度条（长按预览）

**背景**：竖屏转横屏沿用通用四角全屏图标、横屏退出仍是退出全屏图标；三级清屏在完整级与精简级使用同一个「清屏」图标，看不出再点会进入哪一级；播完与暂停都复用 `replay_10` 字形，看起来像「后退 10 秒」，且会话的 `_completed` 在重播 / 跳转后没有重置，暂停时也会卡在重播图标。进度条竖屏只能看不能点，横屏拖动只更新松手才 seek，缺少点击跳转与长按预览。

**决定**：

- **图标**：竖屏横屏片的「全屏观看」保留胶囊与文字，左侧改为自定义绘制的竖屏手机 + 小横屏图标（`VideoGlyphKind.fullscreenPortrait`）；横屏左上退出按钮改为左箭头返回（`arrowBack`，语义「返回」）。清屏按钮两态使用递进矢量图标：完整级是屏幕框内带顶 / 底 / 侧栏示意，精简级是空心四角（`clearToLean` / `clearToClean`）；颜色 / 尺寸 / 阴影来自 `player` 令牌，形状固定在代码中（见 `theme-rules.md` 不可主题化清单）。
- **播放状态图标**：新增 `ThemeTokens.icons.replay`（`Icons.replay`）；暂停显示纯白实心播放三角，播完显示环形重播箭头。`VideoFeedSession.togglePlay` 重播与 `seek` 会清掉 `_completed`，修复暂停后仍显示重播图标的问题。
- **进度条交互**：三处共用 `VideoSeekBar`（竖屏推荐流底部、竖屏整剧底部、横屏底栏）：点击跳到对应时间并开始播放；直接横向拖动时目标滑块 / 高亮区间实时跟手、松手才 seek；长按约 300ms 进入预览态，进度条放大（轨道 16、竖向胶囊滑块、当前位置细标记）并显示 `目标时间 / 总时长` 与视频原始比例的预览小图，当前路径白色 / 当前到目标的高亮区间 `seekRange` / 未播放轨道三段明显区分。长按与拖动期间暂停并临时隐藏其它播放器浮层（保持布局不跳动），松手 seek 后恢复拖动前的播放状态（原本暂停则停在目标帧）；短按始终开始播放。进度条自己消费点击 / 拖动 / 长按手势，画面其它区域保留左右拖、双击 ±10 秒、长按 2x。
- **预览抽帧**：`MediaPlaybackController.loadVideoFrame` 由 `playback_io.dart` 经 `chengyu/video_frames` 原生 `VideoFrameChannel` 调 Android `MediaMetadataRetriever.getScaledFrameAtTime` 抽帧（2 秒超时），页面按 500ms 分桶缓存最多 24 帧、串行节流并保留上一帧直到新帧返回；抽帧失败 / 非 Android / 远程源显示带电影图标的深色占位卡片，不阻塞拖动。
- **验证**：新增推荐流全屏图标 / 横屏返回 / 播完重播与暂停图标 / 进度条点击 / 拖动 / 长按预览与暂停恢复测试，整剧清屏递进图标与进度条测试，`VideoFeedSession` completed 清理测试，主题 token 与 `playerSeekRange` 覆盖测试；更新视频相关 golden 并新增横屏片全屏按钮与整剧长按预览 golden。

**后果**：播放器进度条有了与参考截图一致的长按预览与清晰图标反馈，暂停 / 播完状态不再混淆；代价是界面层隐藏其它浮层时需要保持布局（`Opacity` / `IgnorePointer`）避免进度条跳动，抽帧在长按拖动时占用少量原生解码线程，失败自动退回占位。

## ADR-0143 竖屏整剧画面裁切、全屏级改版与长按进度条相对滑动

**背景**：竖屏整剧在完整 / 精简级仍把视频铺到整个屏幕底部，进度条与「选集 + 清屏」大操作行压在画面上，底栏留白过多；返回箭头行及状态栏背后仍能触发暂停与滑动等视频手势。第二次清屏后的全清级只有暗层和「退出全屏」提示，不能像全屏播放器一样看完整画面并随时唤出控件。完整级清屏图标与其他状态区分不明显。长按进度条会立刻把目标位置跳到手指按下的地方，而不是由之后的左右滑动控制。

**决定**：

- **范围**：竖屏画面裁切、紧凑底栏与全屏级改版只作用于 `VideoSeriesPlayer`（竖屏整剧）；推荐流保持一屏一部布局。进度条的长按修正作用于共用的 `VideoSeekBar`（推荐流、竖屏整剧、横屏叠层）。
- **完整 / 精简级画面与手势**：视频画面从屏幕最顶端（状态栏与返回箭头行背后）铺到进度条触控带下沿，进度条以下的紧凑操作行区域不显示视频。顶栏整行（含 `SafeArea` 状态栏区域）用不穿透的 `Listener` 拦截触摸，不触发暂停 / 播放、上下滑切集、双击 ±10 秒、长按 2x 或画面横向拖 HUD；只有进度条上方到顶栏下沿的画面区域响应视频手势（进度条自己消费手势）。顶栏遮罩仍在画面之上。
- **紧凑底栏**：进度条以下只留一行 `compactBarHeight`（默认 44dp）操作行：多集时左侧是紧凑的选集小胶囊，右侧是纯图标按钮，底部只留系统手势安全区，去掉原来的大按钮高度与外边距。完整级清屏图标改为精简级同款空心四角，再在四角内顶部 / 底部各画一根居中短横线（不接左右边框）；精简级保持纯空心四角。
- **全屏级**：第二次清屏后去掉暗层与「退出全屏」提示，视频铺满整屏。进入时控件立即隐藏；原本暂停或已播完时中央直接保留播放 / 重播键。点画面空白处只切换控件显隐，不直接暂停：显示时包含顶栏、进度条、紧凑底栏（选集小胶囊 + 右下角主题 `fullscreenExit` 纯图标）与中央播放 / 暂停键。点中央键切换播放 / 暂停；播放中控件显示后约 3 秒自动隐藏，暂停、缓冲、拖动进度条或面板打开时不自动隐藏，恢复播放后重新计时；暂停时手动隐藏控件仍保留中央播放键。全屏级保留上下滑切集、双击 ±10 秒、长按 2x；控件显示时顶栏与底栏区域拦截视频手势。右下角退出全屏按钮回到精简级（不是完整级）；系统返回键保持任意等级一键退出整剧页。
- **长按进度条**：长按约 300ms 只进入当前播放位置的预览并暂停，不再把目标跳到手指落点；之后只有左右滑动才改变目标，按相对长按起点的水平位移折算（满一条进度条宽度对应整部时长，左退右进，3dp 死区，夹在首尾）。长按 / 拖动期间继续隐藏其它浮层；松手时若目标从未改变（或回到当前进度）则不调用 `seek`，直接退出预览并恢复原播放态；目标改变则只提交一次 seek，原本播放继续、原本暂停停在目标帧。点击跳转与未长按的直接横向拖动保持原样（绝对跟手）。
- **验证**：新增完整 / 精简级画面裁切与顶栏拦截手势测试、紧凑底栏高度断言、全屏级立即隐藏 / 中央播放键 / 点按切换 / 3 秒自动隐藏 / 暂停保持 / 退出回精简级测试、竖屏与横屏进度条长按不跳转 / 未滑动不提交 / 相对滑动提交测试；更新 `video_series_full` / `lean` / `clean` / `scrub` golden，新增 `video_series_clean_controls` golden；`music_theme_test` 增加紧凑底栏高度断言。

**后果**：竖屏整剧的显示画面更大且底栏不再大片留白，顶栏区域不再误触视频操作，全屏级成为可切换控件的全屏播放器；长按预览的初始目标与当前播放位置一致，需要左右滑动选择目标。代价是全屏级需单独维护控件显隐状态与自动隐藏计时，长按初始需要再滑一段距离才能到达目标进度。

## ADR-0144 推荐流画面止于底部栏、满宽无时间进度条与清屏闭环修正

**背景**：竖屏推荐流仍把视频铺到 App 底部栏背后，底部栏只是透明叠层；进度条为右侧操作列让出宽度，又在下方显示时间行，与红果短剧的「底部栏以上视频 + 紧贴底栏的满宽进度条」差距明显。整剧完整 / 精简级的视频底边只对齐进度条触控带下沿，进度条视觉轨道与滑块下方还残留一条视频画面。三级清屏在退出全屏后回到精简级，之后只能在精简与全屏之间切换，完整级只在首次进入时出现，精简图标不再回到循环里。

**决定**：

- **推荐流画面区域**：竖屏推荐流的视频画面从屏幕顶部铺到 App 底部栏上沿，不再铺到底部栏背后；底部两个角使用 `AppPlayerTokens.feedCornerRadius`（默认 16dp）圆角。App 底部栏独立显示在视频区域外，保持当前播放器白色文字 / 图标与不透明背景。视频区域高度扣掉 `bottomInset`，手势只在该区域响应；横屏全屏仍铺满整屏。
- **推荐流进度条**：进度条的触控带贴住视频区域底部（视觉轨道距底边约 `(seekTouchHeight - seekThumbSize) / 2`）；平时不显示「当前时间 / 总时长」时间行，只保留长按预览内部的目标时间 / 总时长；进度条横向铺到接近屏幕全宽（左右只留 `metrics.sm` 安全边距），不再为右侧操作列让宽。
- **推荐流底部信息**：标题、副标题、多集标签、「上滑看下一个」轻提示全部放在进度条上方；「上滑看下一个」提到标题上方的小字提示。右侧操作列与「全屏观看」按钮按新的视频区域重算位置。
- **整剧画面裁切**：完整 / 精简级视频底边对齐进度条视觉区域最下沿（含普通圆形滑块外沿），进度条触控带在视觉轨道下方的留白归入进度条以下的纯色紧凑操作区，不再透出视频。
- **清屏闭环**：退出全屏按钮回到完整级，形成 `完整 → 精简 → 全屏 → 完整` 循环；每次循环都会重新经过精简级与精简图标。等级 1 / 2 单击暂停继续、全屏级点画面切换控件、系统返回一键退出整剧页保持不变。
- **验证**：更新推荐流与整剧布局 / 交互测试，增加底部栏上沿几何、进度条满宽无时间、圆角与提示位置断言，增加 AppShell 视频 tab 画面止于底部栏上沿断言；更新视频 golden，新增 `video_feed_tab_bar.png`。

**后果**：推荐流的视频与进度条观感更接近红果短剧，底部栏不再遮住画面；整剧画面与进度条底部严格对齐，清屏可以完整循环。代价是底部栏占去一部分视频高度，画面比之前略矮；长按预览时间仍保留，但平时不再直接显示时间读数。

## ADR-0145 播放器更多面板选项化、清晰度骨架与进度条强调色

**背景**：视频播放器更多面板的倍速是带图标、会换行的 chip，和红果短剧的单行分段选项差距明显；没有清晰度入口，接入在线源后无法切档；竖屏整剧已经有三档清屏，但更多面板里没有入口。进度条已播放段沿用纯白，长按目标区间也是灰白，和用户主题强调色脱节。

**决定**：

- **统一分段选项**：倍速 / 清晰度 / 清屏播放改为单行分段选项（整体浅色槽底、无重复图标、放不下横向滑动）。选中项使用实心 `colors.accent` 底 + `colors.onAccent` 文字，未选中使用面板底色与正文 / 禁用色。
- **倍速**：档位扩为 `0.5x / 0.75x / 1x / 1.25x / 1.5x / 2x / 3x`，选择立即作用到当前播放器并写回 `video-feed.json`，保留原 0.5x。
- **清晰度骨架**：新增 `VideoQualityOption` 与 `VideoSeries.qualities`；面板固定展示 `360P / 480P / 540P / 720P / 1080P`，按视频短边匹配当前档；来源只有一档时其余档位灰显不可点，分辨率未知显示「原画」。本轮只做 UI 与模型，`onQualitySelected` 留给在线源接入后的切档重载，不写全局偏好。
- **清屏播放**：只在竖屏整剧更多面板显示 `完整 / 精简 / 全屏` 三档，当前等级选中，点选后关闭面板并立即应用；推荐流没有清屏等级，不显示；横屏面板也不显示。
- **进度条强调色**：视频进度条已播放段与长按目标区间改用 `colors.accent`，滑块保持 `player.thumb` 纯白，轨道保持半透明白；推荐流、竖屏整剧与横屏共用。
- **验证**：更新倍速 / 清晰度 / 清屏交互与不可选档位测试，新增整剧更多面板 golden，更新视频 golden 与进度条强调色断言；同步架构、能力、主题与测试文档，版本 `1.0.136+137`。

**后果**：播放器更多面板在同一行内可快速切换，主题强调色同时作用于选中态与播放进度；清晰度入口已为在线源准备好数据模型，但本地单档暂时只能看不能切。代价是倍速增加到七档后需要横向滑动，面板多两行。

## ADR-0146 播放页信息收敛与全屏观看图标重画

**背景**：竖屏整剧顶栏的剧名在单集时占位、多集时同底部剧名重复；进度条上方剧名可折两行并可能压到右侧操作列；倍速已整合进更多面板但竖屏顶栏与横屏底栏仍各留一个快捷按钮；横屏片的「全屏观看」图标右侧框竖直居中，与参考的红果短剧底部横屏角形态不符。

**决定**：

- **竖屏整剧顶栏**：返回箭头右侧不再显示剧名；多集（选集数 ≥ 2）只显示 `第 N 集`，单集留空。横屏顶栏保持现状（返回箭头、剧名与多集时的 `第 N 集`）。
- **进度条上方标题**：推荐流与竖屏整剧底部剧名限制为一行并用省略号截断；右侧按 `player.actionTouchSize` 再留出间距，避免覆盖推荐流 / 整剧的右侧操作列；推荐流标题后的进入整剧箭头保留并紧跟截断后的标题。
- **移除倍速快捷按钮**：删除竖屏整剧顶栏与横屏叠层（推荐流 / 整剧共用）的倍速按钮及非 `1x` 文字；倍速只在「更多」面板查看和修改，长按临时 `2x` 的居中提示保留。
- **全屏观看图标**：`VideoGlyphKind.fullscreenPortrait` 重画为左侧竖直手机轮廓 + 右侧圆角 `]` 形框，右框从竖直居中下沉到手机下半部、底边接近手机底部；推荐流与竖屏整剧的「全屏观看」共用。
- **验证**：新增推荐流 / 整剧长标题单行与避让断言、竖屏顶栏多集 / 单集断言、竖屏与横屏无倍速按钮断言；更新视频与整剧 golden，补充架构、能力与测试文档，版本 `1.0.137+138`。

**后果**：播放页信息更精简，单集竖屏顶栏不再出现重复标题，长标题不会压到右侧按钮；倍速入口只保留在更多面板，减少重复控件；「全屏观看」图标与参考形态一致。

## ADR-0147 文档分层与超长文件拆分

**背景**：`AGENTS.md` 的「当前状态」累积成 33 KB 单行，`capabilities.md` 将精简矩阵与详细说明混在一起并因长表格单元格膨胀到 200 KB 以上，`testing.md` 与 `architecture.md` 也出现数 KB 单行；每次任务加载入口文档成本高，局部更新容易重复或过时。

**决定**：

- `AGENTS.md` 只保留硬约束、平台边界、依赖、结构、命令、交付与文档入口，功能细节移到领域文档；新增 `docs/README.md` 作为索引与写作规则，`docs/status.md` 只记录当前状态与待做。
- 视频规则集中到 `docs/video.md`；`docs/architecture.md` 只保留架构位置并链接过去。
- 能力文档拆为 `docs/capabilities.md` 精简矩阵，加上 `capabilities/` 下的媒体、音乐、音乐平台、账号、系统与接口详情。
- 测试清单拆为 `docs/testing/` 的核心、媒体、音乐、在线源与账号库文件；`docs/testing.md` 保留测试层次、Golden、CI 与真机验收。
- 文档规则：单一事实来源、入口精简、按主题拆文件、禁止超长单行与巨型表格单元格；状态更新替换旧描述，不写变更日志。

**后果**：入口文档显著缩短，AI 可按任务只读相关领域文档；视频、能力与测试细节更容易维护。代价是文档数量增加，跨文档链接需要在后续更新时保持一致。
