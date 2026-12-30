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

/// 单个视频 / 音频的播放控制器；状态变化通过 [ChangeNotifier] 通知。
///
/// 平台插件类型（ExoPlayer / AVPlayer / just_audio）收敛在能力层实现里，
/// 页面只通过这里的接口读取状态、控制播放与渲染视频画面。
abstract class MediaPlaybackController extends ChangeNotifier {
  bool get playing;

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

  /// 视频画面；只对视频控制器有意义。
  Widget buildVideoView(BuildContext context) => const SizedBox.shrink();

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

  Future<MediaPlaybackController> openVideo(DownloadLocation location);

  Future<MediaPlaybackController> openAudio(DownloadLocation location);

  Future<Uint8List?> loadImage(DownloadLocation location);
}
