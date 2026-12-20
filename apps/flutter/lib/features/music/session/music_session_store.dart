import 'dart:convert';

import '../../../capabilities/files/app_files.dart';
import 'music_track.dart';

/// 全局音乐会话快照：重启后恢复上次队列与播放位置（暂停态）。
class MusicSessionSnapshot {
  const MusicSessionSnapshot({
    required this.queue,
    required this.index,
    required this.position,
    required this.speed,
    required this.repeatMode,
    required this.shuffle,
    this.originalQueue,
    this.originalIndex,
  });

  final List<MusicTrack> queue;
  final int index;
  final Duration position;
  final double speed;
  final MusicRepeatMode repeatMode;
  final bool shuffle;

  /// 开启随机前的原队列顺序；关闭随机时恢复。
  final List<MusicTrack>? originalQueue;
  final int? originalIndex;

  Map<String, dynamic> toJson() => {
    'queue': queue.map((track) => track.toJson()).toList(),
    'index': index,
    'positionMs': position.inMilliseconds,
    'speed': speed,
    'repeat': repeatMode.name,
    'shuffle': shuffle,
    if (originalQueue != null)
      'originalQueue': originalQueue!.map((track) => track.toJson()).toList(),
    if (originalIndex != null) 'originalIndex': originalIndex,
  };

  static MusicSessionSnapshot? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final rawQueue = raw['queue'];
    if (rawQueue is! List || rawQueue.isEmpty) return null;
    final queue = <MusicTrack>[];
    for (final item in rawQueue) {
      if (item is! Map) continue;
      try {
        queue.add(MusicTrack.fromJson(item.cast<String, dynamic>()));
      } catch (_) {
        // 跳过损坏曲目
      }
    }
    if (queue.isEmpty) return null;
    final rawIndex = raw['index'];
    final index = rawIndex is num ? rawIndex.toInt() : 0;
    final rawPosition = raw['positionMs'];
    final positionMs = rawPosition is num && rawPosition > 0
        ? rawPosition.toInt()
        : 0;
    final rawSpeed = raw['speed'];
    final speed = rawSpeed is num
        ? rawSpeed.toDouble().clamp(0.5, 2.0).toDouble()
        : 1.0;
    final repeat = MusicRepeatMode.values.firstWhere(
      (value) => value.name == raw['repeat'],
      orElse: () => MusicRepeatMode.off,
    );
    List<MusicTrack>? originalQueue;
    final rawOriginal = raw['originalQueue'];
    if (rawOriginal is List) {
      final parsed = <MusicTrack>[];
      for (final item in rawOriginal) {
        if (item is! Map) continue;
        try {
          parsed.add(MusicTrack.fromJson(item.cast<String, dynamic>()));
        } catch (_) {
          // 跳过损坏曲目
        }
      }
      if (parsed.isNotEmpty) originalQueue = parsed;
    }
    final rawOriginalIndex = raw['originalIndex'];
    return MusicSessionSnapshot(
      queue: List.unmodifiable(queue),
      index: index < 0 ? 0 : (index >= queue.length ? queue.length - 1 : index),
      position: Duration(milliseconds: positionMs),
      speed: speed,
      repeatMode: repeat,
      shuffle: raw['shuffle'] == true,
      originalQueue: originalQueue == null
          ? null
          : List.unmodifiable(originalQueue),
      originalIndex: rawOriginalIndex is num ? rawOriginalIndex.toInt() : null,
    );
  }
}

/// 会话快照存储。
abstract interface class MusicSessionStore {
  Future<MusicSessionSnapshot?> load();

  Future<void> save(MusicSessionSnapshot snapshot);

  Future<void> clear();
}

/// `<support>/music-session.json`：只保存在本机，读写失败静默降级。
class JsonMusicSessionStore implements MusicSessionStore {
  JsonMusicSessionStore({AppFiles? files}) : _files = files ?? createAppFiles();

  final AppFiles _files;
  String? _path;

  Future<String> _filePath() async =>
      _path ??= '${await _files.supportDir()}/music-session.json';

  @override
  Future<MusicSessionSnapshot?> load() async {
    try {
      final raw = await _files.readText(await _filePath());
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return MusicSessionSnapshot.tryParse(decoded);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(MusicSessionSnapshot snapshot) async {
    try {
      await _files.writeText(await _filePath(), jsonEncode(snapshot.toJson()));
    } catch (_) {
      // 写失败不影响播放
    }
  }

  @override
  Future<void> clear() async {
    try {
      await _files.writeText(await _filePath(), '');
    } catch (_) {
      // 清空失败时下次启动会读到旧会话，但不影响当前播放
    }
  }
}

/// 测试 / 无文件系统环境使用的内存实现。
class MemoryMusicSessionStore implements MusicSessionStore {
  MusicSessionSnapshot? snapshot;

  @override
  Future<MusicSessionSnapshot?> load() async => snapshot;

  @override
  Future<void> save(MusicSessionSnapshot snapshot) async {
    this.snapshot = snapshot;
  }

  @override
  Future<void> clear() async {
    snapshot = null;
  }
}
