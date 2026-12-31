import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../files/app_files.dart';

/// 播放失败的大类：页面据此给出可读提示，不暴露底层实现细节。
enum MediaPlaybackFailureKind {
  network,
  timeout,
  http,
  format,
  protectedContent,
  unknown,
}

/// 播放器失败信息：保留错误码与简短信息，同时归入可读的失败类别。
class MediaPlaybackFailure implements Exception {
  const MediaPlaybackFailure({
    this.code = '',
    this.message = '',
    this.kind = MediaPlaybackFailureKind.unknown,
  });

  factory MediaPlaybackFailure.fromCode(String code, [String message = '']) {
    return MediaPlaybackFailure(
      code: code,
      message: message,
      kind: _classifyPlaybackFailure(code, message),
    );
  }

  final String code;
  final String message;
  final MediaPlaybackFailureKind kind;

  @override
  String toString() => message.isEmpty ? code : '$code: $message';
}

MediaPlaybackFailureKind _classifyPlaybackFailure(String code, String message) {
  final numeric = int.tryParse(code.trim());
  if (numeric != null) {
    // just_audio Android 端会把 ExoPlaybackException.TYPE_RENDERER (1) 作为错误码传回。
    if (numeric == 1) return MediaPlaybackFailureKind.format;
    if (numeric == 2002) return MediaPlaybackFailureKind.timeout;
    if (numeric == 2001 ||
        numeric == 2006 ||
        numeric == 2007 ||
        numeric == 2000) {
      return MediaPlaybackFailureKind.network;
    }
    if (numeric == 2003 ||
        numeric == 2004 ||
        numeric == 2005 ||
        numeric == 2008) {
      return MediaPlaybackFailureKind.http;
    }
    if (numeric >= 3000 && numeric < 6000) {
      return MediaPlaybackFailureKind.format;
    }
    if (numeric >= 6000 && numeric < 7000) {
      return MediaPlaybackFailureKind.protectedContent;
    }
  }
  final lower = message.toLowerCase();
  if (lower.contains('timeout') || lower.contains('timed out')) {
    return MediaPlaybackFailureKind.timeout;
  }
  if (lower.contains('cleartext') ||
      lower.contains('network') ||
      lower.contains('connection') ||
      lower.contains('unable to resolve host') ||
      lower.contains('failed to connect') ||
      lower.contains('socket') ||
      lower.contains('handshake') ||
      lower.contains('ssl')) {
    return MediaPlaybackFailureKind.network;
  }
  if (lower.contains('http') ||
      lower.contains('status code') ||
      lower.contains('403') ||
      lower.contains('404') ||
      lower.contains('410')) {
    return MediaPlaybackFailureKind.http;
  }
  if (lower.contains('drm') || lower.contains('license')) {
    return MediaPlaybackFailureKind.protectedContent;
  }
  if (lower.contains('parser') ||
      lower.contains('container') ||
      lower.contains('malformed') ||
      lower.contains('decoder') ||
      lower.contains('codec') ||
      lower.contains('unsupported') ||
      lower.contains('format')) {
    return MediaPlaybackFailureKind.format;
  }
  return MediaPlaybackFailureKind.unknown;
}

/// 视频已缓冲区间（媒体时间轴）。
class PlaybackBufferedRange {
  const PlaybackBufferedRange({required this.start, required this.end});

  final Duration start;
  final Duration end;
}

/// 视频解码器偏好：自动 / 优先硬件 / 优先软件。
enum VideoDecoderPreference { auto, hardware, software }

extension VideoDecoderPreferenceLabel on VideoDecoderPreference {
  String get label => switch (this) {
    VideoDecoderPreference.auto => '自动',
    VideoDecoderPreference.hardware => '硬件',
    VideoDecoderPreference.software => '软件',
  };
}

/// 视频画面滤镜：亮度 / 对比度 / 饱和度 / 色相 / 伽马 / 锐化。
///
/// 数值范围 [-1, 1]，0 表示原画（锐化负值视为不启用）。
class VideoFilterSettings {
  const VideoFilterSettings({
    this.brightness = 0,
    this.contrast = 0,
    this.saturation = 0,
    this.hue = 0,
    this.gamma = 0,
    this.sharpen = 0,
  });

  final double brightness;
  final double contrast;
  final double saturation;
  final double hue;
  final double gamma;
  final double sharpen;

  static const neutral = VideoFilterSettings();

  bool get isDefault =>
      brightness.abs() < 0.001 &&
      contrast.abs() < 0.001 &&
      saturation.abs() < 0.001 &&
      hue.abs() < 0.001 &&
      gamma.abs() < 0.001 &&
      sharpen.abs() < 0.001;

  VideoFilterSettings copyWith({
    double? brightness,
    double? contrast,
    double? saturation,
    double? hue,
    double? gamma,
    double? sharpen,
  }) {
    double clampValue(double? value, double fallback) =>
        (value ?? fallback).clamp(-1.0, 1.0).toDouble();
    return VideoFilterSettings(
      brightness: clampValue(brightness, this.brightness),
      contrast: clampValue(contrast, this.contrast),
      saturation: clampValue(saturation, this.saturation),
      hue: clampValue(hue, this.hue),
      gamma: clampValue(gamma, this.gamma),
      sharpen: clampValue(sharpen, this.sharpen),
    );
  }

  Map<String, Object?> toJson() => {
    'brightness': brightness,
    'contrast': contrast,
    'saturation': saturation,
    'hue': hue,
    'gamma': gamma,
    'sharpen': sharpen,
  };

  static VideoFilterSettings fromJson(Object? raw) {
    if (raw is! Map) return neutral;
    double read(String key) {
      final value = raw[key];
      return value is num ? value.toDouble().clamp(-1.0, 1.0).toDouble() : 0;
    }

    return VideoFilterSettings(
      brightness: read('brightness'),
      contrast: read('contrast'),
      saturation: read('saturation'),
      hue: read('hue'),
      gamma: read('gamma'),
      sharpen: read('sharpen'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is VideoFilterSettings &&
      other.brightness == brightness &&
      other.contrast == contrast &&
      other.saturation == saturation &&
      other.hue == hue &&
      other.gamma == gamma &&
      other.sharpen == sharpen;

  @override
  int get hashCode =>
      Object.hash(brightness, contrast, saturation, hue, gamma, sharpen);
}

/// 五段均衡器设置：enable 开关 + 五个频段 [-1, 1] 增益。
class VideoEqualizerSettings {
  const VideoEqualizerSettings({
    this.enabled = false,
    this.bands = const <double>[0, 0, 0, 0, 0],
  });

  static const int bandCount = 5;
  static const List<int> bandFrequenciesHz = [60, 230, 910, 3600, 14000];
  static const List<String> bandLabels = [
    '60Hz',
    '230Hz',
    '910Hz',
    '3.6k',
    '14k',
  ];

  final bool enabled;
  final List<double> bands;

  static List<double> normalizeBands(Iterable<num> raw) {
    final values = raw
        .take(bandCount)
        .map((value) => value.toDouble().clamp(-1.0, 1.0).toDouble())
        .toList(growable: true);
    while (values.length < bandCount) {
      values.add(0);
    }
    return List<double>.unmodifiable(values);
  }

  VideoEqualizerSettings copyWith({bool? enabled, List<double>? bands}) {
    return VideoEqualizerSettings(
      enabled: enabled ?? this.enabled,
      bands: bands == null ? this.bands : normalizeBands(bands),
    );
  }

  Map<String, Object?> toJson() => {
    'enabled': enabled,
    'bands': List<double>.of(bands),
  };

  static VideoEqualizerSettings fromJson(Object? raw) {
    if (raw is! Map) return const VideoEqualizerSettings();
    final rawBands = raw['bands'];
    final bands = rawBands is List
        ? normalizeBands(rawBands.whereType<num>())
        : const <double>[0, 0, 0, 0, 0];
    return VideoEqualizerSettings(
      enabled: raw['enabled'] == true,
      bands: bands,
    );
  }

  @override
  bool operator ==(Object other) {
    if (other is! VideoEqualizerSettings || other.enabled != enabled) {
      return false;
    }
    if (other.bands.length != bands.length) return false;
    for (var i = 0; i < bands.length; i++) {
      if (other.bands[i] != bands[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(enabled, Object.hashAll(bands));
}

/// 本地视频内嵌章节（MP4 / MKV）。
class VideoChapter {
  const VideoChapter({
    required this.title,
    required this.start,
    required this.end,
  });

  final String title;
  final Duration start;
  final Duration end;

  @override
  bool operator ==(Object other) =>
      other is VideoChapter &&
      other.title == title &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(title, start, end);
}

/// 一条带样式信息的字幕 cue（Android Media3 样式映射到 Flutter 浮层）。
class MediaSubtitleCue {
  const MediaSubtitleCue({
    required this.text,
    this.foregroundColor,
    this.backgroundColor,
    this.bold = false,
    this.italic = false,
    this.underline = false,
  });

  final String text;

  /// ARGB 颜色值；为空时跟随主题字幕颜色。
  final int? foregroundColor;
  final int? backgroundColor;
  final bool bold;
  final bool italic;
  final bool underline;

  @override
  bool operator ==(Object other) =>
      other is MediaSubtitleCue &&
      other.text == text &&
      other.foregroundColor == foregroundColor &&
      other.backgroundColor == backgroundColor &&
      other.bold == bold &&
      other.italic == italic &&
      other.underline == underline;

  @override
  int get hashCode => Object.hash(
    text,
    foregroundColor,
    backgroundColor,
    bold,
    italic,
    underline,
  );
}

/// 播放器识别到的音轨。
class MediaAudioTrack {
  const MediaAudioTrack({
    required this.id,
    required this.label,
    this.language = '',
    this.codec = '',
    this.channels = 0,
    this.selected = false,
  });

  final String id;
  final String label;
  final String language;
  final String codec;
  final int channels;
  final bool selected;

  @override
  bool operator ==(Object other) =>
      other is MediaAudioTrack &&
      other.id == id &&
      other.label == label &&
      other.language == language &&
      other.codec == codec &&
      other.channels == channels &&
      other.selected == selected;

  @override
  int get hashCode =>
      Object.hash(id, label, language, codec, channels, selected);
}

/// 播放器识别到的字幕轨（内置或外挂）。
class MediaSubtitleTrack {
  const MediaSubtitleTrack({
    required this.id,
    required this.label,
    this.language = '',
    this.external = false,
    this.selected = false,
  });

  final String id;
  final String label;
  final String language;
  final bool external;
  final bool selected;

  @override
  bool operator ==(Object other) =>
      other is MediaSubtitleTrack &&
      other.id == id &&
      other.label == label &&
      other.language == language &&
      other.external == external &&
      other.selected == selected;

  @override
  int get hashCode => Object.hash(id, label, language, external, selected);
}

/// 单个视频 / 音频的播放控制器；状态变化通过 [ChangeNotifier] 通知。
///
/// 平台插件类型（ExoPlayer / AVPlayer / just_audio）收敛在能力层实现里，
/// 页面只通过这里的接口读取状态、控制播放与渲染视频画面。
abstract class MediaPlaybackController extends ChangeNotifier {
  bool get playing;

  /// 用户/会话期望的播放意图（如 ExoPlayer 的 `playWhenReady`）。
  ///
  /// 缓冲中时 [playing] 可能为 `false`，但播放意图仍为 `true`；
  /// 上游流控据此决定是否继续拉取，避免缓冲死锁。
  bool get playWhenReady => playing;

  Duration get position;

  Duration get duration;

  /// 最近一次异步播放失败；没有失败时为 null。
  MediaPlaybackFailure? get failure => null;

  /// 视频宽高比；音频或未知时为 null。
  double? get aspectRatio => null;

  /// 当前播放倍速。
  double get speed => 1.0;

  /// 是否正在缓冲。
  bool get buffering => false;

  /// 当前可立即播放的已缓冲区间；平台未知或未提供时为空。
  List<PlaybackBufferedRange> get bufferedRanges =>
      const <PlaybackBufferedRange>[];

  /// 是否已播放到结尾。
  bool get completed => false;

  /// 是否提供原生音轨 / 字幕轨切换与滤镜 / 均衡器能力。
  bool get supportsTracks => false;
  bool get supportsEqualizer => false;

  /// 当前视频的音轨、字幕轨与字幕内容（Android Media3 控制层提供）。
  List<MediaAudioTrack> get audioTracks => const <MediaAudioTrack>[];
  List<MediaSubtitleTrack> get subtitleTracks => const <MediaSubtitleTrack>[];
  List<String> get subtitleCues => const <String>[];

  /// 带样式信息的当前字幕；未提供时回退到 [subtitleCues]。
  List<MediaSubtitleCue> get subtitleCueDetails => const <MediaSubtitleCue>[];

  /// 本地 / 已下载文件的内嵌章节；在线流或未解析时为空。
  List<VideoChapter> get chapters => const <VideoChapter>[];

  /// 当前实际使用的视频解码器名称；未知时为空。
  String get decoderName => '';
  VideoDecoderPreference get decoderPreference => VideoDecoderPreference.auto;

  /// 切换音轨；传 null 恢复自动选择。
  Future<void> selectAudioTrack(String? id) async {}

  /// 切换字幕轨；传 null 关闭字幕。
  Future<void> selectSubtitleTrack(String? id) async {}

  /// 挂载本地字幕文件并自动选中。
  Future<void> addExternalSubtitle({
    required String path,
    required String label,
    String? language,
    String? mimeType,
  }) async {}

  Future<void> setVideoFilter(VideoFilterSettings filter) async {}

  Future<void> setEqualizer(VideoEqualizerSettings settings) async {}

  Future<void> setDecoderPreference(VideoDecoderPreference preference) async {}

  /// 视频画面；只对视频控制器有意义。
  Widget buildVideoView(BuildContext context) => const SizedBox.shrink();

  /// 截取当前画面（含当前滤镜）为 JPEG 字节；在线流或不支持时返回 null。
  Future<Uint8List?> captureFrame({
    VideoFilterSettings filter = VideoFilterSettings.neutral,
  }) {
    return loadVideoFrame(position, width: 1280, height: 720);
  }

  /// 按时间点读取一帧预览图；平台不支持或读取失败时返回 null。
  Future<Uint8List?> loadVideoFrame(
    Duration position, {
    int width = 320,
    int height = 180,
  }) async => null;

  Future<void> play();

  Future<void> pause();

  Future<void> seek(Duration position);

  Future<void> setSpeed(double speed) async {}

  Future<void> setVolume(double volume) async {}

  /// 释放底层平台播放器；调用后不再使用该控制器。
  Future<void> close();
}

/// 在线音频播放参数：授权音源返回的流地址与请求头。
class RemoteAudioSource {
  const RemoteAudioSource({required this.url, this.headers = const {}});

  final String url;
  final Map<String, String> headers;

  @override
  bool operator ==(Object other) =>
      other is RemoteAudioSource &&
      other.url == url &&
      _sameHeaders(other.headers, headers);

  @override
  int get hashCode => Object.hash(url, _headersHash(headers));
}

/// 在线视频渐进流的交付格式。
enum RemoteVideoPlaybackFormat { progressive, dash }

/// 本机回环流地址与格式提示。
class RemoteVideoPlaybackSource {
  const RemoteVideoPlaybackSource({required this.url, required this.format});

  final String url;
  final RemoteVideoPlaybackFormat format;
}

/// 在线视频流播放引擎：接受本机回环 HTTP 流（由 video_remote 提供）。
abstract interface class RemoteVideoPlaybackEngine {
  Future<MediaPlaybackController> openRemoteVideo(
    RemoteVideoPlaybackSource source,
  );
}

bool _sameHeaders(Map<String, String> a, Map<String, String> b) {
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }
  return true;
}

int _headersHash(Map<String, String> headers) {
  final entries = headers.entries.toList()
    ..sort((left, right) => left.key.compareTo(right.key));
  return Object.hashAll(entries.map((entry) => '${entry.key}=${entry.value}'));
}

/// 可选能力：支持在线音频流的播放引擎（Android / iOS 的 just_audio）。
abstract interface class RemoteAudioPlaybackEngine {
  Future<MediaPlaybackController> openRemoteAudio(RemoteAudioSource source);
}

/// 媒体播放能力：按已保存的位置打开视频 / 音频，并读取图片字节。
abstract interface class PlaybackEngine {
  bool get supported;

  /// 平台播放引擎是否具备音轨 / 字幕轨 / 滤镜等原生轨道能力。
  ///
  /// 与具体视频是否已加载无关：控制器创建前也返回平台能力，界面据此决定
  /// 工具入口是否常驻，避免在线视频解析 / 缓冲期间入口闪变。
  bool get supportsVideoTracks;

  /// 平台播放引擎是否具备均衡器能力（同样与控制器是否就绪无关）。
  bool get supportsVideoEqualizer;

  Future<MediaPlaybackController> openVideo(DownloadLocation location);

  Future<MediaPlaybackController> openAudio(DownloadLocation location);

  Future<Uint8List?> loadImage(DownloadLocation location);
}
