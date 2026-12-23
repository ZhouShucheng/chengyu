import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/music_feed/music_feed_playlists.dart';
import '../../../capabilities/music_feed/music_feed_types.dart';
import 'music_recommendation_controller.dart';

/// 推荐歌单页的在线平台：三个已接入音源的公开匿名推荐歌单。
class MusicPlaylistsPlatform {
  const MusicPlaylistsPlatform({required this.id, required this.name});

  final String id;
  final String name;
}

const List<MusicPlaylistsPlatform> musicPlaylistsPlatforms = [
  MusicPlaylistsPlatform(id: 'soda', name: '汽水音乐'),
  MusicPlaylistsPlatform(id: 'qq', name: 'QQ 音乐'),
  MusicPlaylistsPlatform(id: 'netease', name: '网易云音乐'),
];

enum MusicPlaylistsStatus { idle, loading, ready, error }

/// 某个平台 tab 的推荐歌单状态（会话内缓存，不落盘）。
class MusicPlaylistsTabState {
  const MusicPlaylistsTabState({
    this.status = MusicPlaylistsStatus.idle,
    this.playlists = const [],
    this.offset = 0,
    this.hasMore = false,
    this.error,
  });

  final MusicPlaylistsStatus status;
  final List<MusicFeedPlaylist> playlists;
  final int offset;
  final bool hasMore;
  final String? error;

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
  }) => MusicPlaylistsTabState(
    status: status ?? this.status,
    playlists: List.unmodifiable(playlists ?? this.playlists),
    offset: offset ?? this.offset,
    hasMore: hasMore ?? this.hasMore,
    error: clearError ? null : error ?? this.error,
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

typedef MusicPlaylistTracksFetcher =
    Future<MusicFeedPlaylistTrackPage> Function(
      String sourceId,
      String playlistId, {
      int offset,
      int limit,
      String? cursor,
    });

/// 推荐歌单页控制器：三个平台 tab 各自加载、换一批、会话内缓存，
/// QQ 卡片按平台详情后台补封面与歌曲数。
class MusicRecommendedPlaylistsController extends ChangeNotifier {
  MusicRecommendedPlaylistsController({
    MusicRecommendationController? recommendations,
    MusicPlaylistsFetcher? playlistFetcher,
    MusicPlaylistTracksFetcher? tracksFetcher,
    MusicPlaylistsTabStore? tabStore,
    this.pageSize = 20,
  }) : _playlistFetcher =
           playlistFetcher ?? recommendations?.fetchRecommendedPlaylists,
       _tracksFetcher = tracksFetcher ?? recommendations?.fetchPlaylistTracks,
       _tabStore = tabStore ?? JsonMusicPlaylistsTabStore();

  final MusicPlaylistsFetcher? _playlistFetcher;
  final MusicPlaylistTracksFetcher? _tracksFetcher;
  final MusicPlaylistsTabStore _tabStore;
  final int pageSize;

  final List<MusicPlaylistsTabState> _states = [
    for (final _ in musicPlaylistsPlatforms) const MusicPlaylistsTabState(),
  ];
  final Set<int> _loadingTabs = {};
  final List<int> _backfillGeneration = [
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
    final generation = _backfillGeneration[index] + 1;
    _backfillGeneration[index] = generation;
    _loadingTabs.add(index);
    _states[index] = state.copyWith(
      status: MusicPlaylistsStatus.loading,
      clearError: true,
    );
    notifyListeners();
    try {
      final page = await fetcher(platform.id, offset: 0, limit: pageSize);
      if (_disposed) return;
      _states[index] = MusicPlaylistsTabState(
        status: MusicPlaylistsStatus.ready,
        playlists: page.items,
        offset: page.nextOffset,
        hasMore: page.hasMore,
      );
      notifyListeners();
      if (platform.id == 'qq') {
        unawaited(_backfillQqCovers(index, generation));
      }
    } on MusicFeedException catch (failure) {
      if (_disposed) return;
      _states[index] = state.copyWith(
        status: MusicPlaylistsStatus.error,
        error: failure.message,
      );
      notifyListeners();
    } catch (_) {
      if (_disposed) return;
      _states[index] = state.copyWith(
        status: MusicPlaylistsStatus.error,
        error: '推荐歌单加载失败，请稍后重试。',
      );
      notifyListeners();
    } finally {
      _loadingTabs.remove(index);
    }
  }

  /// 换一批：整批替换并返回是否真的换到了新内容（三个平台都可能重复）。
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
    final generation = _backfillGeneration[index] + 1;
    _backfillGeneration[index] = generation;
    _loadingTabs.add(index);
    _states[index] = state.copyWith(
      status: MusicPlaylistsStatus.loading,
      clearError: true,
    );
    notifyListeners();
    try {
      final page = await fetcher(platform.id, offset: offset, limit: pageSize);
      if (_disposed) return false;
      final previousIds = [for (final item in state.playlists) item.id];
      final nextIds = [for (final item in page.items) item.id];
      if (previousIds.length == nextIds.length &&
          previousIds.every(nextIds.contains)) {
        _states[index] = state.copyWith(status: MusicPlaylistsStatus.ready);
        notifyListeners();
        return false;
      }
      _states[index] = MusicPlaylistsTabState(
        status: MusicPlaylistsStatus.ready,
        playlists: page.items,
        offset: page.nextOffset,
        hasMore: page.hasMore,
      );
      notifyListeners();
      if (platform.id == 'qq') {
        unawaited(_backfillQqCovers(index, generation));
      }
      return true;
    } on MusicFeedException catch (failure) {
      if (_disposed) return false;
      _states[index] = state.copyWith(
        status: MusicPlaylistsStatus.error,
        error: failure.message,
      );
      notifyListeners();
      return false;
    } catch (_) {
      if (_disposed) return false;
      _states[index] = state.copyWith(
        status: MusicPlaylistsStatus.error,
        error: '推荐歌单加载失败，请稍后重试。',
      );
      notifyListeners();
      return false;
    } finally {
      _loadingTabs.remove(index);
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

  /// QQ 推荐歌单卡片缺封面时间按详情并发 2 张补齐封面、歌曲数与作者；
  /// 待补 id 列表固定不变，避免边补边缩短导致漏项。
  Future<void> _backfillQqCovers(int index, int generation) async {
    const concurrency = 2;
    if (_disposed || _backfillGeneration[index] != generation) return;
    final initial = _states[index];
    if (initial.status != MusicPlaylistsStatus.ready) return;
    final ids = [
      for (final playlist in initial.playlists)
        if (playlist.coverUrl == null) playlist.id,
    ];
    var cursor = 0;
    while (cursor < ids.length) {
      if (_disposed || _backfillGeneration[index] != generation) return;
      final end = (cursor + concurrency).clamp(cursor, ids.length);
      final batch = ids.sublist(cursor, end);
      cursor = end;
      final metas = await Future.wait([
        for (final id in batch) _qqPlaylistMeta(id),
      ]);
      if (_disposed || _backfillGeneration[index] != generation) return;
      if (metas.every((meta) => meta == null)) continue;
      final current = _states[index];
      final metasById = <String, MusicFeedPlaylist>{};
      for (final meta in metas) {
        if (meta != null) metasById[meta.id] = meta;
      }
      final merged = <MusicFeedPlaylist>[];
      var changed = false;
      for (final playlist in current.playlists) {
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
      if (changed) {
        _states[index] = current.copyWith(playlists: merged);
        notifyListeners();
      }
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
    for (var i = 0; i < _backfillGeneration.length; i += 1) {
      _backfillGeneration[i] += 1;
    }
    super.dispose();
  }
}
