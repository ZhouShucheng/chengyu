import 'dart:math' as math;

import '../../music_feed_source.dart';
import '../../music_feed_types.dart';
import 'local_recommender.dart';

export 'local_recommender.dart';

/// 本地推荐源：合并本地音乐库与已下载音频，按口味信号加权随机排序，不发起网络请求。
///
/// 本地音乐、下载历史与口味数据由调用方（AppShell）通过回调注入，能力层不反向
/// 依赖 features；新增其他推荐源时同样在 `sources/<id>/` 下实现并登记。
class LocalMusicFeedSource {
  const LocalMusicFeedSource({
    required this.loadLocal,
    required this.loadDownloaded,
    this.loadTaste,
    this.random,
    this.now,
  });

  static const MusicFeedSourceInfo info = MusicFeedSourceInfo(
    id: 'local',
    name: '本地',
    description: '本地音乐与已下载音频，按收藏、歌单与播放次数加权随机推荐',
  );

  final Future<List<MusicFeedLocalItem>> Function() loadLocal;
  final Future<List<MusicFeedLocalItem>> Function() loadDownloaded;
  final Future<Map<String, LocalTrackTaste>> Function()? loadTaste;
  final math.Random? random;
  final DateTime Function()? now;

  /// 合并本地音乐与已下载音频并按进度 key 去重，保持本地音乐在前。
  Future<List<MusicFeedLocalItem>> loadCatalog() async {
    final local = await loadLocal();
    final downloaded = await loadDownloaded();
    final seen = <String>{};
    final catalog = <MusicFeedLocalItem>[];
    for (final item in [...local, ...downloaded]) {
      if (seen.add(item.progressKey)) catalog.add(item);
    }
    return catalog;
  }

  /// 从候选曲库中按最新口味加权随机取一批歌曲；[excludeKeys] 通常为当前播放列表，
  /// 当前列表内不重复；本地只有一首歌时允许循环取回该曲。
  Future<List<MusicFeedLocalItem>> loadBatch({
    required List<MusicFeedLocalItem> catalog,
    required Set<String> excludeKeys,
    required int limit,
  }) async {
    if (limit <= 0 || catalog.isEmpty) return const [];
    final taste = loadTaste == null
        ? const <String, LocalTrackTaste>{}
        : await loadTaste!();
    var candidates = catalog
        .where((item) => !excludeKeys.contains(item.progressKey))
        .toList();
    if (candidates.isEmpty && catalog.length == 1) {
      candidates = List<MusicFeedLocalItem>.of(catalog);
    }
    if (candidates.isEmpty) return const [];
    final ordered = recommendLocalTracks(
      candidates,
      taste: taste,
      now: now?.call(),
      random: random,
    );
    return ordered.take(limit).toList();
  }

  /// 合并去重后按口味权重做加权随机排序；队列内不重复。
  Future<List<MusicFeedLocalItem>> loadTracks() async {
    final catalog = await loadCatalog();
    final taste = loadTaste == null
        ? const <String, LocalTrackTaste>{}
        : await loadTaste!();
    return recommendLocalTracks(
      catalog,
      taste: taste,
      now: now?.call(),
      random: random,
    );
  }
}
