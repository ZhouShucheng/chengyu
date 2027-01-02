import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/app/app_route_tracker.dart';
import 'package:chengyu_app/app/app_shell.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/music/widgets/mini_music_player.dart';
import 'package:chengyu_app/features/music/widgets/music_overlay_host.dart';
import 'package:chengyu_app/features/music/player/music_player_page.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_ios_files.dart';
import '../support/fake_music_playback.dart';

MusicTrack _track(String name, String path) => MusicTrack(
  title: name,
  location: DownloadLocation.file(path),
  artist: '作者甲',
  source: '抖音',
  fileName: '$name.m4a',
  duration: const Duration(minutes: 1),
);

MusicPlaybackSession _session(
  FakeMusicPlaybackEngine engine, {
  MemoryMusicProgressStore? progress,
}) {
  final session = MusicPlaybackSession(
    engine: engine,
    progressStore: progress ?? MemoryMusicProgressStore(),
    sessionStore: MemoryMusicSessionStore(),
    audioFocus: const NoopAudioFocusService(),
  );
  addTearDown(session.dispose);
  return session;
}

Future<void> _pumpShell(WidgetTester tester, Widget home) async {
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
  await tester.pump();
}

void main() {
  testWidgets('迷你播放条显示标题、提示、播放暂停、下一首与点击展开', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final progress = MemoryMusicProgressStore()
      ..positions['file:/a.m4a'] = const Duration(seconds: 12);
    final session = _session(engine, progress: progress);
    await session.playQueue([
      _track('第一首', '/a.m4a'),
      _track('第二首', '/b.m4a'),
    ], startIndex: 0);
    var opened = false;
    await _pumpShell(
      tester,
      Scaffold(
        body: Column(
          children: [
            const Spacer(),
            MusicMiniPlayer(session: session, onOpen: () => opened = true),
          ],
        ),
      ),
    );
    expect(find.byKey(const ValueKey('music-mini-player')), findsOneWidget);
    expect(find.text('第一首'), findsOneWidget);
    expect(find.text('已从 00:12 继续'), findsOneWidget);

    final controller = engine.opened['/a.m4a']!;
    await tester.tap(find.byKey(const ValueKey('mini-play')));
    await tester.pump();
    expect(controller.pauseCalls, 1);
    expect(session.playing, isFalse);
    await tester.tap(find.byKey(const ValueKey('mini-play')));
    await tester.pump();
    expect(session.playing, isTrue);

    await tester.tap(find.byKey(const ValueKey('mini-next')));
    await tester.pump();
    expect(session.currentTrack?.title, '第二首');
    expect(find.text('第二首'), findsOneWidget);

    await tester.tap(find.text('第二首'));
    await tester.pump();
    expect(opened, isTrue);
  });

  testWidgets('全局浮层在二级页显示迷你条，全屏播放器与弹窗时隐藏', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([_track('第一首', '/a.m4a')], startIndex: 0);
    final navigatorKey = GlobalKey<NavigatorState>();
    final tracker = AppRouteTracker();
    addTearDown(tracker.dispose);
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
              navigatorKey: navigatorKey,
              navigatorObservers: [tracker],
              builder: (context, child) => MusicOverlayHost(
                session: session,
                navigatorKey: navigatorKey,
                routeTracker: tracker,
                child: child ?? const SizedBox.shrink(),
              ),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: PixelButton(
                      label: '进入二级页',
                      onTap: () => Navigator.of(context).push(
                        pixelRoute<void>(
                          context,
                          (_) => Builder(
                            builder: (pageContext) => Scaffold(
                              body: Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    PixelButton(
                                      label: '弹窗',
                                      onTap: () => showDialog<void>(
                                        context: pageContext,
                                        builder: (_) => const AlertDialog(
                                          content: Text('示例弹窗'),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 根路由由 AppShell 自己的迷你条负责，浮层不重复显示。
    expect(find.byKey(const ValueKey('music-mini-player')), findsNothing);
    await tester.tap(find.text('进入二级页'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('music-mini-player')), findsOneWidget);
    expect(find.text('第一首'), findsOneWidget);
    // 浮层不在 Scaffold 内，不能继承 MaterialApp 的黄色双下划线调试样式。
    final titleStyle = tester
        .widget<RichText>(
          find.descendant(
            of: find.text('第一首'),
            matching: find.byType(RichText),
          ),
        )
        .text
        .style;
    expect(titleStyle?.decoration, anyOf(isNull, TextDecoration.none));

    await tester.tap(find.byKey(const ValueKey('music-mini-player')));
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsOneWidget);
    expect(find.byKey(const ValueKey('music-mini-player')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('music-collapse')));
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsNothing);
    expect(find.byKey(const ValueKey('music-mini-player')), findsOneWidget);

    await tester.tap(find.text('弹窗'));
    await tester.pumpAndSettle();
    expect(find.text('示例弹窗'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-mini-player')), findsNothing);
  });

  testWidgets('退出全屏播放页时底层二级页的迷你条随路由立刻露出', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([_track('第一首', '/a.m4a')], startIndex: 0);
    // 暂停避免黑胶唱片持续旋转导致 pumpAndSettle 不结束；只验证路由退出时序。
    await session.togglePlay();
    final navigatorKey = GlobalKey<NavigatorState>();
    final tracker = AppRouteTracker();
    addTearDown(tracker.dispose);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: false,
        child: AppThemeScope(
          theme: defaultTheme,
          child: AppUiScope(
            slots: AppUiSlots.empty,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              navigatorKey: navigatorKey,
              navigatorObservers: [tracker],
              builder: (context, child) => MusicOverlayHost(
                session: session,
                navigatorKey: navigatorKey,
                routeTracker: tracker,
                child: child ?? const SizedBox.shrink(),
              ),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: PixelButton(
                      label: '进入二级页',
                      onTap: () => Navigator.of(context).push(
                        pixelRoute<void>(
                          context,
                          (_) =>
                              const Scaffold(body: Center(child: Text('二级页'))),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('进入二级页'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('music-mini-player')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('music-mini-player')));
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsOneWidget);

    // 退场动画尚未结束时，底层二级页的迷你条已随路由露出，不再等全屏页销毁。
    await tester.tap(find.byKey(const ValueKey('music-collapse')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.byType(MusicPlayerPage), findsOneWidget);
    expect(find.byKey(const ValueKey('music-mini-player')), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsNothing);
    expect(find.byKey(const ValueKey('music-mini-player')), findsOneWidget);
  });

  testWidgets('二级页起播或打开动作表时 MusicRouteChrome 不重建页面状态', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final navigatorKey = GlobalKey<NavigatorState>();
    final tracker = AppRouteTracker();
    addTearDown(tracker.dispose);
    var mountCount = 0;
    double? lastBottomPadding;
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
              navigatorKey: navigatorKey,
              navigatorObservers: [tracker],
              builder: (context, child) => MusicOverlayHost(
                session: session,
                navigatorKey: navigatorKey,
                routeTracker: tracker,
                child: child ?? const SizedBox.shrink(),
              ),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: PixelButton(
                      label: '进入歌单',
                      onTap: () => Navigator.of(context).push(
                        pixelRoute<void>(
                          context,
                          (_) => _MountProbePage(
                            onMount: () => mountCount += 1,
                            onBottomPadding: (value) =>
                                lastBottomPadding = value,
                            onPlay: () => session.playQueue([
                              _track('第一首', '/a.m4a'),
                            ], startIndex: 0),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('进入歌单'));
    await tester.pumpAndSettle();
    expect(mountCount, 1);
    expect(lastBottomPadding, 0);

    // 首次起播（hasTrack false -> true）：页面 State 保持存活，底部安全留白生效。
    await tester.tap(find.text('起播'));
    await tester.pumpAndSettle();
    expect(mountCount, 1);
    expect(find.byKey(const ValueKey('music-mini-player')), findsOneWidget);
    final playingPadding = lastBottomPadding;
    expect(playingPadding, greaterThan(0));

    // 打开动作表（isModal false -> true）与关闭（true -> false）：页面 State 仍不重建，留白不跳动。
    await tester.tap(find.text('更多'));
    await tester.pumpAndSettle();
    expect(find.text('下一首播放'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-mini-player')), findsNothing);
    expect(mountCount, 1);
    expect(lastBottomPadding, playingPadding);

    await tester.tap(find.text('下一首播放'));
    await tester.pumpAndSettle();
    expect(find.text('下一首播放'), findsNothing);
    expect(find.byKey(const ValueKey('music-mini-player')), findsOneWidget);
    expect(mountCount, 1);
    expect(lastBottomPadding, playingPadding);
  });

  testWidgets('AppShell 在底部导航上方常驻迷你播放条，可打开公共播放器', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playQueue([_track('第一首', '/a.m4a')], startIndex: 0);
    final tasks = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(tasks.dispose);
    await _pumpShell(
      tester,
      AppShell(
        files: FakeIosFiles(),
        playback: engine,
        mediaTasks: tasks,
        musicSession: session,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('music-mini-player')), findsOneWidget);
    final miniRect = tester.getRect(
      find.byKey(const ValueKey('music-mini-player')),
    );
    final tabBar = find.byType(PixelTabBar);
    expect(tabBar, findsOneWidget);
    final tabRect = tester.getRect(tabBar);
    expect(miniRect.bottom, lessThanOrEqualTo(tabRect.top + 0.5));

    await tester.tap(find.text('第一首'));
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('music-collapse')));
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsNothing);
    expect(find.byKey(const ValueKey('music-mini-player')), findsOneWidget);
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

class _MountProbePage extends StatefulWidget {
  const _MountProbePage({
    required this.onMount,
    required this.onBottomPadding,
    required this.onPlay,
  });

  final VoidCallback onMount;
  final ValueChanged<double> onBottomPadding;
  final Future<void> Function() onPlay;

  @override
  State<_MountProbePage> createState() => _MountProbePageState();
}

class _MountProbePageState extends State<_MountProbePage> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    widget.onBottomPadding(MediaQuery.paddingOf(context).bottom);
    return PixelPage(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PixelButton(label: '起播', onTap: () => widget.onPlay()),
            SizedBox(height: t.metrics.sm),
            PixelButton(
              label: '更多',
              onTap: () => showPixelActionSheet<String>(
                context: context,
                title: '测试歌曲',
                actions: [
                  PixelSheetAction(
                    icon: t.icons.playlist,
                    label: '下一首播放',
                    value: 'next',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
