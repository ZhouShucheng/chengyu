import 'dart:async';
import 'dart:typed_data';

import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/playback.dart';
import 'package:chengyu_app/capabilities/video_feed/video_feed.dart';
import 'package:chengyu_app/features/video/player/video_feed_player.dart';
import 'package:chengyu_app/features/video/player/video_player_widgets.dart';
import 'package:chengyu_app/features/video/session/video_feed_controller.dart';
import 'package:chengyu_app/features/video/session/video_feed_session.dart';
import 'package:chengyu_app/features/video/session/video_models.dart';
import 'package:chengyu_app/features/video/session/video_prefs_controller.dart';
import 'package:chengyu_app/features/video/session/video_progress_store.dart';
import 'package:chengyu_app/features/video/session/video_stores.dart';
import 'package:chengyu_app/ui/ui.dart';
import 'package:chengyu_app/core/media/cancel.dart';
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
  Uint8List? frameBytes,
  double bottomInset = 0,
  double? aspect,
  bool supportsTracks = false,
  bool supportsEqualizer = false,
  bool? engineTracks,
  bool? engineEqualizer,
  Future<VideoFeedPlayback>? pendingPlayback,
  FakeSubtitleFiles? files,
}) async {
  final engine = FakeVideoEngine(
    aspect: aspect,
    frameBytes: frameBytes,
    supportsTracks: supportsTracks,
    supportsEqualizer: supportsEqualizer,
    engineTracks: engineTracks,
    engineEqualizer: engineEqualizer,
  );
  final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
  final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
  final system = FakePlayerSystem();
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
          final pending = pendingPlayback;
          if (pending != null) return pending;
          final item = series.firstWhere((entry) => entry.id == id);
          return VideoFeedPlayback(location: item.episodes[episode].location);
        },
  );
  addTearDown(session.dispose);
  addTearDown(prefs.dispose);
  addTearDown(collection.dispose);
  if (pendingPlayback != null) {
    // 挂起解析模拟在线视频加载中：控制器尚未创建。
    unawaited(session.playQueue(series));
  } else {
    await session.playQueue(series);
  }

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
                bottomInset: bottomInset,
                files: files,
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
  testWidgets('竖屏画面止于底部栏上沿，进度条满宽无时间并贴着底部栏', (tester) async {
    final tokens = defaultTheme.tokens;
    final p = tokens.player;
    final harness = await _pump(
      tester,
      series: [fakeSeries('第一部', index: 0), fakeSeries('第二部', index: 1)],
      bottomInset: 86,
    );

    final viewport = tester.getRect(
      find.byKey(const ValueKey('video-feed-viewport')),
    );
    expect(viewport.top, 0);
    expect(viewport.bottom, closeTo(844 - 86, 0.01));
    expect(
      tester.getRect(find.byKey(const ValueKey('video-feed-pages'))).bottom,
      closeTo(viewport.bottom, 0.01),
    );
    final clip = tester.widget<ClipRRect>(
      find.byKey(const ValueKey('video-feed-viewport')),
    );
    expect(
      clip.borderRadius,
      BorderRadius.vertical(bottom: Radius.circular(p.feedCornerRadius)),
    );

    final seek = tester.getRect(find.byKey(const ValueKey('video-feed-seek')));
    expect(seek.left, closeTo(tokens.metrics.sm, 0.01));
    expect(seek.right, closeTo(390 - tokens.metrics.sm, 0.01));
    expect(seek.bottom, closeTo(viewport.bottom, 0.01));
    final track = tester.getRect(
      find.byKey(const ValueKey('video-seek-track')),
    );
    expect(track.width, closeTo(390 - tokens.metrics.sm * 2, 0.01));
    final visualBottom = track.center.dy + p.seekThumbSize / 2;
    expect(
      viewport.bottom - visualBottom,
      closeTo((p.seekTouchHeight - p.seekThumbSize) / 2, 0.01),
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('video-feed-seek')),
        matching: find.byType(Text),
      ),
      findsNothing,
    );

    // 上滑提示与标题都在进度条上方，底部预留的 App 栏区域不响应播放手势。
    final hint = tester.getRect(find.text('上滑看下一个'));
    final title = tester.getRect(find.text('第一部'));
    expect(hint.bottom, lessThanOrEqualTo(title.top));
    expect(title.bottom, lessThan(seek.top));
    await tester.tapAt(const Offset(100, 844 - 30));
    await tester.pump(const Duration(milliseconds: 400));
    expect(harness.session.playing, isTrue);
  });

  testWidgets('视频进度条已播放段与长按目标区间使用主题强调色', (tester) async {
    await _pump(tester, series: [fakeSeries('第一部', index: 0)]);
    final painter = tester
        .widget<CustomPaint>(find.byKey(const ValueKey('video-seek-track')))
        .painter!;
    final dynamic seek = painter;
    final tokens = defaultTheme.tokens;
    expect(seek.played, tokens.colors.accent);
    expect(seek.range, tokens.colors.accent);
    expect(seek.thumb, tokens.player.thumb);
    expect(seek.buffered, tokens.player.buffered);
  });

  testWidgets('进度条显示已缓冲区段，缓冲时显示缓冲指示而非整集百分比', (tester) async {
    final harness = await _pump(tester, series: [fakeSeries('第一部', index: 0)]);
    final controller = harness.session.controller! as FakeVideoController;
    controller.setBufferedRanges(const [
      PlaybackBufferedRange(start: Duration.zero, end: Duration(seconds: 30)),
    ]);
    await tester.pump();
    final dynamic painter = tester
        .widget<CustomPaint>(find.byKey(const ValueKey('video-seek-track')))
        .painter;
    final ranges = painter.bufferedRanges as List<dynamic>;
    expect(ranges, hasLength(1));
    expect(ranges.single.start, 0.0);
    expect(ranges.single.end, 0.25);

    controller.setBuffering(true);
    await tester.pump();
    expect(
      find.byKey(const ValueKey('video-buffering-indicator')),
      findsOneWidget,
    );
    expect(find.text('缓冲中…'), findsOneWidget);
    expect(find.textContaining('正在准备播放'), findsNothing);
    controller.setBuffering(false);
    await tester.pump();
    expect(
      find.byKey(const ValueKey('video-buffering-indicator')),
      findsNothing,
    );
  });

  testWidgets('推荐流长剧名单行省略且不遮挡右侧操作栏，横屏不显示倍速按钮', (tester) async {
    const longTitle = '空间系异能从F级开始一路逆袭成为最强异能者拯救世界的超长标题';
    final harness = await _pump(
      tester,
      series: [fakeSeries(longTitle, index: 0)],
    );
    final title = tester.widget<Text>(find.text(longTitle));
    expect(title.maxLines, 1);
    expect(title.overflow, TextOverflow.ellipsis);
    final titleRect = tester.getRect(find.text(longTitle));
    final favorite = tester.getRect(
      find.byKey(const ValueKey('video-feed-favorite')),
    );
    expect(titleRect.right, lessThanOrEqualTo(favorite.left));

    final controller = harness.session.controller! as FakeVideoController;
    controller.setAspect(16 / 9);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('video-feed-fullscreen')));
    await tester.pump();
    expect(find.byKey(const ValueKey('video-landscape-more')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-landscape-speed')), findsNothing);
    expect(find.text('倍速'), findsNothing);
  });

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

  testWidgets('工具菜单按播放 / 画面 / 字幕 / 工具分页，选卡弹气泡并记住上次页签', (tester) async {
    final harness = await _pump(
      tester,
      series: [fakeSeries('第一部', index: 0)],
      supportsTracks: true,
      supportsEqualizer: true,
    );
    final controller = harness.session.controller! as FakeVideoController;
    final tokens = defaultTheme.tokens;

    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();

    // 默认占屏幕下半屏，标题旁显示当前可用总数，四个分类页签都在。
    final collapsedHeight = tester
        .getSize(find.byKey(const ValueKey('video-more-sheet')))
        .height;
    expect(collapsedHeight, lessThanOrEqualTo(844 * 0.5 + 0.5));
    expect(collapsedHeight, greaterThan(200));
    expect(find.text('播放工具'), findsOneWidget);
    expect(find.text('29 项'), findsOneWidget);
    for (final label in ['播放', '画面', '字幕', '工具']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }

    // 播放页：首行 3 张卡片同高、等宽；画面 / 工具卡片不渲染。
    final speedCard = tester.getRect(
      find.byKey(const ValueKey('video-more-speed')),
    );
    final qualityCard = tester.getRect(
      find.byKey(const ValueKey('video-more-quality')),
    );
    final audioCard = tester.getRect(
      find.byKey(const ValueKey('video-more-audio-track')),
    );
    expect(speedCard.top, closeTo(qualityCard.top, 0.01));
    expect(qualityCard.top, closeTo(audioCard.top, 0.01));
    expect(speedCard.width, closeTo(qualityCard.width, 0.01));
    expect(qualityCard.width, closeTo(audioCard.width, 0.01));
    expect(speedCard.right, lessThan(qualityCard.left));
    expect(find.byKey(const ValueKey('video-more-fit')), findsNothing);
    expect(find.byKey(const ValueKey('video-more-lock')), findsNothing);
    expect(find.text('清屏播放'), findsNothing);
    expect(find.text('横屏全屏'), findsNothing);

    // 倍速卡片：在卡片附近弹出锚定气泡，选中项用主题文字色。
    await tester.tap(find.byKey(const ValueKey('video-more-speed')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video-more-detail')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-more-speed-0.5x')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-more-speed-3x')), findsOneWidget);
    final popoverRect = tester.getRect(
      find.byKey(const ValueKey('video-more-detail')),
    );
    final speedCardNow = tester.getRect(
      find.byKey(const ValueKey('video-more-speed')),
    );
    expect(popoverRect.bottom, lessThanOrEqualTo(speedCardNow.top));
    expect(popoverRect.left, greaterThanOrEqualTo(0));
    expect(popoverRect.right, lessThanOrEqualTo(390));
    Text optionText(String key) => tester.widget<Text>(
      find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(Text),
      ),
    );
    expect(optionText('video-more-speed-1x').style?.color, tokens.colors.text);

    // 选择 1.5 倍速立即生效。
    await tester.tap(find.byKey(const ValueKey('video-more-speed-1.5x')));
    await tester.pump();
    expect(controller.speed, 1.5);
    expect(
      optionText('video-more-speed-1.5x').style?.color,
      tokens.colors.text,
    );

    // 气泡打开时可直接点同一页另一张卡切换；清晰度本地单档只有 1080P 可选。
    await tester.tap(find.byKey(const ValueKey('video-more-quality')));
    await tester.pumpAndSettle();
    expect(
      optionText('video-more-quality-1080P').style?.color,
      tokens.colors.text,
    );
    expect(
      optionText('video-more-quality-720P').style?.color,
      tokens.colors.label,
    );
    final disabled720 = find.byKey(const ValueKey('video-more-quality-720P'));
    expect(
      tester
          .widgetList<Opacity>(
            find.ancestor(of: disabled720, matching: find.byType(Opacity)),
          )
          .any(
            (o) => (o.opacity - tokens.metrics.disabledOpacity).abs() < 0.001,
          ),
      isTrue,
    );
    await tester.tap(disabled720);
    await tester.pump();
    expect(
      optionText('video-more-quality-1080P').style?.color,
      tokens.colors.text,
    );

    // 切到画面页：出现比例 / 滤镜 / 均衡器等，页面高度保持固定不跳动。
    await _moreTab(tester, '画面');
    expect(
      tester.getSize(find.byKey(const ValueKey('video-more-sheet'))).height,
      closeTo(collapsedHeight, 0.5),
    );
    expect(find.byKey(const ValueKey('video-more-fit')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-more-filter')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-more-equalizer')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-more-speed')), findsNothing);
    expect(find.byKey(const ValueKey('video-more-landscape')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('video-more-fit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-more-fit-contain')));
    await tester.pump();
    expect(harness.prefs.fit, VideoFitMode.contain);

    // 切到字幕页（仅 1 行卡片）：弹窗高度仍与最高分类页一致，不往下跳。
    await _moreTab(tester, '字幕');
    expect(
      tester.getSize(find.byKey(const ValueKey('video-more-sheet'))).height,
      closeTo(collapsedHeight, 0.5),
    );
    expect(find.byKey(const ValueKey('video-more-subtitles')), findsOneWidget);

    // 切到工具页后关闭弹窗，重新打开仍停在工具页，高度依旧一致。
    await _moreTab(tester, '工具');
    expect(
      tester.getSize(find.byKey(const ValueKey('video-more-sheet'))).height,
      closeTo(collapsedHeight, 0.5),
    );
    expect(find.byKey(const ValueKey('video-more-lock')), findsOneWidget);
    expect(find.text('屏幕锁定'), findsOneWidget);
    expect(harness.prefs.moreToolsTab, VideoMoreTab.tools);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('播放工具'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video-more-lock')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-more-speed')), findsNothing);
    expect(find.text('播放工具'), findsOneWidget);
  });

  testWidgets('在线视频加载中打开更多面板：项数、页签与加载完成后一致', (tester) async {
    final gate = Completer<VideoFeedPlayback>();
    final series = fakeSeries('加载中片', index: 0);
    final harness = await _pump(
      tester,
      series: [series],
      supportsTracks: true,
      supportsEqualizer: true,
      engineTracks: true,
      engineEqualizer: true,
      pendingPlayback: gate.future,
    );
    expect(harness.session.status, VideoFeedStatus.loading);
    expect(harness.session.controller, isNull);
    expect(harness.session.supportsTracks, isTrue);

    // 加载中播放器有持续缓冲动画，不能用 pumpAndSettle，改为固定推进。
    Future<void> settle() async {
      for (var i = 0; i < 12; i += 1) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await settle();
    // 加载期就应显示完整的 29 项与四个页签，而不是先 22 项再跳回来。
    expect(find.text('29 项'), findsOneWidget);
    for (final label in ['播放', '画面', '字幕', '工具']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }

    // 字幕页在加载中也可用：轨道为空时给出挂载提示。
    await tester.tap(find.text('字幕'));
    await settle();
    expect(find.byKey(const ValueKey('video-more-subtitles')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('video-more-subtitles')));
    await settle();
    expect(find.text('当前视频没有内置字幕，可挂载本地字幕文件。'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await settle();
    await tester.binding.handlePopRoute();
    await settle();
    expect(find.text('播放工具'), findsNothing);

    // 加载完成后重开：项数与页签保持不变。
    gate.complete(VideoFeedPlayback(location: series.episodes.first.location));
    await tester.pumpAndSettle();
    expect(harness.session.controller, isNotNull);
    expect(harness.session.status, VideoFeedStatus.ready);

    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    expect(find.text('29 项'), findsOneWidget);
    expect(find.byKey(const ValueKey('video-more-subtitles')), findsOneWidget);
  });

  testWidgets('横屏片工具菜单显示横屏全屏卡片并可进入横屏，竖屏片隐藏', (tester) async {
    final harness = await _pump(
      tester,
      series: [fakeSeries('横屏片', index: 0)],
      aspect: 16 / 9,
    );
    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    await _moreTab(tester, '画面');
    final card = find.byKey(const ValueKey('video-more-landscape'));
    expect(card, findsOneWidget);
    await tester.ensureVisible(card);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(harness.system.calls, contains('landscape'));
    expect(find.text('播放工具'), findsNothing);
  });

  testWidgets('工具气泡点外部或返回键先关闭气泡，再关闭弹窗；重面板返回网格', (tester) async {
    await _pump(
      tester,
      series: [fakeSeries('工具片', index: 0)],
      supportsTracks: true,
      supportsEqualizer: true,
    );
    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();

    // 气泡打开时点弹窗标题区（气泡外）只关闭气泡。
    await tester.tap(find.byKey(const ValueKey('video-more-speed')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video-more-detail')), findsOneWidget);
    await tester.tapAt(const Offset(4, 820));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video-more-detail')), findsNothing);
    expect(find.text('播放工具'), findsOneWidget);

    // 返回键先关气泡，再关弹窗。
    await _moreTab(tester, '画面');
    await tester.tap(find.byKey(const ValueKey('video-more-fit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video-more-detail')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video-more-detail')), findsNothing);
    expect(find.text('播放工具'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('播放工具'), findsNothing);

    // 重面板下钻：返回键先回网格，再关闭弹窗。
    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    final filter = find.byKey(const ValueKey('video-more-filter'));
    await tester.ensureVisible(filter);
    await tester.tap(filter);
    await tester.pumpAndSettle();
    expect(find.text('画面滤镜'), findsOneWidget);
    expect(find.text('播放工具'), findsNothing);
    expect(find.text('画面'), findsNothing);
    final detailSize = tester.getSize(
      find.byKey(const ValueKey('video-more-sheet')),
    );
    expect(detailSize.height, lessThanOrEqualTo(844 * 0.5 + 0.5));
    final savePresetRect = tester.getRect(
      find.byKey(const ValueKey('video-more-filter-save-preset')),
    );
    final resetFilterRect = tester.getRect(
      find.byKey(const ValueKey('video-more-filter-reset')),
    );
    expect(savePresetRect.top, closeTo(resetFilterRect.top, 0.01));
    expect(savePresetRect.right, lessThan(resetFilterRect.left));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('播放工具'), findsOneWidget);
    expect(find.text('画面'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('播放工具'), findsNothing);
  });

  testWidgets('HUD 快捷槽直达工具面板：轻量显示工具内容，重面板直接下钻', (tester) async {
    final harness = await _pump(
      tester,
      series: [fakeSeries('快捷片', index: 0)],
      supportsTracks: true,
      supportsEqualizer: true,
    );
    harness.prefs.setHud(
      harness.prefs.hud
          .moveTo(VideoHudControl.quality, VideoHudSlot.topRight)
          .moveTo(VideoHudControl.filter, VideoHudSlot.bottomRight),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('video-feed-top-hud-quality')));
    await tester.pumpAndSettle();
    expect(find.text('播放工具'), findsNothing);
    expect(find.byKey(const ValueKey('video-more-detail')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('video-more-quality-1080P')),
      findsOneWidget,
    );
    expect(find.text('播放'), findsNothing);

    // 返回网格后可继续选其它工具。
    await tester.tap(find.byKey(const ValueKey('video-more-detail-back')));
    await tester.pumpAndSettle();
    expect(find.text('播放工具'), findsOneWidget);
    expect(find.text('播放'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('播放工具'), findsNothing);

    await tester.tap(
      find.byKey(const ValueKey('video-feed-bottom-hud-filter')),
    );
    await tester.pumpAndSettle();
    expect(find.text('画面滤镜'), findsOneWidget);
    expect(find.text('播放工具'), findsNothing);
    expect(
      find.byKey(const ValueKey('video-more-filter-brightness')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('video-more-detail-back')),
      findsOneWidget,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('播放工具'), findsNothing);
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

  testWidgets('暂停显示播放三角，播放结束显示环形重播，重播再暂停不再卡在重播图标', (tester) async {
    final harness = await _pump(tester, series: [fakeSeries('第一部', index: 0)]);
    final controller = harness.session.controller! as FakeVideoController;

    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 400));
    var icon = tester.widget<PixelIcon>(
      find.descendant(
        of: find.byKey(const ValueKey('video-feed-play')),
        matching: find.byType(PixelIcon),
      ),
    );
    expect(icon.icon.data, Icons.play_arrow_rounded);
    expect(harness.session.completed, isFalse);

    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 400));
    expect(harness.session.playing, isTrue);
    controller.advance(const Duration(minutes: 2));
    await tester.pump();
    expect(harness.session.completed, isTrue);

    icon = tester.widget<PixelIcon>(
      find.descendant(
        of: find.byKey(const ValueKey('video-feed-play')),
        matching: find.byType(PixelIcon),
      ),
    );
    expect(icon.icon.data, Icons.replay);

    // 点中央重播：从 0 开始播放并清掉 completed。
    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 400));
    expect(harness.session.playing, isTrue);
    expect(harness.session.completed, isFalse);
    expect(controller.position, Duration.zero);

    // 再点暂停：应显示播放三角，而不是后退 10 秒 / 重播。
    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 400));
    expect(harness.session.playing, isFalse);
    icon = tester.widget<PixelIcon>(
      find.descendant(
        of: find.byKey(const ValueKey('video-feed-play')),
        matching: find.byType(PixelIcon),
      ),
    );
    expect(icon.icon.data, Icons.play_arrow_rounded);
  });

  testWidgets('全屏观看使用同款自定义图标，横屏退出改为返回箭头', (tester) async {
    final harness = await _pump(tester, series: [fakeSeries('第一部', index: 0)]);
    final controller = harness.session.controller! as FakeVideoController;
    controller.setAspect(16 / 9);
    await tester.pump();

    final glyph = tester.widget<VideoGlyphIcon>(
      find.descendant(
        of: find.byKey(const ValueKey('video-feed-fullscreen')),
        matching: find.byType(VideoGlyphIcon),
      ),
    );
    expect(glyph.kind, VideoGlyphKind.fullscreenPortrait);

    await tester.tap(find.byKey(const ValueKey('video-feed-fullscreen')));
    await tester.pump();
    final exit = tester.widget<VideoChromeButton>(
      find.byKey(const ValueKey('video-landscape-exit')),
    );
    expect(exit.label, '返回');
    final exitIcon = tester.widget<PixelIcon>(
      find.descendant(
        of: find.byKey(const ValueKey('video-landscape-exit')),
        matching: find.byType(PixelIcon),
      ),
    );
    expect(exitIcon.icon.data, Icons.arrow_back);

    // 横屏进度条点击同样跳到对应时间并播放。
    await tester.tap(find.byKey(const ValueKey('video-landscape-play')));
    await tester.pump();
    expect(harness.session.playing, isFalse);
    final bar = tester.getRect(
      find.descendant(
        of: find.byKey(const ValueKey('video-landscape-seek')),
        matching: find.byKey(const ValueKey('video-seek-track')),
      ),
    );
    await tester.tapAt(Offset(bar.left + bar.width * 0.5, bar.center.dy));
    await tester.pumpAndSettle();
    expect(controller.seeks, isNotEmpty);
    expect(controller.seeks.last.inSeconds, closeTo(60, 2));
    expect(harness.session.playing, isTrue);
  });

  testWidgets('进度条点击跳到对应时间并开始播放', (tester) async {
    final harness = await _pump(tester, series: [fakeSeries('第一部', index: 0)]);
    final controller = harness.session.controller! as FakeVideoController;
    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 400));
    expect(harness.session.playing, isFalse);

    final bar = tester.getRect(find.byKey(const ValueKey('video-seek-track')));
    await tester.tapAt(Offset(bar.left + bar.width * 0.25, bar.center.dy));
    await tester.pumpAndSettle();

    expect(controller.seeks.length, 1);
    expect(controller.seeks.single.inSeconds, closeTo(30, 2));
    expect(harness.session.playing, isTrue);
    expect(find.byKey(const ValueKey('video-seek-preview')), findsNothing);
  });

  testWidgets('进度条直接拖动跟手且松手才提交，不放大不显示预览', (tester) async {
    final harness = await _pump(
      tester,
      series: [fakeSeries('第一部', index: 0)],
      frameBytes: kTestVideoFrameBytes,
    );
    final controller = harness.session.controller! as FakeVideoController;
    final bar = tester.getRect(find.byKey(const ValueKey('video-seek-track')));

    final gesture = await tester.startGesture(
      Offset(bar.left + bar.width * 0.2, bar.center.dy),
    );
    await tester.pump();
    await gesture.moveTo(Offset(bar.left + bar.width * 0.6, bar.center.dy));
    await tester.pump(const Duration(milliseconds: 60));

    expect(controller.seeks, isEmpty);
    expect(harness.session.playing, isFalse);
    expect(find.byKey(const ValueKey('video-seek-preview')), findsNothing);
    expect(controller.speed, 1);

    await gesture.up();
    await tester.pumpAndSettle();

    expect(controller.seeks.length, 1);
    expect(controller.seeks.single.inSeconds, closeTo(72, 2));
    expect(harness.session.playing, isTrue);
  });

  testWidgets('长按进度条不跳到手指位置，未滑动松手不提交并恢复播放', (tester) async {
    final harness = await _pump(
      tester,
      series: [fakeSeries('第一部', index: 0)],
      frameBytes: kTestVideoFrameBytes,
    );
    final controller = harness.session.controller! as FakeVideoController;
    final bar = tester.getRect(find.byKey(const ValueKey('video-seek-track')));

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
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('video-seek-preview-time')))
          .textSpan!
          .toPlainText(),
      '0:00/2:00',
    );
    expect(controller.seeks, isEmpty);
    expect(harness.session.playing, isFalse);
    expect(controller.frameRequests, contains(Duration.zero));
    expect(
      controller.frameRequests,
      isNot(contains(const Duration(seconds: 60))),
    );

    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video-seek-preview')), findsNothing);
    expect(controller.seeks, isEmpty);
    expect(harness.session.playing, isTrue);
  });

  testWidgets('长按后左右滑动相对当前进度调整目标，松手才提交', (tester) async {
    final harness = await _pump(
      tester,
      series: [fakeSeries('第一部', index: 0)],
      frameBytes: kTestVideoFrameBytes,
    );
    final controller = harness.session.controller! as FakeVideoController;
    await harness.session.seek(const Duration(seconds: 60));
    await tester.pump();
    final bar = tester.getRect(find.byKey(const ValueKey('video-seek-track')));

    String previewTime() => tester
        .widget<Text>(find.byKey(const ValueKey('video-seek-preview-time')))
        .textSpan!
        .toPlainText();

    final gesture = await tester.startGesture(
      Offset(bar.left + bar.width * 0.5, bar.center.dy),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(previewTime(), '1:00/2:00');
    expect(controller.seeks.length, 1);

    // 向右滑四分之一条宽：目标从当前 1:00 前进约 30 秒，不跳到手指绝对位置。
    await gesture.moveTo(Offset(bar.left + bar.width * 0.75, bar.center.dy));
    await tester.pump(const Duration(milliseconds: 100));
    expect(previewTime(), isNot('1:00/2:00'));
    expect(previewTime(), endsWith('/2:00'));
    expect(controller.seeks.length, 1);

    // 再向左滑到四分之一条宽：以长按起点为基准后退约 30 秒。
    await gesture.moveTo(Offset(bar.left + bar.width * 0.25, bar.center.dy));
    await tester.pump(const Duration(milliseconds: 100));
    expect(previewTime(), endsWith('/2:00'));
    expect(controller.seeks.length, 1);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video-seek-preview')), findsNothing);
    expect(controller.seeks.length, 2);
    expect(controller.seeks.last.inSeconds, inInclusiveRange(26, 34));
    expect(harness.session.playing, isTrue);
  });

  testWidgets('长按后滑动再松手，若原本暂停则停在目标时间点', (tester) async {
    final harness = await _pump(
      tester,
      series: [fakeSeries('第一部', index: 0)],
      frameBytes: kTestVideoFrameBytes,
    );
    final controller = harness.session.controller! as FakeVideoController;
    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 400));
    expect(harness.session.playing, isFalse);

    final bar = tester.getRect(find.byKey(const ValueKey('video-seek-track')));
    final gesture = await tester.startGesture(
      Offset(bar.left + bar.width * 0.5, bar.center.dy),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('video-seek-preview-time')))
          .textSpan!
          .toPlainText(),
      '0:00/2:00',
    );
    await gesture.moveTo(Offset(bar.left + bar.width * 0.75, bar.center.dy));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(controller.seeks.length, 1);
    expect(controller.seeks.single.inSeconds, inInclusiveRange(26, 34));
    expect(harness.session.playing, isFalse);
  });

  testWidgets('推荐列表为空或加载失败时保留顶栏并支持重试', (tester) async {
    final engine = FakeVideoEngine();
    final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    await collection.load();
    var fail = true;
    final feedSession = VideoFeedSession(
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
          }) async =>
              VideoFeedPlayback(location: DownloadLocation.file('/tmp/ok.mp4')),
    );
    final feedController = VideoFeedController(
      collection: collection,
      session: feedSession,
      prefs: prefs,
      sourceFactory: (_) => _ToggleFailSource(() => fail),
    );
    addTearDown(() {
      feedController.dispose();
      feedSession.dispose();
      collection.dispose();
      prefs.dispose();
    });

    await feedController.ensureStarted();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              body: VideoFeedPlayer(
                session: feedSession,
                prefs: prefs,
                feedController: feedController,
                system: FakePlayerSystem(),
                onHome: () {},
                onSearch: () {},
                onOpenSource: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('video-feed-top')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-feed-source')), findsOneWidget);
    expect(find.text('网络异常'), findsOneWidget);

    fail = false;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('网络异常'), findsNothing);
    expect(feedSession.currentSeries?.title, '重试成功剧');
  });

  testWidgets('工具菜单可锁定控件，锁定期间屏蔽画面手势与换页，解锁后恢复', (tester) async {
    final harness = await _pump(
      tester,
      series: [fakeSeries('第一部', index: 0), fakeSeries('第二部', index: 1)],
    );
    final controller = harness.session.controller! as FakeVideoController;

    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    await _moreTab(tester, '工具');
    await tester.tap(find.byKey(const ValueKey('video-more-lock')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('video-lock-unlock')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-feed-home')), findsNothing);
    expect(find.byKey(const ValueKey('video-feed-favorite')), findsNothing);
    expect(find.byKey(const ValueKey('video-feed-seek')), findsNothing);

    // 锁定期间单击不暂停、双击不 seek、横拖不 seek、上滑不换剧。
    await tester.tapAt(const Offset(120, 320));
    await tester.pump(const Duration(milliseconds: 350));
    expect(harness.session.playing, isTrue);
    await tester.tapAt(const Offset(80, 320));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tapAt(const Offset(80, 320));
    await tester.pump(const Duration(milliseconds: 350));
    expect(controller.seeks, isEmpty);
    await tester.dragFrom(const Offset(150, 320), const Offset(80, 0));
    await tester.pump(const Duration(milliseconds: 350));
    expect(controller.seeks, isEmpty);
    await tester.dragFrom(const Offset(195, 422), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(harness.session.index, 0);

    // 解锁后恢复控件与手势。
    await tester.tap(find.byKey(const ValueKey('video-lock-unlock')));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byKey(const ValueKey('video-lock-unlock')), findsNothing);
    expect(find.byKey(const ValueKey('video-feed-home')), findsOneWidget);
    expect(find.byKey(const ValueKey('video-feed-seek')), findsOneWidget);
  });

  testWidgets('工具菜单可切换播放器静音与镜像画面，并写回偏好', (tester) async {
    final harness = await _pump(tester, series: [fakeSeries('第一部', index: 0)]);
    final controller = harness.session.controller! as FakeVideoController;

    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video-mirror')), findsNothing);
    await _moreTab(tester, '工具');
    await tester.tap(find.byKey(const ValueKey('video-more-mute')));
    await tester.pumpAndSettle();
    expect(harness.prefs.muted, isTrue);
    expect(controller.volume, 0);
    expect(find.text('已开启'), findsOneWidget);

    await _moreTab(tester, '画面');
    await tester.tap(find.byKey(const ValueKey('video-more-mirror')));
    await tester.pumpAndSettle();
    expect(harness.prefs.mirror, isTrue);
    // 切到画面页后静音卡不再渲染，只看到镜像的「已开启」。
    expect(find.text('已开启'), findsOneWidget);
    final mirror = tester.widget<Transform>(
      find.byKey(const ValueKey('video-mirror')),
    );
    expect(mirror.transform.storage[0], -1);

    await _moreTab(tester, '工具');
    await tester.tap(find.byKey(const ValueKey('video-more-mute')));
    await tester.pumpAndSettle();
    expect(harness.prefs.muted, isFalse);
    expect(controller.volume, 1);

    // 关闭面板后镜像仍在画面层生效。
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video-mirror')), findsOneWidget);
  });

  testWidgets('氛围模式开启后显示模糊背景与取色渐变，关闭后移除', (tester) async {
    final harness = await _pump(
      tester,
      series: [fakeSeries('第一部', index: 0)],
      frameBytes: kTestVideoFrameBytes,
    );
    expect(find.byKey(const ValueKey('video-ambient-backdrop')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    await _moreTab(tester, '画面');
    await tester.tap(find.byKey(const ValueKey('video-more-ambient')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(harness.prefs.ambientMode, isTrue);
    expect(
      find.byKey(const ValueKey('video-ambient-backdrop')),
      findsOneWidget,
    );
    expect(find.byType(ImageFiltered), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('video-more-ambient')));
    await tester.pumpAndSettle();
    expect(harness.prefs.ambientMode, isFalse);
    expect(find.byKey(const ValueKey('video-ambient-backdrop')), findsNothing);
    // 结束后让取色超时计时器自然走完，避免测试残留计时器。
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('双指缩放 / 单指拖动 / 双击复位画面', (tester) async {
    await _pump(tester, series: [fakeSeries('第一部', index: 0)]);
    final center = tester.getCenter(find.byType(VideoPlaybackStage));
    Transform zoom() => tester.widget<Transform>(
      find.byKey(const ValueKey('video-zoom-transform')),
    );
    expect(zoom().transform.storage[0], closeTo(1, 0.001));

    final first = await tester.startGesture(
      center - const Offset(30, 0),
      pointer: 11,
    );
    final second = await tester.startGesture(
      center + const Offset(30, 0),
      pointer: 12,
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
    expect(
      tester.widget<PageView>(find.byType(PageView)).physics,
      isA<NeverScrollableScrollPhysics>(),
    );

    // 缩放后单指拖动平移画面。
    final before = zoom().transform.storage[12];
    await tester.dragFrom(center, const Offset(60, 0));
    await tester.pump();
    expect(zoom().transform.storage[12], greaterThan(before));

    // 双击复位缩放。
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 350));
    expect(zoom().transform.storage[0], closeTo(1, 0.001));
    expect(zoom().transform.storage[12], closeTo(0, 0.001));
    expect(find.text('缩放已复位'), findsOneWidget);
  });

  testWidgets('播放标记：添加当前进度、进度条标记点、列表跳转 / 重命名 / 删除', (tester) async {
    final harness = await _pump(tester, series: [fakeSeries('第一部', index: 0)]);
    final controller = harness.session.controller! as FakeVideoController;
    controller.advance(const Duration(seconds: 30));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    await _moreTab(tester, '工具');
    // 标记数量随当前集更新。
    expect(find.text('播放标记'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('video-more-add-bookmark')));
    await tester.pumpAndSettle();
    expect(harness.session.currentBookmarks, hasLength(1));
    expect(
      harness.session.currentBookmarks.single.position,
      const Duration(seconds: 30),
    );
    expect(find.text('已添加标记 0:30'), findsOneWidget);

    List<double> markerRatios() {
      final dynamic painter = tester
          .widget<CustomPaint>(find.byKey(const ValueKey('video-seek-track')))
          .painter;
      return (painter.bookmarks as List).cast<double>();
    }

    expect(markerRatios(), hasLength(1));
    expect(markerRatios().single, closeTo(0.25, 0.001));

    controller.advance(const Duration(seconds: 30));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    await _moreTab(tester, '工具');
    expect(find.text('1 个'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('video-more-bookmarks')));
    await tester.pumpAndSettle();
    expect(find.text('播放标记'), findsOneWidget);

    // 当前时间再添加一个标记。
    await tester.tap(find.byKey(const ValueKey('video-bookmark-add')));
    await tester.pumpAndSettle();
    expect(harness.session.currentBookmarks, hasLength(2));
    expect(find.byKey(const ValueKey('video-bookmark-row-1')), findsOneWidget);

    // 重命名第一个标记。
    await tester.tap(find.byKey(const ValueKey('video-bookmark-rename-0')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '名场面');
    await tester.tap(find.widgetWithText(PixelButton, '保存'));
    await tester.pumpAndSettle();
    expect(harness.session.currentBookmarks.first.label, '名场面');
    expect(find.text('名场面'), findsOneWidget);

    // 点击第一个标记跳转并关闭面板。
    await tester.tap(find.byKey(const ValueKey('video-bookmark-jump-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video-bookmark-add')), findsNothing);
    expect(controller.seeks.last, const Duration(seconds: 30));

    // 删除第二个标记。
    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    await _moreTab(tester, '工具');
    await tester.tap(find.byKey(const ValueKey('video-more-bookmarks')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-bookmark-delete-1')));
    await tester.pumpAndSettle();
    expect(harness.session.currentBookmarks, hasLength(1));
    expect(markerRatios(), hasLength(1));
  });

  testWidgets('文件信息扩展显示清晰度 / 编码 / 码率 / 流格式 / 播放速度 / 画面设置', (tester) async {
    final location = DownloadLocation.file('/videos/detail.mp4');
    final series = VideoSeries(
      id: 'local:file:/videos/detail.mp4',
      title: '详情片',
      sourceLabel: '本地视频',
      folder: 'Download/chengyu',
      duration: const Duration(minutes: 2),
      width: 1080,
      height: 1920,
      sizeBytes: 12 * 1024 * 1024,
      qualities: const [
        VideoQualityOption(
          label: '1080P',
          shortSide: 1080,
          codec: 'avc1.64001f',
          bitrate: 2500000,
          sizeBytes: 12 * 1024 * 1024,
          selected: true,
        ),
      ],
      episodes: [
        VideoEpisodeInfo(
          index: 0,
          title: '详情片',
          location: location,
          duration: const Duration(minutes: 2),
        ),
      ],
    );
    await _pump(tester, series: [series]);

    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    await _moreTab(tester, '工具');
    await tester.ensureVisible(find.byKey(const ValueKey('video-more-info')));
    await tester.tap(find.byKey(const ValueKey('video-more-info')));
    await tester.pumpAndSettle();

    expect(find.text('文件信息'), findsOneWidget);
    expect(find.text('名称'), findsOneWidget);
    expect(find.text('当前清晰度'), findsOneWidget);
    expect(find.textContaining('AVC1.64001F'), findsOneWidget);
    expect(find.textContaining('2.50 Mbps'), findsOneWidget);
    expect(find.text('文件大小'), findsOneWidget);
    expect(find.text('12.00 MB'), findsOneWidget);
    expect(find.text('流格式'), findsOneWidget);
    expect(find.text('本地文件'), findsOneWidget);
    expect(find.text('播放速度'), findsOneWidget);
    expect(find.text('1x'), findsOneWidget);
    expect(find.text('画面设置'), findsOneWidget);
    expect(find.text('铺满'), findsOneWidget);
    expect(find.text('1080×1920'), findsOneWidget);
  });

  testWidgets('工具菜单：音轨 / 字幕 / 滤镜 / 均衡器 / 解码器与挂载字幕', (tester) async {
    final files = FakeSubtitleFiles(
      picked: [
        const PickedFile(name: '外挂.vtt', bytes: [1, 2, 3]),
      ],
    );
    final harness = await _pump(
      tester,
      series: [fakeSeries('第一部', index: 0)],
      supportsTracks: true,
      supportsEqualizer: true,
      files: files,
    );
    final controller = harness.session.controller! as FakeVideoController;
    controller.setTracks(
      audioTracks: const [
        MediaAudioTrack(id: 'audio:0:0', label: '中文', selected: true),
        MediaAudioTrack(id: 'audio:0:1', label: 'English', channels: 6),
      ],
      subtitleTracks: const [
        MediaSubtitleTrack(id: 'text:0:0', label: '简体中文'),
        MediaSubtitleTrack(id: 'text:0:1', label: 'English', language: 'en'),
      ],
    );
    controller.setDecoderName('c2.android.avc.decoder');
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    for (final key in ['video-more-audio-track', 'video-more-decoder']) {
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
    }
    await _moreTab(tester, '字幕');
    expect(find.byKey(const ValueKey('video-more-subtitles')), findsOneWidget);
    await _moreTab(tester, '画面');
    for (final key in ['video-more-filter', 'video-more-equalizer']) {
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
    }
    await _moreTab(tester, '工具');
    expect(find.byKey(const ValueKey('video-more-pip')), findsOneWidget);
    await _moreTab(tester, '播放');

    await tester.ensureVisible(
      find.byKey(const ValueKey('video-more-audio-track')),
    );
    await tester.tap(find.byKey(const ValueKey('video-more-audio-track')));
    await tester.pumpAndSettle();
    final englishAudio = find.byKey(
      const ValueKey('video-more-audio-audio:0:1'),
    );
    await tester.tap(englishAudio);
    await tester.pump();
    expect(controller.selectedAudio, ['audio:0:1']);
    final autoAudio = find.byKey(const ValueKey('video-more-audio-auto'));
    await tester.tap(autoAudio);
    await tester.pump();
    expect(controller.selectedAudio, ['audio:0:1', null]);

    await _moreTab(tester, '字幕');
    final subtitleCard = find.byKey(const ValueKey('video-more-subtitles'));
    await tester.tap(subtitleCard);
    await tester.pumpAndSettle();
    final englishSubtitle = find.byKey(
      const ValueKey('video-more-subtitle-text:0:1'),
    );
    await tester.tap(englishSubtitle);
    await tester.pump();
    expect(controller.selectedSubtitles, ['text:0:1']);

    final mountButton = find.byKey(const ValueKey('video-more-subtitle-mount'));
    await tester.ensureVisible(mountButton);
    await tester.tap(mountButton);
    await tester.pumpAndSettle();
    expect(files.pickCalls, 1);
    expect(files.written, hasLength(1));
    expect(controller.externalSubtitles, hasLength(1));
    expect(controller.externalSubtitles.single['label'], '外挂');
    expect(controller.externalSubtitles.single['path'], endsWith('.vtt'));
    expect(controller.externalSubtitles.single['mimeType'], 'text/vtt');
    expect(harness.session.subtitleTracks.last.external, isTrue);
    expect(harness.session.subtitleTracks.last.selected, isTrue);
    expect(find.text('外挂（外挂）'), findsOneWidget);

    // 字幕样式与校准：从气泡入口下钻到同一弹窗内。
    await tester.ensureVisible(
      find.byKey(const ValueKey('video-more-subtitle-open-style')),
    );
    await tester.tap(
      find.byKey(const ValueKey('video-more-subtitle-open-style')),
    );
    await tester.pumpAndSettle();
    final largeSize = find.byKey(
      const ValueKey('video-more-subtitle-size-large'),
    );
    await tester.ensureVisible(largeSize);
    await tester.tap(largeSize);
    await tester.pump();
    expect(harness.prefs.subtitleSize, VideoSubtitleSize.large);
    final boxStyle = find.byKey(
      const ValueKey('video-more-subtitle-style-box'),
    );
    await tester.ensureVisible(boxStyle);
    await tester.tap(boxStyle);
    await tester.pump();
    expect(harness.prefs.subtitleStyle, VideoSubtitleStyle.box);
    await tester.tap(find.byKey(const ValueKey('video-more-detail-back')));
    await tester.pumpAndSettle();

    await _moreTab(tester, '画面');
    final filterCard = find.byKey(const ValueKey('video-more-filter'));
    await tester.ensureVisible(filterCard);
    await tester.tap(filterCard);
    await tester.pumpAndSettle();
    final vivid = find.byKey(const ValueKey('video-more-filter-vivid'));
    await tester.ensureVisible(vivid);
    await tester.tap(vivid);
    await tester.pump();
    expect(harness.prefs.videoFilter.saturation, closeTo(0.35, 0.001));
    expect(controller.videoFilters.last, harness.prefs.videoFilter);
    final brightnessSlider = find.byKey(
      const ValueKey('video-more-filter-brightness'),
    );
    await tester.ensureVisible(brightnessSlider);
    final sliderRect = tester.getRect(brightnessSlider);
    await tester.tapAt(
      Offset(sliderRect.left + sliderRect.width * 0.75, sliderRect.center.dy),
    );
    await tester.pump();
    expect(harness.prefs.videoFilter.brightness, closeTo(0.5, 0.02));
    expect(controller.videoFilters.last, harness.prefs.videoFilter);
    await tester.tap(find.byKey(const ValueKey('video-more-detail-back')));
    await tester.pumpAndSettle();

    final equalizerCard = find.byKey(const ValueKey('video-more-equalizer'));
    await tester.ensureVisible(equalizerCard);
    await tester.tap(equalizerCard);
    await tester.pumpAndSettle();
    final rock = find.byKey(const ValueKey('video-more-eq-preset-rock'));
    await tester.ensureVisible(rock);
    await tester.tap(rock);
    await tester.pump();
    expect(harness.prefs.equalizer.enabled, isTrue);
    expect(harness.prefs.equalizer.bands[0], closeTo(0.35, 0.001));
    expect(controller.equalizers.last, harness.prefs.equalizer);
    final bandSlider = find.byKey(const ValueKey('video-more-eq-band-0'));
    await tester.ensureVisible(bandSlider);
    final bandRect = tester.getRect(bandSlider);
    await tester.tapAt(
      Offset(bandRect.left + bandRect.width * 0.25, bandRect.center.dy),
    );
    await tester.pump();
    expect(harness.prefs.equalizer.bands[0], closeTo(-0.5, 0.02));
    expect(controller.equalizers.last, harness.prefs.equalizer);
    await tester.tap(find.byKey(const ValueKey('video-more-detail-back')));
    await tester.pumpAndSettle();

    await _moreTab(tester, '播放');
    final decoderCard = find.byKey(const ValueKey('video-more-decoder'));
    await tester.ensureVisible(decoderCard);
    await tester.tap(decoderCard);
    await tester.pumpAndSettle();
    expect(find.text('当前解码器：c2.android.avc.decoder'), findsOneWidget);
    final software = find.byKey(const ValueKey('video-more-decoder-software'));
    await tester.tap(software);
    await tester.pump();
    expect(harness.prefs.decoderPreference, VideoDecoderPreference.software);
    expect(controller.decoderPreferences, [VideoDecoderPreference.software]);
    final hardware = find.byKey(const ValueKey('video-more-decoder-hardware'));
    await tester.tap(hardware);
    await tester.pump();
    expect(harness.prefs.decoderPreference, VideoDecoderPreference.hardware);
    expect(controller.decoderPreferences.last, VideoDecoderPreference.hardware);
    expect(find.text('当前解码器：c2.qti.avc.decoder'), findsOneWidget);
  });

  testWidgets('字幕浮层显示当前字幕并跟随字号 / 样式偏好，关闭字幕即隐藏', (tester) async {
    final harness = await _pump(
      tester,
      series: [fakeSeries('字幕片', index: 0)],
      supportsTracks: true,
    );
    final controller = harness.session.controller! as FakeVideoController;
    controller.setCues(['你好，世界']);
    await tester.pump();

    expect(
      find.byKey(const ValueKey('video-subtitle-overlay')),
      findsOneWidget,
    );
    Text subtitleText() =>
        tester.widget<Text>(find.byKey(const ValueKey('video-subtitle-text')));
    expect(subtitleText().data, '你好，世界');
    expect(subtitleText().style?.fontSize, 18);
    expect(
      tester.widget(find.byKey(const ValueKey('video-subtitle-overlay'))),
      isA<KeyedSubtree>(),
    );

    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    await _moreTab(tester, '字幕');
    await tester.ensureVisible(
      find.byKey(const ValueKey('video-more-subtitles')),
    );
    await tester.tap(find.byKey(const ValueKey('video-more-subtitles')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('video-more-subtitle-open-style')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('video-more-subtitle-size-large')),
    );
    await tester.tap(
      find.byKey(const ValueKey('video-more-subtitle-size-large')),
    );
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const ValueKey('video-more-subtitle-style-box')),
    );
    await tester.tap(
      find.byKey(const ValueKey('video-more-subtitle-style-box')),
    );
    await tester.pump();
    expect(subtitleText().style?.fontSize, 22);
    expect(
      tester.widget(find.byKey(const ValueKey('video-subtitle-overlay'))),
      isA<Container>(),
    );
    await tester.tap(find.byKey(const ValueKey('video-more-detail-back')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('video-more-subtitles')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-more-subtitle-off')));
    await tester.pump();
    expect(controller.selectedSubtitles.last, isNull);
    expect(find.byKey(const ValueKey('video-subtitle-overlay')), findsNothing);
    await tester.pumpAndSettle();

    controller.setCues(['新字幕']);
    await tester.pump();
    expect(subtitleText().data, '新字幕');
  });

  testWidgets('画中画：进入后隐藏播放控件，系统小窗期间不暂停，退出恢复控件', (tester) async {
    final harness = await _pump(tester, series: [fakeSeries('第一部', index: 0)]);
    expect(harness.session.playing, isTrue);

    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    await _moreTab(tester, '工具');
    final pipCard = find.byKey(const ValueKey('video-more-pip'));
    await tester.ensureVisible(pipCard);
    await tester.tap(pipCard);
    await tester.pumpAndSettle();

    expect(harness.system.pipAspectRatios.single, closeTo(9 / 16, 0.001));
    expect(find.byKey(const ValueKey('video-feed-more')), findsNothing);
    expect(find.byType(VideoPlaybackStage), findsOneWidget);
    expect(harness.session.playing, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(harness.session.playing, isTrue);

    harness.system.emitPip(false);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video-feed-more')), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    harness.system.emitPip(true);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video-feed-more')), findsNothing);
    harness.system.emitPip(false);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('video-feed-more')), findsOneWidget);
  });

  testWidgets('手势设置：双击左中右动作与秒数可配置，长按横滑无级调速松手恢复', (tester) async {
    final harness = await _pump(tester, series: [fakeSeries('手势片', index: 0)]);
    final controller = harness.session.controller! as FakeVideoController;
    harness.prefs.setGesture(
      const VideoGestureSettings(
        leftAction: VideoDoubleTapAction.togglePlay,
        centerAction: VideoDoubleTapAction.none,
        rightAction: VideoDoubleTapAction.seekForward,
        seekSeconds: 5,
        longPressVariableSpeed: true,
        longPressMinSpeed: 0.2,
        longPressMaxSpeed: 4,
      ),
    );
    await tester.pump();

    // 右侧双击快进 5 秒。
    await tester.tapAt(const Offset(330, 300));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(const Offset(330, 300));
    await tester.pump(const Duration(milliseconds: 350));
    expect(controller.seeks.last, const Duration(seconds: 5));

    // 左侧双击改为播放 / 暂停。
    final playingBefore = harness.session.playing;
    await tester.tapAt(const Offset(50, 300));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(const Offset(50, 300));
    await tester.pump(const Duration(milliseconds: 350));
    expect(harness.session.playing, isNot(playingBefore));
    expect(
      controller.seeks.where((s) => s == const Duration(seconds: 0)),
      isEmpty,
    );

    // 中间双击配置为无动作。
    final seeksBeforeCenter = controller.seeks.length;
    await tester.tapAt(const Offset(195, 300));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(const Offset(195, 300));
    await tester.pump(const Duration(milliseconds: 350));
    expect(controller.seeks.length, seeksBeforeCenter);

    // 长按进入临时 2x，向右拖动无级加速；偏好倍速保持不变，松手恢复。
    final gesture = await tester.startGesture(const Offset(195, 300));
    await tester.pump(const Duration(milliseconds: 600));
    expect(controller.speed, 2.0);
    expect(harness.prefs.speed, 1.0);
    expect(find.textContaining('2x 倍速'), findsOneWidget);
    await gesture.moveBy(const Offset(90, 0));
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.speed, greaterThan(2.0));
    expect(controller.speed, lessThanOrEqualTo(4.0));
    expect(harness.prefs.speed, 1.0);
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.speed, 1.0);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('播放模式、A-B 循环、截图、后台播放、章节与 HUD 快捷槽', (tester) async {
    final files = FakeSubtitleFiles();
    final harness = await _pump(
      tester,
      series: [fakeSeries('工具片', index: 0)],
      files: files,
      frameBytes: kTestVideoFrameBytes,
    );
    final controller = harness.session.controller! as FakeVideoController;

    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    for (final label in ['播放模式', 'A-B 循环', '后台播放']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.byKey(const ValueKey('video-more-chapters')), findsNothing);

    final modeCard = find.byKey(const ValueKey('video-more-playback-mode'));
    await tester.ensureVisible(modeCard);
    await tester.tap(modeCard);
    await tester.pump();
    final single = find.byKey(
      const ValueKey('video-more-playback-mode-singleLoop'),
    );
    await tester.ensureVisible(single);
    await tester.tap(single);
    await tester.pump();
    expect(harness.prefs.playbackMode, VideoPlaybackMode.singleLoop);

    final abCard = find.byKey(const ValueKey('video-more-ab-loop'));
    await tester.ensureVisible(abCard);
    await tester.tap(abCard);
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const ValueKey('video-more-ab-set-a')),
    );
    await tester.tap(find.byKey(const ValueKey('video-more-ab-set-a')));
    await tester.pump();
    expect(harness.session.abStart, Duration.zero);
    controller.advance(const Duration(seconds: 20));
    await tester.pump();
    await tester.ensureVisible(
      find.byKey(const ValueKey('video-more-ab-set-b')),
    );
    await tester.tap(find.byKey(const ValueKey('video-more-ab-set-b')));
    await tester.pump();
    expect(harness.session.abEnd, const Duration(seconds: 20));
    expect(harness.session.abLoopActive, isTrue);
    // 让 A-B 循环在设置面板内也保持响应并清理。
    harness.session.clearAbLoop();
    await tester.pump();

    final bgCard = find.byKey(const ValueKey('video-more-background-playback'));
    await tester.ensureVisible(bgCard);
    await tester.tap(bgCard);
    await tester.pumpAndSettle();
    expect(harness.prefs.backgroundPlayback, isTrue);
    await tester.tap(bgCard);
    await tester.pumpAndSettle();
    expect(harness.prefs.backgroundPlayback, isFalse);

    await _moreTab(tester, '工具');
    final shotCard = find.byKey(const ValueKey('video-more-screenshot'));
    await tester.ensureVisible(shotCard);
    await tester.tap(shotCard);
    await tester.pumpAndSettle();
    expect(files.written.values, hasLength(1));
    expect(files.savedToDownloads, hasLength(1));
    expect(find.text('截图已保存'), findsOneWidget);

    harness.prefs.setHud(
      harness.prefs.hud
          .moveTo(VideoHudControl.screenshot, VideoHudSlot.topRight)
          .moveTo(VideoHudControl.playbackMode, VideoHudSlot.bottomRight),
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('video-feed-top-hud-screenshot')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('video-feed-bottom-hud-playbackMode')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('video-feed-bottom-hud-playbackMode')),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(harness.prefs.playbackMode, VideoPlaybackMode.shuffle);
    // 快捷槽循环回顺序播放，避免影响后面的章节测试。
    await tester.tap(
      find.byKey(const ValueKey('video-feed-bottom-hud-playbackMode')),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(harness.prefs.playbackMode, VideoPlaybackMode.sequence);

    controller.setChapters(const [
      VideoChapter(
        title: '开场',
        start: Duration.zero,
        end: Duration(seconds: 30),
      ),
      VideoChapter(
        title: '正片',
        start: Duration(seconds: 30),
        end: Duration(minutes: 2),
      ),
    ]);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    await _moreTab(tester, '工具');
    final chapterCard = find.byKey(const ValueKey('video-more-chapters'));
    await tester.ensureVisible(chapterCard);
    await tester.tap(chapterCard);
    await tester.pumpAndSettle();
    expect(find.text('章节'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('video-chapter-1')));
    await tester.pumpAndSettle();
    expect(controller.seeks.last, const Duration(seconds: 30));

    // 快捷槽截图也可直接触发。
    await tester.tap(
      find.byKey(const ValueKey('video-feed-top-hud-screenshot')),
    );
    await tester.pumpAndSettle();
    expect(files.savedToDownloads, hasLength(2));
  });

  testWidgets('字幕样式扩展、滤镜色相伽马锐化与自定义预设保存删除', (tester) async {
    final harness = await _pump(
      tester,
      series: [fakeSeries('样式片', index: 0)],
      supportsTracks: true,
      supportsEqualizer: true,
    );
    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    await _moreTab(tester, '字幕');

    final subtitleCard = find.byKey(const ValueKey('video-more-subtitles'));
    await tester.ensureVisible(subtitleCard);
    await tester.tap(subtitleCard);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('video-more-subtitle-open-style')),
    );
    await tester.pumpAndSettle();
    for (final key in [
      'video-more-subtitle-color-yellow',
      'video-more-subtitle-bold',
      'video-more-subtitle-delay',
      'video-more-subtitle-outline',
      'video-more-subtitle-shadow',
      'video-more-subtitle-bottom-offset',
      'video-more-subtitle-scale',
    ]) {
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
    }
    final preview = find.byKey(
      const ValueKey('video-subtitle-preview-overlay'),
    );
    await tester.ensureVisible(preview);
    expect(preview, findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey('video-more-subtitle-color-yellow')),
    );
    await tester.tap(
      find.byKey(const ValueKey('video-more-subtitle-color-yellow')),
    );
    await tester.pump();
    expect(harness.prefs.subtitleOptions.color, VideoSubtitleColor.yellow);

    await tester.ensureVisible(
      find.byKey(const ValueKey('video-more-subtitle-bold')),
    );
    await tester.tap(find.byKey(const ValueKey('video-more-subtitle-bold')));
    await tester.pump();
    expect(harness.prefs.subtitleOptions.bold, isTrue);

    final delay = find.byKey(const ValueKey('video-more-subtitle-delay'));
    await tester.ensureVisible(delay);
    final delayRect = tester.getRect(delay);
    await tester.tapAt(
      Offset(delayRect.left + delayRect.width * 0.8, delayRect.center.dy),
    );
    await tester.pump();
    expect(harness.prefs.subtitleOptions.delayMs, greaterThan(0));
    await tester.ensureVisible(
      find.byKey(const ValueKey('video-more-subtitle-calibration-reset')),
    );
    await tester.tap(
      find.byKey(const ValueKey('video-more-subtitle-calibration-reset')),
    );
    await tester.pump();
    expect(harness.prefs.subtitleOptions.delayMs, 0);
    expect(harness.prefs.subtitleOptions.speed, 1);
    await tester.tap(find.byKey(const ValueKey('video-more-detail-back')));
    await tester.pumpAndSettle();

    await _moreTab(tester, '画面');
    final filterCard = find.byKey(const ValueKey('video-more-filter'));
    await tester.ensureVisible(filterCard);
    await tester.tap(filterCard);
    await tester.pumpAndSettle();
    for (final key in [
      'video-more-filter-hue',
      'video-more-filter-gamma',
      'video-more-filter-sharpen',
    ]) {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
    }
    final hue = find.byKey(const ValueKey('video-more-filter-hue'));
    await tester.ensureVisible(hue);
    final hueRect = tester.getRect(hue);
    await tester.tapAt(
      Offset(hueRect.left + hueRect.width * 0.75, hueRect.center.dy),
    );
    await tester.pump();
    expect(harness.prefs.videoFilter.hue, closeTo(0.5, 0.02));

    final sharpen = find.byKey(const ValueKey('video-more-filter-sharpen'));
    await tester.ensureVisible(sharpen);
    final sharpenRect = tester.getRect(sharpen);
    await tester.tapAt(
      Offset(sharpenRect.left + sharpenRect.width * 0.6, sharpenRect.center.dy),
    );
    await tester.pump();
    expect(harness.prefs.videoFilter.sharpen, greaterThan(0));

    final saveFilter = find.byKey(
      const ValueKey('video-more-filter-save-preset'),
    );
    await tester.ensureVisible(saveFilter);
    await tester.tap(saveFilter);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '我的滤镜');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(harness.prefs.customFilterPresets.single.label, '我的滤镜');
    final deleteFilter = find.byKey(
      const ValueKey('video-more-filter-delete-preset'),
    );
    await tester.ensureVisible(deleteFilter);
    await tester.tap(deleteFilter);
    await tester.pump();
    expect(harness.prefs.customFilterPresets, isEmpty);
    await tester.tap(find.byKey(const ValueKey('video-more-detail-back')));
    await tester.pumpAndSettle();

    final eqCard = find.byKey(const ValueKey('video-more-equalizer'));
    await tester.ensureVisible(eqCard);
    await tester.tap(eqCard);
    await tester.pumpAndSettle();
    final saveEq = find.byKey(const ValueKey('video-more-eq-save-preset'));
    await tester.ensureVisible(saveEq);
    await tester.tap(saveEq);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '我的均衡');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(harness.prefs.customEqualizerPresets.single.label, '我的均衡');
  });

  testWidgets('后台播放开启时生命周期切后台不暂停，关闭后切后台暂停', (tester) async {
    final harness = await _pump(tester, series: [fakeSeries('后台片', index: 0)]);
    expect(harness.session.playing, isTrue);
    harness.prefs.setBackgroundPlayback(true);
    await tester.pump();

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(harness.session.playing, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    harness.prefs.setBackgroundPlayback(false);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(harness.session.playing, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
  });

  testWidgets('不支持画中画时隐藏入口', (tester) async {
    final harness = await _pump(tester, series: [fakeSeries('第一部', index: 0)]);
    harness.system.pipSupported = false;
    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    await _moreTab(tester, '工具');
    expect(find.byKey(const ValueKey('video-more-pip')), findsNothing);
  });
}

class _ToggleFailSource implements VideoFeedSource {
  _ToggleFailSource(this.shouldFail);

  final bool Function() shouldFail;

  @override
  VideoFeedSourceInfo get info =>
      const VideoFeedSourceInfo(id: 'local', name: '本地视频', description: 'test');

  @override
  Future<VideoFeedPage> fetchRecommendations(VideoFeedQuery query) async {
    if (shouldFail()) {
      throw const VideoFeedException('NETWORK', '网络异常');
    }
    return VideoFeedPage(
      items: [
        VideoFeedItem(
          id: 'r1',
          title: '重试成功剧',
          source: '本地视频',
          location: DownloadLocation.file('/tmp/ok.mp4'),
        ),
      ],
      nextCursor: null,
      hasMore: false,
    );
  }

  @override
  Future<VideoFeedItem> fetchSeries(String id) async =>
      throw const VideoFeedException('NOT_FOUND', 'none');

  @override
  Future<VideoFeedPlayback> resolvePlayback(
    String seriesId,
    int episodeIndex, {
    String? qualityId,
    void Function(double progress)? onProgress,
    CancelToken? cancel,
  }) async => VideoFeedPlayback(location: DownloadLocation.file('/tmp/ok.mp4'));

  @override
  Future<void> close() async {}
}
