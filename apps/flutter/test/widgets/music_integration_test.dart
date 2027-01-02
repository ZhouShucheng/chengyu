import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/app/app_route_tracker.dart';
import 'package:chengyu_app/app/app_shell.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/music_library/music_library.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/capabilities/system/system_navigation.dart';
import 'package:chengyu_app/capabilities/vault/vault.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/music/pages/downloaded_music_page.dart';
import 'package:chengyu_app/features/music/pages/local_music_page.dart';
import 'package:chengyu_app/features/music/pages/music_mine_tab.dart';
import 'package:chengyu_app/features/music/pages/music_tab_page.dart';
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
import 'package:chengyu_app/features/music/widgets/music_overlay_host.dart';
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
  MusicPlaybackSession? feedSession,
  MusicPlayerModeController? mode,
  MusicLibraryController? library,
  MediaSettingsStore? settings,
  FakeViewPadding? padding,
  SystemNavigation? systemNavigation,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  if (padding != null) tester.view.padding = padding;
  addTearDown(tester.view.reset);
  final modeController =
      mode ?? MusicPlayerModeController(store: MemoryMusicPlayerModeStore());
  if (mode == null) addTearDown(modeController.dispose);
  final navigatorKey = GlobalKey<NavigatorState>();
  final routeTracker = AppRouteTracker();
  addTearDown(routeTracker.dispose);
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: true,
      child: AppThemeScope(
        theme: defaultTheme,
        child: AppUiScope(
          slots: AppUiSlots.empty,
          child: MusicPlayerModeScope(
            controller: modeController,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              navigatorKey: navigatorKey,
              navigatorObservers: [routeTracker],
              builder: (context, child) => MusicOverlayHost(
                session: session,
                navigatorKey: navigatorKey,
                routeTracker: routeTracker,
                child: child ?? const SizedBox.shrink(),
              ),
              home: AppShell(
                files: FakeIosFiles(),
                systemNavigation: systemNavigation,
                playback: engine,
                mediaTasks: tasks,
                musicSession: session,
                musicFeedSession: feedSession,
                musicLibrary: library,
                musicPlayerMode: modeController,
                settings: settings,
              ),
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

MusicPlaybackSession _newFeedSession(FakeMusicPlaybackEngine engine) {
  final session = MusicPlaybackSession(
    engine: engine,
    progressStore: MemoryMusicProgressStore(),
    sessionStore: MemoryMusicSessionStore(),
    audioFocus: const NoopAudioFocusService(),
    snapshotEnabled: false,
  );
  addTearDown(session.dispose);
  return session;
}

MediaTaskStore _newTasks() {
  final tasks = MediaTaskStore(runner: _NoopRunner(), history: _NullHistory());
  addTearDown(tasks.dispose);
  return tasks;
}

Future<void> _switchMusicModeFromDrawer(
  WidgetTester tester,
  MusicPlayerMode mode,
) async {
  await tester.tap(find.byKey(const ValueKey('music-open-menu')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('drawer-mode-${mode.name}')));
  await tester.pumpAndSettle();
  await tester.tapAt(const Offset(380, 400));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('支持播放的平台显示音乐磁贴与底部音乐 tab，点击磁贴切到统一音乐页', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _newSession(engine);
    final tasks = _newTasks();
    await _pumpShell(tester, engine: engine, tasks: tasks, session: session);

    final tabBar = tester.widget<PixelTabBar>(find.byType(PixelTabBar));
    expect(tabBar.items.map((item) => item.label), [
      '首页',
      '视频',
      '音乐',
      '工具',
      '设置',
    ]);
    expect(find.byKey(const ValueKey('home-tile-music')), findsOneWidget);
    expect(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('music-tab-cover')), findsOneWidget);
    // 顶部模块条不再内嵌音乐模块，只保留磁贴入口。
    final topTabs = tester.widget<PixelTopTabs>(find.byType(PixelTopTabs));
    expect(topTabs.labels, isNot(contains('音乐')));

    await tester.tap(find.byKey(const ValueKey('home-tile-music')));
    await tester.pumpAndSettle();
    expect(tester.widget<PixelTabBar>(find.byType(PixelTabBar)).index, 2);
    expect(find.byKey(const ValueKey('music-tab-cover')), findsOneWidget);
    expect(find.byType(MusicTabPage), findsOneWidget);
    final musicTabs = tester.widget<PixelTopTabs>(
      find.byKey(const ValueKey('music-top-tabs')),
    );
    expect(musicTabs.labels, ['歌单', '榜单', '推荐', '我的', '音乐库']);
    expect(musicTabs.selected, 2);
    expect(find.byKey(const ValueKey('music-open-menu')), findsOneWidget);
    expect(find.byKey(const ValueKey('music-top-search')), findsOneWidget);
  });

  testWidgets('不支持本地播放的平台隐藏音乐 tab 与磁贴', (tester) async {
    final engine = FakeMusicPlaybackEngine(supported: false);
    final session = _newSession(engine);
    final tasks = _newTasks();
    await _pumpShell(tester, engine: engine, tasks: tasks, session: session);

    final tabBar = tester.widget<PixelTabBar>(find.byType(PixelTabBar));
    expect(tabBar.items.map((item) => item.label), ['首页', '工具', '设置']);
    expect(find.byKey(const ValueKey('home-tile-music')), findsNothing);
    expect(find.text('音乐'), findsNothing);
    expect(find.text('视频'), findsNothing);
  });

  testWidgets('侧边栏听歌模式切到仿汽水：推荐流与歌单播放器独立，迷你条与全屏页可切换', (tester) async {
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
    final feedSession = _newFeedSession(engine);
    await feedSession.playFeedQueue([
      const MusicTrack(
        title: '推荐曲',
        location: DownloadLocation.file('/feed.m4a'),
        artist: '推荐歌手',
        source: '本地音乐',
      ),
    ], autoPlay: false);
    final tasks = _newTasks();
    final mode = MusicPlayerModeController(store: MemoryMusicPlayerModeStore());
    addTearDown(mode.dispose);
    await _pumpShell(
      tester,
      engine: engine,
      tasks: tasks,
      session: session,
      feedSession: feedSession,
      mode: mode,
    );

    // 经典模式：音乐 tab 已是统一音乐页（默认推荐 tab），普通播放器迷你条仍在。
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MusicTabPage), findsOneWidget);
    expect(
      tester
          .widget<PixelTopTabs>(find.byKey(const ValueKey('music-top-tabs')))
          .selected,
      2,
    );
    expect(find.byKey(const ValueKey('music-mini-player')), findsOneWidget);

    // 回首页打开侧边栏，切到「仿汽水模式」：普通播放器继续播放。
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
    await tester.tap(find.byKey(const ValueKey('open-menu')));
    await tester.pumpAndSettle();

    // 仿汽水模式：推荐 tab 保持独立推荐流播放器（暂停），普通播放器仍在播放。
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MusicTabPage), findsOneWidget);
    expect(find.byType(MusicPlayerStage), findsWidgets);
    expect(find.byKey(const ValueKey('soda-feed')), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-title')), findsWidgets);
    expect(session.playing, isTrue);
    expect(feedSession.playing, isFalse);
    // 普通播放器在播时，底部 tab 栏上方显示它的迷你条。
    expect(find.byKey(const ValueKey('music-mini-player')), findsOneWidget);

    // 点推荐流播放：普通播放器消失，迷你条消失。
    await tester.tap(find.byKey(const ValueKey('soda-tab-play')));
    await tester.pumpAndSettle();
    expect(feedSession.playing, isTrue);
    expect(session.hasTrack, isFalse);
    expect(find.byKey(const ValueKey('music-mini-player')), findsNothing);

    // 推荐流播放时切到其它 tab 也没有迷你条。
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('首页')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('music-mini-player')), findsNothing);
    expect(feedSession.playing, isTrue);

    // 切回音乐 tab 推荐流保留当前曲。
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(feedSession.currentTrack?.title, '推荐曲');
  });

  testWidgets('从根 tab 进出全屏播放页后底部栏高度与安全区保持不变', (tester) async {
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
    await _pumpShell(
      tester,
      engine: engine,
      tasks: tasks,
      session: session,
      padding: const FakeViewPadding(top: 24, bottom: 24),
    );
    final tabBar = find.byType(PixelTabBar);
    final before = tester.getRect(tabBar);
    expect(
      before.height,
      greaterThan(defaultTheme.tokens.metrics.tabBarHeight),
    );
    expect(find.byKey(const ValueKey('music-mini-player')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('music-mini-player')));
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('music-collapse')));
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsNothing);
    expect(tester.getRect(tabBar), before);
    final tabContext = tester.element(tabBar);
    expect(MediaQuery.paddingOf(tabContext).bottom, 24);
  });

  testWidgets('推荐流播放中普通会话开始加载时不会被推荐流通知清空', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _newSession(engine);
    final feedSession = _newFeedSession(engine);
    await feedSession.playFeedQueue([
      const MusicTrack(
        title: '推荐曲',
        location: DownloadLocation.file('/feed.m4a'),
        artist: '推荐歌手',
        source: '本地音乐',
      ),
    ], startIndex: 0);
    expect(feedSession.playing, isTrue);
    final feedController = engine.opened['/feed.m4a']!;
    final tasks = _newTasks();
    await _pumpShell(
      tester,
      engine: engine,
      tasks: tasks,
      session: session,
      feedSession: feedSession,
    );

    final future = session.playQueue([
      const MusicTrack(
        title: '普通曲',
        location: DownloadLocation.file('/normal.m4a'),
        artist: '普通歌手',
        source: '本地音乐',
      ),
    ], startIndex: 0);
    // 普通会话队列已建立但还在打开音频；此时推荐流仍有位置 / 状态通知。
    expect(session.hasTrack, isTrue);
    expect(session.playing, isFalse);
    feedController.setPosition(const Duration(seconds: 5));
    await tester.pump();
    await future;
    await tester.pumpAndSettle();
    expect(session.hasTrack, isTrue);
    expect(session.playing, isTrue);
    expect(feedSession.playing, isFalse);
  });

  testWidgets('经典模式播放推荐流队列不在音乐缩略图显示均衡器', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _newSession(engine);
    final feedSession = _newFeedSession(engine);
    await feedSession.playFeedQueue([
      const MusicTrack(
        title: '推荐曲',
        location: DownloadLocation.file('/feed.m4a'),
        artist: '推荐歌手',
        source: '本地音乐',
      ),
    ], startIndex: 0);
    final tasks = _newTasks();
    await _pumpShell(
      tester,
      engine: engine,
      tasks: tasks,
      session: session,
      feedSession: feedSession,
    );
    if (!feedSession.playing) {
      await feedSession.togglePlay();
      await tester.pump();
    }
    expect(feedSession.playing, isTrue);
    expect(find.byKey(const ValueKey('music-tab-equalizer')), findsNothing);
  });

  testWidgets('仿汽水推荐流播放切到其它 tab 显示封面均衡器，普通播放器点播不显示', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _newSession(engine);
    final feedSession = _newFeedSession(engine);
    await feedSession.playFeedQueue([
      const MusicTrack(
        title: '推荐曲',
        location: DownloadLocation.file('/feed.m4a'),
        artist: '推荐歌手',
        source: '本地音乐',
      ),
    ], startIndex: 0);
    expect(feedSession.playing, isTrue);
    final tasks = _newTasks();
    final mode = MusicPlayerModeController(
      store: MemoryMusicPlayerModeStore(MusicPlayerMode.soda),
      initial: MusicPlayerMode.soda,
    );
    addTearDown(mode.dispose);
    await _pumpShell(
      tester,
      engine: engine,
      tasks: tasks,
      session: session,
      feedSession: feedSession,
      mode: mode,
    );

    final equalizer = find.byKey(const ValueKey('music-tab-equalizer'));
    expect(equalizer, findsOneWidget);
    for (var i = 0; i < 3; i += 1) {
      expect(
        find.byKey(ValueKey('music-tab-equalizer-bar-$i')),
        findsOneWidget,
      );
    }

    // 暂停推荐流：均衡器隐藏；恢复播放后重新出现。
    await feedSession.pause();
    await tester.pump();
    expect(equalizer, findsNothing);
    await feedSession.togglePlay();
    await tester.pump();
    expect(equalizer, findsOneWidget);

    // 普通播放器点播（本地音乐 / 收藏 / 歌单 / 榜单）：推荐流暂停，不显示。
    await session.playQueue([
      const MusicTrack(
        title: '普通曲',
        location: DownloadLocation.file('/normal.m4a'),
        artist: '普通歌手',
        source: '本地音乐',
      ),
    ], startIndex: 0);
    await tester.pump();
    expect(session.playing, isTrue);
    expect(feedSession.playing, isFalse);
    expect(equalizer, findsNothing);

    // 再回推荐流播放：关闭普通播放器，均衡器恢复；在音乐 tab 内由播放圆键替代封面。
    await feedSession.togglePlay();
    await tester.pumpAndSettle();
    expect(feedSession.playing, isTrue);
    expect(session.hasTrack, isFalse);
    expect(equalizer, findsOneWidget);
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-tab-play')), findsOneWidget);
    expect(equalizer, findsNothing);
  });

  testWidgets('封面取色只在推荐 tab 与全屏 page 生效，顶部 tab 与其它顶部 tab 保持外层主题', (
    tester,
  ) async {
    MusicCoverColorCache.resetForTest();
    addTearDown(MusicCoverColorCache.resetForTest);
    const green = Color(0xFF22AA55);
    MusicCoverColorCache.loaderOverride = (_) async => green;
    final engine = FakeMusicPlaybackEngine();
    final session = _newSession(engine);
    await session.playQueue([
      const MusicTrack(
        title: '歌单曲',
        location: DownloadLocation.file('/b.m4a'),
        artist: '作者甲',
        source: '抖音',
        cover: 'https://example.com/b.jpg',
      ),
    ], startIndex: 0);
    final feedSession = _newFeedSession(engine);
    await feedSession.playFeedQueue([
      const MusicTrack(
        title: '第一首',
        location: DownloadLocation.file('/a.m4a'),
        artist: '作者甲',
        source: '抖音',
        cover: 'https://example.com/a.jpg',
      ),
    ], autoPlay: false);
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
      feedSession: feedSession,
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
    // 只有推荐 tab 内容使用封面取色；顶部 tab 栏仍是外层主题。
    expect(tester.element(feed).tokens.colors.page, tinted.tokens.colors.page);
    expect(
      tester
          .element(find.byKey(const ValueKey('music-top-tabs')))
          .tokens
          .colors
          .page,
      defaultTheme.tokens.colors.page,
    );
    // 推荐内容在顶部 tab 栏下方与底部 tab 栏上方，不覆盖两者。
    final topTabsRect = tester.getRect(
      find.byKey(const ValueKey('music-top-tabs')),
    );
    final tabBarRect = tester.getRect(find.byType(PixelTabBar));
    expect(tester.getRect(feed).top, greaterThanOrEqualTo(topTabsRect.bottom));
    expect(tester.getRect(feed).bottom, lessThanOrEqualTo(tabBarRect.top));
    expect(
      tester.getRect(find.byKey(const ValueKey('soda-page-bg-file:/a.m4a'))),
      tester.getRect(feed),
    );
    expect(
      tester.widget<PixelTabBar>(find.byType(PixelTabBar)).overlay,
      isFalse,
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('soda-progress'))).bottom,
      lessThanOrEqualTo(tabBarRect.top),
    );

    // 切到顶部「我的」tab：内容跟随外层主题，顶部 tab 栏固定置顶。
    await tester.tap(find.byKey(const ValueKey('music-top-tab-3')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<PixelTopTabs>(find.byKey(const ValueKey('music-top-tabs')))
          .selected,
      3,
    );
    expect(
      tester
          .element(find.byKey(const ValueKey('music-tab-page-3')))
          .tokens
          .colors
          .page,
      defaultTheme.tokens.colors.page,
    );
    expect(find.byKey(const ValueKey('music-home-recent')), findsOneWidget);

    // 回推荐 tab，切到其它底部 tab 后恢复主题原配色。
    await tester.tap(find.byKey(const ValueKey('music-top-tab-2')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('首页')),
    );
    await tester.pumpAndSettle();
    expect(
      tester.element(find.byType(PixelTabBar)).tokens.colors.page,
      defaultTheme.tokens.colors.page,
    );
    expect(find.byKey(const ValueKey('music-tab-cover')), findsOneWidget);
    expect(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
      findsOneWidget,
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
  });

  testWidgets('仿汽水音乐 tab 每首歌的进度条属于各自页面并随切歌滑动', (tester) async {
    MusicCoverColorCache.resetForTest();
    addTearDown(MusicCoverColorCache.resetForTest);
    MusicCoverColorCache.loaderOverride = (_) async => null;
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 1),
    );
    final session = _newSession(engine);
    final feedSession = _newFeedSession(engine);
    await feedSession.playFeedQueue([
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
      feedSession: feedSession,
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
    // 时间在进度条上方，且进度条靠近底栏（只留小间距）。
    final elapsedA = tester.getRect(
      find.descendant(
        of: pageA,
        matching: find.byKey(const ValueKey('soda-elapsed')),
      ),
    );
    final totalA = tester.getRect(
      find.descendant(
        of: pageA,
        matching: find.byKey(const ValueKey('soda-total')),
      ),
    );
    expect(elapsedA.bottom, lessThanOrEqualTo(before.top));
    expect(totalA.bottom, lessThanOrEqualTo(before.top));
    final tokens = tester.element(progressA).tokens;
    expect(
      tabBarRect.top - before.bottom,
      lessThanOrEqualTo(tokens.metrics.sm),
    );

    final play = find.byKey(const ValueKey('soda-tab-play'));
    expect(tester.getRect(play).size, const Size(52, 52));
    final ring = tester.widget<Container>(
      find.descendant(of: play, matching: find.byType(Container)).first,
    );
    final ringBorder =
        ((ring.decoration! as BoxDecoration).border! as Border).top;
    expect(ringBorder.width, tokens.soda.tabPlayStroke);
    expect(ringBorder.color, tokens.soda.foreground);
    final playIcon = tester.widget<PixelIcon>(
      find.descendant(of: play, matching: find.byType(PixelIcon)),
    );
    expect(playIcon.size, tokens.soda.tabPlayIconSize);
    expect(playIcon.color, tokens.soda.foreground);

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
    final feedSession = _newFeedSession(engine);
    await feedSession.playFeedQueue([
      const MusicTrack(
        title: '第一首',
        location: DownloadLocation.file('/a.m4a'),
        artist: '作者甲',
        source: '抖音',
      ),
    ], autoPlay: false);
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
      feedSession: feedSession,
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

  testWidgets('无封面回退主题配色，切换听歌模式保持推荐流与统一页', (tester) async {
    MusicCoverColorCache.resetForTest();
    addTearDown(MusicCoverColorCache.resetForTest);
    MusicCoverColorCache.loaderOverride = (_) async => null;
    final engine = FakeMusicPlaybackEngine();
    final session = _newSession(engine);
    final feedSession = _newFeedSession(engine);
    await feedSession.playFeedQueue([
      const MusicTrack(
        title: '无封面',
        location: DownloadLocation.file('/a.m4a'),
        artist: '作者甲',
        source: '抖音',
        cover: 'https://example.com/missing.jpg',
      ),
    ], autoPlay: false);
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
      feedSession: feedSession,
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
      isFalse,
    );
    final feedRect = tester.getRect(feed);
    expect(
      feedRect.top,
      greaterThanOrEqualTo(
        tester.getRect(find.byKey(const ValueKey('music-top-tabs'))).bottom,
      ),
    );

    await _switchMusicModeFromDrawer(tester, MusicPlayerMode.classic);
    expect(mode.mode, MusicPlayerMode.classic);
    expect(find.byType(MusicTabPage), findsOneWidget);
    expect(find.byKey(const ValueKey('music-turntable')), findsOneWidget);
    expect(find.byType(MusicMineTab), findsNothing);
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
    final feedSession = _newFeedSession(engine);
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
      feedSession: feedSession,
      mode: mode,
      library: library,
      settings: settings,
    );

    // 仿汽水模式启动时不恢复普通播放器的旧会话快照。
    await session.flush();
    expect(session.hasTrack, isFalse);
    expect(session.restoredFromSnapshot, isFalse);
    expect(sessionStore.snapshot, isNull);

    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    expect(feedSession.isFeedQueue, isTrue);
    expect(feedSession.queue, hasLength(9));
    expect(
      feedSession.queue.every((track) => track.title.startsWith('本地推荐')),
      isTrue,
    );
    expect(feedSession.playing, isTrue);
    await feedSession.flush();
    expect(find.byKey(const ValueKey('music-mini-player')), findsNothing);

    // 同一轮 app 内切去其它 tab 再切回音乐 tab，保留当前推荐流。
    final firstKeys = feedSession.queue
        .map((track) => track.progressKey)
        .toList();
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('首页')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(
      feedSession.queue.map((track) => track.progressKey).toList(),
      firstKeys,
    );
  });

  testWidgets('推荐 tab 空态：本地音乐切到音乐库 tab、已下载打开二级页、搜索入口保留', (tester) async {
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
    expect(
      tester
          .widget<PixelTopTabs>(find.byKey(const ValueKey('music-top-tabs')))
          .selected,
      4,
    );
    expect(find.byKey(const ValueKey('local-music-views')), findsOneWidget);
    expect(find.byType(LocalMusicPage), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('music-top-tab-2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-empty-title')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('soda-empty-downloaded')));
    await tester.pumpAndSettle();
    expect(find.byType(DownloadedMusicPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-empty-title')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('music-top-search')));
    await tester.pumpAndSettle();
    expect(find.byType(MusicSearchPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // 切到经典模式后无歌兜底页仍保留本地音乐 / 已下载入口，只是皮肤换成经典。
    await _switchMusicModeFromDrawer(tester, MusicPlayerMode.classic);
    expect(find.byKey(const ValueKey('soda-empty-title')), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-empty-local')), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-empty-downloaded')), findsOneWidget);
  });

  testWidgets('推荐流播放时切到音乐库 tab 显示推荐迷你条；点歌留在列表显示普通迷你条并可进全屏页', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _newSession(engine);
    final feedSession = _newFeedSession(engine);
    await feedSession.playFeedQueue([
      const MusicTrack(
        title: '推荐一',
        location: DownloadLocation.file('/feed1.m4a'),
        artist: '推荐歌手',
        source: '本地音乐',
      ),
      const MusicTrack(
        title: '推荐二',
        location: DownloadLocation.file('/feed2.m4a'),
        artist: '推荐歌手',
        source: '本地音乐',
      ),
    ], startIndex: 0);
    engine.opened['/feed1.m4a']!.setPosition(const Duration(seconds: 30));
    final tasks = _newTasks();
    final library = MusicLibraryController(
      library: FakeMusicLibrary(
        permission: MusicLibraryPermission.granted,
        allItems: const [
          LocalMusicItem(
            id: 'local-1',
            uri: 'content://media/1',
            title: '本地一',
            artist: '本地作者',
            album: '本地专辑',
            filePath: '/local/1.mp3',
          ),
          LocalMusicItem(
            id: 'local-2',
            uri: 'content://media/2',
            title: '本地二',
            artist: '本地作者',
            filePath: '/local/2.mp3',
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
      feedSession: feedSession,
      mode: mode,
      library: library,
      settings: settings,
    );

    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(feedSession.playing, isTrue);
    expect(find.byKey(const ValueKey('soda-feed')), findsOneWidget);
    expect(find.byKey(const ValueKey('music-mini-player')), findsNothing);

    // 切到音乐库顶部 tab：推荐流继续播放，底部出现推荐流迷你条。
    await tester.tap(find.byKey(const ValueKey('music-top-tab-4')));
    await tester.pumpAndSettle();
    expect(find.byType(LocalMusicPage), findsOneWidget);
    expect(feedSession.playing, isTrue);
    final mini = find.byKey(const ValueKey('music-mini-player'));
    expect(mini, findsOneWidget);
    expect(
      find.descendant(of: mini, matching: find.text('推荐一')),
      findsOneWidget,
    );
    // 点推荐流迷你条回到推荐 tab。
    await tester.tap(mini);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<PixelTopTabs>(find.byKey(const ValueKey('music-top-tabs')))
          .selected,
      2,
    );
    expect(mini, findsNothing);

    // 再回音乐库 tab 点本地歌曲：留在列表，普通播放器播放，推荐流暂停记住位置。
    await tester.tap(find.byKey(const ValueKey('music-top-tab-4')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('local-music-file:/local/1.mp3')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsNothing);
    expect(find.byType(LocalMusicPage), findsOneWidget);
    expect(session.playing, isTrue);
    expect(session.currentTrack?.title, '本地一');
    expect(feedSession.playing, isFalse);
    expect(feedSession.currentTrack?.title, '推荐一');
    expect(feedSession.position, const Duration(seconds: 30));
    final normalMini = find.byKey(const ValueKey('music-mini-player'));
    expect(normalMini, findsOneWidget);
    expect(
      find.descendant(of: normalMini, matching: find.text('本地一')),
      findsOneWidget,
    );

    // 点普通迷你条进入全屏播放页（仿汽水皮肤），返回后仍在音乐库 tab 与迷你条。
    await tester.tap(normalMini);
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(LocalMusicPage), findsOneWidget);
    expect(normalMini, findsOneWidget);

    // 回推荐 tab：推荐流暂停可见，普通播放器继续播，迷你条在进度条下方。
    await tester.tap(find.byKey(const ValueKey('music-top-tab-2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-feed')), findsOneWidget);
    expect(feedSession.playing, isFalse);
    expect(session.playing, isTrue);
    final tabBar = tester.getRect(find.byType(PixelTabBar));
    final miniRect = tester.getRect(normalMini);
    expect(miniRect.bottom, lessThanOrEqualTo(tabBar.top));
    final progress = find.byKey(const ValueKey('soda-progress'));
    expect(progress, findsOneWidget);
    expect(tester.getRect(progress).bottom, lessThanOrEqualTo(miniRect.top));

    // 点推荐流播放：普通播放器关闭、迷你条消失，推荐流从记住的位置继续。
    await tester.tap(find.byKey(const ValueKey('soda-tab-play')));
    await tester.pumpAndSettle();
    expect(feedSession.playing, isTrue);
    expect(feedSession.currentTrack?.title, '推荐一');
    expect(session.hasTrack, isFalse);
    expect(find.byKey(const ValueKey('music-mini-player')), findsNothing);
    expect(engine.opened['/feed1.m4a']!.position, const Duration(seconds: 30));
    expect(engine.opened['/feed1.m4a']!.playCalls, greaterThan(1));
  });

  testWidgets('普通播放器在播时进入仿汽水音乐 tab：推荐流只加载暂停态，不抢播放', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _newSession(engine);
    await session.playQueue([
      const MusicTrack(
        title: '歌单曲',
        location: DownloadLocation.file('/normal.m4a'),
        artist: '歌单歌手',
        source: '本地音乐',
      ),
    ], startIndex: 0);
    final feedSession = _newFeedSession(engine);
    final tasks = _newTasks();
    final library = MusicLibraryController(
      library: FakeMusicLibrary(
        permission: MusicLibraryPermission.granted,
        allItems: [
          for (var i = 1; i <= 3; i += 1)
            LocalMusicItem(
              id: 'local-$i',
              uri: 'content://media/$i',
              title: '推荐$i',
              artist: '歌手$i',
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
      feedSession: feedSession,
      mode: mode,
      library: library,
      settings: settings,
    );
    expect(session.playing, isTrue);

    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(feedSession.isFeedQueue, isTrue);
    expect(feedSession.queue, hasLength(3));
    expect(feedSession.playing, isFalse);
    expect(session.playing, isTrue);
    expect(session.currentTrack?.title, '歌单曲');
    expect(find.byKey(const ValueKey('music-mini-player')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('soda-tab-play')));
    await tester.pumpAndSettle();
    expect(feedSession.playing, isTrue);
    expect(session.hasTrack, isFalse);
    expect(find.byKey(const ValueKey('music-mini-player')), findsNothing);
  });

  testWidgets('切换听歌模式不暂停推荐流：经典模式推荐 tab 仍可用，切回仿汽水继续播放', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _newSession(engine);
    final feedSession = _newFeedSession(engine);
    await feedSession.playFeedQueue([
      const MusicTrack(
        title: '推荐一',
        location: DownloadLocation.file('/feed1.m4a'),
        artist: '推荐歌手',
        source: '本地音乐',
      ),
      const MusicTrack(
        title: '推荐二',
        location: DownloadLocation.file('/feed2.m4a'),
        artist: '推荐歌手',
        source: '本地音乐',
      ),
    ], startIndex: 0);
    engine.opened['/feed1.m4a']!.setPosition(const Duration(seconds: 25));
    final tasks = _newTasks();
    final library = MusicLibraryController(
      library: FakeMusicLibrary(),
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
      feedSession: feedSession,
      mode: mode,
      library: library,
      settings: settings,
    );

    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(feedSession.playing, isTrue);
    expect(find.byKey(const ValueKey('soda-tab-play')), findsOneWidget);

    // 通过推荐行左侧菜单打开侧边栏，切到经典模式：推荐流继续播放，
    // 推荐 tab 换成经典唱机播放器（不再强制仿汽水皮肤），底部恢复普通 tab。
    await _switchMusicModeFromDrawer(tester, MusicPlayerMode.classic);
    expect(mode.mode, MusicPlayerMode.classic);
    expect(find.byType(MusicTabPage), findsOneWidget);
    expect(find.byKey(const ValueKey('music-turntable')), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-feed')), findsNothing);
    expect(find.byKey(const ValueKey('soda-mode-toggle')), findsNothing);
    expect(find.byKey(const ValueKey('music-mode-toggle')), findsNothing);
    expect(find.byKey(const ValueKey('soda-source-switch')), findsOneWidget);
    expect(find.text('推荐源'), findsNothing);
    expect(feedSession.playing, isTrue);
    expect(feedSession.currentTrack?.title, '推荐一');
    expect(feedSession.position, const Duration(seconds: 25));
    expect(session.hasTrack, isFalse);
    expect(find.byKey(const ValueKey('soda-tab-play')), findsNothing);
    expect(engine.opened['/feed1.m4a']!.pauseCalls, 0);

    // 离开音乐 tab 再回来，顶部 tab 与经典模式推荐流都保持，不暂停。
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('首页')),
    );
    await tester.pumpAndSettle();
    expect(feedSession.playing, isTrue);
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('music-turntable')), findsOneWidget);
    expect(feedSession.playing, isTrue);

    // 切回仿汽水模式：推荐流仍在播放，恢复竖滑推荐流并保持同一首与进度。
    await _switchMusicModeFromDrawer(tester, MusicPlayerMode.soda);
    expect(mode.mode, MusicPlayerMode.soda);
    expect(find.byKey(const ValueKey('soda-feed')), findsOneWidget);
    expect(find.byKey(const ValueKey('music-turntable')), findsNothing);
    expect(find.byKey(const ValueKey('soda-tab-play')), findsOneWidget);
    expect(feedSession.playing, isTrue);
    expect(feedSession.currentTrack?.title, '推荐一');
    expect(feedSession.position, const Duration(seconds: 25));
    expect(engine.opened['/feed1.m4a']!.pauseCalls, 0);
  });
  testWidgets('默认经典模式推荐 tab 自动加载本地推荐流并显示经典唱机播放器，切仿汽水继续播放', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _newSession(engine);
    final feedSession = _newFeedSession(engine);
    final tasks = _newTasks();
    final library = MusicLibraryController(
      library: FakeMusicLibrary(
        permission: MusicLibraryPermission.granted,
        allItems: [
          for (var i = 1; i <= 10; i += 1)
            LocalMusicItem(
              id: 'local-$i',
              uri: 'content://media/$i',
              title: '经典推荐$i',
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
      initial: MusicPlayerMode.classic,
    );
    addTearDown(mode.dispose);
    await _pumpShell(
      tester,
      engine: engine,
      tasks: tasks,
      session: session,
      feedSession: feedSession,
      mode: mode,
      library: library,
      settings: settings,
    );

    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    expect(feedSession.isFeedQueue, isTrue);
    expect(feedSession.queue, hasLength(9));
    expect(feedSession.playing, isTrue);
    expect(find.byKey(const ValueKey('music-turntable')), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-feed')), findsNothing);
    expect(find.byKey(const ValueKey('soda-source-switch')), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-source-name')), findsOneWidget);
    expect(find.text('推荐源'), findsNothing);
    final title = feedSession.currentTrack!.title;
    final before = feedSession.position;

    await _switchMusicModeFromDrawer(tester, MusicPlayerMode.soda);
    expect(mode.mode, MusicPlayerMode.soda);
    expect(find.byKey(const ValueKey('soda-feed')), findsOneWidget);
    expect(find.byKey(const ValueKey('music-turntable')), findsNothing);
    expect(feedSession.playing, isTrue);
    expect(feedSession.currentTrack?.title, title);
    expect(feedSession.position, before);
  });

  testWidgets('统一音乐页顶部五 tab 固定置顶、按需加载并保留状态，返回回推荐 tab', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _newSession(engine);
    final feedSession = _newFeedSession(engine);
    await feedSession.playFeedQueue([
      const MusicTrack(
        title: '推荐一',
        location: DownloadLocation.file('/feed1.m4a'),
        artist: '推荐歌手',
        source: '本地音乐',
      ),
    ], startIndex: 0);
    final tasks = _newTasks();
    final library = MusicLibraryController(
      library: FakeMusicLibrary(
        permission: MusicLibraryPermission.granted,
        allItems: const [
          LocalMusicItem(
            id: 'local-1',
            uri: 'content://media/1',
            title: '本地一',
            artist: '本地作者',
            filePath: '/local/1.mp3',
          ),
        ],
      ),
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(library.dispose);
    final mode = MusicPlayerModeController(
      store: MemoryMusicPlayerModeStore(),
      initial: MusicPlayerMode.classic,
    );
    addTearDown(mode.dispose);
    await _pumpShell(
      tester,
      engine: engine,
      tasks: tasks,
      session: session,
      feedSession: feedSession,
      mode: mode,
      library: library,
      systemNavigation: _FakeSystemNavigation(),
    );
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();

    final topTabs = find.byKey(const ValueKey('music-top-tabs'));
    expect(topTabs, findsOneWidget);
    expect(tester.widget<PixelTopTabs>(topTabs).labels, [
      '歌单',
      '榜单',
      '推荐',
      '我的',
      '音乐库',
    ]);
    expect(tester.widget<PixelTopTabs>(topTabs).selected, 2);

    // 顶部一整行：左侧三横线菜单、中间居中五 tab、右侧搜索。
    final menu = find.byKey(const ValueKey('music-open-menu'));
    final search = find.byKey(const ValueKey('music-top-search'));
    expect(menu, findsOneWidget);
    expect(search, findsOneWidget);
    final tabsRect = tester.getRect(topTabs);
    expect(tester.getRect(menu).right, lessThanOrEqualTo(tabsRect.left));
    expect(tester.getRect(search).left, greaterThanOrEqualTo(tabsRect.right));
    expect(
      tester.getCenter(find.byKey(const ValueKey('music-top-tab-2'))).dx,
      moreOrLessEquals(tabsRect.center.dx, epsilon: 1),
    );
    // 五个标题完整显示（推荐 / 音乐库不被裁字），文字、菜单、搜索中心同高。
    expect(find.text('推荐'), findsOneWidget);
    expect(find.text('音乐库'), findsOneWidget);
    final menuCenter = tester.getCenter(menu);
    final searchCenter = tester.getCenter(search);
    final recommendCenter = tester.getCenter(find.text('推荐'));
    final libraryCenter = tester.getCenter(find.text('音乐库'));
    expect(menuCenter.dy, moreOrLessEquals(searchCenter.dy, epsilon: 0.5));
    expect(menuCenter.dy, moreOrLessEquals(recommendCenter.dy, epsilon: 1));
    expect(menuCenter.dy, moreOrLessEquals(libraryCenter.dy, epsilon: 1));
    expect(tester.getRect(find.text('推荐')).left, greaterThan(0));
    expect(
      tester.getRect(find.text('音乐库')).right,
      lessThanOrEqualTo(tabsRect.right),
    );
    // 搜索是纯图标按钮，无底框。
    final searchButton = tester.widget<PixelIconButton>(search);
    expect(searchButton.transparent, isTrue);
    expect(searchButton.accent, isFalse);
    expect(
      searchButton.iconSize,
      defaultTheme.tokens.metrics.buttonHeight -
          defaultTheme.tokens.metrics.sm * 2,
    );
    expect(searchButton.icon.data, defaultTheme.tokens.icons.musicSearch.data);
    expect(searchButton.icon.svgBytes, isNotNull);
    // 推荐页内的听歌模式切换按钮已移除；推荐源只显示当前来源文字，
    // 交互色、无箭头，且文字中心与上方「推荐」严格同线。
    expect(find.byKey(const ValueKey('soda-mode-toggle')), findsNothing);
    expect(find.byKey(const ValueKey('music-mode-toggle')), findsNothing);
    final sourceSwitch = find.byKey(const ValueKey('soda-source-switch'));
    final sourceName = find.byKey(const ValueKey('soda-source-name'));
    expect(sourceSwitch, findsOneWidget);
    expect(sourceName, findsOneWidget);
    expect(find.text('推荐源'), findsNothing);
    expect(find.byKey(const ValueKey('soda-source-arrow')), findsNothing);
    expect(
      find.descendant(of: sourceSwitch, matching: find.byType(PixelIcon)),
      findsNothing,
    );
    expect(
      tester.widget<Text>(sourceName).style?.color,
      defaultTheme.tokens.music.played,
    );
    expect(
      tester.getCenter(sourceName).dx,
      moreOrLessEquals(
        tester.getCenter(find.byKey(const ValueKey('music-top-tab-2'))).dx,
        epsilon: 1,
      ),
    );

    // 左侧菜单按钮打开侧边栏；点遮罩关闭。
    expect(tester.widget<PixelDrawer>(find.byType(PixelDrawer)).open, isFalse);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(tester.widget<PixelDrawer>(find.byType(PixelDrawer)).open, isTrue);
    expect(find.text('听歌模式'), findsOneWidget);
    await tester.tapAt(const Offset(380, 400));
    await tester.pumpAndSettle();
    expect(tester.widget<PixelDrawer>(find.byType(PixelDrawer)).open, isFalse);

    // 右侧搜索按钮打开音乐搜索页并返回。
    await tester.tap(search);
    await tester.pumpAndSettle();
    expect(find.byType(MusicSearchPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(MusicTabPage), findsOneWidget);

    // 未访问过的顶部 tab 不构建页面。
    expect(find.byKey(const ValueKey('music-tab-page-0')), findsNothing);
    expect(find.byKey(const ValueKey('music-tab-page-1')), findsNothing);
    expect(find.byKey(const ValueKey('music-tab-page-3')), findsNothing);
    expect(find.byKey(const ValueKey('music-tab-page-4')), findsNothing);

    // 切到「我的」：首次加载；平台歌单切到汽水音乐。
    await tester.tap(find.byKey(const ValueKey('music-top-tab-3')));
    await tester.pumpAndSettle();
    expect(tester.widget<PixelTopTabs>(topTabs).selected, 3);
    expect(find.byKey(const ValueKey('music-tab-page-3')), findsOneWidget);
    expect(find.byKey(const ValueKey('music-home-recent')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('music-tab-soda')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-account-login')), findsOneWidget);

    // 切到「音乐库」：内嵌本地音乐内容，去掉原标题与返回键；滚动不带动顶部 tab。
    final tabsRectBefore = tester.getRect(topTabs);
    await tester.tap(find.byKey(const ValueKey('music-top-tab-4')));
    await tester.pumpAndSettle();
    expect(tester.widget<PixelTopTabs>(topTabs).selected, 4);
    expect(find.byType(LocalMusicPage), findsOneWidget);
    expect(find.text('本地一'), findsOneWidget);
    expect(find.byType(PixelPageHeader), findsNothing);
    await tester.drag(
      find.byKey(const ValueKey('local-music-views')),
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();
    final tabsRectAfter = tester.getRect(topTabs);
    expect(tabsRectAfter.top, tabsRectBefore.top);
    expect(tabsRectAfter.bottom, tabsRectBefore.bottom);

    // 切回「我的」：保留上次平台选择（汽水音乐）。
    await tester.tap(find.byKey(const ValueKey('music-top-tab-3')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-account-login')), findsOneWidget);
    expect(find.byKey(const ValueKey('music-home-add')), findsNothing);

    // 系统返回先切回「推荐」顶部 tab（经典模式显示经典唱机播放器）。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.widget<PixelTopTabs>(topTabs).selected, 2);
    expect(find.byKey(const ValueKey('music-turntable')), findsOneWidget);

    // 再次点击已选中的底栏「音乐」也切回「推荐」。
    await tester.tap(find.byKey(const ValueKey('music-top-tab-3')));
    await tester.pumpAndSettle();
    expect(tester.widget<PixelTopTabs>(topTabs).selected, 3);
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<PixelTopTabs>(topTabs).selected, 2);
  });

  testWidgets('推荐流播放时非推荐顶部 tab 显示推荐迷你条，切底部 tab 记住顶部 tab', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _newSession(engine);
    final feedSession = _newFeedSession(engine);
    await feedSession.playFeedQueue([
      const MusicTrack(
        title: '推荐一',
        location: DownloadLocation.file('/feed1.m4a'),
        artist: '推荐歌手',
        source: '本地音乐',
      ),
      const MusicTrack(
        title: '推荐二',
        location: DownloadLocation.file('/feed2.m4a'),
        artist: '推荐歌手',
        source: '本地音乐',
      ),
    ], startIndex: 0);
    final tasks = _newTasks();
    final library = MusicLibraryController(
      library: FakeMusicLibrary(permission: MusicLibraryPermission.granted),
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
      feedSession: feedSession,
      mode: mode,
      library: library,
    );
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(feedSession.playing, isTrue);
    expect(find.byKey(const ValueKey('music-mini-player')), findsNothing);

    // 切到「我的」顶部 tab：底部显示推荐流迷你条。
    await tester.tap(find.byKey(const ValueKey('music-top-tab-3')));
    await tester.pumpAndSettle();
    final mini = find.byKey(const ValueKey('music-mini-player'));
    expect(mini, findsOneWidget);
    expect(
      find.descendant(of: mini, matching: find.text('推荐一')),
      findsOneWidget,
    );

    // 切到其它底部 tab：不显示迷你条，底栏音乐缩略图显示均衡器。
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('首页')),
    );
    await tester.pumpAndSettle();
    expect(mini, findsNothing);
    expect(find.byKey(const ValueKey('music-tab-equalizer')), findsOneWidget);
    expect(feedSession.playing, isTrue);

    // 切回音乐 tab：记住上次顶部 tab「我的」，推荐迷你条恢复。
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<PixelTopTabs>(find.byKey(const ValueKey('music-top-tabs')))
          .selected,
      3,
    );
    expect(mini, findsOneWidget);

    // 点推荐迷你条回到「推荐」tab。
    await tester.tap(mini);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<PixelTopTabs>(find.byKey(const ValueKey('music-top-tabs')))
          .selected,
      2,
    );
    expect(mini, findsNothing);
  });
}

class _FakeSystemNavigation implements SystemNavigation {
  @override
  bool get supportsDoubleBackToHome => true;

  @override
  Future<void> moveToBackground() async {}

  @override
  Future<bool> openExternalUrl(String url) async => true;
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
