import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../capabilities/music_feed/music_feed_http.dart';
import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../capabilities/music_feed/sources/youtube/youtube_account.dart';
import '../../../capabilities/music_feed/sources/youtube/youtube_credential.dart';
import '../../../capabilities/music_feed/sources/youtube/youtube_endpoints.dart';
import '../../../capabilities/music_feed/sources/youtube/youtube_models.dart';
import '../../../capabilities/platform_login/platform_login_types.dart';
import '../../platform_login/platform_login_controller.dart';
import 'music_track.dart';

const String youtubeAccountProviderId = 'youtube';
const String youtubeLikedPlaylistId = 'LL';
const int _playlistPageSize = 20;

enum YoutubeLibraryStatus { idle, loading, ready, error }

enum YoutubeTrackListStatus { idle, loading, ready, error }

/// 某个 YouTube 歌单（或喜欢视频）的曲目列表状态（会话内缓存，不落盘）。
class YoutubePlaylistTracksState {
  const YoutubePlaylistTracksState({
    this.status = YoutubeTrackListStatus.idle,
    this.tracks = const [],
    this.hasMore = false,
    this.nextOffset = 0,
    this.error,
  });

  final YoutubeTrackListStatus status;
  final List<MusicTrack> tracks;
  final bool hasMore;
  final int nextOffset;
  final String? error;

  YoutubePlaylistTracksState copyWith({
    YoutubeTrackListStatus? status,
    List<MusicTrack>? tracks,
    bool? hasMore,
    int? nextOffset,
    String? error,
    bool clearError = false,
  }) => YoutubePlaylistTracksState(
    status: status ?? this.status,
    tracks: List.unmodifiable(tracks ?? this.tracks),
    hasMore: hasMore ?? this.hasMore,
    nextOffset: nextOffset ?? this.nextOffset,
    error: clearError ? null : error ?? this.error,
  );
}

/// YouTube 音乐账号库：读取账号喜欢视频与播放列表，并把播放器里的收藏 /
/// 加歌单操作同步到 YouTube 账号（收藏 = 喜欢视频；歌单 = 播放列表）。
///
/// 数据只在会话内存缓存，不写入本地口味数据；写操作失败时回滚本地视图并
/// 抛出 [MusicFeedException] 供界面提示，登录失效不自动重放写操作。
class YoutubeAccountLibraryController extends ChangeNotifier {
  YoutubeAccountLibraryController({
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

  YoutubeLibraryStatus _status = YoutubeLibraryStatus.idle;
  String? _error;
  List<YoutubePlaylist> _playlists = const [];
  YoutubePlaylistTracksState _likedState = const YoutubePlaylistTracksState();
  final Map<String, YoutubePlaylistTracksState> _playlistStates = {};
  final Map<String, bool> _favoriteOverrides = {};
  final Map<String, MusicTrack> _favoriteAdditions = {};
  final Set<String> _favoritePending = {};
  final Set<String> _favoriteStatusRequested = {};
  final Set<String> _playlistPending = {};
  Future<void>? _refreshing;
  final Map<String, Future<void>> _likedLoading = {};
  final Map<String, Future<void>> _playlistLoading = {};
  final Set<String> _likedLoadedOnce = {};

  bool get isLoggedIn => platformLogin.isLoggedIn(youtubeAccountProviderId);

  bool get vaultSupported => platformLogin.vaultSupported;

  YoutubeLibraryStatus get status => _status;

  String? get error => _error;

  List<YoutubePlaylist> get playlists => List.unmodifiable(_playlists);

  YoutubePlaylist? playlistById(String id) {
    for (final playlist in _playlists) {
      if (playlist.id == id) return playlist;
    }
    return null;
  }

  YoutubePlaylistTracksState get likedState => _likedState;

  List<MusicTrack> get likedTracks => _likedState.tracks;

  YoutubePlaylistTracksState playlistTracksState(String playlistId) =>
      _playlistStates[playlistId] ?? const YoutubePlaylistTracksState();

  bool isFavoritePending(String trackId) => _favoritePending.contains(trackId);

  bool isPlaylistPending(String playlistId) =>
      _playlistPending.contains(playlistId);

  bool isFavorite(MusicTrack track) {
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'youtube') return false;
    final override = _favoriteOverrides[remote.id];
    if (override != null) return override;
    if (_likedState.status == YoutubeTrackListStatus.ready &&
        _likedState.tracks.any((item) => item.remote?.id == remote.id)) {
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
    _status = YoutubeLibraryStatus.idle;
    _error = null;
    _playlists = const [];
    _likedState = const YoutubePlaylistTracksState();
    _playlistStates.clear();
    _favoriteOverrides.clear();
    _favoriteAdditions.clear();
    _favoritePending.clear();
    _favoriteStatusRequested.clear();
    _playlistPending.clear();
    _refreshing = null;
    _likedLoading.clear();
    _playlistLoading.clear();
    _likedLoadedOnce.clear();
  }

  Future<void> ensureLoaded() async {
    if (!isLoggedIn) return;
    if (_status == YoutubeLibraryStatus.ready ||
        _status == YoutubeLibraryStatus.error) {
      return;
    }
    final pending = _refreshing;
    if (pending != null) {
      await pending;
      return;
    }
    if (_status == YoutubeLibraryStatus.loading) return;
    await refresh();
  }

  Future<void> refresh({bool includeLiked = false}) async {
    if (!isLoggedIn) {
      _clearAll();
      notifyListeners();
      return;
    }
    final pending = _refreshing;
    if (pending != null) {
      await pending;
      if (includeLiked && _status == YoutubeLibraryStatus.ready) {
        await loadLiked(refresh: true);
      }
      return;
    }
    final generation = _generation;
    final future = _refreshInternal(generation, includeLiked);
    _refreshing = future;
    try {
      await future;
    } finally {
      if (identical(_refreshing, future)) _refreshing = null;
    }
  }

  Future<void> _refreshInternal(int generation, bool includeLiked) async {
    _status = YoutubeLibraryStatus.loading;
    _error = null;
    notifyListeners();
    try {
      final items = await _withAccount((api) => api.fetchPlaylists());
      if (_disposed || generation != _generation) return;
      _playlists = List.unmodifiable(items);
      _status = YoutubeLibraryStatus.ready;
      _error = null;
      notifyListeners();
      if (includeLiked ||
          (_likedState.status != YoutubeTrackListStatus.idle &&
              _likedState.status != YoutubeTrackListStatus.loading)) {
        await loadLiked(refresh: true);
      }
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _status = YoutubeLibraryStatus.error;
      _error = failure.message;
      notifyListeners();
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _status = YoutubeLibraryStatus.error;
      _error = 'YouTube 账号数据加载失败，请稍后重试';
      notifyListeners();
    }
  }

  void _updatePlaylist(
    String playlistId,
    YoutubePlaylist Function(YoutubePlaylist) update,
  ) {
    var changed = false;
    final next = <YoutubePlaylist>[];
    for (final playlist in _playlists) {
      if (playlist.id != playlistId) {
        next.add(playlist);
        continue;
      }
      final updated = update(playlist);
      if (!identical(updated, playlist)) changed = true;
      next.add(updated);
    }
    if (!changed) return;
    _playlists = List.unmodifiable(next);
  }

  void _applyPlaylistTrackCount(String playlistId, int count) {
    if (count < 0) return;
    _updatePlaylist(playlistId, (playlist) {
      if (playlist.trackCount == count) return playlist;
      return playlist.copyWith(trackCount: count);
    });
  }

  Future<void> ensureLikedLoaded() async {
    if (!isLoggedIn) return;
    await ensureLoaded();
    if (!isLoggedIn || _status != YoutubeLibraryStatus.ready) return;
    await _ensureLiked();
  }

  Future<void> _ensureLiked() async {
    final pending = _likedLoading['liked'];
    if (pending != null) {
      await pending;
      return;
    }
    if (_likedState.status == YoutubeTrackListStatus.ready ||
        _likedState.status == YoutubeTrackListStatus.loading ||
        _likedState.status == YoutubeTrackListStatus.error) {
      return;
    }
    await loadLiked();
  }

  Future<void> loadLiked({bool refresh = false}) async {
    if (!isLoggedIn) return;
    final inFlight = _likedLoading['liked'];
    if (inFlight != null) {
      await inFlight;
      return;
    }
    final previous = _likedState;
    if (!refresh &&
        (previous.status == YoutubeTrackListStatus.loading ||
            previous.status == YoutubeTrackListStatus.ready ||
            previous.status == YoutubeTrackListStatus.error)) {
      return;
    }
    final generation = _generation;
    _likedState = previous.copyWith(
      status: YoutubeTrackListStatus.loading,
      clearError: true,
    );
    notifyListeners();
    final future = _loadLikedInternal(previous, generation);
    _likedLoading['liked'] = future;
    try {
      await future;
    } finally {
      if (identical(_likedLoading['liked'], future)) {
        _likedLoading.remove('liked');
      }
    }
  }

  Future<void> _loadLikedInternal(
    YoutubePlaylistTracksState previous,
    int generation,
  ) async {
    try {
      final page = await _withAccount(
        (api) => api.fetchLikedTracks(offset: 0, limit: _playlistPageSize),
      );
      if (_disposed || generation != _generation) return;
      final tracks = <MusicTrack>[];
      final seen = <String>{};
      for (final addition in _favoriteAdditions.values) {
        final id = addition.remote?.id;
        if (id != null && _favoriteOverrides[id] != false && seen.add(id)) {
          tracks.add(addition);
        }
      }
      for (final video in page.videos) {
        if (_favoriteOverrides[video.videoId] == false) continue;
        final mapped = _toTrack(video, collectedFallback: true);
        final id = mapped.remote?.id ?? mapped.progressKey;
        if (seen.add(id)) tracks.add(mapped);
      }
      _likedLoadedOnce.add('liked');
      _likedState = YoutubePlaylistTracksState(
        status: YoutubeTrackListStatus.ready,
        tracks: List.unmodifiable(tracks),
        hasMore: page.hasMore,
        nextOffset: page.nextOffset,
      );
      notifyListeners();
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _likedState = previous.copyWith(
        status: YoutubeTrackListStatus.error,
        error: failure.message,
      );
      notifyListeners();
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _likedState = previous.copyWith(
        status: YoutubeTrackListStatus.error,
        error: '喜欢视频加载失败，请稍后重试',
      );
      notifyListeners();
    }
  }

  Future<void> loadMoreLiked() async {
    if (!isLoggedIn) return;
    final state = _likedState;
    if (state.status != YoutubeTrackListStatus.ready || !state.hasMore) return;
    final generation = _generation;
    try {
      final page = await _withAccount(
        (api) => api.fetchLikedTracks(
          offset: state.nextOffset,
          limit: _playlistPageSize,
        ),
      );
      if (_disposed || generation != _generation) return;
      final seen = state.tracks
          .map((track) => track.remote?.id ?? track.progressKey)
          .toSet();
      final next = List<MusicTrack>.of(state.tracks);
      for (final video in page.videos) {
        if (_favoriteOverrides[video.videoId] == false) continue;
        final mapped = _toTrack(video, collectedFallback: true);
        final id = mapped.remote?.id ?? mapped.progressKey;
        if (seen.add(id)) next.add(mapped);
      }
      _likedState = state.copyWith(
        tracks: List.unmodifiable(next),
        hasMore: page.hasMore,
        nextOffset: page.nextOffset,
        clearError: true,
      );
      notifyListeners();
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _likedState = state.copyWith(error: failure.message);
      notifyListeners();
    }
  }

  Future<void> ensurePlaylistTracks(YoutubePlaylist playlist) async {
    if (!isLoggedIn) return;
    await ensureLoaded();
    if (!isLoggedIn || _status != YoutubeLibraryStatus.ready) return;
    final current = playlistById(playlist.id) ?? playlist;
    final pending = _playlistLoading[current.id];
    if (pending != null) {
      await pending;
      return;
    }
    final state = playlistTracksState(current.id);
    if (state.status == YoutubeTrackListStatus.ready ||
        state.status == YoutubeTrackListStatus.loading ||
        state.status == YoutubeTrackListStatus.error) {
      return;
    }
    await loadPlaylistTracks(current);
  }

  Future<void> loadPlaylistTracks(
    YoutubePlaylist playlist, {
    bool refresh = false,
  }) async {
    if (!isLoggedIn) return;
    final current = playlistById(playlist.id) ?? playlist;
    final inFlight = _playlistLoading[current.id];
    if (inFlight != null) {
      await inFlight;
      return;
    }
    final previous = playlistTracksState(current.id);
    if (!refresh &&
        (previous.status == YoutubeTrackListStatus.loading ||
            previous.status == YoutubeTrackListStatus.ready ||
            previous.status == YoutubeTrackListStatus.error)) {
      return;
    }
    final generation = _generation;
    _playlistStates[current.id] = previous.copyWith(
      status: YoutubeTrackListStatus.loading,
      clearError: true,
    );
    notifyListeners();
    final future = _loadPlaylistTracksInternal(current, previous, generation);
    _playlistLoading[current.id] = future;
    try {
      await future;
    } finally {
      if (identical(_playlistLoading[current.id], future)) {
        _playlistLoading.remove(current.id);
      }
    }
  }

  Future<void> _loadPlaylistTracksInternal(
    YoutubePlaylist playlist,
    YoutubePlaylistTracksState previous,
    int generation,
  ) async {
    try {
      final page = await _withAccount(
        (api) => api.fetchPlaylistTracks(
          playlist.id,
          offset: 0,
          limit: _playlistPageSize,
        ),
      );
      if (_disposed || generation != _generation) return;
      final tracks = <MusicTrack>[];
      final seen = <String>{};
      for (final video in page.videos) {
        final mapped = _toTrack(video);
        final id = mapped.remote?.id ?? mapped.progressKey;
        if (seen.add(id)) tracks.add(mapped);
      }
      if (!page.hasMore) {
        _applyPlaylistTrackCount(playlist.id, tracks.length);
      }
      _playlistStates[playlist.id] = YoutubePlaylistTracksState(
        status: YoutubeTrackListStatus.ready,
        tracks: List.unmodifiable(tracks),
        hasMore: page.hasMore,
        nextOffset: page.nextOffset,
      );
      notifyListeners();
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _playlistStates[playlist.id] = previous.copyWith(
        status: YoutubeTrackListStatus.error,
        error: failure.message,
      );
      notifyListeners();
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _playlistStates[playlist.id] = previous.copyWith(
        status: YoutubeTrackListStatus.error,
        error: '歌单歌曲加载失败，请稍后重试',
      );
      notifyListeners();
    }
  }

  Future<void> loadMorePlaylistTracks(YoutubePlaylist playlist) async {
    if (!isLoggedIn) return;
    final current = playlistById(playlist.id) ?? playlist;
    final state = playlistTracksState(current.id);
    if (state.status != YoutubeTrackListStatus.ready || !state.hasMore) {
      return;
    }
    final generation = _generation;
    try {
      final page = await _withAccount(
        (api) => api.fetchPlaylistTracks(
          current.id,
          offset: state.nextOffset,
          limit: _playlistPageSize,
        ),
      );
      if (_disposed || generation != _generation) return;
      final seen = state.tracks
          .map((track) => track.remote?.id ?? track.progressKey)
          .toSet();
      final next = List<MusicTrack>.of(state.tracks);
      for (final video in page.videos) {
        final mapped = _toTrack(video);
        final id = mapped.remote?.id ?? mapped.progressKey;
        if (seen.add(id)) next.add(mapped);
      }
      if (!page.hasMore) {
        _applyPlaylistTrackCount(current.id, next.length);
      }
      _playlistStates[current.id] = state.copyWith(
        tracks: List.unmodifiable(next),
        hasMore: page.hasMore,
        nextOffset: page.nextOffset,
        clearError: true,
      );
      notifyListeners();
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _playlistStates[current.id] = state.copyWith(error: failure.message);
      notifyListeners();
    }
  }

  /// 进入播放页时补查当前 YouTube 曲目的喜欢状态，避免初始显示未喜欢。
  Future<void> ensureFavoriteStatus(MusicTrack track) async {
    if (!isLoggedIn) return;
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'youtube') return;
    final id = remote.id;
    if (_favoriteOverrides.containsKey(id)) return;
    if (_likedState.status == YoutubeTrackListStatus.ready) {
      if (_likedState.tracks.any((item) => item.remote?.id == id)) return;
      if (!_likedState.hasMore) {
        _favoriteOverrides[id] = false;
        notifyListeners();
        return;
      }
    }
    if (!_favoriteStatusRequested.add(id)) return;
    final generation = _generation;
    try {
      final liked = await _withAccount((api) => api.fetchLikedIds());
      if (_disposed || generation != _generation) return;
      if (!_favoriteOverrides.containsKey(id)) {
        _favoriteOverrides[id] = liked.contains(id);
        notifyListeners();
      }
    } catch (_) {
      // 喜欢状态补查失败不影响播放与已加载的列表。
    } finally {
      if (generation == _generation) _favoriteStatusRequested.remove(id);
    }
  }

  Future<bool> toggleFavorite(MusicTrack track) async {
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'youtube') {
      throw const MusicFeedException('UNSUPPORTED', '暂不支持收藏该曲目');
    }
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_EXPIRED', '请先登录 YouTube 账号');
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
        (api) => api.setLiked(id, liked: next),
        retryOnAuthExpired: false,
      );
      if (_disposed) return next;
      final updated = track.copyWith(remote: remote.copyWith(collected: next));
      if (next) {
        _favoriteAdditions[id] = updated;
      } else {
        _favoriteAdditions.remove(id);
      }
      if (_likedState.status == YoutubeTrackListStatus.ready) {
        final tracks = List<MusicTrack>.of(_likedState.tracks);
        if (next) {
          if (!tracks.any((item) => item.remote?.id == id)) {
            tracks.insert(0, updated);
          }
        } else {
          tracks.removeWhere((item) => item.remote?.id == id);
        }
        _likedState = _likedState.copyWith(
          tracks: List.unmodifiable(tracks),
          hasMore: _likedState.hasMore,
        );
      }
      _updateCachedCollected(id, next);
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

  Future<bool> addToPlaylist(YoutubePlaylist playlist, MusicTrack track) async {
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'youtube') {
      throw const MusicFeedException('UNSUPPORTED', '暂不支持加入该歌单');
    }
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_EXPIRED', '请先登录 YouTube 账号');
    }
    final current = playlistById(playlist.id) ?? playlist;
    final existingState = _playlistStates[current.id];
    if (existingState != null &&
        existingState.status == YoutubeTrackListStatus.ready &&
        existingState.tracks.any((item) => item.remote?.id == remote.id)) {
      return false;
    }
    if (_playlistPending.contains(current.id)) return false;
    _playlistPending.add(current.id);
    notifyListeners();
    try {
      await _withAccount(
        (api) => api.addToPlaylist(current.id, remote.id),
        retryOnAuthExpired: false,
      );
      if (_disposed) return true;
      final state = _playlistStates[current.id];
      if (state != null && state.status == YoutubeTrackListStatus.ready) {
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
          _playlistStates[current.id] = state.copyWith(
            tracks: List.unmodifiable(nextTracks),
          );
        }
        if (current.trackCount != null && current.trackCount! > 0) {
          _applyPlaylistTrackCount(
            current.id,
            current.trackCount! + (exists ? 0 : 1),
          );
        }
      } else if (current.trackCount != null && current.trackCount! > 0) {
        _applyPlaylistTrackCount(current.id, current.trackCount! + 1);
      }
      return true;
    } finally {
      _playlistPending.remove(current.id);
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> removeFromPlaylist(
    YoutubePlaylist playlist,
    MusicTrack track,
  ) async {
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'youtube') {
      throw const MusicFeedException('UNSUPPORTED', '暂不支持该歌单操作');
    }
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_EXPIRED', '请先登录 YouTube 账号');
    }
    final current = playlistById(playlist.id) ?? playlist;
    if (_playlistPending.contains(current.id)) return;
    _playlistPending.add(current.id);
    notifyListeners();
    try {
      await _withAccount(
        (api) => api.removeFromPlaylist(current.id, remote.id),
        retryOnAuthExpired: false,
      );
      if (_disposed) return;
      final state = playlistTracksState(current.id);
      if (state.status == YoutubeTrackListStatus.ready) {
        final existed = state.tracks.any(
          (item) => item.remote?.id == remote.id,
        );
        final nextTracks = existed
            ? state.tracks
                  .where((item) => item.remote?.id != remote.id)
                  .toList(growable: false)
            : state.tracks;
        if (existed) {
          _playlistStates[current.id] = state.copyWith(
            tracks: List.unmodifiable(nextTracks),
          );
        }
        if (current.trackCount != null && current.trackCount! > 0) {
          final count = current.trackCount! - (existed ? 1 : 0);
          _applyPlaylistTrackCount(current.id, count < 0 ? 0 : count);
        }
      } else if (current.trackCount != null && current.trackCount! > 0) {
        final count = current.trackCount! - 1;
        _applyPlaylistTrackCount(current.id, count < 0 ? 0 : count);
      }
    } finally {
      _playlistPending.remove(current.id);
      if (!_disposed) notifyListeners();
    }
  }

  Future<YoutubePlaylist> createPlaylist(String name) async {
    final title = name.trim();
    if (title.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '请输入歌单名称');
    }
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_EXPIRED', '请先登录 YouTube 账号');
    }
    final playlist = await _withAccount(
      (api) => api.createPlaylist(title),
      retryOnAuthExpired: false,
    );
    if (_disposed) return playlist;
    _playlists = List.unmodifiable([..._playlists, playlist]);
    notifyListeners();
    return playlist;
  }

  void _updateCachedCollected(String trackId, bool collected) {
    for (final entry in _playlistStates.entries.toList()) {
      final state = entry.value;
      if (state.status != YoutubeTrackListStatus.ready) continue;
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

  MusicTrack _toTrack(YoutubeVideo video, {bool collectedFallback = false}) {
    final collected =
        collectedFallback ||
        _favoriteOverrides[video.videoId] == true ||
        (_favoriteOverrides[video.videoId] == null &&
            _likedState.status == YoutubeTrackListStatus.ready &&
            _likedState.tracks.any((item) => item.remote?.id == video.videoId));
    return MusicTrack(
      title: video.title,
      artist: video.artist,
      source: 'YouTube',
      duration: video.duration,
      cover: video.coverUrl,
      coverHeaders: youtubeCoverHeaders,
      remote: RemoteMusicInfo(
        id: video.videoId,
        sourceId: 'youtube',
        streamUrl: '',
        collected: collected,
      ),
    );
  }

  Future<T> _withAccount<T>(
    Future<T> Function(YoutubeAccountApi api) action, {
    bool retryOnAuthExpired = true,
  }) async {
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_EXPIRED', '请先登录 YouTube 账号');
    }
    var credential = YoutubeCredential.tryParse(
      platformLogin.credentialFor(youtubeAccountProviderId),
    );
    if (credential == null || !credential.isValid) {
      throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新粘贴 Cookie');
    }
    final api = YoutubeAccountApi(
      transport: _transport,
      credential: credential,
    );
    try {
      return await action(api);
    } on MusicFeedException catch (failure) {
      if ((failure.code != 'AUTH_EXPIRED' && failure.code != 'AUTH_REQUIRED') ||
          !retryOnAuthExpired) {
        rethrow;
      }
      final next = await _refreshCredential();
      return action(YoutubeAccountApi(transport: _transport, credential: next));
    }
  }

  Future<YoutubeCredential> _refreshCredential() async {
    PlatformLoginAccount refreshed;
    try {
      refreshed = await platformLogin.refreshProfile(
        youtubeAccountProviderId,
        forceRefresh: true,
      );
    } on PlatformLoginException catch (error) {
      if (error.code == 'NETWORK' || error.code == 'TIMEOUT') {
        throw MusicFeedException('NETWORK', error.message);
      }
      if (error.code == 'UPSTREAM') {
        throw const MusicFeedException('UPSTREAM', 'YouTube 暂时不可用，请稍后重试');
      }
      throw MusicFeedException(
        'AUTH_EXPIRED',
        error.code == 'AUTH_EXPIRED' || error.code == 'INVALID_CREDENTIAL'
            ? '登录状态已失效，请重新粘贴 Cookie'
            : error.message,
      );
    } catch (_) {
      throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新粘贴 Cookie');
    }
    final next = YoutubeCredential.tryParse(refreshed.credential);
    if (next == null || !next.isValid) {
      throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新粘贴 Cookie');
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

/// 把 YouTube 账号库控制器提供给全屏播放页、音乐首页与更多面板。
class YoutubeAccountLibraryScope
    extends InheritedNotifier<YoutubeAccountLibraryController> {
  const YoutubeAccountLibraryScope({
    super.key,
    required YoutubeAccountLibraryController controller,
    required super.child,
  }) : super(notifier: controller);

  static YoutubeAccountLibraryController? maybeOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<YoutubeAccountLibraryScope>()
          ?.notifier;

  static YoutubeAccountLibraryController? read(BuildContext context) => context
      .getInheritedWidgetOfExactType<YoutubeAccountLibraryScope>()
      ?.notifier;
}
