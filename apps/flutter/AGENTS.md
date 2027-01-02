# AGENTS.md

面向接手 `apps/flutter` 的 AI agent。这里只放硬约束、边界、流程与文档入口；功能细节与当前状态见 [`docs/README.md`](docs/README.md)。

## 项目定位

- 现役客户端：Flutter 3.50.3，Android 优先，随后 iOS / Web；不承载旧 Vue 页面，也不引用旧 Android 工程源码。
- 旧 Android 客户端备份在 `backup/2026-12-11`，旧 Vue Web 备份在 `backup/2026-12-18-pre-vue-removal`；`apps/services/media-resolver` 仍是现役解析后端。
- 当前状态、待做见 [`docs/status.md`](docs/status.md)；视频 / 音乐 / 解析 / 主题细节从 [`docs/README.md`](docs/README.md) 进入。

## 硬约束（不可协商）

### 1. 禁止 WebView / 本地 JS 引擎

- 不引入 `webview_flutter` / `flutter_inappwebview`，不用隐藏 WebView 执行 JS，不嵌 HTML 渲染界面。
- Android / iOS：解析走纯 Dart 解析器（`lib/capabilities/parse/src/`），不引入本地 JS 引擎或 WebView。
- Web：不加载本地解析器；解析走同源 `/api/direct`，由 `DirectApiParseEngine` 映射为 `MediaPlan`，不引入 WebView 或本地 JS 解析引擎。
- 平台改版时 Dart 解析器与 `apps/services/media-resolver` 的 TypeScript 解析器同步修改，固定样本测试两边都要过。

### 2. 依赖要报批

- 新增依赖先按体积决策：预估增量 ≤ 2 MB 可直接用，并在提交说明写清用途；> 2 MB 先说明用途 / 体积 / 替代方案 / 能否手写，得到用户同意后再改 `pubspec.yaml`。
- 禁止：UI 组件库、状态管理框架、代码生成框架（`build_runner` 等）、HTML 渲染库、任何 WebView 相关包。
- 体积以 CI 实测为准（APK 前后差、Web gzip 前后差），不看 pub 缓存大小；纯 Dart 包编译后通常远小于源码体积。
- 不要提前引入用不到的插件；插件原生代码会随包编译。

### 3. 平台差异只允许出现在 `lib/capabilities/`

`lib/features/` 与 `lib/core/` 中出现 `Platform.isAndroid`、`dart:io`、`dart:html` 均视为错误。平台差异通过抽象接口 + 条件导入收敛；`lib/core/` 只放纯函数。

### 4. 不引用旧工程代码

不 import 旧工程运行时源码，也不直接 import 服务端解析代码。允许的跨目录输入只有：

- `packages/contract` 的 JSON Schema（数据契约）
- 解析语义与固定样本参考 `apps/services/media-resolver`，客户端在 `lib/capabilities/parse/src/` 用 Dart 维护自己的实现

### 5. 数据与隐私

- 数据只存本机文件；所有读写包 `try/catch`。
- 凭据进 Android Keystore / iOS Keychain，明文不落盘；日志不打印完整分享链接、Cookie、Token。
- 不代理媒体字节，只消费平台 CDN 直链；只有本机 / 云端 Node 的完整下载模式会在服务端落盘。

### 6. 主题 = 组件化 + 令牌化 + 插槽

- **组件化**：页面只组合 `lib/ui/` 里的设计系统组件，不内联布局与样式；业务状态留在 `features`，视觉结构留在 `ui/primitives` 与 `ui/components`，换主题不碰页面逻辑。
- **令牌化**：`ThemeTokens` 是唯一视觉来源（`colors` / `type` / `metrics` / `patterns` / `motion` / `backgroundMotion` / `icons`）。页面与组件禁止写死颜色、字号、间距、动效时长、`Icons.x`；
  `test/widgets/design_system_test.dart` 会静态扫描并失败。
- **插槽**：组件在固定位置留 `AppSlot`，功能模块通过 `AppUiSlots` 追加 widget；插槽只追加、不替换核心结构。
- 主题包是 JSON + 受控资源，可覆盖 `ThemePalette` 色板、`metrics` / `radii` / `motion` / `icons` 并携带字体 / 背景 / 预览 / 安全 SVG；不执行 CSS / JS / Dart，不能改布局。图标统一走 `ThemeTokens.icons` + `PixelIcon`。
- 新增或修改任何 UI 样式前先读 [`docs/theme-rules.md`](docs/theme-rules.md)：新视觉值必须进 `ThemeTokens` 且可被主题覆盖，不能覆盖的写进「不可主题化」清单；不允许先写死样式再补主题。
- **交互动画接入**：新增或修改页面 / 控件前先读 [`docs/motion.md`](docs/motion.md) 的「事件接入契约与覆盖保障」。页面里每一种交互都必须映射到固定触发器之一，并由共享组件 / 标准入口统一触发；同类交互不能只在某一两个页面接入。路由用 `pixelRoute`，弹窗 / 底部面板 / 浮层 / 轻提示用对应 `showPixel*`（自定义底部面板用 `showPixelSheet`），按压用 `PixelButton` / `PixelPressable` 等共享控件，结果反馈用 `PixelMessageCard` / `MotionReplay`，图片首帧用 `PixelImage` / `PixelImageReveal`，删除退场用 `PixelMotionExit`，首屏列表用 `PixelListReveal`，自定义 `OverlayPortal` 浮层用 `MotionSurfaceTransition`，列表 / 详情共享封面用 `PixelSharedThumb`（两端同一 tag）；选择控件用共享组件自带的滑动指示器，不在页面里写延迟或位置动画。`features/` 与 `app/` 禁止直接调用 `showDialog` / `showModalBottomSheet` / `showBottomSheet` / `showMenu` / `showGeneralDialog` / `MaterialPageRoute` / `PageRouteBuilder` / `SnackBar`、裸写 `Hero` 或手写交互转场；`test/widgets/motion_integration_test.dart` 会静态扫描并失败。找不到对应事件时先评估共享组件或新增事件，并同步词表、白名单、共享触发入口、测试与文档。
- 系统层同样跟随主题：Material 默认组件走 `buildMaterialTheme`，状态栏 / 导航栏走 `systemUiOverlayStyleFor`，键盘明暗走 `ThemeKind`，通知颜色走 `TaskNotifier.color`。
- 文案遵循 [`docs/ui-copy.md`](docs/ui-copy.md)：只展示功能 / 用法 / 状态 / 风险，不展示实现原理；新增解释性提示前先询问用户；可用 `PixelHelp` 原位展开「?」，不要用页面中心弹窗。
- 文字遵循 [`docs/typography.md`](docs/typography.md)：只用 `t.type.*` 五级（`display` / `heading` / `label` / `body` / `caption`，`button` / `micro` 是 L4 / L5 变体）；禁止 `copyWith(fontSize:)`、
  `TextStyle(...)` 或在页面里临时改字重。

### 7. 最低 Android 版本

`minSdk = 29`（Android 10），不要引入要求更低 minSdk 的依赖，也不要为兼容更老机器降这个值。下载目录默认 `Download/chengyu/`，可在设置选 Download 内其他文件夹：

- Android 11+ 通过 FUSE 直写 Download 里的隐藏任务子目录 `.tbx-<taskId>/` 再同目录改名，不需要存储权限。
- Android 10 首次下载申请 `WRITE_EXTERNAL_STORAGE`（`maxSdkVersion=29`）并开 `requestLegacyExternalStorage`，不可直写时回退 `MediaStore` 复制。
- 通知渠道（26+）天然存在。

## 语言与平台能力选择（Dart 优先，原生按需）

**代码优先用 Dart 写，尽量用一套共享 Dart 代码覆盖 Android / iOS / Web；确实无法用 Dart 实现时才用其他语言（Android Kotlin / Java，iOS Swift / ObjC）。**

- **优先 Dart**：UI 布局与交互、路由、状态管理、业务逻辑、数据模型、校验、网络请求 / 缓存 / 序列化、平台无关算法与流程编排。
- **按需原生**：平台 API（后台服务、通知、传感器、文件与存储、剪贴板、深链）、系统集成（Widget、App Shortcuts、Share Extension、后台任务）、硬件 / 厂商能力、只有原生 SDK 的能力、性能敏感边界（音视频编解码、图像处理、加密、大计算量）。统一经 `lib/capabilities/` 抽象接口 + 插件 /
  Platform Channel / FFI 接入。
- **插件优先**：按体积规则评估；维护良好的成熟插件直接用，不手写 Kotlin / Swift，也不在 Dart 里重造平台能力。Web 平台差异用条件导入 / `dart:js_interop`。
- **当前例子**：分段下载的时间范围模型、弹窗、本机 Range 代理、进度 / 取消 / 任务编排全部是共享 Dart；只有最终无损裁剪调用 `MediaMerger.trim` 的平台实现（Android 当前为 ffmpeg，iOS Phase 6 计划用 AVFoundation）。

## 结构

```text
lib/
  app/             # 路由、AppShell、底部五个 tab
  core/            # 领域纯函数：书签 / JSON / MediaPlan / 首页磁贴排布（禁止 dart:io）
  ui/              # 所有共享 UI 代码（不含业务）
    ui.dart        # 设计系统统一入口
    theme/         # ThemeTokens、色板、主题推导
    primitives/    # 原子组件：按钮、输入、面板、缩略图、进度条
    components/    # 组合组件：页面骨架、列表行、对话框、标签栏
    slots/         # AppSlot / AppUiSlots
  features/        # home / media / music / video / video_library / bookmarks / json / platform_login / settings / themes（禁止平台判断）
  capabilities/    # clip / download / files / merge / music_artwork / music_cache / music_feed / network / notify / parse / platform_login / playback / player_system / probe / share / storage / sync / vault / video_feed / video_library / video_remote
                    # parse/src 是纯 Dart 五平台解析器与命名 / 计划映射；playback/audio_focus 收敛音频焦点与打断
third_party/ffmpeg/ # ffmpeg 版本 / 组件配置 / 构建 / 产物（README 为唯一说明）
assets/fonts/      # 点阵字体与授权
docs/              # 状态、架构、能力、视频 / 音乐、测试、主题、决策
```

## 依赖策略

默认可以使用维护良好、采用率高的包，不需要为了「少一个依赖」去手写平台代码；判断标准只有体积：

- **预估增量 ≤ 2 MB**：直接用，在提交说明写清用途
- **预估增量 > 2 MB**：先说明「用途 / 体积 / 替代方案」，**等用户确认**再改 `pubspec.yaml`

### 当前依赖

- `material_ui`：Material 官方包；`crypto`：md5 / sha256；`archive`：`.tooltheme` zip 与二维码 PNG；`qr`：网易云扫码二维码；`path_provider`：应用目录；`flutter_svg`：主题包 SVG。
- `sqflite`：本地 SQLite（系统 SQLite）；`video_player`：本地 / 历史视频回放（Media3 / ExoPlayer、AVPlayer）；`just_audio`：公共播放器音频（与 `video_player` 共用 Media3）；`audio_session`：音频焦点 / 打断 / 拔出耳机（`just_audio` 已传递携带）。
- `web`：浏览器能力层 `package:web` / `dart:js_interop`（不进入 APK）；`pinyin`：本地音乐拼音排序与搜索（纯 Dart，零传递依赖）。
- `lottie`：本地视觉动效素材（空状态出现事件与音乐空状态「唱片声波」成品；纯 Dart、MIT；只经 `PixelMotionVisual`、受控 `MotionVisualKind` 清单与 `PixelEmptyState` 事件解析接入，Web gzip 增量约 67 KB；版本固定 3.3.0 以兼容当前 `archive ^3.6.1`）。
- `openhongguo`：红果短剧匿名浏览 / 搜索 / 分集 / 内容密钥（Android / iOS 原生 Go core，Web 不启用；经依赖审批接入，arm64 压缩增量约 3.1 MB）。
- `sqflite_common_ffi` 只在 `dev_dependencies` 用于宿主机 SQLite 单测，不进入 APK。不在上表的包按需引入，先按依赖策略确认。

## 体积记录

**不设 APK 硬上限**（用户已取消 20 MB 限制），但必须可观察：

- CI 的 `apk` job 每次报告各 ABI 体积。
- 单次增加 5 MB 以上、或比上一版大 20% 以上，要在提交说明写原因。
- Web 首屏（JS + wasm，gzip）以 2 MB 为观察线；离线 PWA 本地携带 CanvasKit 使基线高于观察线，CI 报告实测值，改动时需说明原因。

## 安装包交付

每次产出可安装的 APK（CI 或本地构建）复制到 `/storage/emulated/0/Download/OpenCode/`：

- 主包（arm64）固定命名 `chengyu-flutter-arm64.apk`，始终放最新一份。
- 需要回溯时另存 `chengyu-flutter-arm64-<短提交>.apk`；其它 ABI 按需命名 `chengyu-flutter-<abi>.apk`。
- **不要覆盖旧版回退 APK**；CI 产物在 Actions 的 `flutter-apk` artifact 里，不要把 APK 提交进仓库。
- 安装前确认 `applicationId` 与签名一致（当前 `com.chengyu.app`）；新包名与旧版不互通。
- release 侧载包固定用仓库内 `android/app/debug.keystore` 签名（本地与 CI 同一把 key），只用于侧载，不换成临时 key。

## 常用命令

```bash
flutter analyze
flutter test
flutter test --update-goldens      # 重出视觉基线，需人工看图
flutter build web
flutter build apk --release --split-per-abi
flutter run -d web-server --web-port 5199   # 本机唯一开发预览方式
```

APK 由 CI 构建，**不在手机上跑 Gradle**。

## 文档地图

完整索引、更新位置与写作规则见 [`docs/README.md`](docs/README.md)。常用入口：

- 当前状态 / 待做：`docs/status.md`
- 阶段拆解、验收、风险：`docs/plan.md`
- 分层、数据流、解析链路、状态 / 错误 / 存储：`docs/architecture.md`
- 视频 tab / 推荐流 / 整剧播放器 / 横屏 / 进度条：`docs/video.md`
- 音乐推荐源、账号库、歌词、播放器与缓存：`docs/music/README.md`
- 平台能力矩阵与接口：`docs/capabilities.md`、`docs/capabilities/`
- 主题 token、组件、插槽：`docs/theming.md`；主题包与格式：`docs/theme-pack.md`、`docs/theme-format.md`
- 新增 UI 的主题化强制规则：`docs/theme-rules.md`
- 动画、文字、文案、兼容性：`docs/motion.md`、`docs/typography.md`、`docs/ui-copy.md`、`docs/compatibility.md`
- 测试、Golden、CI：`docs/testing.md`、`docs/testing/`
- 关键决策记录：`docs/decisions.md`

## 完成标准

阶段收尾按顺序：

```text
dart format --output=none --set-exit-if-changed .
flutter analyze              # 0 error
dart test                    # 纯 Dart 单测
flutter test                 # widget + golden
flutter build web            # 护栏：共享层不许混入平台 API
```

改 UI 追加 golden 对比 + 真机（或 CI APK）安装验证。文档在任务收尾统一更新一次，记录当前状态，不写变更日志。

## 每轮收尾约定（必须执行）

1. 完成对应验证并在本地提交
2. 只 push 开发分支 `feat/flutter-rewrite`；不要自动 push `main`（`main` 的推送由用户自行决定）
3. 等 GitHub Actions 的 FFmpeg / split APK 构建通过
4. 只把最新 `chengyu-flutter-arm64.apk` 复制到 `/storage/emulated/0/Download/OpenCode/`，保留旧版回退 APK，不附加其他 ABI 或额外版本文件

这是长期约定，无需用户每轮再提醒。
