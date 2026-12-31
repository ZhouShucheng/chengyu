# 能力层接口

`lib/capabilities/` 对上层暴露的接口与数据契约。UI 和 `features` 只依赖这些接口，不按平台分支；平台实现放在对应能力目录的 IO / Web / stub 文件里。

完整能力矩阵与降级规则见 [`../capabilities.md`](../capabilities.md)。

## 接口签名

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
  Future<void> lockPortrait();
  Future<void> lockLandscape();
  Future<void> restoreOrientation();
  Future<void> setImmersive(bool immersive);
  Future<bool> supportsPictureInPicture();
  Future<bool> enterPictureInPicture({required double aspectRatio});
  Stream<bool> get pictureInPictureChanges;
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
  MediaPlaybackFailure? get failure;
  double? get aspectRatio;
  double get speed;
  bool get buffering;
  List<PlaybackBufferedRange> get bufferedRanges;
  bool get completed;
  bool get supportsTracks;
  bool get supportsEqualizer;
  List<MediaAudioTrack> get audioTracks;
  List<MediaSubtitleTrack> get subtitleTracks;
  List<String> get subtitleCues;
  List<MediaSubtitleCue> get subtitleCueDetails;
  List<VideoChapter> get chapters;
  String get decoderName;
  VideoDecoderPreference get decoderPreference;
  Widget buildVideoView(BuildContext context);
  Future<Uint8List?> loadVideoFrame(Duration position, {int width = 320, int height = 180});
  Future<Uint8List?> captureFrame({VideoFilterSettings filter = VideoFilterSettings.neutral});
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> setSpeed(double speed);
  Future<void> setVolume(double volume);
  Future<void> selectAudioTrack(String? id);
  Future<void> selectSubtitleTrack(String? id);
  Future<void> addExternalSubtitle({required String path, required String label, String? language, String? mimeType});
  Future<void> setVideoFilter(VideoFilterSettings filter);
  Future<void> setEqualizer(VideoEqualizerSettings settings);
  Future<void> setDecoderPreference(VideoDecoderPreference preference);
  Future<void> close();
}

abstract interface class PlaybackEngine {
  bool get supported;
  /// 平台能力声明：与具体视频是否已加载无关，控制器创建前也返回真值。
  bool get supportsVideoTracks;
  bool get supportsVideoEqualizer;
  Future<MediaPlaybackController> openVideo(DownloadLocation location);
  Future<MediaPlaybackController> openAudio(DownloadLocation location);
  Future<Uint8List?> loadImage(DownloadLocation location);
}

abstract interface class RemoteVideoPlaybackEngine {
  Future<MediaPlaybackController> openRemoteVideo(
    RemoteVideoPlaybackSource source, // 本机回环地址 + progressive / dash
  );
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

## 公共说明

下载的暂停 / 取消都由 `CancelToken` 表达：`pause()` 保留 `.part` 分块，`cancel()` 在任务结束时清理。

新增 `BrowserDownloader` 能力供 Web 直接保存文件：有 `fetchUrl` 且 ≤64 MB 的资源 fetch 为 Blob 保存，大文件或只有 `url` 的资源新标签打开，必要时经同源 `/api/edge-redirect` 跟抖音 302，并支持多图打包 ZIP；原生平台使用无操作实现，仍走后台任务队列与
`Downloader`。`SyncApi` 增加 `supported` / `cookieSession` / `defaultBaseUrl` / `restoreSession`：原生平台用 Bearer + 保险库，Web 用同源 HttpOnly Cookie 且不持久化 Token。

`CoverProbe` 在解析完成后异步读封面开头 64 KB：总大小来自 `Content-Range` / `Content-Length`，宽高从 JPEG / PNG / GIF / WebP 文件头解析；失败返回 null，界面只显示已有字段。Web 端图片没有 CORS，使用 stub 不探测。

`ClipRangeProxy` 是分段下载的网络层能力（`capabilities/clip/`）：先用 `Range: bytes=0-0` + `Content-Range` 探测地址与总大小（主地址失败继续试备用地址），再在 `127.0.0.1` 随机端口启动一次性令牌路径 `/clip/<32位hex>/input.<ext>` 的本机 HTTP
Range 代理，把 ffmpeg / AVFoundation 的 Range 请求按需转发到已解析的媒体地址并透传平台请求头，支持 `CancelToken` 取消与已传字节进度；只监听回环地址，路径令牌不匹配返回 404。服务器不支持 Range（返回 200）时抛 `ClipProxyUnsupported`，由任务执行器回退完整下载后本地裁剪。
Android ffmpeg 因此保留网络协议，但 `FfmpegChannel` 只放行匹配该回环代理格式的 URL；`trim` 对回环 HTTP 输入带 `-recv_buffer_size 65536`，让 ffmpeg 直接发起 Range 跳转而不是按默认接收缓冲顺序读并丢弃片段前字节。片段任务只作用于视频 / 音频项，图片与封面完整下载；
文件名在扩展名前插入 `_片段_<start>-<end>`（如 `_片段_1m23s-2m05s`），`MediaTask` 持久化 `clip` 供暂停 / 重启恢复与任务卡显示范围。

`AppFiles` 覆盖应用目录、文本原子写、单文件选择、保存到平台对外位置（书签 HTML / 主题包等）与通用 `createZip`。Web 的 `WebAppFiles` 把 `/app/...` 虚拟路径映射到 OPFS（优先）/ IndexedDB（回退）/ 会话内存，并实现 `BinaryAppFiles`、
`MultiFilePicker`（`<input type=file>`，最多 20 个）、`SharedFileSource`（空列表）与无操作 `DownloadStorage`。可选能力 `MultiFilePicker` 让系统文件选择器一次返回多个文件，`SharedFileSource` 消费其他 App 分享进来的 HTML
文件（Android 由 `MainActivity` 接收 `SEND` / `SEND_MULTIPLE`，按次消费不落盘）；两者都返回带文件名与读取错误的 `PickedFile`，不支持时分别退回 `pickFile` / 空列表。`LocalDatabase` 是本地 SQLite 能力：Android / iOS 用 `sqflite` 系统
SQLite，功能层只写 SQL 并自行用 `PRAGMA user_version` 做迁移；解析 / 下载历史使用 `<support>/chengyu.db`，最近播放与在线缓存使用独立 `<support>/music.db`（避免共用 schema 版本）；Web 工厂返回 null，解析 / 下载历史退回 JSON sink，设置 / 主题 /
书签 / 账号 / 未完成任务仍用 JSON 文件。`MusicCacheStorage`（`capabilities/music_cache/`）是在线缓存文件能力：Android 在公共 Download 的相对目录下创建 / 探测目录、流式下载音频、写 / 移 / 删音频 / 封面 / 歌词文件，Android 10 首次写入申请公共存储权限，
不可写时不静默回退；Web / stub 不支持。`DownloadStorage` 单独描述媒体下载存储：`folder` 是相对文件夹名（空串表示存储根，默认 `chengyu`），由共享层 `normalizeDownloadFolder` 规范化；`displayPath`、`supportsFolderPicker`、工作区准备、
成品发布与清理都由能力层决定。可选的 `FolderDownloadStorage.publishFolder` 把多个成品放进 `<folder>/<同名文件夹>/`（Android 直写移动，失败或私有工作区时由 `saveFolderToDownloads` 走 MediaStore 回退；同批成品文件名重复会自动追加 `_2`、`_3` 不覆盖），
不支持的能力层可退回逐个 `publish`。可选的 `PlayableDownloadStorage` 在发布时额外返回每个成品的实际访问位置：Android 直写返回真实文件路径，MediaStore 回退返回 `content://media/...` URI；文件夹发布按传入顺序返回去重后的实际文件名与位置。`SystemProxyResolver`
/ `SystemHttpClients` / `createSystemHttpClient`（`capabilities/network/`）负责让 Dart 网络请求遵循 Android 系统代理：原生 `chengyu/network_proxy` 通道读取当前活动网络的 `LinkProperties.httpProxy` 与系统
`ProxySelector`，返回 `DIRECT` 或 `PROXY host:port`（含排除列表与 IPv6 地址格式化），应用不自行决定直连或代理；所有 `HttpClient` 调用点（音源接口 / 预检 / 封面 / 下载 / 解析 / 探测 / 同步 / 缓存 / Range 代理）统一接入，按规则复用客户端，规则变化后切换新客户端，非
Android IO 沿用环境代理，Web 由浏览器决定。`PlaybackEngine` 是回放能力：`playback_io.dart` 在 Android 用自建 Media3 控制层 `Media3VideoController`（`chengyu/media3_player`）播放视频、其余平台用 `video_player`，音频统一 `just_audio`；打开文件路径或 MediaStore URI 并读取图片字节，控制器提供时长 / 进度 / 播放状态 / 倍速 / 音量 / 缓冲 / 已缓冲区间 / 完成状态与
`loadVideoFrame` 预览抽帧与 `captureFrame` 精确截图（Android `chengyu/video_frames` 原生 `MediaMetadataRetriever`，失败返回 null；截图传当前滤镜参数），音频 `play()` 非阻塞；Android 控制器额外提供音轨 / 字幕轨、带样式 `subtitleCueDetails`、本地 `chapters`（MP4 / MKV 内嵌章节）、外挂字幕挂载、扩展画面滤镜（亮度 / 对比度 / 饱和度 / 色相 / 伽马 / 锐化）、均衡器、解码器偏好与 `supportsTracks` / `supportsEqualizer` 能力位，其它实现使用基类默认空实现；`PlaybackEngine.supportsVideoTracks` / `supportsVideoEqualizer` 是平台能力声明（Android Media3 为真、iOS 的 `video_player` 回退与 Web stub 为假），与控制器是否就绪无关，`VideoFeedSession` 在控制器创建前回退到它，保证「更多」面板的工具入口在在线视频解析 / 缓冲期间不闪变。`playback_stub.dart` 不支持；页面只通过 `MediaPlaybackController` 渲染视频画面与控制播放。`RemoteVideoPlaybackEngine` 额外接受本机回环流地址与 `progressive` / `dash` 提示，Android 交给 Media3 播放器、其余平台复用 `video_player` 并上报原生 `buffered` 区间。
`BackgroundPlaybackService`（`capabilities/playback/background_playback.dart`，`chengyu/background_playback`）提供后台播放前台服务的 `start / update / stop` 与 `actions` 动作流，Android 由 `MediaPlaybackService` 承载，其它平台 / 测试使用静默降级实现；`decodeTextBytes`（`capabilities/files/text_decoding*.dart`）负责字幕编码自动探测与平台代码页解码；`VideoFontLibrary` 管理应用私有目录下的字幕字体导入 / 加载 / 删除；`OnlineSubtitleSearchService` 与 `SubtitleHttpTransport`（`capabilities/subtitle_online/`）只在用户主动触发时发起 HTTPS 请求，凭据通过 `CredentialVault` 读取。
`MediaPlaybackController` 额外提供 `playWhenReady` 播放意图位（默认为 `playing`，Android `Media3VideoPlayer` 透出原生 `player.playWhenReady`），供 `VideoFeedSession` 驱动在线流控，避免缓冲态 `playing == false` 形成上游拉取死锁。
`RemoteVideoStreamer`（`capabilities/video_remote/`，Android）打开 `RemoteVideoStream`：本机回环 Range 代理按需放行流媒体并解密 CENC 字节，提供 `uri` / `format` / `prefetch(4s)` / `updatePlaybackState(position, playing, seek)` / `close()` 与 512 KB 密文块稀疏磁盘缓存 `RemoteVideoDiskCache`（`RemoteVideoCacheController`，默认 3 GB / 7 天 LRU）；失败统一成 `RemoteVideoFailure`（`UNSUPPORTED_PLATFORM` / `BAD_KEY` / `PROTECTED_CONTENT` / `MP4_UNSUPPORTED` / `NETWORK` / `TIMEOUT` / `CANCELLED` 等），Web / stub 返回不支持。密钥只在流内存中并随 `close()` 清零，日志与缓存索引均不包含链接、密钥或 Cookie。
`AudioFocusService` 在 `audio_focus_io.dart` 封装 `audio_session`（`AudioSessionConfiguration.music()` + 打断 / 拔出耳机事件，iOS 的开始 unknown 归一为可恢复打断），`audio_focus_stub.dart` 为空实现。Web 没有真实应用目录，
`prepareWorkspace` 返回 null；Web 媒体下载不上任务队列，由 `BrowserDownloader` 直接处理，也不保存本地播放位置；Web 隐藏音乐模块与本地视频模块。
