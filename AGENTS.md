# AGENTS.md

面向接手本仓库的 AI agent。这是一个单仓（monorepo）：

- **现役客户端**：`apps/flutter`（Flutter 3.50.3，Android 优先，随后 iOS / Web）
- **解析后端**：`apps/services/media-resolver`（Node / TypeScript，本机 8787 与云端共用）
- **共享契约**：`packages/contract`、`packages/media-core`、`packages/toolbox-core`
- **冻结的旧 Web**：`apps/web`（Vue 3 PWA，只做发版级修复，不再加功能）
- **iOS 占位**：`apps/ios`（不在这里开发；iOS 由 Flutter Phase 6 交付）

长期阶段与验收见 [`apps/flutter/docs/plan.md`](apps/flutter/docs/plan.md)；旧 Web 的实现细节见 `apps/web/docs/`（只作历史参考）。旧 Android 客户端源码已移除，备份在 `backup/2026-12-11` 分支和用户备份目录。

## 当前状态

- Flutter 已完成 Phase 0 / 2 / 3，Phase 4 基本完成：解析、选择、任务（暂停 / 恢复 / 落盘）、通知与前台服务、解析历史、下载历史、保存到系统下载、ffmpeg 合流 / 抽轨、>2 项 ZIP、解析设置（画质 / 模板 / Cookie / 第三方）、下载设置（并发 / 下载目录）、书签 / 回收站 / HTML 导入导出 / 搜索 / 拖拽排序、JSON 工具、浅色 / 深色 / 像素深 / 浅 4 套内置主题（浅色 / 深色为默认日夜主题）、`.tooltheme` 导入 / 导出 / 删除、账号资料逐项修改 / 修改密码 / 切换登录、书签与 Cookie 同步、同步与备份子页、设置页图标强调色跟随触控行、可插拔 UI 动画配方（`motionEffects`、23 个事件全部接入、效果库含撕开 / 粉碎 / 溶解 / 抖动 / 进度填充 / 小人跑 / 分段填充 / 按压 / 压扁 / 下沉 / 抬起 / 倾斜 / 上浮 / 星点 / 雨滴 / 光点 / 回弹，事件效果白名单、驱动类型与档位字段 `tier`、动画开关（跟随系统 / 开启 / 关闭）、全局自定义动画预设（一预设一文件、两个通用内置预设）与五套主题内置动画、动画预览，见 `apps/flutter/docs/motion.md`）、Dart 解析器（三平台移植，无本地 JS 引擎）、固定签名 APK 已落地；主题支持尺寸 / 圆角 / 动效 / 图标与主题包资源，也支持每个主题独立的主题色覆盖（强调色、整体字体色与七个分级字体色 / 图标色，默认关闭、HSV 取色、自动派生与对比度保护、贴按钮弹出且实时预览的取色浮层、导出保持作者原色；强调色位置由组件变体表达：任务卡状态边 / 分段选中描边 / 主面板标题图标），真机回归、删除账号与级联清理待做。
- `apps/web` 仍在线（<https://my-toolbox-dm8.pages.dev>），但已冻结；Web 只做直链，不提供完整下载。
- `apps/services/media-resolver` 继续为旧 Web / 云端 / 本机提供 TypeScript 解析、直链与下载服务；Flutter Android / iOS 客户端在自己的 `lib/capabilities/parse/src/` 维护同语义 Dart 解析器，Flutter Web 的 `/api/direct` 在 Phase 7 接入。
- 账号与同步后端已上线；Flutter 客户端已接入登录、账号资料、修改密码、书签同步与 Cookie 同步，旧 Web 的书签同步仍可用。

## 结构

```text
apps/flutter/                   现役客户端：Android / iOS / Web（Dart）
  lib/app/                      路由、AppShell、四个 tab
  lib/features/                 media / bookmarks / json / settings / themes
  lib/core/                     主题、存储、组件、格式化（禁止平台判断）
  lib/capabilities/             download / merge / notify / vault / files / parse / probe
  third_party/ffmpeg/           ffmpeg 版本、构建、产物（说明见其 README）
  docs/                         计划、架构、能力、主题、测试、决策、参考数据

apps/services/media-resolver/   抖音 / 快手 / B 站解析、直链、计划、下载（127.0.0.1:8787）
apps/services/data/             Token、临时文件、会话状态、平台凭据（不进 git）
apps/services/.tools/           yt-dlp 等二进制（不进 git）
apps/services/docs/             端口分配、服务索引

apps/web/                       冻结的旧 Web PWA（Vue 3 + Vite，端口 5173）
apps/ios/                       归档占位，不开发

packages/contract/              MediaPlan JSON Schema 与契约测试
packages/media-core/            TypeScript 契约类型、错误映射、HTTP 客户端（Dart 参考）
packages/toolbox-core/          书签树 / 回收站 / JSON 纯函数（当前由旧 Web 使用）
docs/                           文档索引、长期路线图、账号同步
```

子项目规则：

- [`apps/flutter/AGENTS.md`](apps/flutter/AGENTS.md)：**做 Flutter 改动前必读**（禁用 WebView、依赖体积、能力层隔离、阶段与文档地图）
- [`apps/services/AGENTS.md`](apps/services/AGENTS.md)：服务集合、平台适配器、凭据与隐私
- [`apps/services/media-resolver/AGENTS.md`](apps/services/media-resolver/AGENTS.md)：三个平台的解析实现要点
- [`packages/AGENTS.md`](packages/AGENTS.md)：共享包边界
- `apps/web/AGENTS.md`：冻结旧 Web 的发版级修复说明（不要据此做新功能）
- `apps/ios/AGENTS.md`：归档说明

## 产品边界

- **Flutter Android / iOS**：完整功能——解析、选择下载项、任务队列 / 暂停恢复、合流、抽音频、实况、解析历史、下载历史、设置、主题。
- **Flutter Web（Phase 7，未开始）**：计划只做直链解析和浏览器下载；平台接口没有 CORS，解析走同源 `/api/direct`，不加载本地解析器。当前 Web runner 可构建，但 `ParseEngine` 是「不支持」桩，预览只能看 UI。
- **旧 Web**：同样只做直链 + JSON / 书签工具；冻结，只修发版问题。
- **解析**：服务端 / 旧 Web / 云端继续使用 `apps/services/media-resolver` 的 TypeScript 适配器；Flutter Android / iOS 在 `lib/capabilities/parse/src/` 用 Dart 维护同语义的三平台解析器，固定样本与错误码两边对齐。客户端不复制服务端代码、**禁止 WebView 和本地 JS 引擎**；平台改版时两侧同步更新。
- **云端解析**：只返回 `MediaPlan` / 直链，不代理媒体字节；媒体由设备直连平台 CDN。
- **共享代码**：契约与错误映射以 `packages/media-core` 的 TypeScript 为语义参考，Dart 侧按同样字段重建；UI 不共享页面。书签 / 回收站 / JSON 纯函数在 `packages/toolbox-core`；Flutter 已在 `lib/core/bookmarks`、`lib/core/json` 重建同语义实现。
- **契约**：`POST /api/plan` 返回 `MediaPlan`；`/api/direct` 给 Web；`/api/resolve` 给旧 App / 本机完整下载。`/api/plan` 与 `/api/direct` 共用 `src/naming.ts` 的命名映射，包含 `coverFileName`。

## 维护规则（重要）

- **文档只在任务收尾更新一次**：代码、测试、构建通过后统一更新相关文档并随最后一次提交；纯讨论、调研不改文档。
- 文档记录**当前状态**，不写变更日志；只改受影响章节，不按日期追加“今天改了什么”。之前不能用、后来能用的能力要删掉旧限制。
- **动 Flutter 前先读 `apps/flutter/AGENTS.md`**；旧 Web 文档只用于维护冻结的 Web，不要拿它的 Vue / WebView / localStorage 规则套 Flutter。
- 只做本地提交；远程仓库为 GitHub `ZhouShucheng/my-toolbox`，只有用户明确要求时才 `git push`，不要新建仓库。
- 接口改动必须一起改：`packages/contract` schema、`packages/media-core/src/types.ts`、服务端 `src/plan.ts`、`apps/services/media-resolver/docs/api.md`、Dart `lib/core/media/plan.dart`。旧 Web 的 `apps/web/docs/media.md` 只在影响 `/api/direct` 时同步。
- 每个服务一个目录：`apps/services/<name>/`；端口从 `apps/services/docs/ports.md` 领取，不重复占用。
- 平台解析代码放在服务目录下、以平台命名的子目录里（`douyin/`、`kuaishou/`、`bilibili/`）；加平台不改其他平台目录。

## 主题与 UI 组件原则（三端通用）

任何一端要做「高度可定制的主题」，都必须同时满足三条：

```text
高度可定制的主题 = 彻底的 UI 逻辑分离（组件化）
              + 强制使用设计变量（令牌化）
              + 预留扩展点（插槽机制）
```

- **组件化**：UI 从业务逻辑里剥离，页面只组合组件；组件不读写业务数据。
- **令牌化**：组件只读设计令牌（颜色 / 字体 / 间距 / 圆角 / 动效 / 图标），
  不写死具体值；换肤 = 换一套令牌，而不是去几十个页面改样式。
- **插槽**：组件留命名扩展点，功能模块只追加 UI，不改组件核心结构。

文字层级属于令牌化的一部分：Flutter 统一走 `AppType` 五级
（`display` / `heading` / `label` / `body` / `caption`）+ `button` / `micro` 变体，
页面不写字号、字重或临时文字样式；规则见
[`apps/flutter/docs/typography.md`](apps/flutter/docs/typography.md)。

Flutter 客户端（Android / iOS / Web 共用）的落地方式：所有共享 UI 代码集中在
`lib/ui/`——`theme/` 定义 `ThemeTokens` 与主题资源，`primitives/` 放原子组件，`components/`
放组合组件，`slots/` 放插槽；功能页面留在 `lib/features/<feature>/`，只组合组件。
统一入口是 `lib/ui/ui.dart`。规则与检查清单见
[`apps/flutter/docs/theming.md`](apps/flutter/docs/theming.md)、
[`apps/flutter/docs/theme-rules.md`](apps/flutter/docs/theme-rules.md) 与
[`apps/flutter/AGENTS.md`](apps/flutter/AGENTS.md) 第 6 节。新增任何 UI 样式前必须先读
`theme-rules.md`：新视觉值必须 token 化并可被主题覆盖。

旧 Web 已冻结，但若恢复开发也必须遵守同一原则：样式走 CSS 变量 / 设计令牌，
页面不写死色值与字号，组件预留插槽（见 `apps/web/AGENTS.md`）。

## 关键规则

### Flutter 客户端

完整规则见 `apps/flutter/AGENTS.md`，这里只列最高频的红线：

- **禁止 WebView**（`webview_flutter` / `flutter_inappwebview` / 隐藏 WebView 执行 JS）；解析走 Dart 解析器，不引入本地 JS 引擎。
- 平台差异只允许出现在 `lib/capabilities/`；`features` / `core` 不出现 `Platform.isAndroid`、`dart:io`、`dart:html`。
- 新增依赖预估增量 ≤ 2 MB 可直接用；> 2 MB 先说明用途 / 体积 / 替代方案并等用户确认。
- 数据只存本机文件；日志不打印完整分享链接、Cookie、Token；凭据最终进 Keystore / Keychain。
- 媒体字节不经过服务器；只消费平台 CDN 直链。
- 所有 UI 样式走 `ThemeTokens`（`context.tokens`），主题实现集中在 `lib/ui/theme/themes/`。
- Android `minSdk = 29`；媒体下载目录默认 `Download/工具箱/`，设置页可改为 Download 内其他文件夹；下载优先直写下载目录里的隐藏任务子目录再改名，Android 10 首次下载申请旧存储权限，不可直写时回退 MediaStore 复制。
- release 侧载包固定用仓库内 `android/app/debug.keystore` 签名；APK 由 CI 构建，不在手机上跑 Gradle。

### 解析服务

- 服务只绑定 `127.0.0.1`；除非用户明确要求并同意加鉴权 / TLS，不监听局域网或公网。云端部署见 `apps/services/media-resolver/docs/deploy.md`。
- `apps/services/data/` 存 Token、临时文件、会话状态和用户主动提供的平台凭据；`.tools/` 存二进制；两者都不进 git。
- 日志不打印完整分享链接、Cookie 值、Token。
- 下载只做字节流复制：不转码、不二次有损压缩；平台源本身可能是压缩/转码版本。
- 任何外部请求都必须走域名白名单；短链跳转逐跳校验，不允许任意 URL 代理。
- 平台接口只拿公开匿名数据，不绕过登录、付费或 DRM；去水印只使用平台干净源。
- 第三方解析 API 只能由用户显式配置并确认隐私风险后作为最后兜底；默认关闭。
- 测试与真实平台解耦：单元测试用固定 HTML / JSON 样本；真实链接手工验证，不写进常规测试。

### 冻结的旧 Web

- 只接受发版级修复；新功能一律做在 `apps/flutter`。
- 若必须改：数据只存本机 localStorage 且包 `try/catch`；用户输入只走 `{{ }}`，禁止 `v-html`；工具懒加载；改 Service Worker 应用壳必须递增 `CACHE_NAME`。
- 不要把旧的 Vue / `v-html` / SW / Playwright 规则带进 Flutter。

## 常用命令

### 仓库根（TypeScript / 旧 Web / 服务）

```bash
pnpm install        # 安装 workspace 依赖
pnpm dev:api        # media-resolver 开发模式（自动重启）
pnpm start:api      # 前台运行 media-resolver
pnpm test           # 旧 Web + 服务端 + 共享包测试
pnpm typecheck      # 旧 Web + 服务端 + 共享包类型检查
pnpm lint           # 旧 Web + 服务端 ESLint
pnpm format         # Prettier 写入
pnpm format:check   # Prettier 只检查
pnpm dev:web        # 旧 Web 开发服务器（5173）
pnpm build:web      # 只构建旧 Web
pnpm smoke:web      # 旧 Web 的 Playwright 冒烟（需先 build）
```

### Flutter（在 `apps/flutter` 下）

```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter build web
flutter test --update-goldens      # 重出视觉基线，需人工看图
flutter run -d web-server --web-port 5199
```

APK 由 `.github/workflows/flutter.yml` 的 `apk` job 构建；本机没有 Gradle / Android SDK，不在手机上构建。

本机网络有 IPv6 黑洞，安装依赖或访问平台卡住时用：

```bash
NODE_OPTIONS="--dns-result-order=ipv4first --no-network-family-autoselection" \
  pnpm install --network-concurrency=1
```

## 服务清单

| 服务           | 目录                           | 端口 | 说明                                                                         |
| -------------- | ------------------------------ | ---- | ---------------------------------------------------------------------------- |
| media-resolver | `apps/services/media-resolver` | 8787 | 抖音 / 快手 / B 站视频与图文解析、直链、计划、下载，供 Flutter / 旧 Web 调用 |

## 客户端入口

| 入口        | 目录           | 说明                                                        |
| ----------- | -------------- | ----------------------------------------------------------- |
| Flutter App | `apps/flutter` | 现役：Android / iOS / Web；Phase 4 基本完成（Android 优先） |
| 旧 Web      | `apps/web`     | 冻结：只做直链 + JSON / 书签，只接受发版级修复              |
| iOS 占位    | `apps/ios`     | 归档，不开发；iOS 由 Flutter Phase 6 交付                   |

## 环境

- 运行在 Android 手机上的 Ubuntu（aarch64），无显示器；Node 24，pnpm 10，Flutter 3.50.3。
- `ffmpeg` 已通过 apt 安装；`yt-dlp` 在 `apps/services/.tools/venv`（三个平台都走官方 HTTP 接口，当前未使用）。
- 内存 / CPU 有限：任务并发固定为 1，不要并行跑多个下载、ffmpeg 或 Chromium；用完关掉临时服务。
- 服务按需启动：OpenCode Mobile 的 Ubuntu 被系统回收后进程会停止，不做开机自启。
- APK 产物复制到 `/storage/emulated/0/Download/OpenCode/`，主包固定命名 `my-toolbox-flutter-arm64.apk`。

## 完成标准

按改动范围选择：

```bash
# Flutter（apps/flutter 下）
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter build web
# 改 UI：人工看 golden；安装 CI APK 做真机验证

# 服务端 / 共享包 / 旧 Web（仓库根）
pnpm format:check
pnpm lint
pnpm typecheck
pnpm test
pnpm build:web      # 改旧 Web 时
pnpm smoke:web      # 改旧 Web UI 时
```

CI：

- `.github/workflows/flutter.yml`：`quality`（Flutter 检查 + Web 构建）、`ffmpeg`、`apk`
- `.github/workflows/ci.yml`：TypeScript / 旧 Web 的质量门
- `.github/workflows/deploy-web.yml`：旧 Web 发布（质量门通过后）
