import 'dart:convert';

import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/storage/local_database.dart';
import 'music_recent_store.dart';
import 'music_track.dart';

/// 最近播放与在线缓存的独立 SQLite 数据库（`<support>/music.db`）。
///
/// 不复用解析 / 下载历史的 `chengyu.db`，避免两个功能共用同一个
/// `PRAGMA user_version` 迁移版本。首次打开时把旧的 `music-recent.json`
/// 一次性导入最近播放表，旧 JSON 保留但不再写入。
class MusicDatabase {
  MusicDatabase({required this.files, required this.db});

  static const int schemaVersion = 1;

  final AppFiles files;
  final LocalDatabase db;
  Future<void>? _ready;

  Future<void> ready() => _ready ??= _initialize();

  Future<void> _initialize() async {
    final versionRows = await db.query('PRAGMA user_version');
    final version = versionRows.isEmpty
        ? 0
        : (versionRows.first.values.first as num?)?.toInt() ?? 0;
    if (version < schemaVersion) {
      await db.transaction((txn) async {
        if (version < 1) {
          await txn.execute('''
CREATE TABLE IF NOT EXISTS music_recent (
  progress_key TEXT PRIMARY KEY NOT NULL,
  track_json TEXT NOT NULL,
  played_at INTEGER NOT NULL
)
''');
          await txn.execute('''
CREATE INDEX IF NOT EXISTS idx_music_recent_played
  ON music_recent (played_at DESC)
''');
          await txn.execute('''
CREATE TABLE IF NOT EXISTS online_cache (
  cache_id TEXT PRIMARY KEY NOT NULL,
  progress_key TEXT NOT NULL UNIQUE,
  source_id TEXT NOT NULL,
  track_id TEXT NOT NULL,
  track_json TEXT NOT NULL,
  audio_file TEXT NOT NULL,
  cover_file TEXT,
  lyrics_file TEXT,
  size_bytes INTEGER NOT NULL,
  preview INTEGER NOT NULL,
  cached_at INTEGER NOT NULL,
  last_played_at INTEGER
)
''');
          await txn.execute('''
CREATE INDEX IF NOT EXISTS idx_online_cache_lru
  ON online_cache (last_played_at DESC, cached_at DESC)
''');
          await txn.execute('''
CREATE TABLE IF NOT EXISTS music_meta (
  key TEXT PRIMARY KEY NOT NULL,
  value TEXT NOT NULL
)
''');
        }
        await txn.execute('PRAGMA user_version = $schemaVersion');
      });
    }
    await _migrateLegacyRecent();
  }

  Future<void> _migrateLegacyRecent() async {
    final rows = await db.query('SELECT value FROM music_meta WHERE key = ?', [
      'recent_json_migrated',
    ]);
    if (rows.isNotEmpty) return;
    final legacy = await JsonMusicRecentStore(files: files).load();
    await db.transaction((txn) async {
      if (legacy.isNotEmpty) {
        final existing = await txn.query(
          'SELECT COUNT(*) AS count FROM music_recent',
        );
        final count =
            (existing.isEmpty
                ? 0
                : (existing.first['count'] as num?)?.toInt()) ??
            0;
        if (count == 0) {
          final now = DateTime.now().millisecondsSinceEpoch;
          for (var index = 0; index < legacy.length; index += 1) {
            await _insertRecent(txn, legacy[index], now - index);
          }
        }
      }
      await txn.execute(
        'INSERT OR REPLACE INTO music_meta (key, value) VALUES (?, ?)',
        ['recent_json_migrated', '1'],
      );
    });
  }

  Future<List<MusicTrack>> loadRecent() async {
    await ready();
    final rows = await db.query(
      'SELECT track_json FROM music_recent ORDER BY played_at DESC',
    );
    final tracks = <MusicTrack>[];
    for (final row in rows) {
      final raw = row['track_json'];
      if (raw is! String || raw.isEmpty) continue;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) continue;
        tracks.add(
          decodeMusicTrackFromStorage(decoded.cast<String, dynamic>()),
        );
      } catch (_) {
        // 跳过损坏的最近播放条目
      }
    }
    return tracks;
  }

  Future<void> saveRecent(List<MusicTrack> tracks) async {
    await ready();
    await db.transaction((txn) async {
      await txn.execute('DELETE FROM music_recent');
      final now = DateTime.now().millisecondsSinceEpoch;
      for (var index = 0; index < tracks.length; index += 1) {
        await _insertRecent(txn, tracks[index], now - index);
      }
    });
  }

  Future<void> clearRecent() async {
    await ready();
    await db.execute('DELETE FROM music_recent');
  }

  Future<void> _insertRecent(
    SqlExecutor executor,
    MusicTrack track,
    int playedAt,
  ) async {
    await executor.execute(
      'INSERT OR REPLACE INTO music_recent '
      '(progress_key, track_json, played_at) VALUES (?, ?, ?)',
      [
        track.progressKey,
        jsonEncode(encodeMusicTrackForStorage(track)),
        playedAt,
      ],
    );
  }

  Future<List<MusicCacheEntry>> loadCacheEntries() async {
    await ready();
    final rows = await db.query(
      'SELECT * FROM online_cache '
      'ORDER BY COALESCE(last_played_at, cached_at) DESC, cached_at DESC',
    );
    final entries = <MusicCacheEntry>[];
    for (final row in rows) {
      try {
        entries.add(MusicCacheEntry.fromRow(row));
      } catch (_) {
        // 跳过损坏的缓存索引行
      }
    }
    return entries;
  }

  Future<void> upsertCacheEntry(MusicCacheEntry entry) async {
    await ready();
    await db.execute(
      'INSERT OR REPLACE INTO online_cache '
      '(cache_id, progress_key, source_id, track_id, track_json, audio_file, '
      'cover_file, lyrics_file, size_bytes, preview, cached_at, last_played_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        entry.cacheId,
        entry.progressKey,
        entry.sourceId,
        entry.trackId,
        jsonEncode(encodeMusicTrackForStorage(entry.track)),
        entry.audioFile,
        entry.coverFile,
        entry.lyricsFile,
        entry.sizeBytes,
        entry.preview ? 1 : 0,
        entry.cachedAt.millisecondsSinceEpoch,
        entry.lastPlayedAt?.millisecondsSinceEpoch,
      ],
    );
  }

  Future<void> updateCacheLastPlayed(String cacheId, DateTime playedAt) async {
    await ready();
    await db.execute(
      'UPDATE online_cache SET last_played_at = ? WHERE cache_id = ?',
      [playedAt.millisecondsSinceEpoch, cacheId],
    );
  }

  Future<void> updateCacheFiles(
    String cacheId, {
    String? coverFile,
    String? lyricsFile,
  }) async {
    await ready();
    await db.execute(
      'UPDATE online_cache SET cover_file = ?, lyrics_file = ? WHERE cache_id = ?',
      [coverFile, lyricsFile, cacheId],
    );
  }

  Future<void> deleteCacheEntries(Iterable<String> cacheIds) async {
    await ready();
    final ids = cacheIds.toList();
    if (ids.isEmpty) return;
    await db.transaction((txn) async {
      for (final id in ids) {
        await txn.execute('DELETE FROM online_cache WHERE cache_id = ?', [id]);
      }
    });
  }

  Future<void> clearCacheEntries() async {
    await ready();
    await db.execute('DELETE FROM online_cache');
  }
}

/// 在线缓存条目：音频 / 封面 / 歌词文件名都是相对缓存目录的文件名，
/// 切换缓存目录时只需移动文件，不必改数据库路径。
class MusicCacheEntry {
  const MusicCacheEntry({
    required this.cacheId,
    required this.progressKey,
    required this.sourceId,
    required this.trackId,
    required this.track,
    required this.audioFile,
    this.coverFile,
    this.lyricsFile,
    required this.sizeBytes,
    required this.preview,
    required this.cachedAt,
    this.lastPlayedAt,
  });

  final String cacheId;
  final String progressKey;
  final String sourceId;
  final String trackId;
  final MusicTrack track;
  final String audioFile;
  final String? coverFile;
  final String? lyricsFile;
  final int sizeBytes;
  final bool preview;
  final DateTime cachedAt;
  final DateTime? lastPlayedAt;

  DateTime get sortTime => lastPlayedAt ?? cachedAt;

  MusicCacheEntry copyWith({
    Object? coverFile = _unset,
    Object? lyricsFile = _unset,
    int? sizeBytes,
    DateTime? cachedAt,
    DateTime? lastPlayedAt,
  }) => MusicCacheEntry(
    cacheId: cacheId,
    progressKey: progressKey,
    sourceId: sourceId,
    trackId: trackId,
    track: track,
    audioFile: audioFile,
    coverFile: identical(coverFile, _unset)
        ? this.coverFile
        : coverFile as String?,
    lyricsFile: identical(lyricsFile, _unset)
        ? this.lyricsFile
        : lyricsFile as String?,
    sizeBytes: sizeBytes ?? this.sizeBytes,
    preview: preview,
    cachedAt: cachedAt ?? this.cachedAt,
    lastPlayedAt: lastPlayedAt ?? this.lastPlayedAt,
  );

  static MusicCacheEntry fromRow(Map<String, Object?> row) {
    final trackRaw = row['track_json'];
    if (trackRaw is! String || trackRaw.isEmpty) {
      throw const FormatException('缺少曲目数据');
    }
    final decoded = jsonDecode(trackRaw);
    if (decoded is! Map) throw const FormatException('曲目数据损坏');
    final track = decodeMusicTrackFromStorage(decoded.cast<String, dynamic>());
    final cachedAtMs = (row['cached_at'] as num?)?.toInt() ?? 0;
    final lastPlayedMs = (row['last_played_at'] as num?)?.toInt();
    final cover = row['cover_file'];
    final lyrics = row['lyrics_file'];
    return MusicCacheEntry(
      cacheId: row['cache_id'] as String? ?? '',
      progressKey: row['progress_key'] as String? ?? track.progressKey,
      sourceId: row['source_id'] as String? ?? track.remote?.sourceId ?? '',
      trackId: row['track_id'] as String? ?? track.remote?.id ?? '',
      track: track,
      audioFile: row['audio_file'] as String? ?? '',
      coverFile: cover is String && cover.isNotEmpty ? cover : null,
      lyricsFile: lyrics is String && lyrics.isNotEmpty ? lyrics : null,
      sizeBytes: (row['size_bytes'] as num?)?.toInt() ?? 0,
      preview:
          (row['preview'] as num?)?.toInt() == 1 ||
          track.remote?.preview == true,
      cachedAt: DateTime.fromMillisecondsSinceEpoch(cachedAtMs),
      lastPlayedAt: lastPlayedMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(lastPlayedMs),
    );
  }
}

const Object _unset = Object();

/// 把 [MusicTrack] 编码为 SQLite 存储 JSON：在线曲目保留来源 / 曲目 id 等
/// 元数据，但不保存播放直链、过期时间与请求头 / 凭据。
Map<String, dynamic> encodeMusicTrackForStorage(MusicTrack track) {
  final json = <String, dynamic>{...track.toJson()};
  json.remove('coverHeaders');
  final remote = track.remote;
  if (remote != null) {
    json['location'] = {
      'kind': 'file',
      'value': 'remote:${remote.sourceId}:${remote.id}',
    };
    json['remote'] = {
      'id': remote.id,
      'sourceId': remote.sourceId,
      if ((remote.album ?? '').isNotEmpty) 'album': remote.album,
      'preview': remote.preview,
      'collected': remote.collected,
    };
  }
  return json;
}

/// 解码 [encodeMusicTrackForStorage] 写入的曲目；在线曲目恢复为需要时再
/// 解析播放地址的远程曲目（`streamUrl` 为空）。
MusicTrack decodeMusicTrackFromStorage(Map<String, dynamic> json) {
  final rawRemote = json['remote'];
  final map = Map<String, dynamic>.of(json);
  if (rawRemote is Map) {
    final id = rawRemote['id'] is String ? rawRemote['id'] as String : '';
    final sourceId = rawRemote['sourceId'] is String
        ? rawRemote['sourceId'] as String
        : 'custom';
    map['location'] = {'kind': 'file', 'value': 'remote:$sourceId:$id'};
    final base = MusicTrack.fromJson(map);
    return base.copyWith(
      remote: RemoteMusicInfo(
        id: id,
        sourceId: sourceId,
        streamUrl: '',
        album: rawRemote['album'] is String
            ? rawRemote['album'] as String
            : null,
        preview: rawRemote['preview'] == true,
        collected: rawRemote['collected'] == true,
      ),
    );
  }
  return MusicTrack.fromJson(map);
}

/// SQLite 最近播放存储；数据库不可用时静默降级为空列表 / 写入忽略。
class SqliteMusicRecentStore implements MusicRecentStore {
  SqliteMusicRecentStore({required this.database});

  final MusicDatabase database;

  @override
  Future<List<MusicTrack>> load() async {
    try {
      await database.ready();
      return await database.loadRecent();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> save(List<MusicTrack> tracks) async {
    try {
      await database.ready();
      await database.saveRecent(tracks);
    } catch (_) {
      // 写失败不影响当前播放
    }
  }
}
