import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/music_feed/music_feed_playlists.dart';
import '../../../capabilities/music_feed/music_feed_types.dart';
import 'music_recommendation_controller.dart';

/// 推荐歌单页的在线平台：已接入音源的公开匿名推荐歌单。
class MusicPlaylistsPlatform {
  const MusicPlaylistsPlatform({required this.id, required this.name});

  final String id;
  final String name;
}

const List<MusicPlaylistsPlatform> musicPlaylistsPlatforms = [
  MusicPlaylistsPlatform(id: 'soda', name: '汽水音乐'),
  MusicPlaylistsPlatform(id: 'qq', name: 'QQ 音乐'),
  MusicPlaylistsPlatform(id: 'netease', name: '网易云音乐'),
  MusicPlaylistsPlatform(id: 'bilibili', name: 'B 站'),
  MusicPlaylistsPlatform(id: 'youtube', name: 'YouTube'),
];

enum MusicPlaylistsStatus { idle, loading, ready, error }

/// 某个平台 tab 的搜索状态（会话内按 tab 独立保留，不落盘）。
class MusicPlaylistsSearchState {
  const MusicPlaylistsSearchState({
    this.query = '',
    this.status = MusicPlaylistsStatus.idle,
    this.playlists = const [],
    this.offset = 0,
    this.nextCursor,
    this.hasMore = false,
    this.error,
    this.loadingMore = false,
    this.loadMoreError,
  });

  final String query;
  final MusicPlaylistsStatus status;
  final List<MusicFeedPlaylist> playlists;
  final int offset;
  final String? nextCursor;
  final bool hasMore;
  final String? error;
  final bool loadingMore;
  final String? loadMoreError;

  /// 有关键词即处于搜索视图；清空关键词回到推荐列表。
  bool get isActive => query.trim().isNotEmpty;

  bool get isBusy =>
      status == MusicPlaylistsStatus.loading ||
      status == MusicPlaylistsStatus.idle;

  MusicPlaylistsSearchState copyWith({
    String? query,
    MusicPlaylistsStatus? status,
    List<MusicFeedPlaylist>? playlists,
    int? offset,
    String? nextCursor,
    bool clearNextCursor = false,
    bool? hasMore,
    String? error,
    bool clearError = false,
    bool? loadingMore,
    String? loadMoreError,
    bool clearLoadMoreError = false,
  }) => MusicPlaylistsSearchState(
    query: query ?? this.query,
    status: status ?? this.status,
    playlists: List.unmodifiable(playlists ?? this.playlists),
    offset: offset ?? this.offset,
    nextCursor: clearNextCursor ? null : nextCursor ?? this.nextCursor,
    hasMore: hasMore ?? this.hasMore,
    error: clearError ? null : error ?? this.error,
    loadingMore: loadingMore ?? this.loadingMore,
    loadMoreError: clearLoadMoreError
        ? null
        : loadMoreError ?? this.loadMoreError,
  );
}

/// 某个平台 tab 的推荐歌单状态（会话内缓存，不落盘）。
class MusicPlaylistsTabState {
  const MusicPlaylistsTabState({
    this.status = MusicPlaylistsStatus.idle,
    this.playlists = const [],
    this.offset = 0,
    this.hasMore = false,
    this.error,
    this.loadingMore = false,
    this.loadMoreError,
    this.search = const MusicPlaylistsSearchState(),
  });

  final MusicPlaylistsStatus status;
  final List<MusicFeedPlaylist> playlists;
  final int offset;
  final bool hasMore;
  final String? error;
  final bool loadingMore;
  final String? loadMoreError;
  final MusicPlaylistsSearchState search;

  bool get isBusy =>
      status == MusicPlaylistsStatus.loading ||
      status == MusicPlaylistsStatus.idle;

  MusicPlaylistsTabState copyWith({
    MusicPlaylistsStatus? status,
    List<MusicFeedPlaylist>? playlists,
    int? offset,
    bool? hasMore,
    String? error,
    bool clearError = false,
    bool? loadingMore,
    String? loadMoreError,
    bool clearLoadMoreError = false,
    MusicPlaylistsSearchState? search,
  }) => MusicPlaylistsTabState(
    status: status ?? this.status,
    playlists: List.unmodifiable(playlists ?? this.playlists),
    offset: offset ?? this.offset,
    hasMore: hasMore ?? this.hasMore,
    error: clearError ? null : error ?? this.error,
    loadingMore: loadingMore ?? this.loadingMore,
    loadMoreError: clearLoadMoreError
        ? null
        : loadMoreError ?? this.loadMoreError,
    search: search ?? this.search,
  );
}

/// 上次停留的平台 tab 持久化（只存平台 id，读写失败静默降级）。
abstract interface class MusicPlaylistsTabStore {
  Future<String?> load();

  Future<void> save(String platformId);
}

/// `<support>/music-playlists-tab.json`。
class JsonMusicPlaylistsTabStore implements MusicPlaylistsTabStore {
  JsonMusicPlaylistsTabStore({AppFiles? files})
    : _files = files ?? createAppFiles();

  final AppFiles _files;
  String? _path;

  Future<String> _filePath() async =>
      _path ??= '${await _files.supportDir()}/music-playlists-tab.json';

  @override
  Future<String?> load() async {
    try {
      final raw = await _files.readText(await _filePath());
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final tab = decoded['tab'];
      return tab is String && tab.trim().isNotEmpty ? tab.trim() : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(String platformId) async {
    try {
      await _files.writeText(
        await _filePath(),
        jsonEncode({'tab': platformId}),
      );
    } catch (_) {
      // 写失败不影响当前选择
    }
  }
}

/// 测试与内存场景使用。
class MemoryMusicPlaylistsTabStore implements MusicPlaylistsTabStore {
  MemoryMusicPlaylistsTabStore([this.tab]);

  String? tab;

  @override
  Future<String?> load() async => tab;

  @override
  Future<void> save(String platformId) async {
    tab = platformId;
  }
}

typedef MusicPlaylistsFetcher = Future<MusicFeedPlaylistPage> Function(
  String sourceId, {
  int offset,
  int limit,
});

typedef MusicPlaylistsSearchFetcher = Future<MusicFeedPlaylistPage> Function(
  String sourceId,
  String query, {
  int offset,
  int limit,
  String? cursor,
});

typedef MusicPlaylistTracksFetcher =
    Future<MusicFeedPlaylistTrackPage> Function(
      String sourceId,
      String playlistId, {
      int offset,
      int limit,
      String? cursor,
    });

/// 推荐歌单页控制器：三个平台 tab 各自加载、换一批、查看更多、搜索，
/// 推荐与搜索状态按 tab 独立保留；QQ 卡片缺封面时后台补齐。
class MusicRecommendedPlaylistsController extends ChangeNotifier {
  MusicRecommendedPlaylistsController({
    MusicRecommendationController? recommendations,
    MusicPlaylistsFetcher? playlistFetcher,
    MusicPlaylistsSearchFetcher? searchFetcher,
    MusicPlaylistTracksFetcher? tracksFetcher,
    MusicPlaylistsTabStore? tabStore,
    this.pageSize = 20,
  }) : _playlistFetcher =
           playlistFetcher ?? recommendations?.fetchRecommendedPlaylists,
       _searchFetcher = searchFetcher ?? recommendations?.searchPlaylists,
       _tracksFetcher = tracksFetcher ?? recommendations?.fetchPlaylistTracks,
       _tabStore = tabStore ?? JsonMusicPlaylistsTabStore();

  final MusicPlaylistsFetcher? _playlistFetcher;
  final MusicPlaylistsSearchFetcher? _searchFetcher;
  final MusicPlaylistTracksFetcher? _tracksFetcher;
  final MusicPlaylistsTabStore _tabStore;
  final int pageSize;

  final List<MusicPlaylistsTabState> _states = [
    for (final _ in musicPlaylistsPlatforms) const MusicPlaylistsTabState(),
  ];
  final Set<int> _loadingTabs = {};
  final List<int> _recommendGeneration = [
    for (final _ in musicPlaylistsPlatforms) 0,
  ];
  final List<int> _searchGeneration = [
    for (final _ in musicPlaylistsPlatforms) 0,
  ];
  int _selected = 0;
  bool _initialized = false;
  bool _disposed = false;

  int get selected => _selected;
  MusicPlaylistsTabState stateAt(int index) => _states[index];
  MusicPlaylistsTabState get currentState => _states[_selected];

  /// 读取上次平台 tab 并加载它的第一页；只执行一次。
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    final saved = await _tabStore.load();
    if (_disposed) return;
    final index = musicPlaylistsPlatforms.indexWhere(
      (platform) => platform.id == saved,
    );
    if (index >= 0) _selected = index;
    notifyListeners();
    await ensureLoaded();
  }

  void selectTab(int index) {
    if (index < 0 || index >= musicPlaylistsPlatforms.length) return;
    if (_selected == index) return;
    _selected = index;
    notifyListeners();
    unawaited(_tabStore.save(musicPlaylistsPlatforms[index].id));
    unawaited(ensureLoaded());
  }

  Future<void> ensureLoaded({bool force = false}) =>
      load(_selected, force: force);

  /// 加载一个平台的第一页；[force] 为 true 时强制重取（错误重试）。
  Future<void> load(int index, {bool force = false}) async {
    final platform = musicPlaylistsPlatforms[index];
    final state = _states[index];
    if (_loadingTabs.contains(index)) return;
    if (!force && state.status == MusicPlaylistsStatus.ready) return;
    final fetcher = _playlistFetcher;
    if (fetcher == null) {
      _states[index] = state.copyWith(
        status: MusicPlaylistsStatus.error,
        error: '当前版本不支持推荐歌单。',
      );
      notifyListeners();
      return;
    }
    final generation = _recommendGeneration[index] + 1;
    _recommendGeneration[index] = generation;
    _loadingTabs.add(index);
    _states[index] = _states[index].copyWith(
      status: MusicPlaylistsStatus.loading,
      clearError: true,
      loadingMore: false,
      clearLoadMoreError: true,
    );
    notifyListeners();
    try {
      final page = await fetcher(platform.id, offset: 0, limit: pageSize);
      if (_disposed || _recommendGeneration[index] != generation) return;
      _states[index] = MusicPlaylistsTabState(
        status: MusicPlaylistsStatus.ready,
        playlists: page.items,
        offset: page.nextOffset,
        hasMore: page.hasMore,
        search: _states[index].search,
      );
      notifyListeners();
      if (platform.id == 'qq') {
        unawaited(_backfillQqCovers(index, generation));
      }
    } on MusicFeedException catch (failure) {
      if (_disposed || _recommendGeneration[index] != generation) return;
      _states[index] = _states[index].copyWith(
        status: MusicPlaylistsStatus.error,
        error: failure.message,
      );
      notifyListeners();
    } catch (_) {
      if (_disposed || _recommendGeneration[index] != generation) return;
      _states[index] = _states[index].copyWith(
        status: MusicPlaylistsStatus.error,
        error: '推荐歌单加载失败，请稍后重试。',
      );
      notifyListeners();
    } finally {
      _loadingTabs.remove(index);
    }
  }

  /// 换一批：整批替换推荐列表并返回是否真的换到了新内容（三个平台都可能重复）。
  Future<bool> changeBatch() async {
    final index = _selected;
    final platform = musicPlaylistsPlatforms[index];
    final state = _states[index];
    if (_loadingTabs.contains(index) ||
        state.status == MusicPlaylistsStatus.loading) {
      return false;
    }
    final fetcher = _playlistFetcher;
    if (fetcher == null) return false;
    final offset = state.hasMore ? state.offset : 0;
    final generation = _recommendGeneration[index] + 1;
    _recommendGeneration[index] = generation;
    _loadingTabs.add(index);
    _states[index] = _states[index].copyWith(
      status: MusicPlaylistsStatus.loading,
      clearError: true,
      loadingMore: false,
      clearLoadMoreError: true,
    );
    notifyListeners();
    try {
      final page = await fetcher(platform.id, offset: offset, limit: pageSize);
      if (_disposed || _recommendGeneration[index] != generation) return false;
      final previousIds = [for (final item in state.playlists) item.id];
      final nextIds = [for (final item in page.items) item.id];
      if (previousIds.length == nextIds.length &&
          previousIds.every(nextIds.contains)) {
        _states[index] = _states[index].copyWith(
          status: MusicPlaylistsStatus.ready,
        );
        notifyListeners();
        return false;
      }
      _states[index] = MusicPlaylistsTabState(
        status: MusicPlaylistsStatus.ready,
        playlists: page.items,
        offset: page.nextOffset,
        hasMore: page.hasMore,
        search: _states[index].search,
      );
      notifyListeners();
      if (platform.id == 'qq') {
        unawaited(_backfillQqCovers(index, generation));
      }
      return true;
    } on MusicFeedException catch (failure) {
      if (_disposed || _recommendGeneration[index] != generation) return false;
      _states[index] = _states[index].copyWith(
        status: MusicPlaylistsStatus.error,
        error: failure.message,
      );
      notifyListeners();
      return false;
    } catch (_) {
      if (_disposed || _recommendGeneration[index] != generation) return false;
      _states[index] = _states[index].copyWith(
        status: MusicPlaylistsStatus.error,
        error: '推荐歌单加载失败，请稍后重试。',
      );
      notifyListeners();
      return false;
    } finally {
      _loadingTabs.remove(index);
    }
  }

  /// 在当前 tab 的当前视图（搜索结果或推荐列表）追加一页。
  Future<void> loadMore() {
    final index = _selected;
    if (_states[index].search.isActive) {
      return _loadMoreSearch(index);
    }
    return _loadMoreRecommend(index);
  }

  /// 搜索当前 tab 对应平台的公开歌单；[query] 去掉首尾空白，空关键词忽略。
  Future<void> search(String query) async {
    final keyword = query.trim();
    if (keyword.isEmpty) return;
    final index = _selected;
    final platform = musicPlaylistsPlatforms[index];
    final current = _states[index];
    if (current.search.status == MusicPlaylistsStatus.loading &&
        current.search.query == keyword) {
      return;
    }
    final fetcher = _searchFetcher;
    if (fetcher == null) {
      _states[index] = current.copyWith(
        search: MusicPlaylistsSearchState(
          query: keyword,
          status: MusicPlaylistsStatus.error,
          error: '当前版本不支持搜索歌单。',
        ),
      );
      notifyListeners();
      return;
    }
    final generation = _searchGeneration[index] + 1;
    _searchGeneration[index] = generation;
    _states[index] = current.copyWith(
      search: MusicPlaylistsSearchState(
        query: keyword,
        status: MusicPlaylistsStatus.loading,
      ),
    );
    notifyListeners();
    try {
      final page = await fetcher(
        platform.id,
        keyword,
        offset: 0,
        limit: pageSize,
      );
      if (_disposed || _searchGeneration[index] != generation) return;
      final updated = _states[index];
      if (!updated.search.isActive || updated.search.query != keyword) return;
      _states[index] = updated.copyWith(
        search: MusicPlaylistsSearchState(
          query: keyword,
          status: MusicPlaylistsStatus.ready,
          playlists: page.items,
          offset: page.nextOffset,
          nextCursor: page.nextCursor,
          hasMore: page.hasMore,
        ),
      );
      notifyListeners();
      if (platform.id == 'qq') {
        unawaited(_backfillQqSearchCovers(index, generation));
      }
    } on MusicFeedException catch (failure) {
      if (_disposed || _searchGeneration[index] != generation) return;
      final updated = _states[index];
      if (!updated.search.isActive || updated.search.query != keyword) return;
      _states[index] = updated.copyWith(
        search: MusicPlaylistsSearchState(
          query: keyword,
          status: MusicPlaylistsStatus.error,
          error: failure.message,
        ),
      );
      notifyListeners();
    } catch (_) {
      if (_disposed || _searchGeneration[index] != generation) return;
      final updated = _states[index];
      if (!updated.search.isActive || updated.search.query != keyword) return;
      _states[index] = updated.copyWith(
        search: MusicPlaylistsSearchState(
          query: keyword,
          status: MusicPlaylistsStatus.error,
          error: '歌单搜索失败，请稍后重试。',
        ),
      );
      notifyListeners();
    }
  }

  /// 清除当前 tab 的搜索词与搜索结果，回到推荐列表（推荐状态不动）。
  void clearSearch() {
    final index = _selected;
    final state = _states[index];
    if (!state.search.isActive &&
        state.search.status == MusicPlaylistsStatus.idle) {
      return;
    }
    _searchGeneration[index] += 1;
    _states[index] = state.copyWith(search: const MusicPlaylistsSearchState());
    notifyListeners();
  }

  Future<void> _loadMoreRecommend(int index) async {
    final platform = musicPlaylistsPlatforms[index];
    final state = _states[index];
    if (_loadingTabs.contains(index) ||
        state.status != MusicPlaylistsStatus.ready ||
        !state.hasMore ||
        state.loadingMore) {
      return;
    }
    final fetcher = _playlistFetcher;
    if (fetcher == null) return;
    final generation = _recommendGeneration[index];
    _states[index] = state.copyWith(
      loadingMore: true,
      clearLoadMoreError: true,
    );
    notifyListeners();
    try {
      final page = await fetcher(
        platform.id,
        offset: state.offset,
        limit: pageSize,
      );
      if (_disposed || _recommendGeneration[index] != generation) return;
      final current = _states[index];
      final merged = _mergePlaylists(current.playlists, page.items);
      _states[index] = current.copyWith(
        playlists: merged,
        offset: page.nextOffset,
        hasMore: page.hasMore,
        loadingMore: false,
        clearLoadMoreError: true,
      );
      notifyListeners();
      if (platform.id == 'qq') {
        unawaited(_backfillQqCovers(index, generation));
      }
    } on MusicFeedException catch (failure) {
      if (_disposed || _recommendGeneration[index] != generation) return;
      _states[index] = _states[index].copyWith(
        loadingMore: false,
        loadMoreError: failure.message,
      );
      notifyListeners();
    } catch (_) {
      if (_disposed || _recommendGeneration[index] != generation) return;
      _states[index] = _states[index].copyWith(
        loadingMore: false,
        loadMoreError: '推荐歌单加载失败，请稍后重试。',
      );
      notifyListeners();
    }
  }

  Future<void> _loadMoreSearch(int index) async {
    final platform = musicPlaylistsPlatforms[index];
    final state = _states[index];
    final search = state.search;
    if (!search.isActive ||
        search.status != MusicPlaylistsStatus.ready ||
        !search.hasMore ||
        search.loadingMore) {
      return;
    }
    final fetcher = _searchFetcher;
    if (fetcher == null) return;
    final generation = _searchGeneration[index];
    final query = search.query;
    _states[index] = state.copyWith(
      search: search.copyWith(loadingMore: true, clearLoadMoreError: true),
    );
    notifyListeners();
    try {
      final page = await fetcher(
        platform.id,
        query,
        offset: search.offset,
        limit: pageSize,
        cursor: search.nextCursor,
      );
      if (_disposed || _searchGeneration[index] != generation) return;
      final current = _states[index];
      if (!current.search.isActive || current.search.query != query) return;
      final merged = _mergePlaylists(current.search.playlists, page.items);
      _states[index] = current.copyWith(
        search: current.search.copyWith(
          playlists: merged,
          offset: page.nextOffset,
          nextCursor: page.nextCursor,
          clearNextCursor: page.nextCursor == null,
          hasMore: page.hasMore,
          loadingMore: false,
          clearLoadMoreError: true,
        ),
      );
      notifyListeners();
      if (platform.id == 'qq') {
        unawaited(_backfillQqSearchCovers(index, generation));
      }
    } on MusicFeedException catch (failure) {
      if (_disposed || _searchGeneration[index] != generation) return;
      final current = _states[index];
      _states[index] = current.copyWith(
        search: current.search.copyWith(
          loadingMore: false,
          loadMoreError: failure.message,
        ),
      );
      notifyListeners();
    } catch (_) {
      if (_disposed || _searchGeneration[index] != generation) return;
      final current = _states[index];
      _states[index] = current.copyWith(
        search: current.search.copyWith(
          loadingMore: false,
          loadMoreError: '歌单搜索失败，请稍后重试。',
        ),
      );
      notifyListeners();
    }
  }

  /// 读取歌单歌曲的一页；详情页自行持有分页状态。
  Future<MusicFeedPlaylistTrackPage> loadTracks({
    required String sourceId,
    required String playlistId,
    int offset = 0,
    int limit = 100,
    String? cursor,
  }) {
    final fetcher = _tracksFetcher;
    if (fetcher == null) {
      throw const MusicFeedException('UNSUPPORTED', '当前版本不支持在线歌单。');
    }
    return fetcher(
      sourceId,
      playlistId,
      offset: offset,
      limit: limit,
      cursor: cursor,
    );
  }

  List<MusicFeedPlaylist> _mergePlaylists(
    List<MusicFeedPlaylist> existing,
    List<MusicFeedPlaylist> incoming,
  ) {
    final seen = <String>{for (final item in existing) item.id};
    final merged = <MusicFeedPlaylist>[...existing];
    for (final item in incoming) {
      if (seen.add(item.id)) merged.add(item);
    }
    return merged;
  }

  /// QQ 推荐歌单卡片缺封面时间按详情并发 2 张补齐封面、歌曲数与作者；
  /// 待补 id 列表固定不变，避免边补边缩短导致漏项。
  Future<void> _backfillQqCovers(int index, int generation) async {
    await _backfillQqPlaylists(
      isCurrent: () => !_disposed && _recommendGeneration[index] == generation,
      read: () => _states[index].playlists,
      write: (merged) {
        _states[index] = _states[index].copyWith(playlists: merged);
        notifyListeners();
      },
    );
  }

  /// QQ 搜索结果缺封面时同样按详情并发 2 张补齐，只改搜索状态。
  Future<void> _backfillQqSearchCovers(int index, int generation) async {
    await _backfillQqPlaylists(
      isCurrent: () =>
          !_disposed &&
          _searchGeneration[index] == generation &&
          _states[index].search.isActive,
      read: () => _states[index].search.playlists,
      write: (merged) {
        _states[index] = _states[index].copyWith(
          search: _states[index].search.copyWith(playlists: merged),
        );
        notifyListeners();
      },
    );
  }

  Future<void> _backfillQqPlaylists({
    required bool Function() isCurrent,
    required List<MusicFeedPlaylist> Function() read,
    required void Function(List<MusicFeedPlaylist> merged) write,
  }) async {
    const concurrency = 2;
    if (!isCurrent()) return;
    final ids = [
      for (final playlist in read())
        if (playlist.coverUrl == null) playlist.id,
    ];
    var cursor = 0;
    while (cursor < ids.length) {
      if (!isCurrent()) return;
      final end = (cursor + concurrency).clamp(cursor, ids.length);
      final batch = ids.sublist(cursor, end);
      cursor = end;
      final metas = await Future.wait([
        for (final id in batch) _qqPlaylistMeta(id),
      ]);
      if (!isCurrent()) return;
      if (metas.every((meta) => meta == null)) continue;
      final metasById = <String, MusicFeedPlaylist>{};
      for (final meta in metas) {
        if (meta != null) metasById[meta.id] = meta;
      }
      final merged = <MusicFeedPlaylist>[];
      var changed = false;
      for (final playlist in read()) {
        final meta = metasById[playlist.id];
        if (meta == null) {
          merged.add(playlist);
          continue;
        }
        changed = true;
        merged.add(
          playlist.copyWith(
            coverUrl: meta.coverUrl,
            trackCount: meta.trackCount,
            owner: meta.owner,
            description: meta.description,
          ),
        );
      }
      if (changed) write(merged);
    }
  }

  Future<MusicFeedPlaylist?> _qqPlaylistMeta(String playlistId) async {
    final fetcher = _tracksFetcher;
    if (fetcher == null) return null;
    try {
      final page = await fetcher('qq', playlistId, offset: 0, limit: 1);
      return page.playlist;
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (var i = 0; i < _recommendGeneration.length; i += 1) {
      _recommendGeneration[i] += 1;
    }
    for (var i = 0; i < _searchGeneration.length; i += 1) {
      _searchGeneration[i] += 1;
    }
    super.dispose();
  }
}
