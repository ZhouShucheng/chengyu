import '../../video_feed_source.dart';
import '../../video_feed_types.dart';

/// 红果短剧在线来源的占位。
///
/// 红果的数据与播放地址都在 App 侧签名（6 个签名头 + 设备指纹），分集片源是
/// CENC 加密分片，新分集还只有 ByteVC2（H.266）片源；匿名设备取几次播放地址后
/// 就会被空响应。接入必须由用户自建的外部网关完成签名与解密，App 只连用户配置的
/// 地址、不内置任何签名 / 解密逻辑，因此这里先只留契约与灰态入口。
///
/// 接入时要做的事（不改播放器与已有页面）：
/// 1. 在 `video_feed_types.dart` 的 `VideoFeedPlayback` 里返回 `url` + `headers`；
/// 2. 给 `PlaybackEngine` 补 `openRemoteVideo` 与本机回环代理（明文中转 + Range）；
/// 3. 在这个类里实现 `fetchRecommendations` / `fetchSeries` / `resolvePlayback`
///    并补 `VideoFeedSearchSource`、`VideoFeedChartSource`；
/// 4. 把 [sourceInfo] 的 `available` 改成 true。
class HongguoVideoFeedSource implements VideoFeedSource {
  const HongguoVideoFeedSource({this.baseUrl = '', this.apiKey = ''});

  static const VideoFeedSourceInfo sourceInfo = VideoFeedSourceInfo(
    id: 'hongguo',
    name: '红果短剧',
    shortName: '红果短剧',
    description: '需要自建网关；本轮还没接通',
    requiresConfig: true,
    available: false,
    supportsGenres: true,
    supportsSearch: true,
    supportsCharts: true,
  );

  final String baseUrl;
  final String apiKey;

  @override
  VideoFeedSourceInfo get info => sourceInfo;

  VideoFeedException get _unavailable =>
      const VideoFeedException('SOURCE_UNAVAILABLE', '红果短剧在线源还没接通。');

  @override
  Future<VideoFeedPage> fetchRecommendations(VideoFeedQuery query) async {
    throw _unavailable;
  }

  @override
  Future<VideoFeedItem> fetchSeries(String id) async {
    throw _unavailable;
  }

  @override
  Future<VideoFeedPlayback> resolvePlayback(
    String seriesId,
    int episodeIndex,
  ) async {
    throw _unavailable;
  }

  @override
  Future<void> close() async {}
}
