import 'dart:typed_data';

import '../files/app_files.dart';
import 'playback_types.dart';

/// 没有本地文件访问能力的平台（Web）：历史记录不保存播放位置，播放入口不可用。
class UnsupportedPlaybackEngine implements PlaybackEngine {
  const UnsupportedPlaybackEngine();

  @override
  bool get supported => false;

  @override
  bool get supportsVideoTracks => false;

  @override
  bool get supportsVideoEqualizer => false;

  @override
  Future<MediaPlaybackController> openVideo(DownloadLocation location) =>
      Future.error(UnsupportedError('当前平台不支持媒体播放'));

  @override
  Future<MediaPlaybackController> openAudio(DownloadLocation location) =>
      Future.error(UnsupportedError('当前平台不支持媒体播放'));

  @override
  Future<Uint8List?> loadImage(DownloadLocation location) async => null;
}

PlaybackEngine createPlaybackEngine() => const UnsupportedPlaybackEngine();
