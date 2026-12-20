import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/app/app_shell.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/music/pages/downloaded_music_page.dart';
import 'package:chengyu_app/features/music/pages/local_music_page.dart';
import 'package:chengyu_app/features/music/pages/music_home_page.dart';
import 'package:chengyu_app/features/music/pages/music_search_page.dart';
import 'package:chengyu_app/features/music/player/music_player_page.dart';
import 'package:chengyu_app/features/music/player/music_player_stage.dart';
import 'package:chengyu_app/features/music/session/music_library_controller.dart';
import 'package:chengyu_app/features/music/session/music_library_store.dart';
import 'package:chengyu_app/features/music/session/music_player_mode.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_ios_files.dart';
import '../support/fake_music_library.dart';
import '../support/fake_music_playback.dart';

Future<void> _pumpShell(
  WidgetTester tester, {
  required FakeMusicPlaybackEngine engine,
  required MediaTaskStore tasks,
  required MusicPlaybackSession session,
  MusicPlayerModeController? mode,
  MusicLibraryController? library,
}) async {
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
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: AppShell(
              files: FakeIosFiles(),
              playback: engine,
              mediaTasks: tasks,
              musicSession: session,
              musicLibrary: library,
              musicPlayerMode: mode,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

MusicPlaybackSession _newSession(FakeMusicPlaybackEngine engine) {
  final session = MusicPlaybackSession(
    engine: engine,
    progressStore: MemoryMusicProgressStore(),
    sessionStore: MemoryMusicSessionStore(),
    audioFocus: const NoopAudioFocusService(),
  );
  addTearDown(session.dispose);
  return session;
}

MediaTaskStore _newTasks() {
  final tasks = MediaTaskStore(runner: _NoopRunner(), history: _NullHistory());
  addTearDown(tasks.dispose);
  return tasks;
}

void main() {
  testWidgets('支持播放的平台显示音乐磁贴与底部音乐 tab，点击磁贴切到音乐首页', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _newSession(engine);
    final tasks = _newTasks();
    await _pumpShell(tester, engine: engine, tasks: tasks, session: session);

    final tabBar = tester.widget<PixelTabBar>(find.byType(PixelTabBar));
    expect(tabBar.items.map((item) => item.label), [
      '首页',
      '书签',
      '音乐',
      '工具',
      '设置',
    ]);
    expect(find.byKey(const ValueKey('home-tile-music')), findsOneWidget);
    // 顶部模块条不再内嵌音乐模块，只保留磁贴入口。
    final topTabs = tester.widget<PixelTopTabs>(find.byType(PixelTopTabs));
    expect(topTabs.labels, isNot(contains('音乐')));

    await tester.tap(find.byKey(const ValueKey('home-tile-music')));
    await tester.pumpAndSettle();
    expect(tester.widget<PixelTabBar>(find.byType(PixelTabBar)).index, 2);
    expect(find.byType(MusicHomePage), findsOneWidget);
    expect(find.byKey(const ValueKey('music-home-search')), findsOneWidget);
    expect(find.text('最近播放'), findsOneWidget);
  });

  testWidgets('不支持本地播放的平台隐藏音乐 tab 与磁贴', (tester) async {
    final engine = FakeMusicPlaybackEngine(supported: false);
    final session = _newSession(engine);
    final tasks = _newTasks();
    await _pumpShell(tester, engine: engine, tasks: tasks, session: session);

    final tabBar = tester.widget<PixelTabBar>(find.byType(PixelTabBar));
    expect(tabBar.items.map((item) => item.label), ['首页', '书签', '工具', '设置']);
    expect(find.byKey(const ValueKey('home-tile-music')), findsNothing);
    expect(find.text('音乐'), findsNothing);
  });

  testWidgets('侧边栏听歌模式切到仿汽水：音乐 tab 变竖滑播放器并隐藏迷你条', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _newSession(engine);
    await session.playQueue([
      const MusicTrack(
        title: '第一首',
        location: DownloadLocation.file('/a.m4a'),
        artist: '作者甲',
        source: '抖音',
      ),
      const MusicTrack(
        title: '第二首',
        location: DownloadLocation.file('/b.m4a'),
        artist: '作者乙',
        source: '抖音',
      ),
    ], startIndex: 0);
    final tasks = _newTasks();
    final mode = MusicPlayerModeController(store: MemoryMusicPlayerModeStore());
    addTearDown(mode.dispose);
    await _pumpShell(
      tester,
      engine: engine,
      tasks: tasks,
      session: session,
      mode: mode,
    );

    // 经典模式：音乐 tab 是音乐首页，首页仍有迷你条。
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MusicHomePage), findsOneWidget);
    expect(find.byKey(const ValueKey('music-mini-player')), findsOneWidget);

    // 回首页打开侧边栏，切到「仿汽水模式」。
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('首页')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-menu')));
    await tester.pumpAndSettle();
    expect(find.text('仿汽水音乐'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('drawer-mode-soda')));
    await tester.pumpAndSettle();
    expect(mode.mode, MusicPlayerMode.soda);
    expect(tester.widget<PixelDrawer>(find.byType(PixelDrawer)).open, isTrue);
    await tester.tap(find.byKey(const ValueKey('open-menu')));
    await tester.pumpAndSettle();

    // 仿汽水模式：音乐 tab 是竖滑播放器，且不再显示迷你条。
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerStage), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-feed')), findsOneWidget);
    expect(find.byType(MusicHomePage), findsNothing);
    expect(find.byKey(const ValueKey('music-mini-player')), findsNothing);
    expect(find.byKey(const ValueKey('soda-title')), findsWidgets);

    // 切到其它 tab 迷你条恢复，点击迷你条按仿汽水皮肤打开全屏页。
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('首页')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('music-mini-player')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('music-mini-player')));
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-feed')), findsOneWidget);
  });

  testWidgets('仿汽水音乐 tab 空态提供本地音乐与已下载入口，顶栏进音乐库与搜索', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _newSession(engine);
    final tasks = _newTasks();
    final library = MusicLibraryController(
      library: FakeMusicLibrary(),
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(library.dispose);
    final mode = MusicPlayerModeController(
      store: MemoryMusicPlayerModeStore(),
      initial: MusicPlayerMode.soda,
    );
    addTearDown(mode.dispose);
    await _pumpShell(
      tester,
      engine: engine,
      tasks: tasks,
      session: session,
      mode: mode,
      library: library,
    );

    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-empty-title')), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-empty-local')), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-empty-downloaded')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('soda-empty-local')));
    await tester.pumpAndSettle();
    expect(find.byType(LocalMusicPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('soda-empty-downloaded')));
    await tester.pumpAndSettle();
    expect(find.byType(DownloadedMusicPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('soda-library')));
    await tester.pumpAndSettle();
    expect(find.byType(MusicHomePage), findsOneWidget);
    expect(find.text('音乐'), findsWidgets);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('soda-search')));
    await tester.pumpAndSettle();
    expect(find.byType(MusicSearchPage), findsOneWidget);
  });
}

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
