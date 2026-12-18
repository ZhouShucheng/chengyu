# 兼容性与运行环境基线

记录当前运行环境、已验证项与仍然存在的风险；阶段与验收见 `plan.md`，能力是否可用以 `capabilities.md` 为准。

当前：Phase 4 基本完成；Android 解析器已改为 Dart（`lib/capabilities/parse/src/`），设置页自检三段（Dart 解析器 / 固定样本解析链路 / ffmpeg）已实现；golden 10 张。

## 环境

| 项             | 版本                                               |
| -------------- | -------------------------------------------------- |
| 宿主           | Android 手机上的 Ubuntu，aarch64                   |
| Flutter        | 3.50.3（git tag 方式安装，官方无 arm64 压缩包）    |
| Dart           | 3.14.3                                             |
| Flutter 解析器 | 本地 Dart 实现（无 `flutter_js` / 本地 JS 运行时） |
| Android 最低   | API 29（Android 10）                               |

## 已验证

### 1. Dart 解析器

- 五平台（抖音 / 快手 / B 站 / 百度 / 微博）解析器与共享逻辑（模板、命名、`MediaPlan` 映射、画质、编码、封面、直链探测、第三方回退）都在 `lib/capabilities/parse/src/`，纯 Dart，不 import `dart:io`
- 网络由 `ParseTransport` 注入（设备用 `IoParseTransport` / `dart:io HttpClient`），哈希用 `crypto`，状态与凭据经 `ParseHost` 快照注入
- 固定样本测试覆盖抖音 / 快手 / B 站 / 百度 / 微博链接与分享页 / 状态接口 / 视频组件接口、实况签名、DASH 选流、buvid 412 重试、百度清晰度 / 图文原图与直链、微博清晰度 / 最大原图 / Referer 请求头、五平台完整解析链路与错误码，见 `test/capabilities/parse/`
- 设置页自检的「固定样本解析链路」注入 `_FixtureTransport`，不访问外网

### 2. 服务端 TypeScript 解析器

- `apps/services/media-resolver` 继续为 Node 本机 / 云端 / 旧 Web 提供 `/api/direct`、`/api/plan`、`/api/resolve`
- Flutter 客户端不再加载服务端打包的 parse bundle；Dart 解析器按服务端语义移植，两边以固定样本、错误码与 `MediaPlan` 契约对齐
- 平台接口改版时，TypeScript 与 Dart 两侧都要更新并各自跑固定样本测试

### 3. 工具链

- `flutter analyze`：0 issue
- `flutter build web`：通过（共享层护栏，确保没有混入 `dart:io`）
- 本机 `flutter run -d web-server` 可作为唯一预览方式

## 关键修正：Web 不做本地解析

浏览器直连平台分享页 / 接口会被 CORS 拦掉（多数平台不返回 `Access-Control-Allow-Origin`），因此需要同源 `/api/direct` 代理。

- Web 的 `ParseEngine` 计划是 **HTTP 客户端**，调同源 `/api/direct`；当前仍是「不支持」桩，Phase 7 接入
- Android / iOS 使用本地 Dart 解析器，共用 `lib/capabilities/parse/` 的同一份实现
- Web 不加载本地 Dart 解析器，也不引入浏览器 JS 脚本

## 视觉验证

headless Chromium 在本机跑 Flutter Web 会反复丢 WebGL 上下文（`CONTEXT_LOST_WEBGL`），截图全白，浏览器截图不可用。改用 `flutter test` 的 golden：

- 软件光栅化，不需要 GPU / 浏览器，390×844、1x
- 字体用 `FontLoader` 显式加载（像素字体 + MaterialIcons，否则图标渲染成方框）
- 像素主题的观感：抖动底、2px 描边、角落括角、硬投影、点阵字、黄色强调色
- 当前 10 张 golden 覆盖主要页面与主题色面板

## 解析验证分层

| 层   | 内容                                                                                               | 位置                                         |
| ---- | -------------------------------------------------------------------------------------------------- | -------------------------------------------- |
| 内核 | 共享工具、五平台固定样本、URL / 分享页 / 状态接口 / 实况 / DASH / 412 / 百度 / 微博图文 / 命名映射 | `test/capabilities/parse/`（`flutter test`） |
| 网络 | 本地 `HttpServer`：头透传、Set-Cookie、跟随 / 手动重定向、超时                                     | `test/media/parse_transport_test.dart`       |
| 设备 | 设置页三段自检：Dart 解析器 + 固定样本完整链路 + ffmpeg                                            | `lib/capabilities/parse/self_test_io.dart`   |

## 仍未验证

| 项                   | 为什么没验                                             | 计划           |
| -------------------- | ------------------------------------------------------ | -------------- |
| 五平台真实链接回归   | 常规测试只用固定样本，不访问真实平台                   | 发版前真机回归 |
| ffmpeg 合流 / 抽轨   | 已实现（nativeLibraryDir 执行），设置页自检可验证      | 真机回归       |
| iOS / Web 解析       | Phase 6 复用 Dart 解析器；Phase 7 Web 走 `/api/direct` | Phase 6 / 7    |
| Android 原生存储流程 | FUSE 直写 / SAF 选择器 / Android 10 权限依赖真机       | 真机回归       |

## 已知约束

1. Dart 客户端解析器与 TypeScript 服务端解析器是两份实现：平台改版、错误文案或命名规则变更需要同步两侧，并分别通过固定样本测试。
2. 官方 Flutter 没有 linux-arm64 安装包；本机是用 git tag + 局部 fetch 装的，升级时重复同一流程。
3. Android 最低支持 **API 29（Android 10）**；更老的系统不安装。Android 11+ 通过 FUSE 直写所选公共下载目录（默认 `Download/chengyu/`）里的 `.tbx-<taskId>/` 再改名；Android 10 首次下载时申请旧存储权限，不可直写时回退 `MediaStore` 复制。
4. 不用 WebView，也不引入本地 JS 引擎；客户端解析逻辑保持在 Dart 中。
5. 微博公开接口只提供官方媒体源：视频 MP4 可能已烧录「微博视频号」水印，客户端直接下载官方源、不做裁剪或像素去水印；图文取官方最大可用原图。

## 对计划的影响（已落实）

- Phase 7（Web）的解析方案为 `/api/direct`，不实现浏览器内解析
- Android / iOS 共用 Dart 解析器与 `ParseHost` / `ParseTransport`，不需要 JS 异步桥或 shim
- ffmpeg 不再继续裁剪；合流 / 抽轨走 `nativeLibraryDir/libffmpeg.so`，由设置页自检验证
- 主题渲染（Spike C）提前到 Phase 1，因为它决定视觉是否达标
