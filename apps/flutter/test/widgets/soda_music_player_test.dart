import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/features/music/player/music_player_page.dart';
import 'package:chengyu_app/features/music/session/music_cover_color.dart';
import 'package:chengyu_app/features/music/session/music_player_mode.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_music_playback.dart';

MusicTrack _track(
  String name,
  String path, {
  String source = '抖音',
  String? cover,
}) => MusicTrack(
  title: name,
  location: DownloadLocation.file(path),
  artist: '作者甲',
  source: source,
  fileName: '$name.m4a',
  duration: const Duration(minutes: 1),
  cover: cover,
);

MusicPlaybackSession _session(FakeMusicPlaybackEngine engine) {
  final session = MusicPlaybackSession(
    engine: engine,
    progressStore: MemoryMusicProgressStore(),
    sessionStore: MemoryMusicSessionStore(),
    audioFocus: const NoopAudioFocusService(),
  );
  addTearDown(session.dispose);
  return session;
}

MusicPlayerModeController _mode(MusicPlayerMode initial) {
  final controller = MusicPlayerModeController(
    store: MemoryMusicPlayerModeStore(initial),
    initial: initial,
  );
  addTearDown(controller.dispose);
  return controller;
}

Future<void> _pump(
  WidgetTester tester,
  MusicPlayerPage page, {
  bool reduceMotion = true,
  AppTheme? theme,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: reduceMotion,
      child: AppThemeScope(
        theme: theme ?? defaultTheme,
        child: AppUiScope(
          slots: AppUiSlots.empty,
          child: MaterialApp(debugShowCheckedModeBanner: false, home: page),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

Future<void> _openMore(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('soda-more')));
  await tester.pumpAndSettle();
}

Future<void> _closeSheetByBarrier(WidgetTester tester) async {
  await tester.tapAt(const Offset(4, 80));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('经典顶栏切换仿汽水只换皮不打断播放，并可切回', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([
      _track('第一首', '/a.m4a'),
      _track('第二首', '/b.m4a'),
    ], startIndex: 0);
    final mode = _mode(MusicPlayerMode.classic);
    await _pump(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
    );

    expect(find.byKey(const ValueKey('music-turntable')), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-feed')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('music-mode-toggle')));
    await tester.pumpAndSettle();

    expect(mode.mode, MusicPlayerMode.soda);
    expect(find.byKey(const ValueKey('soda-feed')), findsOneWidget);
    expect(find.byKey(const ValueKey('music-turntable')), findsNothing);
    expect(session.playing, isTrue);
    expect(engine.opened['/a.m4a']!.pauseCalls, 0);
    expect(find.byKey(const ValueKey('soda-collapse')), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-search')), findsNothing);
    expect(find.byKey(const ValueKey('soda-title')), findsWidgets);
    expect(find.byKey(const ValueKey('soda-queue-info')), findsNothing);
    expect(find.textContaining('1 / 2'), findsNothing);
    expect(find.text('抖音'), findsOneWidget);
    // 仿汽水底栏只保留进度与居中播放键；播放模式与队列在「更多」里。
    expect(find.byKey(const ValueKey('soda-play')), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-playmode')), findsNothing);
    expect(find.byKey(const ValueKey('soda-queue')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('soda-mode-toggle')));
    await tester.pumpAndSettle();
    expect(mode.mode, MusicPlayerMode.classic);
    expect(find.byKey(const ValueKey('music-turntable')), findsOneWidget);
    expect(session.playing, isTrue);
  });

  testWidgets('仿汽水全屏页局部封面取色，切回经典立即恢复主题', (tester) async {
    MusicCoverColorCache.resetForTest();
    addTearDown(MusicCoverColorCache.resetForTest);
    const green = Color(0xFF22AA55);
    MusicCoverColorCache.loaderOverride = (_) async => green;
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([
      _track('第一首', '/a.m4a', cover: 'https://example.com/a.jpg'),
    ], startIndex: 0);
    final mode = _mode(MusicPlayerMode.soda);
    await _pump(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
    );
    await tester.pumpAndSettle();
    final tinted = coverTintedTheme(defaultTheme, green);
    expect(
      tester
          .element(find.byKey(const ValueKey('soda-feed')))
          .tokens
          .colors
          .page,
      tinted.tokens.colors.page,
    );
    expect(
      tester
          .element(find.byKey(const ValueKey('soda-feed')))
          .tokens
          .colors
          .page,
      isNot(defaultTheme.tokens.colors.page),
    );

    await tester.tap(find.byKey(const ValueKey('soda-mode-toggle')));
    await tester.pumpAndSettle();
    expect(mode.mode, MusicPlayerMode.classic);
    expect(
      tester
          .element(find.byKey(const ValueKey('music-turntable')))
          .tokens
          .colors
          .page,
      defaultTheme.tokens.colors.page,
    );

    await tester.tap(find.byKey(const ValueKey('music-mode-toggle')));
    await tester.pumpAndSettle();
    expect(mode.mode, MusicPlayerMode.soda);
    expect(
      tester
          .element(find.byKey(const ValueKey('soda-feed')))
          .tokens
          .colors
          .page,
      tinted.tokens.colors.page,
    );
  });

  testWidgets('日间主题下仿汽水封面取色改用深色氛围底与浅色文字，切经典恢复日间主题', (tester) async {
    MusicCoverColorCache.resetForTest();
    addTearDown(MusicCoverColorCache.resetForTest);
    const green = Color(0xFF22AA55);
    MusicCoverColorCache.loaderOverride = (_) async => green;
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([
      _track('第一首', '/a.m4a', cover: 'https://example.com/a.jpg'),
    ], startIndex: 0);
    final mode = _mode(MusicPlayerMode.soda);
    final day = DeepseekLightTheme();
    await _pump(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
      theme: day,
    );
    await tester.pumpAndSettle();
    final feedContext = tester.element(find.byKey(const ValueKey('soda-feed')));
    final tokens = feedContext.tokens;
    expect(AppThemeScope.of(feedContext).kind, ThemeKind.night);
    expect(Theme.of(feedContext).brightness, Brightness.dark);
    expect(tokens.colors.page.computeLuminance(), inInclusiveRange(0.12, 0.17));
    expect(tokens.colors.text.computeLuminance(), greaterThan(0.5));
    expect(
      contrastRatio(tokens.colors.text, tokens.colors.page),
      greaterThanOrEqualTo(4.5),
    );
    expect(tokens.colors.page, isNot(day.tokens.colors.page));

    await tester.tap(find.byKey(const ValueKey('soda-mode-toggle')));
    await tester.pumpAndSettle();
    final turntable = tester.element(
      find.byKey(const ValueKey('music-turntable')),
    );
    expect(AppThemeScope.of(turntable).kind, ThemeKind.day);
    expect(turntable.tokens.colors.page, day.tokens.colors.page);
  });

  testWidgets('仿汽水竖向滑动切歌，到边界回弹并遵循四态播放模式', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([
      _track('第一首', '/a.m4a'),
      _track('第二首', '/b.m4a'),
      _track('第三首', '/c.m4a'),
    ], startIndex: 0);
    final mode = _mode(MusicPlayerMode.soda);
    await _pump(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
    );
    final feed = find.byKey(const ValueKey('soda-feed'));
    expect(session.index, 0);

    Future<void> cycleMode() async {
      await _openMore(tester);
      await tester.tap(find.byKey(const ValueKey('soda-more-playmode')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('soda-more-sheet')), findsNothing);
    }

    // 向上滑 = 下一首。
    await tester.drag(feed, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(session.index, 1);
    expect(session.currentTrack?.title, '第二首');

    // 向下滑 = 上一首（不触发 3 秒重播当前曲）。
    await tester.drag(feed, const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(session.index, 0);

    // 队首顺序模式下再往下滑回弹，保持当前曲目。
    await tester.drag(feed, const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(session.index, 0);

    // 队尾顺序模式下继续上滑回弹。
    await session.jumpTo(2);
    await tester.pumpAndSettle();
    await tester.drag(feed, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(session.index, 2);

    // 列表循环时队尾上滑回绕到第一首。
    await cycleMode();
    expect(session.playMode, MusicPlayMode.repeatAll);
    await tester.drag(feed, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(session.index, 0);

    // 单曲循环时上滑仍然切下一首。
    await cycleMode();
    expect(session.playMode, MusicPlayMode.repeatOne);
    await tester.drag(feed, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(session.index, 1);
  });

  testWidgets('仿汽水更多面板：圆形操作、播放列表折叠 / 展开、速度与曲目信息独立弹窗', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([
      _track('第一首', '/a.m4a'),
      _track('第二首', '/b.m4a'),
      _track('第三首', '/c.m4a'),
      _track('第四首', '/d.m4a'),
      _track('第五首', '/e.m4a'),
      _track('第六首', '/f.m4a'),
    ], startIndex: 0);
    final mode = _mode(MusicPlayerMode.soda);
    await _pump(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
    );

    await _openMore(tester);
    expect(find.byKey(const ValueKey('soda-more-sheet')), findsOneWidget);
    for (final key in [
      'soda-more-add',
      'soda-more-speed',
      'soda-more-info',
      'soda-more-playmode',
      'soda-more-timer',
      'soda-more-download',
      'soda-more-dislike',
    ]) {
      expect(find.byKey(ValueKey(key)), findsOneWidget);
    }
    for (final label in ['加歌单', '曲目信息', '定时关闭', '下载', '少推荐']) {
      expect(find.text(label), findsOneWidget);
    }
    // 倍速按钮文字直接显示当前倍速；底部不再有播放速度 / 曲目信息 / 关闭播放行。
    expect(find.text('1.0x'), findsOneWidget);
    expect(find.text('播放速度'), findsNothing);
    expect(find.byKey(const ValueKey('music-close-playback')), findsNothing);
    expect(find.text('关闭播放'), findsNothing);
    expect(find.text('顺序播放'), findsNWidgets(2));
    expect(find.text('播放列表'), findsOneWidget);
    // 顶部操作按钮 4 列 × 2 行排列（无推荐源入口时第二行 3 个）。
    Rect actionRect(String key) => tester.getRect(find.byKey(ValueKey(key)));
    final addRect = actionRect('soda-more-add');
    final speedRect = actionRect('soda-more-speed');
    final infoRect = actionRect('soda-more-info');
    final playModeRect = actionRect('soda-more-playmode');
    final timerRect = actionRect('soda-more-timer');
    final downloadRect = actionRect('soda-more-download');
    final dislikeRect = actionRect('soda-more-dislike');
    for (final rect in [speedRect, infoRect, playModeRect]) {
      expect(rect.top, closeTo(addRect.top, 0.01));
    }
    expect(speedRect.left, greaterThan(addRect.left));
    expect(infoRect.left, greaterThan(speedRect.left));
    expect(playModeRect.left, greaterThan(infoRect.left));
    expect(timerRect.top, greaterThan(addRect.bottom));
    expect(timerRect.top, closeTo(downloadRect.top, 0.01));
    expect(downloadRect.top, closeTo(dislikeRect.top, 0.01));
    expect(timerRect.left, closeTo(addRect.left, 0.01));
    expect(downloadRect.left, closeTo(speedRect.left, 0.01));
    expect(dislikeRect.left, closeTo(infoRect.left, 0.01));

    // 占位圆形按钮提示「暂未支持」并自动关闭更多面板；加歌单 / 少推荐对本地曲目已是真实功能。
    await tester.tap(find.byKey(const ValueKey('soda-more-timer')));
    await tester.pumpAndSettle();
    expect(find.text('暂未支持'), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-more-sheet')), findsNothing);
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('暂未支持'), findsNothing);

    // 圆形播放模式按钮四态循环并自动关闭更多面板，播放列表胶囊同步显示当前模式。
    await _openMore(tester);
    await tester.tap(find.byKey(const ValueKey('soda-more-playmode')));
    await tester.pumpAndSettle();
    expect(session.playMode, MusicPlayMode.repeatAll);
    expect(find.byKey(const ValueKey('soda-more-sheet')), findsNothing);
    await _openMore(tester);
    expect(find.text('列表循环'), findsNWidgets(2));
    await tester.tap(find.byKey(const ValueKey('soda-playlist-mode')));
    await tester.pump();
    expect(session.playMode, MusicPlayMode.repeatOne);
    expect(find.text('单曲循环'), findsNWidgets(2));

    // 播放列表默认只显示 4 首，查看更多展开全部。
    expect(
      find.byKey(const ValueKey('music-queue-file:/d.m4a')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('music-queue-file:/e.m4a')), findsNothing);
    await tester.ensureVisible(
      find.byKey(const ValueKey('soda-playlist-expand')),
    );
    await tester.tap(find.byKey(const ValueKey('soda-playlist-expand')));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('music-queue-file:/e.m4a')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('music-queue-file:/f.m4a')),
      findsOneWidget,
    );
    expect(find.text('收起'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('soda-playlist-expand')));
    await tester.pump();

    // 点击队列曲目跳转并收起面板。
    await tester.tap(find.byKey(const ValueKey('music-queue-file:/c.m4a')));
    await tester.pumpAndSettle();
    expect(session.index, 2);
    expect(find.byKey(const ValueKey('soda-more-sheet')), findsNothing);

    // 待播曲目可下一首播放 / 移除。
    await _openMore(tester);
    await tester.ensureVisible(
      find.byKey(const ValueKey('music-queue-more-3')),
    );
    await tester.tap(find.byKey(const ValueKey('music-queue-more-3')));
    await tester.pumpAndSettle();
    expect(find.text('下一首播放'), findsOneWidget);
    await tester.tap(find.text('移除'));
    await tester.pumpAndSettle();
    expect(session.queue.length, 5);
    expect(session.queue.map((track) => track.title), isNot(contains('第四首')));
    await _closeSheetByBarrier(tester);

    // 播放速度 / 曲目信息是顶部圆形按钮：点击后切到独立底部弹窗。
    await _openMore(tester);
    expect(find.byKey(const ValueKey('soda-more-speed')), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-more-info')), findsOneWidget);
    expect(find.text('1.0x'), findsOneWidget);
    expect(find.text('0.5x'), findsNothing);
    expect(find.text('标题'), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('soda-more-speed')));
    await tester.tap(find.byKey(const ValueKey('soda-more-speed')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-more-sheet')), findsNothing);
    expect(find.byKey(const ValueKey('soda-speed-sheet')), findsOneWidget);
    expect(find.text('倍速播放 1.0x'), findsOneWidget);
    for (final label in ['0.5x', '1.0x', '1.5x', '2.0x']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('应用到全部音乐'), findsOneWidget);

    // 滑杆 0.5–2.0、0.1 步进，点按 / 拖动即时生效并更新标题。
    final slider = find.byKey(const ValueKey('soda-speed-slider'));
    final rect = tester.getRect(slider);
    await tester.tapAt(Offset(rect.left + rect.width * 0.4, rect.center.dy));
    await tester.pumpAndSettle();
    expect(session.speed, 1.1);
    expect(session.globalSpeed, 1.1);
    expect(session.speedAppliesToAll, isTrue);
    expect(find.text('倍速播放 1.1x'), findsOneWidget);

    // 取消「应用到全部音乐」后只临时改当前曲，全局速度不变。
    await tester.tap(find.byKey(const ValueKey('soda-speed-all')));
    await tester.pumpAndSettle();
    expect(session.speedAppliesToAll, isFalse);
    await tester.tapAt(Offset(rect.left + rect.width * 0.66, rect.center.dy));
    await tester.pumpAndSettle();
    expect(session.speed, 1.5);
    expect(session.globalSpeed, 1.1);
    expect(find.text('倍速播放 1.5x'), findsOneWidget);

    // 再次勾选会把当前倍速提升为全局速度。
    await tester.tap(find.byKey(const ValueKey('soda-speed-all')));
    await tester.pumpAndSettle();
    expect(session.speedAppliesToAll, isTrue);
    expect(session.globalSpeed, 1.5);

    // 取消勾选后调到 1.1x，切歌恢复全局 1.5x。
    await tester.tap(find.byKey(const ValueKey('soda-speed-all')));
    await tester.pumpAndSettle();
    await tester.tapAt(Offset(rect.left + rect.width * 0.4, rect.center.dy));
    await tester.pumpAndSettle();
    expect(session.speed, 1.1);
    expect(session.globalSpeed, 1.5);
    await _closeSheetByBarrier(tester);
    expect(find.byKey(const ValueKey('soda-speed-sheet')), findsNothing);
    await session.skipNext();
    await tester.pumpAndSettle();
    expect(session.speed, 1.5);
    expect(session.speedAppliesToAll, isTrue);

    // 更多入口行显示当前倍速；曲目信息打开独立弹窗并收起更多。
    await _openMore(tester);
    expect(find.text('1.5x'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('soda-more-info')));
    await tester.tap(find.byKey(const ValueKey('soda-more-info')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-more-sheet')), findsNothing);
    expect(find.byKey(const ValueKey('soda-info-sheet')), findsOneWidget);
    expect(find.text('曲目信息'), findsOneWidget);
    for (final label in ['标题', '作者', '平台', '文件名', '时长']) {
      expect(find.text(label), findsOneWidget);
    }
    await _closeSheetByBarrier(tester);
    expect(find.byKey(const ValueKey('soda-info-sheet')), findsNothing);
  });

  testWidgets('仿汽水更多播放列表拖拽排序接入统一落位反馈', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([
      _track('第一首', '/a.m4a'),
      _track('第二首', '/b.m4a'),
      _track('第三首', '/c.m4a'),
      _track('第四首', '/d.m4a'),
    ], startIndex: 0);
    final mode = _mode(MusicPlayerMode.soda);
    await _pump(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
    );
    await _openMore(tester);

    final list = find.byType(ReorderableListView);
    expect(list, findsOneWidget);
    expect(tester.widget<ReorderableListView>(list).proxyDecorator, isNotNull);
    final before = tester.widget<MotionReplay>(
      find.byKey(const ValueKey('music-queue-file:/c.m4a')),
    );
    expect(before.trigger, MotionTriggerKind.reorderSettle);
    expect(before.signal, 0);

    final handle = find.byType(ReorderableDragStartListener).at(1);
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump();
    await gesture.moveBy(const Offset(0, -120));
    await tester.pump(const Duration(milliseconds: 250));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(session.queue.map((track) => track.title), [
      '第一首',
      '第三首',
      '第二首',
      '第四首',
    ]);
    final moved = tester.widget<MotionReplay>(
      find.byKey(const ValueKey('music-queue-file:/c.m4a')),
    );
    expect(moved.trigger, MotionTriggerKind.reorderSettle);
    expect(moved.signal, 1);
  });

  testWidgets('仿汽水错误态重试与进度拖动', (tester) async {
    final engine = FakeMusicPlaybackEngine()..failLocations.add('/a.m4a');
    final session = _session(engine);
    await session.playQueue([_track('第一首', '/a.m4a')], startIndex: 0);
    final mode = _mode(MusicPlayerMode.soda);
    await _pump(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
    );
    expect(find.text('文件已不存在或无法打开'), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-retry')), findsOneWidget);

    engine.failLocations.remove('/a.m4a');
    await tester.tap(find.byKey(const ValueKey('soda-retry')));
    await tester.pumpAndSettle();
    expect(find.text('文件已不存在或无法打开'), findsNothing);
    expect(engine.opened['/a.m4a']!.playCalls, 1);

    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey('soda-progress'))),
    );
    await tester.pumpAndSettle();
    expect(engine.opened['/a.m4a']!.seeks.last, const Duration(seconds: 30));
    expect(find.text('00:30'), findsOneWidget);
  });

  testWidgets('仿汽水模式无歌显示空态，路由内不显示本地 / 已下载按钮', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final mode = _mode(MusicPlayerMode.soda);
    await _pump(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
    );
    expect(find.byKey(const ValueKey('soda-empty-title')), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-empty-local')), findsNothing);
    expect(find.byKey(const ValueKey('soda-empty-downloaded')), findsNothing);
    expect(find.byKey(const ValueKey('soda-feed')), findsNothing);
  });

  testWidgets('仿汽水每首歌的背景按封面主色与明暗方向整页绘制并随滑动切换', (tester) async {
    MusicCoverColorCache.resetForTest();
    addTearDown(MusicCoverColorCache.resetForTest);
    const green = Color(0xFF22AA55);
    const purple = Color(0xFFAA44CC);
    const greenDirection = Offset(-1, -1);
    const purpleDirection = Offset(1, 1);
    MusicCoverColorCache.profileLoaderOverride = (track) async =>
        MusicCoverProfile(
          color: track.title == '第一首' ? green : purple,
          lightDirection: track.title == '第一首'
              ? greenDirection
              : purpleDirection,
        );
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([
      _track('第一首', '/a.m4a', cover: 'https://example.com/a.jpg'),
      _track('第二首', '/b.m4a', cover: 'https://example.com/b.jpg'),
    ], startIndex: 0);
    final mode = _mode(MusicPlayerMode.soda);
    await _pump(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
    );
    await tester.pumpAndSettle();
    LinearGradient gradientOf(String key) {
      final box = tester.widget<DecoratedBox>(
        find.byKey(ValueKey('soda-page-bg-$key')),
      );
      return (box.decoration as BoxDecoration).gradient! as LinearGradient;
    }

    final first = gradientOf('file:/a.m4a');
    final expectedFirst = coverBackdropColors(
      green,
      lightDirection: greenDirection,
    );
    expect(first.begin, expectedFirst.begin);
    expect(first.end, expectedFirst.end);
    expect(first.colors.first, expectedFirst.start);
    expect(first.colors.last, expectedFirst.finish);

    await tester.drag(
      find.byKey(const ValueKey('soda-feed')),
      const Offset(0, -500),
    );
    await tester.pumpAndSettle();
    expect(session.index, 1);
    final second = gradientOf('file:/b.m4a');
    final expectedSecond = coverBackdropColors(
      purple,
      lightDirection: purpleDirection,
    );
    expect(second.begin, expectedSecond.begin);
    expect(second.end, expectedSecond.end);
    expect(second.colors.first, expectedSecond.start);
    expect(second.colors.last, expectedSecond.finish);
    expect(second.colors.first, isNot(first.colors.first));
    expect(second.begin, isNot(first.begin));
    expect(second.end, isNot(first.end));
  });

  testWidgets('仿汽水更多面板与弹出动作面板跟随外层主题而非封面取色', (tester) async {
    MusicCoverColorCache.resetForTest();
    addTearDown(MusicCoverColorCache.resetForTest);
    const green = Color(0xFF44AA66);
    MusicCoverColorCache.profileLoaderOverride = (_) async =>
        const MusicCoverProfile(color: green, lightDirection: Offset(-1, -1));
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([
      _track('第一首', '/a.m4a', cover: 'https://example.com/a.jpg'),
    ], startIndex: 0);
    final mode = _mode(MusicPlayerMode.soda);
    final theme = DeepseekLightTheme();
    await _pump(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
      theme: theme,
    );
    await tester.pumpAndSettle();
    final baseTokens = theme.tokens;
    await _openMore(tester);
    final sheet = tester.widget<Container>(
      find.byKey(const ValueKey('soda-more-sheet')),
    );
    final decoration = sheet.decoration! as BoxDecoration;
    expect(decoration.color, baseTokens.music.sheet);

    await tester.tap(find.byKey(const ValueKey('soda-more-add')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-more-sheet')), findsNothing);
    expect(find.text('加入歌单'), findsOneWidget);
    final materials = tester.widgetList<Material>(
      find.ancestor(of: find.text('加入歌单'), matching: find.byType(Material)),
    );
    expect(
      materials.any((material) => material.color == baseTokens.colors.panel),
      isTrue,
    );
  });

  testWidgets('仿汽水操作行仅图标：左三右一、无文案、实心图标与主题色，时间贴近进度条', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([_track('第一首', '/a.m4a')], startIndex: 0);
    final mode = _mode(MusicPlayerMode.soda);
    await _pump(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
    );
    final tokens = tester.element(find.byType(MusicPlayerPage)).tokens;
    final favorite = find.byKey(const ValueKey('soda-action-favorite'));
    final comment = find.byKey(const ValueKey('soda-action-comment'));
    final share = find.byKey(const ValueKey('soda-action-share'));
    final more = find.byKey(const ValueKey('soda-more'));
    for (final finder in [favorite, comment, share, more]) {
      expect(finder, findsOneWidget);
      expect(
        find.descendant(of: finder, matching: find.byType(Text)),
        findsNothing,
      );
    }
    final favoriteRect = tester.getRect(favorite);
    final commentRect = tester.getRect(comment);
    final shareRect = tester.getRect(share);
    final moreRect = tester.getRect(more);
    expect(
      commentRect.center.dx - favoriteRect.center.dx,
      closeTo(tokens.soda.actionButtonSize + tokens.soda.actionGap, 0.01),
    );
    expect(
      shareRect.center.dx - commentRect.center.dx,
      closeTo(tokens.soda.actionButtonSize + tokens.soda.actionGap, 0.01),
    );
    expect(moreRect.center.dx, greaterThan(shareRect.center.dx + 80));
    expect(moreRect.right, closeTo(390 - tokens.metrics.xl, 0.01));
    PixelIcon iconOf(Finder button) => tester.widget<PixelIcon>(
      find.descendant(of: button, matching: find.byType(PixelIcon)),
    );
    expect(iconOf(favorite).icon.data, tokens.icons.sodaFavorite.data);
    expect(iconOf(comment).icon.data, tokens.icons.sodaComment.data);
    expect(iconOf(share).icon.data, tokens.icons.sodaShare.data);
    expect(iconOf(more).icon.data, tokens.icons.sodaMore.data);
    for (final finder in [favorite, comment, share, more]) {
      expect(iconOf(finder).size, tokens.soda.actionIconSize);
    }
    Finder iconFinderOf(Finder button) =>
        find.descendant(of: button, matching: find.byType(PixelIcon));
    final cover = tester.getRect(find.byKey(const ValueKey('soda-cover')));
    final favoriteIconRect = tester.getRect(iconFinderOf(favorite));
    final moreIconRect = tester.getRect(iconFinderOf(more));
    expect(favoriteIconRect.left, closeTo(cover.left, 0.01));
    expect(moreIconRect.right, closeTo(cover.right, 0.01));
    expect(moreIconRect.width, favoriteIconRect.width);
    expect(moreIconRect.height, favoriteIconRect.height);
    expect(iconOf(favorite).color, tokens.soda.foreground);
    expect(iconOf(comment).color, tokens.soda.foreground);
    expect(iconOf(share).color, tokens.soda.foreground);
    expect(iconOf(more).color, tokens.soda.muted);

    final elapsed = tester.getRect(find.byKey(const ValueKey('soda-elapsed')));
    final total = tester.getRect(find.byKey(const ValueKey('soda-total')));
    final progress = tester.getRect(
      find.byKey(const ValueKey('soda-progress')),
    );
    expect(progress.top - elapsed.bottom, closeTo(tokens.metrics.xs / 2, 0.2));
    expect(progress.top - total.bottom, closeTo(tokens.metrics.xs / 2, 0.2));
    expect(progress.height, tokens.soda.progressTouchHeight);
  });

  testWidgets('仿汽水本地曲目：喜欢 / 加歌单 / 少推荐真实生效', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final track = _track('第一首', '/a.m4a');
    await session.playQueue([track], startIndex: 0);
    final mode = _mode(MusicPlayerMode.soda);
    await _pump(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
    );

    // 喜欢开关：只切换填充图标与主题强调色，不显示文字标签。
    final key = session.currentTrack!.progressKey;
    final favoriteBtn = find.byKey(const ValueKey('soda-action-favorite'));
    PixelIcon favoriteIcon() => tester.widget<PixelIcon>(
      find.descendant(of: favoriteBtn, matching: find.byType(PixelIcon)),
    );
    final tokens = tester.element(favoriteBtn).tokens;
    expect(favoriteIcon().icon.data, tokens.icons.sodaFavorite.data);
    expect(favoriteIcon().color, tokens.soda.foreground);
    await tester.tap(favoriteBtn);
    await tester.pumpAndSettle();
    expect(session.taste.isFavorite(key), isTrue);
    expect(find.text('已喜欢'), findsNothing);
    expect(favoriteIcon().icon.data, tokens.icons.sodaFavorite.data);
    expect(favoriteIcon().color, tokens.soda.played);
    expect(favoriteIcon().size, tokens.soda.actionIconSize);
    await tester.tap(favoriteBtn);
    await tester.pumpAndSettle();
    expect(session.taste.isFavorite(key), isFalse);
    expect(find.text('喜欢'), findsNothing);
    expect(favoriteIcon().icon.data, tokens.icons.sodaFavorite.data);
    expect(favoriteIcon().color, tokens.soda.foreground);

    // 加歌单：新建歌单并加入；重复加入提示已在歌单中。
    await _openMore(tester);
    await tester.tap(find.byKey(const ValueKey('soda-more-add')));
    await tester.pumpAndSettle();
    expect(find.text('加入歌单'), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-more-sheet')), findsNothing);
    await tester.tap(find.text('新建歌单'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '通勤');
    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();
    expect(session.taste.playlists.single.name, '通勤');
    expect(session.taste.playlists.single.tracks.single.progressKey, key);
    expect(find.text('已加入歌单：通勤'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    await _openMore(tester);
    await tester.tap(find.byKey(const ValueKey('soda-more-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('通勤（1）'));
    await tester.pumpAndSettle();
    expect(find.text('已在歌单中：通勤'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    // 少推荐切换并自动关闭更多面板。
    await _openMore(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('soda-more-dislike')));
    await tester.tap(find.byKey(const ValueKey('soda-more-dislike')));
    await tester.pumpAndSettle();
    expect(session.taste.isDisliked(key), isTrue);
    expect(find.text('已减少推荐'), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-more-sheet')), findsNothing);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    await _openMore(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('soda-more-dislike')));
    await tester.tap(find.byKey(const ValueKey('soda-more-dislike')));
    await tester.pumpAndSettle();
    expect(session.taste.isDisliked(key), isFalse);
    expect(find.text('已恢复推荐'), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-more-sheet')), findsNothing);
  });
}
