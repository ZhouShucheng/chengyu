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

/// 播放标记落盘接口（按 `<剧 id>#<集下标>` 存储时间点标记）。
abstract interface class VideoBookmarksSink {
  Future<Map<String, List<VideoBookmark>>> load();
  Future<void> save(Map<String, List<VideoBookmark>> items);
}

/// `<support>/video-bookmarks.json`
class JsonVideoBookmarksSink implements VideoBookmarksSink {
  JsonVideoBookmarksSink(this.files);

  static const int keyLimit = 300;
  static const int perVideoLimit = 50;

  final AppFiles files;
  String? _path;

  Future<String> _filePath() async =>
      _path ??= '${await files.supportDir()}/video-bookmarks.json';

  @override
  Future<Map<String, List<VideoBookmark>>> load() async {
    try {
      final raw = await files.readText(await _filePath());
      if (raw == null || raw.isEmpty) return <String, List<VideoBookmark>>{};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, List<VideoBookmark>>{};
      final rawItems = decoded['items'];
      if (rawItems is! Map) return <String, List<VideoBookmark>>{};
      final result = <String, List<VideoBookmark>>{};
      for (final entry in rawItems.entries) {
        final key = '${entry.key}'.trim();
        if (key.isEmpty || entry.value is! List) continue;
        final parsed = <VideoBookmark>[];
        final seen = <String>{};
        for (final item in entry.value as List) {
          final bookmark = VideoBookmark.tryParse(item);
          if (bookmark == null || !seen.add(bookmark.id)) continue;
          parsed.add(bookmark);
        }
        if (parsed.isNotEmpty) {
          parsed.sort((a, b) => a.position.compareTo(b.position));
          result[key] = parsed;
        }
      }
      return result;
    } catch (_) {
      return <String, List<VideoBookmark>>{};
    }
  }

  @override
  Future<void> save(Map<String, List<VideoBookmark>> items) async {
    try {
      final serialized = <String, Object?>{};
      for (final entry in items.entries.take(keyLimit)) {
        if (entry.value.isEmpty) continue;
        serialized[entry.key] = [
          for (final bookmark in entry.value.take(perVideoLimit))
            bookmark.toJson(),
        ];
      }
      await files.writeText(
        await _filePath(),
        jsonEncode({'version': 1, 'items': serialized}),
      );
    } catch (_) {
      // 写失败不影响播放
    }
  }
}

class MemoryVideoBookmarksSink implements VideoBookmarksSink {
  MemoryVideoBookmarksSink([Map<String, List<VideoBookmark>>? initial])
    : items = initial ?? <String, List<VideoBookmark>>{};

  Map<String, List<VideoBookmark>> items;

  @override
  Future<Map<String, List<VideoBookmark>>> load() async => {
    for (final entry in items.entries)
      entry.key: List<VideoBookmark>.of(entry.value),
  };

  @override
  Future<void> save(Map<String, List<VideoBookmark>> next) async {
    items = {
      for (final entry in next.entries)
        entry.key: List<VideoBookmark>.of(entry.value),
    };
  }
}

/// 播放标记内存态封装：按时间升序排列并串行落盘。
class VideoBookmarksStore extends ChangeNotifier {
  VideoBookmarksStore({required this.sink});

  final VideoBookmarksSink sink;
  final Map<String, List<VideoBookmark>> _items =
      <String, List<VideoBookmark>>{};
  Future<void> _pending = Future<void>.value();
  bool _loaded = false;
  bool _disposed = false;
  int _sequence = 0;

  Future<void> load() async {
    if (_loaded || _disposed) return;
    final loaded = await sink.load();
    if (_disposed) return;
    _items
      ..clear()
      ..addAll(loaded);
    _loaded = true;
    notifyListeners();
  }

  List<VideoBookmark> listFor(String key) {
    final list = _items[key];
    if (list == null || list.isEmpty) return const <VideoBookmark>[];
    return List<VideoBookmark>.unmodifiable(list);
  }

  Future<VideoBookmark> add(
    String key,
    Duration position, {
    String? label,
  }) async {
    final safePos = position.isNegative ? Duration.zero : position;
    final cleanLabel = (label ?? '').trim();
    final now = DateTime.now();
    _sequence += 1;
    final bookmark = VideoBookmark(
      id: '${now.microsecondsSinceEpoch}-$_sequence',
      position: safePos,
      label: cleanLabel.isEmpty
          ? '标记 ${formatVideoClock(safePos)}'
          : cleanLabel,
      createdAt: now,
    );
    if (_disposed) return bookmark;
    final current = List<VideoBookmark>.of(_items[key] ?? const []);
    current.add(bookmark);
    current.sort((a, b) => a.position.compareTo(b.position));
    while (current.length > JsonVideoBookmarksSink.perVideoLimit) {
      current.removeLast();
    }
    _items[key] = current;
    while (_items.length > JsonVideoBookmarksSink.keyLimit) {
      _items.remove(_items.keys.first);
    }
    notifyListeners();
    _persist();
    return bookmark;
  }

  Future<void> rename(String key, String id, String label) async {
    if (_disposed) return;
    final clean = label.trim();
    if (clean.isEmpty) return;
    final current = _items[key];
    if (current == null) return;
    final index = current.indexWhere((item) => item.id == id);
    if (index < 0 || current[index].label == clean) return;
    final next = List<VideoBookmark>.of(current);
    next[index] = next[index].copyWith(label: clean);
    _items[key] = next;
    notifyListeners();
    _persist();
  }

  Future<void> remove(String key, String id) async {
    if (_disposed) return;
    final current = _items[key];
    if (current == null) return;
    final next = [
      for (final item in current)
        if (item.id != id) item,
    ];
    if (next.length == current.length) return;
    if (next.isEmpty) {
      _items.remove(key);
    } else {
      _items[key] = next;
    }
    notifyListeners();
    _persist();
  }

  void _persist() {
    final snapshot = <String, List<VideoBookmark>>{
      for (final entry in _items.entries)
        entry.key: List<VideoBookmark>.of(entry.value),
    };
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
