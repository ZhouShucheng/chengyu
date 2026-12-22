import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/storage/local_database.dart';
import 'package:chengyu_app/features/music/session/music_database.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';

import '../support/fake_ios_files.dart';

MusicTrack _local(String title, String path) => MusicTrack(
  title: title,
  location: DownloadLocation.file(path),
  artist: '作者',
  source: '本地音乐',
);

MusicTrack _remote(String id) => MusicTrack(
  title: '在线$id',
  artist: '在线作者',
  source: '网易云音乐',
  cover: 'https://cover.example/$id.jpg',
  coverHeaders: const {'User-Agent': 'cover-agent'},
  remote: RemoteMusicInfo(
    id: id,
    sourceId: 'netease',
    streamUrl: 'https://cdn.example/$id.mp3?token=secret',
    headers: const {'Authorization': 'Bearer secret'},
    album: '专辑',
    preview: true,
    collected: true,
  ),
);

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('music-db-test-');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('首次建库导入旧 music-recent.json，保留顺序且不重复导入', () async {
    final files = FakeIosFiles();
    final legacy = [
      _local('较新', '/music/new.mp3').toJson(),
      _local('较早', '/music/old.mp3').toJson(),
    ];
    files.files['/library/application-support/music-recent.json'] = jsonEncode(
      legacy,
    );
    final db = createLocalDatabase(directory: () async => temp.path)!;
    final database = MusicDatabase(files: files, db: db);
    final loaded = await database.loadRecent();
    expect(loaded.map((track) => track.title), ['较新', '较早']);
    expect(
      files.files.containsKey('/library/application-support/music-recent.json'),
      isTrue,
    );

    await database.saveRecent([_local('新的', '/music/newer.mp3')]);
    final reopenedDb = createLocalDatabase(directory: () async => temp.path)!;
    final reopened = MusicDatabase(files: files, db: reopenedDb);
    final reloaded = await reopened.loadRecent();
    expect(reloaded.map((track) => track.title), ['新的']);
    expect(reloaded.single.progressKey, 'file:/music/newer.mp3');
  });

  test('最近播放与在线缓存编码不保存播放直链、请求头与凭据', () async {
    final files = FakeIosFiles();
    final db = createLocalDatabase(directory: () async => temp.path)!;
    final database = MusicDatabase(files: files, db: db);
    await database.saveRecent([_remote('1001'), _local('本地', '/a.mp3')]);
    final recent = await database.loadRecent();
    expect(recent.map((track) => track.title), ['在线1001', '本地']);
    final remote = recent.first;
    expect(remote.remote?.id, '1001');
    expect(remote.remote?.sourceId, 'netease');
    expect(remote.remote?.streamUrl, isEmpty);
    expect(remote.remote?.headers, isEmpty);
    expect(remote.remote?.preview, isTrue);
    expect(remote.remote?.collected, isTrue);
    expect(remote.cover, 'https://cover.example/1001.jpg');
    expect(remote.coverHeaders, isEmpty);

    final rawRows = await db.query('SELECT track_json FROM music_recent');
    final raw = rawRows.map((row) => '${row['track_json']}').join('\n');
    expect(raw, isNot(contains('secret')));
    expect(raw, isNot(contains('cover-agent')));

    final entry = MusicCacheEntry(
      cacheId: 'cache-1',
      progressKey: remote.progressKey,
      sourceId: 'netease',
      trackId: '1001',
      track: remote,
      audioFile: '在线作者 - 在线1001.mp3',
      coverFile: '在线作者 - 在线1001.cover.jpg',
      lyricsFile: '在线作者 - 在线1001.lrc',
      sizeBytes: 2048,
      preview: true,
      cachedAt: DateTime(2026, 12, 22, 12),
    );
    await database.upsertCacheEntry(entry);
    var entries = await database.loadCacheEntries();
    expect(entries, hasLength(1));
    expect(entries.single.audioFile, '在线作者 - 在线1001.mp3');
    expect(entries.single.preview, isTrue);
    expect(entries.single.track.remote?.streamUrl, isEmpty);

    final playedAt = DateTime(2026, 12, 22, 12, 5);
    await database.updateCacheLastPlayed('cache-1', playedAt);
    entries = await database.loadCacheEntries();
    expect(entries.single.lastPlayedAt, playedAt);
    expect(entries.single.sortTime, playedAt);

    await database.updateCacheFiles(
      'cache-1',
      coverFile: null,
      lyricsFile: null,
    );
    entries = await database.loadCacheEntries();
    expect(entries.single.coverFile, isNull);
    expect(entries.single.lyricsFile, isNull);

    await database.deleteCacheEntries(['cache-1']);
    expect(await database.loadCacheEntries(), isEmpty);
  });
}
