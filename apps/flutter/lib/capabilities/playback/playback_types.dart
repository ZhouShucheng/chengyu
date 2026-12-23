import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../files/app_files.dart';

/// 播放器异步失败信息：只带错误码和简短信息，页面不直接展示底层实现细节。
class MediaPlaybackFailure {
  const MediaPlaybackFailure({this.code = '', this.message = ''});

  final String code;
  final String message;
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

  /// 是否已播放到结尾。
  bool get completed => false;

  /// 视频画面；只对视频控制器有意义。
  Widget buildVideoView(BuildContext context) => const SizedBox.shrink();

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
