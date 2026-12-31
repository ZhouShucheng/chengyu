import 'package:chengyu_app/core/media/cancel.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/background_playback.dart';
import 'package:chengyu_app/capabilities/playback/playback.dart';
import 'package:chengyu_app/capabilities/player_system/player_system.dart';
import 'package:chengyu_app/capabilities/share/share.dart';
import 'package:chengyu_app/capabilities/video_feed/video_feed.dart';
import 'package:chengyu_app/capabilities/video_library/video_library.dart';
import 'package:chengyu_app/features/video/session/video_models.dart';
import 'package:chengyu_app/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

/// 可注入的播放能力：记录打开的位置，控制器状态可手动推进。
class FakeVideoEngine implements PlaybackEngine, RemoteVideoPlaybackEngine {
  FakeVideoEngine({
    this.duration = const Duration(minutes: 2),
    this.aspect,
    this.frameBytes,
    this.supportsTracks = false,
    this.supportsEqualizer = false,
    this.engineTracks,
    this.engineEqualizer,
  });

  final Duration duration;
  final double? aspect;
  final Uint8List? frameBytes;

  /// 控制器就绪后的能力（模拟具体视频的轨道解析结果）。
  final bool supportsTracks;
  final bool supportsEqualizer;

  /// 引擎声明的平台能力；不传时跟随控制器能力，保持既有测试语义。
  final bool? engineTracks;
  final bool? engineEqualizer;
  final List<String> opened = <String>[];
  final List<String> openedRemote = <String>[];
  final List<RemoteVideoPlaybackFormat> openedRemoteFormats = [];
  final List<FakeVideoController> controllers = <FakeVideoController>[];

  @override
  bool get supported => true;

  @override
  bool get supportsVideoTracks => engineTracks ?? supportsTracks;

  @override
  bool get supportsVideoEqualizer => engineEqualizer ?? supportsEqualizer;

  @override
  Future<MediaPlaybackController> openVideo(DownloadLocation location) async {
    opened.add(location.value);
    final controller = FakeVideoController(
      duration: duration,
      initialAspect: aspect,
      frameBytes: frameBytes,
      supportsTracks: supportsTracks,
      supportsEqualizer: supportsEqualizer,
    );
    controllers.add(controller);
    return controller;
  }

  @override
  Future<MediaPlaybackController> openRemoteVideo(
    RemoteVideoPlaybackSource source,
  ) async {
    openedRemote.add(source.url);
    openedRemoteFormats.add(source.format);
    final controller = FakeVideoController(
      duration: duration,
      initialAspect: aspect,
      frameBytes: frameBytes,
      supportsTracks: supportsTracks,
      supportsEqualizer: supportsEqualizer,
    );
    controllers.add(controller);
    return controller;
  }

  @override
  Future<MediaPlaybackController> openAudio(DownloadLocation location) =>
      Future.error(UnsupportedError('audio'));

  @override
  Future<Uint8List?> loadImage(DownloadLocation location) async => null;
}

/// 1x1 透明 PNG，进度条长按预览测试里当作抽帧结果。
final Uint8List kTestVideoFrameBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

class FakeVideoController extends MediaPlaybackController {
  FakeVideoController({
    required this.duration,
    double? initialAspect,
    this.frameBytes,
    this.supportsTracks = false,
    this.supportsEqualizer = false,
  }) : _aspect = initialAspect;

  @override
  final Duration duration;
  Uint8List? frameBytes;
  final List<Duration> frameRequests = <Duration>[];
  Duration _position = Duration.zero;
  bool _playing = false;
  bool _buffering = false;
  bool _completed = false;
  double _speed = 1;
  double volume = 1;
  double? _aspect;
  bool closed = false;
  List<PlaybackBufferedRange> _bufferedRanges = const [];

  List<Duration> seeks = <Duration>[];

  @override
  final bool supportsTracks;

  @override
  final bool supportsEqualizer;

  List<MediaAudioTrack> _audioTracks = const [];
  List<MediaSubtitleTrack> _subtitleTracks = const [];
  List<String> _cues = const [];
  List<MediaSubtitleCue> _cueDetails = const [];
  List<VideoChapter> _chapters = const [];
  final List<VideoFilterSettings> captureFilters = <VideoFilterSettings>[];
  bool failCapture = false;
  String _decoderName = '';
  VideoDecoderPreference _decoderPreference = VideoDecoderPreference.auto;
  final List<VideoFilterSettings> videoFilters = <VideoFilterSettings>[];
  final List<VideoEqualizerSettings> equalizers = <VideoEqualizerSettings>[];
  final List<VideoDecoderPreference> decoderPreferences =
      <VideoDecoderPreference>[];
  final List<String?> selectedAudio = <String?>[];
  final List<String?> selectedSubtitles = <String?>[];
  final List<Map<String, String?>> externalSubtitles = <Map<String, String?>>[];

  @override
  List<MediaAudioTrack> get audioTracks => _audioTracks;

  @override
  List<MediaSubtitleTrack> get subtitleTracks => _subtitleTracks;

  @override
  List<String> get subtitleCues => _cues;

  @override
  List<MediaSubtitleCue> get subtitleCueDetails => _cueDetails;

  @override
  List<VideoChapter> get chapters => _chapters;

  @override
  String get decoderName => _decoderName;

  @override
  VideoDecoderPreference get decoderPreference => _decoderPreference;

  void setTracks({
    List<MediaAudioTrack>? audioTracks,
    List<MediaSubtitleTrack>? subtitleTracks,
  }) {
    if (audioTracks != null) {
      _audioTracks = List<MediaAudioTrack>.unmodifiable(audioTracks);
    }
    if (subtitleTracks != null) {
      _subtitleTracks = List<MediaSubtitleTrack>.unmodifiable(subtitleTracks);
    }
    notifyListeners();
  }

  void setCues(List<String> cues) {
    _cues = List<String>.unmodifiable(cues);
    notifyListeners();
  }

  void setCueDetails(List<MediaSubtitleCue> cues) {
    _cueDetails = List<MediaSubtitleCue>.unmodifiable(cues);
    _cues = List<String>.unmodifiable([for (final cue in cues) cue.text]);
    notifyListeners();
  }

  void setChapters(List<VideoChapter> chapters) {
    _chapters = List<VideoChapter>.unmodifiable(chapters);
    notifyListeners();
  }

  @override
  Future<Uint8List?> captureFrame({
    VideoFilterSettings filter = VideoFilterSettings.neutral,
  }) async {
    captureFilters.add(filter);
    if (failCapture) return null;
    return frameBytes;
  }

  void setDecoderName(String name) {
    _decoderName = name;
    notifyListeners();
  }

  @override
  Future<void> selectAudioTrack(String? id) async {
    selectedAudio.add(id);
    _audioTracks = [
      for (final track in _audioTracks)
        MediaAudioTrack(
          id: track.id,
          label: track.label,
          language: track.language,
          codec: track.codec,
          channels: track.channels,
          selected: track.id == id,
        ),
    ];
    notifyListeners();
  }

  @override
  Future<void> selectSubtitleTrack(String? id) async {
    selectedSubtitles.add(id);
    _subtitleTracks = [
      for (final track in _subtitleTracks)
        MediaSubtitleTrack(
          id: track.id,
          label: track.label,
          language: track.language,
          external: track.external,
          selected: track.id == id,
        ),
    ];
    if (id == null) _cues = const [];
    notifyListeners();
  }

  @override
  Future<void> addExternalSubtitle({
    required String path,
    required String label,
    String? language,
    String? mimeType,
  }) async {
    externalSubtitles.add({
      'path': path,
      'label': label,
      'language': language,
      'mimeType': mimeType,
    });
    final id = 'external:${externalSubtitles.length}';
    _subtitleTracks = [
      for (final track in _subtitleTracks)
        MediaSubtitleTrack(
          id: track.id,
          label: track.label,
          language: track.language,
          external: track.external,
          selected: false,
        ),
      MediaSubtitleTrack(
        id: id,
        label: label,
        language: language ?? 'und',
        external: true,
        selected: true,
      ),
    ];
    notifyListeners();
  }

  @override
  Future<void> setVideoFilter(VideoFilterSettings filter) async {
    videoFilters.add(filter);
    notifyListeners();
  }

  @override
  Future<void> setEqualizer(VideoEqualizerSettings settings) async {
    equalizers.add(settings);
    notifyListeners();
  }

  @override
  Future<void> setDecoderPreference(VideoDecoderPreference preference) async {
    if (_decoderPreference == preference) return;
    _decoderPreference = preference;
    decoderPreferences.add(preference);
    _decoderName = switch (preference) {
      VideoDecoderPreference.auto => 'c2.android.avc.decoder',
      VideoDecoderPreference.hardware => 'c2.qti.avc.decoder',
      VideoDecoderPreference.software => 'c2.android.avc.decoder',
    };
    notifyListeners();
  }

  @override
  bool get playing => _playing;

  @override
  Duration get position => _position;

  @override
  bool get completed => _completed;

  @override
  double get speed => _speed;

  @override
  double? get aspectRatio => _aspect ?? 9 / 16;

  @override
  bool get buffering => _buffering;

  @override
  List<PlaybackBufferedRange> get bufferedRanges => _bufferedRanges;

  void setBufferedRanges(List<PlaybackBufferedRange> ranges) {
    _bufferedRanges = List.unmodifiable(ranges);
    notifyListeners();
  }

  void setBuffering(bool value) {
    _buffering = value;
    notifyListeners();
  }

  @override
  Widget buildVideoView(BuildContext context) {
    final t = context.tokens;
    return ColoredBox(color: t.colors.sunk);
  }

  @override
  Future<Uint8List?> loadVideoFrame(
    Duration position, {
    int width = 320,
    int height = 180,
  }) async {
    frameRequests.add(position);
    return frameBytes;
  }

  /// 模拟播放进度；播放到结尾时标记 completed。
  void advance(Duration delta) {
    _position = _position + delta;
    if (_position >= duration) {
      _position = duration;
      _completed = true;
      _playing = false;
    }
    notifyListeners();
  }

  void setAspect(double value) {
    _aspect = value;
    notifyListeners();
  }

  @override
  Future<void> play() async {
    _playing = true;
    _completed = false;
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    _playing = false;
    notifyListeners();
  }

  @override
  Future<void> seek(Duration position) async {
    seeks.add(position);
    _position = position > duration ? duration : position;
    _completed = false;
    notifyListeners();
  }

  @override
  Future<void> setSpeed(double speed) async {
    _speed = speed;
    notifyListeners();
  }

  @override
  Future<void> setVolume(double volume) async {
    this.volume = volume;
  }

  @override
  Future<void> close() async {
    closed = true;
    _playing = false;
  }
}

/// 可注入的本地视频库。
class FakeVideoLibrary implements VideoLibrary {
  FakeVideoLibrary({this.supported = true, this.items = const []});

  @override
  final bool supported;

  List<LocalVideoItem> items;
  int listCalls = 0;
  bool granted = true;

  @override
  Future<VideoLibraryPermission> permissionStatus() async =>
      granted ? VideoLibraryPermission.granted : VideoLibraryPermission.denied;

  @override
  Future<VideoLibraryPermission> requestPermission() async =>
      permissionStatus();

  @override
  Future<void> openSettings() async {}

  @override
  Future<List<LocalVideoItem>> listVideos() async {
    listCalls += 1;
    return items;
  }

  @override
  Future<Uint8List?> loadThumbnail(
    String uri, {
    int width = 320,
    int height = 320,
  }) async => null;
}

/// 生成一条本地单集剧。
VideoSeries fakeSeries(
  String title, {
  int index = 0,
  String folder = 'Download/chengyu',
  Duration duration = const Duration(minutes: 2),
  bool contentUri = false,
}) {
  final location = contentUri
      ? DownloadLocation.contentUri(
          'content://media/external/video/media/$index',
        )
      : DownloadLocation.file('/videos/$index.mp4');
  return VideoSeries(
    id: 'local:${location.kind.name}:${location.value}',
    title: title,
    sourceLabel: '本地视频',
    folder: folder,
    duration: duration,
    width: 1080,
    height: 1920,
    episodes: [
      VideoEpisodeInfo(
        index: 0,
        title: title,
        location: location,
        duration: duration,
      ),
    ],
  );
}

/// 生成一条多集剧（选集面板 / 后续在线来源用）。
VideoSeries fakeMultiEpisodeSeries(String title, {int episodes = 3}) {
  return VideoSeries(
    id: 'local:file:/videos/$title.mp4',
    title: title,
    sourceLabel: '红果短剧',
    duration: const Duration(minutes: 2),
    episodes: [
      for (var index = 0; index < episodes; index += 1)
        VideoEpisodeInfo(
          index: index,
          title: '第 ${index + 1} 集',
          location: DownloadLocation.file('/videos/$title.$index.mp4'),
          duration: const Duration(minutes: 2),
        ),
    ],
  );
}

/// 只按 excludeIds / limit 分页的假来源，用来测控制器的窗口补量。
class FakeVideoFeedSource implements VideoFeedSource {
  FakeVideoFeedSource({
    required this.total,
    this.sourceInfo = const VideoFeedSourceInfo(
      id: 'fake',
      name: '假来源',
      description: '测试用',
    ),
  });

  final int total;
  final VideoFeedSourceInfo sourceInfo;
  final List<VideoFeedQuery> queries = <VideoFeedQuery>[];

  @override
  VideoFeedSourceInfo get info => sourceInfo;

  @override
  Future<VideoFeedPage> fetchRecommendations(VideoFeedQuery query) async {
    queries.add(query);
    final excluded = query.excludeIds.toSet();
    final items = <VideoFeedItem>[];
    for (var index = 0; index < total; index += 1) {
      final id = 'fake:$index';
      if (excluded.contains(id)) continue;
      items.add(
        VideoFeedItem(
          id: id,
          title: '第 $index 部',
          source: '假来源',
          location: DownloadLocation.file('/videos/$index.mp4'),
          episodes: const [],
        ),
      );
      if (items.length >= query.limit) break;
    }
    return VideoFeedPage(
      items: items,
      nextCursor: null,
      hasMore: items.length < total,
    );
  }

  @override
  Future<VideoFeedItem> fetchSeries(String id) async =>
      throw const VideoFeedException('NOT_FOUND', '没有这部剧');

  @override
  Future<VideoFeedPlayback> resolvePlayback(
    String seriesId,
    int episodeIndex, {
    String? qualityId,
    void Function(double progress)? onProgress,
    CancelToken? cancel,
  }) async {
    final index = int.tryParse(seriesId.split(':').last) ?? 0;
    return VideoFeedPlayback(
      location: DownloadLocation.file('/videos/$index.mp4'),
    );
  }

  @override
  Future<void> close() async {}
}

/// 让测试里的进度条 / 时长文案有稳定数值。
Duration clampVideoDuration(Duration value, Duration total) =>
    value > total ? total : (value.isNegative ? Duration.zero : value);

int ratioPercent(Duration position, Duration total) {
  if (total <= Duration.zero) return 0;
  return math.min(
    100,
    (position.inMilliseconds * 100 / total.inMilliseconds).round(),
  );
}

/// 记录朝向与沉浸式调用，测试里不触碰真实系统栏。
class FakePlayerSystem implements PlayerSystem {
  FakePlayerSystem({this.pipSupported = true, this.pipResult = true});

  bool pipSupported;
  bool pipResult;
  final List<String> calls = <String>[];
  final List<double> pipAspectRatios = <double>[];
  final StreamController<bool> _pip = StreamController<bool>.broadcast();

  void emitPip(bool active) => _pip.add(active);

  @override
  Future<double> getBrightness() async => 0.5;

  @override
  Future<void> setBrightness(double value) async {}

  @override
  Future<void> resetBrightness() async {}

  @override
  Future<double> getVolume() async => 0.5;

  @override
  Future<void> setVolume(double value) async {}

  @override
  Future<void> lockPortrait() async => calls.add('portrait');

  @override
  Future<void> lockLandscape() async => calls.add('landscape');

  @override
  Future<void> restoreOrientation() async => calls.add('restore');

  @override
  Future<void> setImmersive(bool immersive) async =>
      calls.add(immersive ? 'immersive' : 'edge');

  @override
  Future<bool> supportsPictureInPicture() async => pipSupported;

  @override
  Future<bool> enterPictureInPicture({required double aspectRatio}) async {
    calls.add('pip');
    pipAspectRatios.add(aspectRatio);
    return pipResult;
  }

  @override
  Stream<bool> get pictureInPictureChanges => _pip.stream;
}

/// 可注入的字幕文件选择：实现 AppFiles + MultiFilePicker，记录写入路径。
class FakeSubtitleFiles implements AppFiles, MultiFilePicker, BinaryAppFiles {
  FakeSubtitleFiles({List<PickedFile>? picked}) : picked = picked ?? [];

  List<PickedFile> picked;
  final Map<String, List<int>> written = <String, List<int>>{};
  final Map<String, String> texts = <String, String>{};
  final List<({String source, String name})> savedToDownloads = [];
  List<int>? pickedFileBytes;
  int pickCalls = 0;

  @override
  Future<String> supportDir() async => '/tmp/video-subtitles';

  @override
  Future<String> downloadsDir() async => '/tmp/video-subtitles/downloads';

  @override
  Future<String?> readText(String path) async => texts[path];

  @override
  Future<void> writeText(String path, String content) async {
    texts[path] = content;
  }

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {
    written[path] = List<int>.of(bytes);
  }

  @override
  Future<List<int>?> pickFile() async => pickedFileBytes;

  @override
  Future<List<PickedFile>> pickFiles() async {
    pickCalls += 1;
    return picked;
  }

  @override
  Future<String> saveToDownloads(String sourcePath, String fileName) async {
    savedToDownloads.add((source: sourcePath, name: fileName));
    return 'Download/$fileName';
  }

  @override
  Future<void> deleteFile(String path) async {
    written.remove(path);
    texts.remove(path);
  }

  @override
  Future<List<int>?> readBytes(String path) async => written[path];

  @override
  Future<List<String>> listFiles(String path) async {
    final prefix = path.endsWith('/') ? path : '$path/';
    return [
      for (final key in written.keys)
        if (key.startsWith(prefix)) key.substring(prefix.length),
    ];
  }

  @override
  Future<void> createZip(String zipPath, Map<String, String> entries) async {}

  @override
  Future<int?> fileSize(String path) async => written[path]?.length;

  @override
  Future<List<String>> listSubdirs(String path) async => const [];

  @override
  Future<void> deleteDir(String path) async {}
}

/// 记录分享调用。
class FakeMediaShare implements MediaShare {
  final List<String> shared = <String>[];

  @override
  bool get supported => true;

  @override
  Future<void> shareFile(DownloadLocation location, {String? title}) async {
    shared.add(title ?? location.value);
  }
}

/// 记录后台播放服务调用并可注入通知栏动作。
class FakeBackgroundPlaybackService implements BackgroundPlaybackService {
  final StreamController<BackgroundPlaybackAction> _actions =
      StreamController<BackgroundPlaybackAction>.broadcast();
  final List<String> calls = <String>[];
  final List<({String title, String text, bool playing})> updates = [];

  void emit(BackgroundPlaybackAction action) => _actions.add(action);

  @override
  Stream<BackgroundPlaybackAction> get actions => _actions.stream;

  @override
  Future<void> start({
    required String title,
    required String text,
    required bool playing,
  }) async {
    calls.add('start');
    updates.add((title: title, text: text, playing: playing));
  }

  @override
  Future<void> update({
    required String title,
    required String text,
    required bool playing,
  }) async {
    calls.add('update');
    updates.add((title: title, text: text, playing: playing));
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
  }

  Future<void> close() => _actions.close();
}
