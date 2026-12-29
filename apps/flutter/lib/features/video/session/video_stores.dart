import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../capabilities/files/app_files.dart';
import 'video_models.dart';

/// 视频偏好落盘接口（皮肤 / 来源 / 倍速 / 画幅 / 定时关闭）。
abstract interface class VideoPrefsSink {
  Future<VideoPrefs> load();
  Future<void> save(VideoPrefs prefs);
}

/// `<support>/video-feed.json`
class JsonVideoPrefsSink implements VideoPrefsSink {
  JsonVideoPrefsSink(this.files);

  final AppFiles files;
  String? _path;

  Future<String> _filePath() async =>
      _path ??= '${await files.supportDir()}/video-feed.json';

  @override
  Future<VideoPrefs> load() async {
    try {
      final raw = await files.readText(await _filePath());
      if (raw == null || raw.isEmpty) return const VideoPrefs();
      return VideoPrefs.fromJson(jsonDecode(raw));
    } catch (_) {
      return const VideoPrefs();
    }
  }

  @override
  Future<void> save(VideoPrefs prefs) async {
    try {
      await files.writeText(await _filePath(), jsonEncode(prefs.toJson()));
    } catch (_) {
      // 写失败不影响本次使用
    }
  }
}

class MemoryVideoPrefsSink implements VideoPrefsSink {
  MemoryVideoPrefsSink([this.prefs = const VideoPrefs()]);

  VideoPrefs prefs;

  @override
  Future<VideoPrefs> load() async => prefs;

  @override
  Future<void> save(VideoPrefs prefs) async {
    this.prefs = prefs;
  }
}

/// 收藏 / 最近播放落盘接口。
abstract interface class VideoCollectionSink {
  Future<VideoCollection> load();
  Future<void> save(VideoCollection collection);
}

/// `<support>/video-collection.json`
class JsonVideoCollectionSink implements VideoCollectionSink {
  JsonVideoCollectionSink(this.files);

  static const int recentLimit = 200;

  final AppFiles files;
  String? _path;

  Future<String> _filePath() async =>
      _path ??= '${await files.supportDir()}/video-collection.json';

  @override
  Future<VideoCollection> load() async {
    try {
      final raw = await files.readText(await _filePath());
      if (raw == null || raw.isEmpty) return const VideoCollection();
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const VideoCollection();
      return VideoCollection(
        favorites: _parseList(decoded['favorites']),
        recent: _parseList(decoded['recent']),
      );
    } catch (_) {
      return const VideoCollection();
    }
  }

  List<VideoCollectionEntry> _parseList(Object? raw) {
    final result = <VideoCollectionEntry>[];
    if (raw is! List) return result;
    final seen = <String>{};
    for (final item in raw) {
      final entry = VideoCollectionEntry.tryParse(item);
      if (entry == null || !seen.add(entry.id)) continue;
      result.add(entry);
    }
    return result;
  }

  @override
  Future<void> save(VideoCollection collection) async {
    try {
      await files.writeText(
        await _filePath(),
        jsonEncode({
          'version': 1,
          'favorites': [
            for (final entry in collection.favorites) entry.toJson(),
          ],
          'recent': [
            for (final entry in collection.recent.take(recentLimit))
              entry.toJson(),
          ],
        }),
      );
    } catch (_) {
      // 写失败不影响本次使用
    }
  }
}

class MemoryVideoCollectionSink implements VideoCollectionSink {
  MemoryVideoCollectionSink([this.collection = const VideoCollection()]);

  VideoCollection collection;

  @override
  Future<VideoCollection> load() async => collection;

  @override
  Future<void> save(VideoCollection collection) async {
    this.collection = collection;
  }
}

/// 收藏 / 最近播放的内存态封装：串行写盘，避免连续操作互相覆盖。
class VideoCollectionStore extends ChangeNotifier {
  VideoCollectionStore({required this.sink});

  final VideoCollectionSink sink;
  VideoCollection _collection = const VideoCollection();
  Future<void> _pending = Future<void>.value();
  bool _loaded = false;
  bool _disposed = false;

  VideoCollection get collection => _collection;
  List<VideoCollectionEntry> get favorites => _collection.favorites;
  List<VideoCollectionEntry> get recent => _collection.recent;

  bool isFavorite(String id) => _collection.isFavorite(id);

  Future<void> load() async {
    if (_loaded || _disposed) return;
    _collection = await sink.load();
    _loaded = true;
    if (!_disposed) notifyListeners();
  }

  /// 收藏 / 取消收藏；返回收藏后是否为已收藏。
  Future<bool> toggleFavorite(VideoSeries series) async {
    if (_disposed) return false;
    final favorites = List<VideoCollectionEntry>.of(_collection.favorites);
    final index = favorites.indexWhere((entry) => entry.id == series.id);
    final added = index < 0;
    if (added) {
      favorites.insert(0, VideoCollectionEntry.fromSeries(series));
    } else {
      favorites.removeAt(index);
    }
    _collection = _collection.copyWith(favorites: favorites);
    notifyListeners();
    _persist();
    return added;
  }

  /// 播放开始时写入最近播放（同一部剧只留一条并置顶）。
  Future<void> markPlayed(
    VideoSeries series, {
    int episodeIndex = 0,
    Duration position = Duration.zero,
  }) async {
    if (_disposed) return;
    final recent = List<VideoCollectionEntry>.of(_collection.recent);
    recent.removeWhere((entry) => entry.id == series.id);
    recent.insert(
      0,
      VideoCollectionEntry.fromSeries(
        series,
        position: position,
        episodeIndex: episodeIndex,
      ),
    );
    while (recent.length > JsonVideoCollectionSink.recentLimit) {
      recent.removeLast();
    }
    _collection = _collection.copyWith(recent: recent);
    notifyListeners();
    _persist();
  }

  /// 播放中周期性更新进度，不改变顺序。
  Future<void> updateProgress(
    VideoSeries series, {
    required Duration position,
    int episodeIndex = 0,
  }) async {
    if (_disposed) return;
    final recent = List<VideoCollectionEntry>.of(_collection.recent);
    final index = recent.indexWhere((entry) => entry.id == series.id);
    if (index < 0) return;
    recent[index] = recent[index].copyWith(
      position: position,
      episodeIndex: episodeIndex,
      updatedAt: DateTime.now(),
    );
    _collection = _collection.copyWith(recent: recent);
    notifyListeners();
    _persist();
  }

  Future<void> removeRecent(String id) async {
    if (_disposed) return;
    final recent = [
      for (final entry in _collection.recent)
        if (entry.id != id) entry,
    ];
    if (recent.length == _collection.recent.length) return;
    _collection = _collection.copyWith(recent: recent);
    notifyListeners();
    _persist();
  }

  Future<void> clearRecent() async {
    if (_disposed || _collection.recent.isEmpty) return;
    _collection = _collection.copyWith(recent: const []);
    notifyListeners();
    _persist();
  }

  void _persist() {
    final snapshot = _collection;
    _pending = _pending
        .then((_) => sink.save(snapshot))
        .catchError((Object _) {});
  }

  Future<void> flush() => _pending;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
