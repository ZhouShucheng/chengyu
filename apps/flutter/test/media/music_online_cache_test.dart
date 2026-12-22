import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';
import 'package:chengyu_app/capabilities/music_cache/music_cache_storage.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/capabilities/storage/local_database.dart';
import 'package:chengyu_app/features/music/session/music_database.dart';
import 'package:chengyu_app/features/music/session/music_lyrics.dart';
import 'package:chengyu_app/features/music/session/music_online_cache_controller.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recent_controller.dart';
import 'package:chengyu_app/features/music/session/music_recommendation_controller.dart';
import 'package:chengyu_app/features/music/session/music_recent_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';

import '../support/fake_ios_files.dart';
import '../support/fake_music_cache.dart';
import '../support/fake_music_feed.dart';
import '../support/fake_music_playback.dart';

MusicTrack _remote(
  String id, {
  String title = '在线歌曲',
  String? cover,
  Map<String, String> coverHeaders = const {'User-Agent': 'cover-agent'},
}) => MusicTrack(
  title: title,
  artist: '在线作者',
  album: '专辑',
  source: '网易云音乐',
  duration: const Duration(minutes: 1),
  cover: cover ?? 'https://cover.example/$id.jpg',
  coverHeaders: coverHeaders,
  remote: RemoteMusicInfo(
    id: id,
    sourceId: 'netease',
    streamUrl: 'https://cdn.example/$id.mp3?token=secret',
    headers: const {'Authorization': 'Bearer secret'},
    preview: true,
    collected: true,
  ),
);

Future<void> _waitFor(bool Function() condition, {int tries = 400}) async {
  for (var i = 0; i < tries; i += 1) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
  fail('condition not met');
}

class _Env {
  _Env({
    required this.temp,
    required this.db,
    required this.database,
    required this.files,
    required this.settings,
    required this.storage,
    required this.transport,
    required this.controller,
  });

  final Directory temp;
  final LocalDatabase db;
  final MusicDatabase database;
  final FakeIosFiles files;
  final MediaSettingsStore settings;
  final FakeMusicCacheStorage storage;
  final FakeMusicFeedTransport transport;
  final MusicOnlineCacheController controller;
}

Future<_Env> _createEnv() async {
  final temp = await Directory.systemTemp.createTemp('music-cache-test-');
  final files = FakeIosFiles();
  final db = createLocalDatabase(directory: () async => temp.path)!;
  final database = MusicDatabase(files: files, db: db);
  final settings = MediaSettingsStore(
    sink: MemoryMediaSettingsSink(),
    vault: MemoryCredentialVault(),
  );
  await settings.init();
  final storage = FakeMusicCacheStorage();
  final transport = FakeMusicFeedTransport((request) {
    if (request.url.startsWith('https://cover.example/')) {
      return MusicFeedHttpResponse(
        status: 200,
        body: '',
        headers: const {'content-type': 'image/jpeg'},
        bodyBytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
      );
    }
    return const MusicFeedHttpResponse(status: 404, body: '{}');
  });
  final controller = MusicOnlineCacheController(
    settings: settings,
    storage: storage,
    database: database,
    transport: transport,
  );
  controller.lyricsFetcher = (sourceId, trackId) async => MusicFeedLyrics(
    lines: const [
      MusicFeedLyricLine(start: Duration(seconds: 1), text: '第一句'),
      MusicFeedLyricLine(start: Duration(seconds: 3), text: '第二句'),
    ],
  );
  await controller.init();
  return _Env(
    temp: temp,
    db: db,
    database: database,
    files: files,
    settings: settings,
    storage: storage,
    transport: transport,
    controller: controller,
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('在线缓存：后台下载音频 / 封面 / 歌词、文件名、LRU、目录切换与清理', () async {
    final env = await _createEnv();
    addTearDown(() async {
      env.controller.dispose();
      env.settings.dispose();
      if (await env.temp.exists()) await env.temp.delete(recursive: true);
    });
    final track = _remote('1001');
    env.controller.startCaching(track);
    await _waitFor(
      () =>
          env.controller.entries.isNotEmpty &&
          env.controller.entries.single.coverFile != null &&
          env.controller.entries.single.lyricsFile != null,
    );

    final entry = env.controller.entries.single;
    expect(entry.sourceId, 'netease');
    expect(entry.trackId, '1001');
    expect(entry.preview, isTrue);
    expect(entry.audioFile, '在线作者 - 在线歌曲.mp3');
    expect(entry.coverFile, '在线作者 - 在线歌曲.cover.jpg');
    expect(entry.lyricsFile, '在线作者 - 在线歌曲.lrc');
    expect(entry.sizeBytes, 4);
    expect(entry.track.remote?.streamUrl, isEmpty);
    expect(entry.track.remote?.headers, isEmpty);
    expect(
      env.storage.downloads.single.headers['Authorization'],
      'Bearer secret',
    );
    expect(env.transport.requests.single.url, 'https://cover.example/1001.jpg');
    expect(
      env.transport.requests.single.maxBodyBytes,
      greaterThan(2 * 1024 * 1024),
    );

    final root = await env.storage.rootPath(defaultMusicCacheFolder);
    expect(env.storage.files.containsKey('$root/${entry.audioFile}'), isTrue);
    expect(env.storage.files.containsKey('$root/${entry.coverFile}'), isTrue);
    final lrc = await env.storage.readText('$root/${entry.lyricsFile}');
    expect(lrc, contains('[00:01.00]第一句'));
    expect(lrc, contains('[00:03.00]第二句'));

    final rawRows = await env.db.query('SELECT track_json FROM online_cache');
    final raw = rawRows.map((row) => '${row['track_json']}').join();
    expect(raw, isNot(contains('secret')));
    expect(raw, isNot(contains('https://cdn.example')));

    final cachedLyrics = env.controller.cachedLyricsFor(track.remote!);
    expect(cachedLyrics?.lines.map((line) => line.text), ['第一句', '第二句']);
    final decorated = env.controller.decorateTrack(track);
    expect(decorated.cover, startsWith(cachedCoverPrefix));
    expect(
      await env.controller.cachedAudioPathFor(track),
      '$root/${entry.audioFile}',
    );

    // 播放缓存曲目会更新 LRU 时间并置顶。
    await env.controller.markPlayed(track);
    expect(env.controller.entries.single.lastPlayedAt, isNotNull);

    // 修改目录：播放缓存歌曲时拒绝；停止后可移动并持久化设置。
    env.controller.isPlayingCachedTrack = () => true;
    expect(
      await env.controller.changeDirectory('new/Cache'),
      contains('请先停止播放'),
    );
    env.controller.isPlayingCachedTrack = () => false;
    expect(await env.controller.changeDirectory('../bad'), isNotNull);
    expect(await env.controller.changeDirectory('new/Cache'), isNull);
    expect(env.settings.settings.cacheFolder, 'new/Cache');
    expect(env.controller.displayPath, 'Download/new/Cache/');
    final newRoot = (await env.storage.rootPath('new/Cache'))!;
    expect(
      env.storage.files.containsKey('$newRoot/${entry.audioFile}'),
      isTrue,
    );
    expect(env.storage.files.containsKey('$root/${entry.audioFile}'), isFalse);
    expect(env.storage.moves, hasLength(4));

    // 上限调小立即淘汰最久未播放的条目并删除文件。
    env.storage.defaultAudioBytes = const [1, 2];
    final second = _remote('1002', title: '第二首');
    env.controller.startCaching(second);
    await _waitFor(() => env.controller.entries.length == 2);
    await Future<void>.delayed(const Duration(milliseconds: 2));
    await env.controller.markPlayed(track);
    await env.settings.setOnlineCacheLimit(1);
    await env.controller.enforceLimit();
    expect(env.controller.entries, hasLength(1));
    expect(env.controller.entries.single.trackId, '1001');

    // 外部删除音频文件后打开缓存页自动清理索引。
    await env.storage.deleteFile('$newRoot/${entry.audioFile}');
    await env.controller.pruneMissing();
    expect(env.controller.entries, isEmpty);
    expect(await env.database.loadCacheEntries(), isEmpty);

    // 重新缓存后清空全部会删除文件与数据库记录。
    env.controller.startCaching(second);
    await _waitFor(() => env.controller.entries.isNotEmpty);
    await env.controller.clearAll();
    expect(env.controller.entries, isEmpty);
    expect(await env.database.loadCacheEntries(), isEmpty);
    expect(
      env.storage.files.keys.where((path) => path.startsWith(newRoot)),
      isEmpty,
    );
  });

  test('在线缓存：缺失封面自动补抓，失败时回退远程封面并带上公开请求头', () async {
    final env = await _createEnv();
    addTearDown(() async {
      env.controller.dispose();
      env.settings.dispose();
      if (await env.temp.exists()) await env.temp.delete(recursive: true);
    });
    var allowCover = false;
    env.transport.handler = (request) {
      if (request.url.startsWith('https://cover.example/')) {
        if (!allowCover) {
          return const MusicFeedHttpResponse(status: 500, body: '');
        }
        return MusicFeedHttpResponse(
          status: 200,
          body: '',
          headers: const {'content-type': 'image/jpeg'},
          bodyBytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
        );
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    };
    final track = _remote('5001', title: '缺封面', coverHeaders: const {});
    env.controller.startCaching(track);
    await _waitFor(
      () => env.controller.entries.isNotEmpty && !env.controller.caching,
    );
    final entry = env.controller.entries.single;
    expect(entry.coverFile, isNull);
    expect(entry.track.cover, 'https://cover.example/5001.jpg');

    final fallback = env.controller.decorateTrack(entry.track);
    expect(fallback.cover, 'https://cover.example/5001.jpg');
    expect(fallback.coverHeaders['User-Agent'], contains('Mozilla/5.0'));
    final coverRequests = env.transport.requests
        .where((request) => request.url.startsWith('https://cover.example/'))
        .toList();
    expect(coverRequests, isNotEmpty);
    expect(coverRequests.first.headers['User-Agent'], contains('Mozilla/5.0'));
    expect(coverRequests.first.maxBodyBytes, greaterThan(2 * 1024 * 1024));

    allowCover = true;
    await env.controller.refreshMissingCovers();
    final repaired = env.controller.entries.single;
    expect(repaired.coverFile, '在线作者 - 缺封面.cover.jpg');
    final root = await env.storage.rootPath(defaultMusicCacheFolder);
    expect(
      env.storage.files.containsKey('$root/${repaired.coverFile}'),
      isTrue,
    );
    expect(
      env.controller.decorateTrack(entry.track).cover,
      startsWith(cachedCoverPrefix),
    );
    final rows = await env.database.loadCacheEntries();
    expect(rows.single.coverFile, repaired.coverFile);
  });

  test('在线缓存：下载失败提示、目录不可写提示与上限 0 关闭缓存', () async {
    final env = await _createEnv();
    addTearDown(() async {
      env.controller.dispose();
      env.settings.dispose();
      if (await env.temp.exists()) await env.temp.delete(recursive: true);
    });
    final failures = <String>[];
    env.storage.downloadHandler = ({
      required url,
      required headers,
      required targetPath,
      cancelToken,
    }) async => const MusicCacheDownloadResult.failed();
    env.controller.startCaching(_remote('2001'), onFailure: failures.add);
    await _waitFor(() => failures.isNotEmpty);
    expect(failures.single, '缓存失败，请稍后重试');

    env.storage.downloadHandler = null;
    env.storage.failPrepare = true;
    env.controller.startCaching(_remote('2002'), onFailure: failures.add);
    await _waitFor(() => failures.length == 2);
    expect(failures.last, contains('缓存目录不可写'));

    env.storage.failPrepare = false;
    await env.settings.setOnlineCacheLimit(0);
    env.controller.startCaching(_remote('2003'), onFailure: failures.add);
    await Future<void>.delayed(Duration.zero);
    expect(env.controller.entries, isEmpty);
    expect(failures, hasLength(2));
  });

  test('播放会话：在线播放触发缓存、再次播放直接本地文件、最近播放记录在线曲目', () async {
    final env = await _createEnv();
    addTearDown(() async {
      env.controller.dispose();
      env.settings.dispose();
      if (await env.temp.exists()) await env.temp.delete(recursive: true);
    });
    final engine = FakeMusicPlaybackEngine();
    final recentStore = MemoryMusicRecentStore();
    final recent = MusicRecentController(
      store: recentStore,
      settings: env.settings,
    );
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentController: recent,
      audioFocus: const NoopAudioFocusService(),
      onlineCache: env.controller,
    );
    addTearDown(() {
      session.dispose();
      recent.dispose();
    });

    final track = _remote('3001', title: '会话缓存');
    await session.playQueue([track], startIndex: 0);
    expect(session.playing, isTrue);
    expect(engine.remoteOpened.containsKey(track.remote!.streamUrl), isTrue);
    expect(session.recentTracks.map((item) => item.title), ['会话缓存']);
    await _waitFor(() => env.controller.entries.isNotEmpty);
    final entry = env.controller.entries.single;
    final root = await env.storage.rootPath(defaultMusicCacheFolder);

    // 再次播放即使远程地址为空，也直接读本地缓存文件、不再请求远程。
    final stripped = track.copyWith(
      remote: RemoteMusicInfo(
        id: '3001',
        sourceId: 'netease',
        streamUrl: '',
        album: '专辑',
        preview: true,
        collected: true,
      ),
    );
    final remoteCount = engine.remoteOpenedOrder.length;
    await session.playQueue([stripped], startIndex: 0);
    expect(engine.remoteOpenedOrder.length, remoteCount);
    expect(engine.opened.containsKey('$root/${entry.audioFile}'), isTrue);
    expect(session.currentTrack?.cover, startsWith(cachedCoverPrefix));

    // 最近播放再次播放不重复记录。
    expect(
      session.recentTracks.where((item) => item.remote?.id == '3001').length,
      1,
    );

    // 离线点开未缓存的在线歌曲给出明确提示。
    await session.playQueue([
      track.copyWith(
        title: '离线未缓存',
        remote: const RemoteMusicInfo(
          id: '3999',
          sourceId: 'netease',
          streamUrl: '',
        ),
      ),
    ], startIndex: 0);
    expect(session.error, '当前离线，该歌曲尚未缓存');
  });

  test('缓存封面缺失 / 缓存音频打开失败时回退远程封面并清掉失效 cachefile', () async {
    final env = await _createEnv();
    addTearDown(() async {
      env.controller.dispose();
      env.settings.dispose();
      if (await env.temp.exists()) await env.temp.delete(recursive: true);
    });
    final track = _remote('6001', title: '封面回退');
    env.controller.startCaching(track);
    await _waitFor(
      () =>
          env.controller.entries.isNotEmpty &&
          env.controller.entries.single.coverFile != null &&
          !env.controller.caching,
    );
    final entry = env.controller.entries.single;
    final root = (await env.storage.rootPath(defaultMusicCacheFolder))!;
    final decorated = env.controller.decorateTrack(entry.track);
    expect(decorated.cover, startsWith(cachedCoverPrefix));

    // 封面文件被外部删除且补抓暂时失败：清理失效索引，装饰回退远程封面 + 公开 UA。
    env.transport.handler = (_) =>
        const MusicFeedHttpResponse(status: 500, body: '{}');
    await env.storage.deleteFile('$root/${entry.coverFile}');
    expect(
      await env.controller.cachedAudioPathFor(entry.track),
      '$root/${entry.audioFile}',
    );
    await env.controller.refreshMissingCovers();
    expect(env.controller.entries.single.coverFile, isNull);
    final fallback = env.controller.decorateTrack(decorated);
    expect(fallback.cover, 'https://cover.example/6001.jpg');
    expect(fallback.coverHeaders['User-Agent'], contains('Mozilla/5.0'));

    // 允许补抓后恢复本地封面。
    env.transport.handler = (request) {
      if (request.url.startsWith('https://cover.example/')) {
        return MusicFeedHttpResponse(
          status: 200,
          body: '',
          headers: const {'content-type': 'image/jpeg'},
          bodyBytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
        );
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    };
    await env.controller.refreshMissingCovers();
    final repaired = env.controller.entries.single;
    expect(repaired.coverFile, '在线作者 - 封面回退.cover.jpg');
    final repairedDecorated = env.controller.decorateTrack(entry.track);
    expect(repairedDecorated.cover, startsWith(cachedCoverPrefix));

    // 缓存音频打开失败：删除条目回退在线播放时，队列曲目仍应恢复远程封面。
    final engine = FakeMusicPlaybackEngine();
    engine.failLocations.add('$root/${entry.audioFile}');
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
      onlineCache: env.controller,
    );
    addTearDown(session.dispose);
    session.refreshRemoteTrack = (current) async => current.copyWith(
      remote: RemoteMusicInfo(
        id: current.remote!.id,
        sourceId: current.remote!.sourceId,
        streamUrl: 'https://cdn.example.com/fallback-6001.mp3',
        preview: current.remote!.preview,
      ),
    );
    await session.playQueue([repairedDecorated], startIndex: 0);
    env.controller.cancelActiveDownload();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(env.controller.entries, isEmpty);
    expect(
      engine.remoteOpened.containsKey(
        'https://cdn.example.com/fallback-6001.mp3',
      ),
      isTrue,
    );
    expect(session.currentTrack?.cover, 'https://cover.example/6001.jpg');
    expect(
      session.currentTrack?.coverHeaders['User-Agent'],
      contains('Mozilla/5.0'),
    );
  });

  test('推荐流上下滑切歌优先读取已缓存本地文件，不请求远程音频', () async {
    final env = await _createEnv();
    addTearDown(() async {
      env.controller.dispose();
      env.settings.dispose();
      if (await env.temp.exists()) await env.temp.delete(recursive: true);
    });
    final first = _remote('7001', title: '缓存一');
    final second = _remote('7002', title: '缓存二');
    env.controller.startCaching(first);
    await _waitFor(
      () => env.controller.entries.length == 1 && !env.controller.caching,
    );
    env.controller.startCaching(second);
    await _waitFor(
      () => env.controller.entries.length == 2 && !env.controller.caching,
    );
    final root = (await env.storage.rootPath(defaultMusicCacheFolder))!;
    final entries = List<MusicCacheEntry>.of(env.controller.entries);
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
      onlineCache: env.controller,
      snapshotEnabled: false,
    );
    addTearDown(session.dispose);
    await session.playFeedQueue([first, second], startIndex: 0);
    expect(engine.remoteOpened, isEmpty);
    final firstEntry = entries.firstWhere((item) => item.trackId == '7001');
    expect(engine.opened.containsKey('$root/${firstEntry.audioFile}'), isTrue);

    await session.skipNext();
    final secondEntry = entries.firstWhere((item) => item.trackId == '7002');
    expect(engine.opened.containsKey('$root/${secondEntry.audioFile}'), isTrue);
    expect(engine.remoteOpened, isEmpty);

    await session.skipPrevious();
    expect(session.currentTrack?.remote?.id, '7001');
    expect(engine.remoteOpened, isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 20));
  });

  test('推荐控制器优先使用缓存目录里的歌词（离线可用）', () async {
    final env = await _createEnv();
    addTearDown(() async {
      env.controller.dispose();
      env.settings.dispose();
      if (await env.temp.exists()) await env.temp.delete(recursive: true);
    });
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
      onlineCache: env.controller,
    );
    final recommendations = MusicRecommendationController(
      session: session,
      settings: env.settings,
      onlineCache: env.controller,
    );
    addTearDown(() {
      recommendations.dispose();
      session.dispose();
    });

    final track = _remote('4001');
    env.controller.startCaching(track);
    await _waitFor(
      () =>
          env.controller.entries.isNotEmpty &&
          env.controller.entries.single.lyricsFile != null,
    );
    final state = recommendations.lyricsFor(track);
    expect(state.status, MusicLyricsStatus.ready);
    expect(state.lyrics?.lines.map((line) => line.text), ['第一句', '第二句']);
  });

  test('LRC 序列化与解析往返保留时间轴与文本', () {
    const lyrics = MusicFeedLyrics(
      lines: [
        MusicFeedLyricLine(
          start: Duration(seconds: 65, milliseconds: 120),
          text: '第一句',
        ),
        MusicFeedLyricLine(start: Duration(milliseconds: 123450), text: '第二句'),
      ],
    );
    final lrc = serializeMusicLyricsLrc(lyrics);
    final parsed = parseMusicLyricsLrc(lrc)!;
    expect(parsed.lines.map((line) => line.text), ['第一句', '第二句']);
    expect(
      parsed.lines.first.start,
      const Duration(seconds: 65, milliseconds: 120),
    );
    expect(parsed.lines.last.start, const Duration(milliseconds: 123450));
    expect(parseMusicLyricsLrc('not lrc'), isNull);
    expect(parseMusicLyricsLrc('[00:01.00]'), isNull);
    expect(utf8.encode(lrc).isNotEmpty, isTrue);
  });
}
