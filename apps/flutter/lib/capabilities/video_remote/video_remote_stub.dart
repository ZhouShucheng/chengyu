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

RemoteVideoStreamer createRemoteVideoStreamer() =>
    const UnsupportedRemoteVideoStreamer();
