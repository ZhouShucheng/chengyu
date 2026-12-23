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
}
