import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../capabilities/music_feed/sources/local/local_recommender.dart';
import 'music_taste_store.dart';
import 'music_track.dart';

/// 本地收藏、歌单与播放统计控制器：为本地推荐提供口味信号并持久化到本机。
class MusicTasteController extends ChangeNotifier {
  MusicTasteController({MusicTasteStore? store, DateTime Function()? now})
    : _store = store ?? MemoryMusicTasteStore(),
      _now = now ?? DateTime.now;

  final MusicTasteStore _store;
  final DateTime Function() _now;

  List<MusicTrack> _favorites = const [];
  List<MusicPlaylist> _playlists = const [];
  Map<String, MusicTrackTasteStats> _stats = const {};
  bool _loaded = false;
  bool _disposed = false;
  Future<void>? _loading;
  Future<void> _ioChain = Future<void>.value();

  bool get loaded => _loaded;

  List<MusicTrack> get favorites => List.unmodifiable(_favorites);

  List<MusicPlaylist> get playlists => List.unmodifiable(_playlists);

  MusicTrackTasteStats statsFor(String key) =>
      _stats[key] ?? const MusicTrackTasteStats();

  bool isFavorite(String key) =>
      _favorites.any((track) => track.progressKey == key);

  bool isDisliked(String key) => statsFor(key).disliked;

  MusicPlaylist? playlistById(String id) {
    for (final playlist in _playlists) {
      if (playlist.id == id) return playlist;
    }
    return null;
  }

  bool playlistContains(String playlistId, String key) {
    final playlist = playlistById(playlistId);
    if (playlist == null) return false;
    return playlist.tracks.any((track) => track.progressKey == key);
  }

  Future<void> ensureLoaded() {
    if (_loaded) return Future.value();
    final pending = _loading;
    if (pending != null) return pending;
    final future = () async {
      MusicTasteData data;
      try {
        data = await _store.load();
      } catch (_) {
        data = const MusicTasteData();
      }
      if (_disposed) return;
      _favorites = List.unmodifiable(data.favorites);
      _playlists = List.unmodifiable(data.playlists);
      _stats = Map.unmodifiable(data.stats);
      _loaded = true;
      _loading = null;
      _notify();
    }();
    _loading = future;
    return future;
  }

  Future<void> toggleFavorite(MusicTrack track) async {
    if (track.isRemote || _disposed) return;
    await ensureLoaded();
    if (_disposed) return;
    final key = track.progressKey;
    if (isFavorite(key)) {
      _favorites = List.unmodifiable(
        _favorites.where((item) => item.progressKey != key),
      );
    } else {
      _favorites = List.unmodifiable([
        track,
        ..._favorites.where((item) => item.progressKey != key),
      ]);
    }
    _notify();
    await _persist();
  }

  Future<MusicPlaylist> createPlaylist(String name) async {
    await ensureLoaded();
    final trimmed = name.trim();
    final safeName = trimmed.isEmpty ? '新建歌单' : trimmed;
    final stamp = _now().microsecondsSinceEpoch;
    var id = 'playlist-$stamp';
    var suffix = 1;
    while (playlistById(id) != null) {
      suffix += 1;
      id = 'playlist-$stamp-$suffix';
    }
    final playlist = MusicPlaylist(id: id, name: safeName, createdAt: _now());
    _playlists = List.unmodifiable([..._playlists, playlist]);
    _notify();
    await _persist();
    return playlist;
  }

  Future<bool> addToPlaylist(String playlistId, MusicTrack track) async {
    if (track.isRemote || _disposed) return false;
    await ensureLoaded();
    if (_disposed) return false;
    final index = _playlists.indexWhere((item) => item.id == playlistId);
    if (index < 0) return false;
    final playlist = _playlists[index];
    if (playlist.tracks.any((item) => item.progressKey == track.progressKey)) {
      return false;
    }
    final updated = playlist.copyWith(
      tracks: List.unmodifiable([...playlist.tracks, track]),
    );
    final next = List<MusicPlaylist>.of(_playlists);
    next[index] = updated;
    _playlists = List.unmodifiable(next);
    _notify();
    await _persist();
    return true;
  }

  Future<void> removeFromPlaylist(String playlistId, String trackKey) async {
    await ensureLoaded();
    if (_disposed) return;
    final index = _playlists.indexWhere((item) => item.id == playlistId);
    if (index < 0) return;
    final playlist = _playlists[index];
    final remaining = playlist.tracks
        .where((track) => track.progressKey != trackKey)
        .toList();
    if (remaining.length == playlist.tracks.length) return;
    final next = List<MusicPlaylist>.of(_playlists);
    next[index] = playlist.copyWith(tracks: List.unmodifiable(remaining));
    _playlists = List.unmodifiable(next);
    _notify();
    await _persist();
  }

  Future<void> deletePlaylist(String playlistId) async {
    await ensureLoaded();
    if (_disposed) return;
    final next = _playlists
        .where((item) => item.id != playlistId)
        .toList(growable: false);
    if (next.length == _playlists.length) return;
    _playlists = List.unmodifiable(next);
    _notify();
    await _persist();
  }

  Future<void> toggleDisliked(MusicTrack track) async {
    if (track.isRemote || _disposed) return;
    await ensureLoaded();
    if (_disposed) return;
    final key = track.progressKey;
    final current = statsFor(key);
    _stats = Map.unmodifiable({
      ..._stats,
      key: current.copyWith(disliked: !current.disliked),
    });
    _notify();
    await _persist();
  }

  Future<void> recordPlayStart(MusicTrack track) async {
    if (track.isRemote || _disposed) return;
    await ensureLoaded();
    if (_disposed) return;
    final key = track.progressKey;
    final current = statsFor(key);
    _stats = Map.unmodifiable({
      ..._stats,
      key: current.copyWith(
        playCount: current.playCount + 1,
        lastPlayedAt: _now(),
      ),
    });
    _notify();
    await _persist();
  }

  Future<void> recordCompleted(MusicTrack track) async {
    if (track.isRemote || _disposed) return;
    await ensureLoaded();
    if (_disposed) return;
    final key = track.progressKey;
    final current = statsFor(key);
    _stats = Map.unmodifiable({
      ..._stats,
      key: current.copyWith(completedCount: current.completedCount + 1),
    });
    _notify();
    await _persist();
  }

  Future<void> recordSkip(MusicTrack track) async {
    if (track.isRemote || _disposed) return;
    await ensureLoaded();
    if (_disposed) return;
    final key = track.progressKey;
    final current = statsFor(key);
    _stats = Map.unmodifiable({
      ..._stats,
      key: current.copyWith(
        skipCount: current.skipCount + 1,
        lastSkippedAt: _now(),
      ),
    });
    _notify();
    await _persist();
  }

  /// 汇总给本地推荐引擎的信号。
  Map<String, LocalTrackTaste> recommendationSignals() {
    final favoriteKeys = {for (final track in _favorites) track.progressKey};
    final playlistAdds = <String, int>{};
    for (final playlist in _playlists) {
      final seen = <String>{};
      for (final track in playlist.tracks) {
        if (seen.add(track.progressKey)) {
          playlistAdds.update(
            track.progressKey,
            (value) => value + 1,
            ifAbsent: () => 1,
          );
        }
      }
    }
    final keys = <String>{
      ...favoriteKeys,
      ...playlistAdds.keys,
      ..._stats.keys,
    };
    return {
      for (final key in keys)
        key: LocalTrackTaste(
          favorite: favoriteKeys.contains(key),
          playlistAdds: playlistAdds[key] ?? 0,
          playCount: statsFor(key).playCount,
          completedCount: statsFor(key).completedCount,
          skipCount: statsFor(key).skipCount,
          lastPlayedAt: statsFor(key).lastPlayedAt,
          lastSkippedAt: statsFor(key).lastSkippedAt,
          disliked: statsFor(key).disliked,
        ),
    };
  }

  Future<void> _persist() {
    final data = MusicTasteData(
      favorites: List.of(_favorites),
      playlists: List.of(_playlists),
      stats: Map.of(_stats),
    );
    _ioChain = _ioChain
        .then((_) async {
          try {
            await _store.save(data);
          } catch (_) {
            // 忽略单次写入失败
          }
        })
        .catchError((_) {});
    return _ioChain;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
