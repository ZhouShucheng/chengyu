import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/features/music/player/music_player_page.dart';
import 'package:chengyu_app/features/music/session/music_player_mode.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_music_playback.dart';

MusicTrack _track(String name, String path, {String source = '抖音'}) =>
    MusicTrack(
      title: name,
      location: DownloadLocation.file(path),
      artist: '作者甲',
      source: source,
      fileName: '$name.m4a',
      duration: const Duration(minutes: 1),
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
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: reduceMotion,
      child: AppThemeScope(
        theme: defaultTheme,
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
    expect(find.text('抖音 · 1 / 2'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('soda-mode-toggle')));
    await tester.pumpAndSettle();
    expect(mode.mode, MusicPlayerMode.classic);
    expect(find.byKey(const ValueKey('music-turntable')), findsOneWidget);
    expect(session.playing, isTrue);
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

    // 向上滑 = 下一首。
    await tester.drag(feed, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(session.index, 1);
    expect(session.currentTrack?.title, '第二首');

    // 向下滑 = 上一首（不触发 3 秒重播当前曲）。
    await tester.drag(feed, const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(session.index, 0);

    // 队首顺序模式下再往下滑回弹，保持当前曲目。
    await tester.drag(feed, const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(session.index, 0);

    // 队尾顺序模式下继续上滑回弹。
    await session.jumpTo(2);
    await tester.pumpAndSettle();
    await tester.drag(feed, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(session.index, 2);

    // 列表循环时队尾上滑回绕到第一首。
    await tester.tap(find.byKey(const ValueKey('soda-playmode')));
    await tester.pump();
    expect(session.playMode, MusicPlayMode.repeatAll);
    await tester.drag(feed, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(session.index, 0);

    // 单曲循环时上滑仍然切下一首。
    await tester.tap(find.byKey(const ValueKey('soda-playmode')));
    await tester.pump();
    expect(session.playMode, MusicPlayMode.repeatOne);
    await tester.drag(feed, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(session.index, 1);
  });

  testWidgets('仿汽水占位按钮、更多面板、队列面板与关闭播放', (tester) async {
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

    for (final key in [
      'soda-action-favorite',
      'soda-action-comment',
      'soda-action-share',
    ]) {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pump();
      expect(find.text('暂未支持'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('暂未支持'), findsNothing);
    }

    await tester.tap(find.byKey(const ValueKey('soda-action-more')));
    await tester.pump();
    expect(find.text('播放速度'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('music-speed-1.5x')));
    await tester.pump();
    expect(session.speed, 1.5);
    expect(find.text('播放速度'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('soda-queue')));
    await tester.pump();
    expect(find.text('播放队列'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('music-queue-file:/c.m4a')));
    await tester.pumpAndSettle();
    expect(session.index, 2);
    expect(find.text('播放队列'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('soda-action-more')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('music-close-playback')));
    await tester.pumpAndSettle();
    expect(session.hasTrack, isFalse);
    expect(find.byKey(const ValueKey('soda-empty-title')), findsOneWidget);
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
}
