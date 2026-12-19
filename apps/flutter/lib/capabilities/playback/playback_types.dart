import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../files/app_files.dart';

/// 单个视频 / 音频的播放控制器；状态变化通过 [ChangeNotifier] 通知。
///
/// 平台插件类型（ExoPlayer / AVPlayer / just_audio）收敛在能力层实现里，
/// 页面只通过这里的接口读取状态、控制播放与渲染视频画面。
abstract class MediaPlaybackController extends ChangeNotifier {
  bool get playing;

  Duration get position;

  Duration get duration;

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

/// 媒体播放能力：按已保存的位置打开视频 / 音频，并读取图片字节。
abstract interface class PlaybackEngine {
  bool get supported;

  Future<MediaPlaybackController> openVideo(DownloadLocation location);

  Future<MediaPlaybackController> openAudio(DownloadLocation location);

  Future<Uint8List?> loadImage(DownloadLocation location);
}
