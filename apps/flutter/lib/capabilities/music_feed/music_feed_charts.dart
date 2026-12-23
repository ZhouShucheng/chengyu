import 'music_feed_types.dart';

/// 平台公开榜单目录项：只保留卡片与详情头部需要的字段。
class MusicFeedChart {
  const MusicFeedChart({
    required this.id,
    required this.title,
    this.coverUrl,
    this.coverHeaders = const {},
    this.trackCount,
    this.playCount,
    this.updateFrequency,
    this.description,
  });

  final String id;
  final String title;
  final String? coverUrl;

  /// 加载封面图时附加的请求头（例如 QQ / 网易云要求 Referer / 浏览器 UA）。
  final Map<String, String> coverHeaders;

  /// 榜单歌曲数；平台没有返回时为空。
  final int? trackCount;

  /// 播放量 / 热度；平台没有返回时为空。
  final int? playCount;

  /// 更新说明（例如网易云的「刚刚更新」「每周四更新」）。
  final String? updateFrequency;

  final String? description;

  MusicFeedChart copyWith({
    String? title,
    String? coverUrl,
    int? trackCount,
    int? playCount,
    String? updateFrequency,
    String? description,
  }) => MusicFeedChart(
    id: id,
    title: title ?? this.title,
    coverUrl: coverUrl ?? this.coverUrl,
    coverHeaders: coverHeaders,
    trackCount: trackCount ?? this.trackCount,
    playCount: playCount ?? this.playCount,
    updateFrequency: updateFrequency ?? this.updateFrequency,
    description: description ?? this.description,
  );
}

/// 平台公开的全部榜单目录（接口一次性返回全量，客户端按批展示）。
class MusicFeedChartPage {
  const MusicFeedChartPage({
    required this.items,
    this.hasMore = false,
    this.nextOffset = 0,
  });

  final List<MusicFeedChart> items;
  final bool hasMore;
  final int nextOffset;
}

/// 榜单歌曲的一页；[chart] 是平台随详情返回的榜单信息（有则用于刷新头部）。
class MusicFeedChartTrackPage {
  const MusicFeedChartTrackPage({
    required this.items,
    this.hasMore = false,
    this.nextOffset = 0,
    this.chart,
  });

  final List<MusicFeedItem> items;
  final bool hasMore;
  final int nextOffset;
  final MusicFeedChart? chart;
}

/// 可选能力：平台公开匿名榜单目录与榜单歌曲。
///
/// 实现必须只使用平台公开数据，不携带账号私有接口；榜单 / 推荐歌单能力独立。
abstract interface class MusicFeedChartSource {
  Future<MusicFeedChartPage> fetchCharts();

  Future<MusicFeedChartTrackPage> fetchChartTracks(
    String chartId, {
    int offset = 0,
    int limit = 100,
  });
}
