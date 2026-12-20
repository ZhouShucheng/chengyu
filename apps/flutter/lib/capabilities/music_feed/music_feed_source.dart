import 'music_feed_types.dart';

/// 音源描述：设置页与控制器只通过这里认识音源，不依赖具体平台类。
class MusicFeedSourceInfo {
  const MusicFeedSourceInfo({
    required this.id,
    required this.name,
    required this.description,
    this.requiresConfig = false,
  });

  final String id;
  final String name;
  final String description;

  /// true 表示需要用户配置服务地址 / Token（自定义授权音源）。
  final bool requiresConfig;
}

/// 所有推荐音源的统一接口。
abstract interface class MusicFeedSource {
  MusicFeedSourceInfo get info;

  /// 拉取一页推荐歌曲。推荐列表可以不返回 streamUrl，由 [resolvePlayback] 延迟获取。
  Future<MusicFeedPage> fetchRecommendations(MusicFeedQuery query);

  /// 解析 / 刷新某首歌的播放地址。
  Future<MusicFeedPlayback> resolvePlayback(String trackId);

  Future<void> close();
}
