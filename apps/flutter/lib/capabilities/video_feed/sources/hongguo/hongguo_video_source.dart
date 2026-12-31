import 'package:openhongguo/openhongguo.dart';

import '../../../../core/media/cancel.dart';
import '../../../video_remote/video_remote.dart';
import '../../video_feed_source.dart';
import '../../video_feed_types.dart';
import 'hongguo_api.dart';
import 'hongguo_platform.dart';

/// 红果短剧在线来源（Android）。
///
/// 推荐 / 搜索 / 详情 / 分集 / 多清晰度取流由 openhongguo 的匿名 Go SDK
/// 完成；受 CENC 保护的分集由 [RemoteVideoStreamer] 打开成本机回环渐进流，
/// 播放器按需拉取和解密。内容密钥只在本次播放流内存中存在，不写日志、不落盘。
class HongguoVideoFeedSource
    implements VideoFeedSource, VideoFeedSearchSource, VideoFeedChartSource {
  HongguoVideoFeedSource({
    Future<HongguoApi> Function()? apiFactory,
    RemoteVideoStreamer? streamer,
    bool? supported,
  }) : _apiFactory = apiFactory ?? OpenhongguoApi.create,
       _streamer = streamer ?? createRemoteVideoStreamer(),
       _supportedOverride = supported;

  static final VideoFeedSourceInfo sourceInfo = VideoFeedSourceInfo(
    id: 'hongguo',
    name: '红果短剧',
    shortName: '红果短剧',
    description: '红果官方书城推荐、搜索与短剧分集',
    available: hongguoPlaybackSupported,
    supportsGenres: true,
    supportsSearch: true,
    supportsCharts: true,
  );

  static const String _sourceLabel = '红果短剧';

  final Future<HongguoApi> Function() _apiFactory;
  final RemoteVideoStreamer _streamer;
  final bool? _supportedOverride;
  Future<HongguoApi>? _apiFuture;
  final Map<String, Future<List<Episode>>> _episodeFutures = {};
  final Map<String, Future<Series>> _seriesFutures = {};
  final Map<String, ({String title, String? coverUrl})> _seriesMeta = {};

  void _rememberMeta(String id, String title, String? coverUrl) {
    if (id.isEmpty) return;
    final cleanTitle = title.trim();
    final cleanCover = _cover(coverUrl ?? '');
    final existing = _seriesMeta[id];
    _seriesMeta[id] = (
      title: cleanTitle.isNotEmpty ? cleanTitle : (existing?.title ?? ''),
      coverUrl: cleanCover ?? existing?.coverUrl,
    );
  }

  @override
  VideoFeedSourceInfo get info => sourceInfo;

  bool get _supported => _supportedOverride ?? hongguoPlaybackSupported;

  Future<HongguoApi> _api() {
    if (!_supported) {
      throw const VideoFeedException(
        'UNSUPPORTED_PLATFORM',
        '红果短剧在线源当前只在 Android 上可用。',
      );
    }
    final cached = _apiFuture;
    if (cached != null) return cached;
    final future = () async {
      try {
        return await _apiFactory();
      } catch (_) {
        _apiFuture = null;
        rethrow;
      }
    }();
    _apiFuture = future;
    return future;
  }

  String? _channelForGenre(String? genre) {
    switch (genre?.trim()) {
      case 'short_play':
      case '真人剧':
        return '真人剧';
      case 'comic_series':
      case '漫剧':
        return '漫剧';
      case 'film':
      case '电影':
        return '电影';
      case 'recommend':
      case '推荐':
        return null;
      default:
        return null;
    }
  }

  @override
  Future<VideoFeedPage> fetchRecommendations(VideoFeedQuery query) async {
    try {
      final api = await _api();
      var cursor = query.cursor;
      var hasMore = true;
      var attempts = 0;
      final items = <VideoFeedItem>[];
      final excluded = query.excludeIds.toSet();
      while (attempts < 4 && items.length < query.limit) {
        final page = await api.discover(
          DiscoverOptions(
            cursor: cursor,
            channel: _channelForGenre(query.genre),
          ),
        );
        attempts++;
        for (final summary in page.items) {
          if (summary.id.isEmpty ||
              excluded.contains(summary.id) ||
              items.any((item) => item.id == summary.id)) {
            continue;
          }
          items.add(_mapSummary(summary));
          if (items.length >= query.limit) break;
        }
        cursor = page.cursor.isEmpty ? null : page.cursor;
        hasMore = page.hasMore && cursor != null;
        if (!hasMore || items.length >= query.limit) break;
      }
      return VideoFeedPage(
        items: items,
        nextCursor: cursor,
        hasMore: hasMore && items.isNotEmpty,
      );
    } catch (error) {
      throw _feedError(error);
    }
  }

  @override
  Future<VideoFeedPage> search(
    String keyword, {
    String? cursor,
    int limit = 20,
  }) async {
    final text = keyword.trim();
    if (text.isEmpty) {
      return const VideoFeedPage(items: [], nextCursor: null, hasMore: false);
    }
    try {
      final api = await _api();
      final page = await api.search(
        text,
        SearchOptions(cursor: cursor, pageSize: limit.clamp(1, 50)),
      );
      return VideoFeedPage(
        items: [
          for (final summary in page.items)
            if (summary.id.isNotEmpty) _mapSummary(summary),
        ],
        nextCursor: page.cursor.isEmpty ? null : page.cursor,
        hasMore: page.hasMore && page.cursor.isNotEmpty,
      );
    } catch (error) {
      throw _feedError(error);
    }
  }

  @override
  Future<VideoFeedItem> fetchSeries(String id) async {
    try {
      final api = await _api();
      final results = await Future.wait<Object>([
        _series(api, id),
        _episodes(api, id),
      ]);
      final series = results[0] as Series;
      final episodes = results[1] as List<Episode>;
      return _mapSeries(series, episodes);
    } catch (error) {
      throw _feedError(error);
    }
  }

  @override
  Future<VideoFeedPlayback> resolvePlayback(
    String seriesId,
    int episodeIndex, {
    String? qualityId,
    void Function(double progress)? onProgress,
    CancelToken? cancel,
  }) async {
    try {
      cancel?.throwIfCanceled();
      final api = await _api();
      final episodes = await _episodes(api, seriesId);
      cancel?.throwIfCanceled();
      if (episodes.isEmpty) {
        throw const VideoFeedException('NO_EPISODES', '这部短剧还没有可播放的分集。');
      }
      final index = episodeIndex.clamp(0, episodes.length - 1);
      final episode = episodes[index];
      if (!episode.playable) {
        throw const VideoFeedException('NOT_PLAYABLE', '这一集暂时不能播放。');
      }
      final result = await api.resolvePlayback(episode.id);
      cancel?.throwIfCanceled();
      final playback = result.playback;
      if (playback.streams.isEmpty) {
        throw const VideoFeedException('NO_PLAYABLE', '这一集没有可播放的清晰度。');
      }
      final qualities = _qualities(playback.streams);
      if (qualities.isEmpty) {
        throw const VideoFeedException('NO_PLAYABLE', '这一集没有可播放的清晰度。');
      }
      final selected = _selectStream(playback.streams, qualityId);
      if (selected == null || selected.url.isEmpty) {
        throw const VideoFeedException('NO_PLAYABLE', '这一集的播放地址暂时不可用。');
      }
      if (selected.hls) {
        throw const VideoFeedException(
          'HLS_UNSUPPORTED',
          '这一集是分片播放格式，暂时还不能播放。',
        );
      }
      String? key;
      if (playback.protected || selected.protected) {
        key = result.contentKey?.key.trim();
        if (key == null || key.isEmpty) {
          throw const VideoFeedException(
            'PROTECTED_CONTENT',
            '这一集有版权保护，暂时无法播放。',
          );
        }
      }
      if (!_streamer.supported) {
        throw const VideoFeedException(
          'UNSUPPORTED_PLATFORM',
          '当前平台暂不支持在线视频解密播放。',
        );
      }
      final meta = _seriesMeta[seriesId];
      final qualityLabel = _qualityLabel(
        selected.definition,
        _shortSide(selected),
      );
      final stream = await _streamer.open(
        RemoteVideoRequest(
          cacheKey:
              'hongguo-$seriesId-${episode.id}-${selected.definition}-${selected.bitrate}',
          url: selected.url,
          backupUrl: selected.backupUrl,
          audioUrl: playback.audioUrl,
          keyHex: key,
          expectedBytes: selected.size > 0 ? selected.size : null,
          duration: playback.durationSeconds > 0
              ? Duration(seconds: playback.durationSeconds)
              : null,
          width: selected.width,
          height: selected.height,
          bitrate: selected.bitrate,
          codec: selected.codec,
          meta: RemoteVideoCacheMeta(
            seriesId: seriesId,
            episodeIndex: index,
            episodeId: episode.id,
            title: meta?.title.isNotEmpty == true
                ? meta!.title
                : (episode.title.isNotEmpty ? episode.title : '第${index + 1}集'),
            coverUrl: meta?.coverUrl ?? _cover(episode.coverUrl),
            qualityId: selected.definition,
            qualityLabel: qualityLabel,
            sourceId: 'hongguo',
            sourceLabel: _sourceLabel,
            durationMs: playback.durationSeconds > 0
                ? playback.durationSeconds * 1000
                : 0,
          ),
          onProgress: onProgress,
          cancel: cancel,
        ),
      );
      return VideoFeedPlayback(
        remoteStream: stream,
        qualities: [
          for (final quality in qualities)
            VideoFeedQuality(
              id: quality.id,
              label: quality.label,
              shortSide: quality.shortSide,
              codec: quality.codec,
              bitrate: quality.bitrate,
              sizeBytes: quality.sizeBytes,
              selected: quality.id == selected.definition,
            ),
        ],
        episodes: _mapEpisodes(episodes),
        totalEpisodes: episodes.length,
      );
    } catch (error) {
      throw _feedError(error);
    }
  }

  @override
  Future<List<VideoFeedChart>> fetchCharts() async {
    try {
      final api = await _api();
      final ranking = await api.shortRank(const ShortRankQuery());
      final charts = <VideoFeedChart>[];
      for (final content in ranking.contents) {
        for (final board in content.boards) {
          charts.add(
            VideoFeedChart(
              id: '${content.id}|${board.id}',
              title: board.name,
              subtitle: content.name,
            ),
          );
        }
      }
      if (charts.isEmpty) {
        charts.add(
          const VideoFeedChart(id: 'all|', title: '热播榜', subtitle: '全部'),
        );
      }
      return charts;
    } catch (error) {
      throw _feedError(error);
    }
  }

  @override
  Future<VideoFeedPage> fetchChartItems(
    String chartId, {
    int offset = 0,
  }) async {
    try {
      final api = await _api();
      final parts = chartId.split('|');
      final ranking = await api.shortRank(
        ShortRankQuery(
          content: parts.isNotEmpty ? parts[0] : null,
          board: parts.length > 1 && parts[1].isNotEmpty ? parts[1] : null,
        ),
      );
      return VideoFeedPage(
        items: [
          for (final item in ranking.items)
            if (item.seriesId.isNotEmpty) ...[
              (() {
                _rememberMeta(item.seriesId, item.title, item.coverUrl);
                return VideoFeedItem(
                  id: item.seriesId,
                  title: item.title,
                  sourceId: 'hongguo',
                  source: _sourceLabel,
                  coverUri: _cover(item.coverUrl),
                  totalEpisodes: item.episodeCount,
                );
              })(),
            ],
        ],
        nextCursor: ranking.cursor.isEmpty ? null : ranking.cursor,
        hasMore: ranking.hasMore && ranking.cursor.isNotEmpty,
      );
    } catch (error) {
      throw _feedError(error);
    }
  }

  Future<Series> _series(HongguoApi api, String id) {
    final cached = _seriesFutures[id];
    if (cached != null) return cached;
    final future = () async {
      try {
        return await api.getSeries(id);
      } catch (_) {
        _seriesFutures.remove(id);
        rethrow;
      }
    }();
    _seriesFutures[id] = future;
    return future;
  }

  Future<List<Episode>> _episodes(HongguoApi api, String id) {
    final cached = _episodeFutures[id];
    if (cached != null) return cached;
    final future = () async {
      try {
        final result = <Episode>[];
        String? cursor;
        for (var page = 0; page < 10; page++) {
          final paged = await api.listEpisodes(
            id,
            EpisodeOptions(cursor: cursor),
          );
          result.addAll(paged.items);
          cursor = paged.cursor.isEmpty ? null : paged.cursor;
          if (!paged.hasMore || cursor == null) break;
        }
        return result;
      } catch (_) {
        _episodeFutures.remove(id);
        rethrow;
      }
    }();
    _episodeFutures[id] = future;
    return future;
  }

  VideoFeedItem _mapSummary(SeriesSummary summary) {
    _rememberMeta(summary.id, summary.title, summary.coverUrl);
    return VideoFeedItem(
      id: summary.id,
      title: summary.title,
      sourceId: 'hongguo',
      source: _sourceLabel,
      coverUri: _cover(summary.coverUrl),
      description: summary.description,
      totalEpisodes: summary.episodeCount,
    );
  }

  VideoFeedItem _mapSeries(Series series, List<Episode> episodes) {
    final cover = episodes.isNotEmpty && episodes.first.coverUrl.isNotEmpty
        ? episodes.first.coverUrl
        : series.coverUrl;
    _rememberMeta(series.id, series.title, cover);
    return VideoFeedItem(
      id: series.id,
      title: series.title,
      sourceId: 'hongguo',
      source: _sourceLabel,
      coverUri: _cover(cover),
      description: series.description,
      totalEpisodes: episodes.isNotEmpty
          ? episodes.length
          : series.episodeCount,
      episodes: _mapEpisodes(episodes),
    );
  }

  List<VideoFeedEpisode> _mapEpisodes(List<Episode> episodes) => [
    for (var index = 0; index < episodes.length; index++)
      VideoFeedEpisode(
        index: index,
        title: episodes[index].title.isEmpty
            ? '第${episodes[index].number}集'
            : episodes[index].title,
        episodeId: episodes[index].id,
      ),
  ];

  List<VideoFeedQuality> _qualities(List<VideoStream> streams) {
    final byId = <String, VideoFeedQuality>{};
    for (final stream in streams) {
      if (stream.url.isEmpty) continue;
      final shortSide = _shortSide(stream);
      if (shortSide <= 0) continue;
      final id = stream.definition.trim().isNotEmpty
          ? stream.definition.trim()
          : '${shortSide}p';
      final candidate = VideoFeedQuality(
        id: id,
        label: _qualityLabel(stream.definition, shortSide),
        shortSide: shortSide,
        codec: stream.codec,
        bitrate: stream.bitrate,
        sizeBytes: stream.size,
      );
      final existing = byId[id];
      if (existing == null ||
          _preferStreamCodec(candidate.codec, existing.codec)) {
        byId[id] = candidate;
      }
    }
    final result = byId.values.toList()
      ..sort((a, b) => a.shortSide.compareTo(b.shortSide));
    return result;
  }

  int _shortSide(VideoStream stream) {
    if (stream.width > 0 && stream.height > 0) {
      return stream.width < stream.height ? stream.width : stream.height;
    }
    return stream.height > 0 ? stream.height : stream.width;
  }

  bool _preferStreamCodec(String next, String current) {
    int rank(String codec) {
      final lower = codec.toLowerCase();
      if (lower.contains('avc') || lower.contains('h264')) return 3;
      if (lower.contains('hevc') || lower.contains('bytevc1')) return 2;
      return 1;
    }

    return rank(next) > rank(current);
  }

  VideoStream? _selectStream(List<VideoStream> streams, String? qualityId) {
    final playable = [
      for (final stream in streams)
        if (stream.url.isNotEmpty) stream,
    ];
    if (playable.isEmpty) return null;
    if (qualityId != null && qualityId.isNotEmpty) {
      for (final stream in playable) {
        if (stream.definition == qualityId) return stream;
      }
    }
    final sorted = [...playable]
      ..sort((a, b) => _shortSide(a).compareTo(_shortSide(b)));
    final preferred = [
      for (final stream in sorted)
        if (_shortSide(stream) > 0 && _shortSide(stream) <= 720) stream,
    ];
    return preferred.isNotEmpty ? preferred.last : sorted.first;
  }

  String _qualityLabel(String definition, int shortSide) {
    final trimmed = definition.trim().toUpperCase();
    if (trimmed.isNotEmpty) return trimmed;
    return '${shortSide}P';
  }

  String? _cover(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return null;
    return value;
  }

  VideoFeedException _feedError(Object error) {
    if (error is VideoFeedException) return error;
    if (error is CanceledException) {
      return const VideoFeedException('CANCELLED', '播放准备已取消。');
    }
    if (error is RemoteVideoFailure) {
      return VideoFeedException(error.code, error.message);
    }
    if (error is OpenhongguoException) {
      final message = switch (error.code) {
        ErrorCode.rateLimited => '红果请求太频繁，稍后再试。',
        ErrorCode.anonymousLimited => '红果暂时限制了这个匿名设备，重试或稍后再试。',
        ErrorCode.deviceRejected => '红果设备校验失败，重试或稍后再试。',
        ErrorCode.signatureRejected => '红果接口验证失败，可能需要更新 App。',
        ErrorCode.authenticationRequired => '这个内容需要登录，暂时不能播放。',
        ErrorCode.contentUnavailable => '这部短剧已经下架或不可用。',
        ErrorCode.transport => '红果网络连接失败，检查网络后重试。',
        ErrorCode.drmProtected => '这部短剧的加密方式暂时不支持。',
        ErrorCode.paramInvalid => '红果返回的数据暂时不可用。',
        ErrorCode.challengeRequired => '红果要求额外验证，暂时不能继续。',
        _ => '红果短剧读取失败，稍后重试。',
      };
      return VideoFeedException(error.code.name.toUpperCase(), message);
    }
    return const VideoFeedException('HONGGUO_FAILED', '红果短剧读取失败，稍后重试。');
  }

  @override
  Future<void> close() async {
    _episodeFutures.clear();
    _seriesFutures.clear();
    _seriesMeta.clear();
    final future = _apiFuture;
    _apiFuture = null;
    if (future != null) {
      try {
        final api = await future;
        await api.close();
      } catch (_) {}
    }
    _streamer.dispose();
  }
}
