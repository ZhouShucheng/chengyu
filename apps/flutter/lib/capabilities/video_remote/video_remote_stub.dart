import 'video_remote_types.dart';

class UnsupportedRemoteVideoPreparer implements RemoteVideoPreparer {
  const UnsupportedRemoteVideoPreparer();

  @override
  bool get supported => false;

  @override
  Future<PreparedRemoteVideo> prepare(RemoteVideoRequest request) async {
    throw const RemoteVideoFailure('UNSUPPORTED_PLATFORM', '当前平台暂不支持在线视频解密播放。');
  }

  @override
  void dispose() {}

  @override
  Future<void> clear() async {}
}

RemoteVideoPreparer createRemoteVideoPreparer() =>
    const UnsupportedRemoteVideoPreparer();
