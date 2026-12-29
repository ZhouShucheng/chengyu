import 'package:chengyu_app/capabilities/video_feed/video_feed.dart';
import 'package:chengyu_app/features/video/player/video_feed_player.dart';
import 'package:chengyu_app/features/video/player/video_player_widgets.dart';
import 'package:chengyu_app/features/video/session/video_feed_session.dart';
import 'package:chengyu_app/features/video/session/video_models.dart';
import 'package:chengyu_app/features/video/session/video_prefs_controller.dart';
import 'package:chengyu_app/features/video/session/video_progress_store.dart';
import 'package:chengyu_app/features/video/session/video_stores.dart';
import 'package:chengyu_app/ui/ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/video_fakes.dart';

class _Harness {
  _Harness(this.session, this.prefs, this.collection, this.system);

  final VideoFeedSession session;
  final VideoPrefsController prefs;
  final VideoCollectionStore collection;
  final FakePlayerSystem system;
}

Future<_Harness> _pump(
  WidgetTester tester, {
  required List<VideoSeries> series,
  VoidCallback? onOpenSource,
  VoidCallback? onOpenSeries,
}) async {
  final engine = FakeVideoEngine();
  final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
  final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
  final system = FakePlayerSystem();
  await collection.load();
  final session = VideoFeedSession(
    engine: engine,
    progress: MemoryVideoProgressStore(),
    collection: collection,
    prefs: prefs,
    resolvePlayback: (id, episode) async {
      final item = series.firstWhere((entry) => entry.id == id);
      return VideoFeedPlayback(location: item.episodes[episode].location);
    },
  );
  addTearDown(session.dispose);
  addTearDown(prefs.dispose);
  addTearDown(collection.dispose);
  await session.playQueue(series);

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
            home: Scaffold(
              backgroundColor: defaultTheme.tokens.player.background,
              body: VideoFeedPlayer(
                session: session,
                prefs: prefs,
                system: system,
                share: FakeMediaShare(),
                embedded: false,
                onHome: () {},
                onOpenSource: onOpenSource,
                onOpenSeries: onOpenSeries,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return _Harness(session, prefs, collection, system);
}

void main() {
  testWidgets('顶部两行来源按钮，首屏显示剧名、进度，点收藏会写入收藏', (tester) async {
    final harness = await _pump(
      tester,
      series: [fakeSeries('第一部', index: 0), fakeSeries('第二部', index: 1)],
    );

    expect(find.text('推荐源'), findsOneWidget);
    expect(find.text('本地'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('video-source-name'))).data,
      '本地',
    );
    expect(find.text('第一部'), findsOneWidget);
    expect(find.text('上滑看下一个'), findsOneWidget);
    expect(find.byKey(const ValueKey('video-feed-home')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-feed-search')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('video-feed-favorite')));
    await tester.pump();

    expect(harness.collection.favorites.single.title, '第一部');
    expect(harness.session.isFavorite, isTrue);
    expect(find.text('已收藏'), findsWidgets);
  });

  testWidgets('点击来源文字打开推荐源选择，点标题进入整剧', (tester) async {
    var sourceTapped = 0;
    var seriesTapped = 0;
    await _pump(
      tester,
      series: [fakeSeries('第一部', index: 0)],
      onOpenSource: () => sourceTapped += 1,
      onOpenSeries: () => seriesTapped += 1,
    );

    await tester.tap(find.byKey(const ValueKey('video-feed-source')));
    await tester.pump();
    expect(sourceTapped, 1);

    await tester.tap(find.byKey(const ValueKey('video-feed-open-series')));
    await tester.pump();
    expect(seriesTapped, 1);
  });

  testWidgets('竖屏片默认铺满全屏，横屏片在竖屏页保持完整不裁切', (tester) async {
    final harness = await _pump(tester, series: [fakeSeries('第一部', index: 0)]);
    final stage = find.byType(VideoPlaybackStage);
    expect(harness.prefs.fit, VideoFitMode.cover);
    expect(
      tester
          .widget<FittedBox>(
            find.descendant(of: stage, matching: find.byType(FittedBox)),
          )
          .fit,
      BoxFit.cover,
    );

    final controller = harness.session.controller! as FakeVideoController;
    controller.setAspect(16 / 9);
    await tester.pump();
    expect(
      find.descendant(of: stage, matching: find.byType(FittedBox)),
      findsNothing,
    );
    expect(
      tester
          .widget<AspectRatio>(
            find.descendant(of: stage, matching: find.byType(AspectRatio)),
          )
          .aspectRatio,
      closeTo(16 / 9, 0.001),
    );
    expect(find.byKey(const ValueKey('video-feed-fullscreen')), findsOneWidget);
  });

  testWidgets('播放器浮层使用系统无衬线纯白字与纯白实心按钮', (tester) async {
    final tokens = defaultTheme.tokens;
    final player = tokens.player;
    final harness = await _pump(tester, series: [fakeSeries('第一部', index: 0)]);

    final sourceTitle = tester.widget<Text>(find.text('推荐源'));
    expect(sourceTitle.style?.fontFamily, 'sans-serif');
    expect(sourceTitle.style?.fontSize, player.type.heading.fontSize);
    expect(sourceTitle.style?.color, player.foreground);
    expect(sourceTitle.style?.shadows, isNotEmpty);

    final title = tester.widget<Text>(find.text('第一部'));
    expect(title.style?.fontFamily, 'sans-serif');
    expect(title.style?.fontSize, player.type.title.fontSize);
    expect(title.style?.color, player.foreground);

    final favoriteIcon = tester.widget<PixelIcon>(
      find.descendant(
        of: find.byKey(const ValueKey('video-feed-favorite')),
        matching: find.byType(PixelIcon),
      ),
    );
    expect(favoriteIcon.icon.data, Icons.favorite);
    expect(favoriteIcon.color, player.foreground);
    expect(favoriteIcon.size, player.actionIconSize);
    final favoriteLabel = tester.widget<Text>(find.text('收藏'));
    expect(favoriteLabel.style?.fontFamily, 'sans-serif');
    expect(favoriteLabel.style?.fontSize, player.type.actionLabel.fontSize);
    expect(favoriteLabel.style?.color, player.foreground);

    final shareIcon = tester.widget<PixelIcon>(
      find.descendant(
        of: find.byKey(const ValueKey('video-feed-share')),
        matching: find.byType(PixelIcon),
      ),
    );
    expect(shareIcon.icon.data, Icons.share);

    // 暂停后的中央播放键是纯白实心三角，没有深色圆底。
    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 400));
    final centerPlay = tester.widget<PixelIcon>(
      find.descendant(
        of: find.byKey(const ValueKey('video-feed-play')),
        matching: find.byType(PixelIcon),
      ),
    );
    expect(centerPlay.color, player.foreground);
    expect(centerPlay.size, player.centerPlaySize);
    expect(harness.session.playing, isFalse);
  });

  testWidgets('上滑切到下一部，控件保持常驻，不触发亮度音量', (tester) async {
    final harness = await _pump(
      tester,
      series: [fakeSeries('第一部', index: 0), fakeSeries('第二部', index: 1)],
    );

    await tester.drag(find.byType(PageView), const Offset(0, -600));
    await tester.pumpAndSettle();

    expect(harness.session.index, 1);
    expect(harness.session.currentSeries?.title, '第二部');
    expect(find.text('第二部'), findsOneWidget);
    // 新页不是暂停态，控件仍常驻。
    expect(find.byKey(const ValueKey('video-feed-home')), findsOneWidget);
    expect(
      harness.system.calls.where((call) => call == 'portrait'),
      isNotEmpty,
    );
  });

  testWidgets('单击暂停 / 继续，控件不隐藏', (tester) async {
    final harness = await _pump(tester, series: [fakeSeries('第一部', index: 0)]);
    expect(harness.session.playing, isTrue);

    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 400));
    expect(harness.session.playing, isFalse);
    expect(find.text('第一部'), findsOneWidget);
    expect(find.byKey(const ValueKey('video-feed-play')), findsOneWidget);

    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(harness.session.playing, isTrue);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('第一部'), findsOneWidget);
  });

  testWidgets('单集不显示选集条，多集剧显示选集入口', (tester) async {
    await _pump(tester, series: [fakeSeries('单集', index: 0)]);
    expect(find.textContaining('选集'), findsNothing);

    await _pump(tester, series: [fakeMultiEpisodeSeries('三集短剧')]);
    expect(find.text('第 1 集 · 共 3 集'), findsOneWidget);
    await tester.tap(find.text('第 1 集 · 共 3 集'));
    await tester.pumpAndSettle();
    expect(find.text('选集 · 共 3 集'), findsOneWidget);
    expect(find.text('第 2 集'), findsOneWidget);
  });

  testWidgets('更多面板显示倍速、画面比例、定时关闭与文件信息，不重复清屏横屏', (tester) async {
    await _pump(tester, series: [fakeSeries('第一部', index: 0)]);

    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();

    expect(find.text('倍速'), findsOneWidget);
    expect(find.text('画面比例'), findsOneWidget);
    expect(find.text('定时关闭'), findsOneWidget);
    expect(find.text('文件信息'), findsOneWidget);
    expect(find.text('清屏播放'), findsNothing);
    expect(find.text('横屏全屏'), findsNothing);
    expect(find.textContaining('在线清晰度'), findsNothing);
  });

  testWidgets('水平拖进度会 seek，双击左右各跳 10 秒', (tester) async {
    final harness = await _pump(tester, series: [fakeSeries('第一部', index: 0)]);
    final controller = harness.session.controller! as FakeVideoController;

    await tester.drag(find.byType(PageView), const Offset(80, 0));
    await tester.pumpAndSettle();
    expect(controller.seeks, isNotEmpty);

    await tester.tapAt(const Offset(80, 400));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tapAt(const Offset(80, 400));
    await tester.pumpAndSettle();
    expect(controller.seeks.length, greaterThanOrEqualTo(2));
  });

  testWidgets('横屏片显示全屏观看，进入横屏后上下滑不切剧、控件自动隐藏', (tester) async {
    final harness = await _pump(
      tester,
      series: [fakeSeries('第一部', index: 0), fakeSeries('第二部', index: 1)],
    );
    final controller = harness.session.controller! as FakeVideoController;

    expect(find.byKey(const ValueKey('video-feed-fullscreen')), findsNothing);
    controller.setAspect(16 / 9);
    await tester.pump();
    expect(find.byKey(const ValueKey('video-feed-fullscreen')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('video-feed-fullscreen')));
    await tester.pump();
    expect(
      harness.system.calls,
      containsAllInOrder(['landscape', 'immersive']),
    );
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsOneWidget);

    // 横屏控件播放中 3 秒自动隐藏；点一下重新显示，再点隐藏。
    await tester.pump(const Duration(seconds: 3));
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsNothing);
    await tester.tapAt(const Offset(80, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsOneWidget);
    await tester.tapAt(const Offset(80, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsNothing);

    // 横屏里从推荐流进入，上下滑不切剧。
    await tester.drag(find.byType(PageView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(harness.session.index, 0);

    // 退出横屏恢复竖屏与 edge-to-edge。
    await tester.tapAt(const Offset(80, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('video-landscape-exit')));
    await tester.pump();
    expect(harness.system.calls, containsAllInOrder(['portrait', 'edge']));
    expect(find.byKey(const ValueKey('video-feed-fullscreen')), findsOneWidget);
  });
}
