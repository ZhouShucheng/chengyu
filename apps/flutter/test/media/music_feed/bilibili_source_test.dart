import 'dart:io';

import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/bilibili/bilibili_credential.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_music_feed.dart';

String _fixture(String name) =>
    File('test/fixtures/music_feed/bilibili/$name').readAsStringSync();

MusicFeedHttpResponse _fixtureResponse(String name) =>
    MusicFeedHttpResponse(status: 200, body: _fixture(name));

BilibiliCredential _credential() => const BilibiliCredential(
  sessData: 'sess-data',
  biliJct: 'csrf-token',
  mid: '1',
  nickname: '测试用户',
);

MusicFeedHttpResponse _defaultHandler(MusicFeedHttpRequest request) {
  final uri = Uri.parse(request.url);
  if (uri.path == '/x/web-interface/ranking/v2') {
    return _fixtureResponse('ranking.json');
  }
  if (uri.path == '/x/web-interface/newlist') {
    return _fixtureResponse('newlist.json');
  }
  if (uri.path == '/x/web-interface/archive/related') {
    return _fixtureResponse('related.json');
  }
  if (uri.path == '/x/web-interface/ranking/region') {
    return _fixtureResponse('region_ranking.json');
  }
  if (uri.path == '/x/web-interface/view') {
    final bvid = uri.queryParameters['bvid'];
    if (bvid == 'BV7') return _fixtureResponse('season_view.json');
    if (bvid == 'BV3') {
      return fakeFeedJson({
        'code': 0,
        'data': {
          'bvid': 'BV3',
          'aid': 103,
          'cid': 1003,
          'title': '新歌三',
          'owner': {'name': 'UP丙'},
          'duration': 200,
          'tid': 3,
        },
      });
    }
    return _fixtureResponse('view.json');
  }
  if (uri.path == '/x/player/playurl') {
    final bvid = uri.queryParameters['bvid'];
    if (bvid == 'BV3') return _fixtureResponse('playurl_durl.json');
    if (bvid == 'BV5') return _fixtureResponse('playurl_login_required.json');
    return _fixtureResponse('playurl_dash.json');
  }
  if (uri.path == '/x/polymer/web-space/seasons_archives_list') {
    return _fixtureResponse('season_archives.json');
  }
  return const MusicFeedHttpResponse(status: 404, body: '{}');
}

void main() {
  test('B 站匿名推荐池：音乐区排行榜 + 最新 + 相关推荐 2:1:1 去重，带匿名指纹', () async {
    final transport = FakeMusicFeedTransport(_defaultHandler);
    final identity = MemoryBilibiliIdentityStore();
    final source = BilibiliMusicFeedSource(
      transport: transport,
      identityStore: identity,
      now: () => DateTime(2026, 12, 23, 12),
    );
    expect(source.info.id, 'bilibili');
    expect(source.info.name, 'B 站');
    expect(source.info.requiresConfig, isFalse);
    expect(source.info.supportsLyrics, isFalse);

    final page = await source.fetchRecommendations(
      const MusicFeedQuery(limit: 9),
    );
    expect(page.items.map((item) => item.id), ['BV1', 'BV2', 'BV3', 'BV4']);
    expect(page.hasMore, isFalse);
    final first = page.items.first;
    expect(first.title, '热歌一');
    expect(first.artist, 'UP甲');
    expect(first.duration, const Duration(seconds: 180));
    expect(first.coverUrl, 'https://i0.hdslb.com/bfs/archive/a.jpg');
    expect(first.coverHeaders['User-Agent'], contains('Mozilla/5.0'));
    expect(first.source, 'B 站');
    expect(page.items[1].coverUrl, 'https://i1.hdslb.com/bfs/archive/b.jpg');
    expect(page.items[3].artist, 'UP丁');
    expect(identity.identity.rotation, 1);

    final poolRequests = transport.requests
        .where((request) => !request.url.contains('/x/player/playurl'))
        .toList();
    expect(poolRequests, hasLength(3));
    expect(poolRequests[0].url, contains('/x/web-interface/ranking/v2'));
    expect(poolRequests[0].url, contains('rid=3'));
    expect(poolRequests[1].url, contains('/x/web-interface/newlist'));
    expect(poolRequests[2].url, contains('/x/web-interface/archive/related'));
    expect(Uri.parse(poolRequests[2].url).queryParameters['bvid'], 'BV1');
    for (final request in poolRequests) {
      expect(request.headers['Cookie'], contains('buvid3=test-buvid3'));
      expect(request.headers['Cookie'], isNot(contains('SESSDATA')));
      expect(request.headers['Referer'], 'https://www.bilibili.com/');
    }
    await source.close();
  });

  test('B 站匿名推荐池：轮换计数改变相关推荐种子与池起点', () async {
    final transport = FakeMusicFeedTransport(_defaultHandler);
    final source = BilibiliMusicFeedSource(
      transport: transport,
      identityStore: MemoryBilibiliIdentityStore(
        const BilibiliAnonymousIdentity(
          buvid3: 'test-buvid3',
          buvid4: 'test-buvid4',
          rotation: 1,
        ),
      ),
      now: () => DateTime(2026, 12, 23, 12),
    );
    final page = await source.fetchRecommendations(
      const MusicFeedQuery(limit: 9),
    );
    expect(page.items.map((item) => item.id), ['BV2', 'BV3', 'BV4', 'BV1']);
    final related = transport.requests.firstWhere(
      (request) => request.url.contains('/x/web-interface/archive/related'),
    );
    expect(Uri.parse(related.url).queryParameters['bvid'], 'BV2');
    await source.close();
  });

  test('B 站登录后推荐：首页推荐筛选音乐区并携带账号 Cookie，失败回退匿名池', () async {
    final requests = <MusicFeedHttpRequest>[];
    final transport = FakeMusicFeedTransport((request) {
      requests.add(request);
      final uri = Uri.parse(request.url);
      if (uri.path == '/x/web-interface/index/top/feed/rcmd') {
        return fakeFeedJson({
          'code': 0,
          'data': {
            'item': [
              {'goto': 'av', 'bvid': 'BV9'},
              {'goto': 'av', 'bvid': 'BV10'},
            ],
          },
        });
      }
      if (uri.path == '/x/web-interface/view') {
        final bvid = uri.queryParameters['bvid'];
        if (bvid == 'BV9') {
          return fakeFeedJson({
            'code': 0,
            'data': {
              'bvid': 'BV9',
              'aid': 109,
              'cid': 1009,
              'title': '首页音乐',
              'owner': {'name': '首页UP'},
              'duration': 120,
              'tid': 3,
            },
          });
        }
        if (bvid == 'BV10') {
          return fakeFeedJson({
            'code': 0,
            'data': {
              'bvid': 'BV10',
              'aid': 110,
              'cid': 1010,
              'title': '首页非音乐',
              'owner': {'name': '首页UP'},
              'duration': 120,
              'tid': 4,
            },
          });
        }
      }
      return _defaultHandler(request);
    });
    final credential = _credential();
    final source = BilibiliMusicFeedSource(
      transport: transport,
      identityStore: MemoryBilibiliIdentityStore(),
      credentialProvider: () => credential.toJsonString(),
    );
    final page = await source.fetchRecommendations(
      const MusicFeedQuery(limit: 9),
    );
    expect(page.items.map((item) => item.id), ['BV1', 'BV2', 'BV9', 'BV3']);
    final feedRequest = requests.firstWhere(
      (request) => request.url.contains('/x/web-interface/index/top/feed/rcmd'),
    );
    expect(feedRequest.headers['Cookie'], contains('SESSDATA=sess-data'));
    expect(feedRequest.headers['Cookie'], contains('bili_jct=csrf-token'));
    expect(
      requests.any(
        (request) => request.url.contains('/x/web-interface/archive/related'),
      ),
      isFalse,
    );
    await source.close();

    final fallbackTransport = FakeMusicFeedTransport((request) {
      if (request.url.contains('/x/web-interface/index/top/feed/rcmd')) {
        return const MusicFeedHttpResponse(status: 500, body: '{}');
      }
      return _defaultHandler(request);
    });
    final fallback = BilibiliMusicFeedSource(
      transport: fallbackTransport,
      identityStore: MemoryBilibiliIdentityStore(),
      credentialProvider: () => credential.toJsonString(),
    );
    final fallbackPage = await fallback.fetchRecommendations(
      const MusicFeedQuery(limit: 9),
    );
    expect(fallbackPage.items.map((item) => item.id), [
      'BV1',
      'BV2',
      'BV3',
      'BV4',
    ]);
    await fallback.close();
  });

  test('B 站播放解析：选最高可用 DASH 音轨并带请求头，无 DASH 回退渐进 MP4', () async {
    final transport = FakeMusicFeedTransport(_defaultHandler);
    final now = DateTime(2026, 12, 23, 12);
    final source = BilibiliMusicFeedSource(
      transport: transport,
      identityStore: MemoryBilibiliIdentityStore(),
      now: () => now,
    );

    final dash = await source.resolvePlayback('BV1');
    expect(
      dash.streamUrl,
      'https://upos.bilivideo.com/audio-high.m4a?deadline=1798000000',
    );
    expect(dash.preview, isFalse);
    expect(dash.headers['Referer'], 'https://www.bilibili.com/video/BV1');
    expect(dash.headers['User-Agent'], contains('Mozilla/5.0'));
    expect(
      dash.expiresAt,
      DateTime.fromMillisecondsSinceEpoch(1798000000 * 1000),
    );
    final playRequest = transport.requests.firstWhere(
      (request) => request.url.contains('/x/player/playurl'),
    );
    final query = Uri.parse(playRequest.url).queryParameters;
    expect(query['bvid'], 'BV1');
    expect(query['cid'], '1001');
    expect(query['fnval'], '4048');
    expect(query['fourk'], '1');
    expect(playRequest.headers['Cookie'], contains('buvid3=test-buvid3'));

    final durl = await source.resolvePlayback('BV3');
    expect(durl.streamUrl, 'https://upos.bilivideo.com/video-only.mp4');
    expect(durl.preview, isFalse);
    expect(durl.expiresAt, now.add(const Duration(hours: 2)));
    await source.close();
  });

  test('B 站播放解析：FLAC 优先；登录请求失败回退匿名公开流；无权限不绕过', () async {
    final flacTransport = FakeMusicFeedTransport((request) {
      if (request.url.contains('/x/player/playurl')) {
        return fakeFeedJson({
          'code': 0,
          'data': {
            'dash': {
              'flac': {
                'audio': {
                  'bandwidth': 500000,
                  'baseUrl': 'https://upos.bilivideo.com/flac.m4a',
                },
              },
              'audio': [
                {
                  'bandwidth': 192000,
                  'baseUrl': 'https://upos.bilivideo.com/aac.m4a',
                },
              ],
            },
          },
        });
      }
      return _defaultHandler(request);
    });
    final flacSource = BilibiliMusicFeedSource(
      transport: flacTransport,
      identityStore: MemoryBilibiliIdentityStore(),
    );
    final flac = await flacSource.resolvePlayback('BV1');
    expect(flac.streamUrl, 'https://upos.bilivideo.com/flac.m4a');
    await flacSource.close();

    final fallbackRequests = <MusicFeedHttpRequest>[];
    final fallbackTransport = FakeMusicFeedTransport((request) {
      fallbackRequests.add(request);
      if (request.url.contains('/x/player/playurl')) {
        if ((request.headers['Cookie'] ?? '').contains('SESSDATA')) {
          return _fixtureResponse('playurl_login_required.json');
        }
        return _fixtureResponse('playurl_dash.json');
      }
      return _defaultHandler(request);
    });
    final credential = _credential();
    final fallbackSource = BilibiliMusicFeedSource(
      transport: fallbackTransport,
      identityStore: MemoryBilibiliIdentityStore(),
      credentialProvider: () => credential.toJsonString(),
    );
    final playback = await fallbackSource.resolvePlayback('BV1');
    expect(
      playback.streamUrl,
      'https://upos.bilivideo.com/audio-high.m4a?deadline=1798000000',
    );
    final playRequests = fallbackRequests
        .where((request) => request.url.contains('/x/player/playurl'))
        .toList();
    expect(playRequests, hasLength(2));
    expect(playRequests[0].headers['Cookie'], contains('SESSDATA'));
    expect(playRequests[1].headers['Cookie'], isNot(contains('SESSDATA')));
    await fallbackSource.close();

    final deniedTransport = FakeMusicFeedTransport((request) {
      if (request.url.contains('/x/player/playurl')) {
        if ((request.headers['Cookie'] ?? '').contains('SESSDATA')) {
          return fakeFeedJson({'code': 87007, 'message': '充电专属'});
        }
        return fakeFeedJson({'code': -101, 'message': '未登录'});
      }
      return _defaultHandler(request);
    });
    final deniedSource = BilibiliMusicFeedSource(
      transport: deniedTransport,
      identityStore: MemoryBilibiliIdentityStore(),
      credentialProvider: () => credential.toJsonString(),
    );
    await expectLater(
      deniedSource.resolvePlayback('BV1'),
      throwsA(
        isA<MusicFeedException>()
            .having((error) => error.code, 'code', 'UNSUPPORTED')
            .having(
              (error) => error.message,
              'message',
              '该视频需要充电专属或大会员，暂不支持播放',
            ),
      ),
    );
    await deniedSource.close();

    final anonDenied = BilibiliMusicFeedSource(
      transport: FakeMusicFeedTransport((request) {
        if (request.url.contains('/x/player/playurl')) {
          return fakeFeedJson({'code': -101, 'message': '未登录'});
        }
        return _defaultHandler(request);
      }),
      identityStore: MemoryBilibiliIdentityStore(),
    );
    await expectLater(
      anonDenied.resolvePlayback('BV1'),
      throwsA(
        isA<MusicFeedException>()
            .having((error) => error.code, 'code', 'AUTH_REQUIRED')
            .having((error) => error.message, 'message', '请先登录 B 站账号'),
      ),
    );
    await anonDenied.close();
  });

  test('B 站推荐歌单：从音乐视频所属公开合集发现，详情分页并保留合集信息', () async {
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/x/web-interface/view') {
        if (uri.queryParameters['bvid'] == 'BV7') {
          return _fixtureResponse('season_view.json');
        }
        if (uri.queryParameters['bvid'] == 'BV1') {
          return _fixtureResponse('view.json');
        }
        return fakeFeedJson({
          'code': 0,
          'data': {
            'bvid': uri.queryParameters['bvid'],
            'aid': 200,
            'cid': 200,
            'title': '普通视频',
            'owner': {'name': '普通UP'},
            'duration': 100,
            'tid': 3,
          },
        });
      }
      if (uri.path == '/x/polymer/web-space/seasons_archives_list') {
        return _fixtureResponse('season_archives.json');
      }
      if (uri.path == '/x/web-interface/ranking/v2') {
        return fakeFeedJson({
          'code': 0,
          'data': {
            'list': [
              {
                'bvid': 'BV7',
                'aid': 107,
                'cid': 1007,
                'title': '循环歌单一',
                'pic': 'http://i5.hdslb.com/bfs/archive/g.jpg',
                'duration': 180,
                'owner': {'name': '歌单UP'},
                'stat': {'view': 5000},
              },
            ],
          },
        });
      }
      return _defaultHandler(request);
    });
    final source = BilibiliMusicFeedSource(
      transport: transport,
      identityStore: MemoryBilibiliIdentityStore(),
    );

    final page = await source.fetchPlaylists(limit: 20);
    expect(page.items, hasLength(1));
    final playlist = page.items.first;
    expect(playlist.id, '500:9001');
    expect(playlist.title, '循环歌单合集');
    expect(playlist.owner, '歌单UP');
    expect(playlist.trackCount, 2);
    expect(playlist.description, '合集简介');
    expect(playlist.coverUrl, 'https://i5.hdslb.com/bfs/archive/season.jpg');
    expect(page.hasMore, isFalse);

    final tracks = await source.fetchPlaylistTracks('500:9001', limit: 100);
    expect(tracks.items.map((item) => item.id), ['BV7', 'BV8']);
    expect(tracks.items.first.artist, '歌单UP');
    expect(tracks.hasMore, isFalse);
    expect(tracks.nextOffset, 2);
    expect(tracks.playlist?.title, '循环歌单合集');
    final archivesRequest = transport.requests.firstWhere(
      (request) =>
          request.url.contains('/x/polymer/web-space/seasons_archives_list'),
    );
    final query = Uri.parse(archivesRequest.url).queryParameters;
    expect(query['mid'], '500');
    expect(query['season_id'], '9001');
    expect(query['page_num'], '1');
    expect(query['page_size'], '30');

    final second = await source.fetchPlaylistTracks(
      '500:9001',
      offset: 1,
      limit: 1,
    );
    expect(second.items.map((item) => item.id), ['BV8']);
    expect(second.hasMore, isFalse);

    await expectLater(
      source.searchPlaylists('测试'),
      throwsA(
        isA<MusicFeedException>()
            .having((error) => error.code, 'code', 'UNSUPPORTED')
            .having((error) => error.message, 'message', 'B 站暂不支持搜索歌单'),
      ),
    );
    await expectLater(
      source.fetchPlaylistTracks('bad-id'),
      throwsA(isA<MusicFeedException>()),
    );
    await source.close();
  });

  test('B 站榜单：内置音乐区总榜与子分区榜，详情按名次切片与解析时长', () async {
    final transport = FakeMusicFeedTransport(_defaultHandler);
    final source = BilibiliMusicFeedSource(
      transport: transport,
      identityStore: MemoryBilibiliIdentityStore(),
    );

    final charts = await source.fetchCharts();
    expect(charts.items, hasLength(12));
    expect(charts.items.first.id, 'music');
    expect(charts.items.first.title, '音乐区总榜');
    expect(charts.items[1].id, 'region-28');
    expect(charts.items[1].title, '原创音乐榜');
    expect(charts.items.last.title, '音乐教学榜');

    final total = await source.fetchChartTracks('music', limit: 1);
    expect(total.items.map((item) => item.id), ['BV1']);
    expect(total.hasMore, isTrue);
    expect(total.nextOffset, 1);
    expect(total.chart?.trackCount, 2);
    expect(total.chart?.coverUrl, 'https://i0.hdslb.com/bfs/archive/a.jpg');

    final second = await source.fetchChartTracks('music', offset: 1, limit: 1);
    expect(second.items.map((item) => item.id), ['BV2']);
    expect(second.hasMore, isFalse);

    final region = await source.fetchChartTracks('region-28', limit: 100);
    expect(region.items.map((item) => item.id), ['BV5', 'BV6']);
    expect(region.items.first.artist, 'UP戊');
    expect(region.items.first.duration, const Duration(minutes: 3, seconds: 5));
    expect(
      region.items[1].duration,
      const Duration(hours: 1, minutes: 2, seconds: 3),
    );
    expect(region.items.first.coverUrl, startsWith('https://'));
    expect(region.hasMore, isFalse);
    expect(region.chart?.trackCount, 2);

    await expectLater(
      source.fetchChartTracks('unknown'),
      throwsA(
        isA<MusicFeedException>().having(
          (error) => error.code,
          'code',
          'BAD_RESPONSE',
        ),
      ),
    );
    await source.close();
  });
}
