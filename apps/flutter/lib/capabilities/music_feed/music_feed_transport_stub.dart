import 'music_feed_types.dart';

/// 不支持本机直连 HTTP 的平台：在线推荐网络层不可用。
class UnsupportedMusicFeedTransport implements MusicFeedTransport {
  const UnsupportedMusicFeedTransport();

  @override
  Future<MusicFeedHttpResponse> send(MusicFeedHttpRequest request) =>
      Future.error(const MusicFeedException('UNSUPPORTED', '当前平台不支持连接在线推荐音源'));

  @override
  Future<void> close() async {}
}

MusicFeedTransport createMusicFeedTransport() =>
    const UnsupportedMusicFeedTransport();
