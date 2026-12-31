import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/app/app_route_tracker.dart';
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

void main() {
  testWidgets('支持播放的平台显示音乐磁贴与底部音乐 tab，点击磁贴切到音乐首页', (tester) async {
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

    // 经典模式：音乐 tab 是音乐首页，首页仍有迷你条。
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MusicHomePage), findsOneWidget);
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

    // 仿汽水模式：音乐 tab 是独立推荐流播放器（保持暂停），普通播放器仍在播放。
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerStage), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-feed')), findsOneWidget);
    expect(find.byType(MusicHomePage), findsNothing);
    expect(find.byKey(const ValueKey('soda-title')), findsWidgets);
    expect(session.playing, isTrue);
    expect(feedSession.playing, isFalse);
    // 普通播放器在播时，仿汽水音乐 tab 底部 tab 栏上方显示它的迷你条。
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

  testWidgets('仿汽水音乐封面取色只在音乐 tab 与全屏 page 生效，且整屏滑动铺满', (tester) async {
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

  testWidgets('仿汽水音乐 tab 无封面回退主题配色，切回经典恢复普通 tab 栏', (tester) async {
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

  testWidgets('仿汽水模式下歌单播放器独立：点歌自动进全屏页，退出显示迷你条，推荐流播放关闭歌单播放器', (tester) async {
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

    // 推荐流播放时进入二级页也没有迷你条。
    await tester.tap(find.byKey(const ValueKey('soda-library')));
    await tester.pumpAndSettle();
    expect(find.byType(MusicHomePage), findsOneWidget);
    expect(find.byKey(const ValueKey('music-mini-player')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('music-tile-local')));
    await tester.pumpAndSettle();
    expect(find.byType(LocalMusicPage), findsOneWidget);
    expect(find.byKey(const ValueKey('music-mini-player')), findsNothing);

    // 点歌：普通播放器开始播放，推荐流暂停并记住当前位置，自动进入全屏播放页。
    await tester.tap(
      find.byKey(const ValueKey('local-music-file:/local/1.mp3')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-feed')), findsOneWidget);
    expect(session.playing, isTrue);
    expect(session.currentTrack?.title, '本地一');
    expect(feedSession.playing, isFalse);
    expect(feedSession.currentTrack?.title, '推荐一');
    expect(feedSession.position, const Duration(seconds: 30));
    expect(find.byKey(const ValueKey('music-mini-player')), findsNothing);

    // 退出全屏页：回到本地音乐页并显示普通播放器的迷你条。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(LocalMusicPage), findsOneWidget);
    expect(find.byKey(const ValueKey('music-mini-player')), findsOneWidget);
    expect(find.byType(MusicPlayerPage), findsNothing);

    // 点迷你条再次进入全屏播放页。
    await tester.tap(find.byKey(const ValueKey('music-mini-player')));
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-feed')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(LocalMusicPage), findsOneWidget);

    // 返回根页面（仿汽水音乐 tab）：推荐流暂停可见，普通播放器继续播，
    // 迷你条显示在底部 tab 栏上方，推荐流进度条在迷你条上方。
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-feed')), findsOneWidget);
    expect(feedSession.playing, isFalse);
    expect(session.playing, isTrue);
    final mini = find.byKey(const ValueKey('music-mini-player'));
    expect(mini, findsOneWidget);
    final tabBar = tester.getRect(find.byType(PixelTabBar));
    final miniRect = tester.getRect(mini);
    expect(miniRect.bottom, lessThanOrEqualTo(tabBar.top));
    final progress = find.byKey(const ValueKey('soda-progress'));
    expect(progress, findsOneWidget);
    expect(tester.getRect(progress).bottom, lessThanOrEqualTo(miniRect.top));

    // 点推荐流播放：普通播放器消失、迷你条消失，推荐流从记住的位置继续。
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

  testWidgets('切回经典模式时推荐流暂停并记住状态，切回仿汽水停在上次位置', (tester) async {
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

    // 切回经典模式：推荐流暂停并保留当前曲与位置。
    await tester.tap(find.byKey(const ValueKey('soda-mode-toggle')));
    await tester.pumpAndSettle();
    expect(mode.mode, MusicPlayerMode.classic);
    expect(find.byType(MusicHomePage), findsOneWidget);
    expect(feedSession.playing, isFalse);
    expect(feedSession.currentTrack?.title, '推荐一');
    expect(feedSession.position, const Duration(seconds: 25));
    expect(session.hasTrack, isFalse);

    // 切回仿汽水模式：推荐流停在上次那首与位置，等待用户点播放。
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('首页')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('drawer-mode-soda')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-menu')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('音乐')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-feed')), findsOneWidget);
    expect(feedSession.playing, isFalse);
    expect(feedSession.currentTrack?.title, '推荐一');
    expect(feedSession.position, const Duration(seconds: 25));

    await tester.tap(find.byKey(const ValueKey('soda-tab-play')));
    await tester.pumpAndSettle();
    expect(feedSession.playing, isTrue);
    expect(engine.opened['/feed1.m4a']!.position, const Duration(seconds: 25));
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
