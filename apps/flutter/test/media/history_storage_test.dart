import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/storage/local_database.dart';
import 'package:chengyu_app/features/media/history_storage.dart';
import 'package:chengyu_app/features/media/parse_session.dart';
import 'package:chengyu_app/features/media/playable.dart';
import 'package:chengyu_app/features/media/task.dart';

import '../support/fake_ios_files.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('history-db-test-');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('首次建库导入旧 JSON 历史，保留字段、顺序与分页', () async {
    final files = _TempFiles(temp.path);
    final legacyParse = [
      {
        'input': 'https://www.bilibili.com/video/BVnew',
        'title': '较新作品',
        'platform': 'bilibili',
        'kind': 'video',
        'at': '2026-12-16T10:00:00.000',
        'cover': 'https://i0.hdslb.com/new.jpg',
        'coverHeaders': {'referer': 'https://www.bilibili.com/'},
      },
      {
        'input': 'https://v.douyin.com/older/',
        'title': '较早作品',
        'platform': 'douyin',
        'kind': 'images',
        'at': '2026-12-15T09:30:00.000',
        'cover': null,
        'coverHeaders': <String, String>{},
      },
    ];
    final legacyMedia = [
      {
        'title': '最近下载',
        'platform': 'bilibili',
        'kind': 'video',
        'state': 'done',
        'at': '2026-12-16T11:00:00.000',
        'files': 2,
        'bytes': 2048,
      },
      {
        'title': '更早下载',
        'platform': 'douyin',
        'kind': 'images',
        'state': 'failed',
        'at': '2026-12-15T08:00:00.000',
        'files': 0,
        'bytes': 0,
      },
    ];
    files.files['${temp.path}/parse-history.json'] = jsonEncode({
      'version': 1,
      'entries': legacyParse,
    });
    files.files['${temp.path}/media-history.json'] = jsonEncode({
      'version': 1,
      'entries': legacyMedia,
    });

    final db = createLocalDatabase(directory: files.supportDir)!;
    final database = MediaHistoryDatabase(files: files, db: db);
    final parseSink = SqliteParseHistorySink(files: files, database: database);
    final mediaSink = SqliteMediaHistorySink(files: files, database: database);

    final parseEntries = await parseSink.load();
    expect(parseEntries.map((entry) => entry.title), ['较新作品', '较早作品']);
    expect(parseEntries.first.cover, 'https://i0.hdslb.com/new.jpg');
    expect(parseEntries.first.coverHeaders, {
      'referer': 'https://www.bilibili.com/',
    });
    expect(parseEntries.first.at, DateTime(2026, 12, 16, 10));
    expect(parseEntries.last.kind, 'images');
    expect(await parseSink.load(offset: 1, limit: 1), hasLength(1));
    expect((await parseSink.load(offset: 1, limit: 1)).single.title, '较早作品');

    final mediaEntries = await mediaSink.load();
    expect(mediaEntries.map((entry) => entry.title), ['最近下载', '更早下载']);
    expect(mediaEntries.first.state, TaskPhase.done);
    expect(mediaEntries.first.files, 2);
    expect(mediaEntries.first.bytes, 2048);
    expect(mediaEntries.last.state, TaskPhase.failed);
    expect(mediaEntries.last.createdAt, DateTime(2026, 12, 15, 8));

    // 后续更新写入数据库：解析历史按 input 去重后置顶，下载历史追加在前。
    await parseSink.upsert(
      ParseHistoryEntry(
        input: 'https://v.douyin.com/older/',
        title: '重新解析后的标题',
        platform: 'douyin',
        kind: 'video',
        at: DateTime(2026, 12, 16, 12),
      ),
    );
    final updatedParse = await parseSink.load();
    expect(updatedParse.map((entry) => entry.title), ['重新解析后的标题', '较新作品']);
    await mediaSink.add(
      MediaHistoryEntry(
        title: '最新下载',
        platform: 'weibo',
        kind: 'video',
        state: TaskPhase.done,
        createdAt: DateTime(2026, 12, 16, 12, 30),
        files: 2,
        bytes: 100,
        author: '示例作者',
        durationMs: 15000,
        cover: 'https://i0.hdslb.com/cover.jpg',
        coverHeaders: const {'referer': 'https://www.bilibili.com/'},
        playables: const [
          MediaPlayable(
            kind: MediaPlayableKind.video,
            name: '最新下载.mp4',
            location: DownloadLocation.file('/storage/Download/最新下载.mp4'),
          ),
          MediaPlayable(
            kind: MediaPlayableKind.audio,
            name: '最新下载_音频.m4a',
            location: DownloadLocation.contentUri(
              'content://media/external/file/42',
            ),
          ),
        ],
      ),
    );
    final updatedMedia = await mediaSink.load();
    expect(updatedMedia.map((entry) => entry.title), ['最新下载', '最近下载', '更早下载']);
    expect(updatedMedia.first.playables, hasLength(2));
    expect(updatedMedia.first.playables.first.kind, MediaPlayableKind.video);
    expect(
      updatedMedia.first.playables.first.location.value,
      '/storage/Download/最新下载.mp4',
    );
    expect(
      updatedMedia.first.playables.last.location.kind,
      DownloadLocationKind.contentUri,
    );
    expect(updatedMedia.first.author, '示例作者');
    expect(updatedMedia.first.durationMs, 15000);
    expect(updatedMedia.first.cover, 'https://i0.hdslb.com/cover.jpg');
    expect(updatedMedia.first.coverHeaders, {
      'referer': 'https://www.bilibili.com/',
    });
    expect(updatedMedia[1].playables, isEmpty);
    expect(updatedMedia[1].author, isNull);
    expect(updatedMedia[1].durationMs, isNull);
    expect(updatedMedia[1].cover, isNull);

    // 清空后重启不会从旧 JSON 重复导入。
    await parseSink.clear();
    await mediaSink.clear();
    await db.close();

    final reopened = createLocalDatabase(directory: files.supportDir)!;
    final reopenedDatabase = MediaHistoryDatabase(files: files, db: reopened);
    final reopenedParse = SqliteParseHistorySink(
      files: files,
      database: reopenedDatabase,
    );
    final reopenedMedia = SqliteMediaHistorySink(
      files: files,
      database: reopenedDatabase,
    );
    expect(await reopenedParse.load(), isEmpty);
    expect(await reopenedMedia.load(), isEmpty);
    final versionRows = await reopened.query('PRAGMA user_version');
    expect(versionRows.single.values.first, 3);
    await reopened.close();
  });

  test('版本 1 历史库升级到版本 3，保留旧记录且不重复导入 JSON', () async {
    final files = _TempFiles(temp.path);
    final dbPath = '${temp.path}/chengyu.db';
    final legacy = await databaseFactory.openDatabase(dbPath);
    await legacy.execute('''
CREATE TABLE parse_history (
  input TEXT PRIMARY KEY NOT NULL,
  title TEXT NOT NULL,
  platform TEXT NOT NULL,
  kind TEXT NOT NULL,
  parsed_at INTEGER NOT NULL,
  cover TEXT,
  cover_headers TEXT NOT NULL
)
''');
    await legacy.execute('''
CREATE TABLE media_history (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  title TEXT NOT NULL,
  platform TEXT NOT NULL,
  kind TEXT NOT NULL,
  state TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  files INTEGER NOT NULL,
  bytes INTEGER NOT NULL
)
''');
    await legacy.insert('media_history', {
      'title': '旧库记录',
      'platform': 'douyin',
      'kind': 'video',
      'state': 'done',
      'created_at': DateTime(2026, 12, 10, 8).millisecondsSinceEpoch,
      'files': 1,
      'bytes': 123,
    });
    await legacy.execute('PRAGMA user_version = 1');
    await legacy.close();
    files.files['${temp.path}/media-history.json'] = jsonEncode({
      'version': 1,
      'entries': [
        {
          'title': '旧 JSON 不应再次导入',
          'platform': 'douyin',
          'kind': 'video',
          'state': 'done',
          'at': '2026-12-09T08:00:00.000',
          'files': 1,
          'bytes': 1,
        },
      ],
    });

    final db = createLocalDatabase(directory: files.supportDir)!;
    final database = MediaHistoryDatabase(files: files, db: db);
    final mediaSink = SqliteMediaHistorySink(files: files, database: database);
    final entries = await mediaSink.load();
    expect(entries.map((entry) => entry.title), ['旧库记录']);
    expect(entries.single.playables, isEmpty);

    await mediaSink.add(
      MediaHistoryEntry(
        title: '升级后记录',
        platform: 'bilibili',
        kind: 'images',
        state: TaskPhase.done,
        createdAt: DateTime(2026, 12, 16, 10),
        files: 2,
        bytes: 2,
        author: '升级作者',
        durationMs: 8000,
        cover: 'https://i0.hdslb.com/upgrade.jpg',
        coverHeaders: const {'referer': 'https://www.bilibili.com/'},
        playables: const [
          MediaPlayable(
            kind: MediaPlayableKind.image,
            name: '图1.jpg',
            location: DownloadLocation.file('/storage/Download/图1.jpg'),
          ),
        ],
      ),
    );
    final loaded = await mediaSink.load();
    expect(loaded.map((entry) => entry.title), ['升级后记录', '旧库记录']);
    expect(loaded.first.playables.single.name, '图1.jpg');
    expect(loaded.first.author, '升级作者');
    expect(loaded.first.durationMs, 8000);
    expect(loaded.first.cover, 'https://i0.hdslb.com/upgrade.jpg');
    expect(loaded.first.coverHeaders, {'referer': 'https://www.bilibili.com/'});
    expect(loaded.last.author, isNull);
    final versionRows = await db.query('PRAGMA user_version');
    expect(versionRows.single.values.first, 3);
    await db.close();
  });

  test('版本 2 历史库升级到版本 3，保留可播放位置并补头部快照列', () async {
    final files = _TempFiles(temp.path);
    final dbPath = '${temp.path}/chengyu.db';
    final legacy = await databaseFactory.openDatabase(dbPath);
    await legacy.execute('''
CREATE TABLE parse_history (
  input TEXT PRIMARY KEY NOT NULL,
  title TEXT NOT NULL,
  platform TEXT NOT NULL,
  kind TEXT NOT NULL,
  parsed_at INTEGER NOT NULL,
  cover TEXT,
  cover_headers TEXT NOT NULL
)
''');
    await legacy.execute('''
CREATE TABLE media_history (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  title TEXT NOT NULL,
  platform TEXT NOT NULL,
  kind TEXT NOT NULL,
  state TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  files INTEGER NOT NULL,
  bytes INTEGER NOT NULL,
  playables TEXT
)
''');
    await legacy.insert('media_history', {
      'title': '版本二记录',
      'platform': 'douyin',
      'kind': 'video',
      'state': 'done',
      'created_at': DateTime(2026, 12, 17, 8).millisecondsSinceEpoch,
      'files': 1,
      'bytes': 456,
      'playables': jsonEncode([
        MediaPlayable(
          kind: MediaPlayableKind.video,
          name: '旧视频.mp4',
          location: const DownloadLocation.file('/storage/Download/旧视频.mp4'),
        ).toJson(),
      ]),
    });
    await legacy.execute('PRAGMA user_version = 2');
    await legacy.close();

    final db = createLocalDatabase(directory: files.supportDir)!;
    final database = MediaHistoryDatabase(files: files, db: db);
    final mediaSink = SqliteMediaHistorySink(files: files, database: database);
    final entries = await mediaSink.load();
    expect(entries.map((entry) => entry.title), ['版本二记录']);
    expect(entries.single.playables.single.name, '旧视频.mp4');
    expect(entries.single.author, isNull);
    expect(entries.single.durationMs, isNull);
    expect(entries.single.cover, isNull);
    expect(entries.single.coverHeaders, isEmpty);
    final versionRows = await db.query('PRAGMA user_version');
    expect(versionRows.single.values.first, 3);
    await db.close();
  });

  test('SQLite 历史支持超过一页的分页读取', () async {
    final files = _TempFiles(temp.path);
    final db = createLocalDatabase(directory: files.supportDir)!;
    final database = MediaHistoryDatabase(files: files, db: db);
    final parseSink = SqliteParseHistorySink(files: files, database: database);
    final mediaSink = SqliteMediaHistorySink(files: files, database: database);

    for (var index = 0; index < 55; index += 1) {
      await parseSink.upsert(
        ParseHistoryEntry(
          input: 'https://example.com/$index',
          title: '作品 $index',
          platform: 'bilibili',
          kind: 'video',
          at: DateTime(2026, 12, 16).add(Duration(minutes: index)),
        ),
      );
      await mediaSink.add(
        MediaHistoryEntry(
          title: '下载 $index',
          platform: 'bilibili',
          kind: 'video',
          state: TaskPhase.done,
          createdAt: DateTime(2026, 12, 16).add(Duration(minutes: index)),
        ),
      );
    }

    final firstParsePage = await parseSink.load(offset: 0, limit: 50);
    final secondParsePage = await parseSink.load(offset: 50, limit: 50);
    expect(firstParsePage, hasLength(50));
    expect(firstParsePage.first.title, '作品 54');
    expect(secondParsePage, hasLength(5));
    expect(secondParsePage.last.title, '作品 0');

    final firstMediaPage = await mediaSink.load(offset: 0, limit: 50);
    final secondMediaPage = await mediaSink.load(offset: 50, limit: 50);
    expect(firstMediaPage, hasLength(50));
    expect(firstMediaPage.first.title, '下载 54');
    expect(secondMediaPage, hasLength(5));
    expect(secondMediaPage.last.title, '下载 0');
    await db.close();
  });

  test('数据库不可用时退回 JSON 历史存储', () async {
    final files = _TempFiles(temp.path);
    files.files['${temp.path}/parse-history.json'] = jsonEncode({
      'version': 1,
      'entries': [
        {
          'input': 'https://b23.tv/legacy',
          'title': '旧解析记录',
          'platform': 'bilibili',
          'kind': 'video',
          'at': '2026-12-16T09:00:00.000',
        },
      ],
    });
    final database = MediaHistoryDatabase(files: files, db: _FailingDatabase());
    final parseSink = SqliteParseHistorySink(files: files, database: database);
    final mediaSink = SqliteMediaHistorySink(files: files, database: database);

    final parseEntries = await parseSink.load();
    expect(parseEntries.single.title, '旧解析记录');
    await parseSink.upsert(
      ParseHistoryEntry(
        input: 'https://b23.tv/new',
        title: '新解析记录',
        platform: 'bilibili',
        kind: 'video',
        at: DateTime(2026, 12, 16, 10),
      ),
    );
    final storedParse = jsonDecode(
      files.files['${temp.path}/parse-history.json']!,
    ) as Map<String, dynamic>;
    expect(
      (storedParse['entries'] as List).map((item) => (item as Map)['title']),
      ['新解析记录', '旧解析记录'],
    );

    await mediaSink.add(
      MediaHistoryEntry(
        title: '新下载记录',
        platform: 'bilibili',
        kind: 'video',
        state: TaskPhase.done,
        createdAt: DateTime(2026, 12, 16, 10),
      ),
    );
    expect((await mediaSink.load()).single.title, '新下载记录');
    await mediaSink.clear();
    expect(await mediaSink.load(), isEmpty);
  });

  test('设备侧历史存储工厂返回 SQLite sink', () async {
    final files = _TempFiles(temp.path);
    final sinks = createMediaHistorySinks(files);
    expect(sinks.parse, isA<SqliteParseHistorySink>());
    expect(sinks.media, isA<SqliteMediaHistorySink>());
  });
}

class _TempFiles extends FakeIosFiles {
  _TempFiles(this.root);

  final String root;

  @override
  Future<String> supportDir() async => root;
}

class _FailingDatabase implements LocalDatabase {
  @override
  Future<void> execute(String sql, [List<Object?> arguments = const []]) =>
      Future.error(StateError('database unavailable'));

  @override
  Future<List<Map<String, Object?>>> query(
    String sql, [
    List<Object?> arguments = const [],
  ]) => Future.error(StateError('database unavailable'));

  @override
  Future<T> transaction<T>(Future<T> Function(SqlExecutor txn) action) =>
      Future<T>.error(StateError('database unavailable'));

  @override
  Future<void> close() async {}
}
