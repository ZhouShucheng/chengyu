import 'dart:async';
import 'dart:convert';

import '../../../capabilities/files/app_files.dart';

/// 音乐播放进度存储：按曲目来源 key（file:/contentUri:）保存位置。
abstract interface class MusicProgressStore {
  Future<Duration?> load(String key);

  Future<void> save(String key, Duration position, Duration duration);

  Future<void> clear(String key);
}

/// `<support>/music-progress.json`：只保存在本机，读写失败静默降级。
class JsonMusicProgressStore implements MusicProgressStore {
  JsonMusicProgressStore({AppFiles? files})
    : _files = files ?? createAppFiles();

  final AppFiles _files;
  Map<String, _MusicProgressRecord>? _cache;
  Future<void>? _loading;

  Future<Map<String, _MusicProgressRecord>> _read() async {
    final cached = _cache;
    if (cached != null) return cached;
    final pending = _loading;
    if (pending != null) {
      await pending;
      return _cache ?? {};
    }
    final completer = Completer<void>();
    _loading = completer.future;
    try {
      final map = <String, _MusicProgressRecord>{};
      try {
        final dir = await _files.supportDir();
        final raw = await _files.readText('$dir/music-progress.json');
        if (raw != null && raw.isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is Map) {
            for (final entry in decoded.entries) {
              final record = _MusicProgressRecord.tryParse(entry.value);
              if (record != null) map['${entry.key}'] = record;
            }
          }
        }
      } catch (_) {
        // 损坏或平台不可用时当作没有记录
      }
      _cache = map;
      return map;
    } finally {
      _loading = null;
      completer.complete();
    }
  }

  Future<void> _write() async {
    final map = _cache;
    if (map == null) return;
    try {
      final dir = await _files.supportDir();
      final payload = <String, Object?>{
        for (final entry in map.entries) entry.key: entry.value.toJson(),
      };
      await _files.writeText('$dir/music-progress.json', jsonEncode(payload));
    } catch (_) {
      // 写失败不影响播放
    }
  }

  @override
  Future<Duration?> load(String key) async {
    final map = await _read();
    final record = map[key];
    if (record == null || record.positionMs <= 0) return null;
    return Duration(milliseconds: record.positionMs);
  }

  @override
  Future<void> save(String key, Duration position, Duration duration) async {
    if (duration <= Duration.zero) return;
    final map = await _read();
    map[key] = _MusicProgressRecord(
      positionMs: position.inMilliseconds,
      durationMs: duration.inMilliseconds,
    );
    await _write();
  }

  @override
  Future<void> clear(String key) async {
    final map = await _read();
    if (map.remove(key) == null) return;
    await _write();
  }
}

class _MusicProgressRecord {
  const _MusicProgressRecord({
    required this.positionMs,
    required this.durationMs,
  });

  final int positionMs;
  final int durationMs;

  Map<String, Object?> toJson() => {
    'positionMs': positionMs,
    'durationMs': durationMs,
  };

  static _MusicProgressRecord? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final position = raw['positionMs'];
    final duration = raw['durationMs'];
    if (position is! num || duration is! num) return null;
    return _MusicProgressRecord(
      positionMs: position.toInt(),
      durationMs: duration.toInt(),
    );
  }
}

/// 测试 / 无文件系统环境使用的内存实现。
class MemoryMusicProgressStore implements MusicProgressStore {
  final Map<String, Duration> positions = {};

  @override
  Future<Duration?> load(String key) async => positions[key];

  @override
  Future<void> save(String key, Duration position, Duration duration) async {
    positions[key] = position;
  }

  @override
  Future<void> clear(String key) async {
    positions.remove(key);
  }
}
