import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';
import 'package:chengyu_app/capabilities/music_cache/music_cache_storage.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/music_library/music_library.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/capabilities/storage/local_database.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/music/pages/music_mine_tab.dart';
import 'package:chengyu_app/features/music/pages/online_cache_page.dart';
import 'package:chengyu_app/features/music/player/music_player_page.dart';
import 'package:chengyu_app/features/music/session/music_database.dart';
import 'package:chengyu_app/features/music/session/music_library_controller.dart';
import 'package:chengyu_app/features/music/session/music_library_store.dart';
import 'package:chengyu_app/features/music/session/music_online_cache_controller.dart';
import 'package:chengyu_app/features/music/session/music_player_mode.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recent_controller.dart';
import 'package:chengyu_app/features/music/session/music_recent_store.dart';
import 'package:chengyu_app/features/music/session/music_recommendation_controller.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/features/music/widgets/music_artwork.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';
import 'package:chengyu_app/features/settings/music_settings_page.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_ios_files.dart';
import '../support/fake_music_cache.dart';
import '../support/fake_music_feed.dart';
import '../support/fake_music_library.dart';
import '../support/fake_music_playback.dart';

class _NoopRunner implements MediaTaskRunner {
  @override
  bool get supportsAudioExtraction => true;

  @override
  bool get supportsClip => true;

  @override
  Future<void> run(
    MediaTask task, {
    required CancelToken cancel,
    required void Function() onUpdate,
  }) async {}
}

class _NullHistory implements MediaHistorySink {
  @override
  Future<List<MediaHistoryEntry>> load({
    int offset = 0,
    int limit = MediaTaskStore.pageSize,
  }) async => const [];

  @override
  Future<void> add(MediaHistoryEntry entry) async {}

  @override
  Future<void> clear() async {}
}

MusicTrack _remoteTrack(String id, {String title = '在线歌曲'}) => MusicTrack(
  title: title,
  artist: '在线作者',
  album: '专辑',
  source: '网易云音乐',
  duration: const Duration(minutes: 1),
  cover: 'https://cover.example/$id.jpg',
  coverHeaders: const {'User-Agent': 'cover-agent'},
  remote: RemoteMusicInfo(
    id: id,
    sourceId: 'netease',
    streamUrl: 'https://cdn.example/$id.mp3?token=secret',
    headers: const {'Authorization': 'Bearer secret'},
    preview: true,
    collected: true,
  ),
);

Future<void> _waitFor(bool Function() condition) async {
  for (var i = 0; i < 400; i += 1) {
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
    required this.engine,
    required this.session,
    required this.recent,
  });

  final Directory temp;
  final LocalDatabase db;
  final MusicDatabase database;
  final FakeIosFiles files;
  final MediaSettingsStore settings;
  final FakeMusicCacheStorage storage;
  final FakeMusicFeedTransport transport;
  final MusicOnlineCacheController controller;
  final FakeMusicPlaybackEngine engine;
  final MusicPlaybackSession session;
  final MusicRecentController recent;

  Future<void> dispose() async {
    session.dispose();
    recent.dispose();
    controller.dispose();
    settings.dispose();
    if (await temp.exists()) await temp.delete(recursive: true);
  }
}

Future<_Env> _createEnv() async {
  final temp = await Directory.systemTemp.createTemp('music-cache-ui-');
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
  controller.lyricsFetcher = (sourceId, trackId) async => const MusicFeedLyrics(
    lines: [MusicFeedLyricLine(start: Duration(seconds: 1), text: '第一句')],
  );
  await controller.init();
  final engine = FakeMusicPlaybackEngine();
  final recent = MusicRecentController(
    store: MemoryMusicRecentStore(),
    settings: settings,
  );
  final session = MusicPlaybackSession(
    engine: engine,
    progressStore: MemoryMusicProgressStore(),
    sessionStore: MemoryMusicSessionStore(),
    recentController: recent,
    audioFocus: const NoopAudioFocusService(),
    onlineCache: controller,
  );
  return _Env(
    temp: temp,
    db: db,
    database: database,
    files: files,
    settings: settings,
    storage: storage,
    transport: transport,
    controller: controller,
    engine: engine,
    session: session,
    recent: recent,
  );
}

Future<void> _pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: true,
      child: AppThemeScope(
        theme: defaultTheme,
        child: AppUiScope(
          slots: AppUiSlots.empty,
          child: MaterialApp(debugShowCheckedModeBanner: false, home: home),
        ),
      ),
    ),
  );
  for (var i = 0; i < 5; i += 1) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 5; i += 1) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  testWidgets('音乐首页在线缓存行显示数量与大小，缓存页可离线播放、单删与清空', (tester) async {
    final env = (await tester.runAsync(_createEnv))!;
    addTearDown(() async {
      await tester.runAsync(env.dispose);
    });
    final track = _remoteTrack('1001');
    await tester.runAsync(() async {
      env.controller.startCaching(track);
      await _waitFor(
        () =>
            env.controller.entries.isNotEmpty &&
            env.controller.entries.single.coverFile != null &&
            env.controller.entries.single.lyricsFile != null &&
            !env.controller.caching,
      );
    });
    final entry = env.controller.entries.single;
    final root = (await tester.runAsync(
      () => env.storage.rootPath(defaultMusicCacheFolder),
    ))!;

    final tasks = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(tasks.dispose);
    final library = MusicLibraryController(
      library: FakeMusicLibrary(permission: MusicLibraryPermission.granted),
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(library.dispose);

    await _pump(
      tester,
      MusicMineTab(
        tasks: tasks,
        session: env.session,
        library: library,
        onlineCache: env.controller,
      ),
    );

    expect(find.text('最近播放'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('music-home-online-cache')),
      findsOneWidget,
    );
    expect(find.text('在线缓存'), findsOneWidget);
    expect(find.text('1 首 · 4 B'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('music-home-online-cache')));
    await _frames(tester);
    expect(find.byType(OnlineCachePage), findsOneWidget);
    expect(find.text('共 1 首 · 4 B'), findsOneWidget);
    expect(find.text('在线歌曲'), findsOneWidget);
    expect(find.textContaining('在线作者 · 网易云音乐 · 试听 · 4 B'), findsOneWidget);
    final artwork = tester.widget<MusicArtwork>(
      find.byType(MusicArtwork).first,
    );
    expect(artwork.track.cover, startsWith(cachedCoverPrefix));

    // 点按离线播放缓存文件。
    await tester.tap(find.byKey(const ValueKey('online-cache-row-0')));
    await _frames(tester);
    expect(env.engine.opened.containsKey('$root/${entry.audioFile}'), isTrue);
    expect(env.session.currentTrack?.progressKey, track.progressKey);

    // 单首删除。
    await tester.tap(find.byKey(const ValueKey('online-cache-more-0')));
    await _frames(tester);
    expect(find.text('删除缓存'), findsOneWidget);
    await tester.tap(find.text('删除缓存'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await _frames(tester);
    expect(find.text('还没有缓存歌曲。'), findsOneWidget);
    expect(find.byKey(const ValueKey('pixel-empty-visual')), findsOneWidget);
    expect(env.controller.entries, isEmpty);

    // 重新缓存后清空全部。
    await tester.runAsync(() async {
      env.controller.startCaching(_remoteTrack('1002', title: '第二首'));
      await _waitFor(() => env.controller.entries.isNotEmpty);
    });
    await _frames(tester);
    expect(find.text('第二首'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('online-cache-clear')));
    await _frames(tester);
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('清空')),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await _frames(tester);
    expect(env.controller.entries, isEmpty);
    expect(find.text('还没有缓存歌曲。'), findsOneWidget);
  });

  testWidgets('仿汽水模式从在线缓存页播放：全屏播放页显示缓存歌词并可离线打开歌词面板', (tester) async {
    final env = (await tester.runAsync(_createEnv))!;
    addTearDown(() async {
      await tester.runAsync(env.dispose);
    });
    env.controller.lyricsFetcher = (sourceId, trackId) async =>
        const MusicFeedLyrics(
          lines: [
            MusicFeedLyricLine(start: Duration(seconds: 1), text: '缓存第一句'),
            MusicFeedLyricLine(start: Duration(seconds: 3), text: '缓存第二句'),
          ],
        );
    final track = _remoteTrack('2001', title: '缓存歌曲');
    await tester.runAsync(() async {
      env.controller.startCaching(track);
      await _waitFor(
        () =>
            env.controller.entries.isNotEmpty &&
            env.controller.entries.single.lyricsFile != null &&
            !env.controller.caching,
      );
    });
    env.transport.requests.clear();
    final entry = env.controller.entries.single;
    final root = (await tester.runAsync(
      () => env.storage.rootPath(defaultMusicCacheFolder),
    ))!;

    final feedSession = MusicPlaybackSession(
      engine: FakeMusicPlaybackEngine(),
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
      onlineCache: env.controller,
      snapshotEnabled: false,
    );
    addTearDown(feedSession.dispose);
    final recommendations = MusicRecommendationController(
      session: feedSession,
      normalSession: env.session,
      settings: env.settings,
      onlineCache: env.controller,
      sourceFactory: fakeSourceFactory(env.transport),
    );
    addTearDown(recommendations.dispose);
    final mode = MusicPlayerModeController(
      store: MemoryMusicPlayerModeStore(MusicPlayerMode.soda),
      initial: MusicPlayerMode.soda,
    );
    addTearDown(mode.dispose);
    final slot = ValueNotifier<MusicRecommendationController?>(recommendations);
    addTearDown(slot.dispose);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: AppUiScope(
            slots: AppUiSlots.empty,
            child: MusicPlayerModeScope(
              controller: mode,
              child: MusicRecommendationScope(
                controller: slot,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  home: OnlineCachePage(
                    session: env.session,
                    cache: env.controller,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await _frames(tester);

    await tester.tap(find.byKey(const ValueKey('online-cache-row-0')));
    await _frames(tester);
    // 点歌不再自动进入全屏播放页：留在缓存页播放，之后可从迷你条进全屏。
    expect(find.byType(OnlineCachePage), findsOneWidget);
    expect(find.byType(MusicPlayerPage), findsNothing);
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: AppUiScope(
            slots: AppUiSlots.empty,
            child: MusicPlayerModeScope(
              controller: mode,
              child: MusicRecommendationScope(
                controller: slot,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  home: MusicPlayerPage(
                    session: env.session,
                    modeController: mode,
                    recommendations: recommendations,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await _frames(tester);
    expect(find.byKey(const ValueKey('soda-title')), findsOneWidget);
    expect(find.text('缓存第一句'), findsOneWidget);
    expect(find.text('缓存第二句'), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-lyric-open')), findsOneWidget);
    expect(env.engine.opened.containsKey('$root/${entry.audioFile}'), isTrue);
    expect(env.engine.remoteOpened, isEmpty);
    expect(env.transport.requests, isEmpty);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );

    await tester.tap(find.byKey(const ValueKey('soda-lyric-open')));
    await _frames(tester);
    expect(find.byKey(const ValueKey('soda-lyrics-overlay')), findsOneWidget);
    expect(find.text('歌词'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('soda-lyrics-overlay')),
        matching: find.text('缓存第一句'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('音乐设置页：数量校验、保存、手动缓存目录、选择文件夹与恢复默认', (tester) async {
    final env = (await tester.runAsync(_createEnv))!;
    addTearDown(() async {
      await tester.runAsync(env.dispose);
    });
    await _pump(
      tester,
      MusicSettingsPage(store: env.settings, onlineCache: env.controller),
    );

    String fieldText(String key) => tester
        .widget<TextField>(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(TextField),
          ),
        )
        .controller!
        .text;
    Finder field(String key) => find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(TextField),
    );

    expect(fieldText('music-recent-limit'), '500');
    expect(fieldText('music-online-cache-limit'), '100');
    expect(find.text('Download/chengyu/Cache/'), findsOneWidget);

    // 非法数值不保存。
    await tester.enterText(field('music-recent-limit'), '10000');
    await tester.tap(find.byKey(const ValueKey('music-limits-save')));
    await _frames(tester);
    expect(find.text('请输入 0–9999 的整数'), findsOneWidget);
    expect(env.settings.settings.recentLimit, 500);

    await tester.enterText(field('music-recent-limit'), '3');
    await tester.enterText(field('music-online-cache-limit'), '2');
    await tester.tap(find.byKey(const ValueKey('music-limits-save')));
    await _frames(tester);
    expect(env.settings.settings.recentLimit, 3);
    expect(env.settings.settings.onlineCacheLimit, 2);
    expect(find.text('已保存数量设置'), findsOneWidget);

    // 手动填写缓存目录：自动创建并持久化。
    await tester.enterText(field('music-cache-folder'), 'new/Cache');
    await tester.tap(find.byKey(const ValueKey('music-cache-folder-save')));
    await _frames(tester);
    expect(env.settings.settings.cacheFolder, 'new/Cache');
    expect(find.text('Download/new/Cache/'), findsOneWidget);
    expect(find.text('已保存缓存目录'), findsOneWidget);

    // 非法路径提示。
    await tester.enterText(field('music-cache-folder'), '../escape');
    await tester.tap(find.byKey(const ValueKey('music-cache-folder-save')));
    await _frames(tester);
    expect(find.textContaining('不能使用绝对路径'), findsOneWidget);
    expect(env.settings.settings.cacheFolder, 'new/Cache');

    // 选择文件夹。
    env.storage.pickedFolder = 'picked/Music';
    await tester.tap(find.byKey(const ValueKey('music-cache-folder-pick')));
    await _frames(tester);
    expect(env.settings.settings.cacheFolder, 'picked/Music');
    expect(find.text('Download/picked/Music/'), findsOneWidget);

    // 恢复默认。
    await tester.tap(find.byKey(const ValueKey('music-cache-folder-reset')));
    await _frames(tester);
    expect(env.settings.settings.cacheFolder, defaultMusicCacheFolder);
    expect(find.text('Download/chengyu/Cache/'), findsOneWidget);
  });
}
