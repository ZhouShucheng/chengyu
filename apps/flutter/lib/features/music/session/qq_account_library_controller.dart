import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../capabilities/music_feed/music_feed_http.dart';
import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../capabilities/music_feed/sources/qq/qq_account.dart';
import '../../../capabilities/music_feed/sources/qq/qq_credential.dart';
import '../../../capabilities/music_feed/sources/qq/qq_models.dart';
import '../../../capabilities/platform_login/platform_login_types.dart';
import '../../platform_login/platform_login_controller.dart';
import 'music_track.dart';

const String qqAccountProviderId = 'qq';

enum QqLibraryStatus { idle, loading, ready, error }

enum QqTrackListStatus { idle, loading, ready, error }

/// 某个 QQ 歌单的曲目列表状态（会话内缓存，不落盘）。
class QqPlaylistTracksState {
  const QqPlaylistTracksState({
    this.status = QqTrackListStatus.idle,
    this.tracks = const [],
    this.hasMore = false,
    this.nextCursor = '',
    this.error,
  });

  final QqTrackListStatus status;
  final List<MusicTrack> tracks;
  final bool hasMore;
  final String nextCursor;
  final String? error;

  QqPlaylistTracksState copyWith({
    QqTrackListStatus? status,
    List<MusicTrack>? tracks,
    bool? hasMore,
    String? nextCursor,
    String? error,
    bool clearError = false,
  }) => QqPlaylistTracksState(
    status: status ?? this.status,
    tracks: List.unmodifiable(tracks ?? this.tracks),
    hasMore: hasMore ?? this.hasMore,
    nextCursor: nextCursor ?? this.nextCursor,
    error: clearError ? null : error ?? this.error,
  );
}

/// QQ 音乐账号库：读取官方收藏（我喜欢的音乐）与歌单，并把播放器里的
/// 收藏 / 加入歌单操作同步到 QQ 音乐账号。
///
/// 数据只在会话内存缓存，不写入本地口味数据；所有写操作直接请求官方接口，
/// 失败时回滚本地视图并抛出 [MusicFeedException] 供界面提示。
class QqAccountLibraryController extends ChangeNotifier {
  QqAccountLibraryController({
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

  QqLibraryStatus _status = QqLibraryStatus.idle;
  String? _error;
  List<QqAccountPlaylist> _playlists = const [];
  List<QqAccountPlaylist> _collectedPlaylists = const [];
  QqPlaylistTracksState _favoritesState = const QqPlaylistTracksState();
  final Map<String, QqPlaylistTracksState> _playlistStates = {};
  final Set<String> _countVerifiedIds = {};
  final Map<String, bool> _favoriteOverrides = {};
  final Map<String, MusicTrack> _favoriteAdditions = {};
  final Set<String> _favoritePending = {};
  final Set<String> _favoriteStatusRequested = {};
  final Set<String> _playlistPending = {};
  Future<void>? _refreshing;
  Future<void>? _favoritesLoading;
  final Map<String, Future<void>> _playlistLoading = {};
  final Map<String, Future<void>> _countSyncing = {};

  bool get isLoggedIn => platformLogin.isLoggedIn(qqAccountProviderId);

  bool get vaultSupported => platformLogin.vaultSupported;

  QqLibraryStatus get status => _status;

  String? get error => _error;

  List<QqAccountPlaylist> get playlists => List.unmodifiable(_playlists);

  List<QqAccountPlaylist> get collectedPlaylists =>
      List.unmodifiable(_collectedPlaylists);

  QqAccountPlaylist? get likedPlaylist {
    for (final playlist in _playlists) {
      if (playlist.isLiked) return playlist;
    }
    return null;
  }

  /// 用户自建歌单，可加入 / 移除歌曲。
  List<QqAccountPlaylist> get editablePlaylists => [
    for (final playlist in _playlists)
      if (playlist.isEditable) playlist,
  ];

  QqAccountPlaylist? playlistById(String id) {
    for (final playlist in _playlists) {
      if (playlist.id == id) return playlist;
    }
    for (final playlist in _collectedPlaylists) {
      if (playlist.id == id) return playlist;
    }
    return null;
  }

  QqPlaylistTracksState get favoritesState => _favoritesState;

  List<MusicTrack> get favorites => _favoritesState.tracks;

  QqPlaylistTracksState playlistTracksState(String playlistId) =>
      _playlistStates[playlistId] ?? const QqPlaylistTracksState();

  bool isFavoritePending(String trackId) => _favoritePending.contains(trackId);

  bool isPlaylistPending(String playlistId) =>
      _playlistPending.contains(playlistId);

  bool isFavorite(MusicTrack track) {
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'qq') return false;
    final override = _favoriteOverrides[remote.id];
    if (override != null) return override;
    if (_favoritesState.status == QqTrackListStatus.ready &&
        _favoritesState.tracks.any((item) => item.remote?.id == remote.id)) {
      return true;
    }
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
    _status = QqLibraryStatus.idle;
    _error = null;
    _playlists = const [];
    _collectedPlaylists = const [];
    _favoritesState = const QqPlaylistTracksState();
    _playlistStates.clear();
    _countVerifiedIds.clear();
    _favoriteOverrides.clear();
    _favoriteAdditions.clear();
    _favoritePending.clear();
    _favoriteStatusRequested.clear();
    _playlistPending.clear();
    _refreshing = null;
    _favoritesLoading = null;
    _playlistLoading.clear();
    _countSyncing.clear();
  }

  Future<void> ensureLoaded() async {
    if (!isLoggedIn) return;
    if (_status == QqLibraryStatus.ready || _status == QqLibraryStatus.error) {
      return;
    }
    final pending = _refreshing;
    if (pending != null) {
      await pending;
      return;
    }
    if (_status == QqLibraryStatus.loading) return;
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
      if (includeFavorites && _status == QqLibraryStatus.ready) {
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
    _status = QqLibraryStatus.loading;
    _error = null;
    notifyListeners();
    final previousCounts = <String, int>{
      for (final playlist in [..._playlists, ..._collectedPlaylists])
        if (playlist.trackCount != null) playlist.id: playlist.trackCount!,
    };
    try {
      final result = await _withAccount((api) async {
        var own = _restoreKnownCounts(
          await _fetchAllMyPlaylists(api),
          previousCounts,
        );
        var collected = const <QqAccountPlaylist>[];
        try {
          collected = _restoreKnownCounts(
            await _fetchAllCollectedPlaylists(api),
            previousCounts,
          );
        } catch (_) {
          // 收藏歌单读取失败不影响自建歌单与喜欢歌曲
        }
        own = await _hydrateUnknownTrackCounts(api, own);
        collected = await _hydrateUnknownTrackCounts(api, collected);
        return (own: own, collected: collected);
      });
      if (_disposed || generation != _generation) return;
      final previousLiked = likedPlaylist?.id;
      _playlists = List.unmodifiable(result.own);
      _collectedPlaylists = List.unmodifiable(result.collected);
      _status = QqLibraryStatus.ready;
      _error = null;
      final likedChanged = previousLiked != likedPlaylist?.id;
      if (likedChanged) {
        _favoritesState = const QqPlaylistTracksState();
      }
      notifyListeners();
      if (includeFavorites ||
          (_favoritesState.status != QqTrackListStatus.idle &&
              _favoritesState.status != QqTrackListStatus.loading)) {
        await loadFavorites(refresh: true);
      }
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _status = QqLibraryStatus.error;
      _error = failure.message;
      notifyListeners();
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _status = QqLibraryStatus.error;
      _error = 'QQ 音乐账号数据加载失败，请稍后重试';
      notifyListeners();
    }
  }

  Future<List<QqAccountPlaylist>> _fetchAllMyPlaylists(QqAccountApi api) async {
    final items = <QqAccountPlaylist>[];
    final seenIds = <String>{};
    final seenCursors = <String>{};
    var cursor = '';
    for (var page = 0; page < 20; page += 1) {
      final result = await api.fetchMyPlaylists(cursor: cursor);
      for (final playlist in result.items) {
        if (seenIds.add(playlist.id)) items.add(playlist);
      }
      if (!result.hasMore ||
          result.nextCursor.isEmpty ||
          !seenCursors.add(result.nextCursor)) {
        break;
      }
      cursor = result.nextCursor;
    }
    return items;
  }

  Future<List<QqAccountPlaylist>> _fetchAllCollectedPlaylists(
    QqAccountApi api,
  ) async {
    final items = <QqAccountPlaylist>[];
    final seenIds = <String>{};
    final seenCursors = <String>{};
    var cursor = '';
    for (var page = 0; page < 20; page += 1) {
      final result = await api.fetchCollectedPlaylists(cursor: cursor);
      for (final playlist in result.items) {
        if (seenIds.add(playlist.id)) items.add(playlist);
      }
      if (!result.hasMore ||
          result.nextCursor.isEmpty ||
          !seenCursors.add(result.nextCursor)) {
        break;
      }
      cursor = result.nextCursor;
    }
    return items;
  }

  List<QqAccountPlaylist> _restoreKnownCounts(
    List<QqAccountPlaylist> playlists,
    Map<String, int> previousCounts,
  ) => [
    for (final playlist in playlists)
      if (previousCounts[playlist.id] != null &&
          (playlist.trackCount == null ||
              (playlist.trackCount == 0 && previousCounts[playlist.id]! > 0)))
        playlist.copyWith(trackCount: previousCounts[playlist.id])
      else
        playlist,
  ];

  Future<List<QqAccountPlaylist>> _hydrateUnknownTrackCounts(
    QqAccountApi api,
    List<QqAccountPlaylist> playlists,
  ) async {
    final result = List<QqAccountPlaylist>.of(playlists);
    for (var index = 0; index < result.length; index += 1) {
      final playlist = result[index];
      final needsCount =
          playlist.trackCount == null ||
          (playlist.trackCount == 0 &&
              !_countVerifiedIds.contains(playlist.id));
      if (!needsCount) continue;
      final count = await _fetchAuthoritativeTrackCount(api, playlist);
      if (count != null) {
        _countVerifiedIds.add(playlist.id);
        result[index] = playlist.copyWith(trackCount: count);
      }
    }
    return result;
  }

  Future<int?> _fetchAuthoritativeTrackCount(
    QqAccountApi api,
    QqAccountPlaylist playlist,
  ) async {
    try {
      final first = await api.fetchPlaylistTracks(playlist);
      final metadataCount = first.playlist?.trackCount;
      if (metadataCount != null &&
          (metadataCount > 0 || first.tracks.isEmpty)) {
        return metadataCount;
      }
      final seen = first.tracks.map((track) => track.id).toSet();
      var count = seen.length;
      var hasMore = first.hasMore;
      var cursor = first.nextCursor;
      final seenCursors = <String>{};
      for (var page = 0; page < 19 && hasMore; page += 1) {
        if (cursor.isEmpty || !seenCursors.add(cursor)) break;
        final next = await api.fetchPlaylistTracks(playlist, cursor: cursor);
        final nextMetadataCount = next.playlist?.trackCount;
        if (nextMetadataCount != null &&
            (nextMetadataCount > 0 || next.tracks.isEmpty)) {
          return nextMetadataCount;
        }
        for (final track in next.tracks) {
          if (seen.add(track.id)) count += 1;
        }
        hasMore = next.hasMore;
        cursor = next.nextCursor;
      }
      return hasMore ? null : count;
    } catch (_) {
      return null;
    }
  }

  void _updatePlaylist(
    String playlistId,
    QqAccountPlaylist Function(QqAccountPlaylist) update,
  ) {
    var changed = false;
    List<QqAccountPlaylist> updateList(List<QqAccountPlaylist> list) {
      final next = <QqAccountPlaylist>[];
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
    QqAccountPlaylist? metadata, {
    int? authoritativeCount,
  }) {
    final metadataCount = metadata?.trackCount;
    if (authoritativeCount != null ||
        (metadataCount != null && metadataCount > 0)) {
      _countVerifiedIds.add(playlistId);
    }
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
          (metadataCount != null && metadataCount > 0
              ? metadataCount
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
      final count = await _withAccount(
        (api) => _fetchAuthoritativeTrackCount(api, playlist),
      );
      if (_disposed || generation != _generation || count == null) return;
      _countVerifiedIds.add(playlistId);
      _applyPlaylistTrackCount(playlistId, count);
      notifyListeners();
    } catch (_) {
      // 计数补齐失败时保持未知，不影响已经成功的写操作。
    }
  }

  Future<void> ensureFavoritesLoaded() async {
    if (!isLoggedIn) return;
    await ensureLoaded();
    if (!isLoggedIn || _status != QqLibraryStatus.ready) return;
    if (_favoritesState.status == QqTrackListStatus.loading) {
      final pending = _favoritesLoading;
      if (pending != null) await pending;
      return;
    }
    if (_favoritesState.status == QqTrackListStatus.idle) {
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
        (_favoritesState.status == QqTrackListStatus.loading ||
            _favoritesState.status == QqTrackListStatus.ready ||
            _favoritesState.status == QqTrackListStatus.error)) {
      return;
    }
    await ensureLoaded();
    if (!isLoggedIn || _status != QqLibraryStatus.ready) return;
    final liked = likedPlaylist;
    if (liked == null) {
      _favoritesState = const QqPlaylistTracksState(
        status: QqTrackListStatus.ready,
        tracks: [],
      );
      notifyListeners();
      return;
    }
    final generation = _generation;
    _favoritesState = _favoritesState.copyWith(
      status: QqTrackListStatus.loading,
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
    QqAccountPlaylist liked,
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
      _favoritesState = QqPlaylistTracksState(
        status: QqTrackListStatus.ready,
        tracks: List.unmodifiable(tracks),
        hasMore: page.hasMore,
        nextCursor: page.nextCursor,
      );
      notifyListeners();
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _favoritesState = _favoritesState.copyWith(
        status: QqTrackListStatus.error,
        error: failure.message,
      );
      notifyListeners();
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _favoritesState = _favoritesState.copyWith(
        status: QqTrackListStatus.error,
        error: '收藏歌曲加载失败，请稍后重试',
      );
      notifyListeners();
    }
  }

  Future<void> loadMoreFavorites() async {
    if (!isLoggedIn) return;
    final state = _favoritesState;
    if (state.status != QqTrackListStatus.ready ||
        !state.hasMore ||
        state.nextCursor.isEmpty) {
      return;
    }
    final liked = likedPlaylist;
    if (liked == null) return;
    final generation = _generation;
    try {
      final page = await _withAccount(
        (api) => api.fetchPlaylistTracks(liked, cursor: state.nextCursor),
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
        nextCursor: page.nextCursor,
        clearError: true,
      );
      notifyListeners();
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _favoritesState = state.copyWith(error: failure.message);
      notifyListeners();
    }
  }

  Future<void> ensurePlaylistTracks(QqAccountPlaylist playlist) async {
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
    if (state.status == QqTrackListStatus.ready ||
        state.status == QqTrackListStatus.loading ||
        state.status == QqTrackListStatus.error) {
      return;
    }
    await loadPlaylistTracks(playlist);
  }

  Future<void> loadPlaylistTracks(
    QqAccountPlaylist playlist, {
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
        (previous.status == QqTrackListStatus.loading ||
            previous.status == QqTrackListStatus.ready ||
            previous.status == QqTrackListStatus.error)) {
      return;
    }
    final generation = _generation;
    _playlistStates[playlist.id] = previous.copyWith(
      status: QqTrackListStatus.loading,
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
    QqAccountPlaylist playlist,
    QqPlaylistTracksState previous,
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
      _playlistStates[playlist.id] = QqPlaylistTracksState(
        status: QqTrackListStatus.ready,
        tracks: List.unmodifiable([
          for (final track in page.tracks) _toTrack(track),
        ]),
        hasMore: page.hasMore,
        nextCursor: page.nextCursor,
      );
      notifyListeners();
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _playlistStates[playlist.id] = previous.copyWith(
        status: QqTrackListStatus.error,
        error: failure.message,
      );
      notifyListeners();
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _playlistStates[playlist.id] = previous.copyWith(
        status: QqTrackListStatus.error,
        error: '歌单歌曲加载失败，请稍后重试',
      );
      notifyListeners();
    }
  }

  Future<void> loadMorePlaylistTracks(QqAccountPlaylist playlist) async {
    if (!isLoggedIn) return;
    if (playlist.isLiked) {
      await loadMoreFavorites();
      return;
    }
    final state = playlistTracksState(playlist.id);
    if (state.status != QqTrackListStatus.ready ||
        !state.hasMore ||
        state.nextCursor.isEmpty) {
      return;
    }
    final generation = _generation;
    try {
      final page = await _withAccount(
        (api) => api.fetchPlaylistTracks(playlist, cursor: state.nextCursor),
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
        nextCursor: page.nextCursor,
        clearError: true,
      );
      notifyListeners();
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _playlistStates[playlist.id] = state.copyWith(error: failure.message);
      notifyListeners();
    }
  }

  /// 进入播放页时补查当前 QQ 曲目的收藏状态，避免已收藏歌曲初始显示未收藏。
  Future<void> ensureFavoriteStatus(MusicTrack track) async {
    if (!isLoggedIn) return;
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'qq') return;
    final id = remote.id;
    if (_favoriteOverrides.containsKey(id)) return;
    if (_favoritesState.status == QqTrackListStatus.ready &&
        _favoritesState.tracks.any((item) => item.remote?.id == id)) {
      return;
    }
    if (!_favoriteStatusRequested.add(id)) return;
    final generation = _generation;
    try {
      final status = await _withAccount((api) => api.fetchFavoriteStatus([id]));
      if (_disposed || generation != _generation) return;
      if (!_favoriteOverrides.containsKey(id)) {
        _favoriteOverrides[id] = status[id] ?? false;
        notifyListeners();
      }
    } catch (_) {
      // 查询失败不阻塞播放，保持推荐流自带的收藏标记
    } finally {
      if (generation == _generation) _favoriteStatusRequested.remove(id);
    }
  }

  Future<bool> toggleFavorite(MusicTrack track) async {
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'qq') {
      throw const MusicFeedException('UNSUPPORTED', '暂不支持收藏该曲目');
    }
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_EXPIRED', '请先登录 QQ 音乐');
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
        (api) => next ? api.collectTrack(id) : api.uncollectTrack(id),
        retryOnAuthExpired: false,
      );
      if (_disposed) return next;
      final updated = track.copyWith(remote: remote.copyWith(collected: next));
      if (next) {
        _favoriteAdditions[id] = updated;
      } else {
        _favoriteAdditions.remove(id);
      }
      _updateCachedCollected(id, next);
      if (_favoritesState.status == QqTrackListStatus.ready) {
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
            _favoritesState.status == QqTrackListStatus.ready;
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
    QqAccountPlaylist playlist,
    MusicTrack track,
  ) async {
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'qq') {
      throw const MusicFeedException('UNSUPPORTED', '暂不支持加入该歌单');
    }
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_EXPIRED', '请先登录 QQ 音乐');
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
        existingState.status == QqTrackListStatus.ready &&
        existingState.tracks.any((item) => item.remote?.id == remote.id)) {
      return false;
    }
    if (_playlistPending.contains(playlist.id)) return false;
    _playlistPending.add(playlist.id);
    notifyListeners();
    try {
      await _withAccount(
        (api) => api.addTrackToPlaylist(playlist, remote.id),
        retryOnAuthExpired: false,
      );
      if (_disposed) return true;
      final current = playlistById(playlist.id) ?? playlist;
      final state = _playlistStates[playlist.id];
      if (state != null && state.status == QqTrackListStatus.ready) {
        final exists = state.tracks.any((item) => item.remote?.id == remote.id);
        final added = track.copyWith(
          remote: remote.copyWith(collected: isFavorite(track)),
        );
        final nextTracks = exists ? state.tracks : [...state.tracks, added];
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
    QqAccountPlaylist playlist,
    MusicTrack track,
  ) async {
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'qq') {
      throw const MusicFeedException('UNSUPPORTED', '暂不支持该歌单操作');
    }
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_EXPIRED', '请先登录 QQ 音乐');
    }
    if (!playlist.isEditable) {
      throw const MusicFeedException('UNSUPPORTED', '只能管理自建歌单');
    }
    if (_playlistPending.contains(playlist.id)) return;
    _playlistPending.add(playlist.id);
    notifyListeners();
    try {
      await _withAccount(
        (api) => api.removeTrackFromPlaylist(playlist, remote.id),
        retryOnAuthExpired: false,
      );
      if (_disposed) return;
      final current = playlistById(playlist.id) ?? playlist;
      final state = _playlistStates[playlist.id];
      if (state != null && state.status == QqTrackListStatus.ready) {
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

  void _updateCachedCollected(String trackId, bool collected) {
    for (final entry in _playlistStates.entries.toList()) {
      final state = entry.value;
      if (state.status != QqTrackListStatus.ready) continue;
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

  MusicTrack _toTrack(QqTrack track, {bool collectedFallback = false}) =>
      MusicTrack(
        title: track.title,
        artist: track.artist,
        album: track.album,
        source: 'QQ 音乐',
        duration: track.durationSeconds > 0
            ? Duration(seconds: track.durationSeconds)
            : null,
        cover: track.coverUrl,
        remote: RemoteMusicInfo(
          id: track.id,
          sourceId: 'qq',
          streamUrl: '',
          album: track.album,
          collected: track.collected || collectedFallback,
        ),
      );

  Future<T> _withAccount<T>(
    Future<T> Function(QqAccountApi api) action, {
    bool retryOnAuthExpired = true,
  }) async {
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_EXPIRED', '请先登录 QQ 音乐');
    }
    final credential = QqCredential.tryParse(
      platformLogin.credentialFor(qqAccountProviderId),
    );
    if (credential == null || !credential.isValid) {
      throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    final api = QqAccountApi(transport: _transport, credential: credential);
    try {
      return await action(api);
    } on MusicFeedException catch (failure) {
      if (failure.code != 'AUTH_EXPIRED' || !retryOnAuthExpired) rethrow;
      PlatformLoginAccount refreshed;
      try {
        refreshed = await platformLogin.refreshProfile(
          qqAccountProviderId,
          forceRefresh: true,
        );
      } on PlatformLoginException catch (error) {
        if (error.code == 'NETWORK') {
          throw MusicFeedException('NETWORK', error.message);
        }
        if (error.code == 'UPSTREAM') {
          throw const MusicFeedException('UPSTREAM', 'QQ 音乐暂时不可用，请稍后重试');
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
      final next = QqCredential.tryParse(refreshed.credential);
      if (next == null || !next.isValid) {
        throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
      }
      return action(QqAccountApi(transport: _transport, credential: next));
    }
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

/// 把 QQ 音乐账号库控制器提供给全屏播放页、音乐首页与更多面板。
class QqAccountLibraryScope
    extends InheritedNotifier<QqAccountLibraryController> {
  const QqAccountLibraryScope({
    super.key,
    required QqAccountLibraryController controller,
    required super.child,
  }) : super(notifier: controller);

  static QqAccountLibraryController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<QqAccountLibraryScope>()
      ?.notifier;

  static QqAccountLibraryController? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<QqAccountLibraryScope>()?.notifier;
}
