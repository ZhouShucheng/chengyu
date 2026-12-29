import 'package:chengyu_app/capabilities/video_feed/video_feed.dart';

import 'package:chengyu_app/features/video/player/video_player_widgets.dart';
import 'package:chengyu_app/features/video/player/video_series_player.dart';
import 'package:chengyu_app/features/video/session/video_feed_session.dart';
import 'package:chengyu_app/features/video/session/video_models.dart';
import 'package:chengyu_app/features/video/session/video_prefs_controller.dart';
import 'package:chengyu_app/features/video/session/video_progress_store.dart';
import 'package:chengyu_app/features/video/session/video_stores.dart';
import 'package:chengyu_app/ui/ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/video_fakes.dart';

class _Harness {
  _Harness({
    required this.session,
    required this.prefs,
    required this.collection,
    required this.engine,
    required this.system,
    required this.share,
  });

  final VideoFeedSession session;
  final VideoPrefsController prefs;
  final VideoCollectionStore collection;
  final FakeVideoEngine engine;
  final FakePlayerSystem system;
  final FakeMediaShare share;
}

Future<_Harness> _pump(
  WidgetTester tester, {
  required VideoSeries series,
  double? aspect,
  bool autoPlay = true,
  bool routed = false,
  Uint8List? frameBytes,
}) async {
  final engine = FakeVideoEngine(aspect: aspect, frameBytes: frameBytes);
  final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
  final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
  final system = FakePlayerSystem();
  final share = FakeMediaShare();
  await collection.load();
  final session = VideoFeedSession(
    engine: engine,
    progress: MemoryVideoProgressStore(),
    collection: collection,
    prefs: prefs,
    resolvePlayback: (id, episode) async {
      if (id != series.id) {
        throw StateError('unexpected series $id');
      }
      final index = episode.clamp(0, series.episodes.length - 1);
      return VideoFeedPlayback(location: series.episodes[index].location);
    },
  );
  addTearDown(session.dispose);
  addTearDown(prefs.dispose);
  addTearDown(collection.dispose);
  await session.playQueue([series], autoPlay: autoPlay);
  final harness = _Harness(
    session: session,
    prefs: prefs,
    collection: collection,
    engine: engine,
    system: system,
    share: share,
  );

  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final player = VideoSeriesPlayer(
    session: session,
    prefs: prefs,
    system: system,
    share: share,
  );
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: true,
      child: AppThemeScope(
        theme: defaultTheme,
        child: AppUiScope(
          slots: AppUiSlots.empty,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: routed
                ? Builder(
                    builder: (context) => Scaffold(
                      body: Center(
                        child: PixelButton(
                          key: const ValueKey('open-series'),
                          label: '打开整剧',
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => PixelMediaStage(
                                child: VideoSeriesPlayer(
                                  session: session,
                                  prefs: prefs,
                                  system: system,
                                  share: share,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                : PixelMediaStage(child: player),
          ),
        ),
      ),
    ),
  );
  if (routed) {
    await tester.tap(find.byKey(const ValueKey('open-series')));
  }
  await tester.pumpAndSettle();
  return harness;
}

Future<void> _pressSystemBack(WidgetTester tester) async {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  await messenger.handlePlatformMessage(
    SystemChannels.navigation.name,
    SystemChannels.navigation.codec.encodeMethodCall(
      const MethodCall('popRoute'),
    ),
    (_) {},
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('默认锁竖屏并沉浸式，完整级显示顶栏、操作列、标题、选集与清屏', (tester) async {
    final harness = await _pump(tester, series: fakeMultiEpisodeSeries('三集短剧'));

    expect(harness.system.calls, containsAllInOrder(['portrait', 'immersive']));
    expect(find.text('第 1 集'), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-back')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-speed')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-more')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-favorite')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-share')), findsOneWidget);
    expect(find.text('三集短剧'), findsOneWidget);
    expect(find.text('选集 · 共 3 集'), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-clear')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-fullscreen')), findsNothing);
  });

  testWidgets('单集不显示选集条，横屏片只显示全屏按钮不自动转横屏', (tester) async {
    final harness = await _pump(
      tester,
      series: fakeSeries('单集', index: 0),
      aspect: 16 / 9,
    );
    expect(find.textContaining('选集'), findsNothing);
    expect(
      find.byKey(const ValueKey('video-series-fullscreen')),
      findsOneWidget,
    );
    expect(harness.system.calls, isNot(contains('landscape')));

    await tester.tap(find.byKey(const ValueKey('video-series-fullscreen')));
    await tester.pump();
    expect(harness.system.calls, contains('landscape'));
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsOneWidget);
  });

  testWidgets('竖屏清屏三级循环，等级1/2点击暂停继续，等级3点击只弹退出全屏', (tester) async {
    final harness = await _pump(
      tester,
      series: fakeMultiEpisodeSeries('三集短剧'),
      autoPlay: false,
    );
    expect(harness.session.playing, isFalse);
    expect(find.byKey(const ValueKey('video-series-favorite')), findsOneWidget);

    // 等级 1 点击画面：暂停 → 播放，控件不隐藏。
    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(harness.session.playing, isTrue);
    expect(find.byKey(const ValueKey('video-series-favorite')), findsOneWidget);

    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(harness.session.playing, isFalse);

    // 等级 1 → 2：去掉右侧操作列与标题信息，保留顶栏 / 选集 / 清屏。
    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-series-favorite')), findsNothing);
    expect(find.text('三集短剧'), findsNothing);
    expect(find.byKey(const ValueKey('video-series-back')), findsOneWidget);
    expect(find.text('选集 · 共 3 集'), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-clear')), findsOneWidget);

    // 等级 2 点击画面仍是暂停 / 继续。
    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(harness.session.playing, isTrue);

    // 等级 2 → 3：只剩视频（视频页仍在，控件全部消失）。
    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-series-back')), findsNothing);
    expect(find.byKey(const ValueKey('video-series-clear')), findsNothing);
    expect(find.byKey(const ValueKey('video-series-pages')), findsOneWidget);
    expect(harness.session.playing, isTrue);

    // 等级 3 点击：只弹退出全屏，不改变播放状态。
    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('video-series-exit-prompt')),
      findsOneWidget,
    );
    expect(harness.session.playing, isTrue);

    // 点模态空白处收起提示，仍停留在全清；再点按钮回等级 1。
    await tester.tapAt(const Offset(40, 300));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('video-series-exit-prompt')),
      findsNothing,
    );
    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey('video-series-exit-fullscreen')),
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('video-series-exit-prompt')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('video-series-favorite')), findsOneWidget);
    expect(harness.session.playing, isTrue);
  });

  testWidgets('竖屏上下滑切集保留清屏等级与播放状态，首尾不跨剧', (tester) async {
    final harness = await _pump(
      tester,
      series: fakeMultiEpisodeSeries('三集短剧', episodes: 3),
    );
    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();

    // 第一集下滑不越界。
    await tester.drag(
      find.byKey(const ValueKey('video-series-pages')),
      const Offset(0, 600),
    );
    await tester.pumpAndSettle();
    expect(harness.session.episodeIndex, 0);

    // 上滑到第 2 集，仍在精简级并继续播放。
    await tester.drag(
      find.byKey(const ValueKey('video-series-pages')),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    expect(harness.session.episodeIndex, 1);
    expect(harness.engine.opened.last, '/videos/三集短剧.1.mp4');
    expect(harness.session.playing, isTrue);
    expect(find.byKey(const ValueKey('video-series-favorite')), findsNothing);
    expect(find.byKey(const ValueKey('video-series-clear')), findsOneWidget);
    expect(find.text('第 2 集'), findsOneWidget);

    // 暂停后上滑到第 3 集：保持暂停态。
    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(harness.session.playing, isFalse);
    await tester.drag(
      find.byKey(const ValueKey('video-series-pages')),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    expect(harness.session.episodeIndex, 2);
    expect(harness.session.playing, isFalse);

    // 最后一集上滑不越界。
    await tester.drag(
      find.byKey(const ValueKey('video-series-pages')),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    expect(harness.session.episodeIndex, 2);
  });

  testWidgets('横屏全屏控件自动隐藏、暂停保持、切集只显示集数提示、退出回竖屏', (tester) async {
    final harness = await _pump(
      tester,
      series: fakeMultiEpisodeSeries('三集短剧', episodes: 3),
      aspect: 16 / 9,
    );
    // 先进入精简级，横屏退出后应保留。
    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('video-series-fullscreen')));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsOneWidget);

    // 播放中 3 秒自动隐藏。
    await tester.pump(const Duration(seconds: 3));
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsNothing);

    // 控件隐藏时上滑切到第 2 集：只出现约 1 秒集数提示。
    await tester.drag(
      find.byKey(const ValueKey('video-series-pages')),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    expect(harness.session.episodeIndex, 1);
    expect(find.text('第 2 集'), findsOneWidget);
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsNothing);
    await tester.pump(const Duration(milliseconds: 1100));
    expect(find.text('第 2 集'), findsNothing);

    // 点一下显示控件；暂停后不自动隐藏。
    await tester.tapAt(const Offset(100, 200));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('video-landscape-play')));
    await tester.pump();
    expect(harness.session.playing, isFalse);
    await tester.pump(const Duration(seconds: 4));
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsOneWidget);

    // 继续播放后重新计时隐藏。
    await tester.tap(find.byKey(const ValueKey('video-landscape-play')));
    await tester.pump();
    expect(harness.session.playing, isTrue);
    await tester.pump(const Duration(seconds: 3));
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsNothing);
    await tester.tapAt(const Offset(100, 200));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    // 退出横屏：回竖屏精简级并停在第 2 集。
    await tester.tap(find.byKey(const ValueKey('video-landscape-exit')));
    await tester.pump();
    expect(harness.system.calls, containsAllInOrder(['portrait', 'immersive']));
    expect(find.byKey(const ValueKey('video-series-favorite')), findsNothing);
    expect(find.byKey(const ValueKey('video-series-clear')), findsOneWidget);
    expect(find.text('第 2 集'), findsOneWidget);
    expect(harness.session.episodeIndex, 1);
  });

  testWidgets('横屏播放中缓冲时控件不自动隐藏，缓冲结束后重新计时', (tester) async {
    await _pump(tester, series: fakeMultiEpisodeSeries('三集短剧'), aspect: 16 / 9);
    await tester.tap(find.byKey(const ValueKey('video-series-fullscreen')));
    await tester.pump();
    final controller = find.byType(VideoSeriesPlayer);
    expect(controller, findsOneWidget);
    // 当前控制器缓冲中：4 秒后控件仍在。
    final session = tester
        .widget<VideoSeriesPlayer>(find.byType(VideoSeriesPlayer))
        .session;
    final fake = session.controller! as FakeVideoController;
    fake.setBuffering(true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsOneWidget);

    // 缓冲结束，恢复播放后重新计时 3 秒自动隐藏。
    fake.setBuffering(false);
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsNothing);
  });

  testWidgets('横屏全屏下多集播完自动连播下一集并保持横屏', (tester) async {
    final harness = await _pump(
      tester,
      series: fakeMultiEpisodeSeries('三集短剧', episodes: 2),
      aspect: 16 / 9,
    );
    await tester.tap(find.byKey(const ValueKey('video-series-fullscreen')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsNothing);

    final first = harness.session.controller! as FakeVideoController;
    first.advance(const Duration(minutes: 2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    await tester.pump();

    expect(harness.session.episodeIndex, 1);
    expect(harness.engine.opened.last, '/videos/三集短剧.1.mp4');
    expect(harness.session.playing, isTrue);
    // 控件保持隐藏，仍停在横屏。
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsNothing);
    await tester.tapAt(const Offset(100, 200));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('video-landscape-exit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump();
    expect(find.text('第 2 集'), findsOneWidget);
    expect(harness.session.episodeIndex, 1);
  });

  testWidgets('竖屏整剧页系统返回一键退出；横屏时返回只退出横屏', (tester) async {
    final harness = await _pump(
      tester,
      series: fakeMultiEpisodeSeries('三集短剧'),
      aspect: 16 / 9,
      routed: true,
    );
    // 先在全清级，系统返回仍直接退出整剧页。
    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-series-clear')), findsNothing);

    await _pressSystemBack(tester);
    expect(find.byKey(const ValueKey('open-series')), findsOneWidget);
    expect(find.byType(VideoSeriesPlayer), findsNothing);

    // 再次打开，清屏等级重置为完整级，进入横屏后返回只退出横屏。
    await tester.tap(find.byKey(const ValueKey('open-series')));
    await tester.pumpAndSettle();
    expect(harness.session.episodeIndex, 0);
    expect(find.byKey(const ValueKey('video-series-favorite')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('video-series-fullscreen')));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsOneWidget);

    await _pressSystemBack(tester);
    expect(find.byType(VideoSeriesPlayer), findsOneWidget);
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsNothing);
    expect(find.byKey(const ValueKey('video-series-back')), findsOneWidget);
    expect(
      harness.system.calls.where((call) => call == 'portrait').length,
      greaterThanOrEqualTo(3),
    );

    await _pressSystemBack(tester);
    expect(find.byKey(const ValueKey('open-series')), findsOneWidget);
  });

  testWidgets('清屏按钮两级使用不同递进图标', (tester) async {
    await _pump(tester, series: fakeMultiEpisodeSeries('三集短剧'));
    VideoGlyphIcon clearGlyph() => tester.widget<VideoGlyphIcon>(
      find.descendant(
        of: find.byKey(const ValueKey('video-series-clear')),
        matching: find.byType(VideoGlyphIcon),
      ),
    );
    expect(clearGlyph().kind, VideoGlyphKind.clearToLean);

    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();
    expect(clearGlyph().kind, VideoGlyphKind.clearToClean);

    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-series-clear')), findsNothing);
  });

  testWidgets('竖屏整剧进度条点击与长按预览可用', (tester) async {
    final harness = await _pump(
      tester,
      series: fakeMultiEpisodeSeries('三集短剧'),
      frameBytes: kTestVideoFrameBytes,
    );
    final controller = harness.session.controller! as FakeVideoController;
    final bar = tester.getRect(
      find.descendant(
        of: find.byKey(const ValueKey('video-series-seek')),
        matching: find.byKey(const ValueKey('video-seek-track')),
      ),
    );

    await tester.tapAt(Offset(bar.left + bar.width * 0.25, bar.center.dy));
    await tester.pumpAndSettle();
    expect(controller.seeks.single.inSeconds, closeTo(30, 2));
    expect(harness.session.playing, isTrue);

    final gesture = await tester.startGesture(
      Offset(bar.left + bar.width * 0.5, bar.center.dy),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-seek-preview')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('video-seek-preview-image')),
      findsOneWidget,
    );
    final timeText = tester
        .widget<Text>(find.byKey(const ValueKey('video-seek-preview-time')))
        .textSpan!
        .toPlainText();
    expect(timeText, '1:00/2:00');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(controller.seeks.length, 2);
    expect(harness.session.playing, isTrue);
  });
}
