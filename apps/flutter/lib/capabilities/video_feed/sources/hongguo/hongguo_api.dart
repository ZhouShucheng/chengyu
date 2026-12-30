import 'package:openhongguo/openhongguo.dart';

/// 红果 SDK 的最小接口，方便在不启动原生插件时用固定样本测试映射。
abstract interface class HongguoApi {
  Future<PagedResult<SeriesSummary>> discover(DiscoverOptions options);

  Future<PagedResult<SeriesSummary>> search(
    String query,
    SearchOptions options,
  );

  Future<Series> getSeries(String seriesId);

  Future<PagedResult<Episode>> listEpisodes(
    String seriesId,
    EpisodeOptions options,
  );

  Future<PlaybackResult> resolvePlayback(String episodeId);

  Future<ShortRanking> shortRank(ShortRankQuery query);

  Future<List<FilterRow>> shortFilterPanel(String genre);

  Future<ShortFilterPage> shortFilter(ShortFilterQuery query);

  Future<void> close();
}

class OpenhongguoApi implements HongguoApi {
  OpenhongguoApi._(this._client);

  final OpenhongguoClient _client;
  bool _closed = false;

  static Future<OpenhongguoApi> create() async {
    final client = await OpenhongguoClient.create();
    return OpenhongguoApi._(client);
  }

  @override
  Future<PagedResult<SeriesSummary>> discover(DiscoverOptions options) =>
      _client.discover(options);

  @override
  Future<PagedResult<SeriesSummary>> search(
    String query,
    SearchOptions options,
  ) => _client.search(query, options);

  @override
  Future<Series> getSeries(String seriesId) => _client.getSeries(seriesId);

  @override
  Future<PagedResult<Episode>> listEpisodes(
    String seriesId,
    EpisodeOptions options,
  ) => _client.listEpisodes(seriesId, options);

  @override
  Future<PlaybackResult> resolvePlayback(String episodeId) =>
      _client.resolvePlayback(episodeId);

  @override
  Future<ShortRanking> shortRank(ShortRankQuery query) =>
      _client.shortRank(query);

  @override
  Future<List<FilterRow>> shortFilterPanel(String genre) =>
      _client.shortFilterPanel(genre);

  @override
  Future<ShortFilterPage> shortFilter(ShortFilterQuery query) =>
      _client.shortFilter(query);

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      await _client.release();
    } catch (_) {}
  }
}
