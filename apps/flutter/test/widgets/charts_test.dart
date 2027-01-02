import 'package:chengyu_app/capabilities/music_feed/music_feed_charts.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/features/music/pages/charts_page.dart';
import 'package:chengyu_app/features/music/session/music_charts_controller.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/widgets/music_hero_tags.dart';
import 'package:chengyu_app/ui/ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_music_playback.dart';

MusicFeedChart _chart(
  String id,
  String title, {
  String? updateFrequency,
  int? trackCount,
  int? playCount,
  String? description,
}) => MusicFeedChart(
  id: id,
  title: title,
  updateFrequency: updateFrequency,
  trackCount: trackCount,
  playCount: playCount,
  description: description,
);

MusicFeedItem _item(String id, String title) =>
    MusicFeedItem(id: id, title: title, artist: '歌手$id', source: '汽水音乐');

MusicPlaybackSession _session() {
  final session = MusicPlaybackSession(
    engine: FakeMusicPlaybackEngine(),
    progressStore: MemoryMusicProgressStore(),
    sessionStore: MemoryMusicSessionStore(),
  );
  addTearDown(session.dispose);
  return session;
}

Future<void> _pump(
  WidgetTester tester,
  ChartsPage page, {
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
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('榜单页：固定顶栏、2 列卡片、每次追加 8 个、没有更多与每 tab 独立保留', (tester) async {
    final session = _session();
    final requests = <String>[];
    final controller = MusicRecommendedChartsController(
      tabStore: MemoryMusicChartsTabStore('soda'),
      chartsFetcher: (sourceId) async {
        requests.add(sourceId);
        if (sourceId == 'soda') {
          return MusicFeedChartPage(
            items: [
              for (var i = 1; i <= 4; i += 1)
                _chart(
                  'soda-$i',
                  '汽水榜$i',
                  description: i == 1 ? '汽水热歌每週更新' : null,
                ),
            ],
          );
        }
        if (sourceId == 'qq') {
          return MusicFeedChartPage(
            items: [
              for (var i = 1; i <= 23; i += 1)
                _chart('qq-$i', 'QQ 榜$i', playCount: i == 1 ? 19500000 : null),
            ],
          );
        }
        return MusicFeedChartPage(
          items: [
            _chart(
              'netease-1',
              '云榜一',
              updateFrequency: '刚刚更新',
              trackCount: 100,
            ),
          ],
        );
      },
      tracksFetcher: (sourceId, chartId, {offset = 0, limit = 100}) async =>
          const MusicFeedChartTrackPage(items: []),
    );
    addTearDown(controller.dispose);
    await _pump(tester, ChartsPage(session: session, controller: controller));

    expect(find.text('榜单'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-charts-tabs')), findsOneWidget);
    expect(find.text('汽水榜1'), findsOneWidget);
    expect(find.text('汽水热歌每週更新'), findsOneWidget);

    // 汽水 4 个内置榜：不显示查看更多，直接到底。
    expect(find.byKey(const ValueKey('music-charts-load-more')), findsNothing);
    expect(find.text('没有更多榜单了'), findsOneWidget);

    // 切到 QQ：首次只展示 8 个，固定顶栏不随内容滚动。
    await tester.tap(find.text('QQ 音乐'));
    await tester.pumpAndSettle();
    expect(find.text('QQ 榜1'), findsOneWidget);
    expect(find.text('1950.0 万次播放'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-chart-card-qq-8')), findsOneWidget);
    expect(find.byKey(const ValueKey('music-chart-card-qq-9')), findsNothing);
    expect(requests, ['soda', 'qq']);

    final titleBefore = tester.getTopLeft(find.text('榜单'));
    final tabs = find.byKey(const ValueKey('music-charts-tabs'));
    final tabsBefore = tester.getTopLeft(tabs);
    final content = find.byKey(const ValueKey('music-charts-content'));
    await tester.drag(content, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('榜单')), titleBefore);
    expect(tester.getTopLeft(tabs), tabsBefore);
    expect(
      find.byKey(const ValueKey('music-charts-tab-qq')).hitTestable(),
      findsOneWidget,
    );

    // 查看更多每次追加 8 个，不重新请求目录。
    final loadMore = find.byKey(const ValueKey('music-charts-load-more'));
    await tester.ensureVisible(loadMore);
    await tester.pumpAndSettle();
    await tester.tap(loadMore);
    await tester.pumpAndSettle();
    expect(requests, ['soda', 'qq']);
    expect(controller.stateAt(1).visibleCharts.length, 16);
    expect(find.byKey(const ValueKey('music-chart-card-qq-17')), findsNothing);
    await tester.dragUntilVisible(
      find.byKey(const ValueKey('music-chart-card-qq-16')),
      content,
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();

    await tester.dragUntilVisible(loadMore, content, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(loadMore);
    await tester.pumpAndSettle();
    expect(controller.stateAt(1).visibleCharts.length, 23);
    await tester.dragUntilVisible(
      find.byKey(const ValueKey('music-charts-no-more')),
      content,
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('music-chart-card-qq-23')),
      findsOneWidget,
    );
    expect(find.text('没有更多榜单了'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-charts-load-more')), findsNothing);

    // 切到网易云：卡片显示更新说明 · 歌曲数；切回 QQ 保留已展开 23 个。
    await tester.tap(find.text('网易云音乐'));
    await tester.pumpAndSettle();
    expect(find.text('云榜一'), findsOneWidget);
    expect(find.text('刚刚更新 · 100 首'), findsOneWidget);
    await tester.tap(find.text('QQ 音乐'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('music-chart-card-qq-23')),
      findsOneWidget,
    );
    expect(requests, ['soda', 'qq', 'netease']);
  });

  testWidgets('榜单详情：名次展示、前 3 强调、播放全部、从某首播放、下一首播放与加载更多', (tester) async {
    final session = _session();
    final controller = MusicRecommendedChartsController(
      tabStore: MemoryMusicChartsTabStore('soda'),
      chartsFetcher: (sourceId) async =>
          MusicFeedChartPage(items: [_chart('soda-1', '热歌榜', trackCount: 4)]),
      tracksFetcher: (sourceId, chartId, {offset = 0, limit = 100}) async {
        if (offset == 0) {
          return MusicFeedChartTrackPage(
            items: [_item('c1', '第一首'), _item('c2', '第二首')],
            hasMore: true,
            nextOffset: 2,
            chart: _chart(chartId, '热歌榜', trackCount: 4, description: '榜单简介'),
          );
        }
        return MusicFeedChartTrackPage(
          items: [_item('c3', '第三首'), _item('c4', '第四首')],
          nextOffset: 4,
        );
      },
    );
    addTearDown(controller.dispose);
    await _pump(tester, ChartsPage(session: session, controller: controller));

    await tester.tap(find.byKey(const ValueKey('music-chart-card-soda-1')));
    await tester.pumpAndSettle();
    expect(find.text('热歌榜'), findsWidgets);
    expect(find.text('共 4 首歌曲'), findsOneWidget);
    expect(find.text('榜单简介'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-chart-rank-0')), findsOneWidget);
    expect(find.text('第一首'), findsOneWidget);
    expect(find.text('第二首'), findsOneWidget);

    // 播放全部：当前已加载的两首进队列。
    await tester.tap(find.byKey(const ValueKey('music-chart-play-all')));
    await tester.pump();
    expect(session.queue.length, 2);
    expect(session.currentTrack?.title, '第一首');

    // 加载更多：追加曲目且名次连续。
    final loadMore = find.byKey(const ValueKey('music-chart-load-more'));
    await tester.ensureVisible(loadMore);
    await tester.pumpAndSettle();
    await tester.tap(loadMore);
    await tester.pumpAndSettle();
    expect(find.text('第三首'), findsOneWidget);
    expect(find.text('第四首'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-chart-rank-3')), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-chart-load-more')), findsNothing);

    // 前 3 名强调色，第 4 名起用弱化色。
    final rank1 = tester.widget<Text>(
      find.byKey(const ValueKey('music-chart-rank-0')),
    );
    final rank4 = tester.widget<Text>(
      find.byKey(const ValueKey('music-chart-rank-3')),
    );
    expect(rank1.style?.color, isNot(rank4.style?.color));

    // 点第四首从该首开始播放整张已加载榜单。
    final fourth = find.byKey(const ValueKey('music-chart-track-3'));
    await tester.ensureVisible(fourth);
    await tester.pumpAndSettle();
    await tester.tap(fourth);
    await tester.pump();
    expect(session.queue.length, 4);
    expect(session.currentTrack?.title, '第四首');

    // 曲目行「更多」只有下一首播放。
    final more = find.byKey(const ValueKey('music-chart-more-0'));
    await tester.ensureVisible(more);
    await tester.pumpAndSettle();
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.text('下一首播放'), findsOneWidget);
    await tester.tap(find.text('下一首播放'));
    await tester.pumpAndSettle();
    expect(session.queue.length, 4);
  });

  testWidgets('榜单页与详情页加载失败显示错误并可重试', (tester) async {
    final session = _session();
    var failCharts = true;
    var failTracks = true;
    final controller = MusicRecommendedChartsController(
      tabStore: MemoryMusicChartsTabStore('soda'),
      chartsFetcher: (sourceId) async {
        if (failCharts) {
          throw const MusicFeedException('UPSTREAM', '榜单暂时不可用');
        }
        return MusicFeedChartPage(
          items: [_chart('soda-1', '热歌榜', trackCount: 1)],
        );
      },
      tracksFetcher: (sourceId, chartId, {offset = 0, limit = 100}) async {
        if (failTracks) {
          throw const MusicFeedException('UPSTREAM', '榜单歌曲暂时不可用');
        }
        return MusicFeedChartTrackPage(
          items: [_item('c1', '第一首')],
          nextOffset: 1,
        );
      },
    );
    addTearDown(controller.dispose);
    await _pump(tester, ChartsPage(session: session, controller: controller));

    expect(find.byKey(const ValueKey('music-charts-error')), findsOneWidget);
    expect(find.text('榜单暂时不可用'), findsOneWidget);
    expect(find.byKey(const ValueKey('pixel-empty-visual')), findsNothing);
    failCharts = false;
    await tester.tap(find.byKey(const ValueKey('music-charts-retry')));
    await tester.pumpAndSettle();
    expect(find.text('热歌榜'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('music-chart-card-soda-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('music-chart-error')), findsOneWidget);
    expect(find.text('榜单歌曲暂时不可用'), findsOneWidget);
    expect(find.byKey(const ValueKey('pixel-empty-visual')), findsNothing);
    failTracks = false;
    await tester.tap(find.byKey(const ValueKey('music-chart-retry')));
    await tester.pumpAndSettle();
    expect(find.text('第一首'), findsOneWidget);
  });
  testWidgets('榜单内嵌模式去掉标题与返回键，保留平台标签与内容', (tester) async {
    final session = _session();
    final controller = MusicRecommendedChartsController(
      tabStore: MemoryMusicChartsTabStore('soda'),
      chartsFetcher: (sourceId) async => MusicFeedChartPage(
        items: [_chart('soda-1', '汽水榜1', description: '汽水热歌每週更新')],
      ),
      tracksFetcher: (sourceId, chartId, {offset = 0, limit = 100}) async =>
          const MusicFeedChartTrackPage(items: []),
    );
    addTearDown(controller.dispose);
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
                body: ChartsPage(
                  session: session,
                  controller: controller,
                  embedded: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PixelPageHeader), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is PixelIconButton && widget.label == '返回',
      ),
      findsNothing,
    );
    expect(find.text('榜单'), findsNothing);
    expect(find.byKey(const ValueKey('music-charts-tabs')), findsOneWidget);
    expect(find.text('汽水榜1'), findsOneWidget);
  });

  testWidgets('榜单卡片首屏按索引错峰，查看更多追加的项直接显示', (tester) async {
    final session = _session();
    final controller = MusicRecommendedChartsController(
      tabStore: MemoryMusicChartsTabStore('soda'),
      chartsFetcher: (sourceId) async => MusicFeedChartPage(
        items: [for (var i = 1; i <= 10; i += 1) _chart('soda-$i', '榜单$i')],
      ),
      tracksFetcher: (sourceId, chartId, {offset = 0, limit = 100}) async =>
          const MusicFeedChartTrackPage(items: []),
    );
    addTearDown(controller.dispose);
    await _pump(
      tester,
      ChartsPage(session: session, controller: controller),
      reduceMotion: false,
    );

    var reveals = find.byType(PixelListReveal);
    expect(reveals, findsNWidgets(8));
    expect(
      find.descendant(of: reveals.at(0), matching: find.byType(SizeTransition)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: reveals.at(7), matching: find.byType(SizeTransition)),
      findsOneWidget,
    );

    final content = find.byKey(const ValueKey('music-charts-content'));
    await tester.drag(content, const Offset(0, -600));
    await tester.pumpAndSettle();
    final loadMore = find.byKey(const ValueKey('music-charts-load-more'));
    expect(loadMore, findsOneWidget);
    await tester.tap(loadMore);
    await tester.pumpAndSettle();
    reveals = find.byType(PixelListReveal);
    expect(reveals, findsNWidgets(10));
    expect(
      find.descendant(of: reveals.at(8), matching: find.byType(SizeTransition)),
      findsNothing,
    );
    expect(
      find.descendant(of: reveals.at(9), matching: find.byType(SizeTransition)),
      findsNothing,
    );
  });

  testWidgets('榜单封面与详情页共享 Hero tag', (tester) async {
    final session = _session();
    final controller = MusicRecommendedChartsController(
      tabStore: MemoryMusicChartsTabStore('soda'),
      chartsFetcher: (sourceId) async => const MusicFeedChartPage(
        items: [
          MusicFeedChart(
            id: 'soda-1',
            title: '带封面的榜单',
            coverUrl: 'https://example.com/chart.png',
          ),
        ],
      ),
      tracksFetcher: (sourceId, chartId, {offset = 0, limit = 100}) async =>
          const MusicFeedChartTrackPage(
            items: [],
            chart: MusicFeedChart(
              id: 'soda-1',
              title: '带封面的榜单',
              coverUrl: 'https://example.com/other-chart.png',
            ),
          ),
    );
    addTearDown(controller.dispose);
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
              home: ChartsPage(session: session, controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tag = musicChartCoverTag('soda', 'soda-1');
    final sourceHeroes = tester.widgetList<Hero>(find.byType(Hero));
    expect(sourceHeroes, hasLength(1));
    expect(sourceHeroes.single.tag, tag);
    final sourceThumb = tester.widget<PixelSharedThumb>(
      find.byType(PixelSharedThumb),
    );
    final sourceProvider = tester
        .widget<Image>(
          find.descendant(
            of: find.byType(PixelSharedThumb),
            matching: find.byType(Image),
          ),
        )
        .image;

    await tester.tap(find.byKey(const ValueKey('music-chart-card-soda-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.takeException(), isNull);
    expect(
      tester.widgetList<Hero>(find.byType(Hero)).map((hero) => hero.tag),
      everyElement(tag),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('music-chart-refresh')), findsOneWidget);
    final detailThumb = tester.widget<PixelSharedThumb>(
      find.byType(PixelSharedThumb),
    );
    expect(detailThumb.url, sourceThumb.url);
    expect(detailThumb.cacheWidth, sourceThumb.cacheWidth);
    expect(
      tester
          .widget<Image>(
            find.descendant(
              of: find.byType(PixelSharedThumb),
              matching: find.byType(Image),
            ),
          )
          .image,
      sourceProvider,
    );
  });

  testWidgets('榜单详情为空时显示音乐空状态唱片声波', (tester) async {
    final session = _session();
    final controller = MusicRecommendedChartsController(
      tabStore: MemoryMusicChartsTabStore('soda'),
      chartsFetcher: (sourceId) async =>
          MusicFeedChartPage(items: [_chart('soda-1', '空榜单')]),
      tracksFetcher: (sourceId, chartId, {offset = 0, limit = 100}) async =>
          const MusicFeedChartTrackPage(items: []),
    );
    addTearDown(controller.dispose);
    await _pump(tester, ChartsPage(session: session, controller: controller));
    await tester.tap(find.byKey(const ValueKey('music-chart-card-soda-1')));
    await tester.pumpAndSettle();
    expect(find.text('这个榜单暂时没有歌曲。'), findsOneWidget);
    expect(find.byKey(const ValueKey('pixel-empty-visual')), findsOneWidget);
    final empty = tester.widget<PixelEmptyState>(find.byType(PixelEmptyState));
    expect(empty.motionTarget?.anchorId, MotionAnchorIds.musicEmpty);
  });
}
