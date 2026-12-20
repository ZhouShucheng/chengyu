import 'dart:convert';

import '../../../capabilities/files/app_files.dart';
import 'music_track.dart';

/// 最近播放记录存储：按播放时间倒序保存最近成功播放的曲目。
abstract interface class MusicRecentStore {
  Future<List<MusicTrack>> load();

  Future<void> save(List<MusicTrack> tracks);
}

/// `<support>/music-recent.json`：只保存在本机，读写失败静默降级。
class JsonMusicRecentStore implements MusicRecentStore {
  JsonMusicRecentStore({AppFiles? files}) : _files = files ?? createAppFiles();

  final AppFiles _files;
  String? _path;

  Future<String> _filePath() async =>
      _path ??= '${await _files.supportDir()}/music-recent.json';

  @override
  Future<List<MusicTrack>> load() async {
    final tracks = <MusicTrack>[];
    try {
      final raw = await _files.readText(await _filePath());
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      for (final item in decoded) {
        if (item is! Map) continue;
        try {
          tracks.add(MusicTrack.fromJson(item.cast<String, dynamic>()));
        } catch (_) {
          // 跳过损坏曲目
        }
      }
    } catch (_) {
      return const [];
    }
    return tracks;
  }

  @override
  Future<void> save(List<MusicTrack> tracks) async {
    try {
      final payload = [for (final track in tracks) track.toJson()];
      await _files.writeText(await _filePath(), jsonEncode(payload));
    } catch (_) {
      // 写失败不影响播放
    }
  }
}

/// 测试 / 无文件系统环境使用的内存实现。
class MemoryMusicRecentStore implements MusicRecentStore {
  List<MusicTrack> tracks = [];

  @override
  Future<List<MusicTrack>> load() async => List<MusicTrack>.of(tracks);

  @override
  Future<void> save(List<MusicTrack> tracks) async {
    this.tracks = List<MusicTrack>.of(tracks);
  }
}
