import '../../core/media/cancel.dart';
import 'video_feed_types.dart';

/// 视频来源描述：设置面板与控制器只通过这里认识来源，不依赖具体平台类。
class VideoFeedSourceInfo {
  const VideoFeedSourceInfo({
    required this.id,
    required this.name,
    required this.description,
    this.shortName,
    this.requiresConfig = false,
    this.available = true,
    this.supportsGenres = false,
    this.supportsSearch = false,
    this.supportsCharts = false,
  });

  final String id;
  final String name;

  /// 推荐流顶部两行按钮第二行用的短名（本地 / 红果短剧）；缺省用 [name]。
  final String? shortName;
  final String description;

  String get buttonLabel {
    final short = shortName?.trim() ?? '';
    return short.isEmpty ? name : short;
  }

  /// true 表示需要用户配置服务地址 / 密钥（在线网关）。
  final bool requiresConfig;

  /// false 表示只占位、还没接通（来源面板里灰态显示「即将支持」）。
  final bool available;

  /// 是否声明平台体裁分类（真人剧 / 漫剧 / AI 短剧）。
  final bool supportsGenres;

  /// 是否支持关键词搜索。
  final bool supportsSearch;

  /// 是否提供榜单目录。
  final bool supportsCharts;
}

/// 所有视频来源的统一接口。
abstract interface class VideoFeedSource {
  VideoFeedSourceInfo get info;

  /// 拉取一页推荐剧；播放地址由 [resolvePlayback] 延迟解析。
  Future<VideoFeedPage> fetchRecommendations(VideoFeedQuery query);

  /// 读取一部剧的详情（分集表）。本地来源返回自身。
  Future<VideoFeedItem> fetchSeries(String id);

  /// 解析某集播放地址；在线来源可指定清晰度 id，为空表示默认档。
  Future<VideoFeedPlayback> resolvePlayback(
    String seriesId,
    int episodeIndex, {
    String? qualityId,
    void Function(double progress)? onProgress,
    CancelToken? cancel,
  });

  Future<void> close();
}

/// 可选能力：在线来源的关键词搜索。
abstract interface class VideoFeedSearchSource {
  Future<VideoFeedPage> search(
    String keyword, {
    String? cursor,
    int limit = 20,
  });
}

/// 可选能力：在线来源的榜单目录。
abstract interface class VideoFeedChartSource {
  Future<List<VideoFeedChart>> fetchCharts();

  Future<VideoFeedPage> fetchChartItems(String chartId, {int offset = 0});
}

class VideoFeedChart {
  const VideoFeedChart({
    required this.id,
    required this.title,
    this.subtitle,
    this.coverUrl,
  });

  final String id;
  final String title;
  final String? subtitle;
  final String? coverUrl;
}
