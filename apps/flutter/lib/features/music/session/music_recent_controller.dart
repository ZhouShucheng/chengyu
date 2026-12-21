import 'dart:async';

import 'package:flutter/foundation.dart';

import 'music_recent_store.dart';
import 'music_track.dart';

const _maxRecentTracks = 100;

/// 最近播放记录：普通播放器与推荐流播放器共享同一份列表与持久化。
///
/// 两个播放器会话共用同一个控制器，避免各自维护内存列表后互相覆盖
/// `music-recent.json`；只记录成功开始播放的本地 / 已下载曲目。
class MusicRecentController extends ChangeNotifier {
  MusicRecentController({MusicRecentStore? store})
    : _store = store ?? MemoryMusicRecentStore();

  final MusicRecentStore _store;
  final List<MusicTrack> _tracks = [];
  bool _loaded = false;
  bool _disposed = false;
  Future<void>? _loading;
  Future<void> _ioChain = Future<void>.value();

  bool get loaded => _loaded;

  /// 最近成功播放过的曲目（最新在前，最多 100 首）。
  List<MusicTrack> get tracks => List.unmodifiable(_tracks);

  Future<void> ensureLoaded() {
    if (_loaded) return Future.value();
    final pending = _loading;
    if (pending != null) return pending;
    final future = () async {
      List<MusicTrack> loaded;
      try {
        loaded = await _store.load();
      } catch (_) {
        loaded = const [];
      }
      if (_disposed) return;
      _tracks
        ..clear()
        ..addAll(loaded.take(_maxRecentTracks));
      _loaded = true;
      _loading = null;
      notifyListeners();
    }();
    _loading = future;
    return future;
  }

  Future<void> record(MusicTrack track) async {
    if (track.isRemote || _disposed) return;
    await ensureLoaded();
    if (_disposed) return;
    _tracks.removeWhere((item) => item.progressKey == track.progressKey);
    _tracks.insert(0, track);
    if (_tracks.length > _maxRecentTracks) {
      _tracks.removeRange(_maxRecentTracks, _tracks.length);
    }
    notifyListeners();
    _enqueueSave();
  }

  Future<void> clear() async {
    await ensureLoaded();
    if (_disposed) return;
    _tracks.clear();
    notifyListeners();
    _enqueueSave();
  }

  void _enqueueSave() {
    final snapshot = List<MusicTrack>.of(_tracks);
    _ioChain = _ioChain
        .then((_) async {
          try {
            await _store.save(snapshot);
          } catch (_) {
            // 忽略单次写入失败
          }
        })
        .catchError((_) {});
  }

  Future<void> flush() => _ioChain;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
