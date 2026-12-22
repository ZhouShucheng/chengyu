import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../capabilities/music_feed/music_feed_http.dart';
import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../capabilities/music_feed/sources/netease/netease_account.dart';
import '../../../capabilities/music_feed/sources/netease/netease_credential.dart';
import '../../../capabilities/music_feed/sources/netease/netease_endpoints.dart';
import '../../../capabilities/music_feed/sources/netease/netease_models.dart';
import '../../../capabilities/platform_login/platform_login_types.dart';
import '../../platform_login/platform_login_controller.dart';
import 'music_track.dart';

const String neteaseAccountProviderId = 'netease';

enum NeteaseLibraryStatus { idle, loading, ready, error }

enum NeteaseTrackListStatus { idle, loading, ready, error }

/// 某个网易云歌单的曲目列表状态（会话内缓存，不落盘）。
class NeteasePlaylistTracksState {
  const NeteasePlaylistTracksState({
    this.status = NeteaseTrackListStatus.idle,
    this.tracks = const [],
    this.hasMore = false,
    this.nextOffset = 0,
    this.error,
  });

  final NeteaseTrackListStatus status;
  final List<MusicTrack> tracks;
  final bool hasMore;
  final int nextOffset;
  final String? error;

  NeteasePlaylistTracksState copyWith({
    NeteaseTrackListStatus? status,
    List<MusicTrack>? tracks,
    bool? hasMore,
    int? nextOffset,
    String? error,
    bool clearError = false,
  }) => NeteasePlaylistTracksState(
    status: status ?? this.status,
    tracks: List.unmodifiable(tracks ?? this.tracks),
    hasMore: hasMore ?? this.hasMore,
    nextOffset: nextOffset ?? this.nextOffset,
    error: clearError ? null : error ?? this.error,
  );
}

/// 网易云音乐账号库：读取官方收藏（我喜欢的音乐）与歌单，并把播放器里的
/// 收藏 / 加入歌单操作同步到网易云账号。
///
/// 数据只在会话内存缓存，不写入本地口味数据；所有写操作直接请求官方接口，
/// 失败时回滚本地视图并抛出 [MusicFeedException] 供界面提示。
class NeteaseAccountLibraryController extends ChangeNotifier {
  NeteaseAccountLibraryController({
    required this.platformLogin,
    MusicFeedTransport? transport,
  }) : _transport = transport ?? createMusicFeedTransport(),
       _ownsTransport = transport == null {
    _wasLoggedIn = isLoggedIn;
    platformLogin.addListener(_onLoginChanged);
  }

  final PlatformLoginController platformLogin;
  final MusicFeedTransport _transport;
  final bool _ownsTransport;

  bool _wasLoggedIn = false;
  bool _disposed = false;
  int _generation = 0;

  NeteaseLibraryStatus _status = NeteaseLibraryStatus.idle;
  String? _error;
  List<NeteaseAccountPlaylist> _playlists = const [];
  List<NeteaseAccountPlaylist> _collectedPlaylists = const [];
  NeteasePlaylistTracksState _favoritesState =
      const NeteasePlaylistTracksState();
  final Map<String, NeteasePlaylistTracksState> _playlistStates = {};
  final Map<String, bool> _favoriteOverrides = {};
  final Map<String, MusicTrack> _favoriteAdditions = {};
  final Set<String> _favoritePending = {};
  final Set<String> _favoriteStatusRequested = {};
  final Set<String> _playlistPending = {};
  final Set<String> _likedIds = {};
  bool _likedIdsLoaded = false;
  Future<void>? _likedIdsLoading;
  Future<void>? _refreshing;
  Future<void>? _favoritesLoading;
  final Map<String, Future<void>> _playlistLoading = {};
  final Map<String, Future<void>> _countSyncing = {};

  bool get isLoggedIn => platformLogin.isLoggedIn(neteaseAccountProviderId);

  bool get vaultSupported => platformLogin.vaultSupported;

  NeteaseLibraryStatus get status => _status;

  String? get error => _error;

  List<NeteaseAccountPlaylist> get playlists => List.unmodifiable(_playlists);

  List<NeteaseAccountPlaylist> get collectedPlaylists =>
      List.unmodifiable(_collectedPlaylists);

  NeteaseAccountPlaylist? get likedPlaylist {
    for (final playlist in _playlists) {
      if (playlist.isLiked) return playlist;
    }
    return null;
  }

  /// 用户自建歌单，可加入 / 移除歌曲。
  List<NeteaseAccountPlaylist> get editablePlaylists => [
    for (final playlist in _playlists)
      if (playlist.isEditable) playlist,
  ];

  NeteaseAccountPlaylist? playlistById(String id) {
    for (final playlist in _playlists) {
      if (playlist.id == id) return playlist;
    }
    for (final playlist in _collectedPlaylists) {
      if (playlist.id == id) return playlist;
    }
    return null;
  }

  NeteasePlaylistTracksState get favoritesState => _favoritesState;

  List<MusicTrack> get favorites => _favoritesState.tracks;

  NeteasePlaylistTracksState playlistTracksState(String playlistId) =>
      _playlistStates[playlistId] ?? const NeteasePlaylistTracksState();

  bool isFavoritePending(String trackId) => _favoritePending.contains(trackId);

  bool isPlaylistPending(String playlistId) =>
      _playlistPending.contains(playlistId);

  bool isFavorite(MusicTrack track) {
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'netease') return false;
    final override = _favoriteOverrides[remote.id];
    if (override != null) return override;
    if (_favoritesState.status == NeteaseTrackListStatus.ready &&
        _favoritesState.tracks.any((item) => item.remote?.id == remote.id)) {
      return true;
    }
    if (_likedIdsLoaded) return _likedIds.contains(remote.id);
    return remote.collected;
  }

  void _onLoginChanged() {
    if (_disposed) return;
    final loggedIn = isLoggedIn;
    if (!loggedIn) {
      if (_wasLoggedIn) {
        _wasLoggedIn = false;
        _clearAll();
        notifyListeners();
      }
      return;
    }
    if (!_wasLoggedIn) {
      _wasLoggedIn = true;
      _clearAll();
      notifyListeners();
      unawaited(refresh());
    }
  }

  void _clearAll() {
    _generation += 1;
    _status = NeteaseLibraryStatus.idle;
    _error = null;
    _playlists = const [];
    _collectedPlaylists = const [];
    _favoritesState = const NeteasePlaylistTracksState();
    _playlistStates.clear();
    _favoriteOverrides.clear();
    _favoriteAdditions.clear();
    _favoritePending.clear();
    _favoriteStatusRequested.clear();
    _playlistPending.clear();
    _likedIds.clear();
    _likedIdsLoaded = false;
    _likedIdsLoading = null;
    _refreshing = null;
    _favoritesLoading = null;
    _playlistLoading.clear();
    _countSyncing.clear();
  }

  Future<void> ensureLoaded() async {
    if (!isLoggedIn) return;
    if (_status == NeteaseLibraryStatus.ready ||
        _status == NeteaseLibraryStatus.error) {
      return;
    }
    final pending = _refreshing;
    if (pending != null) {
      await pending;
      return;
    }
    if (_status == NeteaseLibraryStatus.loading) return;
    await refresh();
  }

  Future<void> refresh({bool includeFavorites = false}) async {
    if (!isLoggedIn) {
      _clearAll();
      notifyListeners();
      return;
    }
    final pending = _refreshing;
    if (pending != null) {
      await pending;
      if (includeFavorites && _status == NeteaseLibraryStatus.ready) {
        await loadFavorites(refresh: true);
      }
      return;
    }
    final generation = _generation;
    final future = _refreshInternal(generation, includeFavorites);
    _refreshing = future;
    try {
      await future;
    } finally {
      if (identical(_refreshing, future)) _refreshing = null;
    }
  }

  Future<void> _refreshInternal(int generation, bool includeFavorites) async {
    _status = NeteaseLibraryStatus.loading;
    _error = null;
    notifyListeners();
    final previousCounts = <String, int>{
      for (final playlist in [..._playlists, ..._collectedPlaylists])
        if (playlist.trackCount != null) playlist.id: playlist.trackCount!,
    };
    try {
      final all = await _withAccount((api) async {
        final items = <NeteaseAccountPlaylist>[];
        final seenIds = <String>{};
        var offset = 0;
        for (var page = 0; page < 20; page += 1) {
          final result = await api.fetchMyPlaylists(offset: offset);
          for (final playlist in result.items) {
            if (seenIds.add(playlist.id)) items.add(playlist);
          }
          if (!result.hasMore || result.nextOffset <= offset) break;
          offset = result.nextOffset;
        }
        return items;
      });
      if (_disposed || generation != _generation) return;
      final own = <NeteaseAccountPlaylist>[];
      final collected = <NeteaseAccountPlaylist>[];
      for (final playlist in all) {
        final restored =
            previousCounts[playlist.id] != null &&
                (playlist.trackCount == null ||
                    (playlist.trackCount == 0 &&
                        previousCounts[playlist.id]! > 0))
            ? playlist.copyWith(trackCount: previousCounts[playlist.id])
            : playlist;
        if (restored.isOwned) {
          own.add(restored);
        } else {
          collected.add(restored);
        }
      }
      final previousLiked = likedPlaylist?.id;
      _playlists = List.unmodifiable(own);
      _collectedPlaylists = List.unmodifiable(collected);
      _status = NeteaseLibraryStatus.ready;
      _error = null;
      final likedChanged = previousLiked != likedPlaylist?.id;
      if (likedChanged) {
        _favoritesState = const NeteasePlaylistTracksState();
      }
      notifyListeners();
      if (includeFavorites ||
          (_favoritesState.status != NeteaseTrackListStatus.idle &&
              _favoritesState.status != NeteaseTrackListStatus.loading)) {
        await loadFavorites(refresh: true);
      }
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _status = NeteaseLibraryStatus.error;
      _error = failure.message;
      notifyListeners();
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _status = NeteaseLibraryStatus.error;
      _error = '网易云音乐账号数据加载失败，请稍后重试';
      notifyListeners();
    }
  }

  void _updatePlaylist(
    String playlistId,
    NeteaseAccountPlaylist Function(NeteaseAccountPlaylist) update,
  ) {
    var changed = false;
    List<NeteaseAccountPlaylist> updateList(List<NeteaseAccountPlaylist> list) {
      final next = <NeteaseAccountPlaylist>[];
      for (final playlist in list) {
        if (playlist.id != playlistId) {
          next.add(playlist);
          continue;
        }
        final updated = update(playlist);
        if (!identical(updated, playlist)) changed = true;
        next.add(updated);
      }
      return next;
    }

    final nextOwn = updateList(_playlists);
    final nextCollected = updateList(_collectedPlaylists);
    if (!changed) return;
    _playlists = List.unmodifiable(nextOwn);
    _collectedPlaylists = List.unmodifiable(nextCollected);
  }

  void _applyPlaylistTrackCount(String playlistId, int count) {
    if (count < 0) return;
    _updatePlaylist(playlistId, (playlist) {
      if (playlist.trackCount == count) return playlist;
      return playlist.copyWith(trackCount: count);
    });
  }

  void _applyPlaylistMetadata(
    String playlistId,
    NeteaseAccountPlaylist? metadata, {
    int? authoritativeCount,
  }) {
    _updatePlaylist(playlistId, (playlist) {
      final title = metadata != null && metadata.title.isNotEmpty
          ? metadata.title
          : playlist.title;
      final coverUrl = metadata?.coverUrl ?? playlist.coverUrl;
      final description = metadata != null && metadata.description.isNotEmpty
          ? metadata.description
          : playlist.description;
      final trackCount =
          authoritativeCount ??
          (metadata?.trackCount != null && metadata!.trackCount! > 0
              ? metadata.trackCount
              : playlist.trackCount);
      if (title == playlist.title &&
          coverUrl == playlist.coverUrl &&
          description == playlist.description &&
          trackCount == playlist.trackCount) {
        return playlist;
      }
      return playlist.copyWith(
        title: title,
        coverUrl: coverUrl,
        description: description,
        trackCount: trackCount,
      );
    });
  }

  Future<void> _syncPlaylistCount(String playlistId) {
    final pending = _countSyncing[playlistId];
    if (pending != null) return pending;
    final future = _syncPlaylistCountInternal(playlistId);
    _countSyncing[playlistId] = future;
    future.whenComplete(() {
      if (identical(_countSyncing[playlistId], future)) {
        _countSyncing.remove(playlistId);
      }
    });
    return future;
  }

  Future<void> _syncPlaylistCountInternal(String playlistId) async {
    final playlist = playlistById(playlistId);
    if (playlist == null || !isLoggedIn) return;
    final generation = _generation;
    try {
      final count = await _withAccount((api) async {
        final page = await api.fetchPlaylistTracks(playlist, limit: 1);
        return page.playlist?.trackCount;
      });
      if (_disposed || generation != _generation || count == null) return;
      _applyPlaylistTrackCount(playlistId, count);
      notifyListeners();
    } catch (_) {
      // 计数补齐失败时保持原值，不影响已经成功的写操作。
    }
  }

  Future<void> _ensureLikedIds() async {
    if (!isLoggedIn || _likedIdsLoaded) return;
    final pending = _likedIdsLoading;
    if (pending != null) {
      await pending;
      return;
    }
    final generation = _generation;
    final future = () async {
      try {
        final ids = await _withAccount((api) => api.fetchLikedIds());
        if (_disposed || generation != _generation) return;
        _likedIds
          ..clear()
          ..addAll(ids);
        _likedIdsLoaded = true;
        notifyListeners();
      } catch (_) {
        // 红心 id 列表读取失败不阻塞歌单与收藏展示。
      }
    }();
    _likedIdsLoading = future;
    try {
      await future;
    } finally {
      if (identical(_likedIdsLoading, future)) _likedIdsLoading = null;
    }
  }

  Future<void> ensureFavoritesLoaded() async {
    if (!isLoggedIn) return;
    await ensureLoaded();
    if (!isLoggedIn || _status != NeteaseLibraryStatus.ready) return;
    if (_favoritesState.status == NeteaseTrackListStatus.loading) {
      final pending = _favoritesLoading;
      if (pending != null) await pending;
      return;
    }
    if (_favoritesState.status == NeteaseTrackListStatus.idle) {
      await loadFavorites();
    }
  }

  Future<void> loadFavorites({bool refresh = false}) async {
    if (!isLoggedIn) return;
    final inFlight = _favoritesLoading;
    if (inFlight != null) {
      await inFlight;
      return;
    }
    if (!refresh &&
        (_favoritesState.status == NeteaseTrackListStatus.loading ||
            _favoritesState.status == NeteaseTrackListStatus.ready ||
            _favoritesState.status == NeteaseTrackListStatus.error)) {
      return;
    }
    await ensureLoaded();
    if (!isLoggedIn || _status != NeteaseLibraryStatus.ready) return;
    final liked = likedPlaylist;
    if (liked == null) {
      _favoritesState = const NeteasePlaylistTracksState(
        status: NeteaseTrackListStatus.ready,
      );
      notifyListeners();
      return;
    }
    final generation = _generation;
    _favoritesState = _favoritesState.copyWith(
      status: NeteaseTrackListStatus.loading,
      clearError: true,
    );
    notifyListeners();
    final future = _loadFavoritesInternal(liked, generation);
    _favoritesLoading = future;
    try {
      await future;
    } finally {
      if (identical(_favoritesLoading, future)) _favoritesLoading = null;
    }
  }

  Future<void> _loadFavoritesInternal(
    NeteaseAccountPlaylist liked,
    int generation,
  ) async {
    try {
      final page = await _withAccount((api) => api.fetchPlaylistTracks(liked));
      if (_disposed || generation != _generation) return;
      final tracks = <MusicTrack>[];
      final seen = <String>{};
      for (final addition in _favoriteAdditions.values) {
        final id = addition.remote?.id;
        if (id != null && _favoriteOverrides[id] != false && seen.add(id)) {
          tracks.add(addition);
        }
      }
      for (final track in page.tracks) {
        if (_favoriteOverrides[track.id] == false) continue;
        final mapped = _toTrack(track, collectedFallback: true);
        final id = mapped.remote?.id ?? mapped.progressKey;
        if (seen.add(id)) tracks.add(mapped);
      }
      _applyPlaylistMetadata(
        liked.id,
        page.playlist,
        authoritativeCount: page.hasMore ? null : tracks.length,
      );
      _favoritesState = NeteasePlaylistTracksState(
        status: NeteaseTrackListStatus.ready,
        tracks: List.unmodifiable(tracks),
        hasMore: page.hasMore,
        nextOffset: page.nextOffset,
      );
      notifyListeners();
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _favoritesState = _favoritesState.copyWith(
        status: NeteaseTrackListStatus.error,
        error: failure.message,
      );
      notifyListeners();
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _favoritesState = _favoritesState.copyWith(
        status: NeteaseTrackListStatus.error,
        error: '收藏歌曲加载失败，请稍后重试',
      );
      notifyListeners();
    }
  }

  Future<void> loadMoreFavorites() async {
    if (!isLoggedIn) return;
    final state = _favoritesState;
    if (state.status != NeteaseTrackListStatus.ready || !state.hasMore) return;
    final liked = likedPlaylist;
    if (liked == null) return;
    final generation = _generation;
    try {
      final page = await _withAccount(
        (api) => api.fetchPlaylistTracks(liked, offset: state.nextOffset),
      );
      if (_disposed || generation != _generation) return;
      final seen = state.tracks
          .map((track) => track.remote?.id ?? track.progressKey)
          .toSet();
      final next = List<MusicTrack>.of(state.tracks);
      for (final track in page.tracks) {
        final mapped = _toTrack(track, collectedFallback: true);
        final id = mapped.remote?.id ?? mapped.progressKey;
        if (seen.add(id)) next.add(mapped);
      }
      _applyPlaylistMetadata(
        liked.id,
        page.playlist,
        authoritativeCount: page.hasMore ? null : next.length,
      );
      _favoritesState = state.copyWith(
        tracks: List.unmodifiable(next),
        hasMore: page.hasMore,
        nextOffset: page.nextOffset,
        clearError: true,
      );
      notifyListeners();
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _favoritesState = state.copyWith(error: failure.message);
      notifyListeners();
    }
  }

  Future<void> ensurePlaylistTracks(NeteaseAccountPlaylist playlist) async {
    if (!isLoggedIn) return;
    if (playlist.isLiked) {
      await ensureFavoritesLoaded();
      return;
    }
    final pending = _playlistLoading[playlist.id];
    if (pending != null) {
      await pending;
      return;
    }
    final state = playlistTracksState(playlist.id);
    if (state.status == NeteaseTrackListStatus.ready ||
        state.status == NeteaseTrackListStatus.loading ||
        state.status == NeteaseTrackListStatus.error) {
      return;
    }
    await loadPlaylistTracks(playlist);
  }

  Future<void> loadPlaylistTracks(
    NeteaseAccountPlaylist playlist, {
    bool refresh = false,
  }) async {
    if (!isLoggedIn) return;
    if (playlist.isLiked) {
      await loadFavorites(refresh: refresh);
      return;
    }
    final inFlight = _playlistLoading[playlist.id];
    if (inFlight != null) {
      await inFlight;
      return;
    }
    final previous = playlistTracksState(playlist.id);
    if (!refresh &&
        (previous.status == NeteaseTrackListStatus.loading ||
            previous.status == NeteaseTrackListStatus.ready ||
            previous.status == NeteaseTrackListStatus.error)) {
      return;
    }
    final generation = _generation;
    _playlistStates[playlist.id] = previous.copyWith(
      status: NeteaseTrackListStatus.loading,
      clearError: true,
    );
    notifyListeners();
    final future = _loadPlaylistTracksInternal(playlist, previous, generation);
    _playlistLoading[playlist.id] = future;
    try {
      await future;
    } finally {
      if (identical(_playlistLoading[playlist.id], future)) {
        _playlistLoading.remove(playlist.id);
      }
    }
  }

  Future<void> _loadPlaylistTracksInternal(
    NeteaseAccountPlaylist playlist,
    NeteasePlaylistTracksState previous,
    int generation,
  ) async {
    try {
      final page = await _withAccount(
        (api) => api.fetchPlaylistTracks(playlist),
      );
      if (_disposed || generation != _generation) return;
      _applyPlaylistMetadata(
        playlist.id,
        page.playlist,
        authoritativeCount: page.hasMore ? null : page.tracks.length,
      );
      _playlistStates[playlist.id] = NeteasePlaylistTracksState(
        status: NeteaseTrackListStatus.ready,
        tracks: List.unmodifiable([
          for (final track in page.tracks) _toTrack(track),
        ]),
        hasMore: page.hasMore,
        nextOffset: page.nextOffset,
      );
      notifyListeners();
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _playlistStates[playlist.id] = previous.copyWith(
        status: NeteaseTrackListStatus.error,
        error: failure.message,
      );
      notifyListeners();
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _playlistStates[playlist.id] = previous.copyWith(
        status: NeteaseTrackListStatus.error,
        error: '歌单歌曲加载失败，请稍后重试',
      );
      notifyListeners();
    }
  }

  Future<void> loadMorePlaylistTracks(NeteaseAccountPlaylist playlist) async {
    if (!isLoggedIn) return;
    if (playlist.isLiked) {
      await loadMoreFavorites();
      return;
    }
    final state = playlistTracksState(playlist.id);
    if (state.status != NeteaseTrackListStatus.ready || !state.hasMore) return;
    final generation = _generation;
    try {
      final page = await _withAccount(
        (api) => api.fetchPlaylistTracks(playlist, offset: state.nextOffset),
      );
      if (_disposed || generation != _generation) return;
      final seen = state.tracks
          .map((track) => track.remote?.id ?? track.progressKey)
          .toSet();
      final next = List<MusicTrack>.of(state.tracks);
      for (final track in page.tracks) {
        final mapped = _toTrack(track);
        final id = mapped.remote?.id ?? mapped.progressKey;
        if (seen.add(id)) next.add(mapped);
      }
      _applyPlaylistMetadata(
        playlist.id,
        page.playlist,
        authoritativeCount: page.hasMore ? null : next.length,
      );
      _playlistStates[playlist.id] = state.copyWith(
        tracks: List.unmodifiable(next),
        hasMore: page.hasMore,
        nextOffset: page.nextOffset,
        clearError: true,
      );
      notifyListeners();
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _playlistStates[playlist.id] = state.copyWith(error: failure.message);
      notifyListeners();
    }
  }

  /// 进入播放页时补查当前网易云曲目的收藏状态，避免已收藏歌曲初始显示未收藏。
  Future<void> ensureFavoriteStatus(MusicTrack track) async {
    if (!isLoggedIn) return;
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'netease') return;
    final id = remote.id;
    if (_favoriteOverrides.containsKey(id)) return;
    if (_favoritesState.status == NeteaseTrackListStatus.ready &&
        _favoritesState.tracks.any((item) => item.remote?.id == id)) {
      return;
    }
    if (!_favoriteStatusRequested.add(id)) return;
    final generation = _generation;
    try {
      await _ensureLikedIds();
      if (_disposed || generation != _generation) return;
      if (_likedIdsLoaded && !_favoriteOverrides.containsKey(id)) {
        _favoriteOverrides[id] = _likedIds.contains(id);
        notifyListeners();
      }
    } finally {
      if (generation == _generation) _favoriteStatusRequested.remove(id);
    }
  }

  Future<bool> toggleFavorite(MusicTrack track) async {
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'netease') {
      throw const MusicFeedException('UNSUPPORTED', '暂不支持收藏该曲目');
    }
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_EXPIRED', '请先登录网易云音乐');
    }
    final id = remote.id;
    if (_favoritePending.contains(id)) return isFavorite(track);
    final generation = _generation;
    final previous = isFavorite(track);
    final next = !previous;
    final hadOverride = _favoriteOverrides.containsKey(id);
    final oldOverride = _favoriteOverrides[id];
    _favoriteOverrides[id] = next;
    _favoritePending.add(id);
    notifyListeners();
    try {
      await _withAccount(
        (api) => api.setLiked(id, next),
        retryOnAuthExpired: false,
      );
      if (_disposed) return next;
      if (next) {
        _likedIds.add(id);
      } else {
        _likedIds.remove(id);
      }
      final updated = track.copyWith(remote: remote.copyWith(collected: next));
      if (next) {
        _favoriteAdditions[id] = updated;
      } else {
        _favoriteAdditions.remove(id);
      }
      _updateCachedCollected(id, next);
      if (_favoritesState.status == NeteaseTrackListStatus.ready) {
        if (next) {
          if (!_favoritesState.tracks.any((item) => item.remote?.id == id)) {
            _favoritesState = _favoritesState.copyWith(
              tracks: List.unmodifiable([updated, ..._favoritesState.tracks]),
            );
          }
        } else {
          _favoritesState = _favoritesState.copyWith(
            tracks: List.unmodifiable(
              _favoritesState.tracks.where((item) => item.remote?.id != id),
            ),
          );
        }
      }
      final liked = likedPlaylist;
      if (liked != null) {
        final favoritesReady =
            _favoritesState.status == NeteaseTrackListStatus.ready;
        if (favoritesReady && !_favoritesState.hasMore) {
          _applyPlaylistTrackCount(liked.id, _favoritesState.tracks.length);
        } else if (liked.trackCount != null && liked.trackCount! > 0) {
          final count = liked.trackCount! + (next ? 1 : -1);
          _applyPlaylistTrackCount(liked.id, count < 0 ? 0 : count);
        } else {
          await _syncPlaylistCount(liked.id);
        }
      }
      return next;
    } catch (_) {
      if (generation == _generation) {
        if (hadOverride) {
          _favoriteOverrides[id] = oldOverride!;
        } else {
          _favoriteOverrides.remove(id);
        }
      }
      rethrow;
    } finally {
      _favoritePending.remove(id);
      if (!_disposed && generation == _generation) notifyListeners();
    }
  }

  Future<bool> addToPlaylist(
    NeteaseAccountPlaylist playlist,
    MusicTrack track,
  ) async {
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'netease') {
      throw const MusicFeedException('UNSUPPORTED', '暂不支持加入该歌单');
    }
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_EXPIRED', '请先登录网易云音乐');
    }
    if (playlist.isLiked) {
      if (isFavorite(track)) return false;
      await toggleFavorite(track);
      return true;
    }
    if (!playlist.isOwned) {
      throw const MusicFeedException('UNSUPPORTED', '收藏的歌单只能查看，不能添加歌曲');
    }
    if (!playlist.isEditable) {
      throw const MusicFeedException('UNSUPPORTED', '该歌单只能查看，不能添加歌曲');
    }
    final existingState = _playlistStates[playlist.id];
    if (existingState != null &&
        existingState.status == NeteaseTrackListStatus.ready &&
        existingState.tracks.any((item) => item.remote?.id == remote.id)) {
      return false;
    }
    if (_playlistPending.contains(playlist.id)) return false;
    _playlistPending.add(playlist.id);
    notifyListeners();
    try {
      final added = await _withAccount(
        (api) => api.addTrackToPlaylist(playlist.id, remote.id),
        retryOnAuthExpired: false,
      );
      if (_disposed) return added;
      if (!added) return false;
      final current = playlistById(playlist.id) ?? playlist;
      final state = _playlistStates[playlist.id];
      if (state != null && state.status == NeteaseTrackListStatus.ready) {
        final exists = state.tracks.any((item) => item.remote?.id == remote.id);
        final nextTracks = exists
            ? state.tracks
            : [
                ...state.tracks,
                track.copyWith(
                  remote: remote.copyWith(collected: isFavorite(track)),
                ),
              ];
        if (!exists) {
          _playlistStates[playlist.id] = state.copyWith(
            tracks: List.unmodifiable(nextTracks),
          );
        }
        if (!state.hasMore) {
          _applyPlaylistTrackCount(playlist.id, nextTracks.length);
        } else if (current.trackCount != null && current.trackCount! > 0) {
          _applyPlaylistTrackCount(
            playlist.id,
            current.trackCount! + (exists ? 0 : 1),
          );
        } else if (!exists) {
          await _syncPlaylistCount(playlist.id);
        }
      } else if (current.trackCount != null && current.trackCount! > 0) {
        _applyPlaylistTrackCount(playlist.id, current.trackCount! + 1);
      } else {
        await _syncPlaylistCount(playlist.id);
      }
      return true;
    } finally {
      _playlistPending.remove(playlist.id);
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> removeFromPlaylist(
    NeteaseAccountPlaylist playlist,
    MusicTrack track,
  ) async {
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'netease') {
      throw const MusicFeedException('UNSUPPORTED', '暂不支持该歌单操作');
    }
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_EXPIRED', '请先登录网易云音乐');
    }
    if (playlist.isLiked) {
      if (isFavorite(track)) await toggleFavorite(track);
      return;
    }
    if (!playlist.isEditable) {
      throw const MusicFeedException('UNSUPPORTED', '只能管理自建歌单');
    }
    if (_playlistPending.contains(playlist.id)) return;
    _playlistPending.add(playlist.id);
    notifyListeners();
    try {
      await _withAccount(
        (api) => api.removeTrackFromPlaylist(playlist.id, remote.id),
        retryOnAuthExpired: false,
      );
      if (_disposed) return;
      final current = playlistById(playlist.id) ?? playlist;
      final state = _playlistStates[playlist.id];
      if (state != null && state.status == NeteaseTrackListStatus.ready) {
        final existed = state.tracks.any(
          (item) => item.remote?.id == remote.id,
        );
        final nextTracks = existed
            ? state.tracks
                  .where((item) => item.remote?.id != remote.id)
                  .toList(growable: false)
            : state.tracks;
        if (existed) {
          _playlistStates[playlist.id] = state.copyWith(
            tracks: List.unmodifiable(nextTracks),
          );
        }
        if (!existed) {
          await _syncPlaylistCount(playlist.id);
        } else if (!state.hasMore) {
          _applyPlaylistTrackCount(playlist.id, nextTracks.length);
        } else if (current.trackCount != null && current.trackCount! > 0) {
          final count = current.trackCount! - 1;
          _applyPlaylistTrackCount(playlist.id, count < 0 ? 0 : count);
        } else {
          await _syncPlaylistCount(playlist.id);
        }
      } else if (current.trackCount != null && current.trackCount! > 0) {
        final count = current.trackCount! - 1;
        _applyPlaylistTrackCount(playlist.id, count < 0 ? 0 : count);
      } else {
        await _syncPlaylistCount(playlist.id);
      }
    } finally {
      _playlistPending.remove(playlist.id);
      if (!_disposed) notifyListeners();
    }
  }

  Future<NeteaseAccountPlaylist> createPlaylist(String name) async {
    final title = name.trim();
    if (title.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '请输入歌单名称');
    }
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_EXPIRED', '请先登录网易云音乐');
    }
    final id = await _withAccount(
      (api) => api.createPlaylist(title),
      retryOnAuthExpired: false,
    );
    if (_disposed) {
      return NeteaseAccountPlaylist(
        id: id,
        title: title,
        isOwned: true,
        trackCount: 0,
      );
    }
    final playlist = NeteaseAccountPlaylist(
      id: id,
      title: title,
      isOwned: true,
      trackCount: 0,
    );
    _playlists = List.unmodifiable([..._playlists, playlist]);
    notifyListeners();
    return playlist;
  }

  void _updateCachedCollected(String trackId, bool collected) {
    for (final entry in _playlistStates.entries.toList()) {
      final state = entry.value;
      if (state.status != NeteaseTrackListStatus.ready) continue;
      var changed = false;
      final tracks = <MusicTrack>[];
      for (final track in state.tracks) {
        final remote = track.remote;
        if (remote != null &&
            remote.id == trackId &&
            remote.collected != collected) {
          changed = true;
          tracks.add(
            track.copyWith(remote: remote.copyWith(collected: collected)),
          );
        } else {
          tracks.add(track);
        }
      }
      if (changed) {
        _playlistStates[entry.key] = state.copyWith(
          tracks: List.unmodifiable(tracks),
        );
      }
    }
  }

  MusicTrack _toTrack(NeteaseTrack track, {bool collectedFallback = false}) =>
      MusicTrack(
        title: track.title,
        artist: track.artist,
        album: track.album,
        source: '网易云音乐',
        duration: track.duration,
        cover: track.coverUrl,
        coverHeaders: const {'User-Agent': neteaseUserAgent},
        remote: RemoteMusicInfo(
          id: track.id,
          sourceId: 'netease',
          streamUrl: '',
          album: track.album,
          collected: collectedFallback || _likedIds.contains(track.id),
        ),
      );

  Future<T> _withAccount<T>(
    Future<T> Function(NeteaseAccountApi api) action, {
    bool retryOnAuthExpired = true,
  }) async {
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_EXPIRED', '请先登录网易云音乐');
    }
    var credential = NeteaseCredential.tryParse(
      platformLogin.credentialFor(neteaseAccountProviderId),
    );
    if (credential == null || !credential.isValid) {
      throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    if (!credential.hasUid) {
      credential = await _refreshCredential();
    }
    final api = NeteaseAccountApi(
      transport: _transport,
      credential: credential,
    );
    try {
      return await action(api);
    } on MusicFeedException catch (failure) {
      if (failure.code != 'AUTH_EXPIRED' || !retryOnAuthExpired) rethrow;
      final next = await _refreshCredential();
      return action(NeteaseAccountApi(transport: _transport, credential: next));
    }
  }

  Future<NeteaseCredential> _refreshCredential() async {
    PlatformLoginAccount refreshed;
    try {
      refreshed = await platformLogin.refreshProfile(
        neteaseAccountProviderId,
        forceRefresh: true,
      );
    } on PlatformLoginException catch (error) {
      if (error.code == 'NETWORK' || error.code == 'TIMEOUT') {
        throw MusicFeedException('NETWORK', error.message);
      }
      if (error.code == 'UPSTREAM') {
        throw const MusicFeedException('UPSTREAM', '网易云音乐暂时不可用，请稍后重试');
      }
      throw MusicFeedException(
        'AUTH_EXPIRED',
        error.code == 'AUTH_EXPIRED' || error.code == 'INVALID_CREDENTIAL'
            ? '登录状态已失效，请重新扫码'
            : error.message,
      );
    } catch (_) {
      throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    final next = NeteaseCredential.tryParse(refreshed.credential);
    if (next == null || !next.isValid) {
      throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    return next;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    platformLogin.removeListener(_onLoginChanged);
    if (_ownsTransport) unawaited(_transport.close());
    super.dispose();
  }
}

/// 把网易云音乐账号库控制器提供给全屏播放页、音乐首页与更多面板。
class NeteaseAccountLibraryScope
    extends InheritedNotifier<NeteaseAccountLibraryController> {
  const NeteaseAccountLibraryScope({
    super.key,
    required NeteaseAccountLibraryController controller,
    required super.child,
  }) : super(notifier: controller);

  static NeteaseAccountLibraryController? maybeOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<NeteaseAccountLibraryScope>()
          ?.notifier;

  static NeteaseAccountLibraryController? read(BuildContext context) => context
      .getInheritedWidgetOfExactType<NeteaseAccountLibraryScope>()
      ?.notifier;
}
