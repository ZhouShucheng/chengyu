import 'dart:convert';

import '../../capabilities/files/app_files.dart';
import '../../capabilities/storage/local_database.dart';
import 'parse_session.dart';
import 'playable.dart';
import 'task.dart';

/// 解析 / 下载历史的本地 SQLite 存储。
///
/// 数据库文件是 `<support>/chengyu.db`，表结构由 `PRAGMA user_version`
/// 管理；首次建库时把旧的 `parse-history.json` / `media-history.json`
/// 导入数据库，旧 JSON 保留作备份但不再重复导入（即使清空历史）。
/// 数据库不可用时两个 sink 各自退回原 JSON sink。
class MediaHistoryDatabase {
  MediaHistoryDatabase({required this.files, required this.db});

  static const schemaVersion = 3;

  final AppFiles files;
  final LocalDatabase db;
  Future<void>? _ready;

  Future<void> ready() => _ready ??= _initialize();

  Future<void> _initialize() async {
    final versionRows = await db.query('PRAGMA user_version');
    final version = versionRows.isEmpty
        ? 0
        : (versionRows.first.values.first as num?)?.toInt() ?? 0;
    if (version >= schemaVersion) return;
    await db.transaction((txn) async {
      if (version < 1) {
        await txn.execute('''
CREATE TABLE IF NOT EXISTS parse_history (
  input TEXT PRIMARY KEY NOT NULL,
  title TEXT NOT NULL,
  platform TEXT NOT NULL,
  kind TEXT NOT NULL,
  parsed_at INTEGER NOT NULL,
  cover TEXT,
  cover_headers TEXT NOT NULL
)
''');
        await txn.execute('''
CREATE INDEX IF NOT EXISTS idx_parse_history_at
  ON parse_history (parsed_at DESC, input ASC)
''');
        await txn.execute('''
CREATE TABLE IF NOT EXISTS media_history (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  title TEXT NOT NULL,
  platform TEXT NOT NULL,
  kind TEXT NOT NULL,
  state TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  files INTEGER NOT NULL,
  bytes INTEGER NOT NULL,
  playables TEXT,
  author TEXT,
  duration_ms INTEGER,
  cover TEXT,
  cover_headers TEXT
)
''');
        await txn.execute('''
CREATE INDEX IF NOT EXISTS idx_media_history_created
  ON media_history (created_at DESC, id DESC)
''');
        await _importLegacyJson(txn);
      } else {
        if (version < 2) {
          await txn.execute(
            'ALTER TABLE media_history ADD COLUMN playables TEXT',
          );
        }
        if (version < 3) {
          await txn.execute('ALTER TABLE media_history ADD COLUMN author TEXT');
          await txn.execute(
            'ALTER TABLE media_history ADD COLUMN duration_ms INTEGER',
          );
          await txn.execute('ALTER TABLE media_history ADD COLUMN cover TEXT');
          await txn.execute(
            'ALTER TABLE media_history ADD COLUMN cover_headers TEXT',
          );
        }
      }
      await txn.execute('PRAGMA user_version = $schemaVersion');
    });
  }

  Future<void> _importLegacyJson(SqlExecutor txn) async {
    final parseEntries = <ParseHistoryEntry>[];
    for (final item in await _readLegacyEntries('parse-history.json')) {
      try {
        parseEntries.add(
          ParseHistoryEntry.fromJson(item.cast<String, dynamic>()),
        );
      } catch (_) {
        // 跳过损坏的旧条目
      }
    }
    for (final entry in parseEntries) {
      await _upsertParseEntry(txn, entry);
    }

    final mediaEntries = <MediaHistoryEntry>[];
    for (final item in await _readLegacyEntries('media-history.json')) {
      try {
        mediaEntries.add(
          MediaHistoryEntry.fromJson(item.cast<String, dynamic>()),
        );
      } catch (_) {
        // 跳过损坏的旧条目
      }
    }
    // 旧 JSON 按最新在前保存；倒序插入让自增 id 与旧顺序一致。
    for (final entry in mediaEntries.reversed) {
      await _insertMediaEntry(txn, entry);
    }
  }

  Future<List<Map>> _readLegacyEntries(String fileName) async {
    try {
      final root = await files.supportDir();
      final text = await files.readText('$root/$fileName');
      if (text == null || text.isEmpty) return const [];
      final decoded = jsonDecode(text);
      final raw = decoded is Map ? decoded['entries'] : decoded;
      if (raw is! List) return const [];
      return raw.whereType<Map>().toList();
    } catch (_) {
      return const [];
    }
  }
}

Future<void> _upsertParseEntry(SqlExecutor db, ParseHistoryEntry entry) =>
    db.execute(
      'INSERT OR REPLACE INTO parse_history '
      '(input, title, platform, kind, parsed_at, cover, cover_headers) '
      'VALUES (?, ?, ?, ?, ?, ?, ?)',
      [
        entry.input,
        entry.title,
        entry.platform,
        entry.kind,
        entry.at.millisecondsSinceEpoch,
        entry.cover,
        jsonEncode(entry.coverHeaders),
      ],
    );

Future<void> _insertMediaEntry(SqlExecutor db, MediaHistoryEntry entry) =>
    db.execute(
      'INSERT INTO media_history '
      '(title, platform, kind, state, created_at, files, bytes, playables, '
      'author, duration_ms, cover, cover_headers) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        entry.title,
        entry.platform,
        entry.kind,
        entry.state.name,
        entry.createdAt.millisecondsSinceEpoch,
        entry.files,
        entry.bytes,
        entry.playables.isEmpty
            ? null
            : jsonEncode(entry.playables.map((item) => item.toJson()).toList()),
        entry.author,
        entry.durationMs,
        entry.cover,
        entry.coverHeaders.isEmpty ? null : jsonEncode(entry.coverHeaders),
      ],
    );

class SqliteParseHistorySink implements ParseHistorySink {
  SqliteParseHistorySink({required this.files, required this.database});

  final AppFiles files;
  final MediaHistoryDatabase database;
  JsonParseHistorySink? _fallback;

  Future<bool> _ready() async {
    if (_fallback != null) return false;
    try {
      await database.ready();
      return true;
    } catch (_) {
      _fallback ??= JsonParseHistorySink(files);
      return false;
    }
  }

  @override
  Future<List<ParseHistoryEntry>> load({
    int offset = 0,
    int limit = ParseHistoryStore.pageSize,
  }) async {
    if (!await _ready()) {
      return _fallback!.load(offset: offset, limit: limit);
    }
    if (offset < 0 || limit <= 0) return const [];
    try {
      final rows = await database.db.query(
        'SELECT input, title, platform, kind, parsed_at, cover, '
        'cover_headers FROM parse_history '
        'ORDER BY parsed_at DESC, input ASC LIMIT ? OFFSET ?',
        [limit, offset],
      );
      return [for (final row in rows) _parseEntryFromRow(row)];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> upsert(ParseHistoryEntry entry) async {
    if (!await _ready()) {
      await _fallback!.upsert(entry);
      return;
    }
    try {
      await _upsertParseEntry(database.db, entry);
    } catch (_) {
      // 历史写失败不影响解析
    }
  }

  @override
  Future<void> delete(String input) async {
    if (!await _ready()) {
      await _fallback!.delete(input);
      return;
    }
    try {
      await database.db.execute('DELETE FROM parse_history WHERE input = ?', [
        input,
      ]);
    } catch (_) {
      // 删除失败保留旧记录
    }
  }

  @override
  Future<void> clear() async {
    if (!await _ready()) {
      await _fallback!.clear();
      return;
    }
    try {
      await database.db.execute('DELETE FROM parse_history');
    } catch (_) {
      // 清空失败保留旧记录
    }
  }
}

class SqliteMediaHistorySink implements MediaHistorySink {
  SqliteMediaHistorySink({required this.files, required this.database});

  final AppFiles files;
  final MediaHistoryDatabase database;
  JsonMediaHistorySink? _fallback;

  Future<bool> _ready() async {
    if (_fallback != null) return false;
    try {
      await database.ready();
      return true;
    } catch (_) {
      _fallback ??= JsonMediaHistorySink(files);
      return false;
    }
  }

  @override
  Future<List<MediaHistoryEntry>> load({
    int offset = 0,
    int limit = MediaTaskStore.pageSize,
  }) async {
    if (!await _ready()) {
      return _fallback!.load(offset: offset, limit: limit);
    }
    if (offset < 0 || limit <= 0) return const [];
    try {
      final rows = await database.db.query(
        'SELECT title, platform, kind, state, created_at, files, bytes, '
        'playables, author, duration_ms, cover, cover_headers '
        'FROM media_history ORDER BY id DESC LIMIT ? OFFSET ?',
        [limit, offset],
      );
      return [for (final row in rows) _mediaEntryFromRow(row)];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> add(MediaHistoryEntry entry) async {
    if (!await _ready()) {
      await _fallback!.add(entry);
      return;
    }
    try {
      await _insertMediaEntry(database.db, entry);
    } catch (_) {
      // 历史写失败不影响当前任务
    }
  }

  @override
  Future<void> clear() async {
    if (!await _ready()) {
      await _fallback!.clear();
      return;
    }
    try {
      await database.db.execute('DELETE FROM media_history');
    } catch (_) {
      // 清空失败保留旧记录
    }
  }
}

/// 解析 / 下载历史 sink 工厂：有 SQLite 用数据库，否则（Web）保持 JSON 行为。
({ParseHistorySink parse, MediaHistorySink media}) createMediaHistorySinks(
  AppFiles files,
) {
  final db = createLocalDatabase(directory: files.supportDir);
  if (db == null) {
    return (
      parse: JsonParseHistorySink(files),
      media: JsonMediaHistorySink(files),
    );
  }
  final database = MediaHistoryDatabase(files: files, db: db);
  return (
    parse: SqliteParseHistorySink(files: files, database: database),
    media: SqliteMediaHistorySink(files: files, database: database),
  );
}

Map<String, String> _decodeCoverHeaders(Object? rawHeaders) {
  if (rawHeaders is! String || rawHeaders.isEmpty) return const {};
  try {
    final decoded = jsonDecode(rawHeaders);
    if (decoded is! Map) return const {};
    return {
      for (final entry in decoded.entries)
        if (entry.key is String && entry.value is String)
          entry.key as String: entry.value as String,
    };
  } catch (_) {
    // 封面请求头损坏时按无请求头处理
    return const {};
  }
}

ParseHistoryEntry _parseEntryFromRow(Map<String, Object?> row) {
  final millis = (row['parsed_at'] as num?)?.toInt() ?? 0;
  return ParseHistoryEntry(
    input: row['input'] as String? ?? '',
    title: row['title'] as String? ?? '',
    platform: row['platform'] as String? ?? '',
    kind: row['kind'] as String? ?? '',
    at: DateTime.fromMillisecondsSinceEpoch(millis),
    cover: row['cover'] as String?,
    coverHeaders: _decodeCoverHeaders(row['cover_headers']),
  );
}

MediaHistoryEntry _mediaEntryFromRow(Map<String, Object?> row) {
  final millis = (row['created_at'] as num?)?.toInt() ?? 0;
  Object? rawPlayables;
  final encoded = row['playables'];
  if (encoded is String && encoded.isNotEmpty) {
    try {
      rawPlayables = jsonDecode(encoded);
    } catch (_) {
      rawPlayables = null;
    }
  }
  final author = row['author'];
  final cover = row['cover'];
  return MediaHistoryEntry(
    title: row['title'] as String? ?? '',
    platform: row['platform'] as String? ?? '',
    kind: row['kind'] as String? ?? '',
    state: TaskPhase.values.firstWhere(
      (value) => value.name == row['state'],
      orElse: () => TaskPhase.done,
    ),
    createdAt: DateTime.fromMillisecondsSinceEpoch(millis),
    files: (row['files'] as num?)?.toInt() ?? 0,
    bytes: (row['bytes'] as num?)?.toInt() ?? 0,
    playables: mediaPlayablesFromJson(rawPlayables),
    author: author is String && author.isNotEmpty ? author : null,
    durationMs: (row['duration_ms'] as num?)?.toInt(),
    cover: cover is String && cover.isNotEmpty ? cover : null,
    coverHeaders: _decodeCoverHeaders(row['cover_headers']),
  );
}
