import 'dart:convert';

import '../../../capabilities/files/app_files.dart';
import 'music_track.dart';

/// 本地歌单：只保存曲目快照，文件被移动 / 删除时仍可展示并在播放时提示缺失。
class MusicPlaylist {
  const MusicPlaylist({
    required this.id,
    required this.name,
    required this.createdAt,
    this.tracks = const [],
  });

  final String id;
  final String name;
  final DateTime createdAt;
  final List<MusicTrack> tracks;

  MusicPlaylist copyWith({String? name, List<MusicTrack>? tracks}) =>
      MusicPlaylist(
        id: id,
        name: name ?? this.name,
        createdAt: createdAt,
        tracks: tracks ?? this.tracks,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'createdAt': createdAt.toIso8601String(),
    'tracks': [for (final track in tracks) track.toJson()],
  };

  static MusicPlaylist? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    final id = '${map['id'] ?? ''}'.trim();
    final name = '${map['name'] ?? ''}'.trim();
    if (id.isEmpty || name.isEmpty) return null;
    final createdAt = DateTime.tryParse('${map['createdAt'] ?? ''}');
    final tracks = <MusicTrack>[];
    final rawTracks = map['tracks'];
    if (rawTracks is List) {
      for (final entry in rawTracks) {
        if (entry is! Map) continue;
        try {
          tracks.add(MusicTrack.fromJson(entry.cast<String, dynamic>()));
        } catch (_) {
          // 跳过损坏曲目
        }
      }
    }
    return MusicPlaylist(
      id: id,
      name: name,
      createdAt: createdAt ?? DateTime.fromMillisecondsSinceEpoch(0),
      tracks: List.unmodifiable(tracks),
    );
  }
}

/// 单曲播放统计：用于本地推荐权重。
class MusicTrackTasteStats {
  const MusicTrackTasteStats({
    this.playCount = 0,
    this.completedCount = 0,
    this.skipCount = 0,
    this.lastPlayedAt,
    this.lastSkippedAt,
    this.disliked = false,
  });

  final int playCount;
  final int completedCount;
  final int skipCount;
  final DateTime? lastPlayedAt;
  final DateTime? lastSkippedAt;
  final bool disliked;

  MusicTrackTasteStats copyWith({
    int? playCount,
    int? completedCount,
    int? skipCount,
    DateTime? lastPlayedAt,
    DateTime? lastSkippedAt,
    bool? disliked,
  }) => MusicTrackTasteStats(
    playCount: playCount ?? this.playCount,
    completedCount: completedCount ?? this.completedCount,
    skipCount: skipCount ?? this.skipCount,
    lastPlayedAt: lastPlayedAt ?? this.lastPlayedAt,
    lastSkippedAt: lastSkippedAt ?? this.lastSkippedAt,
    disliked: disliked ?? this.disliked,
  );

  Map<String, dynamic> toJson() => {
    'playCount': playCount,
    'completedCount': completedCount,
    'skipCount': skipCount,
    if (lastPlayedAt != null) 'lastPlayedAt': lastPlayedAt!.toIso8601String(),
    if (lastSkippedAt != null)
      'lastSkippedAt': lastSkippedAt!.toIso8601String(),
    'disliked': disliked,
  };

  static MusicTrackTasteStats? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    int count(Object? value) => value is num && value > 0 ? value.toInt() : 0;
    return MusicTrackTasteStats(
      playCount: count(map['playCount']),
      completedCount: count(map['completedCount']),
      skipCount: count(map['skipCount']),
      lastPlayedAt: DateTime.tryParse('${map['lastPlayedAt'] ?? ''}'),
      lastSkippedAt: DateTime.tryParse('${map['lastSkippedAt'] ?? ''}'),
      disliked: map['disliked'] == true,
    );
  }
}

/// 本地音乐口味数据：收藏、歌单与播放统计，全部只保存在本机。
class MusicTasteData {
  const MusicTasteData({
    this.favorites = const [],
    this.playlists = const [],
    this.stats = const {},
  });

  final List<MusicTrack> favorites;
  final List<MusicPlaylist> playlists;
  final Map<String, MusicTrackTasteStats> stats;

  Map<String, dynamic> toJson() => {
    'version': 1,
    'favorites': [for (final track in favorites) track.toJson()],
    'playlists': [for (final playlist in playlists) playlist.toJson()],
    'stats': {
      for (final entry in stats.entries) entry.key: entry.value.toJson(),
    },
  };

  static MusicTasteData fromJson(Object? raw) {
    if (raw is! Map) return const MusicTasteData();
    final map = raw.cast<String, dynamic>();
    final favorites = <MusicTrack>[];
    final rawFavorites = map['favorites'];
    if (rawFavorites is List) {
      for (final entry in rawFavorites) {
        if (entry is! Map) continue;
        try {
          favorites.add(MusicTrack.fromJson(entry.cast<String, dynamic>()));
        } catch (_) {
          // 跳过损坏收藏
        }
      }
    }
    final playlists = <MusicPlaylist>[];
    final rawPlaylists = map['playlists'];
    if (rawPlaylists is List) {
      for (final entry in rawPlaylists) {
        final playlist = MusicPlaylist.tryParse(entry);
        if (playlist != null) playlists.add(playlist);
      }
    }
    final stats = <String, MusicTrackTasteStats>{};
    final rawStats = map['stats'];
    if (rawStats is Map) {
      for (final entry in rawStats.entries) {
        final parsed = MusicTrackTasteStats.tryParse(entry.value);
        if (parsed != null) stats['${entry.key}'] = parsed;
      }
    }
    return MusicTasteData(
      favorites: List.unmodifiable(favorites),
      playlists: List.unmodifiable(playlists),
      stats: Map.unmodifiable(stats),
    );
  }
}

/// 口味数据存储。
abstract interface class MusicTasteStore {
  Future<MusicTasteData> load();

  Future<void> save(MusicTasteData data);
}

/// `<support>/music-taste.json`：只保存在本机，读写失败静默降级。
class JsonMusicTasteStore implements MusicTasteStore {
  JsonMusicTasteStore({AppFiles? files}) : _files = files ?? createAppFiles();

  final AppFiles _files;
  String? _path;

  Future<String> _filePath() async =>
      _path ??= '${await _files.supportDir()}/music-taste.json';

  @override
  Future<MusicTasteData> load() async {
    try {
      final text = await _files.readText(await _filePath());
      if (text == null || text.isEmpty) return const MusicTasteData();
      return MusicTasteData.fromJson(jsonDecode(text));
    } catch (_) {
      return const MusicTasteData();
    }
  }

  @override
  Future<void> save(MusicTasteData data) async {
    try {
      await _files.writeText(await _filePath(), jsonEncode(data.toJson()));
    } catch (_) {
      // 写失败不影响播放与推荐
    }
  }
}

/// 测试 / 内存场景使用。
class MemoryMusicTasteStore implements MusicTasteStore {
  MusicTasteData data = const MusicTasteData();

  @override
  Future<MusicTasteData> load() async => data;

  @override
  Future<void> save(MusicTasteData data) async {
    this.data = data;
  }
}
