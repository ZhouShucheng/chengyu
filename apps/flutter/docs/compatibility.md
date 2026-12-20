# 兼容性与运行环境基线

记录当前运行环境、已验证项与仍然存在的风险；阶段与验收见 `plan.md`，能力是否可用以 `capabilities.md` 为准。

当前：Phase 4 基本完成，Phase 7 Web 核心能力已实现（已通过本地 Playwright Chromium 冒烟，待真机实测）；解析后端保留单仓并完成目录、构建与部署隔离；Android 解析器已改为 Dart（`lib/capabilities/parse/src/`），设置页自检三段（Dart 解析器 / 固定样本解析链路 / ffmpeg）已实现；结果卡支持平台全部视频画质 / 音频格式选择（视频 / 音频下载项独立勾选，选择器只控制下载类型；默认勾选带音轨的视频，音频默认不勾选；设置仅决定默认选中，卡片改选优先）；只下载其中一段（Dart 本机 Range 代理 + ffmpeg 无损裁剪，失败回退完整下载后裁剪；Web 隐藏）；下载历史点击回放（已完成且有保存位置的任务打开图片 / 视频 / 音频查看器，旧记录与 Web 不可用）；下载任务卡与解析结果共用头部，已完成卡用 L5 纯文本显示实际文件数 / 体积，并只显示已下载类型按钮（一个视频 / 音频 / 图片各算一个文件）；类型按钮只打开对应类型内容，查看器不提供跨类型选项，同类型多条可切换、多图左右滑动；新增公共沉浸式视频播放器与独立本地视频库（Android 系统媒体库、2 列网格 / 搜索 / 排序 / 只读文件信息、自动续播 / 自动下一项 / 手势 / 倍速 / 画面比例 / 方向自适应），下载历史视频与视频库共用播放器；新增公共音乐播放器与仿 MusicFree 的音乐首页（应用内全局会话、QQ 音乐式黑胶唱机全屏播放页并跟随主题浅色 / 夜间、六个操作入口与占位提示、贴底实心播放键、四态播放模式单按钮、更多面板内倍速、圆角迷你播放条、队列 / 续播 / 最近播放 / 会话恢复 / 音频焦点与视频联动暂停，音乐首页含搜索、最近播放、本地音乐（Android MediaStore 全量音频 + SAF 指定文件夹只读扫描、内嵌封面）、下载管理、已下载音乐入口与占位磁贴，下载历史音频改为进入音乐播放器，图片查看器只保留图片）；golden 37 张。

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
- 固定样本测试覆盖抖音 / 快手 / B 站 / 百度 / 微博链接与分享页 / 状态接口 / 视频组件接口、实况签名、多档位视频与多音轨（含 B 站 DASH 的 E-AC-3 / FLAC）、buvid 412 重试、百度清晰度 / 图文原图与直链、微博清晰度 / 最大原图 / Referer 请求头、五平台完整解析链路与错误码，见 `test/capabilities/parse/`
- 设置页自检的「固定样本解析链路」注入 `_FixtureTransport`，不访问外网

### 2. 服务端 TypeScript 解析器

- `apps/services/media-resolver` 继续为本机 / 云端 / Flutter Web 提供 `/api/direct`、`/api/plan`、`/api/resolve`
- Flutter 客户端不再加载服务端打包的 parse bundle；Dart 解析器按服务端语义移植，两边以固定样本、错误码与 `MediaPlan` 契约对齐
- 平台接口改版时，TypeScript 与 Dart 两侧都要更新并各自跑固定样本测试

### 3. 工具链

- `flutter analyze`：0 issue
- `flutter build web --release --no-web-resources-cdn`：通过（共享层护栏确保没有混入 `dart:io`；本地携带 CanvasKit，PWA 可离线打开应用壳）
- Flutter Web 能力层：`WebAppFiles`（OPFS → IndexedDB → 内存虚拟文件，）、`DirectApiParseEngine`（同源 `/api/direct`）、`BrowserDownloader`（Blob / 新标签 / 抖音 edge-redirect / 图片 ZIP）、`CookieSyncApi`（同源 Cookie）与自定义 `sw.js` / `flutter_bootstrap.js` 已落地，单测与 widget 测试覆盖映射、迁移与降级 UI
- 本机 `flutter run -d web-server` 可作为唯一预览方式

## 关键修正：Web 不做本地解析

浏览器直连平台分享页 / 接口会被 CORS 拦掉（多数平台不返回 `Access-Control-Allow-Origin`），因此需要同源 `/api/direct` 代理。

- Web 的 `ParseEngine` 是 HTTP 客户端，调同源 `/api/direct`（`DirectApiParseEngine` + `direct_plan.dart` 映射为 `MediaPlan`），请求带同源 Cookie
- Android / iOS 使用本地 Dart 解析器，共用 `lib/capabilities/parse/` 的同一份实现
- Web 不加载本地 Dart 解析器，也不引入浏览器 JS 解析脚本；PWA 使用 `web/sw.js` 路径

## 视觉验证

headless Chromium 在本机跑 Flutter Web 会丢 WebGL 上下文（`CONTEXT_LOST_WEBGL`）并回退 CPU 渲染；Playwright MCP 仍可加载应用、交互与截图做功能冒烟，但较慢且不适合作为像素基线。视觉基线继续用 `flutter test` 的 golden：

- 软件光栅化，不需要 GPU / 浏览器，390×844、1x
- 字体用 `FontLoader` 显式加载（像素字体 + MaterialIcons，否则图标渲染成方框）
- 像素主题的观感：抖动底、2px 描边、角落括角、硬投影、点阵字、黄色强调色
- 当前 37 张 golden 覆盖主要页面、多档位结果卡、画质选择弹层、片段弹窗、媒体查看器、音乐播放器 / 迷你播放条 / 音乐首页（像素深 / 浅色 / 夜间）、本地音乐、已下载音乐列表、视频播放器（竖屏 / 横屏）、本地视频库与主题色面板

## 解析验证分层

| 层   | 内容                                                                                               | 位置                                         |
| ---- | -------------------------------------------------------------------------------------------------- | -------------------------------------------- |
| 内核 | 共享工具、五平台固定样本、URL / 分享页 / 状态接口 / 实况 / DASH / 412 / 百度 / 微博图文 / 命名映射 | `test/capabilities/parse/`（`flutter test`） |
| 网络 | 本地 `HttpServer`：头透传、Set-Cookie、跟随 / 手动重定向、超时                                     | `test/media/parse_transport_test.dart`       |
| 设备 | 设置页三段自检：Dart 解析器 + 固定样本完整链路 + ffmpeg                                            | `lib/capabilities/parse/self_test_io.dart`   |

## 仍未验证

| 项                            | 为什么没验                                                                                                                                                                                                                                                   | 计划           |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | -------------- |
| 五平台真实链接回归            | 常规测试只用固定样本，不访问真实平台                                                                                                                                                                                                                         | 发版前真机回归 |
| ffmpeg 合流 / 抽轨 / 片段裁剪 | 已实现（nativeLibraryDir 执行），设置页自检可验证；片段真机验证待做                                                                                                                                                                                          | 真机回归       |
| iOS 解析                      | Phase 6 复用 Dart 解析器                                                                                                                                                                                                                                     | Phase 6        |
| Web 真机验收                  | 本地 Playwright Chromium 冒烟已通过（离线重载、OPFS / IndexedDB / 内存回退、同源解析、Blob 下载 / 新标签打开、Cookie 登录恢复）；Android Chrome / iOS Safari 真机与真实平台链接尚未实测                                                                      | 上线前实测     |
| Android 原生存储流程          | FUSE 直写 / SAF 选择器 / Android 10 权限依赖真机                                                                                                                                                                                                             | 真机回归       |
| 下载历史回放                  | 已完成插件能力、公共视频 / 音乐播放器、图片查看器与 CI APK 构建；真实视频 / 音频解码、MediaStore `content://` 回放、亮度 / 音量手势与切后台暂停需真机确认                                                                                                    | 真机回归       |
| 本地视频库 / 系统媒体库       | 已完成 MediaStore 扫描、Android 13+ / 10–12 读取权限、缩略图与只读文件信息；真实设备权限弹窗、Android 14+ 部分授权与缩略图加载需真机确认                                                                                                                     | 真机回归       |
| 公共音乐播放器 / 音频焦点     | 已完成会话、全屏页 / 迷你条、音乐首页、最近播放、本地音乐扫描、已下载列表、搜索、续播与持久化；真实 `just_audio` 解码、`audio_session` 来电 / 通知打断与 duck、拔出耳机暂停、窗口方向锁定、媒体库 / SAF 权限与文件夹扫描、内嵌封面读取与切后台行为需真机确认 | 真机回归       |

## 已知约束

1. Dart 客户端解析器与 TypeScript 服务端解析器是两份实现：平台改版、错误文案或命名规则变更需要同步两侧，并分别通过固定样本测试。
2. 官方 Flutter 没有 linux-arm64 安装包；本机是用 git tag + 局部 fetch 装的，升级时重复同一流程。
3. Android 最低支持 **API 29（Android 10）**；更老的系统不安装。Android 11+ 通过 FUSE 直写所选公共下载目录（默认 `Download/chengyu/`）里的 `.tbx-<taskId>/` 再改名；Android 10 首次下载时申请旧存储权限，不可直写时回退 `MediaStore` 复制。
4. 不用 WebView，也不引入本地 JS 引擎；客户端解析逻辑保持在 Dart 中。
5. 浏览器存储（OPFS / IndexedDB）可能被用户清理或系统回收，Web 数据必须保留导入 / 导出备份；Web 暂不引入 `sqflite_common_ffi_web`，历史继续 JSON sink。
6. Web 构建本地携带 CanvasKit，Flutter 引擎基线使首屏 gzip 高于此前 2 MB 观察线；CI 报告体积并在改动时说明原因。
7. 旧 Vue Web 已移除，源码在 `backup/2026-12-18-pre-vue-removal`；Cloudflare Pages 项目为 `chengyu`，旧 Pages 站点不再使用；账号会话 Cookie 为 `chengyu_sid`，Render 服务为 `chengyu-resolver`，旧版命名兼容已全部移除（见 ADR-0054）。
8. 微博公开接口只提供官方媒体源：视频 MP4 可能已烧录「微博视频号」水印，客户端直接下载官方源、不做裁剪或像素去水印；图文取官方最大可用原图。
9. 只下载其中一段只作用于视频 / 音频，实况动图暂不参与；支持 Range 的地址由 Dart 回环代理按需读取后 ffmpeg 无损复制，服务器不支持 Range 时自动回退完整下载后裁剪。Web 隐藏该入口（不引入 `ffmpeg.wasm`）；iOS Phase 6 复用同一套 Dart 逻辑并实现 AVFoundation `trim`。
10. 结果卡展示平台实际返回的全部视频档位与音频流，不转码、不伪造格式；默认画质只决定初始视频档位（全部高于上限时选最低可用档，不报错），卡片改选覆盖设置。视频与音频保留独立下载项，只有勾选才会下载；选择器只改对应下载项的类型，不改勾选状态。勾选视频时视频必须带音轨（渐进式自带；DASH 用所选 / 最佳音轨合流，音频下载项未勾选时不另存）；勾选音频下载项才额外保存所选音频格式；未勾选视频只勾音频时临时取所选视频档位抽轨且不保存视频。Web 无 ffmpeg，隐藏抽轨项并只列可直接保存的渐进式画质与直链音频。
11. 下载历史回放只针对升级后新完成且有保存位置的任务：旧历史没有位置记录保持不可点；回放读取下载目录里的原文件，移动或删除后提示文件缺失；Android 不申请额外存储权限，Web 不提供回放入口。
12. 本地视频库只支持 Android 系统媒体库（Android 13+ `READ_MEDIA_VIDEO`，Android 10–12 `READ_EXTERNAL_STORAGE`，Android 14+ 兼容部分授权）；只读不删除 / 不重命名；Web 隐藏入口，iOS Phase 6 接同一 `VideoLibrary` 接口。播放器默认深色浮层可通过主题包 `colors` 的 `player*` 额外键覆盖。
13. 音乐首页仿 MusicFree：顶部搜索栏、最近播放、本地音乐 / 下载管理 / 榜单 / 推荐歌单磁贴、「我的 / 收藏」标签与已下载音乐入口。最近播放记录成功开始播放的曲目（最多 100 首，本机持久化）；搜索合并已下载与本地音乐并优先已下载；本地音乐 Android 支持 MediaStore 全部音频（不做过滤）与 SAF 指定文件夹只读扫描，其他平台提示「暂未支持」；榜单、推荐歌单、收藏标签、`+` / `⋮` 为占位，不伪造在线音源、歌词、睡眠定时器、均衡器或收藏歌单；切后台 / 锁屏暂停，后台播放、通知栏、锁屏与蓝牙线控留待二期；Web 与不支持本地播放的平台隐藏首页「音乐」模块与磁贴。
14. 音乐播放器全屏页锁定竖屏、迷你条沿用 App 方向且保持现有样式；视觉跟随当前主题的日间 / 夜间色板派生，不按封面动态取色，背景是柔和主题渐变而非纯黑；黑胶唱片播放时缓慢旋转、暂停停住、减少动画时静止；主题包可用 `music*` 额外键覆盖。操作行的收藏 / 已下载 / 评论 / 高音质 / 音效为占位入口（点击提示「暂未支持」），倍速在「更多」面板内；播放模式为顺序 / 列表循环 / 单曲循环 / 随机四态单按钮。V1 只做主流音频交互（点击、进度拖动、收起 / 下回收起），不做视频式半屏亮度 / 音量、双击快进与长按 2x。

## 对计划的影响（已落实）

- Phase 7（Web）的解析方案为 `/api/direct`，不实现浏览器内解析
- Android / iOS 共用 Dart 解析器与 `ParseHost` / `ParseTransport`，不需要 JS 异步桥或 shim
- ffmpeg 不再继续裁剪；合流 / 抽轨走 `nativeLibraryDir/libffmpeg.so`，由设置页自检验证
- 主题渲染（Spike C）提前到 Phase 1，因为它决定视觉是否达标
