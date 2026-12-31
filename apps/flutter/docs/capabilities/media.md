# 媒体能力

解析、下载、分段、合流、回放与本地视频库的平台能力说明。Android 已落地；iOS 按 Phase 6 计划；Web 走同源 `/api/direct` 与浏览器直接保存。矩阵概览见 [`../capabilities.md`](../capabilities.md)。

## 解析与 HTTP

### 解析

- **Android**：已实现：本地 Dart 解析器
- **iOS**：计划：同一份 Dart 解析器
- **Web**：已实现：同源 `/api/direct`
- **降级 / 备注**：Web 只返回直链，合流 / 抽轨 / 实况探测留 App

### HTTP

- **Android**：已实现：`dart:io HttpClient`
- **iOS**：计划：同
- **Web**：已实现：浏览器 `fetch`
- **降级 / 备注**：无

## 下载、分段与回放

### 后台下载

- **Android**：已实现：分块 / 断点 + 前台服务
- **iOS**：计划：URLSession 后台
- **Web**：不支持
- **降级 / 备注**：只做浏览器前台保存；离开页面即停

### 断点续传

- **Android**：已实现
- **iOS**：计划
- **Web**：不支持
- **降级 / 备注**：隐藏续传入口

### 分段下载（视频 / 音频）

- **Android**：已实现：Dart 本机 Range 代理 + ffmpeg `-ss` / `-t` `-c copy` 无损裁剪；服务器不支持 Range 时完整下载后裁剪
- **iOS**：计划：同一 Dart 代理 + AVFoundation 导出
- **Web**：不支持（隐藏剪刀入口，不引入 ffmpeg.wasm）
- **降级 / 备注**：代理 / Range 不可用时自动回退完整下载后本地裁剪并提示；任务卡显示片段范围

### 合流 / 抽轨

- **Android**：已实现：ffmpeg（默认组件）
- **iOS**：计划：AVFoundation
- **Web**：不支持
- **降级 / 备注**：隐藏「下载并合并」，引导新标签

### 保存到相册/下载

- **Android**：已实现：公共 Download 直写 / MediaStore 回退
- **iOS**：计划：App Documents（「文件」App）
- **Web**：已实现：Blob 下载 / 新标签打开
- **降级 / 备注**：大文件或仅开放地址时由浏览器接管

### 下载历史回放

- **Android**：已实现：视频走自建 Media3 ExoPlayer 控制层（`chengyu/media3_player` + 外部纹理），音频走 `just_audio`，本地图片直接解码；读取自有文件路径或 MediaStore `content://`
- **iOS**：计划：同一份 Dart 能力，插件接 AVPlayer
- **Web**：不支持（浏览器下载的文件无法读回）
- **降级 / 备注**：旧记录 / 无保存位置不显示播放入口；视频进公共视频播放器、音频进公共音乐播放器、图片进图片查看器；文件缺失提示并可重试

## 视频播放器与本地视频库

公共视频播放器的平台状态：Android 已实现（推荐流竖滑播放器 + 默认竖屏整剧 `VideoSeriesPlayer` + 红果短剧在线来源与渐进流式播放 `video_remote` + 手势 / HUD / 播放模式 / 章节 / 截图 / 后台播放 / 字幕校准与在线搜索 / 滤镜与均衡器预设 / 设置备份），iOS 计划复用本地回放并待评估在线视频解密 / 流式链路，Web 不启用本地与在线视频回放。行为与布局见 [`../video.md`](../video.md) 与 [`../video-online.md`](../video-online.md)。

### Android Media3 控制层

- **Android**：已实现：`Media3PlayerChannel` / `Media3VideoPlayer`（Media3 1.9.2 ExoPlayer）经 Flutter `SurfaceProducer` 外部纹理输出画面；默认原画走 MediaCodec 直接输出，非原画滤镜才启用 `media3-effect` 管线并同步纹理尺寸与 `MSG_SET_VIDEO_OUTPUT_RESOLUTION`，旋转尺寸换算与 `video_player_android` 对齐；`Media3VideoController` 轮询状态；支持音轨切换、内置字幕轨开关与外挂字幕挂载（`MediaItem.SubtitleConfiguration`，本地文件复制到 `<support>/video-subtitles/`）、字幕文本与样式 `cueDetails`（前景 / 背景色、粗斜体、下划线）透出到 Flutter 浮层、扩展滤镜（亮度 / 对比度 / 饱和度 / 色相 `HslAdjustment` / 伽马 `RgbAdjustment` / 3 抽头可分离卷积锐化）、五段 Android `Equalizer`、自动 / 硬件 / 软件解码器偏好（`MediaCodecSelector`）、本地 MP4 / MKV 内嵌章节解析（`ChapterParser`）与画中画（`PlayerSystemChannel` + `MainActivity.onPictureInPictureModeChanged`）；`chengyu/video_frames.captureFrame` 精确截图并应用当前滤镜；`MediaPlaybackService` + `chengyu/background_playback` 提供后台播放前台服务与通知控制；`chengyu/text_codec` 解码 GB18030 / Big5 外挂字幕
- **iOS**：计划：`video_player` / AVPlayer 回退，后续按同一 `MediaPlaybackController` 扩展
- **Web**：不启用视频回放
- **降级 / 备注**：非 Android 继续使用 `video_player`，不支持轨道 / 滤镜 / 均衡器 / 解码器 / 章节 / 背景播放时相关入口隐藏或提示，不支持截图的平台返回明确提示；均衡器设备不支持时面板提示；GPU 滤镜初始化失败保持原画不中断播放；画中画仅在 Android 8+ 且声明 `android.software.picture_in_picture` 的设备显示；均衡器权限 `MODIFY_AUDIO_SETTINGS`；后台播放通知需要 `POST_NOTIFICATIONS`（Android 13+，未授权时通知静默但不影响播放）；媒体字节仍由 ExoPlayer 直连本地 / 回环地址，不中转。章节只对本地 / 已下载 MP4 / MOV（Nero `chpl` + `mvhd`）与 MKV / WebM（EBML `Chapters`）生效，在线流返回空并隐藏入口；截图只对本地视频生效，在线流提示不支持
- **字幕与在线搜索**：外挂字幕时间轴校准（延迟 / 速度）与样式 / 字体库为共享 Dart 能力；编码自动探测 BOM / UTF-16 / 严格 UTF-8 / 平台 GB18030 / Big5（`chengyu/text_codec`），iOS / Web 回退 UTF / Latin-1。在线字幕搜索经 `capabilities/subtitle_online/` 仅允许 HTTPS，并使用 Android 系统代理；OpenSubtitles 与自定义源仅由用户主动触发，凭据进保险库，不在后台发起请求。完整 ASS 特效不引入 native libass（见 [`../decisions/41-ass-effects-spike.md`](../decisions/41-ass-effects-spike.md)）

### 在线视频渐进流

- **Android**：已实现：`video_remote` 纯 Dart AES-128-CTR + MP4 CENC（单文件 / fMP4 `sidx`）解析，本机回环 HTTP Range 代理按需解密；2 秒样本批次（512 KB 上游块）、前方 20 秒 / 剩余 ≤ 5 秒续拉、播放意图驱动流控（避免缓冲态死锁）、暂停停止、24 MB 内存 L1 LRU、任意 `seek` 立即递增连接代次淘汰旧长连接、下一集 4 秒预取与取消；长片独立音轨生成临时 DASH 清单；新增 L2 密文稀疏块磁盘缓存（`<cacheDir>/video-remote-cache/`，默认 3 GB / 7 天 LRU，不存 URL 与密钥）与视频首页「视频缓存」页、设置页缓存上限配置与手动清理
- **iOS**：暂不开放（数据插件与 AVFoundation 解密链路待评估）
- **Web**：不启用
- **降级 / 备注**：仅 Android 开放红果短剧；不落盘整集明文、不经过 ffmpeg、密钥仅内存并在关闭流时清零；`playerBuffered` 控制视频进度条已缓冲段

### 本地视频库

- **Android**：已实现：MediaStore 视频扫描、Android 13+ `READ_MEDIA_VIDEO` / 10–12 `READ_EXTERNAL_STORAGE`、Android 14+ 部分授权、缩略图、只读文件信息
- **iOS**：计划：同一接口接系统媒体库
- **Web**：不支持（隐藏首页模块与磁贴）
- **降级 / 备注**：权限拒绝显示说明 / 去授权 / 打开设置；无视频显示空态；只读不删除 / 重命名

## 下载存储行为矩阵

共享层只认识 `DownloadStorage` 与相对文件夹名。各平台实现必须满足下表，业务层（任务队列、任务执行器、设置页）不按平台分支。

| 行为                         | Android（已实现）                                                                                                                                                               | iOS（计划）                                                                       |
| ---------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------- |
| 存储根                       | 公共 `Download/`；默认文件夹 `chengyu`                                                                                                                                          | App Documents（通过「文件」App 可见）；默认文件夹 `chengyu`                       |
| `supportsFolderPicker`       | `true`                                                                                                                                                                          | `false`（设置页隐藏「选择文件夹」按钮）                                           |
| `displayPath(folder)`        | 根 `Download/`；默认 `Download/chengyu/`；自定义 `Download/<folder>/`                                                                                                           | 根 `「文件」App/`；默认 `「文件」App/chengyu/`                                    |
| `pickFolder()`               | `chengyu/files.pickDownloadFolder`；只接受 Download 内的 primary 目录，取消返回 null                                                                                            | 返回 null                                                                         |
| `prepareWorkspace(folder)`   | 优先 `Download/<folder>`（Android 11+ FUSE；Android 10 首次申请 `WRITE_EXTERNAL_STORAGE`）；不可直写时回退 `<support>/downloads`                                                | `Documents/<folder>`（空文件夹为 Documents 根）；无权限弹窗                       |
| 任务工作目录                 | `<workspace>/.tbx-<taskId>/`；旧版应用私有 `<support>/downloads/<taskId>/` 仅兼容清理                                                                                           | `<workspace>/.tbx-<taskId>/`                                                      |
| `publish(...)`               | 工作区在 `Download/<folder>` 时同目录改名并自动加 ` (1)`；否则回退 `chengyu/files.saveToDownloads` 写 `MediaStore.Downloads` 并带 `RELATIVE_PATH`；返回 `Download/...` 展示路径 | 同目录改名到 `Documents/<folder>/<文件名>`，同名加 ` (1)`，返回 `「文件」App/...` |
| `PlayableDownloadStorage`    | 直写返回真实文件绝对路径；`MediaStore` 回退调用 `saveToDownloadsDetailed` / `saveFolderToDownloadsDetailed` 取得每个成品的 `content://` URI；文件夹成品按顺序记录               | 计划：返回 Documents 下的真实文件路径                                             |
| `cleanupTaskWork`            | 删除公共目录与私有目录里的 `.tbx-<taskId>/`，并兼容删除旧私有 `<taskId>/`                                                                                                       | 删除 `Documents/<folder>/.tbx-<taskId>/`                                          |
| `cleanupOrphans`             | 清理公共目录隐藏 `.tbx-*` 与私有目录孤儿（含旧 `<taskId>/`）                                                                                                                    | 清理 Documents 下的孤儿 `.tbx-*`                                                  |
| `TaskNotifier.openDownloads` | 打开系统「下载」界面                                                                                                                                                            | no-op                                                                             |

iOS 尚未实现真实存储；`test/support/fake_ios_files.dart` 用 App Documents 根、无文件夹选择器、无公共 Download 直写的假实现，跑任务队列、取消清理、任务执行器与设置页测试，保证共享层不混入 Android 假设。iOS Swift / Dart 实现只需满足同一 `DownloadStorage`
契约，不修改 `features/` 业务。Web 媒体不进入任务执行器，直接由 `BrowserDownloader` 保存或打开；浏览器的虚拟文件层只承载应用文档 / 主题 / 历史等数据。

原生通道（`chengyu/files` 等）见 [`system.md`](system.md)；接口签名见 [`interfaces.md`](interfaces.md)。
