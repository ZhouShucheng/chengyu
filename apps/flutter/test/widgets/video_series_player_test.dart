import 'package:chengyu_app/capabilities/video_feed/video_feed.dart';

import 'package:chengyu_app/features/video/player/video_player_widgets.dart';
import 'package:chengyu_app/features/video/player/video_route.dart';
import 'package:chengyu_app/features/video/player/video_series_player.dart';
import 'package:chengyu_app/features/video/session/video_feed_session.dart';
import 'package:chengyu_app/features/video/session/video_models.dart';
import 'package:chengyu_app/features/video/session/video_prefs_controller.dart';
import 'package:chengyu_app/features/video/session/video_progress_store.dart';
import 'package:chengyu_app/features/video/session/video_stores.dart';
import 'package:chengyu_app/ui/ui.dart';
import 'package:flutter/services.dart';
import 'package:chengyu_app/core/media/cancel.dart';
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
  bool supportsTracks = false,
  bool supportsEqualizer = false,
  FakeSubtitleFiles? files,
}) async {
  final engine = FakeVideoEngine(
    aspect: aspect,
    frameBytes: frameBytes,
    supportsTracks: supportsTracks,
    supportsEqualizer: supportsEqualizer,
  );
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
    resolvePlayback:
        (
          id,
          episode, {
          String? qualityId,
          void Function(double)? onProgress,
          CancelToken? cancel,
        }) async {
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
    files: files,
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
                                  files: files,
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

double _seekVisualBottom(WidgetTester tester) {
  final seek = tester.getRect(find.byKey(const ValueKey('video-series-seek')));
  final p = defaultTheme.tokens.player;
  return seek.center.dy + p.seekThumbSize / 2;
}

Future<void> _moreTab(WidgetTester tester, String label) async {
  // 气泡打开时先按返回关气泡，再点页签；卡片旁的锚定气泡会盖住页签栏。
  if (find.byKey(const ValueKey('video-more-detail')).evaluate().isNotEmpty) {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }
  final finder = find.text(label);
  expect(finder, findsOneWidget, reason: label);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('默认锁竖屏并沉浸式，完整级显示顶栏、操作列、标题、选集与清屏', (tester) async {
    final harness = await _pump(tester, series: fakeMultiEpisodeSeries('三集短剧'));

    expect(harness.system.calls, containsAllInOrder(['portrait', 'immersive']));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('video-series-top')),
        matching: find.text('第 1 集'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('video-series-top')),
        matching: find.text('三集短剧'),
      ),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('video-series-back')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-speed')), findsNothing);
    expect(find.byKey(const ValueKey('video-series-more')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-favorite')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-share')), findsOneWidget);
    expect(find.text('三集短剧'), findsOneWidget);
    expect(find.text('选集 · 共 3 集'), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-clear')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-fullscreen')), findsNothing);

    final stage = tester.getRect(
      find.byKey(const ValueKey('video-series-stage-region')),
    );
    final seek = tester.getRect(
      find.byKey(const ValueKey('video-series-seek')),
    );
    final clear = tester.getRect(
      find.byKey(const ValueKey('video-series-clear')),
    );
    expect(stage.top, 0);
    expect(stage.bottom, closeTo(_seekVisualBottom(tester), 0.01));
    expect(stage.bottom, lessThan(seek.bottom));
    expect(stage.bottom, lessThanOrEqualTo(clear.top));
    expect(clear.height, defaultTheme.tokens.player.compactBarHeight);
  });

  testWidgets('单集不显示选集条，横屏片只显示全屏按钮不自动转横屏', (tester) async {
    final harness = await _pump(
      tester,
      series: fakeSeries('单集', index: 0),
      aspect: 16 / 9,
    );
    expect(find.textContaining('选集'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('video-series-top')),
        matching: find.text('单集'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('video-series-top')),
        matching: find.byType(Text),
      ),
      findsNothing,
    );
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

  testWidgets('竖屏完整 / 精简级视频只铺到进度条下沿，顶栏区域拦截视频手势', (tester) async {
    final harness = await _pump(
      tester,
      series: fakeMultiEpisodeSeries('三集短剧'),
      autoPlay: false,
    );
    final controller = harness.session.controller! as FakeVideoController;

    final stage = tester.getRect(
      find.byKey(const ValueKey('video-series-stage-region')),
    );
    final seek = tester.getRect(
      find.byKey(const ValueKey('video-series-seek')),
    );
    final clear = tester.getRect(
      find.byKey(const ValueKey('video-series-clear')),
    );
    expect(stage.top, 0);
    expect(stage.bottom, closeTo(_seekVisualBottom(tester), 0.01));
    expect(stage.bottom, lessThan(seek.bottom));
    expect(stage.bottom, lessThanOrEqualTo(clear.top));
    expect(clear.height, defaultTheme.tokens.player.compactBarHeight);

    // 顶栏空白处点击不暂停 / 播放，左右拖不 seek，上下滑不切集。
    await tester.tapAt(const Offset(195, 30));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(harness.session.playing, isFalse);
    expect(find.byKey(const ValueKey('video-series-play')), findsOneWidget);

    await tester.dragFrom(const Offset(195, 30), const Offset(80, 0));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(controller.seeks, isEmpty);
    expect(harness.session.playing, isFalse);

    await tester.dragFrom(const Offset(195, 30), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(harness.session.episodeIndex, 0);

    // 画面区域仍能点按暂停 / 继续。
    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(harness.session.playing, isTrue);

    // 第一次清屏后画面裁切边界不变，顶栏仍拦截视频手势。
    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-series-favorite')), findsNothing);
    expect(find.text('三集短剧'), findsNothing);
    expect(find.text('选集 · 共 3 集'), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-clear')), findsOneWidget);
    final stageLean = tester.getRect(
      find.byKey(const ValueKey('video-series-stage-region')),
    );
    final seekLean = tester.getRect(
      find.byKey(const ValueKey('video-series-seek')),
    );
    expect(stageLean.top, 0);
    expect(stageLean.bottom, closeTo(_seekVisualBottom(tester), 0.01));
    expect(stageLean.bottom, lessThan(seekLean.bottom));
    expect(stageLean.bottom, closeTo(stage.bottom, 0.01));
    expect(
      tester.getRect(find.byKey(const ValueKey('video-series-clear'))).height,
      defaultTheme.tokens.player.compactBarHeight,
    );

    await tester.tapAt(const Offset(195, 30));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(harness.session.playing, isTrue);
    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(harness.session.playing, isFalse);
  });

  testWidgets('竖屏全屏级立即隐藏控件，点画面切换显隐，中央键暂停且退出回完整级形成闭环', (tester) async {
    final harness = await _pump(
      tester,
      series: fakeMultiEpisodeSeries('三集短剧'),
      autoPlay: true,
    );
    final controller = harness.session.controller! as FakeVideoController;

    ThemeIcon centerIcon() => tester
        .widget<PixelIcon>(
          find.descendant(
            of: find.byKey(const ValueKey('video-series-clean-toggle')),
            matching: find.byType(PixelIcon),
          ),
        )
        .icon;

    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();

    // 播放中进入全屏级：立即隐藏所有控件，画面铺满整屏，没有暗层 / 提示。
    expect(harness.session.playing, isTrue);
    expect(find.byKey(const ValueKey('video-series-top')), findsNothing);
    expect(find.byKey(const ValueKey('video-series-bottom')), findsNothing);
    expect(find.byKey(const ValueKey('video-series-seek')), findsNothing);
    expect(
      find.byKey(const ValueKey('video-series-clean-toggle')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('video-series-exit-prompt')),
      findsNothing,
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('video-series-pages'))).height,
      closeTo(844, 0.01),
    );

    // 点画面显示顶栏 / 进度条 / 紧凑底栏与中央暂停键。
    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-series-top')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-seek')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('video-series-exit-fullscreen')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('video-series-episodes')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-clear')), findsNothing);
    expect(centerIcon().data, Icons.pause_rounded);

    // 控件显示时顶栏区域拦截视频手势：点顶栏空白不暂停也不隐藏控件。
    await tester.tapAt(const Offset(195, 30));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(harness.session.playing, isTrue);
    expect(find.byKey(const ValueKey('video-series-top')), findsOneWidget);

    // 播放中控件 3 秒自动隐藏；中途收到播放进度类会话通知也不重置计时。
    await tester.pump(const Duration(seconds: 1));
    await controller.setSpeed(1);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-series-top')), findsNothing);
    expect(find.byKey(const ValueKey('video-series-seek')), findsNothing);
    expect(
      find.byKey(const ValueKey('video-series-clean-toggle')),
      findsNothing,
    );

    // 再点出控件，用中央键暂停；暂停后控件不自动隐藏。
    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('video-series-clean-toggle')));
    await tester.pump();
    await tester.pump();
    expect(harness.session.playing, isFalse);
    expect(centerIcon().data, Icons.play_arrow_rounded);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-series-top')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-seek')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('video-series-exit-fullscreen')),
      findsOneWidget,
    );

    // 暂停时点画面可隐藏顶栏 / 底栏，但中央保留播放键。
    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-series-top')), findsNothing);
    expect(find.byKey(const ValueKey('video-series-seek')), findsNothing);
    expect(
      find.byKey(const ValueKey('video-series-clean-toggle')),
      findsOneWidget,
    );
    expect(centerIcon().data, Icons.play_arrow_rounded);

    // 点中央播放键继续播放，控件保持隐藏。
    await tester.tap(find.byKey(const ValueKey('video-series-clean-toggle')));
    await tester.pump();
    await tester.pump();
    expect(harness.session.playing, isTrue);
    expect(find.byKey(const ValueKey('video-series-top')), findsNothing);
    expect(
      find.byKey(const ValueKey('video-series-clean-toggle')),
      findsNothing,
    );

    // 点出控件后点右下角退出全屏：回到完整级，重新开始完整 → 精简 → 全屏循环。
    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey('video-series-exit-fullscreen')),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('video-series-top')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-clear')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-favorite')), findsOneWidget);
    expect(find.text('三集短剧'), findsOneWidget);
    VideoGlyphKind glyphKind() => tester
        .widget<VideoGlyphIcon>(
          find.descendant(
            of: find.byKey(const ValueKey('video-series-clear')),
            matching: find.byType(VideoGlyphIcon),
          ),
        )
        .kind;
    expect(glyphKind(), VideoGlyphKind.clearToLean);

    // 再次清屏仍会先进入精简级，再进入全屏级。
    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-series-favorite')), findsNothing);
    expect(find.text('三集短剧'), findsNothing);
    expect(find.byKey(const ValueKey('video-series-clear')), findsOneWidget);
    expect(glyphKind(), VideoGlyphKind.clearToClean);
    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-series-top')), findsNothing);
    expect(
      find.byKey(const ValueKey('video-series-exit-fullscreen')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('video-series-clean-toggle')),
      findsNothing,
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('video-series-pages'))).height,
      closeTo(844, 0.01),
    );
  });

  testWidgets('竖屏全屏级从暂停状态进入时中央直接显示播放键', (tester) async {
    final harness = await _pump(
      tester,
      series: fakeMultiEpisodeSeries('三集短剧'),
      autoPlay: false,
    );
    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();

    expect(harness.session.playing, isFalse);
    expect(find.byKey(const ValueKey('video-series-top')), findsNothing);
    expect(find.byKey(const ValueKey('video-series-seek')), findsNothing);
    expect(
      find.byKey(const ValueKey('video-series-clean-toggle')),
      findsOneWidget,
    );
    final icon = tester.widget<PixelIcon>(
      find.descendant(
        of: find.byKey(const ValueKey('video-series-clean-toggle')),
        matching: find.byType(PixelIcon),
      ),
    );
    expect(icon.icon.data, Icons.play_arrow_rounded);

    // 点其它画面显示整套控件，中央仍是播放键。
    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-series-top')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-seek')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('video-series-exit-fullscreen')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('video-series-clean-toggle')),
      findsOneWidget,
    );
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
    expect(find.byKey(const ValueKey('video-landscape-more')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-landscape-speed')), findsNothing);
    expect(find.text('倍速'), findsNothing);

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

  testWidgets('竖屏长剧名单行省略且不遮挡右侧操作栏', (tester) async {
    const longTitle = '空间系异能从F级开始一路逆袭成为最强异能者拯救世界的超长标题';
    await _pump(tester, series: fakeMultiEpisodeSeries(longTitle, episodes: 3));
    final title = tester.widget<Text>(find.text(longTitle));
    expect(title.maxLines, 1);
    expect(title.overflow, TextOverflow.ellipsis);
    final titleRect = tester.getRect(find.text(longTitle));
    final favorite = tester.getRect(
      find.byKey(const ValueKey('video-series-favorite')),
    );
    final share = tester.getRect(
      find.byKey(const ValueKey('video-series-share')),
    );
    expect(titleRect.right, lessThanOrEqualTo(favorite.left));
    expect(titleRect.right, lessThanOrEqualTo(share.left));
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

  testWidgets('竖屏工具菜单可选清晰度与清屏三档，选择后立即切换等级', (tester) async {
    await _pump(tester, series: fakeMultiEpisodeSeries('三集短剧'));

    await tester.tap(find.byKey(const ValueKey('video-series-more')));
    await tester.pumpAndSettle();

    // 清晰度卡片：锚定气泡展开，本地单档其余档位降透明度且不可选。
    await tester.tap(find.byKey(const ValueKey('video-more-quality')));
    await tester.pumpAndSettle();
    expect(find.text('原画'), findsWidgets);
    final quality720 = find.byKey(const ValueKey('video-more-quality-720P'));
    expect(quality720, findsOneWidget);
    final tokens = defaultTheme.tokens;
    expect(
      tester
          .widget<Text>(
            find.descendant(of: quality720, matching: find.byType(Text)),
          )
          .style
          ?.color,
      tokens.colors.label,
    );
    expect(
      tester
          .widgetList<Opacity>(
            find.ancestor(of: quality720, matching: find.byType(Opacity)),
          )
          .any(
            (o) => (o.opacity - tokens.metrics.disabledOpacity).abs() < 0.001,
          ),
      isTrue,
    );

    // 清屏卡片：切到画面页展开三档，选中「精简」关闭面板并进入精简级。
    await _moreTab(tester, '画面');
    expect(find.text('清屏播放'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('video-more-clear')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-more-clear-lean')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video-series-favorite')), findsNothing);
    expect(find.text('三集短剧'), findsNothing);
    expect(find.byKey(const ValueKey('video-series-clear')), findsOneWidget);

    // 再选中「全屏」：关闭面板并进入全屏级，控件隐藏。
    await tester.tap(find.byKey(const ValueKey('video-series-more')));
    await tester.pumpAndSettle();
    await _moreTab(tester, '画面');
    await tester.tap(find.byKey(const ValueKey('video-more-clear')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-more-clear-clean')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video-series-top')), findsNothing);
    expect(
      find.byKey(const ValueKey('video-series-clean-toggle')),
      findsNothing,
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('video-series-pages'))).height,
      closeTo(844, 0.01),
    );

    // 点画面唤出控件，再从工具菜单选回「完整」。
    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('video-series-more')));
    await tester.pumpAndSettle();
    await _moreTab(tester, '画面');
    await tester.tap(find.byKey(const ValueKey('video-more-clear')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-more-clear-full')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video-series-favorite')), findsOneWidget);
    expect(find.text('三集短剧'), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-clear')), findsOneWidget);
  });

  testWidgets('竖屏片工具菜单隐藏横屏全屏卡片', (tester) async {
    await _pump(tester, series: fakeMultiEpisodeSeries('竖屏剧'));
    await tester.tap(find.byKey(const ValueKey('video-series-more')));
    await tester.pumpAndSettle();
    await _moreTab(tester, '画面');
    expect(find.byKey(const ValueKey('video-more-landscape')), findsNothing);
  });

  testWidgets('横屏片工具菜单显示横屏全屏卡片并可进入横屏', (tester) async {
    final horizontal = await _pump(
      tester,
      series: fakeSeries('横屏片', index: 0),
      aspect: 16 / 9,
    );
    await tester.tap(find.byKey(const ValueKey('video-series-more')));
    await tester.pumpAndSettle();
    await _moreTab(tester, '画面');
    final card = find.byKey(const ValueKey('video-more-landscape'));
    expect(card, findsOneWidget);
    await tester.ensureVisible(card);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(horizontal.system.calls, contains('landscape'));
    expect(find.text('播放工具'), findsNothing);
  });

  testWidgets('横屏进度条长按不跳转，左右滑动相对调整并提交', (tester) async {
    final harness = await _pump(
      tester,
      series: fakeMultiEpisodeSeries('三集短剧'),
      aspect: 16 / 9,
      frameBytes: kTestVideoFrameBytes,
    );
    final controller = harness.session.controller! as FakeVideoController;
    await tester.tap(find.byKey(const ValueKey('video-series-fullscreen')));
    await tester.pump();
    final bar = tester.getRect(
      find.descendant(
        of: find.byKey(const ValueKey('video-landscape-seek')),
        matching: find.byKey(const ValueKey('video-seek-track')),
      ),
    );
    String previewTime() => tester
        .widget<Text>(find.byKey(const ValueKey('video-seek-preview-time')))
        .textSpan!
        .toPlainText();

    final gesture = await tester.startGesture(
      Offset(bar.left + bar.width * 0.25, bar.center.dy),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-seek-preview')), findsOneWidget);
    expect(previewTime(), '0:00/2:00');
    expect(controller.seeks, isEmpty);

    await gesture.moveTo(Offset(bar.left + bar.width * 0.5, bar.center.dy));
    await tester.pump(const Duration(milliseconds: 100));
    expect(previewTime(), isNot('0:00/2:00'));
    expect(controller.seeks, isEmpty);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(controller.seeks.length, 1);
    expect(controller.seeks.single.inSeconds, inInclusiveRange(24, 36));
    expect(harness.session.playing, isTrue);
  });

  testWidgets('竖屏整剧进度条点击、长按不跳转、左右滑动相对调整并提交', (tester) async {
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

    String previewTime() => tester
        .widget<Text>(find.byKey(const ValueKey('video-seek-preview-time')))
        .textSpan!
        .toPlainText();

    await tester.tapAt(Offset(bar.left + bar.width * 0.25, bar.center.dy));
    await tester.pumpAndSettle();
    expect(controller.seeks.single.inSeconds, closeTo(30, 2));
    expect(harness.session.playing, isTrue);
    final currentLabel = '${formatVideoClock(harness.session.position)}/2:00';

    // 长按在 50% 位置：目标仍是当前位置，不跳到手指落点。
    final noMove = await tester.startGesture(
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
    expect(previewTime(), currentLabel);
    expect(controller.seeks.length, 1);
    expect(harness.session.playing, isFalse);
    await noMove.up();
    await tester.pumpAndSettle();
    expect(controller.seeks.length, 1);
    expect(harness.session.playing, isTrue);

    // 再次长按并向右滑动：相对当前 0:30 前进约 30 秒，松手才提交。
    final slide = await tester.startGesture(
      Offset(bar.left + bar.width * 0.5, bar.center.dy),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(previewTime(), currentLabel);
    await slide.moveTo(Offset(bar.left + bar.width * 0.75, bar.center.dy));
    await tester.pump(const Duration(milliseconds: 100));
    expect(previewTime(), isNot(currentLabel));
    expect(previewTime(), endsWith('/2:00'));
    expect(controller.seeks.length, 1);
    await slide.up();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video-seek-preview')), findsNothing);
    expect(controller.seeks.length, 2);
    expect(controller.seeks.last.inSeconds, inInclusiveRange(56, 66));
    expect(harness.session.playing, isTrue);
  });

  testWidgets('整剧顶栏锁定后隐藏控件并拦截返回键，解锁恢复', (tester) async {
    final harness = await _pump(
      tester,
      series: fakeMultiEpisodeSeries('三集短剧'),
      routed: true,
    );
    await tester.tap(find.byKey(const ValueKey('video-series-lock')));
    await tester.pump();

    expect(find.byKey(const ValueKey('video-lock-unlock')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-top')), findsNothing);
    expect(find.byKey(const ValueKey('video-series-bottom')), findsNothing);
    expect(find.byKey(const ValueKey('video-series-rail')), findsNothing);

    // 锁定期间系统返回不解锁也不退出；点画面不暂停也不唤出控件。
    await _pressSystemBack(tester);
    expect(find.byType(VideoSeriesPlayer), findsOneWidget);
    expect(find.byKey(const ValueKey('video-lock-unlock')), findsOneWidget);
    await tester.tapAt(const Offset(150, 300));
    await tester.pump(const Duration(milliseconds: 350));
    expect(harness.session.playing, isTrue);
    expect(find.byKey(const ValueKey('video-series-top')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('video-lock-unlock')));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const ValueKey('video-lock-unlock')), findsNothing);
    expect(find.byKey(const ValueKey('video-series-top')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-bottom')), findsOneWidget);

    await _pressSystemBack(tester);
    expect(find.byKey(const ValueKey('open-series')), findsOneWidget);
    expect(find.byType(VideoSeriesPlayer), findsNothing);
  });

  testWidgets('定时关闭可选播完本集结束，播完不会自动接下一集', (tester) async {
    final harness = await _pump(
      tester,
      series: fakeMultiEpisodeSeries('三集短剧'),
      autoPlay: true,
    );

    await tester.tap(find.byKey(const ValueKey('video-series-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-more-sleep')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('video-more-sleep-episode')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('video-more-sleep-episode')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 50));

    expect(harness.session.stopAfterEpisode, isTrue);
    expect(harness.prefs.sleepTimerMinutes, 0);
    expect(find.text('播完本集后结束播放'), findsOneWidget);

    final controller = harness.session.controller! as FakeVideoController;
    controller.advance(const Duration(minutes: 2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    await tester.pump();

    expect(harness.session.episodeIndex, 0);
    expect(harness.session.playing, isFalse);
    expect(harness.session.stopAfterEpisode, isFalse);
    expect(find.text('本集已播完，结束播放'), findsOneWidget);
  });

  testWidgets('整剧工具菜单可复位双指缩放', (tester) async {
    await _pump(tester, series: fakeMultiEpisodeSeries('三集短剧'));
    final center = tester.getCenter(find.byType(VideoPlaybackStage));
    Transform zoom() => tester.widget<Transform>(
      find.byKey(const ValueKey('video-zoom-transform')),
    );

    final first = await tester.startGesture(
      center - const Offset(30, 0),
      pointer: 21,
    );
    final second = await tester.startGesture(
      center + const Offset(30, 0),
      pointer: 22,
    );
    await tester.pump();
    await first.moveTo(center - const Offset(90, 0));
    await tester.pump();
    await second.moveTo(center + const Offset(90, 0));
    await tester.pump();
    await first.up();
    await second.up();
    await tester.pump();
    expect(zoom().transform.storage[0], greaterThan(1.5));

    await tester.tap(find.byKey(const ValueKey('video-series-more')));
    await tester.pumpAndSettle();
    await _moreTab(tester, '画面');
    await tester.tap(find.byKey(const ValueKey('video-more-zoom-reset')));
    await tester.pumpAndSettle();
    expect(zoom().transform.storage[0], closeTo(1, 0.001));
    expect(find.text('缩放已复位'), findsOneWidget);
  });

  testWidgets('整剧画中画隐藏控件、小窗期间返回不退出且不暂停，退出后恢复', (tester) async {
    final harness = await _pump(
      tester,
      series: fakeMultiEpisodeSeries('三集短剧'),
      routed: true,
    );
    expect(harness.session.playing, isTrue);

    await tester.tap(find.byKey(const ValueKey('video-series-more')));
    await tester.pumpAndSettle();
    await _moreTab(tester, '工具');
    final pipCard = find.byKey(const ValueKey('video-more-pip'));
    await tester.ensureVisible(pipCard);
    await tester.tap(pipCard);
    await tester.pumpAndSettle();

    expect(find.byType(VideoSeriesPlayer), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-top')), findsNothing);
    expect(find.byKey(const ValueKey('video-series-bottom')), findsNothing);
    expect(find.byKey(const ValueKey('video-series-rail')), findsNothing);
    expect(harness.session.playing, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(harness.session.playing, isTrue);

    await _pressSystemBack(tester);
    expect(find.byType(VideoSeriesPlayer), findsOneWidget);
    expect(find.byKey(const ValueKey('open-series')), findsNothing);

    harness.system.emitPip(false);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video-series-top')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-series-bottom')), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    await _pressSystemBack(tester);
    expect(find.byKey(const ValueKey('open-series')), findsOneWidget);
  });

  testWidgets('横屏更多面板与滤镜下钻弹窗上限均为 85%', (tester) async {
    await _pump(
      tester,
      series: fakeSeries('横屏剧', index: 0),
      aspect: 16 / 9,
      supportsTracks: true,
      supportsEqualizer: true,
    );
    await tester.tap(find.byKey(const ValueKey('video-series-fullscreen')));
    await tester.pump();
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('video-landscape-more')));
    await tester.pumpAndSettle();
    final gridSize = tester.getSize(
      find.byKey(const ValueKey('video-more-sheet')),
    );
    expect(gridSize.height, lessThanOrEqualTo(390 * 0.85 + 0.5));

    await tester.tap(find.text('画面'));
    await tester.pumpAndSettle();
    final filterCard = find.byKey(const ValueKey('video-more-filter'));
    await tester.ensureVisible(filterCard);
    await tester.tap(filterCard);
    await tester.pumpAndSettle();
    expect(find.text('画面滤镜'), findsOneWidget);
    final detailSize = tester.getSize(
      find.byKey(const ValueKey('video-more-sheet')),
    );
    expect(detailSize.height, lessThanOrEqualTo(390 * 0.85 + 0.5));
  });

  testWidgets('openVideoSeriesPlayer 进入完成后才切沉浸式，退场完成后才释放视频纹理', (tester) async {
    final engine = FakeVideoEngine();
    final system = FakePlayerSystem();
    final progress = MemoryVideoProgressStore();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    late BuildContext hostContext;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: false,
        child: AppThemeScope(
          theme: defaultTheme,
          child: AppUiScope(
            slots: AppUiSlots.empty,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: Scaffold(
                body: Builder(
                  builder: (context) {
                    hostContext = context;
                    return const Center(child: Text('列表页'));
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final routeFuture = openVideoSeriesPlayer(
      hostContext,
      series: [fakeSeries('测试剧', index: 0)],
      engine: engine,
      progressStore: progress,
      system: system,
    );
    // 等 session.playQueue 完成并推入路由，进入动画停在半途。
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.byType(VideoSeriesPlayer), findsOneWidget);
    expect(engine.controllers, hasLength(1));
    final controller = engine.controllers.single;
    expect(controller.playing, isTrue);
    expect(controller.closed, isFalse);
    // 进入过渡尚在播放时，不提前切沉浸式 / 锁竖屏，避免状态栏突然消失导致跳帧。
    expect(system.calls.contains('immersive'), isFalse);
    expect(system.calls.contains('portrait'), isFalse);

    await tester.pumpAndSettle();
    expect(system.calls, containsAllInOrder(['portrait', 'immersive']));

    // 触发返回：退场进行中立刻暂停声音，但保留视频纹理直到退场动画结束。
    await tester.tap(find.byKey(const ValueKey('video-series-back')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(controller.playing, isFalse);
    expect(controller.closed, isFalse);

    await tester.pumpAndSettle();
    await routeFuture;
    expect(controller.closed, isTrue);
    expect(find.byType(VideoSeriesPlayer), findsNothing);
    expect(system.calls.last, isNot('immersive'));
  });

  testWidgets('进入动画未完成即退出时不补发沉浸式调用', (tester) async {
    final engine = FakeVideoEngine();
    final system = FakePlayerSystem();
    final progress = MemoryVideoProgressStore();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    late BuildContext hostContext;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: false,
        child: AppThemeScope(
          theme: defaultTheme,
          child: AppUiScope(
            slots: AppUiSlots.empty,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: Scaffold(
                body: Builder(
                  builder: (context) {
                    hostContext = context;
                    return const Center(child: Text('列表页'));
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final routeFuture = openVideoSeriesPlayer(
      hostContext,
      series: [fakeSeries('测试剧', index: 0)],
      engine: engine,
      progressStore: progress,
      system: system,
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(system.calls.contains('immersive'), isFalse);

    Navigator.of(hostContext).pop();
    await tester.pumpAndSettle();
    await routeFuture;
    expect(system.calls.contains('immersive'), isFalse);
    expect(engine.controllers.single.closed, isTrue);
  });
}
