# 平台能力矩阵

一份 UI 代码，但**不是一份能力**。差异全部收敛到 `lib/capabilities/`，`features` 只调接口。

**Android 最低 API 29（Android 10）**：Android 11+ 直接写所选公共下载目录（默认 `Download/chengyu/`）里的隐藏任务子目录 `.tbx-<taskId>/`（FUSE），完成时改名到下载目录；Android 10 首次下载时申请旧存储权限，不可直写时回退 `MediaStore` 复制；下载目录可用系统文件夹选择器改为 Download 内的其他文件夹；通知渠道（26+）天然存在。

媒体下载存储通过平台中立的 `DownloadStorage` 接入：Android 使用公共 Download 直写 / `MediaStore` 回退，iOS 计划使用 App Documents（可暴露到「文件」App），Web 媒体由浏览器直接保存或新标签打开。共享层只保存相对文件夹名，不拼接 `Download/...` 路径或写 Android 文案。

## 1. 矩阵

Android 的 Phase 2–4 能力已落地；Web 能力层已实现并通过构建与单测（浏览器真机 / 设备验收待补），iOS 的「计划」项按 Phase 6 补。

结果卡展示平台返回的全部视频画质与音频格式：Android 由本地 Dart 解析器与 ffmpeg 支持全部视频档位、抽轨音频、DASH 多音轨合流；视频与音频下载项各自勾选，只有勾选才会下载，选择器只控制对应下载项的类型。默认勾选视频（视频自动带音轨）与图片，音频下载项默认不勾选，勾选后另存所选音频格式。Web 没有 ffmpeg：抽轨音频不可选、隐藏抽轨项，只列 `/api/direct` 返回可直接保存 / 打开的渐进式档位与直链音频。

| 能力                    | Android                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              | iOS                                                                             | Web                                                  | 降级行为                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| ----------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------- | ---------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 解析                    | 已实现：本地 Dart 解析器                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             | 计划：同一份 Dart 解析器                                                        | 已实现：同源 `/api/direct`                           | Web 只返回直链，合流 / 抽轨 / 实况探测留 App                                                                                                                                                                                                                                                                                                                                                                                                        |
| HTTP                    | 已实现：`dart:io HttpClient`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         | 计划：同                                                                        | 已实现：浏览器 `fetch`                               | 无                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| 后台下载                | 已实现：分块 / 断点 + 前台服务                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       | 计划：URLSession 后台                                                           | 不支持                                               | 只做浏览器前台保存；离开页面即停                                                                                                                                                                                                                                                                                                                                                                                                                    |
| 断点续传                | 已实现                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               | 计划                                                                            | 不支持                                               | 隐藏续传入口                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| 分段下载（视频 / 音频） | 已实现：Dart 本机 Range 代理 + ffmpeg `-ss` / `-t` `-c copy` 无损裁剪；服务器不支持 Range 时完整下载后裁剪                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           | 计划：同一 Dart 代理 + AVFoundation 导出                                        | 不支持（隐藏剪刀入口，不引入 ffmpeg.wasm）           | 代理 / Range 不可用时自动回退完整下载后本地裁剪并提示；任务卡显示片段范围                                                                                                                                                                                                                                                                                                                                                                           |
| 合流 / 抽轨             | 已实现：ffmpeg（默认组件）                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           | 计划：AVFoundation                                                              | 不支持                                               | 隐藏「下载并合并」，引导新标签                                                                                                                                                                                                                                                                                                                                                                                                                      |
| 保存到相册/下载         | 已实现：公共 Download 直写 / MediaStore 回退                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         | 计划：App Documents（「文件」App）                                              | 已实现：Blob 下载 / 新标签打开                       | 大文件或仅开放地址时由浏览器接管                                                                                                                                                                                                                                                                                                                                                                                                                    |
| 下载历史回放            | 已实现：`video_player` + `just_audio`（Media3 / ExoPlayer）+ 本地图片解码；读取自有文件路径或 MediaStore `content://`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                | 计划：同一份 Dart 能力，插件接 AVPlayer                                         | 不支持（浏览器下载的文件无法读回）                   | 旧记录 / 无保存位置不显示播放入口；视频进公共视频播放器、音频进公共音乐播放器、图片进图片查看器；文件缺失提示并可重试                                                                                                                                                                                                                                                                                                                               |
| 公共视频播放器          | 已实现：沉浸式浮层 / 手势 / 倍速 / 画面比例 / 方向自适应 / 锁屏 / 队列 / 自动下一项 / 本地续播；下载历史与视频库共用                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 | 计划：复用同一 `VideoPlayerPage` 与 `PlaybackEngine`                            | 不启用（无本地回放）                                 | 控件自动隐藏、暂停 / 手势 / 面板时保持显示；文件缺失可重试                                                                                                                                                                                                                                                                                                                                                                                          |
| 公共音乐播放器          | 已实现：应用内全局会话 / 两种听歌模式（经典唱机 + 仿汽水竖滑，侧边栏「听歌模式」与播放页顶栏双向同步、立即换皮不断播、本机持久化）/ 竖屏全屏播放页并跟随主题浅色与夜间 / 圆角迷你播放条 / 队列 / 四态播放模式（顺序 / 列表循环 / 单曲循环 / 随机）/ 更多面板内倍速 / 续播 / 最近播放 / 会话恢复；下载历史、本地音乐与搜索共用；底部「音乐」tab（经典显示仿 MusicFree 音乐首页，仿汽水直接显示竖滑播放器，空队列给本地音乐 / 已下载入口）；侧边栏听歌模式（选项名「经典模式 / 仿汽水音乐」）；首页音乐磁贴跳音乐 tab；仿汽水音乐底部中间音乐 tab 仅选中时被播放 / 暂停键覆盖且路由内底部居中播放键，播放模式与队列收进「更多」面板（5 圆形按钮 + 播放列表卡片默认 4 首可展开 + 播放速度 / 曲目信息入口：点按收起更多后从底部弹出独立弹窗，倍速弹窗为 0.5x–2.0x / 0.1x 步进滑杆与「应用到全部音乐」（取消勾选仅当前曲临时生效，切歌恢复全局持久化倍速）；面板宿主在 Overlay 上盖住底部 tab 栏、系统返回先关面板；经典更多仍为折叠播放速度 / 曲目信息） | 计划：复用同一 `MusicPlayerPage` / `MusicPlayerStage` 与 `MusicPlaybackSession` | 不启用（无本地回放，隐藏音乐 tab、首页磁贴与迷你条） | 暂停保留迷你条；缺失曲目主动打开错误重试、自动连播跳过并提示；经典模式不按封面取色，仿汽水音乐在「音乐」tab 与全屏仿汽水播放页、封面取色成功时局部跟随封面变色，其它 tab / 二级页 / 全局弹窗仍由主题控制；经典模式收藏 / 已下载 / 评论 / 高音质 / 音效与榜单 / 推荐歌单 / 收藏标签、仿汽水喜欢 / 评论 / 分享与加歌单 / 定时关闭 / 下载 / 少推荐为占位入口（不伪造计数与歌词）；仿汽水 feed 仅当前会话队列，不伪造推荐源；二期做后台 / 通知 / 歌词等 |
| 仿汽水音乐封面取色      | 已实现：仅仿汽水音乐「音乐」tab 与全屏仿汽水播放页且当前曲目封面取色成功时，局部从封面面积平均氛围色派生低饱和中等偏深底色与浅色文字（日间 / 夜间播放页统一汽水式氛围，其它 tab / 二级页 / 全局弹窗仍跟随用户主题日 / 夜配色）；播放器每首歌的整屏渐变背景按封面明暗分布决定暗→亮方向（变化幅度收窄）并铺满全屏随上下滑整屏切换，tab 栏透明无边框悬浮其上；无封面 / 失败回退主题配色，切回经典或离开播放器立即恢复；本地内嵌封面与带 headers 的网络封面都支持，内存缓存                                                                                                                                                                                                                                                                                                                                                                                                                                                                              | 计划：同一份 Flutter 取色逻辑复用                                               | 同左（封面可访问时）                                 | 不落盘、不打印封面地址；取色失败静默降级，不伪造颜色                                                                                                                                                                                                                                                                                                                                                                                                |
| 本地音乐库              | 已实现：Android MediaStore 全部音频（不做过滤，`READ_MEDIA_AUDIO` / 10–12 `READ_EXTERNAL_STORAGE`）+ SAF 指定文件夹递归只读扫描（任意目录、持久授权、常见音频格式）、内嵌封面按需读取、本机缓存；模式 / 文件夹 / 缓存存 `music-library.json`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         | 计划：同一接口接 AVPlayer / 系统音乐库                                          | 不支持（点击磁贴提示「暂未支持」）                   | 首次进全部音乐自动请求一次权限，拒绝后显示去授权 / 打开设置；文件夹模式不依赖系统音频权限；只读不写不删，移除只释放授权                                                                                                                                                                                                                                                                                                                             |
| 音频焦点与打断          | 已实现：`audio_session` 封装在 `capabilities/playback/audio_focus`；短暂打断暂停恢复 / duck 压低恢复、永久丢失焦点与拔出耳机暂停、切后台暂停                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         | 计划：同一套事件处理，插件接 AVPlayer / AVAudioSession                          | 不支持（stub）                                       | 插件 / 事件缺失时静默保持普通播放与暂停                                                                                                                                                                                                                                                                                                                                                                                                             |
| 本地视频库              | 已实现：MediaStore 视频扫描、Android 13+ `READ_MEDIA_VIDEO` / 10–12 `READ_EXTERNAL_STORAGE`、Android 14+ 部分授权、缩略图、只读文件信息                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              | 计划：同一接口接系统媒体库                                                      | 不支持（隐藏首页模块与磁贴）                         | 权限拒绝显示说明 / 去授权 / 打开设置；无视频显示空态；只读不删除 / 重命名                                                                                                                                                                                                                                                                                                                                                                           |
| 播放器系统手势          | 已实现：`chengyu/player_system` 窗口亮度与系统媒体音量                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               | 计划：同一接口接系统亮度 / 音量                                                 | 不支持                                               | 通道缺失时静默保持默认值                                                                                                                                                                                                                                                                                                                                                                                                                            |
| 下载目录选择            | 已实现：系统文件夹选择器，仅 Download 内目录                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         | 不支持（隐藏按钮）                                                              | 不支持                                               | 隐藏目录与并发设置，保留直接保存说明                                                                                                                                                                                                                                                                                                                                                                                                                |
| 通知                    | 已实现：前台服务 + 进度 / 完成                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       | 计划                                                                            | 不支持                                               | 无通知，界面内提示                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| 凭据                    | 已实现：AndroidKeyStore AES-GCM                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      | 计划：Keychain                                                                  | 不提供（隐藏录入）                                   | 提示当前平台不支持安全存储                                                                                                                                                                                                                                                                                                                                                                                                                          |
| 本地 SQLite             | 已实现：sqflite（系统 SQLite），历史库 `chengyu.db`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  | 计划：sqflite                                                                   | 不提供                                               | 虚拟文件层持久化 JSON 历史                                                                                                                                                                                                                                                                                                                                                                                                                          |
| 文件选择                | 已实现：SAF（单选 / 多选 / 文件夹）+ HTML 分享目标                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   | 计划：UIDocumentPicker                                                          | 已实现：`<input type=file>`（多选 ≤20）              | 取消时返回空；不支持分享来源                                                                                                                                                                                                                                                                                                                                                                                                                        |
| 账号 / 同步             | 已实现：Bearer + 书签 / Cookie                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       | 计划：Bearer                                                                    | 已实现：同源 HttpOnly Cookie                         | Web 仅书签同步；平台 Cookie 同步仅 App                                                                                                                                                                                                                                                                                                                                                                                                              |
| 主题包字体              | 主题色板 + 系统 / 内置像素字体                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       | 计划                                                                            | 已实现：虚拟文件层 + FontLoader                      | 存储不可用时降级为会话内有效                                                                                                                                                                                                                                                                                                                                                                                                                        |
| 剪贴板                  | 已实现                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               | 计划                                                                            | 已实现：Clipboard API                                | 无权限时手动粘贴                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| 系统返回 / 回桌面       | 已实现：书签目录逐级回退 + 根页面二次确认后 `moveTaskToBack`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         | 计划：保持系统默认                                                              | 保持浏览器后退                                       | 不支持平台不拦截                                                                                                                                                                                                                                                                                                                                                                                                                                    |

## 2. 接口

```dart
abstract interface class VideoLibrary {
  bool get supported;
  Future<VideoLibraryPermission> permissionStatus();
  Future<VideoLibraryPermission> requestPermission();
  Future<void> openSettings();
  Future<List<LocalVideoItem>> listVideos();
  Future<Uint8List?> loadThumbnail(String uri, {int width = 320, int height = 320});
}

abstract interface class PlayerSystem {
  Future<double> getBrightness();
  Future<void> setBrightness(double value);
  Future<void> resetBrightness();
  Future<double> getVolume();
  Future<void> setVolume(double value);
}

enum PlaybackInterruptionKind { pause, duck, unknown }

class PlaybackInterruption {
  final bool begin;
  final PlaybackInterruptionKind kind;
}

abstract interface class AudioFocusService {
  Future<void> configure();
  Stream<PlaybackInterruption> get interruptions;
  Stream<void> get becomingNoisy;
  Future<void> dispose();
}
```

```dart
abstract interface class Downloader {
  Future<DownloadResult> download(
    DownloadRequest request, {
    DownloadProgress? onProgress,
    CancelToken? cancel,
  });
  Future<void> cleanup(String targetPath);
}

abstract interface class DownloadStorage {
  bool get supportsFolderPicker;
  String displayPath(String folder);
  Future<String?> pickFolder();
  Future<String?> prepareWorkspace(String folder);
  Future<String> publish(String sourcePath, String fileName, String folder);
  Future<void> cleanupTaskWork(String folder, String taskId);
  Future<void> cleanupOrphans(String folder, Set<String> keepIds);
}

enum DownloadLocationKind { file, contentUri }

class DownloadLocation {
  final DownloadLocationKind kind;
  final String value; // 真实文件路径或 Android MediaStore content:// URI
}

class SavedDownloadFile {
  final String fileName;
  final DownloadLocation location;
}

class SavedDownload {
  final String displayPath;
  final List<SavedDownloadFile> files;
}

abstract interface class PlayableDownloadStorage {
  Future<SavedDownload> publishPlayable(
    String sourcePath,
    String fileName,
    String folder,
  );
  Future<SavedDownload?> publishPlayableFolder({
    required String folder,
    required String folderName,
    required List<FolderDownloadFile> files,
  });
}

abstract class MediaPlaybackController extends ChangeNotifier {
  bool get playing;
  Duration get position;
  Duration get duration;
  double? get aspectRatio;
  double get speed;
  bool get buffering;
  bool get completed;
  Widget buildVideoView(BuildContext context);
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> setSpeed(double speed);
  Future<void> setVolume(double volume);
  Future<void> close();
}

abstract interface class PlaybackEngine {
  bool get supported;
  Future<MediaPlaybackController> openVideo(DownloadLocation location);
  Future<MediaPlaybackController> openAudio(DownloadLocation location);
  Future<Uint8List?> loadImage(DownloadLocation location);
}

abstract interface class MediaMerger {
  bool get supported;
  Future<void> merge({
    required String video,
    required String audio,
    required String output,
  });
  Future<void> extractAudio({required String video, required String output});
  Future<void> trim({
    required String input,
    required String output,
    required int startMs,
    required int endMs,
  });
  Future<String> version();
}

abstract interface class ClipRangeProxy {
  bool get supported;
  Future<ClipProxySession> open({
    required ClipSource source,
    required CancelToken cancel,
    required void Function(int bytes) onBytes,
  });
}

abstract interface class TaskNotifier {
  Future<void> requestPermission();
  Future<void> start({
    required String title,
    required String text,
    required double progress,
    int? color,
  });
  Future<void> update({
    required String title,
    required String text,
    required double progress,
    int? color,
  });
  Future<void> finish({
    required String title,
    required String text,
    required bool ok,
    int? color,
  });
  Future<void> stop();
  Future<void> openDownloads();
}

abstract interface class CredentialVault {
  bool get supported;
  Future<Map<String, String>> loadAll();
  Future<void> save(String platform, String value);
  Future<void> remove(String platform);
}

abstract interface class AppFiles {
  Future<String> supportDir();
  Future<String> downloadsDir();
  Future<String?> readText(String path);
  Future<void> writeText(String path, String content);
  Future<void> writeBytes(String path, List<int> bytes);
  Future<List<int>?> pickFile();
  Future<String> saveToDownloads(String sourcePath, String fileName);
  Future<void> deleteFile(String path);
  Future<void> createZip(String zipPath, Map<String, String> entries);
  Future<int?> fileSize(String path);
  Future<List<String>> listSubdirs(String path);
  Future<void> deleteDir(String path);
}

class PickedFile {
  final String name;
  final List<int>? bytes;
  final String? error;
}

abstract interface class MultiFilePicker {
  Future<List<PickedFile>> pickFiles();
}

abstract interface class SharedFileSource {
  Future<List<PickedFile>> takeSharedFiles();
}

abstract interface class SystemNavigation {
  bool get supportsDoubleBackToHome;
  Future<void> moveToBackground();
}

abstract interface class SqlExecutor {
  Future<void> execute(String sql, [List<Object?> arguments = const []]);
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?> arguments = const [],
  ]);
}

abstract interface class LocalDatabase implements SqlExecutor {
  Future<T> transaction<T>(Future<T> Function(SqlExecutor txn) action);
  Future<void> close();
}

abstract interface class CoverProbe {
  Future<CoverInfo?> probe(String url, {Map<String, String> headers = const {}});
}

abstract interface class ParseEngine {
  Future<MediaPlan> resolve(String input, {
    ParseOptions options = const ParseOptions(),
    CancelToken? cancel,
  });
  Future<void> close();
}

abstract interface class ParseTransport {
  Future<ParseHttpResponse> send(ParseHttpRequest request);
  Future<void> close();
}

abstract interface class ParseStateStore {
  Map<String, dynamic> snapshot();   // 解析前注入
  void update(Map<String, dynamic> state);  // 解析后回写
}
```

下载的暂停 / 取消都由 `CancelToken` 表达：`pause()` 保留 `.part` 分块，`cancel()` 在任务结束时清理。

新增 `BrowserDownloader` 能力供 Web 直接保存文件：有 `fetchUrl` 且 ≤64 MB 的资源 fetch 为 Blob 保存，大文件或只有 `url` 的资源新标签打开，必要时经同源 `/api/edge-redirect` 跟抖音 302，并支持多图打包 ZIP；原生平台使用无操作实现，仍走后台任务队列与 `Downloader`。`SyncApi` 增加 `supported` / `cookieSession` / `defaultBaseUrl` / `restoreSession`：原生平台用 Bearer + 保险库，Web 用同源 HttpOnly Cookie 且不持久化 Token。

`CoverProbe` 在解析完成后异步读封面开头 64 KB：总大小来自 `Content-Range` / `Content-Length`，宽高从 JPEG / PNG / GIF / WebP 文件头解析；失败返回 null，界面只显示已有字段。Web 端图片没有 CORS，使用 stub 不探测。

`ClipRangeProxy` 是分段下载的网络层能力（`capabilities/clip/`）：先用 `Range: bytes=0-0` + `Content-Range` 探测地址与总大小（主地址失败继续试备用地址），再在 `127.0.0.1` 随机端口启动一次性令牌路径 `/clip/<32位hex>/input.<ext>` 的本机 HTTP Range 代理，把 ffmpeg / AVFoundation 的 Range 请求按需转发到已解析的媒体地址并透传平台请求头，支持 `CancelToken` 取消与已传字节进度；只监听回环地址，路径令牌不匹配返回 404。服务器不支持 Range（返回 200）时抛 `ClipProxyUnsupported`，由任务执行器回退完整下载后本地裁剪。Android ffmpeg 因此保留网络协议，但 `FfmpegChannel` 只放行匹配该回环代理格式的 URL；`trim` 对回环 HTTP 输入带 `-recv_buffer_size 65536`，让 ffmpeg 直接发起 Range 跳转而不是按默认接收缓冲顺序读并丢弃片段前字节。片段任务只作用于视频 / 音频项，图片与封面完整下载；文件名在扩展名前插入 `_片段_<start>-<end>`（如 `_片段_1m23s-2m05s`），`MediaTask` 持久化 `clip` 供暂停 / 重启恢复与任务卡显示范围。

`AppFiles` 覆盖应用目录、文本原子写、单文件选择、保存到平台对外位置（书签 HTML / 主题包等）与通用 `createZip`。Web 的 `WebAppFiles` 把 `/app/...` 虚拟路径映射到 OPFS（优先）/ IndexedDB（回退）/ 会话内存，并实现 `BinaryAppFiles`、`MultiFilePicker`（`<input type=file>`，最多 20 个）、`SharedFileSource`（空列表）与无操作 `DownloadStorage`。可选能力 `MultiFilePicker` 让系统文件选择器一次返回多个文件，`SharedFileSource` 消费其他 App 分享进来的 HTML 文件（Android 由 `MainActivity` 接收 `SEND` / `SEND_MULTIPLE`，按次消费不落盘）；两者都返回带文件名与读取错误的 `PickedFile`，不支持时分别退回 `pickFile` / 空列表。`LocalDatabase` 是本地 SQLite 能力：Android / iOS 用 `sqflite` 系统 SQLite，数据库文件 `<support>/chengyu.db`，功能层只写 SQL 并自行用 `PRAGMA user_version` 做迁移；Web 工厂返回 null，解析 / 下载历史退回 JSON sink，设置 / 主题 / 书签 / 账号 / 未完成任务仍用 JSON 文件。`DownloadStorage` 单独描述媒体下载存储：`folder` 是相对文件夹名（空串表示存储根，默认 `chengyu`），由共享层 `normalizeDownloadFolder` 规范化；`displayPath`、`supportsFolderPicker`、工作区准备、成品发布与清理都由能力层决定。可选的 `FolderDownloadStorage.publishFolder` 把多个成品放进 `<folder>/<同名文件夹>/`（Android 直写移动，失败或私有工作区时由 `saveFolderToDownloads` 走 MediaStore 回退；同批成品文件名重复会自动追加 `_2`、`_3` 不覆盖），不支持的能力层可退回逐个 `publish`。可选的 `PlayableDownloadStorage` 在发布时额外返回每个成品的实际访问位置：Android 直写返回真实文件路径，MediaStore 回退返回 `content://media/...` URI；文件夹发布按传入顺序返回去重后的实际文件名与位置。`PlaybackEngine` 是回放能力：`playback_io.dart` 用 `video_player` / `just_audio` 打开文件路径或 MediaStore URI 并读取图片字节，控制器提供时长 / 进度 / 播放状态 / 倍速 / 音量 / 缓冲 / 完成状态，音频 `play()` 非阻塞；`playback_stub.dart` 不支持；页面只通过 `MediaPlaybackController` 渲染视频画面与控制播放。`AudioFocusService` 在 `audio_focus_io.dart` 封装 `audio_session`（`AudioSessionConfiguration.music()` + 打断 / 拔出耳机事件，iOS 的开始 unknown 归一为可恢复打断），`audio_focus_stub.dart` 为空实现。Web 没有真实应用目录，`prepareWorkspace` 返回 null；Web 媒体下载不上任务队列，由 `BrowserDownloader` 直接处理，也不保存本地播放位置；Web 隐藏音乐模块与本地视频模块。

## 3. 降级规则

UI **不按平台分叉**，按能力分叉：

```dart
if (!capabilities.merge.supported) {
  // 只显示「在新标签打开」，并说明原因
}
if (!capabilities.downloader.background) {
  // 提示「离开页面会中断，建议保持前台」
}
```

规则：

- 能力不可用时**隐藏或置灰**入口，不弹错误
- 降级必须给一句话原因，不能静默少一个按钮
- 同一页面在三端不能出现结构差异，只能出现入口差异

## 4. Web 细节（已实现）

- 解析：同源 `POST /api/direct`，请求带同源 Cookie；`DirectApiParseEngine` 把 `DirectResult` 映射为 `MediaPlan`，保留错误码、超时与取消及全部视频档位 / 宽高 / 编码 / 码率（音频抽轨项在 Web 不可选）；不加载本地 Dart 解析器或本地 JS 引擎
- 持久化：`WebAppFiles` 把 `/app/...` 虚拟路径映射到 OPFS（不可用时 IndexedDB，再不行会话内存），保存设置、书签 / 回收站、JSON 草稿、主题状态 / `.tooltheme` / 字体背景、任务与历史；历史里的可回放位置不写入，查看器入口在 Web 不可用（`playback_stub` 不支持）；首页「音乐」模块与磁贴随 `PlaybackEngine.supported == false` 隐藏
- 历史：Web 的 `LocalDatabase` 返回 null，解析 / 下载历史继续用 JSON sink；暂不引入 `sqflite_common_ffi_web`
- 下载：Web 直接保存模式，`BrowserDownloader` 对可跨域 `fetchUrl` 且 ≤64 MB 的资源 fetch 成 Blob 后用 `<a download>` 保存；已知 / 实际超过 64 MB 或只有 `url` 的资源新标签打开（`rel=noreferrer noopener`）；抖音 play 地址可经同源 `/api/edge-redirect` 跟 302；多张可跨域图片支持打包 ZIP；结果卡标注「将打开链接」与不可保存原因。没有后台任务、暂停续传、合流 / 抽轨或通知；大文件不进内存
- 账号：同源 HttpOnly Cookie 会话（`chengyu_sid`），`CookieSyncApi` 的请求带 `credentials: include`，不把 Token 写入浏览器存储；平台 Cookie 与第三方兜底录入隐藏，Cookie 同步按钮禁用
- 主题：主题包字体与资源存虚拟文件；不可用时降级为会话内 `FontLoader`
- PWA：自定义 `web/sw.js` 预缓存应用壳、入口网络优先、静态资源 stale-while-revalidate、激活时清理旧缓存；自定义 `web/flutter_bootstrap.js` 不注册 Flutter 已废弃的默认 SW（使用 `/sw.js` 路径）；`web/_worker.js` 负责同源 `/api/*` 代理与 `/api/edge-redirect`；`web/_headers` 让入口文件 `no-cache`
- 构建：`flutter build web --release --no-web-resources-cdn` 把 CanvasKit 放本地以支持离线；CI 报告 Web 体积。Flutter 引擎（JS + 本地 CanvasKit wasm）使首屏 gzip 高于此前 2 MB 观察线，需要持续观察并在改动时报告原因

## 5. 权限

| 能力           | Android                                                                                                                                          | iOS                                            |
| -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------ | ---------------------------------------------- |
| 通知           | `POST_NOTIFICATIONS`（13+）                                                                                                                      | 请求授权                                       |
| 前台服务       | `FOREGROUND_SERVICE_DATA_SYNC`                                                                                                                   | 不需要                                         |
| 保存文件       | Android 11+ 不需要；Android 10 首次下载时申请 `WRITE_EXTERNAL_STORAGE`（`maxSdkVersion=29`）；选择下载文件夹走系统选择器，仅支持 Download 内目录 | 不需要（分享）                                 |
| 下载历史回放   | 不新增权限：只读本应用保存到下载目录的文件（自有路径或 MediaStore URI）；文件被移动 / 删除时提示                                                 | 计划：读取 App Documents 自有文件              |
| 公共音乐播放器 | 不新增权限：播放下载历史与本地音乐；音频焦点由系统媒体会话承担；切后台暂停                                                                       | 计划：同一音频能力接 AVPlayer / AVAudioSession |
| 本地音乐库     | 全部音乐模式：Android 13+ `READ_MEDIA_AUDIO`，Android 10–12 `READ_EXTERNAL_STORAGE`；指定文件夹模式用系统 SAF 文件夹选择器，不需要音频权限       | 计划：系统音乐库 / 文件选择授权                |
| 分享导入       | 不新增权限：`text/html` / `application/xhtml+xml` 的 `SEND` / `SEND_MULTIPLE` 只接收 `content://` 临时授权 URI                                   | 不需要                                         |

权限申请只在**用户触发对应动作**时发起，不在启动时批量弹窗。

## 6. 下载存储行为矩阵

共享层只认识 `DownloadStorage` 与相对文件夹名。各平台实现必须满足下表，业务层（任务队列、任务执行器、设置页）不按平台分支。

| 行为                         | Android（已实现）                                                                                                                                                               | iOS（计划）                                                                       | Web（已实现，虚拟存储）                          |
| ---------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------- | ------------------------------------------------ |
| 存储根                       | 公共 `Download/`；默认文件夹 `chengyu`                                                                                                                                          | App Documents（通过「文件」App 可见）；默认文件夹 `chengyu`                       | 无真实下载目录；应用虚拟根 `/app/`               |
| `supportsFolderPicker`       | `true`                                                                                                                                                                          | `false`（设置页隐藏「选择文件夹」按钮）                                           | `false`                                          |
| `displayPath(folder)`        | 根 `Download/`；默认 `Download/chengyu/`；自定义 `Download/<folder>/`                                                                                                           | 根 `「文件」App/`；默认 `「文件」App/chengyu/`                                    | 根 `/`；文件夹 `<folder>/`                       |
| `pickFolder()`               | `chengyu/files.pickDownloadFolder`；只接受 Download 内的 primary 目录，取消返回 null                                                                                            | 返回 null                                                                         | 返回 null                                        |
| `prepareWorkspace(folder)`   | 优先 `Download/<folder>`（Android 11+ FUSE；Android 10 首次申请 `WRITE_EXTERNAL_STORAGE`）；不可直写时回退 `<support>/downloads`                                                | `Documents/<folder>`（空文件夹为 Documents 根）；无权限弹窗                       | 返回 null；Web 媒体由 BrowserDownloader 直接保存 |
| 任务工作目录                 | `<workspace>/.tbx-<taskId>/`；旧版应用私有 `<support>/downloads/<taskId>/` 仅兼容清理                                                                                           | `<workspace>/.tbx-<taskId>/`                                                      | 无                                               |
| `publish(...)`               | 工作区在 `Download/<folder>` 时同目录改名并自动加 ` (1)`；否则回退 `chengyu/files.saveToDownloads` 写 `MediaStore.Downloads` 并带 `RELATIVE_PATH`；返回 `Download/...` 展示路径 | 同目录改名到 `Documents/<folder>/<文件名>`，同名加 ` (1)`，返回 `「文件」App/...` | 返回源路径                                       |
| `PlayableDownloadStorage`    | 直写返回真实文件绝对路径；`MediaStore` 回退调用 `saveToDownloadsDetailed` / `saveFolderToDownloadsDetailed` 取得每个成品的 `content://` URI；文件夹成品按顺序记录               | 计划：返回 Documents 下的真实文件路径                                             | 不实现（无本地可回放位置）                       |
| `cleanupTaskWork`            | 删除公共目录与私有目录里的 `.tbx-<taskId>/`，并兼容删除旧私有 `<taskId>/`                                                                                                       | 删除 `Documents/<folder>/.tbx-<taskId>/`                                          | 空操作                                           |
| `cleanupOrphans`             | 清理公共目录隐藏 `.tbx-*` 与私有目录孤儿（含旧 `<taskId>/`）                                                                                                                    | 清理 Documents 下的孤儿 `.tbx-*`                                                  | 空操作                                           |
| `TaskNotifier.openDownloads` | 打开系统「下载」界面                                                                                                                                                            | no-op                                                                             | no-op                                            |

iOS 尚未实现真实存储；`test/support/fake_ios_files.dart` 用 App Documents 根、无文件夹选择器、无公共 Download 直写的假实现，跑任务队列、取消清理、任务执行器与设置页测试，保证共享层不混入 Android 假设。iOS Swift / Dart 实现只需满足同一 `DownloadStorage` 契约，不修改 `features/` 业务。Web 媒体不进入任务执行器，直接由 `BrowserDownloader` 保存或打开；浏览器的虚拟文件层只承载应用文档 / 主题 / 历史等数据。

## 7. 原生通道协议

方法名与参数键在 Kotlin 各通道的 `CHANNEL` / `METHOD_*` / `ARG_*` 常量里定义；Dart 侧由 `test/capabilities/native_channel_contract_test.dart` 锁定。Swift 以后实现同名通道时按此表遵守参数名、返回值和错误码（不影响业务层）。

### `chengyu/files`

| 方法                            | 参数                                                                | 返回                                                                                   | 错误码                                      |
| ------------------------------- | ------------------------------------------------------------------- | -------------------------------------------------------------------------------------- | ------------------------------------------- |
| `publicDownloadsDir`            | 无                                                                  | `String`：公共 Download 绝对路径                                                       | 无                                          |
| `requestPublicDownloadsAccess`  | 无                                                                  | `bool`：是否已获得直写权限                                                             | 无（内部异常按失败处理；Android 10 弹权限） |
| `pickDownloadFolder`            | 无                                                                  | `String?`：相对 Download 文件夹（`""` 为根）；取消 `null`                              | `BUSY`、`PICK_FAILED`、`UNSUPPORTED_DIR`    |
| `saveToDownloads`               | `path: String`、`fileName: String`、`folder?: String`               | `String`：保存后的展示路径（如 `Download/<folder>/<name>`）                            | `BAD_ARGS`、`SAVE_FAILED`                   |
| `saveToDownloadsDetailed`       | 同 `saveToDownloads`                                                | `Map`：`{displayPath, files: [{fileName, uri}]}`；`uri` 为 MediaStore `content://` URI | `BAD_ARGS`、`SAVE_FAILED`                   |
| `saveFolderToDownloads`         | `folder: String`、`folderName: String`、`files: [{path, fileName}]` | `String`：同名文件夹展示路径                                                           | `BAD_ARGS`、`SAVE_FAILED`                   |
| `saveFolderToDownloadsDetailed` | 同 `saveFolderToDownloads`                                          | `Map`：`{displayPath, files: [{fileName, uri}]}`，按传入顺序返回实际文件名与 URI       | `BAD_ARGS`、`SAVE_FAILED`                   |
| `readMediaBytes`                | `uri: String`（仅 `content://media/...`）                           | `Uint8List`：读取媒体字节（图片回放用），上限 64 MB                                    | `BAD_ARGS`、`READ_FAILED`                   |
| `pickFile`                      | 无                                                                  | `String?`：Base64 文件内容；取消 `null`；上限 32 MB                                    | `BUSY`、`PICK_FAILED`                       |
| `pickFiles`                     | 无                                                                  | `List<Map>`：`{name, data(Base64) / error}`；取消空列表；最多 20 个、批量合计 16 MB    | `BUSY`、`PICK_FAILED`、`TOO_MANY_FILES`     |
| `takeSharedFiles`               | 无                                                                  | 同 `pickFiles`；只返回并清空尚未消费的分享 `content://` URI                            | `TOO_MANY_FILES`（超过 20 个时整批拒绝）    |

### `chengyu/app`

| 方法               | 参数 | 返回 | 备注                                                |
| ------------------ | ---- | ---- | --------------------------------------------------- |
| `moveToBackground` | 无   | 无   | Android `Activity.moveTaskToBack(true)`；不结束进程 |

### `chengyu/notify`

| 方法                | 参数                                                               | 返回 | 备注 / 错误码                     |
| ------------------- | ------------------------------------------------------------------ | ---- | --------------------------------- |
| `requestPermission` | 无                                                                 | 无   | Android 13+ 申请通知权限          |
| `start`             | `title: String`、`text: String`、`progress: double`、`color?: int` | 无   | 启动前台服务；无错误返回          |
| `update`            | 同 `start`                                                         | 无   | 更新进行中通知                    |
| `finish`            | `title: String`、`text: String`、`ok: bool`、`color?: int`         | 无   | 完成 / 失败通知并停止前台服务     |
| `stop`              | 无                                                                 | 无   | 停止前台服务                      |
| `openDownloads`     | 无                                                                 | 无   | 打开系统下载界面；iOS / Web no-op |

### `chengyu/vault`

| 方法      | 参数                                | 返回                  | 错误码                                    |
| --------- | ----------------------------------- | --------------------- | ----------------------------------------- |
| `loadAll` | 无                                  | `Map<String, String>` | `VAULT_FAILED`（Dart 侧按空处理）         |
| `save`    | `platform: String`、`value: String` | 无                    | `BAD_ARGS`、`VAULT_FAILED`                |
| `remove`  | `platform: String`                  | 无                    | `BAD_ARGS`、`VAULT_FAILED`（Dart 侧忽略） |

### `chengyu/ffmpeg`

| 方法  | 参数                 | 返回                          | 错误码                                                                     |
| ----- | -------------------- | ----------------------------- | -------------------------------------------------------------------------- |
| `run` | `args: List<String>` | `{code: int, output: String}` | `BAD_ARGS`、`FFMPEG_FAILED`（Dart 映射为 `MergeFailure('FFMPEG_FAILED')`） |

Android 实现还会在 `chengyu/ffmpeg.run` 中拒绝任何参数里指向允许路径（应用私有目录 / 公共 Download 隐藏任务目录）之外的绝对路径；新平台实现必须保留同等边界检查。
