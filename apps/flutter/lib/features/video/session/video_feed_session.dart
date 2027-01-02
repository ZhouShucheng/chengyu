import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/playback/background_playback.dart';
import '../../../capabilities/playback/playback.dart';
import '../../../capabilities/video_feed/video_feed.dart';
import '../../../capabilities/video_remote/video_remote_types.dart';
import '../../../core/media/cancel.dart';
import 'video_models.dart';
import 'video_prefs_controller.dart';
import 'video_progress_store.dart';
import 'video_subtitle_timeline.dart';
import 'video_stores.dart';

/// 由控制器注入：某部剧某一集的播放地址（本地来源直接给文件位置）。
typedef VideoPlaybackResolver = Future<VideoFeedPlayback> Function(
  String seriesId,
  int episodeIndex, {
  String? qualityId,
  void Function(double progress)? onProgress,
  CancelToken? cancel,
});

enum VideoFeedStatus { idle, loading, ready, error }

/// 当前画面截图结果。
class VideoScreenshotResult {
  const VideoScreenshotResult({
    required this.ok,
    required this.message,
    this.path,
  });

  final bool ok;
  final String message;
  final String? path;
}

/// 竖滑视频流的播放会话：队列、当前剧 / 集、控制器与续播进度。
///
/// 同一时间只保留一个 `MediaPlaybackController`（手机上同时开多个解码器会
/// 被系统回收），切页先释放旧的再打开新的。
class VideoFeedSession extends ChangeNotifier {
  VideoFeedSession({
    required this.engine,
    required this.progress,
    required this.collection,
    required this.prefs,
    required this.resolvePlayback,
    VideoBookmarksStore? bookmarks,
    BackgroundPlaybackService? backgroundPlayback,
    math.Random? random,
    this.onPlaybackStarted,
  }) : bookmarks =
           bookmarks ?? VideoBookmarksStore(sink: MemoryVideoBookmarksSink()),
       _ownsBookmarks = bookmarks == null,
       backgroundPlayback =
           backgroundPlayback ?? createBackgroundPlaybackService(),
       _random = random ?? math.Random() {
    this.bookmarks.addListener(_onBookmarksChanged);
    _backgroundSubscription = this.backgroundPlayback.actions.listen(
      _onBackgroundAction,
    );
  }

  static const Duration _saveInterval = Duration(seconds: 5);

  /// 播放到结尾前多少秒内视为「看完」，清掉续播位置。
  static const Duration _finishedWindow = Duration(seconds: 2);

  final PlaybackEngine engine;
  final VideoProgressStore progress;
  final VideoCollectionStore collection;
  final VideoPrefsController prefs;
  final VideoPlaybackResolver resolvePlayback;
  final VideoBookmarksStore bookmarks;
  final bool _ownsBookmarks;
  final BackgroundPlaybackService backgroundPlayback;
  final math.Random _random;
  StreamSubscription<BackgroundPlaybackAction>? _backgroundSubscription;
  bool _backgroundActive = false;
  bool _backgroundSuppressed = false;
  final VoidCallback? onPlaybackStarted;

  List<VideoSeries> _queue = const [];
  int _index = 0;
  int _episodeIndex = 0;
  MediaPlaybackController? _controller;
  VideoFeedStatus _status = VideoFeedStatus.idle;
  String? _error;
  bool _disposed = false;
  bool _completed = false;
  bool _playIntent = false;
  int _token = 0;
  DateTime? _lastSaveAt;
  String? _qualityId;
  CancelToken? _resolveCancel;
  RemoteVideoStream? _stream;
  RemoteVideoFormat? _streamFormat;
  _PrefetchedPlayback? _prefetched;
  CancelToken? _prefetchCancel;
  String? _prefetchKey;
  int _prefetchGeneration = 0;
  bool _stopAfterEpisode = false;
  bool _sleepEpisodeTriggered = false;
  Duration? _abStart;
  Duration? _abEnd;
  bool _abLoopEnabled = true;
  bool _abPending = false;
  String _abContext = '';
  List<SubtitleTimelineCue> _externalTimeline = const [];

  List<VideoSeries> get queue => _queue;
  int get index => _index;
  int get episodeIndex => _episodeIndex;
  VideoFeedStatus get status => _status;
  String? get error => _error;
  RemoteVideoFormat? get streamFormat => _streamFormat;
  bool get stopAfterEpisode => _stopAfterEpisode;
  VideoPlaybackMode get playbackMode => prefs.playbackMode;
  List<VideoChapter> get chapters =>
      _controller?.chapters ?? const <VideoChapter>[];

  Duration? get abStart => _abStart;
  Duration? get abEnd => _abEnd;
  bool get abLoopReady => _abStart != null && _abEnd != null;
  bool get abLoopActive => abLoopReady && _abLoopEnabled;

  VideoChapter? get currentChapter {
    final list = chapters;
    if (list.isEmpty) return null;
    final pos = position;
    VideoChapter? current;
    for (final chapter in list) {
      if (chapter.start <= pos) {
        current = chapter;
      } else {
        break;
      }
    }
    return current ?? list.first;
  }

  bool get hasQueue => _queue.isNotEmpty;

  VideoSeries? get currentSeries =>
      _index >= 0 && _index < _queue.length ? _queue[_index] : null;

  MediaPlaybackController? get controller => _controller;

  List<PlaybackBufferedRange> get bufferedRanges =>
      _controller?.bufferedRanges ?? const <PlaybackBufferedRange>[];

  bool get playing => _controller?.playing ?? false;
  bool get buffering => _controller?.buffering ?? false;
  bool get completed => _completed || (_controller?.completed ?? false);
  Duration get position => _controller?.position ?? Duration.zero;
  Duration get duration => _controller?.duration ?? Duration.zero;
  double? get aspectRatio => _controller?.aspectRatio;

  /// 控制器就绪后按实际播放器能力，未就绪时按引擎声明的平台能力。
  ///
  /// 在线视频解析 / 缓冲首片期间控制器还不存在；若此时按 `false` 处理，
  /// 「更多」面板会先少掉音轨 / 字幕 / 滤镜等入口（「字幕」页签整页消失），
  /// 加载完成后又突然出现，因此这里回退到引擎能力，让入口始终稳定。
  bool get supportsTracks =>
      _controller?.supportsTracks ?? engine.supportsVideoTracks;
  bool get supportsEqualizer =>
      _controller?.supportsEqualizer ?? engine.supportsVideoEqualizer;
  List<MediaAudioTrack> get audioTracks =>
      _controller?.audioTracks ?? const <MediaAudioTrack>[];
  List<MediaSubtitleTrack> get subtitleTracks =>
      _controller?.subtitleTracks ?? const <MediaSubtitleTrack>[];
  List<String> get subtitleCues =>
      _controller?.subtitleCues ?? const <String>[];

  /// 当前用于 Flutter 字幕浮层的 cue：外挂字幕走 Dart 时间轴（应用延迟 / 速度校准），
  /// 内嵌字幕沿用原生解析结果。
  List<MediaSubtitleCue> get renderedSubtitleCues {
    final tracks = subtitleTracks;
    final externalSelected = tracks.any(
      (track) => track.selected && track.external,
    );
    if (externalSelected && _externalTimeline.isNotEmpty) {
      final options = prefs.subtitleOptions;
      final active = activeSubtitleTimeline(
        _externalTimeline,
        position,
        delayMs: options.delayMs,
        speed: options.speed,
      );
      return [
        for (final cue in active)
          MediaSubtitleCue(
            text: cue.text,
            foregroundColor: cue.foregroundColor,
            backgroundColor: cue.backgroundColor,
            bold: cue.bold,
            italic: cue.italic,
            underline: cue.underline,
          ),
      ];
    }
    final details =
        _controller?.subtitleCueDetails ?? const <MediaSubtitleCue>[];
    if (details.isNotEmpty) return details;
    return [for (final text in subtitleCues) MediaSubtitleCue(text: text)];
  }

  String get decoderName => _controller?.decoderName ?? '';

  bool get isFavorite {
    final series = currentSeries;
    return series != null && collection.isFavorite(series.id);
  }

  String? get currentBookmarkKey {
    final series = currentSeries;
    if (series == null) return null;
    return _progressKey(series, _episodeIndex);
  }

  List<VideoBookmark> get currentBookmarks {
    final key = currentBookmarkKey;
    if (key == null) return const <VideoBookmark>[];
    return bookmarks.listFor(key);
  }

  VideoQualityOption? get selectedQuality {
    final series = currentSeries;
    if (series == null) return null;
    final options = series.qualityOptions;
    for (final option in options) {
      if (option.selected) return option;
    }
    return options.isEmpty ? null : options.first;
  }

  String get queueStepKey =>
      currentSeries == null ? '' : '${currentSeries!.id}#$_index';

  /// PageView 的页 key：同一部剧在历史里出现两次时也能区分。
  String entryKeyAt(int index) {
    if (index < 0 || index >= _queue.length) return 'entry-$index';
    return '${_queue[index].id}#$index';
  }

  Future<void> playQueue(
    List<VideoSeries> items, {
    int startIndex = 0,
    int initialEpisode = 0,
    bool autoPlay = true,
  }) async {
    if (_disposed) return;
    if (items.isEmpty) {
      await close();
      return;
    }
    await _persistProgress();
    _cancelPrefetch();
    await _disposeController();
    _lastSaveAt = null;
    _qualityId = null;
    _queue = List<VideoSeries>.of(items);
    _index = startIndex.clamp(0, _queue.length - 1);
    _episodeIndex = initialEpisode.clamp(0, _queue[_index].episodeCount - 1);
    notifyListeners();
    await _activate(
      _index,
      play: autoPlay,
      episode: _episodeIndex,
      persistBefore: false,
    );
  }

  /// 追加到当前窗口之后，去重（已出现的剧不再加）。
  Future<void> appendToQueue(
    List<VideoSeries> items, {
    bool continueIfCompleted = true,
  }) async {
    if (_disposed || items.isEmpty) return;
    final known = <String>{for (final item in _queue) item.id};
    final added = <VideoSeries>[];
    for (final item in items) {
      if (!known.add(item.id)) continue;
      added.add(item);
    }
    if (added.isEmpty) return;
    _queue = [..._queue, ...added];
    notifyListeners();
    if (continueIfCompleted && completed && _index < _queue.length - 1) {
      await _activate(_index + 1, play: true);
    }
  }

  /// 用户上下滑或程序跳转；[play] 为空时沿用当前播放状态。
  Future<void> jumpTo(int index, {bool? play}) async {
    if (_disposed || index < 0 || index >= _queue.length) return;
    await _activate(index, play: play ?? playing);
  }

  Future<void> skipNext() async {
    if (_index >= _queue.length - 1) return;
    await _activate(_index + 1, play: playing);
  }

  Future<void> skipPrevious() async {
    if (_index <= 0) return;
    await _activate(_index - 1, play: playing);
  }

  /// 切换同一部剧的集（多集来源才用得到）。
  ///
  /// 先按旧集落盘再换集；原来在播就自动播新集，原来暂停就保持暂停。
  Future<void> setEpisode(int episode) async {
    final series = currentSeries;
    if (series == null) return;
    final next = episode.clamp(0, series.episodeCount - 1);
    if (next == _episodeIndex) return;
    await _activate(
      _index,
      play: playing || _status == VideoFeedStatus.error,
      episode: next,
    );
  }

  Future<void> togglePlay() async {
    if (_disposed) return;
    if (_status == VideoFeedStatus.error) {
      await retry();
      return;
    }
    final controller = _controller;
    if (controller == null) {
      await _activate(_index, play: true);
      return;
    }
    if (controller.playing) {
      _playIntent = false;
      await controller.pause();
      _cancelPrefetch();
      _syncStreamState();
      await _persistProgress();
    } else {
      final wasCompleted = completed;
      _playIntent = true;
      _backgroundSuppressed = false;
      _completed = false;
      if (controller.completed || wasCompleted) {
        _stream?.updatePlaybackState(
          Duration.zero,
          playing: _playIntent,
          seek: true,
        );
        await controller.seek(Duration.zero);
      }
      onPlaybackStarted?.call();
      _syncStreamState();
      await controller.play();
      _syncStreamState();
    }
    notifyListeners();
  }

  Future<void> seek(Duration position) async {
    final controller = _controller;
    if (controller == null) return;
    final max = controller.duration;
    final clamped = position < Duration.zero
        ? Duration.zero
        : (max > Duration.zero && position > max ? max : position);
    _completed = false;
    _cancelPrefetch();
    _stream?.updatePlaybackState(clamped, playing: _playIntent, seek: true);
    await controller.seek(clamped);
    _syncStreamState();
    notifyListeners();
  }

  Future<void> setSpeed(double speed) async {
    prefs.setSpeed(speed);
    await _controller?.setSpeed(prefs.speed);
    notifyListeners();
  }

  /// 长按无级变速：只临时改控制器倍速，不写入偏好（松手恢复）。
  Future<void> setTemporarySpeed(double speed) async {
    final value = speed.clamp(0.2, 4.0).toDouble();
    await _controller?.setSpeed(value);
    notifyListeners();
  }

  /// 在线来源切档：重新解析同一集，保留位置与播放状态。
  ///
  /// 本地来源只有单档，传入不同档位不会触发重载。
  Future<void> setQuality(VideoQualityOption option) async {
    if (_disposed) return;
    final series = currentSeries;
    if (series == null || !series.isRemote) return;
    final id = option.id ?? '${option.shortSide ?? ''}';
    if (_qualityId == id) return;
    final controller = _controller;
    final position = controller?.position ?? Duration.zero;
    final wasPlaying = _playIntent || (controller?.playing ?? false);
    final previousQualityId = _qualityId;
    _qualityId = id;
    await _activate(
      _index,
      play: wasPlaying,
      episode: _episodeIndex,
      qualityId: id,
      resumeAt: position,
    );
    if (_status == VideoFeedStatus.error && !_disposed) {
      _qualityId = previousQualityId;
    }
  }

  void setFit(VideoFitMode fit) {
    prefs.setFit(fit);
    notifyListeners();
  }

  Future<void> setMuted(bool muted) async {
    prefs.setMuted(muted);
    await _controller?.setVolume(prefs.muted ? 0.0 : 1.0);
    notifyListeners();
  }

  Future<void> toggleMuted() => setMuted(!prefs.muted);

  void setMirror(bool mirror) {
    prefs.setMirror(mirror);
    notifyListeners();
  }

  void toggleMirror() => setMirror(!prefs.mirror);

  void setAmbientMode(bool enabled) {
    prefs.setAmbientMode(enabled);
    notifyListeners();
  }

  void toggleAmbientMode() => setAmbientMode(!prefs.ambientMode);

  Future<void> selectAudioTrack(String? id) async {
    await _controller?.selectAudioTrack(id);
    notifyListeners();
  }

  Future<void> selectSubtitleTrack(String? id) async {
    await _controller?.selectSubtitleTrack(id);
    notifyListeners();
  }

  Future<void> mountSubtitle({
    required String path,
    required String label,
    String? language,
    String? mimeType,
    String? timelineText,
  }) async {
    await _controller?.addExternalSubtitle(
      path: path,
      label: label,
      language: language,
      mimeType: mimeType,
    );
    _externalTimeline = timelineText == null || timelineText.trim().isEmpty
        ? const []
        : parseSubtitleTimeline(timelineText, mimeType: mimeType);
    notifyListeners();
  }

  Future<void> setVideoFilter(VideoFilterSettings filter) async {
    prefs.setVideoFilter(filter);
    await _controller?.setVideoFilter(filter);
    notifyListeners();
  }

  Future<void> setEqualizer(VideoEqualizerSettings settings) async {
    prefs.setEqualizer(settings);
    await _controller?.setEqualizer(settings);
    notifyListeners();
  }

  Future<void> setDecoderPreference(VideoDecoderPreference preference) async {
    if (prefs.decoderPreference == preference) return;
    prefs.setDecoderPreference(preference);
    await _controller?.setDecoderPreference(preference);
    notifyListeners();
  }

  void setStopAfterEpisode(bool value) {
    if (_stopAfterEpisode == value) return;
    _stopAfterEpisode = value;
    _sleepEpisodeTriggered = false;
    notifyListeners();
  }

  /// 设置 / 切换播放模式并持久化。
  Future<void> setPlaybackMode(VideoPlaybackMode mode) async {
    if (prefs.playbackMode == mode) return;
    prefs.setPlaybackMode(mode);
    notifyListeners();
  }

  /// 记录当前进度为 A 点；若已有 B 点且不大于 A，则清掉旧 B 点。
  bool setAbStart() {
    if (_controller == null) return false;
    _abStart = position;
    final end = _abEnd;
    if (end != null && end <= _abStart!) _abEnd = null;
    _abLoopEnabled = true;
    notifyListeners();
    return true;
  }

  /// 记录当前进度为 B 点；未设 A 点或 B 不大于 A 时拒绝。
  bool setAbEnd() {
    if (_controller == null) return false;
    final start = _abStart;
    final current = position;
    if (start == null || current <= start) return false;
    _abEnd = current;
    _abLoopEnabled = true;
    notifyListeners();
    return true;
  }

  void toggleAbLoop() {
    if (!abLoopReady) return;
    _abLoopEnabled = !_abLoopEnabled;
    notifyListeners();
  }

  void clearAbLoop() {
    if (_abStart == null && _abEnd == null) return;
    _abStart = null;
    _abEnd = null;
    _abLoopEnabled = true;
    _abPending = false;
    notifyListeners();
  }

  Future<void> seekToChapter(VideoChapter chapter) => seek(chapter.start);

  /// 截取当前画面并保存到下载目录；在线流或不支持的平台返回明确提示。
  Future<VideoScreenshotResult> captureScreenshot(AppFiles? files) async {
    if (files == null) {
      return const VideoScreenshotResult(ok: false, message: '当前无法保存截图');
    }
    final controller = _controller;
    final series = currentSeries;
    if (controller == null || series == null) {
      return const VideoScreenshotResult(ok: false, message: '暂无可截取的画面');
    }
    if (series.isRemote || _stream != null) {
      return const VideoScreenshotResult(ok: false, message: '在线视频暂不支持截图');
    }
    Uint8List? bytes;
    try {
      bytes = await controller
          .captureFrame(filter: prefs.videoFilter)
          .timeout(const Duration(seconds: 6));
    } catch (_) {
      bytes = null;
    }
    if (bytes == null || bytes.isEmpty) {
      return const VideoScreenshotResult(ok: false, message: '当前视频无法截图');
    }
    try {
      final support = await files.supportDir();
      if (support.isEmpty) {
        return const VideoScreenshotResult(ok: false, message: '当前无法保存截图');
      }
      final now = DateTime.now();
      final stamp =
          '${now.year}'
          '${now.month.toString().padLeft(2, '0')}'
          '${now.day.toString().padLeft(2, '0')}-'
          '${now.hour.toString().padLeft(2, '0')}'
          '${now.minute.toString().padLeft(2, '0')}'
          '${now.second.toString().padLeft(2, '0')}';
      final safeTitle = _safeScreenshotToken(series.title);
      final path = '$support/video-screenshots/$stamp-$safeTitle.jpg';
      await files.writeBytes(path, bytes);
      final saved = await files.saveToDownloads(
        path,
        '成屿_${safeTitle}_$stamp.jpg',
      );
      return VideoScreenshotResult(ok: true, message: '截图已保存', path: saved);
    } catch (_) {
      return const VideoScreenshotResult(ok: false, message: '截图保存失败');
    }
  }

  String _safeScreenshotToken(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[^\w\u4e00-\u9fff-]+'), '_');
    if (cleaned.isEmpty) return 'video';
    return cleaned.length > 40 ? cleaned.substring(0, 40) : cleaned;
  }

  /// 后台播放开关（持久化并同步前台服务）。
  Future<void> setBackgroundPlayback(bool enabled) async {
    _backgroundSuppressed = false;
    prefs.setBackgroundPlayback(enabled);
    await _syncBackgroundPlayback();
    notifyListeners();
  }

  bool consumeSleepEpisodeTriggered() {
    if (!_sleepEpisodeTriggered) return false;
    _sleepEpisodeTriggered = false;
    return true;
  }

  Future<VideoBookmark?> addBookmark({String? label}) async {
    final key = currentBookmarkKey;
    if (key == null || _disposed) return null;
    final bookmark = await bookmarks.add(key, position, label: label);
    notifyListeners();
    return bookmark;
  }

  Future<void> renameBookmark(String id, String label) async {
    final key = currentBookmarkKey;
    if (key == null || _disposed) return;
    await bookmarks.rename(key, id, label);
    notifyListeners();
  }

  Future<void> removeBookmark(String id) async {
    final key = currentBookmarkKey;
    if (key == null || _disposed) return;
    await bookmarks.remove(key, id);
    notifyListeners();
  }

  Future<void> jumpToBookmark(VideoBookmark bookmark) async {
    await seek(bookmark.position);
  }

  Future<bool> toggleFavorite() async {
    final series = currentSeries;
    if (series == null) return false;
    final added = await collection.toggleFavorite(series);
    notifyListeners();
    return added;
  }

  Future<void> retry() async {
    await _activate(_index, play: true);
  }

  Future<void> pause() async {
    if (_disposed) return;
    _playIntent = false;
    _cancelPrefetch();
    await _controller?.pause();
    if (_disposed) return;
    unawaited(_syncBackgroundPlayback());
    _syncStreamState();
    await _persistProgress();
    if (_disposed) return;
    notifyListeners();
  }

  Future<void> close() async {
    if (_disposed) return;
    _playIntent = false;
    _token++;
    _resolveCancel?.cancel();
    _resolveCancel = null;
    _cancelPrefetch();
    await _persistProgress();
    await _disposeController();
    _queue = const [];
    _index = 0;
    _episodeIndex = 0;
    _qualityId = null;
    _streamFormat = null;
    _stopAfterEpisode = false;
    _sleepEpisodeTriggered = false;
    _abStart = null;
    _abEnd = null;
    _abContext = '';
    _externalTimeline = const [];
    await _stopBackgroundPlayback();
    _status = VideoFeedStatus.idle;
    _error = null;
    _completed = false;
    notifyListeners();
  }

  String _progressKey(VideoSeries series, int episode) =>
      '${series.id}#$episode';

  Future<void> _activate(
    int index, {
    bool play = true,
    int? episode,
    bool persistBefore = true,
    String? qualityId,
    Duration? resumeAt,
  }) async {
    if (_disposed || _queue.isEmpty) return;
    if (persistBefore) await _persistProgress();
    if (_disposed) return;
    final safeIndex = index.clamp(0, _queue.length - 1);
    final indexChanged = safeIndex != _index;
    _index = safeIndex;
    if (indexChanged && qualityId == null) {
      _qualityId = null;
    }
    final series = _queue[safeIndex];
    if (episode != null) {
      _episodeIndex = episode.clamp(0, series.episodeCount - 1);
    } else if (indexChanged || _episodeIndex >= series.episodeCount) {
      _episodeIndex = 0;
    }
    final currentEpisode = _episodeIndex;
    final abContext = '${series.id}#$currentEpisode';
    if (abContext != _abContext) {
      _abContext = abContext;
      _abStart = null;
      _abEnd = null;
      _abLoopEnabled = true;
      _abPending = false;
      _externalTimeline = const [];
    }
    _backgroundSuppressed = false;
    final effectiveQuality = qualityId ?? _qualityId;
    final ready = _prefetched;
    final matchingPrefetch =
        ready != null &&
        ready.seriesId == series.id &&
        ready.episode == currentEpisode &&
        ready.qualityId == effectiveQuality;
    if (matchingPrefetch) {
      _prefetched = null;
      _cancelPrefetchTaskOnly();
    } else {
      _cancelPrefetch();
    }

    final token = ++_token;
    _resolveCancel?.cancel();
    final resolveCancel = CancelToken();
    _resolveCancel = resolveCancel;

    _status = VideoFeedStatus.loading;
    _error = null;
    _completed = false;
    _playIntent = play;
    notifyListeners();
    onPlaybackStarted?.call();

    await _disposeController();
    _lastSaveAt = null;

    try {
      final playback = matchingPrefetch
          ? ready.playback
          : await resolvePlayback(
              series.id,
              currentEpisode,
              qualityId: effectiveQuality,
              cancel: resolveCancel,
              onProgress: (_) {},
            );
      if (_disposed || token != _token) {
        if (!matchingPrefetch) {
          await playback.remoteStream?.close();
        }
        return;
      }

      if (playback.episodes != null ||
          playback.qualities.isNotEmpty ||
          playback.totalEpisodes != null) {
        final updated = _queue[safeIndex].copyWith(
          episodes: [
            for (final episode in playback.episodes ?? const [])
              VideoEpisodeInfo(
                index: episode.index,
                title: episode.title,
                location: episode.location,
                duration: episode.duration,
                episodeId: episode.episodeId,
              ),
          ],
          qualities: [
            for (final quality in playback.qualities)
              VideoQualityOption(
                id: quality.id,
                label: quality.label,
                shortSide: quality.shortSide,
                codec: quality.codec,
                bitrate: quality.bitrate,
                sizeBytes: quality.sizeBytes,
                selected: quality.selected,
              ),
          ],
          totalEpisodes: playback.totalEpisodes,
        );
        _queue[safeIndex] = updated;
        if (playback.qualities.isNotEmpty) {
          for (final quality in playback.qualities) {
            if (quality.selected) {
              _qualityId = quality.id;
              break;
            }
          }
        }
        notifyListeners();
      }

      final current = _queue[safeIndex];
      final stream = playback.remoteStream;
      final location = playback.location;
      if (location == null && stream == null) {
        throw const VideoFeedException('REMOTE_UNSUPPORTED', '这一集暂时没有可播放的地址。');
      }
      MediaPlaybackController controller;
      if (stream != null) {
        final playbackEngine = engine;
        if (playbackEngine is! RemoteVideoPlaybackEngine) {
          await stream.close();
          throw const VideoFeedException(
            'REMOTE_UNSUPPORTED',
            '当前播放器暂不支持在线视频流。',
          );
        }
        try {
          stream.updatePlaybackState(resumeAt ?? Duration.zero, playing: play);
          controller = await (playbackEngine as RemoteVideoPlaybackEngine)
              .openRemoteVideo(
                RemoteVideoPlaybackSource(
                  url: stream.uri.toString(),
                  format: stream.format == RemoteVideoFormat.dash
                      ? RemoteVideoPlaybackFormat.dash
                      : RemoteVideoPlaybackFormat.progressive,
                ),
              );
        } catch (_) {
          await stream.close();
          rethrow;
        }
        if (_disposed || token != _token) {
          unawaited(controller.close());
          await stream.close();
          return;
        }
        _stream = stream;
        _streamFormat = stream.format;
      } else {
        _streamFormat = null;
        controller = await engine.openVideo(location!);
      }
      if (_disposed || token != _token) {
        unawaited(controller.close());
        if (stream != null && _stream == stream) {
          _stream = null;
          await stream.close();
        }
        return;
      }
      _controller = controller;
      controller.addListener(_onControllerChanged);
      _syncStreamState();

      if (prefs.speed != 1) await controller.setSpeed(prefs.speed);
      if (prefs.muted) await controller.setVolume(0.0);
      if (prefs.decoderPreference != VideoDecoderPreference.auto) {
        await controller.setDecoderPreference(prefs.decoderPreference);
      }
      if (!prefs.videoFilter.isDefault) {
        await controller.setVideoFilter(prefs.videoFilter);
      }
      if (prefs.equalizer.enabled) {
        await controller.setEqualizer(prefs.equalizer);
      }
      if (_disposed || token != _token) return;

      final saved =
          resumeAt ??
          await progress.load(_progressKey(current, currentEpisode));
      if (_disposed || token != _token) return;
      if (saved != null && saved > Duration.zero) {
        final total = controller.duration;
        if (total <= Duration.zero || saved < total - _finishedWindow) {
          _stream?.updatePlaybackState(saved, playing: _playIntent, seek: true);
          await controller.seek(saved);
          _syncStreamState();
        }
      }
      if (_disposed || token != _token) return;

      _status = VideoFeedStatus.ready;
      unawaited(
        collection.markPlayed(
          current,
          episodeIndex: currentEpisode,
          position: saved ?? Duration.zero,
        ),
      );
      if (play) await controller.play();
      unawaited(_syncBackgroundPlayback());
      _syncStreamState();
      notifyListeners();
    } catch (error) {
      if (_disposed || token != _token) return;
      _status = VideoFeedStatus.error;
      _error = _readable(error);
      notifyListeners();
    }
  }

  void _syncStreamState() {
    final stream = _stream;
    if (stream == null) return;
    final controller = _controller;
    // 用播放意图而非 controller.playing 驱动上游流控：ExoPlayer 在缓冲中
    // `isPlaying` 为 false，若传它会导致流控闸门挂起拉取、形成缓冲死锁。
    stream.updatePlaybackState(
      controller?.position ?? Duration.zero,
      playing: _playIntent,
    );
  }

  void _cancelPrefetchTaskOnly() {
    _prefetchCancel?.cancel();
    _prefetchCancel = null;
    _prefetchGeneration++;
    _prefetchKey = null;
  }

  void _cancelPrefetch() {
    _cancelPrefetchTaskOnly();
    final ready = _prefetched;
    _prefetched = null;
    if (ready != null) {
      unawaited(ready.playback.remoteStream?.close() ?? Future.value());
    }
  }

  void _maybePrefetchNext() {
    if (_disposed || _status != VideoFeedStatus.ready) return;
    final controller = _controller;
    final series = currentSeries;
    if (controller == null || series == null || !series.isRemote) return;
    if (!controller.playing) return;
    final nextEpisode = _episodeIndex + 1;
    if (nextEpisode >= series.episodeCount) return;
    final total = controller.duration;
    if (total <= Duration.zero) return;
    final remaining = total - controller.position;
    // 剩余 ≤ 15 秒且正在播放时预取下一集开头 4 秒；只预取同一部剧的下一集。
    if (remaining <= Duration.zero || remaining > const Duration(seconds: 15)) {
      return;
    }
    final quality = _qualityId;
    final key = '${series.id}#$nextEpisode#$quality';
    if (_prefetchKey == key) return;
    if (_prefetched != null) return;
    _cancelPrefetch();
    final generation = ++_prefetchGeneration;
    final cancel = CancelToken();
    _prefetchCancel = cancel;
    _prefetchKey = key;
    final targetSeries = series.id;
    final task = () async {
      VideoFeedPlayback? playback;
      try {
        playback = await resolvePlayback(
          targetSeries,
          nextEpisode,
          qualityId: quality,
          cancel: cancel,
          onProgress: (_) {},
        );
        if (_disposed ||
            generation != _prefetchGeneration ||
            cancel.isCanceled) {
          await playback.remoteStream?.close();
          return;
        }
        final stream = playback.remoteStream;
        if (stream == null) return;
        try {
          await stream.prefetch(const Duration(seconds: 4), cancel: cancel);
        } catch (_) {
          await stream.close();
          return;
        }
        if (_disposed ||
            generation != _prefetchGeneration ||
            cancel.isCanceled) {
          await stream.close();
          return;
        }
        _prefetched = _PrefetchedPlayback(
          seriesId: targetSeries,
          episode: nextEpisode,
          qualityId: quality,
          playback: playback,
        );
      } catch (_) {
        await playback?.remoteStream?.close();
      } finally {
        // 失败也保留本次预取键，避免播放尾部每 100ms 重复请求失败。
        if (generation == _prefetchGeneration) {
          _prefetchCancel = null;
        }
      }
    }();
    // 让测试与调度有机会观察异步预取；任务内部吞掉失败并释放资源。
    unawaited(task);
  }

  void _onControllerChanged() {
    if (_disposed) return;
    final controller = _controller;
    if (controller == null) return;
    final failure = controller.failure;
    if (failure != null && _status != VideoFeedStatus.error) {
      _status = VideoFeedStatus.error;
      _error = _readable(failure);
    }
    final abStart = _abStart;
    final abEnd = _abEnd;
    if (_abLoopEnabled &&
        abStart != null &&
        abEnd != null &&
        !_abPending &&
        (controller.playing || controller.completed) &&
        controller.position >= abEnd) {
      unawaited(_loopAbSegment(abStart, replay: controller.completed));
    } else if (controller.completed && !_completed) {
      _completed = true;
      unawaited(_persistProgress(completed: true));
      unawaited(_advanceEpisodeIfNeeded());
    }
    _maybePersistTick();
    unawaited(_syncBackgroundPlayback());
    _syncStreamState();
    _maybePrefetchNext();
    notifyListeners();
  }

  /// 播完当前集后按「播完本集结束」/ 播放模式决定下一项。
  Future<void> _advanceEpisodeIfNeeded() async {
    if (_disposed || !_completed) return;
    if (_stopAfterEpisode) {
      _stopAfterEpisode = false;
      _sleepEpisodeTriggered = true;
      notifyListeners();
      return;
    }
    final series = currentSeries;
    if (series == null) return;
    final mode = prefs.playbackMode;
    if (mode == VideoPlaybackMode.singleLoop) {
      await _replayCurrentEpisode();
      return;
    }
    if (mode == VideoPlaybackMode.shuffle) {
      final candidates = <({int queueIndex, int episode})>[];
      if (_queue.length > 1) {
        for (var i = 0; i < _queue.length; i++) {
          if (i != _index) candidates.add((queueIndex: i, episode: 0));
        }
      } else if (series.episodeCount > 1) {
        for (var ep = 0; ep < series.episodeCount; ep++) {
          if (ep != _episodeIndex) {
            candidates.add((queueIndex: _index, episode: ep));
          }
        }
      }
      if (candidates.isEmpty) return;
      final picked = candidates[_random.nextInt(candidates.length)];
      if (picked.queueIndex != _index) {
        await _activate(picked.queueIndex, play: true, episode: picked.episode);
      } else {
        await _activate(_index, play: true, episode: picked.episode);
      }
      return;
    }
    if (_episodeIndex < series.episodeCount - 1) {
      await _activate(_index, play: true, episode: _episodeIndex + 1);
      return;
    }
    if (mode == VideoPlaybackMode.sequence) return;
    final hasNextQueue = _index < _queue.length - 1;
    // 列表循环：先接队列下一项，到队尾回到第一项；单剧多集则回到第 1 集。
    if (_queue.length > 1) {
      await _activate(hasNextQueue ? _index + 1 : 0, play: true);
      return;
    }
    if (series.episodeCount > 1) {
      await _activate(_index, play: true, episode: 0);
    } else {
      await _replayCurrentEpisode();
    }
  }

  Future<void> _replayCurrentEpisode() async {
    final controller = _controller;
    if (controller == null) return;
    _completed = false;
    _playIntent = true;
    _stream?.updatePlaybackState(Duration.zero, playing: true, seek: true);
    await controller.seek(Duration.zero);
    await controller.play();
    _syncStreamState();
    notifyListeners();
  }

  Future<void> _loopAbSegment(Duration start, {required bool replay}) async {
    final controller = _controller;
    if (controller == null || _abPending) return;
    _abPending = true;
    try {
      _completed = false;
      if (replay) _playIntent = true;
      _stream?.updatePlaybackState(start, playing: _playIntent, seek: true);
      await controller.seek(start);
      if (replay && !controller.playing) await controller.play();
      _syncStreamState();
    } finally {
      _abPending = false;
    }
  }

  Future<void> _syncBackgroundPlayback() async {
    if (_disposed) return;
    final controller = _controller;
    final series = currentSeries;
    final shouldRun =
        prefs.backgroundPlayback &&
        !_backgroundSuppressed &&
        controller != null &&
        series != null &&
        _status == VideoFeedStatus.ready;
    if (!shouldRun) {
      await _stopBackgroundPlayback();
      return;
    }
    final title = series.title;
    final episode = _episodeIndex;
    final text = series.episodeCount > 1
        ? '第 ${episode + 1} 集 / 共 ${series.episodeCount} 集'
        : series.sourceLabel;
    final playing = controller.playing;
    if (_backgroundActive) {
      await backgroundPlayback.update(
        title: title,
        text: text,
        playing: playing,
      );
    } else {
      _backgroundActive = true;
      await backgroundPlayback.start(
        title: title,
        text: text,
        playing: playing,
      );
    }
  }

  Future<void> _stopBackgroundPlayback() async {
    if (!_backgroundActive) return;
    _backgroundActive = false;
    await backgroundPlayback.stop();
  }

  void _onBackgroundAction(BackgroundPlaybackAction action) {
    if (_disposed) return;
    switch (action) {
      case BackgroundPlaybackAction.play:
        _backgroundSuppressed = false;
        if (!playing) unawaited(togglePlay());
      case BackgroundPlaybackAction.pause:
        if (playing) unawaited(pause());
      case BackgroundPlaybackAction.stop:
        _backgroundSuppressed = true;
        unawaited(_stopFromBackground());
    }
  }

  Future<void> _stopFromBackground() async {
    await pause();
    await _stopBackgroundPlayback();
  }

  /// 播放中按时间节流落盘（不用周期定时器，避免测试里留下待定计时器）。
  void _maybePersistTick() {
    if (_status != VideoFeedStatus.ready) return;
    if (!(_controller?.playing ?? false)) return;
    final now = DateTime.now();
    final last = _lastSaveAt;
    if (last != null && now.difference(last) < _saveInterval) return;
    _lastSaveAt = now;
    unawaited(_persistProgress());
  }

  Future<void> _persistProgress({bool completed = false}) async {
    final controller = _controller;
    final series = currentSeries;
    if (controller == null || series == null) return;
    final position = controller.position;
    final duration = controller.duration;
    final key = _progressKey(series, _episodeIndex);
    if (completed ||
        (duration > Duration.zero && position >= duration - _finishedWindow)) {
      await progress.clear(key);
    } else if (position > Duration.zero) {
      await progress.save(key, position, duration);
    }
    if (position > Duration.zero) {
      unawaited(
        collection.updateProgress(
          series,
          position: position,
          episodeIndex: _episodeIndex,
        ),
      );
    }
  }

  Future<void> _disposeController() async {
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_onControllerChanged);
      try {
        await controller.close();
      } catch (_) {
        // 释放失败不影响切页
      }
    }
    final stream = _stream;
    _stream = null;
    if (stream != null) {
      try {
        await stream.close();
      } catch (_) {}
    }
  }

  String _readable(Object error) {
    if (error is VideoFeedException) return error.message;
    if (error is MediaPlaybackFailure) {
      return switch (error.kind) {
        MediaPlaybackFailureKind.network => '网络连接不上，检查网络后重试。',
        MediaPlaybackFailureKind.timeout => '加载超时，稍后重试。',
        MediaPlaybackFailureKind.http => '视频地址失效了，重新打开试试。',
        MediaPlaybackFailureKind.format => '这个视频格式播不了。',
        MediaPlaybackFailureKind.protectedContent => '这个视频有版权保护，播不了。',
        MediaPlaybackFailureKind.unknown => '播放失败了，重试一次。',
      };
    }
    if (error is StateError && error.message.isNotEmpty) return error.message;
    return '播放失败了，重试一次。';
  }

  void _onBookmarksChanged() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _token++;
    unawaited(_stopBackgroundPlayback());
    unawaited(_backgroundSubscription?.cancel());
    _backgroundSubscription = null;
    _stopAfterEpisode = false;
    _resolveCancel?.cancel();
    _resolveCancel = null;
    _cancelPrefetch();
    bookmarks.removeListener(_onBookmarksChanged);
    if (_ownsBookmarks) bookmarks.dispose();
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_onControllerChanged);
      unawaited(controller.close());
    }
    final stream = _stream;
    _stream = null;
    _streamFormat = null;
    if (stream != null) {
      unawaited(stream.close());
    }
    unawaited(collection.flush());
    unawaited(bookmarks.flush());
    super.dispose();
  }
}

class _PrefetchedPlayback {
  const _PrefetchedPlayback({
    required this.seriesId,
    required this.episode,
    required this.qualityId,
    required this.playback,
  });

  final String seriesId;
  final int episode;
  final String? qualityId;
  final VideoFeedPlayback playback;
}
