import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/app/app_shell.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/music_library/music_library.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/capabilities/vault/vault.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/music/pages/downloaded_music_page.dart';
import 'package:chengyu_app/features/music/pages/local_music_page.dart';
import 'package:chengyu_app/features/music/pages/music_home_page.dart';
import 'package:chengyu_app/features/music/pages/music_search_page.dart';
import 'package:chengyu_app/features/music/player/music_player_page.dart';
import 'package:chengyu_app/features/music/player/music_player_stage.dart';
import 'package:chengyu_app/features/music/session/music_cover_color.dart';
import 'package:chengyu_app/features/music/session/music_library_controller.dart';
import 'package:chengyu_app/features/music/session/music_library_store.dart';
import 'package:chengyu_app/features/music/session/music_player_mode.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';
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
  MediaSettingsStore? settings,
  FakeViewPadding? padding,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  if (padding != null) tester.view.padding = padding;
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
              settings: settings,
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

  testWidgets('仿汽水音乐封面取色只在音乐 tab 与全屏 page 生效，且整屏滑动铺满', (tester) async {
    MusicCoverColorCache.resetForTest();
    addTearDown(MusicCoverColorCache.resetForTest);
    const green = Color(0xFF22AA55);
    MusicCoverColorCache.loaderOverride = (_) async => green;
    final engine = FakeMusicPlaybackEngine();
    final session = _newSession(engine);
    await session.playQueue([
      const MusicTrack(
        title: '第一首',
        location: DownloadLocation.file('/a.m4a'),
        artist: '作者甲',
        source: '抖音',
        cover: 'https://example.com/a.jpg',
      ),
    ], startIndex: 0);
    final tasks = _newTasks();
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
      padding: const FakeViewPadding(top: 24, bottom: 16),
    );
    final tinted = coverTintedTheme(defaultTheme, green);
    expect(
      tester.element(find.byType(PixelTabBar)).tokens.colors.page,
      defaultTheme.tokens.colors.page,
    );

    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    final feed = find.byKey(const ValueKey('soda-feed'));
    expect(feed, findsOneWidget);
    // 封面取色只在仿汽水音乐 tab 内生效。
    expect(tester.element(feed).tokens.colors.page, tinted.tokens.colors.page);
    // 页面与背景画满整个屏幕，不留在顶部栏 / tab 栏之间（即使有系统栏 padding）。
    const screen = Rect.fromLTWH(0, 0, 390, 844);
    expect(tester.getRect(feed), screen);
    expect(
      tester.getRect(find.byKey(const ValueKey('soda-page-bg-file:/a.m4a'))),
      screen,
    );
    expect(
      tester.widget<PixelTabBar>(find.byType(PixelTabBar)).overlay,
      isTrue,
    );
    final tabBarRect = tester.getRect(find.byType(PixelTabBar));
    expect(
      tester.getRect(find.byKey(const ValueKey('soda-progress'))).bottom,
      lessThanOrEqualTo(tabBarRect.top),
    );

    // 切到其它 tab 后恢复主题原配色，普通 tab 栏恢复。
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('首页')),
    );
    await tester.pumpAndSettle();
    expect(
      tester.element(find.byType(PixelTabBar)).tokens.colors.page,
      defaultTheme.tokens.colors.page,
    );
    expect(
      tester.widget<PixelTabBar>(find.byType(PixelTabBar)).overlay,
      isFalse,
    );
    expect(find.byKey(const ValueKey('music-mini-player')), findsOneWidget);

    // 从其它 tab 打开的全屏仿汽水播放页使用封面取色，返回后恢复主题。
    await tester.tap(find.byKey(const ValueKey('music-mini-player')));
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsOneWidget);
    expect(
      tester
          .element(find.byKey(const ValueKey('soda-feed')))
          .tokens
          .colors
          .page,
      tinted.tokens.colors.page,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      tester.element(find.byType(PixelTabBar)).tokens.colors.page,
      defaultTheme.tokens.colors.page,
    );

    // 从音乐 tab 进入的二级页仍由主题控制。
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('soda-library')));
    await tester.pumpAndSettle();
    expect(find.byType(MusicHomePage), findsOneWidget);
    expect(
      tester.element(find.byType(MusicHomePage)).tokens.colors.page,
      defaultTheme.tokens.colors.page,
    );
  });

  testWidgets('仿汽水音乐 tab 每首歌的进度条属于各自页面并随切歌滑动', (tester) async {
    MusicCoverColorCache.resetForTest();
    addTearDown(MusicCoverColorCache.resetForTest);
    MusicCoverColorCache.loaderOverride = (_) async => null;
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 1),
    );
    final session = _newSession(engine);
    await session.playQueue([
      const MusicTrack(
        title: '第一首',
        location: DownloadLocation.file('/a.m4a'),
        artist: '作者甲',
        source: '抖音',
        duration: Duration(minutes: 1),
      ),
      const MusicTrack(
        title: '第二首',
        location: DownloadLocation.file('/b.m4a'),
        artist: '作者乙',
        source: '抖音',
        duration: Duration(minutes: 3),
      ),
    ], startIndex: 0);
    final tasks = _newTasks();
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
    );
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();

    final pageA = find.byKey(const ValueKey('soda-page-file:/a.m4a'));
    final progressA = find.descendant(
      of: pageA,
      matching: find.byKey(const ValueKey('soda-progress')),
    );
    expect(progressA, findsOneWidget);
    final before = tester.getRect(progressA);
    final tabBarRect = tester.getRect(find.byType(PixelTabBar));
    expect(before.bottom, lessThanOrEqualTo(tabBarRect.top));

    // 按住页面往上拖一部分但不松手：进度条随当前页一起向上移动。
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('soda-feed'))),
    );
    await gesture.moveBy(const Offset(0, -220));
    await tester.pump();
    final during = tester.getRect(
      find.descendant(
        of: pageA,
        matching: find.byKey(const ValueKey('soda-progress')),
      ),
    );
    expect(during.top, lessThan(before.top - 80));

    // 滑上来的下一首页面也有自己的进度条：显示该曲时长与 0 进度。
    final pageB = find.byKey(const ValueKey('soda-page-file:/b.m4a'));
    expect(
      find.descendant(
        of: pageB,
        matching: find.byKey(const ValueKey('soda-progress')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: pageB, matching: find.text('03:00')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: pageB, matching: find.text('00:00')),
      findsOneWidget,
    );

    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-page-file:/a.m4a')), findsOneWidget);
  });

  testWidgets('仿汽水音乐 tab 的更多面板盖住底部 tab 栏，系统返回先关面板', (tester) async {
    MusicCoverColorCache.resetForTest();
    addTearDown(MusicCoverColorCache.resetForTest);
    MusicCoverColorCache.loaderOverride = (_) async => null;
    final engine = FakeMusicPlaybackEngine();
    final session = _newSession(engine);
    await session.playQueue([
      const MusicTrack(
        title: '第一首',
        location: DownloadLocation.file('/a.m4a'),
        artist: '作者甲',
        source: '抖音',
      ),
    ], startIndex: 0);
    final tasks = _newTasks();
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
      padding: const FakeViewPadding(bottom: 16),
    );
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('soda-more')));
    await tester.pumpAndSettle();
    final sheet = find.byKey(const ValueKey('soda-more-sheet'));
    expect(sheet, findsOneWidget);
    final sheetRect = tester.getRect(sheet);
    final tabBarRect = tester.getRect(find.byType(PixelTabBar));
    // 面板底部延伸到系统导航栏上方，完整覆盖 tab 栏所在区域。
    expect(sheetRect.bottom, 844 - 16);
    expect(sheetRect.top, lessThan(tabBarRect.top));
    expect(sheetRect.left, 0);
    expect(sheetRect.right, 390);
    // 命中测试：tab 栏位置最上层是面板遮罩 / 面板，而不是 tab 栏的「首页」文字。
    final homeLabel = tester.renderObject(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('首页')),
    );
    final hit = tester.hitTestOnBinding(Offset(60, tabBarRect.center.dy));
    expect(hit.path.any((entry) => entry.target == homeLabel), isFalse);

    // tab 内系统返回只关闭面板，不切换 tab 也不触发退出确认。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-more-sheet')), findsNothing);
    expect(find.byKey(const ValueKey('soda-feed')), findsOneWidget);
    expect(find.text('再返回一次回到桌面'), findsNothing);
  });

  testWidgets('仿汽水音乐 tab 无封面回退主题配色，切回经典恢复普通 tab 栏', (tester) async {
    MusicCoverColorCache.resetForTest();
    addTearDown(MusicCoverColorCache.resetForTest);
    MusicCoverColorCache.loaderOverride = (_) async => null;
    final engine = FakeMusicPlaybackEngine();
    final session = _newSession(engine);
    await session.playQueue([
      const MusicTrack(
        title: '无封面',
        location: DownloadLocation.file('/a.m4a'),
        artist: '作者甲',
        source: '抖音',
        cover: 'https://example.com/missing.jpg',
      ),
    ], startIndex: 0);
    final tasks = _newTasks();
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
    );
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    final feed = find.byKey(const ValueKey('soda-feed'));
    expect(feed, findsOneWidget);
    expect(
      tester.element(feed).tokens.colors.page,
      defaultTheme.tokens.colors.page,
    );
    expect(
      tester.widget<PixelTabBar>(find.byType(PixelTabBar)).overlay,
      isTrue,
    );
    expect(tester.getRect(feed), const Rect.fromLTWH(0, 0, 390, 844));

    await tester.tap(find.byKey(const ValueKey('soda-mode-toggle')));
    await tester.pumpAndSettle();
    expect(mode.mode, MusicPlayerMode.classic);
    expect(find.byType(MusicHomePage), findsOneWidget);
    expect(
      tester.widget<PixelTabBar>(find.byType(PixelTabBar)).overlay,
      isFalse,
    );
  });

  testWidgets('打开 app 后点音乐 tab 丢弃上次会话快照并重新生成 9 首本地推荐流', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final oldTracks = [
      for (var i = 1; i <= 40; i += 1)
        MusicTrack(
          title: '旧队列$i',
          location: DownloadLocation.file('/old/$i.m4a'),
          source: '本地音乐',
          filePath: '/old/$i.m4a',
        ),
    ];
    final sessionStore = MemoryMusicSessionStore()
      ..snapshot = MusicSessionSnapshot(
        queue: oldTracks,
        index: 12,
        position: Duration.zero,
        speed: 1,
        repeatMode: MusicRepeatMode.off,
        shuffle: false,
      );
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: sessionStore,
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    await session.init();
    expect(session.restoredFromSnapshot, isTrue);
    expect(session.queue, hasLength(40));

    final tasks = _newTasks();
    final library = MusicLibraryController(
      library: FakeMusicLibrary(
        permission: MusicLibraryPermission.granted,
        allItems: [
          for (var i = 1; i <= 12; i += 1)
            LocalMusicItem(
              id: 'local-$i',
              uri: 'content://media/$i',
              title: '本地推荐$i',
              artist: '作者$i',
              filePath: '/local/$i.mp3',
            ),
        ],
      ),
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(library.dispose);
    final settings = MediaSettingsStore(
      sink: _MemorySettingsSink(),
      vault: _EmptyVault(),
    );
    await settings.init();
    addTearDown(settings.dispose);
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
      settings: settings,
    );

    // 还在首页时不会后台替换恢复出来的旧队列。
    expect(session.queue, hasLength(40));
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    expect(session.isFeedQueue, isTrue);
    expect(session.queue, hasLength(9));
    expect(session.restoredFromSnapshot, isFalse);
    expect(
      session.queue.every((track) => track.title.startsWith('本地推荐')),
      isTrue,
    );
    await session.flush();
    expect(sessionStore.snapshot, isNull);

    // 同一轮 app 内切去其它 tab 再切回音乐 tab，保留当前推荐流。
    final firstKeys = session.queue.map((track) => track.progressKey).toList();
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('首页')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(session.queue.map((track) => track.progressKey).toList(), firstKeys);
  });

  testWidgets('仿汽水音乐 tab 空态提供本地音乐与已下载入口，顶栏进音乐库与搜索', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _newSession(engine);
    final tasks = _newTasks();
    final settings = MediaSettingsStore(
      sink: _MemorySettingsSink(),
      vault: _EmptyVault(),
    );
    await settings.init();
    await settings.setMusicFeedSource('custom');
    addTearDown(settings.dispose);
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
      settings: settings,
    );

    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-empty-title')), findsOneWidget);
    expect(
      tester
          .element(find.byKey(const ValueKey('soda-empty-title')))
          .tokens
          .colors
          .page,
      defaultTheme.tokens.colors.page,
    );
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

class _MemorySettingsSink implements MediaSettingsSink {
  MediaSettings settings = const MediaSettings();

  @override
  Future<MediaSettings> load() async => settings;

  @override
  Future<void> save(MediaSettings value) async {
    settings = value;
  }
}

class _EmptyVault implements CredentialVault {
  @override
  bool get supported => true;

  @override
  Future<Map<String, String>> loadAll() async => const {};

  @override
  Future<void> save(String platform, String value) async {}

  @override
  Future<void> remove(String platform) async {}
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
