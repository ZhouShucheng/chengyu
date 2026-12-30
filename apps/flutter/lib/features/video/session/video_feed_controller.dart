import 'package:flutter/foundation.dart';

import '../../../capabilities/video_feed/video_feed.dart';
import '../../../core/media/cancel.dart';
import 'video_catalog.dart';
import 'video_feed_session.dart';
import 'video_models.dart';
import 'video_prefs_controller.dart';
import 'video_stores.dart';

/// 播放地址路由器：会话与控制器构建顺序上的解耦点。
class VideoPlaybackRouter {
  VideoFeedSource? source;

  Future<VideoFeedPlayback> resolve(
    String seriesId,
    int episodeIndex, {
    String? qualityId,
    void Function(double progress)? onProgress,
    CancelToken? cancel,
  }) {
    final current = source;
    if (current == null) {
      throw const VideoFeedException('NO_SOURCE', '还没有选择视频来源。');
    }
    return current.resolvePlayback(
      seriesId,
      episodeIndex,
      qualityId: qualityId,
      onProgress: onProgress,
      cancel: cancel,
    );
  }
}

enum VideoFeedLoadStatus { idle, loading, ready, error }

/// 视频推荐流控制器：来源选择、首次 9 部、剩 3 补 6、去重与换一批。
class VideoFeedController extends ChangeNotifier {
  VideoFeedController({
    this.catalog,
    required this.collection,
    required this.session,
    required this.prefs,
    VideoFeedSource Function(String id)? sourceFactory,
    VideoPlaybackRouter? router,
  }) : router = router ?? VideoPlaybackRouter(),
       _sourceFactory =
           sourceFactory ??
           ((id) => VideoFeedRegistry.create(
             id,
             catalog: () {
               final local = catalog;
               if (local == null) {
                 throw const VideoFeedException('NO_CATALOG', '缺少本地视频目录。');
               }
               return local.feedItems();
             },
             stats: () => VideoFeedStats(
               favoriteIds: [
                 for (final entry in collection.favorites) entry.id,
               ],
               recentIds: [for (final entry in collection.recent) entry.id],
             ),
           ));

  static const int initialBatch = 9;
  static const int refillBatch = 6;
  static const int _seenLimit = 200;

  /// 本地目录；注入自定义来源时可省略。
  final VideoCatalog? catalog;
  final VideoCollectionStore collection;
  final VideoFeedSession session;
  final VideoPrefsController prefs;
  final VideoFeedSource Function(String id) _sourceFactory;
  final VideoPlaybackRouter router;

  VideoFeedSource? _source;
  VideoFeedLoadStatus _status = VideoFeedLoadStatus.idle;
  String? _error;
  String? _moreError;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _cursor;
  final List<String> _seen = <String>[];
  int _generation = 0;
  bool _disposed = false;
  bool _listening = false;

  VideoFeedLoadStatus get status => _status;
  String? get error => _error;
  String? get moreError => _moreError;
  bool get loadingMore => _loadingMore;
  bool get hasMore => _hasMore;

  VideoFeedSourceInfo get sourceInfo =>
      VideoFeedRegistry.descriptor(prefs.sourceId);

  VideoFeedSource? get currentSource => _source;

  /// 按当前真实来源判断（来源还在创建前才回落到偏好里的 id）。
  bool get isLocalSource {
    final current = _source;
    if (current != null) return current.info.id == 'local';
    return sourceInfo.id == 'local';
  }

  bool get active =>
      session.hasQueue &&
      session.currentSeries != null &&
      _status == VideoFeedLoadStatus.ready;

  /// 首次进入：读目录、按已保存来源生成一批。
  Future<void> ensureStarted({bool? autoPlay}) async {
    if (_disposed) return;
    if (!VideoFeedRegistry.descriptor(prefs.sourceId).available) {
      prefs.setSource('local');
    }
    if (_source == null) {
      _attachSource(prefs.sourceId);
    }
    if (_status == VideoFeedLoadStatus.ready && session.hasQueue) return;
    await startFresh(autoPlay: autoPlay);
  }

  void _attachSource(String id) {
    _source?.close();
    final source = _sourceFactory(id);
    _source = source;
    router.source = source;
    if (!_listening) {
      session.addListener(_onSessionChanged);
      _listening = true;
    }
  }

  Future<void> startFresh({bool? autoPlay}) async {
    if (_disposed) return;
    final source = _source;
    if (source == null) return;
    final generation = ++_generation;
    _status = VideoFeedLoadStatus.loading;
    _error = null;
    _moreError = null;
    _loadingMore = false;
    notifyListeners();
    try {
      if (isLocalSource && source is LocalVideoFeedSource) {
        source.invalidate();
      }
      final page = await source.fetchRecommendations(
        VideoFeedQuery(
          limit: initialBatch,
          excludeIds: const [],
          favoriteIds: [for (final entry in collection.favorites) entry.id],
          recentIds: [for (final entry in collection.recent) entry.id],
        ),
      );
      if (_disposed || generation != _generation) return;
      final series = _map(page.items);
      _seen
        ..clear()
        ..addAll([for (final item in series) item.id]);
      _cursor = page.nextCursor;
      _hasMore = page.hasMore;
      if (series.isEmpty) {
        _status = VideoFeedLoadStatus.ready;
        await session.close();
        notifyListeners();
        return;
      }
      _status = VideoFeedLoadStatus.ready;
      notifyListeners();
      await session.playQueue(series, autoPlay: autoPlay ?? true);
    } catch (error) {
      if (_disposed || generation != _generation) return;
      _status = VideoFeedLoadStatus.error;
      _error = _readable(error);
      notifyListeners();
    }
  }

  Future<void> loadMore() async {
    final source = _source;
    if (_disposed || source == null) return;
    if (_loadingMore || !_hasMore) return;
    _loadingMore = true;
    _moreError = null;
    notifyListeners();
    final generation = _generation;
    try {
      final page = await source.fetchRecommendations(
        VideoFeedQuery(
          cursor: _cursor,
          limit: refillBatch,
          excludeIds: List<String>.of(_seen),
          favoriteIds: [for (final entry in collection.favorites) entry.id],
          recentIds: [for (final entry in collection.recent) entry.id],
        ),
      );
      if (_disposed || generation != _generation) return;
      final series = _map(page.items);
      _remember(series);
      _cursor = page.nextCursor;
      _hasMore = page.hasMore;
      _loadingMore = false;
      notifyListeners();
      if (series.isNotEmpty) {
        await session.appendToQueue(series);
      }
    } catch (error) {
      if (_disposed || generation != _generation) return;
      _loadingMore = false;
      _moreError = _readable(error);
      notifyListeners();
    }
  }

  Future<void> retryMore() async {
    if (_hasMore) {
      await loadMore();
    } else {
      await startFresh();
    }
  }

  Future<void> switchSource(String id) async {
    if (_disposed) return;
    final descriptor = VideoFeedRegistry.descriptor(id);
    if (!descriptor.available) {
      _error = '${descriptor.name}还没接通。';
      notifyListeners();
      return;
    }
    if (prefs.sourceId != id) prefs.setSource(id);
    _attachSource(id);
    await session.close();
    await startFresh(autoPlay: true);
  }

  Future<VideoFeedPage> search(String keyword, {String? cursor}) async {
    final source = _source;
    if (source is VideoFeedSearchSource) {
      return (source as VideoFeedSearchSource).search(keyword, cursor: cursor);
    }
    final local = catalog;
    if (local == null) {
      return const VideoFeedPage(items: [], nextCursor: null, hasMore: false);
    }
    final series = await local.search(keyword);
    return VideoFeedPage(
      items: [
        for (final item in series)
          VideoFeedItem(
            id: item.id,
            title: item.title,
            source: item.sourceLabel,
            location: item.location,
            duration: item.duration,
            width: item.width,
            height: item.height,
            episodes: [
              for (final episode in item.episodes)
                VideoFeedEpisode(
                  index: episode.index,
                  title: episode.title,
                  duration: episode.duration,
                  location: episode.location,
                ),
            ],
          ),
      ],
      nextCursor: null,
      hasMore: false,
    );
  }

  void _onSessionChanged() {
    if (_disposed) return;
    if (_status != VideoFeedLoadStatus.ready) return;
    if (!session.hasQueue) return;
    final remaining = session.queue.length - session.index - 1;
    final threshold = isLocalSource && session.queue.length <= initialBatch
        ? 1
        : 3;
    if (remaining > threshold) return;
    if (_loadingMore || !_hasMore || _moreError != null) return;
    loadMore().catchError((Object _) {});
  }

  void _remember(List<VideoSeries> series) {
    for (final item in series) {
      if (_seen.contains(item.id)) continue;
      _seen.add(item.id);
    }
    if (_seen.length > _seenLimit) {
      _seen.removeRange(0, _seen.length - _seenLimit);
    }
  }

  List<VideoSeries> _map(List<VideoFeedItem> items) => mapItems(items);

  static List<VideoSeries> mapItems(List<VideoFeedItem> items) {
    final result = <VideoSeries>[];
    for (final item in items) {
      final episodes = item.episodes;
      final mapped = <VideoEpisodeInfo>[];
      for (final episode in episodes) {
        final location = episode.location ?? item.location;
        mapped.add(
          VideoEpisodeInfo(
            index: episode.index,
            title: episode.title,
            location: location,
            duration: episode.duration,
            episodeId: episode.episodeId,
          ),
        );
      }
      final remote = item.sourceId != 'local';
      if (mapped.isEmpty && !remote) {
        final location = item.location;
        if (location == null) continue;
        mapped.add(
          VideoEpisodeInfo(
            index: 0,
            title: item.title,
            location: location,
            duration: item.duration,
          ),
        );
      }
      if (mapped.isEmpty && item.totalEpisodes == null) continue;
      result.add(
        VideoSeries(
          id: item.id,
          title: item.title,
          sourceId: item.sourceId,
          sourceLabel: item.source,
          folder: item.folder,
          duration: item.duration ?? Duration.zero,
          width: item.width,
          height: item.height,
          sizeBytes: item.sizeBytes,
          coverUrl: item.coverUri,
          description: item.description,
          totalEpisodes: item.totalEpisodes,
          episodes: mapped,
        ),
      );
    }
    return result;
  }

  String _readable(Object error) {
    if (error is VideoFeedException) return error.message;
    return '读取视频列表失败，重试一次。';
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    if (_listening) session.removeListener(_onSessionChanged);
    _source?.close();
    _source = null;
    router.source = null;
    super.dispose();
  }
}
