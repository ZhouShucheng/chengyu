import 'music_feed_types.dart';

/// 音源描述：设置页与控制器只通过这里认识音源，不依赖具体平台类。
class MusicFeedSourceInfo {
  const MusicFeedSourceInfo({
    required this.id,
    required this.name,
    required this.description,
    this.requiresConfig = false,
    this.supportsLyrics = false,
    this.coverHeaders = const {},
  });

  final String id;
  final String name;
  final String description;

  /// true 表示需要用户配置服务地址 / Token（自定义授权音源）。
  final bool requiresConfig;

  /// true 表示该音源的在线曲目支持获取公开歌词。
  final bool supportsLyrics;

  /// 公开静态封面请求头（不含凭据）；曲目未携带请求头时用于封面下载 / 展示回退。
  final Map<String, String> coverHeaders;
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

/// 可选能力：音源可以通过平台公开接口读取某首歌的歌词。
abstract interface class MusicFeedLyricsSource {
  /// 返回歌词；平台没有歌词时返回 null，网络 / 格式错误抛 [MusicFeedException]。
  Future<MusicFeedLyrics?> fetchLyrics(String trackId);
}

/// 可选能力：播放器打开 / 播放某个在线流失败后把失效地址反馈给音源，
/// 音源下次解析时跳过该地址，避免刷新后仍拿到同一个坏地址。
abstract interface class MusicFeedPlaybackFeedback {
  void reportPlaybackFailure(String streamUrl);
}
