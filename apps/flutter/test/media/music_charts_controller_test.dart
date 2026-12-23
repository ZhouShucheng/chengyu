import 'package:chengyu_app/capabilities/music_feed/music_feed_charts.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/features/music/session/music_charts_controller.dart';
import 'package:flutter_test/flutter_test.dart';

MusicFeedChart _chart(String id, {String? title}) =>
    MusicFeedChart(id: id, title: title ?? '榜单$id');

List<MusicFeedChart> _charts(String sourceId, int count) => [
  for (var i = 1; i <= count; i += 1)
    _chart('$sourceId-$i', title: '$sourceId 榜单$i'),
];

void main() {
  test('榜单控制器：读取上次 tab、每次展示 / 追加 8 个、切 tab 独立保留与保存', () async {
    final store = MemoryMusicChartsTabStore('qq');
    final requests = <String>[];
    final controller = MusicRecommendedChartsController(
      tabStore: store,
      chartsFetcher: (sourceId) async {
        requests.add(sourceId);
        return MusicFeedChartPage(
          items: _charts(sourceId, sourceId == 'soda' ? 4 : 23),
        );
      },
      tracksFetcher: (sourceId, chartId, {offset = 0, limit = 100}) async =>
          MusicFeedChartTrackPage(items: const [], nextOffset: offset + 1),
    );
    addTearDown(controller.dispose);

    await controller.init();
    expect(controller.selected, 1);
    expect(controller.currentState.status, MusicChartsStatus.ready);
    expect(controller.currentState.charts.length, 23);
    expect(controller.currentState.visibleCharts.length, 8);
    expect(controller.currentState.visibleCharts.first.id, 'qq-1');
    expect(controller.currentState.hasMoreVisible, isTrue);
    expect(requests, ['qq']);

    // 查看更多只从内存追加，不再请求网络。
    expect(controller.showMoreCharts(), isTrue);
    expect(controller.currentState.visibleCharts.length, 16);
    expect(requests, ['qq']);
    expect(controller.showMoreCharts(), isTrue);
    expect(controller.currentState.visibleCharts.length, 23);
    expect(controller.currentState.hasMoreVisible, isFalse);
    expect(controller.showMoreCharts(), isFalse);
    expect(controller.currentState.visibleCharts.length, 23);

    // 切到网易云：首次加载并只展示 8 个，保存 tab。
    controller.selectTab(2);
    await controller.init();
    await Future<void>.delayed(Duration.zero);
    expect(controller.currentState.status, MusicChartsStatus.ready);
    expect(controller.currentState.visibleCharts.length, 8);
    expect(requests, ['qq', 'netease']);
    expect(store.tab, 'netease');

    // 切回 QQ：保留已展开到 23 个，不重新请求。
    controller.selectTab(1);
    await Future<void>.delayed(Duration.zero);
    expect(controller.currentState.visibleCharts.length, 23);
    expect(requests, ['qq', 'netease']);

    // 汽水只有 4 个内置榜：不显示查看更多，直接到底。
    controller.selectTab(0);
    await Future<void>.delayed(Duration.zero);
    expect(controller.currentState.visibleCharts.length, 4);
    expect(controller.currentState.hasMoreVisible, isFalse);
    expect(controller.showMoreCharts(), isFalse);
  });

  test('榜单控制器：加载失败进入错误态可重试，tab 间互不影响，空目录为空列表', () async {
    var failQq = true;
    final controller = MusicRecommendedChartsController(
      tabStore: MemoryMusicChartsTabStore('qq'),
      chartsFetcher: (sourceId) async {
        if (sourceId == 'qq' && failQq) {
          throw const MusicFeedException('UPSTREAM', 'QQ 音乐暂时不可用');
        }
        if (sourceId == 'netease') {
          return const MusicFeedChartPage(items: []);
        }
        return MusicFeedChartPage(
          items: _charts(sourceId, sourceId == 'soda' ? 4 : 10),
        );
      },
    );
    addTearDown(controller.dispose);

    await controller.init();
    expect(controller.selected, 1);
    expect(controller.currentState.status, MusicChartsStatus.error);
    expect(controller.currentState.error, 'QQ 音乐暂时不可用');
    expect(controller.currentState.charts, isEmpty);

    failQq = false;
    await controller.load(1, force: true);
    expect(controller.currentState.status, MusicChartsStatus.ready);
    expect(controller.currentState.visibleCharts.length, 8);
    expect(controller.currentState.error, isNull);

    controller.selectTab(2);
    await Future<void>.delayed(Duration.zero);
    expect(controller.currentState.status, MusicChartsStatus.ready);
    expect(controller.currentState.charts, isEmpty);
    expect(controller.currentState.visibleCharts, isEmpty);
    expect(controller.currentState.hasMoreVisible, isFalse);

    controller.selectTab(0);
    await Future<void>.delayed(Duration.zero);
    expect(controller.currentState.status, MusicChartsStatus.ready);
    expect(controller.currentState.visibleCharts.length, 4);
  });

  test('榜单控制器：无 fetcher 时提示不支持，详情请求转发参数', () async {
    final unsupported = MusicRecommendedChartsController(
      tabStore: MemoryMusicChartsTabStore('soda'),
    );
    addTearDown(unsupported.dispose);
    await unsupported.init();
    expect(unsupported.currentState.status, MusicChartsStatus.error);
    expect(unsupported.currentState.error, '当前版本不支持榜单。');

    final calls = <String>[];
    final controller = MusicRecommendedChartsController(
      tabStore: MemoryMusicChartsTabStore('netease'),
      chartsFetcher: (sourceId) async =>
          MusicFeedChartPage(items: _charts(sourceId, 1)),
      tracksFetcher: (sourceId, chartId, {offset = 0, limit = 100}) async {
        calls.add('$sourceId:$chartId@$offset+$limit');
        return MusicFeedChartTrackPage(
          items: const [],
          hasMore: false,
          nextOffset: offset,
          chart: _chart(chartId, title: '详情标题'),
        );
      },
    );
    addTearDown(controller.dispose);
    await controller.init();

    final page = await controller.loadChartTracks(
      sourceId: 'netease',
      chartId: '19723756',
      offset: 100,
      limit: 100,
    );
    expect(calls, ['netease:19723756@100+100']);
    expect(page.chart?.title, '详情标题');
  });
}
