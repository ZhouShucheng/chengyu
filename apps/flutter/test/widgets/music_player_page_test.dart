import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/features/music/player/music_navigation.dart';
import 'package:chengyu_app/features/music/player/music_player_page.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_music_playback.dart';
import '../support/video_fakes.dart';

MusicTrack _track(
  String name,
  String path, {
  String? artist = '作者甲',
  String? source = '抖音',
  Duration duration = const Duration(minutes: 1),
}) => MusicTrack(
  title: name,
  location: DownloadLocation.file(path),
  artist: artist,
  source: source,
  fileName: '$name.m4a',
  duration: duration,
);

MusicPlaybackSession _session(
  FakeMusicPlaybackEngine engine, {
  MemoryMusicProgressStore? progress,
  MemoryMusicSessionStore? store,
}) {
  final session = MusicPlaybackSession(
    engine: engine,
    progressStore: progress ?? MemoryMusicProgressStore(),
    sessionStore: store ?? MemoryMusicSessionStore(),
    audioFocus: const NoopAudioFocusService(),
  );
  addTearDown(session.dispose);
  return session;
}

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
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
          child: MaterialApp(debugShowCheckedModeBanner: false, home: home),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('全屏播放页只锁竖屏，不切换沉浸式系统栏，退出恢复朝向', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([_track('第一首', '/a.m4a')], startIndex: 0);
    final system = FakePlayerSystem();
    await _pump(tester, MusicPlayerPage(session: session, system: system));
    expect(system.calls, contains('portrait'));
    expect(system.calls, isNot(contains('immersive')));
    expect(system.calls, isNot(contains('edge')));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(system.calls, contains('restore'));
    expect(system.calls, isNot(contains('immersive')));
    expect(system.calls, isNot(contains('edge')));
  });

  testWidgets('全屏播放页展示曲目信息与控制，支持暂停播放、进度拖动与上下首', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([
      _track('第一首', '/a.m4a'),
      _track('第二首', '/b.m4a', artist: '作者乙'),
    ], startIndex: 0);
    await _pump(tester, MusicPlayerPage(session: session));

    expect(find.text('正在播放'), findsOneWidget);
    expect(find.text('抖音'), findsOneWidget);
    expect(find.text('第一首'), findsOneWidget);
    expect(find.text('作者甲'), findsOneWidget);
    expect(find.text('抖音 · 01:00'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-turntable')), findsOneWidget);
    expect(find.byKey(const ValueKey('music-vinyl')), findsOneWidget);
    expect(find.text('00:00'), findsOneWidget);
    expect(find.text('01:00'), findsOneWidget);
    final title = tester.widget<Text>(find.text('第一首'));
    expect(title.style?.fontSize, defaultTheme.tokens.type.heading.fontSize);
    expect(find.byKey(const ValueKey('music-playmode')), findsOneWidget);
    expect(find.byKey(const ValueKey('music-queue')), findsOneWidget);
    expect(find.byKey(const ValueKey('music-more')), findsOneWidget);
    for (final key in [
      'music-action-favorite',
      'music-action-downloaded',
      'music-action-comment',
      'music-action-quality',
      'music-action-effects',
    ]) {
      expect(find.byKey(ValueKey(key)), findsOneWidget);
    }
    for (final label in ['收藏', '已下载', '评论', '高音质', '音效', '更多']) {
      expect(find.text(label), findsOneWidget);
    }
    final tokens = defaultTheme.tokens;
    for (final key in [
      'music-playmode',
      'music-prev',
      'music-next',
      'music-queue',
    ]) {
      final icon = tester.widget<PixelIcon>(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(PixelIcon),
        ),
      );
      expect(
        icon.size,
        tokens.metrics.icon + tokens.metrics.md + tokens.metrics.sm,
      );
    }
    final playIcon = tester.widget<PixelIcon>(
      find.descendant(
        of: find.byKey(const ValueKey('music-play')),
        matching: find.byType(PixelIcon),
      ),
    );
    expect(playIcon.size, tokens.metrics.buttonHeight + tokens.metrics.md);
    for (final key in [
      'music-playmode',
      'music-prev',
      'music-next',
      'music-queue',
    ]) {
      expect(
        tester.getSize(find.byKey(ValueKey(key))).width,
        tokens.metrics.actionButtonHeight,
      );
    }
    expect(
      tester.getSize(find.byKey(const ValueKey('music-play'))).width,
      tokens.metrics.buttonHeight * 2,
    );

    final first = engine.opened['/a.m4a']!;
    await tester.tap(find.byKey(const ValueKey('music-play')));
    await tester.pump();
    expect(first.pauseCalls, 1);
    expect(session.playing, isFalse);
    await tester.tap(find.byKey(const ValueKey('music-play')));
    await tester.pump();
    expect(first.playCalls, 2);
    expect(session.playing, isTrue);

    final progress = find.byKey(const ValueKey('music-progress'));
    await tester.tapAt(tester.getCenter(progress));
    await tester.pump();
    expect(first.seeks.last, const Duration(seconds: 30));
    expect(find.text('00:30'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('music-next')));
    await tester.pump();
    expect(session.index, 1);
    expect(find.text('第二首'), findsOneWidget);
    expect(find.text('作者乙'), findsOneWidget);
    expect(find.text('抖音 · 01:00'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('music-prev')));
    await tester.pump();
    expect(session.index, 0);
    expect(find.text('第一首'), findsOneWidget);
  });

  testWidgets('播放模式单按钮四态循环，倍速并入更多面板', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([
      _track('第一首', '/a.m4a'),
      _track('第二首', '/b.m4a'),
    ], startIndex: 0);
    await _pump(tester, MusicPlayerPage(session: session));

    final modeButton = find.byKey(const ValueKey('music-playmode'));
    expect(session.playMode, MusicPlayMode.sequential);
    await tester.tap(modeButton);
    await tester.pump();
    expect(session.playMode, MusicPlayMode.repeatAll);
    expect(session.repeatMode, MusicRepeatMode.all);
    expect(session.shuffle, isFalse);
    await tester.tap(modeButton);
    await tester.pump();
    expect(session.playMode, MusicPlayMode.repeatOne);
    expect(session.repeatMode, MusicRepeatMode.one);
    await tester.tap(modeButton);
    await tester.pump();
    expect(session.playMode, MusicPlayMode.shuffle);
    expect(session.shuffle, isTrue);
    expect(session.repeatMode, MusicRepeatMode.all);
    await tester.tap(modeButton);
    await tester.pump();
    expect(session.playMode, MusicPlayMode.sequential);
    expect(session.shuffle, isFalse);
    expect(session.repeatMode, MusicRepeatMode.off);

    await tester.tap(find.byKey(const ValueKey('music-more')));
    await tester.pump();
    expect(find.text('播放速度'), findsOneWidget);
    expect(find.text('曲目信息'), findsOneWidget);
    // 播放速度与曲目信息默认只显示标题，点击才展开。
    expect(find.text('0.5x'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('music-more-speed')));
    await tester.pump();
    expect(find.text('0.5x'), findsOneWidget);
    expect(find.text('2.0x'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('music-speed-1.5x')));
    await tester.tap(find.byKey(const ValueKey('music-speed-1.5x')));
    await tester.pump();
    expect(session.speed, 1.5);
    expect(engine.opened['/a.m4a']!.speedCalls.last, 1.5);
    expect(find.text('播放速度'), findsNothing);
  });

  testWidgets('占位操作按钮点击显示暂未支持提示，随后自动消失', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([_track('第一首', '/a.m4a')], startIndex: 0);
    await _pump(tester, MusicPlayerPage(session: session));

    // 收藏对本地曲目是真实开关，不再显示占位提示。
    final key = session.currentTrack!.progressKey;
    await tester.tap(find.byKey(const ValueKey('music-action-favorite')));
    await tester.pumpAndSettle();
    expect(find.text('已收藏'), findsOneWidget);
    expect(session.taste.isFavorite(key), isTrue);
    await tester.tap(find.byKey(const ValueKey('music-action-favorite')));
    await tester.pumpAndSettle();
    expect(find.text('收藏'), findsOneWidget);
    expect(session.taste.isFavorite(key), isFalse);

    for (final key in [
      'music-action-downloaded',
      'music-action-comment',
      'music-action-quality',
      'music-action-effects',
    ]) {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pump();
      expect(find.text('暂未支持'), findsOneWidget);
      expect(find.byKey(const ValueKey('music-notice')), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('暂未支持'), findsNothing);
    }
  });

  testWidgets('队列面板展示完整队列，支持下一首播放、移除与点击跳转', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([
      _track('第一首', '/a.m4a'),
      _track('第二首', '/b.m4a'),
      _track('第三首', '/c.m4a'),
    ], startIndex: 0);
    await _pump(tester, MusicPlayerPage(session: session));

    await tester.tap(find.byKey(const ValueKey('music-queue')));
    await tester.pump();
    expect(find.text('播放队列'), findsOneWidget);
    expect(find.byType(ReorderableDragStartListener), findsNWidgets(2));
    expect(find.byKey(const ValueKey('music-queue-more-0')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('music-queue-more-2')));
    await tester.pumpAndSettle();
    expect(find.text('下一首播放'), findsOneWidget);
    expect(find.text('移除'), findsOneWidget);
    await tester.tap(find.text('下一首播放'));
    await tester.pumpAndSettle();
    expect(session.queue.map((track) => track.title), ['第一首', '第三首', '第二首']);

    await tester.tap(find.byKey(const ValueKey('music-queue-more-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('移除'));
    await tester.pumpAndSettle();
    expect(session.queue.map((track) => track.title), ['第一首', '第三首']);

    await tester.tap(find.byKey(const ValueKey('music-queue-file:/c.m4a')));
    await tester.pump();
    expect(session.index, 1);
    expect(session.currentTrack?.title, '第三首');
    expect(find.text('播放队列'), findsNothing);
    expect(engine.opened['/c.m4a']!.playCalls, 1);
  });

  testWidgets('队列面板拖拽排序接入统一抬起与落位反馈', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([
      _track('第一首', '/a.m4a'),
      _track('第二首', '/b.m4a'),
      _track('第三首', '/c.m4a'),
      _track('第四首', '/d.m4a'),
    ], startIndex: 0);
    await session.togglePlay();
    await _pump(tester, MusicPlayerPage(session: session), reduceMotion: false);
    await tester.tap(find.byKey(const ValueKey('music-queue')));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<ReorderableListView>(find.byType(ReorderableListView))
          .proxyDecorator,
      isNotNull,
    );
    final before = tester.widget<MotionReplay>(
      find.byKey(const ValueKey('music-queue-file:/c.m4a')),
    );
    expect(before.trigger, MotionTriggerKind.reorderSettle);
    expect(before.signal, 0);

    final handle = find.byType(ReorderableDragStartListener).at(1);
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump();
    await gesture.moveBy(const Offset(0, -90));
    await tester.pump(const Duration(milliseconds: 200));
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

  testWidgets('更多面板展示曲目信息，不提供关闭播放', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final store = MemoryMusicSessionStore();
    final session = _session(engine, store: store);
    await session.playQueue([_track('第一首', '/a.m4a')], startIndex: 0);
    await _pump(tester, MusicPlayerPage(session: session));

    await tester.tap(find.byKey(const ValueKey('music-more')));
    await tester.pump();
    expect(find.text('播放速度'), findsOneWidget);
    expect(find.text('曲目信息'), findsOneWidget);
    expect(find.text('标题'), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('music-more-info')));
    await tester.tap(find.byKey(const ValueKey('music-more-info')));
    await tester.pump();
    expect(find.text('标题'), findsOneWidget);
    expect(find.text('作者'), findsOneWidget);
    expect(find.text('平台'), findsOneWidget);
    expect(find.text('文件名'), findsOneWidget);
    expect(find.text('时长'), findsOneWidget);
    expect(find.text('第一首.m4a'), findsOneWidget);
    // 展开曲目信息不影响播放速度保持收起，且再次点击可收起。
    expect(find.text('0.5x'), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('music-more-info')));
    await tester.tap(find.byKey(const ValueKey('music-more-info')));
    await tester.pump();
    expect(find.text('标题'), findsNothing);

    expect(find.byKey(const ValueKey('music-close-playback')), findsNothing);
    expect(find.text('关闭播放'), findsNothing);
    expect(session.hasTrack, isTrue);
    expect(session.playing, isTrue);
  });

  testWidgets('续播提示、文件缺失错误态与重试', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final progress = MemoryMusicProgressStore()
      ..positions['file:/a.m4a'] = const Duration(seconds: 12);
    final session = _session(engine, progress: progress);
    await session.playQueue([_track('第一首', '/a.m4a')], startIndex: 0);
    await _pump(tester, MusicPlayerPage(session: session));
    expect(find.text('已从 00:12 继续'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-notice')), findsOneWidget);
    expect(engine.opened['/a.m4a']!.seeks.last, const Duration(seconds: 12));

    final engine2 = FakeMusicPlaybackEngine()..failLocations.add('/b.m4a');
    final session2 = _session(engine2);
    await session2.playQueue([
      _track('A', '/a.m4a'),
      _track('B', '/b.m4a'),
    ], startIndex: 0);
    await session2.skipNext();
    await tester.pumpAndSettle();
    // 重新渲染到同一个测试树中验证错误态。
    await _pump(tester, MusicPlayerPage(session: session2));
    expect(find.text('文件已不存在或无法打开'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-retry')), findsOneWidget);
    expect(find.text('正在播放'), findsOneWidget);

    engine2.failLocations.remove('/b.m4a');
    await tester.tap(find.byKey(const ValueKey('music-retry')));
    await tester.pumpAndSettle();
    expect(find.text('文件已不存在或无法打开'), findsNothing);
    expect(find.text('B'), findsOneWidget);
    expect(engine2.opened['/b.m4a']!.playCalls, 1);
  });

  testWidgets('在线曲目缺少签名设置时给出「去设置」入口', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    session.refreshRemoteTrack = (track) async =>
        throw const MusicFeedException(
          'SIGN_REQUIRED',
          'YouTube 播放需要先完成签名服务设置',
        );
    await session.playQueue([
      const MusicTrack(
        title: '在线曲目',
        artist: '作者乙',
        source: 'YouTube',
        remote: RemoteMusicInfo(id: 'v1', sourceId: 'youtube', streamUrl: ''),
      ),
    ], startIndex: 0);
    await _pump(tester, MusicPlayerPage(session: session));
    expect(session.errorAction, MusicPlaybackErrorAction.platformLogin);
    expect(find.text('YouTube 播放需要先完成签名服务设置'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-retry')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('music-open-playback-settings')),
      findsOneWidget,
    );
    expect(find.text('去设置'), findsOneWidget);
  });

  testWidgets('播放时黑胶唱片缓慢旋转，暂停停住，减少动画时静止', (tester) async {
    double turns() => tester
        .widget<RotationTransition>(find.byKey(const ValueKey('music-vinyl')))
        .turns
        .value;

    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([_track('第一首', '/a.m4a')], startIndex: 0);
    await _pump(tester, MusicPlayerPage(session: session), reduceMotion: false);
    await tester.pump(const Duration(seconds: 1));
    final spun = turns();
    expect(spun, greaterThan(0));

    await tester.tap(find.byKey(const ValueKey('music-play')));
    await tester.pump();
    final paused = turns();
    await tester.pump(const Duration(seconds: 1));
    expect(turns(), closeTo(paused, 0.0001));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    final engine2 = FakeMusicPlaybackEngine();
    final session2 = _session(engine2);
    await session2.playQueue([_track('第一首', '/a.m4a')], startIndex: 0);
    await _pump(tester, MusicPlayerPage(session: session2));
    await tester.pump(const Duration(seconds: 1));
    expect(turns(), 0);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('收起播放页后继续播放，面板打开时系统返回先关闭面板', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([_track('第一首', '/a.m4a')], startIndex: 0);
    await _pump(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: PixelButton(
              label: '打开播放器',
              onTap: () => openMusicPlayer(context, session),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开播放器'));
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('music-queue')));
    await tester.pump();
    expect(find.text('播放队列'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('播放队列'), findsNothing);
    expect(find.byType(MusicPlayerPage), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('music-collapse')));
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsNothing);
    expect(session.playing, isTrue);

    // 重新打开后向下滑也能收起并继续播放。
    await tester.tap(find.text('打开播放器'));
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsOneWidget);
    await tester.drag(find.text('第一首'), const Offset(0, 220));
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsNothing);
    expect(session.playing, isTrue);
  });
}
