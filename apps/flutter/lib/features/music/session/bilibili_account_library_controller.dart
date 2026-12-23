import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../capabilities/music_feed/music_feed_http.dart';
import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../capabilities/music_feed/sources/bilibili/bilibili_account.dart';
import '../../../capabilities/music_feed/sources/bilibili/bilibili_credential.dart';
import '../../../capabilities/music_feed/sources/bilibili/bilibili_endpoints.dart';
import '../../../capabilities/music_feed/sources/bilibili/bilibili_models.dart';
import '../../../capabilities/platform_login/platform_login_types.dart';
import '../../platform_login/platform_login_controller.dart';
import 'music_track.dart';

const String bilibiliAccountProviderId = 'bilibili';
const String _defaultFolderTitle = '默认收藏夹';
const int _folderPageSize = 20;

enum BilibiliLibraryStatus { idle, loading, ready, error }

enum BilibiliTrackListStatus { idle, loading, ready, error }

/// 某个 B 站收藏夹的曲目列表状态（会话内缓存，不落盘）。
class BilibiliPlaylistTracksState {
  const BilibiliPlaylistTracksState({
    this.status = BilibiliTrackListStatus.idle,
    this.tracks = const [],
    this.hasMore = false,
    this.nextOffset = 0,
    this.error,
  });

  final BilibiliTrackListStatus status;
  final List<MusicTrack> tracks;
  final bool hasMore;
  final int nextOffset;
  final String? error;

  BilibiliPlaylistTracksState copyWith({
    BilibiliTrackListStatus? status,
    List<MusicTrack>? tracks,
    bool? hasMore,
    int? nextOffset,
    String? error,
    bool clearError = false,
  }) => BilibiliPlaylistTracksState(
    status: status ?? this.status,
    tracks: List.unmodifiable(tracks ?? this.tracks),
    hasMore: hasMore ?? this.hasMore,
    nextOffset: nextOffset ?? this.nextOffset,
    error: clearError ? null : error ?? this.error,
  );
}

/// B 站音乐账号库：读取账号收藏夹与曲目，并把播放器里的收藏 / 加歌单操作
/// 同步到 B 站账号（收藏 = 加入默认收藏夹；歌单 = 账号收藏夹）。
///
/// 数据只在会话内存缓存，不写入本地口味数据；写操作失败时回滚本地视图并
/// 抛出 [MusicFeedException] 供界面提示，登录失效不自动重放写操作。
class BilibiliAccountLibraryController extends ChangeNotifier {
  BilibiliAccountLibraryController({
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

  BilibiliLibraryStatus _status = BilibiliLibraryStatus.idle;
  String? _error;
  List<BilibiliFavoriteFolder> _folders = const [];
  final Map<String, BilibiliPlaylistTracksState> _folderStates = {};
  final Map<String, bool> _favoriteOverrides = {};
  final Map<String, MusicTrack> _favoriteAdditions = {};
  final Set<String> _favoritePending = {};
  final Set<String> _favoriteStatusRequested = {};
  final Set<String> _folderPending = {};
  final Map<String, int> _aidByBvid = {};
  Future<void>? _refreshing;
  final Map<String, Future<void>> _folderLoading = {};
  final Map<String, Future<void>> _countSyncing = {};

  bool get isLoggedIn => platformLogin.isLoggedIn(bilibiliAccountProviderId);

  bool get vaultSupported => platformLogin.vaultSupported;

  BilibiliLibraryStatus get status => _status;

  String? get error => _error;

  List<BilibiliFavoriteFolder> get folders => List.unmodifiable(_folders);

  /// 默认收藏夹：标题为「默认收藏夹」的收藏夹，否则收藏夹列表第一个。
  BilibiliFavoriteFolder? get defaultFolder {
    for (final folder in _folders) {
      if (folder.isDefaultTitle) return folder;
    }
    return _folders.isEmpty ? null : _folders.first;
  }

  BilibiliFavoriteFolder? playlistById(String id) {
    for (final folder in _folders) {
      if (folder.id == id) return folder;
    }
    return null;
  }

  BilibiliPlaylistTracksState get favoritesState {
    final folder = defaultFolder;
    if (folder == null) {
      return const BilibiliPlaylistTracksState(
        status: BilibiliTrackListStatus.ready,
      );
    }
    return playlistTracksState(folder.id);
  }

  List<MusicTrack> get favorites => favoritesState.tracks;

  BilibiliPlaylistTracksState playlistTracksState(String folderId) =>
      _folderStates[folderId] ?? const BilibiliPlaylistTracksState();

  bool isFavoritePending(String trackId) => _favoritePending.contains(trackId);

  bool isPlaylistPending(String folderId) => _folderPending.contains(folderId);

  bool isFavorite(MusicTrack track) {
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'bilibili') return false;
    final override = _favoriteOverrides[remote.id];
    if (override != null) return override;
    final state = favoritesState;
    if (state.status == BilibiliTrackListStatus.ready &&
        state.tracks.any((item) => item.remote?.id == remote.id)) {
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
    _status = BilibiliLibraryStatus.idle;
    _error = null;
    _folders = const [];
    _folderStates.clear();
    _favoriteOverrides.clear();
    _favoriteAdditions.clear();
    _favoritePending.clear();
    _favoriteStatusRequested.clear();
    _folderPending.clear();
    _aidByBvid.clear();
    _refreshing = null;
    _folderLoading.clear();
    _countSyncing.clear();
  }

  Future<void> ensureLoaded() async {
    if (!isLoggedIn) return;
    if (_status == BilibiliLibraryStatus.ready ||
        _status == BilibiliLibraryStatus.error) {
      return;
    }
    final pending = _refreshing;
    if (pending != null) {
      await pending;
      return;
    }
    if (_status == BilibiliLibraryStatus.loading) return;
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
      if (includeFavorites && _status == BilibiliLibraryStatus.ready) {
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
    _status = BilibiliLibraryStatus.loading;
    _error = null;
    notifyListeners();
    final previousCounts = <String, int>{
      for (final folder in _folders)
        if (folder.trackCount != null) folder.id: folder.trackCount!,
    };
    final previousDefault = defaultFolder?.id;
    try {
      final page = await _withAccount((api) => api.fetchFolders());
      if (_disposed || generation != _generation) return;
      final restored = <BilibiliFavoriteFolder>[];
      for (final folder in page.items) {
        final previous = previousCounts[folder.id];
        restored.add(
          previous != null &&
                  (folder.trackCount == null ||
                      (folder.trackCount == 0 && previous > 0))
              ? folder.copyWith(trackCount: previous)
              : folder,
        );
      }
      _folders = List.unmodifiable(_sortFolders(restored));
      _status = BilibiliLibraryStatus.ready;
      _error = null;
      final currentDefault = defaultFolder?.id;
      if (previousDefault != currentDefault) {
        _favoriteOverrides.clear();
        _favoriteAdditions.clear();
      }
      notifyListeners();
      final folder = defaultFolder;
      if (folder != null &&
          (includeFavorites ||
              (_folderStates[folder.id] != null &&
                  _folderStates[folder.id]!.status !=
                      BilibiliTrackListStatus.idle &&
                  _folderStates[folder.id]!.status !=
                      BilibiliTrackListStatus.loading))) {
        await loadFavorites(refresh: true);
      }
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _status = BilibiliLibraryStatus.error;
      _error = failure.message;
      notifyListeners();
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _status = BilibiliLibraryStatus.error;
      _error = 'B 站账号数据加载失败，请稍后重试';
      notifyListeners();
    }
  }

  List<BilibiliFavoriteFolder> _sortFolders(
    List<BilibiliFavoriteFolder> folders,
  ) {
    final defaults = <BilibiliFavoriteFolder>[];
    final rest = <BilibiliFavoriteFolder>[];
    for (final folder in folders) {
      if (folder.isDefaultTitle) {
        defaults.add(folder);
      } else {
        rest.add(folder);
      }
    }
    return [...defaults, ...rest];
  }

  void _updateFolder(
    String folderId,
    BilibiliFavoriteFolder Function(BilibiliFavoriteFolder) update,
  ) {
    var changed = false;
    final next = <BilibiliFavoriteFolder>[];
    for (final folder in _folders) {
      if (folder.id != folderId) {
        next.add(folder);
        continue;
      }
      final updated = update(folder);
      if (!identical(updated, folder)) changed = true;
      next.add(updated);
    }
    if (!changed) return;
    _folders = List.unmodifiable(next);
  }

  void _applyFolderTrackCount(String folderId, int count) {
    if (count < 0) return;
    _updateFolder(folderId, (folder) {
      if (folder.trackCount == count) return folder;
      return folder.copyWith(trackCount: count);
    });
  }

  void _applyFolderMetadata(
    String folderId,
    BilibiliFavoriteFolder? metadata, {
    int? authoritativeCount,
  }) {
    _updateFolder(folderId, (folder) {
      final title = metadata != null && metadata.title.isNotEmpty
          ? metadata.title
          : folder.title;
      final coverUrl = metadata?.coverUrl ?? folder.coverUrl;
      final description = metadata != null && metadata.description.isNotEmpty
          ? metadata.description
          : folder.description;
      final trackCount =
          authoritativeCount ??
          (metadata?.trackCount != null && metadata!.trackCount! > 0
              ? metadata.trackCount
              : folder.trackCount);
      if (title == folder.title &&
          coverUrl == folder.coverUrl &&
          description == folder.description &&
          trackCount == folder.trackCount) {
        return folder;
      }
      return folder.copyWith(
        title: title,
        coverUrl: coverUrl,
        description: description,
        trackCount: trackCount,
      );
    });
  }

  Future<void> _syncFolderCount(String folderId) {
    final pending = _countSyncing[folderId];
    if (pending != null) return pending;
    final future = _syncFolderCountInternal(folderId);
    _countSyncing[folderId] = future;
    future.whenComplete(() {
      if (identical(_countSyncing[folderId], future)) {
        _countSyncing.remove(folderId);
      }
    });
    return future;
  }

  Future<void> _syncFolderCountInternal(String folderId) async {
    final folder = playlistById(folderId);
    if (folder == null || !isLoggedIn) return;
    final generation = _generation;
    try {
      final count = await _withAccount((api) async {
        final page = await api.fetchFolderTracks(folder, limit: 1);
        return page.folder?.trackCount;
      });
      if (_disposed || generation != _generation || count == null) return;
      _applyFolderTrackCount(folderId, count);
      notifyListeners();
    } catch (_) {
      // 计数补齐失败时保持原值，不影响已经成功的写操作。
    }
  }

  Future<void> ensureFavoritesLoaded() async {
    if (!isLoggedIn) return;
    await ensureLoaded();
    if (!isLoggedIn || _status != BilibiliLibraryStatus.ready) return;
    final folder = defaultFolder;
    if (folder == null) return;
    await ensurePlaylistTracks(folder);
  }

  Future<void> loadFavorites({bool refresh = false}) async {
    if (!isLoggedIn) return;
    await ensureLoaded();
    if (!isLoggedIn || _status != BilibiliLibraryStatus.ready) return;
    final folder = defaultFolder;
    if (folder == null) return;
    await loadPlaylistTracks(folder, refresh: refresh);
  }

  Future<void> loadMoreFavorites() async {
    if (!isLoggedIn) return;
    final folder = defaultFolder;
    if (folder == null) return;
    await loadMorePlaylistTracks(folder);
  }

  Future<void> ensurePlaylistTracks(BilibiliFavoriteFolder folder) async {
    if (!isLoggedIn) return;
    await ensureLoaded();
    if (!isLoggedIn || _status != BilibiliLibraryStatus.ready) return;
    final current = playlistById(folder.id) ?? folder;
    final pending = _folderLoading[current.id];
    if (pending != null) {
      await pending;
      return;
    }
    final state = playlistTracksState(current.id);
    if (state.status == BilibiliTrackListStatus.ready ||
        state.status == BilibiliTrackListStatus.loading ||
        state.status == BilibiliTrackListStatus.error) {
      return;
    }
    await loadPlaylistTracks(current);
  }

  Future<void> loadPlaylistTracks(
    BilibiliFavoriteFolder folder, {
    bool refresh = false,
  }) async {
    if (!isLoggedIn) return;
    final current = playlistById(folder.id) ?? folder;
    final inFlight = _folderLoading[current.id];
    if (inFlight != null) {
      await inFlight;
      return;
    }
    final previous = playlistTracksState(current.id);
    if (!refresh &&
        (previous.status == BilibiliTrackListStatus.loading ||
            previous.status == BilibiliTrackListStatus.ready ||
            previous.status == BilibiliTrackListStatus.error)) {
      return;
    }
    final generation = _generation;
    _folderStates[current.id] = previous.copyWith(
      status: BilibiliTrackListStatus.loading,
      clearError: true,
    );
    notifyListeners();
    final future = _loadFolderTracksInternal(current, previous, generation);
    _folderLoading[current.id] = future;
    try {
      await future;
    } finally {
      if (identical(_folderLoading[current.id], future)) {
        _folderLoading.remove(current.id);
      }
    }
  }

  Future<void> _loadFolderTracksInternal(
    BilibiliFavoriteFolder folder,
    BilibiliPlaylistTracksState previous,
    int generation,
  ) async {
    try {
      final page = await _withAccount(
        (api) => api.fetchFolderTracks(folder, limit: _folderPageSize),
      );
      if (_disposed || generation != _generation) return;
      final isDefault = folder.id == defaultFolder?.id;
      final tracks = <MusicTrack>[];
      final seen = <String>{};
      if (isDefault) {
        for (final addition in _favoriteAdditions.values) {
          final id = addition.remote?.id;
          if (id != null && _favoriteOverrides[id] != false && seen.add(id)) {
            tracks.add(addition);
          }
        }
      }
      for (final video in page.videos) {
        if (isDefault && _favoriteOverrides[video.bvid] == false) continue;
        final mapped = _toTrack(video, collectedFallback: isDefault);
        final id = mapped.remote?.id ?? mapped.progressKey;
        if (seen.add(id)) tracks.add(mapped);
      }
      _applyFolderMetadata(
        folder.id,
        page.folder,
        authoritativeCount: page.hasMore ? null : tracks.length,
      );
      _folderStates[folder.id] = BilibiliPlaylistTracksState(
        status: BilibiliTrackListStatus.ready,
        tracks: List.unmodifiable(tracks),
        hasMore: page.hasMore,
        nextOffset: page.nextOffset,
      );
      notifyListeners();
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _folderStates[folder.id] = previous.copyWith(
        status: BilibiliTrackListStatus.error,
        error: failure.message,
      );
      notifyListeners();
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _folderStates[folder.id] = previous.copyWith(
        status: BilibiliTrackListStatus.error,
        error: '收藏夹歌曲加载失败，请稍后重试',
      );
      notifyListeners();
    }
  }

  Future<void> loadMorePlaylistTracks(BilibiliFavoriteFolder folder) async {
    if (!isLoggedIn) return;
    final current = playlistById(folder.id) ?? folder;
    final state = playlistTracksState(current.id);
    if (state.status != BilibiliTrackListStatus.ready || !state.hasMore) {
      return;
    }
    final generation = _generation;
    final isDefault = current.id == defaultFolder?.id;
    try {
      final page = await _withAccount(
        (api) => api.fetchFolderTracks(
          current,
          offset: state.nextOffset,
          limit: _folderPageSize,
        ),
      );
      if (_disposed || generation != _generation) return;
      final seen = state.tracks
          .map((track) => track.remote?.id ?? track.progressKey)
          .toSet();
      final next = List<MusicTrack>.of(state.tracks);
      for (final video in page.videos) {
        if (isDefault && _favoriteOverrides[video.bvid] == false) continue;
        final mapped = _toTrack(video, collectedFallback: isDefault);
        final id = mapped.remote?.id ?? mapped.progressKey;
        if (seen.add(id)) next.add(mapped);
      }
      _applyFolderMetadata(
        current.id,
        page.folder,
        authoritativeCount: page.hasMore ? null : next.length,
      );
      _folderStates[current.id] = state.copyWith(
        tracks: List.unmodifiable(next),
        hasMore: page.hasMore,
        nextOffset: page.nextOffset,
        clearError: true,
      );
      notifyListeners();
    } on MusicFeedException catch (failure) {
      if (_disposed || generation != _generation) return;
      _folderStates[current.id] = state.copyWith(error: failure.message);
      notifyListeners();
    }
  }

  /// 进入播放页时补查当前 B 站曲目的收藏状态，避免初始显示未收藏。
  Future<void> ensureFavoriteStatus(MusicTrack track) async {
    if (!isLoggedIn) return;
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'bilibili') return;
    final id = remote.id;
    if (_favoriteOverrides.containsKey(id)) return;
    final state = favoritesState;
    if (state.status == BilibiliTrackListStatus.ready &&
        state.tracks.any((item) => item.remote?.id == id)) {
      return;
    }
    if (!_favoriteStatusRequested.add(id)) return;
    final generation = _generation;
    try {
      final result = await _withAccount((api) => api.fetchFavoriteRelation(id));
      if (_disposed || generation != _generation) return;
      if (result != null && !_favoriteOverrides.containsKey(id)) {
        _favoriteOverrides[id] = result;
        notifyListeners();
      }
    } catch (_) {
      // 收藏状态补查失败不影响播放与已加载的收藏夹。
    } finally {
      if (generation == _generation) _favoriteStatusRequested.remove(id);
    }
  }

  Future<BilibiliFavoriteFolder> _ensureDefaultFolder() async {
    await ensureLoaded();
    final existing = defaultFolder;
    if (existing != null) return existing;
    final created = await _withAccount(
      (api) => api.createFolder(_defaultFolderTitle),
      retryOnAuthExpired: false,
    );
    if (_disposed) return created;
    _folders = List.unmodifiable(_sortFolders([..._folders, created]));
    _folderStates[created.id] = const BilibiliPlaylistTracksState(
      status: BilibiliTrackListStatus.ready,
    );
    notifyListeners();
    return created;
  }

  Future<bool> toggleFavorite(MusicTrack track) async {
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'bilibili') {
      throw const MusicFeedException('UNSUPPORTED', '暂不支持收藏该曲目');
    }
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_EXPIRED', '请先登录 B 站账号');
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
      final folder = await _ensureDefaultFolder();
      await _withAccount(
        (api) => api.setFavorite(
          bvid: id,
          folderId: folder.id,
          favorite: next,
          aid: _aidByBvid[id],
        ),
        retryOnAuthExpired: false,
      );
      if (_disposed) return next;
      final updated = track.copyWith(remote: remote.copyWith(collected: next));
      final currentFolder = defaultFolder ?? folder;
      final state = playlistTracksState(currentFolder.id);
      if (next) {
        _favoriteAdditions[id] = updated;
        if (state.status == BilibiliTrackListStatus.ready &&
            !state.tracks.any((item) => item.remote?.id == id)) {
          _folderStates[currentFolder.id] = state.copyWith(
            tracks: List.unmodifiable([updated, ...state.tracks]),
          );
        }
      } else {
        _favoriteAdditions.remove(id);
        if (state.status == BilibiliTrackListStatus.ready) {
          _folderStates[currentFolder.id] = state.copyWith(
            tracks: List.unmodifiable(
              state.tracks.where((item) => item.remote?.id != id),
            ),
          );
        }
      }
      _updateCachedCollected(id, next);
      final updatedState = playlistTracksState(currentFolder.id);
      if (updatedState.status == BilibiliTrackListStatus.ready &&
          !updatedState.hasMore) {
        _applyFolderTrackCount(currentFolder.id, updatedState.tracks.length);
      } else if (currentFolder.trackCount != null &&
          currentFolder.trackCount! > 0) {
        final count = currentFolder.trackCount! + (next ? 1 : -1);
        _applyFolderTrackCount(currentFolder.id, count < 0 ? 0 : count);
      } else {
        await _syncFolderCount(currentFolder.id);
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
    BilibiliFavoriteFolder folder,
    MusicTrack track,
  ) async {
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'bilibili') {
      throw const MusicFeedException('UNSUPPORTED', '暂不支持加入该收藏夹');
    }
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_EXPIRED', '请先登录 B 站账号');
    }
    final current = playlistById(folder.id) ?? folder;
    if (current.id == defaultFolder?.id) {
      if (isFavorite(track)) return false;
      await toggleFavorite(track);
      return true;
    }
    final existingState = _folderStates[current.id];
    if (existingState != null &&
        existingState.status == BilibiliTrackListStatus.ready &&
        existingState.tracks.any((item) => item.remote?.id == remote.id)) {
      return false;
    }
    if (_folderPending.contains(current.id)) return false;
    _folderPending.add(current.id);
    notifyListeners();
    try {
      await _withAccount(
        (api) => api.setFavorite(
          bvid: remote.id,
          folderId: current.id,
          favorite: true,
          aid: _aidByBvid[remote.id],
        ),
        retryOnAuthExpired: false,
      );
      if (_disposed) return true;
      final state = _folderStates[current.id];
      if (state != null && state.status == BilibiliTrackListStatus.ready) {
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
          _folderStates[current.id] = state.copyWith(
            tracks: List.unmodifiable(nextTracks),
          );
        }
        if (!state.hasMore) {
          _applyFolderTrackCount(current.id, nextTracks.length);
        } else if (current.trackCount != null && current.trackCount! > 0) {
          _applyFolderTrackCount(
            current.id,
            current.trackCount! + (exists ? 0 : 1),
          );
        } else if (!exists) {
          await _syncFolderCount(current.id);
        }
      } else if (current.trackCount != null && current.trackCount! > 0) {
        _applyFolderTrackCount(current.id, current.trackCount! + 1);
      } else {
        await _syncFolderCount(current.id);
      }
      return true;
    } finally {
      _folderPending.remove(current.id);
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> removeFromPlaylist(
    BilibiliFavoriteFolder folder,
    MusicTrack track,
  ) async {
    final remote = track.remote;
    if (remote == null || remote.sourceId != 'bilibili') {
      throw const MusicFeedException('UNSUPPORTED', '暂不支持该收藏夹操作');
    }
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_EXPIRED', '请先登录 B 站账号');
    }
    final current = playlistById(folder.id) ?? folder;
    if (_folderPending.contains(current.id)) return;
    _folderPending.add(current.id);
    notifyListeners();
    try {
      await _withAccount(
        (api) => api.removeFromFolder(
          folderId: current.id,
          bvid: remote.id,
          aid: _aidByBvid[remote.id],
        ),
        retryOnAuthExpired: false,
      );
      if (_disposed) return;
      final isDefault = current.id == defaultFolder?.id;
      if (isDefault) {
        _favoriteOverrides[remote.id] = false;
        _favoriteAdditions.remove(remote.id);
        _updateCachedCollected(remote.id, false);
      }
      final state = playlistTracksState(current.id);
      if (state.status == BilibiliTrackListStatus.ready) {
        final existed = state.tracks.any(
          (item) => item.remote?.id == remote.id,
        );
        final nextTracks = existed
            ? state.tracks
                  .where((item) => item.remote?.id != remote.id)
                  .toList(growable: false)
            : state.tracks;
        if (existed) {
          _folderStates[current.id] = state.copyWith(
            tracks: List.unmodifiable(nextTracks),
          );
        }
        if (!existed) {
          await _syncFolderCount(current.id);
        } else if (!state.hasMore) {
          _applyFolderTrackCount(current.id, nextTracks.length);
        } else if (current.trackCount != null && current.trackCount! > 0) {
          final count = current.trackCount! - 1;
          _applyFolderTrackCount(current.id, count < 0 ? 0 : count);
        } else {
          await _syncFolderCount(current.id);
        }
      } else if (current.trackCount != null && current.trackCount! > 0) {
        final count = current.trackCount! - 1;
        _applyFolderTrackCount(current.id, count < 0 ? 0 : count);
      } else {
        await _syncFolderCount(current.id);
      }
    } finally {
      _folderPending.remove(current.id);
      if (!_disposed) notifyListeners();
    }
  }

  Future<BilibiliFavoriteFolder> createPlaylist(String name) async {
    final title = name.trim();
    if (title.isEmpty) {
      throw const MusicFeedException('BAD_RESPONSE', '请输入收藏夹名称');
    }
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_EXPIRED', '请先登录 B 站账号');
    }
    final folder = await _withAccount(
      (api) => api.createFolder(title),
      retryOnAuthExpired: false,
    );
    if (_disposed) return folder;
    _folders = List.unmodifiable(_sortFolders([..._folders, folder]));
    notifyListeners();
    return folder;
  }

  void _updateCachedCollected(String trackId, bool collected) {
    for (final entry in _folderStates.entries.toList()) {
      final state = entry.value;
      if (state.status != BilibiliTrackListStatus.ready) continue;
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
        _folderStates[entry.key] = state.copyWith(
          tracks: List.unmodifiable(tracks),
        );
      }
    }
  }

  MusicTrack _toTrack(BilibiliVideo video, {bool collectedFallback = false}) {
    final aid = video.aid;
    if (aid != null && aid > 0) _aidByBvid[video.bvid] = aid;
    final collected =
        collectedFallback ||
        _favoriteOverrides[video.bvid] == true ||
        (_favoriteOverrides[video.bvid] == null &&
            favoritesState.status == BilibiliTrackListStatus.ready &&
            favoritesState.tracks.any((item) => item.remote?.id == video.bvid));
    return MusicTrack(
      title: video.title,
      artist: video.artist,
      source: 'B 站',
      duration: video.duration,
      cover: video.coverUrl,
      coverHeaders: bilibiliCoverHeaders,
      remote: RemoteMusicInfo(
        id: video.bvid,
        sourceId: 'bilibili',
        streamUrl: '',
        collected: collected,
      ),
    );
  }

  Future<T> _withAccount<T>(
    Future<T> Function(BilibiliAccountApi api) action, {
    bool retryOnAuthExpired = true,
  }) async {
    if (!isLoggedIn) {
      throw const MusicFeedException('AUTH_EXPIRED', '请先登录 B 站账号');
    }
    var credential = BilibiliCredential.tryParse(
      platformLogin.credentialFor(bilibiliAccountProviderId),
    );
    if (credential == null || !credential.isComplete) {
      throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    if (credential.mid.trim().isEmpty) {
      credential = await _refreshCredential();
    }
    final api = BilibiliAccountApi(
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
      return action(
        BilibiliAccountApi(transport: _transport, credential: next),
      );
    }
  }

  Future<BilibiliCredential> _refreshCredential() async {
    PlatformLoginAccount refreshed;
    try {
      refreshed = await platformLogin.refreshProfile(
        bilibiliAccountProviderId,
        forceRefresh: true,
      );
    } on PlatformLoginException catch (error) {
      if (error.code == 'NETWORK' || error.code == 'TIMEOUT') {
        throw MusicFeedException('NETWORK', error.message);
      }
      if (error.code == 'UPSTREAM') {
        throw const MusicFeedException('UPSTREAM', 'B 站暂时不可用，请稍后重试');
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
    final next = BilibiliCredential.tryParse(refreshed.credential);
    if (next == null || !next.isComplete) {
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

/// 把 B 站账号库控制器提供给全屏播放页、音乐首页与更多面板。
class BilibiliAccountLibraryScope
    extends InheritedNotifier<BilibiliAccountLibraryController> {
  const BilibiliAccountLibraryScope({
    super.key,
    required BilibiliAccountLibraryController controller,
    required super.child,
  }) : super(notifier: controller);

  static BilibiliAccountLibraryController? maybeOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<BilibiliAccountLibraryScope>()
          ?.notifier;

  static BilibiliAccountLibraryController? read(BuildContext context) => context
      .getInheritedWidgetOfExactType<BilibiliAccountLibraryScope>()
      ?.notifier;
}
