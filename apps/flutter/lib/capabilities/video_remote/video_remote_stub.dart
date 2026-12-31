import 'video_remote_types.dart';

class UnsupportedRemoteVideoStreamer implements RemoteVideoStreamer {
  const UnsupportedRemoteVideoStreamer();

  @override
  bool get supported => false;

  @override
  Future<RemoteVideoStream> open(RemoteVideoRequest request) async {
    throw const RemoteVideoFailure('UNSUPPORTED_PLATFORM', '当前平台暂不支持在线视频流式播放。');
  }

  @override
  void dispose() {}

  @override
  Future<void> clear() async {}
}

class UnsupportedRemoteVideoCacheController extends RemoteVideoCacheController {
  @override
  bool get supported => false;

  @override
  bool get loaded => true;

  @override
  List<RemoteVideoCacheEntry> get entries => const <RemoteVideoCacheEntry>[];

  @override
  int get totalBytes => 0;

  @override
  int get maxBytes => 0;

  @override
  Future<void> load() async {}

  @override
  Future<void> refresh() async {}

  @override
  Future<void> setMaxBytes(int bytes) async {}

  @override
  Future<void> remove(String key) async {}

  @override
  Future<void> clear() async {}
}

RemoteVideoStreamer createRemoteVideoStreamer() =>
    const UnsupportedRemoteVideoStreamer();

RemoteVideoCacheController createRemoteVideoCacheController() =>
    UnsupportedRemoteVideoCacheController();
