# ADR · 项目、依赖、解析方向、命名与文档

返回 [`../decisions.md`](../decisions.md) 索引。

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

---

## ADR-0002 解析用 flutter_js，不用 WebView

> 已被 ADR-0028 取代：Flutter 客户端解析器改为 Dart 实现，不再使用 `flutter_js` / parse bundle。

**背景**
现有的 parse bundle 是 100 KB 的 IIFE，被设计成「只依赖注入的 `MediaHost`」。实测它不使用 `fetch`、定时器、`crypto`、`Buffer`、`TextEncoder`，只用到 `URL` 与 `signal.aborted`。用 WebView 跑它需要额外背一个 Chromium/WebKit 渲染栈，
体积和内存都不划算，也违背「不用 WebView」的约束。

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

---

## ADR-0006 任务用 JSON 落盘 + 原生前台服务，不引通知插件

**背景**：Phase 2 需要「离开页面 / 锁屏继续下载、完成后通知、重启恢复」。

**选择**：

- 未结束任务写 `<support>/tasks.json`，启动时把 `downloading` 转成 `paused`，让用户继续；不静默续跑
- 临时目录按 `<taskId>` 隔离，启动时清理不属于任何已恢复任务的目录
- Android 用 Kotlin `DownloadService` + `Notification.Builder` 直接实现前台服务与通知，Dart 通过 `chengyu/notify` 驱动
- 不引入 `flutter_local_notifications`：只需要一条下载通知，原生实现更可控、无额外插件体积

**代价**：iOS / Web 需要各自实现通知；目前走无操作桩。
---

## ADR-0028 客户端解析器从 JS 迁移为 Dart

**背景**：原架构让 Android / iOS 通过 `flutter_js` 运行 `media-resolver` 构建的 parse bundle，以复用服务端 TypeScript 解析器。实际运行中这带来 `flutter_js` 原生库、QuickJS shim、Dart↔JS 异步桥、Node / QuickJS / JSC
多运行时语义差异和只能真机验证的限制；客户端解析源码规模可控（三平台适配器与共享逻辑约 4,700 行 TypeScript），改为 Dart 后可以与 Flutter 其余代码一起测试、调试并在 Android / iOS 间统一。

**决定**：

- Flutter Android / iOS 在 `lib/capabilities/parse/src/` 用纯 Dart 重写三平台解析器、文件名 / 命名 / `MediaPlan` 映射、直链探测与第三方回退；通过 `ParseHost` / `ParseTransport` 注入网络、hash、状态与凭据，纯解析文件不 import
  `dart:io`
- 移除 `flutter_js` 依赖、`assets/js` 的 parse bundle / shim / 宿主桥、QuickJS 检查脚本与 `quickjs` CI job；设置页自检改为 Dart 解析器、固定样本解析链路与 ffmpeg 三段
- 服务端 `apps/services/media-resolver` 继续保留 TypeScript 解析器，服务 Node / 云端 / 旧 Web；两侧以固定样本、错误码和 `MediaPlan` 契约对齐，平台改版时同步修改
- Web 仍受 CORS 限制，Phase 7 走同源 `/api/direct`，不加载本地 Dart 解析器

**后果**：

- 客户端不再依赖 JS 引擎与异步桥，APK 去掉 `flutter_js` 原生库与约 106 KB parse bundle 资源，解析 bug 可以用 `flutter test` 直接复现
- 解析实现变为 TypeScript（服务端）+ Dart（客户端）两份，需要固定样本与测试防漂移；新增平台或平台改版要同步两边
- `apps/flutter/docs/plan.md`、`architecture.md`、`capabilities.md`、`testing.md` 与仓库/子项目 `AGENTS.md` 同步更新

---

## ADR-0046 书签多选与 HTML 分享导入

**背景**：Android 不允许普通应用读取其他浏览器 App 的私有书签数据，也没有统一的系统书签接口；书签页原先只能通过系统文件选择器导入单个浏览器导出的 HTML。每次从不同浏览器导出后都要回到成屿手动找文件，导入入口也缺少多文件汇总。

**决定**：

- 在 `chengyu/files` 增加可选能力 `MultiFilePicker.pickFiles` 与 `SharedFileSource.takeSharedFiles`，返回带文件名与读取错误的 `PickedFile`；现有 `pickFile` 保持不变，不支持多选的平台退回单选
- Android 多选复用 `ACTION_OPEN_DOCUMENT` + `EXTRA_ALLOW_MULTIPLE`，从 `ClipData` / `data` 提取 URI；单批最多 20 个文件、批量合计 16 MB，单文件读取失败或超限只标记该文件失败，不阻断其他文件
- 成屿注册为 `text/html` / `application/xhtml+xml` 的 `ACTION_SEND` 与 `ACTION_SEND_MULTIPLE` 分享目标，只接收 `content://` 临时授权 URI，不注册为 HTML 打开方式；`MainActivity` 在冷启动和 `onNewIntent` 时暂存 URI，由
  `takeSharedFiles` 消费一次，Flutter 在书签加载完成与 App 回到前台时拉取
- 书签导入新增批量汇总：逐个文件解码并调用 `BookmarkStore.importHtml`，跨文件继续按同名文件夹合并、重复书签跳过，单个失败不影响其他文件；单文件成功沿用原有轻提示，多文件 / 有失败文件时弹「导入结果」列出新增、重复与失败文件名，分享导入始终弹结果（全部失败为「导入失败」）
- 不新增存储权限，不读取其他 App 私有目录；不引入 WebView / HTML 渲染，导入仍只解析 Netscape HTML 数据
- 同步更新通道契约、单元 / Widget 测试与文档

**后果**：用户可以一次选择多个浏览器导出的 HTML，或在文件管理器把 HTML 直接分享到成屿并看到汇总结果；受 Android 沙箱限制，仍然需要浏览器自身支持导出 HTML，不能静默抓取所有浏览器书签。
---

## ADR-0047 书签「更多」菜单改为锚定浮层

**背景**：书签页顶部的「更多」（导入 / 导出 / 回收站）和每条书签 / 文件夹行尾的「更多操作」都使用底部动作表，菜单从屏幕底部弹出，离触发按钮远，操作时需要来回移动视线和手指。

**决定**：

- 在 `lib/ui/components/pixel_popover.dart` 新增 `PixelPopoverAction` 与 `showPixelPopoverMenu`，基于 `PixelPanel` 与 `showPixelPopover` 复用主题 token、透明遮罩、上下自动翻转、安全区夹取、`popoverOpen` /
  `popoverClose` 动效与减少动画行为
- `PixelHeaderAction` 增加可选 `anchorKey`，用 `KeyedSubtree` 包住对应图标按钮作为锚点；书签页顶部「更多」绑定固定锚点
- 书签页顶部「更多」与单条书签 / 文件夹行尾「更多操作」改用 `showPixelPopoverMenu`，锚点为当前按钮；搜索结果行同样生效，靠近底部的条目自动向上翻转
- 菜单行样式沿用动作表的图标 / 文字 / 危险色与间距；点菜单项后先关闭浮层再执行原动作；点外部或返回关闭浮层
- 书签页内所有「更多」相关菜单统一改为锚定浮层：顶部「更多」、单条书签 / 文件夹行尾「更多操作」，以及「导入 HTML 书签」后的「粘贴 HTML / 选择 HTML 文件」来源选择（同样锚定顶部「更多」按钮）；其他页面的底部动作表不变
- 同步更新组件 Widget 测试与文档

**后果**：书签页的更多菜单与导入来源选择都紧邻触发按钮出现，减少视线与手指移动；新增锚定菜单组件可供后续其他「更多」菜单复用。
---

## ADR-0048 书签目录返回与全局二次返回回桌面

**背景**：安卓系统返回手势 / 返回键在书签子文件夹里会直接退出应用或落到上一层，无法回到上一级目录；在四个底部标签的根页面误触一次返回也会立刻离开应用。

**决定**：

- `BookmarksPageState.handleSystemBack` 按优先级处理返回：关闭搜索 → 退出批量管理 → 返回上一级文件夹；已在书签根目录时返回 false 交给外层
- `AppShell` 用单个 `PopScope` 统一分发系统返回：抽屉打开先关抽屉 → 书签标签交给 `BookmarksPageState` → 根页面二次返回确认；浮层、对话框与设置子页由各自路由先消费返回
- 新增系统能力 `SystemNavigation`：Android 实现 `supportsDoubleBackToHome = true`，`moveToBackground` 通过 `chengyu/app` 调用 `Activity.moveTaskToBack(true)` 把任务切到后台（不结束进程、不丢页面状态）；Web / iOS
  使用不支持实现并保持系统默认返回
- Android 根页面第一次系统返回在屏幕中间弹出复用轻提示「再返回一次回到桌面」并进入 2 秒确认窗口；窗口内第二次返回才切到后台；触碰屏幕会立即收起提示并取消本次确认（下一次返回重新提示），超时、切换底部标签、打开抽屉、路线离开根页面或前后台变化也会重置确认并收起提示
- 仅 Android 启用根页面返回拦截，避免影响 Web 浏览器后退；`dismissPixelToast` 支持在取消确认时立即收起轻提示；`showPixelToast` 新增 `PixelToastPlacement.bottom / center`，返回确认使用居中落点，其他轻提示保持原回落规则
- 同步更新原生通道契约、Widget 测试与文档

**后果**：安卓系统返回手势可逐级退出书签目录，所有底部标签在根页面都需要连续两次返回才离开应用，减少误触；第二次返回只是切到后台，返回应用时仍停留在原页面和状态。
---

## ADR-0049 应用显示名改为「成屿」，默认下载目录改为拼音 `chengyu`

**背景**：应用原显示名与仓库代号都是通用名称，缺少辨识度，也与开发者的个人名字没有联系；默认下载目录使用中文通用名，与新显示名不一致。

**决定**：

- 对外显示名统一为「成屿」：`MaterialApp.title`、Android launcher / 分享目标 `android:label`、iOS `CFBundleDisplayName`、Web `<title>` / `apple-mobile-web-app-title` / PWA manifest 的 `name` 与
  `short_name`，以及主题 AI 提示词和 JSON 示例中的应用名；pubspec / Web 描述同步更新
- 默认下载目录改为拼音 `chengyu`（Android 为 `Download/chengyu/`，iOS 计划为 `「文件」App/chengyu/`）；当时在读取旧默认目录时做过静默迁移，并保留过旧临时目录兼容清理，这些兼容逻辑已由 ADR-0054 移除
- 内部标识当时暂保持不变（Dart 包名、applicationId、原生通道、数据库、主题格式标识、临时目录与既有签名），这些旧标识已由 ADR-0054 全部改为 `chengyu` 命名
- 本轮不更换桌面图标（后续图标设计见 ADR-0050）；同步更新测试与 Flutter 文档

**后果**：桌面与系统分享入口显示新名字「成屿」，默认下载路径变为纯英文 `Download/chengyu/`；旧安装可直接覆盖升级，旧设置与旧下载不丢失，后续改名只需要改显示层与文案。
---

## ADR-0050 应用图标改为「小岛播放键」

**背景**：应用改名为「成屿」后仍使用 Flutter 模板默认图标，既不能体现「屿」，也不体现影音与多工具收纳能力；需要一套统一的品牌图标并覆盖各平台启动器与 PWA。

**决定**：

- 主图标采用「小岛播放键」：深海蓝绿径向渐变底（`#1D5E67 → #082228`），奶油色层叠台地与浅沙色阶梯岛体（带克制的切角 / 像素阶梯），岛心珊瑚橙圆角播放三角，右上珊瑚色圆日兼硬币意象，底部两道浅青海浪线（`#54B9B1` / `#2F8587`）；不放文字或更多功能小图标，图标为固定品牌视觉，不随主题切换
- Android：替换各密度 `ic_launcher.png`，新增 `mipmap-anydpi-v26/ic_launcher.xml`（背景、前景、单色）及对应密度的 `ic_launcher_background` / `ic_launcher_foreground` / `ic_launcher_monochrome`；前景与单色内容按
  108dp 画布中央 72dp 可视区留安全边距，单色层保留岛屿、海浪、圆日并以透明镂空播放三角
- iOS：替换 `AppIcon.appiconset` 全部尺寸，不透明无 alpha；Web / PWA：替换 favicon、192 / 512 普通与 maskable 图标，`manifest.json` 的默认蓝色 `theme_color` / `background_color` 改为品牌海色 `#0E3A42` / `#0A2930`
- 不改包名、签名、显示名、下载目录与业务代码；同步更新文档；预览图交付到 `Download/OpenCode/`

**后果**：桌面、系统分享选择器与 PWA 安装入口都显示统一的「成屿」品牌图标；小尺寸下仍能辨认小岛、播放三角与海浪，Android 13+ 支持单色主题图标。
---

## ADR-0051 清理旧内部命名并迁移到 `chengyu` 根目录

**背景**：应用显示名与默认下载目录已改为「成屿」/ `chengyu`（ADR-0049），但 Dart 包名、类名、原生通道、主题格式标识、monorepo 包名、旧 Web 显示文案与本地根目录仍沿用旧名，与新名称不一致。

**决定**：

- Flutter：Dart 包名改为 `chengyu_app`，应用根组件改为 `ChengyuApp`；原生通道改为 `chengyu/files`、`chengyu/notify`、`chengyu/vault`、`chengyu/ffmpeg`、`chengyu/app`（Dart、Kotlin、通道契约测试与文档同步）；主题 JSON 写出
  `chengyu-theme`，当时继续兼容读取旧主题格式（兼容逻辑已由 ADR-0054 移除），仓库内置 `.tooltheme` 与新导出统一写 `chengyu-theme`；普通测试夹具中的旧名一并清理
- Monorepo：根包名改为 `chengyu`，工作区 scope 改为 `@chengyu/*`；原共享核心包迁移为 `packages/core`（`@chengyu/core`），同步脚本、import、lockfile 与文档；服务端解析 bundle 检查全局名改为 `ChengyuParse`；`MediaPlan` schema 的
  `$id` 改为 `https://chengyu.local/schema/media-plan.schema.json`
- 冻结旧 Web：显示文案、页面标题与 manifest 名称改为「成屿」，包名改为 `chengyu-web`，`CACHE_NAME` 升至 `chengyu-v8`；localStorage 键、线上地址、Cloudflare Pages / Render 项目名与部署配置保持不动
- 本地工作目录直接移动到 `/root/projects/chengyu`（不保留旧目录）；推送前旧版本保留在 GitHub 历史与备份分支中
- 兼容保留：当时保留的旧 Android / iOS 包名、Kotlin 包路径、侧载签名、数据库、保险库、下载目录迁移、旧临时目录清理、`.tbx-` / `.tooltheme`、旧主题格式读取、会话 Cookie、旧 Web 存储键、Pages / Render 地址与项目名及 APK 交付命名；除 `.tbx-` / `.tooltheme`
  与侧载签名外，其余旧标识与兼容逻辑均已由 ADR-0054 改名或移除
- GitHub 仓库迁移到 `ZhouShucheng/chengyu`，旧版本保留在 GitHub 历史与备份分支中；新仓库的 `main` 与 `feat/flutter-rewrite` 同步最新代码

**后果**：覆盖安装、历史数据、旧主题包、旧 Web 本地数据与线上入口继续保持兼容；代码、主题格式、文档与本地根目录统一到「成屿」/ `chengyu`。ADR-0049 中关于内部标识保持不变的约定由本 ADR 更新，兼容项以上述保留清单为准。
---

## ADR-0052 用 Flutter Web 重写旧 Vue Web，客户端收敛为纯 Flutter

**背景**：旧 Vue Web（`apps/web`）与 Android Flutter 客户端是两套独立前端；用户希望仓库只长期保留一套客户端代码，Web 端由 `apps/flutter` 直接构建，交互、页面与主题以 Android Flutter 版为基准，而不是继续维护旧 Vue 页面。浏览器直连平台分享页 / 接口会被 CORS 拦截，Web
解析仍需同源 `/api/direct`；旧 Web 已积累的账号 Cookie、书签、主题模式等本地数据与线上入口也需要平滑衔接。

**决定**：

- **单一 Flutter 客户端**：Web 作为 `apps/flutter` 的 Flutter Web 构建复用同一套页面、主题、书签 / JSON / 设置 / 账号逻辑与 `lib/capabilities/` 接口；平台差异只加在能力层的条件导出实现里，`features` / `core` 不做平台判断。旧 Vue Web 暂留仓库并冻结，
  仅作为旧 localStorage 键参考、线上回滚与切换前备份，新功能与修复只进 Flutter。
- **Web 解析**：新增 `DirectApiParseEngine`（`parse_engine_web.dart` + 纯 Dart `direct_plan.dart`）调用同源 `POST /api/direct`，请求带同源 Cookie（首版曾兼容旧本地 Token 键，已由 ADR-0054 移除），响应 `DirectResult`
  映射为现有 `MediaPlan`；错误码、超时、取消语义与 Android 一致。不加载本地 Dart 解析器、不引入 WebView 或本地 JS 解析引擎。
- **Web 持久化**：`WebAppFiles` 提供虚拟 `/app/...` 路径，实现 `AppFiles` / `BinaryAppFiles` / `DownloadStorage` / `MultiFilePicker` / `SharedFileSource`；优先 OPFS，浏览器不支持或无权限时回退 IndexedDB，再回退会话内存。

  设置、书签、回收站、JSON 草稿、主题状态 / `.tooltheme` / 字体背景资源、任务与解析历史都走同一虚拟文件层；主题字体与二进制继续存文件而不塞进 SQLite。首版不引入 `sqflite_common_ffi_web`，`LocalDatabase` 在 Web 继续返回 null，解析 / 下载历史使用现有 JSON
  sink（`parse-history.json` / `media-history.json`）。

- **旧 Web 数据迁移**：首版曾在首次启动读取旧 localStorage 键并转换为 Flutter 虚拟文件格式（`addDate` / `lastModified` 转换为 `createdAt` / `updatedAt`，旧键保留，迁移标记为 `chengyu:legacy-migration-v1`）；该兼容逻辑已由 ADR-0054
  移除，新 Pages 站点为独立 origin，不承接旧站数据。
- **Web 下载**：新增 `BrowserDownloader` 能力。Web 上隐藏后台下载任务入口，点击「开始下载」直接由浏览器处理：有 `fetchUrl` 且大小不超过 64 MB 的资源 fetch 成 Blob 后 `<a download>` 保存；已知 / 实际超过 64 MB 或只有 `url`
  的资源新标签打开（`rel=noreferrer noopener`）；抖音 play 地址没有 CORS 时先请求同源 `/api/edge-redirect` 跟一次 302；多张可跨域图片支持打包 ZIP；结果卡标注「将打开链接」与不可保存原因，并在保存中禁用按钮。设置页隐藏下载并发 / 下载目录并说明直接保存；不提供后台下载、暂停续传、合流 /
  抽轨、通知或文件夹选择。
- **Web 账号与同步**：新增 `CookieSyncApi` 使用同源 `fetch` + `credentials: include`、`client: 'web'`，不把 Token 写入 localStorage / OPFS；`SyncApi` 增加 `supported` / `cookieSession` /
  `defaultBaseUrl` / `restoreSession`，`AccountStore` 支持 Cookie 会话恢复与跳过保险库持久化，登录框在 Cookie 平台隐藏服务地址；同源注册 / 登录仍由服务端设置 HttpOnly 会话 Cookie（现为 `chengyu_sid`）。平台 Cookie 与第三方密钥仍只存原生保险库，Web
  隐藏相关录入并禁用 Cookie 同步。
- **依赖**：把原本作为传递依赖的 `web`（`package:web` + `dart:js_interop`）列为直接依赖，用于浏览器 fetch / OPFS / IndexedDB / Blob / 文件选择 / localStorage 绑定；纯 Dart 绑定，APK 不打包且无新增体积。没有新增 WebView、UI 组件库或本地 JS
  引擎。
- **PWA 与部署**：Flutter 3.50 生成的 `flutter_service_worker.js` 已变为注销桩，因此提供自定义 `web/sw.js`（应用壳预缓存、入口网络优先、静态资源 stale-while-revalidate、清理旧缓存）与自定义 `web/flutter_bootstrap.js`（不注册 Flutter 旧
  SW），沿用旧 Web 的 `/sw.js` 路径实现平滑接管；`web/_worker.js` 继续负责同源 `/api/*` 转发与 `/api/edge-redirect`；`web/manifest.json` 补齐 id / scope / lang；构建使用 `--no-web-resources-cdn` 将 CanvasKit
  放在本地以支持离线，并同步生成体积报告。`.github/workflows/deploy-web.yml` 切换为构建 Flutter Web 并部署到原 Cloudflare Pages 项目（域名不变，当时保留同源 Cookie 与旧数据迁移；后续迁移见 ADR-0053）。
- **兼容保留**：当时保留的 Pages / Render 线上地址与项目名、会话 Cookie、旧 Web localStorage 键、Android / iOS 包名与签名、数据库、保险库、旧默认目录迁移、`.tooltheme`、旧主题格式读取、APK 交付命名与备份分支；线上与兼容项已由 ADR-0053 / ADR-0054 更新或移除。
- **后续收口**：浏览器与真机验收通过后删除旧 Vue Web、旧 Web 专用 TS 共享包与旧发布配置，把解析后端迁出为独立仓库 / 部署，只保留 Flutter 客户端与必要的同源 Web 部署配置；届时再评估是否接入 `sqflite_common_ffi_web`（解析后端拆分方向已由 ADR-0055 改为保留单仓）。

**后果**：Web 与 Android 共用同一套 Flutter 业务与界面，仅能力层保留平台实现；旧线上用户在原域名升级后可保留登录态并迁移书签、草稿与主题模式。Web 暂不支持的下载任务队列、合流 / 抽轨、后台通知、平台 Cookie 保险库与本地 SQLite 均有明确降级；Flutter 引擎（CanvasKit 本地 wasm +
JS）使首屏 gzip 高于此前 2 MB 观察线，需在 CI 体积报告中持续观察并按需优化，但不再靠引入第二套前端规避。
---

## ADR-0053 迁移 Cloudflare Pages 到 chengyu 并移除旧 Vue Web

**背景**：Flutter Web 已通过本地 Playwright Chromium 冒烟，用户确认旧 Pages 站点不需要保留数据，希望 Cloudflare Pages 项目也迁移到 `chengyu`，并彻底退休旧 Vue Web 与只服务于它的 TypeScript 包。

**决定**：

- **Pages 项目迁移**：Cloudflare Pages 新建 Direct Upload 项目 `chengyu`，`.github/workflows/deploy-web.yml` 在部署前自动执行 `wrangler pages project create chengyu --production-branch main`（已存在则忽略），

  再部署 `build/web` 到 `chengyu`。旧 Pages 项目不再部署，并在新站验证后删除；新站地址为 `https://chengyu-9of.pages.dev`。

- **放弃旧站数据**：新 Pages 站点是独立 origin，不迁移旧站点域名的 Cookie / localStorage；当时保留的旧 Web localStorage 兼容读取代码已由 ADR-0054 移除。
- **移除旧 Vue Web**：删除 `apps/web/` 与 `packages/core/`，清理根 `package.json` 旧脚本、`pnpm-workspace.yaml`、lockfile、`.github/workflows/ci.yml`、Dockerfile、`.prettierignore`、`opencode.jsonc`
  及文档里的旧 Vue 入口。旧源码保留在 `backup/2026-12-18-pre-vue-removal` 分支与 Git 历史。
- **后端当时保持不变**：`apps/services/media-resolver`、`packages/contract`、`packages/media-core`、`/api/direct`、Render 服务名与 `_worker.js` 默认代理地址不变（服务名与代理地址已由 ADR-0054 更新为 `chengyu-resolver`）；
  Render 的 `ALLOWED_ORIGINS` 与 `DIRECT_PROBE_ORIGIN` 已更新为 `https://chengyu-9of.pages.dev`。解析服务端默认本地 CORS 来源更新为 Flutter Web 的 `5199` 端口。
- **后续收口**：本轮只完成旧 Vue 退役与 Pages 项目迁移；`media-resolver` 及其 TS 契约包后续再拆到独立后端仓库，届时把当前仓库收敛为纯 Flutter 客户端（该方向已由 ADR-0055 改为保留单仓，目录、构建与部署隔离）。

**后果**：Cloudflare Pages 项目与最终站点统一到 `chengyu`，旧域名和数据不保留；仓库只保留一套 Flutter Web 实现，Node 解析后端仍与 Flutter 同仓维护（拆分方向已由 ADR-0055 取消）。ADR-0051 / ADR-0052 中关于旧 Pages 项目、旧 Web 域名及旧 Web
暂留仓库的兼容约定由本 ADR 取代。
---

## ADR-0054 全面改用「成屿」/ `chengyu` 命名并移除旧命名兼容

**背景**：ADR-0049 / ADR-0051 曾为覆盖安装与历史数据保留一批旧品牌内部标识、兼容键和线上服务名。用户确认当前应用没有需要保留的本地数据，决定把外部可见旧名与内部兼容标识全部改为「成屿」/ `chengyu`。

**决定**：

- **应用标识**：Android `namespace` / `applicationId` 与 Kotlin 包路径改为 `com.chengyu.app`，下载服务 action 同步更新；iOS bundle id 改为 `com.chengyu.app`（测试 target 为 `com.chengyu.app.RunnerTests`），
  `CFBundleName` 改为 `chengyu_app`；显示名仍为「成屿」，侧载签名沿用同一把 key。
- **本地数据**：本地 SQLite 数据库改为 `chengyu.db`；保险库 SharedPreferences 名与 Keystore 别名改为 `chengyu_vault` / `chengyu-vault-key`。
- **服务端与部署**：会话 Cookie 默认名改为 `chengyu_sid`（可由 `SESSION_COOKIE` 覆盖）；Render 服务更名为 `chengyu-resolver`，访问地址为 `https://chengyu-resolver.onrender.com`；Cloudflare Worker 回退地址、
  `render.yaml` 与服务文档同步。
- **移除旧命名兼容**：删除旧默认下载目录迁移、旧临时目录清理、旧主题格式读取、旧 Web localStorage 迁移与旧本地解析 Token 读取（含对应迁移模块、测试与文档），并移除 Service Worker 中旧缓存前缀清理逻辑。
- **交付与文档**：APK 交付命名改为 `chengyu-flutter-arm64.apk` / `chengyu-flutter-<abi>.apk`；文档示例路径、IDE 工程文件名与历史 ADR 中的旧品牌字面名称统一改写为当前命名或描述性表述；Git 历史与备份分支保持原样。

**后果**：代码、配置、文档与线上服务标识统一到「成屿」/ `chengyu`。新 Android / iOS 包名与旧版不互通，需要先卸载旧版再安装；旧本地数据与旧登录会话不迁移，云端账号数据不受影响；备份分支与 Git 历史仍保留旧版本源码。
---

## ADR-0055 保留单仓，不拆分后端仓库

**背景**：旧 Vue Web 与旧 Android 客户端退役后，仓库只剩 Flutter 客户端（`apps/flutter`，一套代码覆盖 Android / iOS / Web）、解析服务（`apps/services/media-resolver`）与共享契约包（`packages/contract`、`packages/media-core`）。

ADR-0052 / ADR-0053 曾计划把解析后端迁出为独立仓库，把当前仓库收敛为纯 Flutter 客户端；但所有端本来就在同一仓库，拆分会增加跨仓库契约同步、发布版本与 CI 协调成本。

**决定**：

- 保留单一 monorepo（GitHub `ZhouShucheng/chengyu`）：前端在 `apps/flutter`，后端在 `apps/services/media-resolver`，共享契约与 TS 类型在 `packages/contract` / `packages/media-core`，各自维护自己的文档；客户端不 import
  后端源码，后端不依赖 Flutter，只通过 HTTP JSON 与 `MediaPlan` 契约对齐。
- 构建隔离：`.dockerignore` 排除 `apps/flutter`，`apps/services/media-resolver/Dockerfile` 只拷贝后端与共享包；`render.yaml` 与线上 Render 服务配置 `buildFilter`（范围仅后端、共享包与根构建文件），Render 自动部署关闭。
- CI 隔离与部署触发：根 `.github/workflows/ci.yml` 只监听后端、共享包与根构建文件，在 `main` 上质量门通过后使用仓库 secret `RENDER_API_KEY` 调用 Render API 触发后端部署；`deploy-web.yml` 只监听 `apps/flutter/**`；Flutter
  工作流保留解析器语义相关的后端与契约路径，用于两侧同步校验。
- 不移动现有目录，不新建后端仓库。

**后果**：改契约、服务端与 Dart 客户端可以在同一次提交内完成并一起验证；Flutter 或文档改动不再触发 Render 重建。`apps/flutter/docs/compatibility.md` 等文档里的「后端拆分」待办由本 ADR 关闭。
---

## ADR-0147 文档分层与超长文件拆分

**背景**：`AGENTS.md` 的「当前状态」累积成 33 KB 单行，`capabilities.md` 将精简矩阵与详细说明混在一起并因长表格单元格膨胀到 200 KB 以上，`testing.md` 与 `architecture.md` 也出现数 KB 单行；每次任务加载入口文档成本高，局部更新容易重复或过时。

**决定**：

- `AGENTS.md` 只保留硬约束、平台边界、依赖、结构、命令、交付与文档入口，功能细节移到领域文档；新增 `docs/README.md` 作为索引与写作规则，`docs/status.md` 只记录当前状态与待做。
- 视频规则集中到 `docs/video.md`；`docs/architecture.md` 只保留架构位置并链接过去。
- 能力文档拆为 `docs/capabilities.md` 精简矩阵，加上 `capabilities/` 下的媒体、音乐、音乐平台、账号、系统与接口详情。
- 测试清单拆为 `docs/testing/` 的核心、媒体、音乐、在线源与账号库文件；`docs/testing.md` 保留测试层次、Golden、CI 与真机验收。
- 文档规则：单一事实来源、入口精简、按主题拆文件、禁止超长单行与巨型表格单元格；状态更新替换旧描述，不写变更日志。

**后果**：入口文档显著缩短，AI 可按任务只读相关领域文档；视频、能力与测试细节更容易维护。代价是文档数量增加，跨文档链接需要在后续更新时保持一致。

---

## ADR-0148 拆分 ADR、音乐推荐与主题包文档

**背景**：`decisions.md` 累积 147 条 ADR（约 357 KB），旧决策与新规则混在一个文件里；`music-recommendation.md` 把公共推荐框架、各平台推荐 / 登录 / 账号库与播放器缓存混在一起；`theming.md` 同时承担主题核心规范、主题管理和 `.tooltheme` 格式说明，单个文件与单行都偏大。
AI 任务往往只需要其中一个领域，却要加载整份文件。

**决定**：

- ADR 全文按领域拆到 `docs/decisions/` 下的 foundation、UI / 动画、媒体下载、音乐播放器、音乐账号、音乐源、网络与 YouTube、视频 8 个文件；`docs/decisions.md` 只保留索引、状态与链接，并在索引标注已被或部分被取代的条目。
- 音乐文档拆到 `docs/music/`：`recommendation.md`（目录约定 / 本地与自定义源 / 歌单 / 榜单）、`player.md`（播放器与缓存）、`accounts.md`（共享登录管理）、`platforms/*.md`（各平台推荐与账号库）；原 `music-recommendation.md` 保留为短入口。
- 主题文档拆成 `theming.md`（核心分层 / 令牌 / 组件 / 插槽 / 系统层与页面检查）、`theme-pack.md`（主题管理 / 预设 / 色板 / 导入导出 / 新增主题检查）与 `theme-format.md`（`.tooltheme` 格式与 AI 提示词）。
- 色板与令牌分组中的巨型表格改成短条目；同步更新索引、引用与交叉链接。

**后果**：入口和领域文档更短，可按任务只读一份；历史 ADR 可按领域检索且能看出取代关系。代价是文档间的相对链接需要继续维护，新增 ADR 与平台文档要登记到对应索引。
