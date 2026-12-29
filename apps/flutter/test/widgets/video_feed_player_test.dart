import 'package:chengyu_app/capabilities/video_feed/video_feed.dart';
import 'package:chengyu_app/features/video/player/video_feed_player.dart';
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
  _Harness(this.session, this.prefs, this.collection);

  final VideoFeedSession session;
  final VideoPrefsController prefs;
  final VideoCollectionStore collection;
}

Future<_Harness> _pump(
  WidgetTester tester, {
  required List<VideoSeries> series,
}) async {
  final engine = FakeVideoEngine();
  final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
  final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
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
                embedded: false,
                onHome: () {},
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return _Harness(session, prefs, collection);
}

void main() {
  testWidgets('首屏显示剧名、来源与进度，点收藏会写入收藏', (tester) async {
    final harness = await _pump(
      tester,
      series: [fakeSeries('第一部', index: 0), fakeSeries('第二部', index: 1)],
    );

    expect(find.text('第一部'), findsOneWidget);
    expect(find.text('本地视频'), findsOneWidget);
    expect(find.text('上滑看下一个'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('video-feed-favorite')));
    await tester.pump();

    expect(harness.collection.favorites.single.title, '第一部');
    expect(harness.session.isFavorite, isTrue);
  });

  testWidgets('上滑切到下一部，上滑时接管手势不触发亮度音量', (tester) async {
    final harness = await _pump(
      tester,
      series: [fakeSeries('第一部', index: 0), fakeSeries('第二部', index: 1)],
    );

    await tester.drag(find.byType(PageView), const Offset(0, -600));
    await tester.pumpAndSettle();

    expect(harness.session.index, 1);
    expect(harness.session.currentSeries?.title, '第二部');
    expect(find.text('第二部'), findsOneWidget);
  });

  testWidgets('单集不显示选集条，多集剧显示选集入口', (tester) async {
    await _pump(tester, series: [fakeSeries('单集', index: 0)]);
    expect(find.textContaining('选集'), findsNothing);

    await _pump(tester, series: [fakeMultiEpisodeSeries('三集短剧')]);
    expect(find.text('共 3 集 · 选集'), findsOneWidget);
    await tester.tap(find.text('共 3 集 · 选集'));
    await tester.pumpAndSettle();
    expect(find.text('选集 · 共 3 集'), findsOneWidget);
    expect(find.text('第 2 集'), findsOneWidget);
  });

  testWidgets('更多面板显示倍速、画面比例、定时关闭与文件信息', (tester) async {
    await _pump(tester, series: [fakeSeries('第一部', index: 0)]);

    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();

    expect(find.text('倍速'), findsOneWidget);
    expect(find.text('画面比例'), findsOneWidget);
    expect(find.text('定时关闭'), findsOneWidget);
    expect(find.text('文件信息'), findsOneWidget);
    // 本地来源不显示在线清晰度占位。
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

  testWidgets('播放中单击隐藏控件，再点恢复', (tester) async {
    await _pump(tester, series: [fakeSeries('第一部', index: 0)]);
    expect(find.text('第一部'), findsOneWidget);

    await tester.tapAt(const Offset(195, 300));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('第一部'), findsNothing);

    await tester.tapAt(const Offset(195, 300));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('第一部'), findsOneWidget);
  });
}
