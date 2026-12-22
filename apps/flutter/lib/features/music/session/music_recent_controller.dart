import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../settings/media_settings.dart';
import 'music_recent_store.dart';
import 'music_track.dart';

/// 最近播放记录：普通播放器与推荐流播放器共享同一份列表与持久化。
///
/// 两个播放器会话共用同一个控制器，避免各自维护内存列表后互相覆盖
/// 存储；记录所有成功开始播放的本地 / 已下载 / 在线曲目，数量上限读取
/// 音乐设置（默认 500，0 表示关闭记录）。
class MusicRecentController extends ChangeNotifier {
  MusicRecentController({
    MusicRecentStore? store,
    int limit = 500,
    MediaSettingsStore? settings,
  }) : _store = store ?? MemoryMusicRecentStore(),
       _settings = settings,
       _limit = (settings?.settings.recentLimit ?? limit).clamp(0, 9999) {
    _settings?.addListener(_onSettingsChanged);
  }

  final MusicRecentStore _store;
  final MediaSettingsStore? _settings;
  final List<MusicTrack> _tracks = [];
  int _limit;
  bool _loaded = false;
  bool _disposed = false;
  Future<void>? _loading;
  Future<void> _ioChain = Future<void>.value();

  bool get loaded => _loaded;

  int get limit => _limit;

  /// 最近成功播放过的曲目（最新在前，最多 [limit] 首）。
  List<MusicTrack> get tracks => List.unmodifiable(_tracks);

  void _onSettingsChanged() {
    if (_disposed || _settings == null) return;
    unawaited(setLimit(_settings.settings.recentLimit));
  }

  /// 更新最近播放上限；调小后立即截断最旧记录并持久化。
  Future<void> setLimit(int value) async {
    final next = value.clamp(0, 9999);
    if (next == _limit) return;
    _limit = next;
    if (_tracks.length > _limit) {
      _tracks.removeRange(_limit, _tracks.length);
      notifyListeners();
      _enqueueSave();
    }
  }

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
        ..addAll(loaded.take(_limit));
      _loaded = true;
      _loading = null;
      notifyListeners();
    }();
    _loading = future;
    return future;
  }

  Future<void> record(MusicTrack track) async {
    if (_disposed) return;
    await ensureLoaded();
    if (_disposed) return;
    if (_limit <= 0) return;
    _tracks.removeWhere((item) => item.progressKey == track.progressKey);
    _tracks.insert(0, track);
    if (_tracks.length > _limit) {
      _tracks.removeRange(_limit, _tracks.length);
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
    _settings?.removeListener(_onSettingsChanged);
    super.dispose();
  }
}
