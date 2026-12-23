import 'dart:convert';
import 'dart:io';

import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_music_feed.dart';

String _fixture(String name) =>
    File('test/fixtures/music_feed/$name').readAsStringSync();

MusicFeedHttpResponse _fixtureResponse(String name) =>
    MusicFeedHttpResponse(status: 200, body: _fixture(name));

void main() {
  test('汽水推荐歌单：发现页歌单块解析封面 / 歌曲数，详情按游标翻页', () async {
    final transport = FakeMusicFeedTransport((request) {
      if (request.url.contains('/discover/mix')) {
        return _fixtureResponse('soda/discover_mix.json');
      }
      if (request.url.contains('/playlist/detail')) {
        return _fixtureResponse('soda/playlist_pl1.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = SodaMusicFeedSource(
      transport: transport,
      identityStore: MemorySodaIdentityStore(),
    );
    addTearDown(source.close);

    final page = await source.fetchPlaylists(limit: 20);
    expect(page.items.map((item) => item.id), ['pl1', 'pl2']);
    expect(page.items.first.title, '每日推荐歌单');
    expect(page.hasMore, isTrue);

    final tracks = await source.fetchPlaylistTracks('pl1', limit: 100);
    expect(tracks.items.length, 2);
    expect(tracks.items.first.title, '推荐一');
    expect(tracks.playlist?.title, '每日推荐歌单');
    expect(tracks.hasMore, isFalse);
  });

  test('QQ 推荐歌单：歌单广场列表 + 详情 dirinfo 补歌曲数与封面', () async {
    final transport = FakeMusicFeedTransport((request) {
      final body = request.body == null
          ? const <String, dynamic>{}
          : jsonDecode(request.body!) as Map<String, dynamic>;
      final block = body['req_0'] as Map<String, dynamic>? ?? const {};
      final module = block['module'] as String? ?? '';
      if (module == 'music.playlist.PlaylistSquare') {
        return _fixtureResponse('qq/recommend_playlists.json');
      }
      if (module == 'music.srfDissInfo.aiDissInfo') {
        return _fixtureResponse('qq/playlist_1001.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = QqMusicFeedSource(
      transport: transport,
      identityStore: MemoryQqIdentityStore(),
    );
    addTearDown(source.close);

    final page = await source.fetchPlaylists(limit: 20);
    expect(page.items.map((item) => item.id), ['1001', '1002']);
    expect(page.items.first.coverUrl, isNull);
    expect(page.hasMore, isFalse);

    final tracks = await source.fetchPlaylistTracks('1001', limit: 100);
    expect(tracks.items.length, 2);
    expect(tracks.playlist?.trackCount, 2);
    expect(tracks.playlist?.title, '推荐歌单一');
    expect(tracks.hasMore, isFalse);
  });

  test('QQ 推荐歌单列表：basic.cover 对象取 medium_url 并升级 HTTPS，带歌曲数与作者', () async {
    final transport = FakeMusicFeedTransport((request) {
      final body = request.body == null
          ? const <String, dynamic>{}
          : jsonDecode(request.body!) as Map<String, dynamic>;
      final block = body['req_0'] as Map<String, dynamic>? ?? const {};
      if (block['module'] == 'music.playlist.PlaylistSquare') {
        return fakeFeedJson({
          'code': 0,
          'req_0': {
            'code': 0,
            'data': {
              'List': [
                {
                  'Playlist': {
                    'basic': {
                      'tid': 8967478774,
                      'title': '抖音热歌',
                      'song_cnt': 1126,
                      'creator': {'nick': '歌单作者'},
                      'cover': {
                        'small_url': 'http://qpic.y.qq.com/music_cover/a/300',
                        'medium_url': 'http://qpic.y.qq.com/music_cover/a/600',
                        'big_url': 'http://qpic.y.qq.com/music_cover/a/600',
                      },
                    },
                  },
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

    final page = await source.fetchPlaylists(limit: 20);
    final item = page.items.single;
    expect(item.coverUrl, 'https://qpic.y.qq.com/music_cover/a/600');
    expect(item.trackCount, 1126);
    expect(item.owner, '歌单作者');
    expect(item.coverHeaders['Referer'], 'https://y.qq.com/');
    expect(page.hasMore, isFalse);
  });

  test('网易云推荐歌单：personalized 列表支持 offset，详情按 trackIds 分批取歌', () async {
    final transport = FakeMusicFeedTransport((request) {
      if (request.url.contains('/personalized/playlist')) {
        return fakeFeedJson({
          'code': 200,
          'result': [
            {
              'id': 11,
              'name': '推荐歌单一',
              'picUrl': 'https://p1.music.126.net/a==/1.jpg',
              'playCount': 45841932,
              'trackNumber': 30,
            },
            {
              'id': 12,
              'name': '推荐歌单二',
              'picUrl': 'https://p1.music.126.net/b==/2.jpg',
              'playCount': 1200,
              'trackNumber': 12,
            },
          ],
        });
      }
      if (request.url.contains('/api/v6/playlist/detail')) {
        return fakeFeedJson({
          'code': 200,
          'playlist': {
            'id': 11,
            'name': '推荐歌单一',
            'coverImgUrl': 'https://p1.music.126.net/a==/1.jpg',
            'trackCount': 3,
            'creator': {'nickname': '维护者'},
            'description': '歌单简介',
            'trackIds': [
              {'id': 1},
              {'id': 2},
              {'id': 3},
            ],
          },
        });
      }
      if (request.url.contains('/api/v3/song/detail')) {
        return fakeFeedJson({
          'code': 200,
          'songs': [
            {
              'id': 1,
              'name': '第一首',
              'ar': [
                {'name': '歌手甲'},
              ],
              'al': {'name': '专辑一'},
              'dt': 200000,
              'fee': 0,
            },
            {
              'id': 2,
              'name': '第二首',
              'ar': [
                {'name': '歌手乙'},
              ],
              'al': {'name': '专辑二'},
              'dt': 180000,
              'fee': 0,
            },
            {
              'id': 3,
              'name': '第三首',
              'ar': [
                {'name': '歌手丙'},
              ],
              'al': {'name': '专辑三'},
              'dt': 160000,
              'fee': 0,
            },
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

    final page = await source.fetchPlaylists(offset: 20, limit: 20);
    expect(page.items.map((item) => item.id), ['11', '12']);
    expect(page.items.first.trackCount, 30);
    expect(page.items.first.playCount, 45841932);
    expect(transport.requests.first.url, contains('offset=20'));

    final tracks = await source.fetchPlaylistTracks('11', offset: 0, limit: 2);
    expect(tracks.items.map((item) => item.title), ['第一首', '第二首']);
    expect(tracks.hasMore, isTrue);
    expect(tracks.nextOffset, 2);
    expect(tracks.playlist?.owner, '维护者');
    expect(tracks.playlist?.description, '歌单简介');

    final next = await source.fetchPlaylistTracks('11', offset: 2, limit: 2);
    expect(next.items.map((item) => item.title), ['第三首']);
    expect(next.hasMore, isFalse);
  });

  test('汽水歌单搜索：q 与 cursor 翻页，解析歌单封面 / 歌曲数', () async {
    final transport = FakeMusicFeedTransport((request) {
      if (request.url.contains('/search/playlist')) {
        return fakeFeedJson({
          'status_code': 0,
          'result_groups': [
            {
              'has_more': true,
              'next_cursor': '20',
              'data': [
                {
                  'entity': {
                    'playlist': {
                      'id': 'sp1',
                      'title': '周杰伦歌曲合集精选',
                      'desc': '歌单简介',
                      'count_tracks': 262,
                      'url_cover': {
                        'uri': 'tos-cn-i-b829550vbb/cover',
                        'urls': ['https://p3-luna.douyinpic.com/img/'],
                        'template_prefix': 'tplv-b829550vbb',
                      },
                    },
                  },
                },
                {
                  'entity': {
                    'playlist': {
                      'id': 'sp2',
                      'title': '另一个歌单',
                      'count_tracks': 20,
                    },
                  },
                },
              ],
            },
          ],
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = SodaMusicFeedSource(
      transport: transport,
      identityStore: MemorySodaIdentityStore(),
    );
    addTearDown(source.close);

    final page = await source.searchPlaylists('周杰伦', cursor: '0');
    expect(page.items.map((item) => item.id), ['sp1', 'sp2']);
    expect(page.items.first.title, '周杰伦歌曲合集精选');
    expect(page.items.first.trackCount, 262);
    expect(
      page.items.first.coverUrl,
      'https://p3-luna.douyinpic.com/img/'
      'tos-cn-i-b829550vbb/cover~tplv-b829550vbb-image.image',
    );
    expect(page.items.first.description, '歌单简介');
    expect(page.hasMore, isTrue);
    expect(page.nextCursor, '20');
    expect(page.nextOffset, 2);
    final uri = Uri.parse(transport.requests.single.url);
    expect(uri.queryParameters['q'], '周杰伦');
    expect(uri.queryParameters['cursor'], '0');
    expect(uri.queryParameters['aid'], '386088');
    expect(uri.queryParameters['device_platform'], 'web');
    expect(uri.queryParameters['channel'], 'pc_web');
  });

  test('QQ 歌单搜索：搜索专用 PC 端 comm、剥离高亮标签与翻页页号', () async {
    final transport = FakeMusicFeedTransport((request) {
      final body = jsonDecode(request.body!) as Map<String, dynamic>;
      final block = body['req_0'] as Map<String, dynamic>;
      final param = block['param'] as Map<String, dynamic>;
      if (block['module'] == 'music.search.SearchCgiService' &&
          block['method'] == 'DoSearchForQQMusicDesktop') {
        expect(param['query'], '周杰伦');
        expect(param['search_type'], 3);
        expect(param['page_num'], 2);
        expect(param['num_per_page'], 20);
        expect(param['remoteplace'], 'sizer.newclient.playlist');
        final comm = body['comm'] as Map<String, dynamic>;
        expect(comm['ct'], '19');
        expect(comm['cv'], '2276');
        expect(comm['tmeAppID'], 'qqmusic');
        return fakeFeedJson({
          'code': 0,
          'req_0': {
            'code': 0,
            'data': {
              'body': {
                'songlist': {
                  'list': [
                    {
                      'dissid': '7039749142',
                      'dissname': '百听不厌的<em>周杰伦</em>',
                      'imgurl': 'http://qpic.y.qq.com/music_cover/a/300?n=1',
                      'song_count': 99,
                      'listennum': 422810146,
                      'creator': {'name': '今晚月色很美'},
                      'introduction': '介绍',
                    },
                    {
                      'dissid': '7039749143',
                      'dissname': '另一个歌单',
                      'imgurl': 'https://qpic.y.qq.com/music_cover/b/600',
                      'song_count': 20,
                      'listennum': 1200,
                      'creator': {'name': '作者'},
                    },
                  ],
                },
              },
              'meta': {'estimate_sum': 299},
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

    final page = await source.searchPlaylists(
      '周杰伦',
      offset: 20,
      limit: 20,
      cursor: '2',
    );
    expect(page.items.length, 2);
    final first = page.items.first;
    expect(first.id, '7039749142');
    expect(first.title, '百听不厌的周杰伦');
    expect(first.coverUrl, 'https://qpic.y.qq.com/music_cover/a/300?n=1');
    expect(first.coverHeaders['Referer'], 'https://y.qq.com/');
    expect(first.trackCount, 99);
    expect(first.playCount, 422810146);
    expect(first.owner, '今晚月色很美');
    expect(first.description, '介绍');
    expect(page.hasMore, isTrue);
    expect(page.nextCursor, '3');
    expect(page.nextOffset, 22);
  });

  test('网易云歌单搜索：type=1000 匿名搜索，解析封面 / 播放量 / 总数翻页', () async {
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/api/search/get/web') {
        expect(uri.queryParameters['s'], '周杰伦');
        expect(uri.queryParameters['type'], '1000');
        expect(uri.queryParameters['limit'], '20');
        expect(uri.queryParameters['offset'], '0');
        expect(uri.queryParameters['total'], 'true');
        return fakeFeedJson({
          'code': 200,
          'result': {
            'playlistCount': 459,
            'playlists': [
              {
                'id': 6792103822,
                'name': '周杰伦精选',
                'coverImgUrl': 'http://p1.music.126.net/a==/1.jpg',
                'trackCount': 25,
                'playCount': 1234567,
                'creator': {'nickname': '维护者'},
                'description': '简介',
              },
            ],
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = NeteaseMusicFeedSource(
      transport: transport,
      identityStore: MemoryNeteaseIdentityStore(),
    );
    addTearDown(source.close);

    final page = await source.searchPlaylists('周杰伦');
    final item = page.items.single;
    expect(item.id, '6792103822');
    expect(item.title, '周杰伦精选');
    expect(item.coverUrl, 'https://p1.music.126.net/a==/1.jpg');
    expect(item.coverHeaders['User-Agent'], contains('Mozilla'));
    expect(item.trackCount, 25);
    expect(item.playCount, 1234567);
    expect(item.owner, '维护者');
    expect(item.description, '简介');
    expect(page.hasMore, isTrue);
    expect(page.nextOffset, 1);
  });
}
