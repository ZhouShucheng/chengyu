import 'dart:math';

import '../../../../core/media/cancel.dart';
import '../../video_feed_source.dart';
import '../../video_feed_types.dart';

/// 本地目录提供者：把系统媒体库与已下载成品归一成推荐条目。
typedef VideoFeedCatalogLoader = Future<List<VideoFeedItem>> Function();

/// 本地加权用的口味快照（收藏 / 最近播放的剧 id）。
class VideoFeedStats {
  const VideoFeedStats({
    this.favoriteIds = const <String>[],
    this.recentIds = const <String>[],
  });

  final List<String> favoriteIds;
  final List<String> recentIds;
}

typedef VideoFeedStatsLoader = VideoFeedStats Function();

/// 本地视频来源：不发起任何网络请求，把本机视频洗成推荐队列。
///
/// 权重 = 基础 1 + 收藏 4 + 最近播放 2；用 `excludeIds` 实现翻页，
/// 小目录取尽后由控制器重新开始一批。
class LocalVideoFeedSource implements VideoFeedSource, VideoFeedSearchSource {
  LocalVideoFeedSource({
    required this.catalog,
    VideoFeedStatsLoader? stats,
    Random? random,
  }) : _stats = stats ?? (() => const VideoFeedStats()),
       _random = random ?? Random();

  static const VideoFeedSourceInfo sourceInfo = VideoFeedSourceInfo(
    id: 'local',
    name: '本地视频',
    shortName: '本地',
    description: '系统媒体库与已下载的视频',
    supportsSearch: true,
  );

  final VideoFeedCatalogLoader catalog;
  final VideoFeedStatsLoader _stats;
  final Random _random;
  List<VideoFeedItem>? _cache;

  @override
  VideoFeedSourceInfo get info => sourceInfo;

  Future<List<VideoFeedItem>> _load() async {
    final cached = _cache;
    if (cached != null) return cached;
    final items = await catalog();
    _cache = List.unmodifiable(items);
    return _cache!;
  }

  /// 重新读一次目录（下拉刷新 / 从媒体库返回后）。
  void invalidate() => _cache = null;

  @override
  Future<VideoFeedPage> fetchRecommendations(VideoFeedQuery query) async {
    final items = await _load();
    final stats = _stats();
    final favorites = stats.favoriteIds.toSet();
    final recent = stats.recentIds.toSet();
    final excluded = query.excludeIds.toSet();
    final pool = [
      for (final item in items)
        if (!excluded.contains(item.id)) item,
    ];
    if (pool.isEmpty) {
      return const VideoFeedPage(items: [], nextCursor: null, hasMore: false);
    }
    // 权重展开后打乱：收藏 / 最近播放更容易靠前，但不保证固定顺序。
    final weighted = <VideoFeedItem>[];
    for (final item in pool) {
      var weight = 1;
      if (favorites.contains(item.id)) weight += 4;
      if (recent.contains(item.id)) weight += 2;
      for (var i = 0; i < weight; i++) {
        weighted.add(item);
      }
    }
    weighted.shuffle(_random);
    final picked = <VideoFeedItem>[];
    final seen = <String>{};
    for (final item in weighted) {
      if (!seen.add(item.id)) continue;
      picked.add(item);
      if (picked.length >= query.limit) break;
    }
    return VideoFeedPage(
      items: picked,
      nextCursor: null,
      hasMore: pool.length > picked.length,
    );
  }

  @override
  Future<VideoFeedItem> fetchSeries(String id) async {
    final items = await _load();
    for (final item in items) {
      if (item.id == id) return item;
    }
    throw const VideoFeedException('SERIES_NOT_FOUND', '这部视频已经不在了。');
  }

  @override
  Future<VideoFeedPlayback> resolvePlayback(
    String seriesId,
    int episodeIndex, {
    String? qualityId,
    void Function(double progress)? onProgress,
    CancelToken? cancel,
  }) async {
    final item = await fetchSeries(seriesId);
    final episodes = item.episodes;
    if (episodes.isEmpty) {
      final location = item.location;
      if (location == null) {
        throw const VideoFeedException('NO_PLAYABLE', '这个视频没有可播放的文件。');
      }
      return VideoFeedPlayback(location: location);
    }
    final index = episodeIndex.clamp(0, episodes.length - 1);
    final location = episodes[index].location;
    if (location == null) {
      throw const VideoFeedException('NO_PLAYABLE', '这一集没有可播放的文件。');
    }
    return VideoFeedPlayback(location: location);
  }

  @override
  Future<VideoFeedPage> search(
    String keyword, {
    String? cursor,
    int limit = 20,
  }) async {
    final text = keyword.trim().toLowerCase();
    if (text.isEmpty) {
      return const VideoFeedPage(items: [], nextCursor: null, hasMore: false);
    }
    final items = await _load();
    final matches = [
      for (final item in items)
        if (item.title.toLowerCase().contains(text) ||
            (item.folder ?? '').toLowerCase().contains(text))
          item,
    ];
    return VideoFeedPage(
      items: matches.take(limit).toList(growable: false),
      nextCursor: null,
      hasMore: matches.length > limit,
    );
  }

  @override
  Future<void> close() async {
    _cache = null;
  }
}
