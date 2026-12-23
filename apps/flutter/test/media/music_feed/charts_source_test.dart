import 'dart:convert';
import 'dart:io';

import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_music_feed.dart';

MusicFeedHttpResponse _fixtureResponse(String name) => MusicFeedHttpResponse(
  status: 200,
  body: File('test/fixtures/music_feed/$name').readAsStringSync(),
);

void main() {
  test('汽水榜单目录：内置 4 个官方榜与封面 / 描述；详情按名次顺序与 offset 翻页', () async {
    final transport = FakeMusicFeedTransport((request) {
      if (request.url.contains('/charts/')) {
        return _fixtureResponse('soda/chart.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = SodaMusicFeedSource(
      transport: transport,
      identityStore: MemorySodaIdentityStore(),
    );
    addTearDown(source.close);

    final page = await source.fetchCharts();
    expect(page.items.map((item) => item.id), [
      '7036274230471712007',
      '7060812597884869927',
      '7061475546400005410',
      '7415959718721494311',
    ]);
    expect(page.items.map((item) => item.title), [
      '热歌榜',
      '新歌榜',
      '欧美榜',
      '音乐人歌曲榜',
    ]);
    expect(page.items.first.coverUrl, contains('p3-luna.douyinpic.com'));
    expect(page.items.first.coverHeaders, isEmpty);
    expect(page.items.first.description, contains('每周四更新'));
    expect(page.hasMore, isFalse);

    final tracks = await source.fetchChartTracks(
      '7036274230471712007',
      limit: 2,
    );
    expect(tracks.items.map((item) => item.id), ['1001', '1002']);
    expect(tracks.items.first.title, '热歌一');
    expect(tracks.items.first.artist, '歌手甲');
    expect(tracks.hasMore, isTrue);
    expect(tracks.nextOffset, 2);

    final rest = await source.fetchChartTracks(
      '7036274230471712007',
      offset: 2,
      limit: 2,
    );
    expect(rest.items.map((item) => item.id), ['1003']);
    expect(rest.hasMore, isFalse);
    expect(rest.nextOffset, 3);

    final url = Uri.parse(transport.requests.last.url);
    expect(url.path, contains('/luna/pc/charts/7036274230471712007'));
    expect(url.queryParameters['aid'], '386088');
  });

  test('QQ 榜单目录：过滤非歌曲榜、核心巅峰榜置顶、封面升级 HTTPS；详情按 topId 分页', () async {
    final transport = FakeMusicFeedTransport((request) {
      if (request.url.contains('fcg_myqq_toplist')) {
        return fakeFeedJson({
          'code': 0,
          'data': {
            'topList': [
              _qqChart(78, '国乐榜', 294805),
              _qqChart(62, '飙升榜', 18633712),
              _qqChart(201, '巅峰榜·MV', 1450225),
              _qqChart(4, '巅峰榜·流行指数', 7953220),
              _qqChart(75, '有声榜', 447812),
              _qqChart(26, '巅峰榜·热歌', 19500000),
              _qqChart(27, '巅峰榜·新歌', 248343),
            ],
          },
        });
      }
      final body = jsonDecode(request.body!) as Map<String, dynamic>;
      final block = body['req_0'] as Map<String, dynamic>;
      if (block['module'] == 'musicToplist.ToplistInfoServer' &&
          block['method'] == 'GetDetail') {
        final param = block['param'] as Map<String, dynamic>;
        expect(param['topId'], 26);
        expect(param['offset'], 0);
        expect(param['num'], 100);
        return fakeFeedJson({
          'code': 0,
          'req_0': {
            'code': 0,
            'data': {
              'data': {
                'topId': 26,
                'title': '热歌榜',
                'intro': '热歌简介',
                'totalNum': 3,
              },
              'songInfoList': [
                {
                  'mid': 'mid1',
                  'name': '热歌一',
                  'singer': [
                    {'name': '歌手甲'},
                  ],
                  'album': {'name': '专辑一', 'mid': 'alb1'},
                  'interval': 200,
                },
                {
                  'mid': 'mid2',
                  'name': '热歌二',
                  'singer': [
                    {'name': '歌手乙'},
                  ],
                },
              ],
            },
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = QqMusicFeedSource(
      transport: transport,
      identityStore: MemoryQqIdentityStore(),
    );
    addTearDown(source.close);

    final page = await source.fetchCharts();
    expect(page.items.map((item) => item.id), ['26', '4', '27', '62', '78']);
    expect(page.items.first.title, '巅峰榜·热歌');
    expect(page.items.first.coverUrl, startsWith('https://'));
    expect(page.items.first.coverHeaders['Referer'], 'https://y.qq.com/');
    expect(page.items.first.playCount, 19500000);
    expect(page.items.first.trackCount, isNull);

    final rows = await source.fetchChartTracks('26');
    expect(rows.items.map((item) => item.id), ['mid1', 'mid2']);
    expect(rows.items.first.title, '热歌一');
    expect(rows.items.first.artist, '歌手甲');
    expect(rows.hasMore, isTrue);
    expect(rows.nextOffset, 2);
    expect(rows.chart?.title, '热歌榜');
    expect(rows.chart?.trackCount, 3);
    expect(rows.chart?.description, '热歌简介');
  });

  test('网易云榜单目录：解析全量、核心四榜置顶；详情复用 playlist detail 并保留顺序', () async {
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/api/toplist') {
        return fakeFeedJson({
          'code': 200,
          'list': [
            {
              'id': 71384707,
              'name': '网易云古典榜',
              'coverImgUrl': 'http://p2.music.126.net/classic.jpg',
              'updateFrequency': '每周四更新',
              'trackCount': 100,
              'playCount': 1234,
              'description': '古典简介',
            },
            _neteaseChart(3778678, '热歌榜', 200, 14307651584),
            _neteaseChart(19723756, '飙升榜', 100, 6544987136),
            _neteaseChart(2884035, '原创榜', 100, 626497664),
            _neteaseChart(3779629, '新歌榜', 100, 3235083008),
          ],
        });
      }
      if (uri.path == '/api/v6/playlist/detail') {
        return fakeFeedJson({
          'code': 200,
          'playlist': {
            'id': 19723756,
            'name': '飙升榜',
            'coverImgUrl': 'http://p2.music.126.net/soar.jpg',
            'trackCount': 3,
            'trackIds': [
              {'id': 1},
              {'id': 2},
              {'id': 3},
            ],
          },
        });
      }
      if (uri.path == '/api/v3/song/detail') {
        return fakeFeedJson({
          'code': 200,
          'songs': [
            _neteaseSong(1, '第一首', '歌手甲'),
            _neteaseSong(2, '第二首', '歌手乙'),
            _neteaseSong(3, '第三首', '歌手丙'),
          ],
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = NeteaseMusicFeedSource(
      transport: transport,
      identityStore: MemoryNeteaseIdentityStore(),
    );
    addTearDown(source.close);

    final page = await source.fetchCharts();
    expect(page.items.map((item) => item.id), [
      '19723756',
      '3779629',
      '2884035',
      '3778678',
      '71384707',
    ]);
    expect(page.items.last.playCount, 1234);
    expect(page.items.last.description, '古典简介');
    final hot = page.items[3];
    expect(hot.trackCount, 200);
    expect(hot.updateFrequency, '更新22首');
    expect(hot.coverUrl, 'https://p2.music.126.net/3778678.jpg');
    expect(hot.coverHeaders['User-Agent'], contains('Mozilla'));

    final tracks = await source.fetchChartTracks('19723756', limit: 2);
    expect(tracks.items.map((item) => item.id), ['1', '2']);
    expect(tracks.hasMore, isTrue);
    expect(tracks.nextOffset, 2);
    expect(tracks.chart?.title, '飙升榜');
    expect(tracks.chart?.trackCount, 3);

    final next = await source.fetchChartTracks('19723756', offset: 2, limit: 2);
    expect(next.items.map((item) => item.id), ['3']);
    expect(next.hasMore, isFalse);
  });
}

Map<String, dynamic> _qqChart(int id, String title, int listenCount) => {
  'id': id,
  'topTitle': title,
  'picUrl': 'http://y.gtimg.cn/music/photo_new/T003R300x300M000c$id.jpg',
  'listenCount': listenCount,
  'songList': [
    {'songname': '示例', 'singername': '歌手'},
  ],
  'type': 0,
};

Map<String, dynamic> _neteaseChart(
  int id,
  String name,
  int trackCount,
  int playCount,
) => {
  'id': id,
  'name': name,
  'coverImgUrl': 'http://p2.music.126.net/$id.jpg',
  'updateFrequency': '更新22首',
  'trackCount': trackCount,
  'playCount': playCount,
  'description': '$name简介',
};

Map<String, dynamic> _neteaseSong(int id, String name, String artist) => {
  'id': id,
  'name': name,
  'ar': [
    {'name': artist},
  ],
  'al': {'name': '专辑$id'},
  'dt': 200000,
  'fee': 0,
};
