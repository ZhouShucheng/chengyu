# AGENTS.md

Flutter 客户端，Android 优先，随后 iOS 与 Web。**不承载旧 Vue 工程的运行时或页面。**

## 当前状态

- Flutter 3.50.3 工程已生成（android / ios / web）。Phase 0 / 2 / 3 已完成（Android 优先）；Phase 4 基本完成：解析、选择、任务（暂停 / 恢复 / 落盘）、通知与前台服务、解析历史、下载历史、保存到系统下载、ffmpeg 合流 / 抽轨、>2 项 ZIP、固定签名 APK、解析设置（画质 / 模板 / Cookie / 第三方）、下载设置（并发 / 下载目录）、书签树 / 回收站 / HTML 导入导出 / 搜索 / 拖拽排序、JSON 工具、浅色 / 深色 / 像素深 / 浅 4 套主题（含默认日夜）、`.tooltheme` 导入 / 导出 / 删除、新建主题「问 AI」复制提示词（兼容粘贴含 json 代码块与说明文字的 AI 回复）、账号资料逐项修改 / 修改密码 / 切换登录、书签与 Cookie 同步、同步与备份子页、设置页图标强调色跟随触控行、设置页 UI 动画小节（动画开关：跟随系统 / 开启 / 关闭；自定义动画预设：两个通用内置预设不可编辑 + 一预设一文件的新建 / 编辑 / 重命名 / 删除；动画预览）、可插拔 UI 动画配方（`motionEffects`：23 个事件全部接入、事件驱动类型与效果白名单、效果库含撕开 / 粉碎 / 溶解 / 抖动 / 进度填充 / 小人跑 / 分段填充 / 按压 / 压扁 / 下沉 / 抬起 / 倾斜 / 上浮 / 星点 / 雨滴 / 光点 / 回弹、档位（`tier`）与白名单参数、步进帧数，所有动画代码集中在 `lib/ui/motion/`，见 `docs/motion.md`）、固定签名 APK 已落地；主题支持色板、尺寸 / 圆角、动效、背景星点动效、图标映射与主题包资源（字体 / 背景 / 预览 / 图标，位图与 SVG）、每主题独立的主题色覆盖（强调色、整体字体色与七个分级字体色 / 图标色，默认关闭、HSV 取色 + 预设、自动派生与对比度保护、贴按钮弹出且实时预览的取色浮层、导出保持作者原色；强调色位置由组件变体表达：任务卡状态边 / 分段选中描边 / 主面板标题图标），系统层（Material 明暗 / 状态栏与导航栏 / 键盘 / 通知颜色）已跟随主题，新增 UI 的主题化强制规则见 `docs/theme-rules.md`。真机回归、删除账号与级联清理待做。iOS / Web 在 Phase 6 / 7。
- 旧 Android 客户端已移除，源码在 `backup/2026-12-11`；`apps/web` 冻结、只做发版级修复；`apps/services` 仍是现役解析后端。

## 硬约束（不可协商）

### 1. 禁止 WebView

不引入 `webview_flutter` / `flutter_inappwebview`；不用隐藏 WebView 执行 JS；不嵌 HTML 渲染任何界面。

- Android / iOS：解析走 `flutter_js`（Android 内嵌 QuickJS，约 1 MB；iOS 用系统 JavaScriptCore，体积增量 0）
- Web（Phase 7 计划）：平台接口没有 CORS，**不跑本地 bundle**；解析走同源 `/api/direct`。当前 `ParseEngine` 是「不支持」桩，Web 只用于 UI 预览与构建护栏
- 某个平台 flutter_js 跑不通时先停下来问用户，不要临时换方案

### 2. 依赖要报批

新增任何依赖前，先说明四项：用途 / 体积 / 替代方案 / 能否手写，得到用户同意后再改 `pubspec.yaml`。

禁止：UI 组件库、状态管理框架、代码生成框架（`build_runner` 等）、HTML 渲染库、任何 WebView 相关包。

### 3. 平台差异只允许出现在 `lib/capabilities/`

`lib/features/` 与 `lib/core/` 里出现 `Platform.isAndroid`、`dart:io`、`dart:html` 均视为错误。差异通过抽象接口 + 条件导入收敛。

### 4. 不引用旧工程代码

不 import 旧工程的运行时源码。允许的跨目录输入只有两个构建输入：

- `packages/contract` 的 JSON Schema（数据契约）
- `apps/services/media-resolver/dist/parse-bundle.js`（构建产物，构建时生成，不提交）

### 5. 数据与隐私

- 数据只存本机文件；所有读写包 `try/catch`
- 凭据进 Android Keystore / iOS Keychain，明文不落盘
- 日志不打印完整分享链接、Cookie、Token
- 不代理媒体字节，只消费平台 CDN 直链

### 6. 主题 = 组件化 + 令牌化 + 插槽

高度自定义主题的前提，不是「写一套换肤 CSS」，而是把 UI 做成可替换外观的组件：

```text
高度可定制的主题 = 彻底的 UI 逻辑分离（组件化）
              + 强制使用设计变量（令牌化）
              + 预留扩展点（插槽机制）
```

- **组件化**：页面只组合 `lib/ui/` 里的设计系统组件，不内联布局与样式；
  业务状态留在 `features`，视觉结构留在 `ui/primitives` 与 `ui/components`。
  换主题时不碰页面逻辑。
- **令牌化**：`ThemeTokens` 是唯一视觉来源（`colors` / `type` / `metrics` /
  `patterns` / `motion` / `backgroundMotion` / `icons`）。页面与组件禁止写死颜色、字号、间距、动效时长、
  `Icons.x`；`test/widgets/design_system_test.dart` 会静态扫描并失败。
- **插槽**：组件在固定位置留 `AppSlot`，功能模块通过 `AppUiSlots` 追加 widget；
  插槽只追加、不替换核心结构。主题包是 JSON + 受控资源，不能注入代码。

主题包可以覆盖 `ThemePalette` 的色板、`metrics` / `radii` / `motion` / `icons`，
并携带受控资源（字体 / 页面背景 / 预览图 / 图标，位图与安全 SVG）；不执行任意 CSS / JS / Dart，
也不能改布局。图标统一走 `ThemeTokens.icons` + `PixelIcon`。

**新增或修改任何 UI 样式前，先读 [`docs/theme-rules.md`](docs/theme-rules.md)。**
该文件是强制规则：新视觉值必须进 `ThemeTokens` 且能被主题覆盖；不能覆盖的必须写进
「不可主题化」清单。不允许先写死样式再补主题。

系统层同样跟随主题：Material 默认组件走 `buildMaterialTheme`，状态栏 / 导航栏走
`systemUiOverlayStyleFor`，键盘明暗走 `ThemeKind`，通知颜色走 `TaskNotifier` 的
`color` 参数。

界面文案遵循 [`docs/ui-copy.md`](docs/ui-copy.md)：只展示功能 / 用法 / 状态 / 风险，
不展示实现原理（存储、加密、并发、协议、ffmpeg 等）；新增解释性提示前先询问用户。
可用 `PixelHelp` 在控件旁原位展开「?」帮助，不要用页面中心弹窗。

文字层级遵循 [`docs/typography.md`](docs/typography.md)：所有文字只用 `t.type.*` 的五级
（`display` / `heading` / `label` / `body` / `caption`），`button` / `micro` 是 L4 / L5 变体；
禁止 `copyWith(fontSize:)`、`TextStyle(...)` 或在页面里临时改字重。

### 7. 最低 Android 版本

`minSdk = 29`（Android 10）。下载目录默认 `Download/工具箱/`，可在设置页选 Download 内其他文件夹；Android 11+ 通过 FUSE 直写下载目录里的隐藏任务子目录 `.tbx-<taskId>/` 再同目录改名，不需要存储权限；Android 10 在首次下载时申请 `WRITE_EXTERNAL_STORAGE`（`maxSdkVersion=29`）并开 `requestLegacyExternalStorage`，不可直写时回退 `MediaStore` 复制；通知渠道（26+）天然存在。
不要引入要求更低 minSdk 的依赖，也不要为了「兼容更老机器」去降这个值。

## 结构

```text
lib/
  app/             # 路由、AppShell、四个 tab
  core/            # 领域纯函数：书签 / JSON / MediaPlan（禁止 dart:io）
  ui/              # 所有共享 UI 代码（不含业务）
    ui.dart        # 设计系统统一入口
    theme/         # ThemeTokens、色板、主题推导
    primitives/    # 原子组件：按钮、输入、面板、缩略图、进度条
    components/    # 组合组件：页面骨架、列表行、对话框、标签栏
    slots/         # AppSlot / AppUiSlots
  features/        # media / bookmarks / json / settings / themes（禁止平台判断）
  capabilities/    # download / merge / notify / vault / files / parse / probe / sync
third_party/
  ffmpeg/          # ffmpeg：版本 / 组件配置 / 构建 / 产物（README 为唯一说明）
assets/
  js/              # parse-bundle.js（构建产物，不提交）
  fonts/           # 点阵字体与授权
docs/              # 计划、架构、能力矩阵、主题、测试、决策
```

## 依赖策略

默认可以使用维护良好、采用率高的包，不需要为了「少一个依赖」去手写平台代码。判断标准只有体积：

- **预估增量 ≤ 2 MB**：直接用，在提交说明里写清用途
- **预估增量 > 2 MB**：先说明「用途 / 体积 / 替代方案」，**等用户确认**再改 `pubspec.yaml`
- 体积以 **CI 实测**为准（APK 前后差、Web gzip 前后差），不看 pub 缓存大小；纯 Dart 包编译后通常远小于源码体积

不要提前把用不到的插件写进 `pubspec.yaml`：插件的原生代码会随包编译，即使用不上也会进 APK。按阶段引入。

### 已批准（当前会用到的）

| 依赖            | 用途                  | 预估增量                          |
| --------------- | --------------------- | --------------------------------- |
| `flutter_js`    | 解析 bundle 运行时    | Android ≈1 MB；iOS 0（系统 JSC）  |
| `material_ui`   | Material 官方包       | 与框架同源，未用图标 tree-shake   |
| `http`          | 跨端 HTTP             | 纯 Dart，编译后很小               |
| `crypto`        | md5 / sha256          | 纯 Dart，< 50 KB                  |
| `archive`       | `.tooltheme` zip 读写 | 纯 Dart，< 150 KB                 |
| `path_provider` | 应用目录              | 插件，< 50 KB                     |
| `flutter_svg`   | 主题包 SVG 资源       | 纯 Dart，源码包约 711 KB；CI 实测 |
| `web`           | Web 端 interop 辅助   | 运行时 0                          |
| `intl`          | 日期时间格式化        | 纯 Dart，编译后 < 100 KB          |

两点说明：

- `http` 是跨端 HTTP 的正解：`dart:io HttpClient` 在 Web 上不存在，不能用它统一三端。
- `material_ui` 是 Flutter 3.50 起 Material 的官方独立包，`package:flutter/material.dart` 已弃用。

### 候选（到对应阶段再引入）

| 依赖                          | 用途                | 何时引入               |
| ----------------------------- | ------------------- | ---------------------- |
| `shared_preferences`          | 小型开关存储        | 需要跨端 KV 时         |
| `flutter_local_notifications` | 下载进度 / 完成通知 | Phase 2，先量增量      |
| `file_picker`                 | 文件选择            | Phase 4，先量增量      |
| `permission_handler`          | 权限申请            | 仅当现有插件覆盖不到时 |

引入时若 CI 实测超过 2 MB，回来问。

## 体积记录

**不设 APK 硬上限**（用户已取消 20 MB 限制）。体积怎么方便怎么来，但必须可观察：

- CI 的 `apk` job 每次报告各 ABI 体积
- 单次增加 5 MB 以上、或比上一版大 20% 以上，要在提交说明里写原因
- Web 首屏（JS + wasm，gzip）仍以 2 MB 为观察线

新增依赖的体积门槛见上面的「依赖策略」：超过 2 MB 先问。

## 安装包交付

每次产出可安装的 APK（CI 构建或本地构建），都要复制到手机公共目录：

```text
/storage/emulated/0/Download/OpenCode/
```

规则：

- 主包（arm64）固定命名 `my-toolbox-flutter-arm64.apk`，始终放最新一份
- 需要回溯时另存 `my-toolbox-flutter-arm64-<短提交>.apk`
- 其它 ABI 按需命名 `my-toolbox-flutter-<abi>.apk`
- **不要覆盖旧的 `my-toolbox.apk`**（Vue 版回退包）
- CI 产物在 Actions 的 `flutter-apk` artifact 里；下载后复制，不要把 APK 提交进仓库
- 覆盖安装前确认 `applicationId` 与签名一致（当前 `com.mytoolbox.toolbox_app`）
- release 侧载包固定用仓库内 `android/app/debug.keystore` 签名：本地与 CI 同一把 key，后续版本可直接覆盖安装
- 这把 key 只用于侧载，不用于应用商店；不要换成每次临时生成的新 key

## 常用命令

常用命令：

```bash
./scripts/sync_parse_bundle.sh   # 构建前同步 bundle（产物不提交）
node scripts/check_quickjs.mjs    # QuickJS 兼容性关卡（需 qjs）
flutter analyze
flutter test
flutter test --update-goldens      # 重出视觉基线，需人工看图
flutter build web
flutter build apk --release --split-per-abi
flutter run -d web-server --web-port 5199   # 本机唯一的开发预览方式
```

APK 由 CI 构建，**不在手机上跑 Gradle**。

## 文档地图

| 要改什么                               | 先读                           |
| -------------------------------------- | ------------------------------ |
| 阶段拆解、验收标准、风险、变更控制     | `docs/plan.md`                 |
| 分层、数据流、异步桥、状态与错误模型   | `docs/architecture.md`         |
| 平台能力矩阵、降级规则、接口签名       | `docs/capabilities.md`         |
| 主题 token、组件层、插槽、主题包格式   | `docs/theming.md`              |
| 新增 UI 样式的主题化强制规则           | `docs/theme-rules.md`          |
| 动画分层、事件 / 效果词表、动画配方    | `docs/motion.md`               |
| 文字层级、五级字号与对比度             | `docs/typography.md`           |
| 页面文案、提示、帮助与副标题规范       | `docs/ui-copy.md`              |
| 单元 / golden / 集成测试、CI、基线更新 | `docs/testing.md`              |
| 关键决策记录（为什么这么选）           | `docs/decisions.md`            |
| Phase 0 兼容性结论、已知约束           | `docs/compatibility.md`        |
| ffmpeg 组件、构建、体积、许可          | `third_party/ffmpeg/README.md` |

## 完成标准

每个 Phase 收尾按顺序：

```text
dart format --output=none --set-exit-if-changed .
flutter analyze              # 0 error
dart test                    # 纯 Dart 单测
flutter test                 # widget + golden
flutter build web            # 护栏：共享层不许混入平台 API
```

改 UI 追加：golden 对比 + 真机（或 CI APK）安装验证。
文档在 Phase 收尾统一更新一次，记录当前状态，不写变更日志。
