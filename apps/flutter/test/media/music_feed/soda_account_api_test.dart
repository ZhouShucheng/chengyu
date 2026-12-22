import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/soda/soda_car_account.dart';

import '../../support/fake_music_feed.dart';
import '../../support/soda_account_support.dart';
import '../../support/soda_fixtures.dart';

MusicFeedHttpResponse _json(Object body, {int status = 200}) =>
    MusicFeedHttpResponse(status: status, body: jsonEncode(body));

void main() {
  test('读取我的歌单：携带车机参数与 ticket-guard 头，解析喜欢歌单并分页', () async {
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      expect(request.method, 'POST');
      expect(uri.host, 'open.douyin.com');
      expect(uri.path, '/api/luna/v1/platform/me/playlist/');
      expect(uri.queryParameters['device_id'], testSodaCarDeviceId);
      expect(uri.queryParameters['app_id'], '765213');
      expect(request.headers['access-token'], 'ticket-1');
      expect(request.headers['bd-ticket-guard-version'], '1');
      expect(request.headers['bd-ticket-guard-client-cert'], 'cert');
      expect(request.headers['bd-ticket-guard-client-data'], isNotEmpty);
      final body = jsonDecode(request.body!) as Map<String, dynamic>;
      expect(body['count'], 100);
      expect(body['item_types'], ['playlist']);
      expect(body['common_params'], {'user_id': '123456'});
      final cursor = body['cursor'];
      return MusicFeedHttpResponse(
        status: 200,
        body: loadSodaFixture(
          cursor == ''
              ? 'car_account_playlists.json'
              : 'car_account_playlists_2.json',
        ),
      );
    });
    final api = SodaCarAccountApi(
      transport: transport,
      credential: testSodaCredential(),
      now: () => testSodaAccountNow,
    );
    final first = await api.fetchMyPlaylists();
    expect(first.items.map((playlist) => playlist.id), [
      'liked-1',
      'pl-1',
      'pl-system',
    ]);
    expect(first.items.first.isLiked, isTrue);
    expect(first.items.first.isOwned, isTrue);
    expect(first.items.first.title, '我喜欢的音乐');
    expect(first.items[1].title, '通勤歌单');
    expect(first.items[1].trackCount, 2);
    expect(first.items[1].isEditable, isTrue);
    expect(first.items[2].title, '抖音收藏的音乐');
    expect(first.items[2].isEditable, isFalse);
    expect(first.items[2].isSystem, isTrue);
    expect(
      first.items[1].coverUrl,
      'https://p3-luna.douyinpic.com/img/tos-cn-v-1/pl.jpg~tplv-test-image.image',
    );
    expect(first.hasMore, isTrue);
    expect(first.nextCursor, 'p2');
    final second = await api.fetchMyPlaylists(cursor: first.nextCursor);
    expect(second.items.single.id, 'pl-2');
    expect(second.hasMore, isFalse);
  });

  test('歌单类型决定可写性：2 / 3 / 11 可编辑，1 / 4 / 10 / 未知只读', () async {
    Map<String, dynamic> row(String id, {int? type, bool omitType = false}) => {
      'playlist': {
        'base_info': {
          'id': id,
          'title': id,
          if (!omitType) 'type': type,
          'track_count': 0,
          'owner_id': 'u1',
        },
      },
    };
    final rows = [
      row('liked', type: 1),
      row('created-2', type: 2),
      row('created-3', type: 3),
      row('douyin', type: 4),
      row('system-10', type: 10),
      row('unknown-0', type: 0),
      row('unknown-none', omitType: true),
      row('created-11', type: 11),
    ];
    final api = SodaCarAccountApi(
      transport: FakeMusicFeedTransport(
        (_) => _json({
          'err_no': 0,
          'data': {'has_more': false, 'playlists': rows},
        }),
      ),
      credential: testSodaCredential(),
      now: () => testSodaAccountNow,
    );
    final page = await api.fetchMyPlaylists();
    final byId = {for (final playlist in page.items) playlist.id: playlist};
    for (final id in ['created-2', 'created-3', 'created-11']) {
      expect(byId[id]?.isEditable, isTrue, reason: id);
      expect(byId[id]?.isReadOnly, isFalse, reason: id);
    }
    for (final id in [
      'liked',
      'douyin',
      'system-10',
      'unknown-0',
      'unknown-none',
    ]) {
      expect(byId[id]?.isEditable, isFalse, reason: id);
      expect(byId[id]?.isReadOnly, isTrue, reason: id);
    }
    expect(byId['liked']?.isLiked, isTrue);
    for (final id in ['douyin', 'system-10', 'unknown-0', 'unknown-none']) {
      expect(byId[id]?.isSystem, isTrue, reason: id);
    }
  });

  test('歌单歌曲数兼容嵌套字段，缺失时保持未知而不是 0', () async {
    final api = SodaCarAccountApi(
      transport: FakeMusicFeedTransport(
        (_) => _json({
          'err_no': 0,
          'data': {
            'has_more': false,
            'playlists': [
              {
                'playlist': {
                  'base_info': {
                    'id': 'nested',
                    'title': '嵌套计数',
                    'type': 2,
                    'owner_id': 'u1',
                    'resource_cnt': {'track_cnt': 7},
                  },
                },
              },
              {
                'playlist': {
                  'base_info': {
                    'id': 'stats',
                    'title': '统计计数',
                    'type': 2,
                    'owner_id': 'u1',
                  },
                  'stats_info': {'count_tracks': 5},
                },
              },
              {
                'playlist': {
                  'base_info': {
                    'id': 'missing',
                    'title': '缺少计数',
                    'type': 2,
                    'owner_id': 'u1',
                  },
                },
              },
              {
                'playlist': {
                  'base_info': {
                    'id': 'zero',
                    'title': '空歌单',
                    'type': 2,
                    'owner_id': 'u1',
                    'track_count': 0,
                  },
                },
              },
            ],
          },
        }),
      ),
      credential: testSodaCredential(),
      now: () => testSodaAccountNow,
    );
    final page = await api.fetchMyPlaylists();
    final byId = {for (final playlist in page.items) playlist.id: playlist};
    expect(byId['nested']?.trackCount, 7);
    expect(byId['stats']?.trackCount, 5);
    expect(byId['missing']?.trackCount, isNull);
    expect(byId['zero']?.trackCount, 0);
  });

  test('读取收藏歌单：解析 mixed_collections 并跳过专辑', () async {
    final transport = FakeMusicFeedTransport((request) {
      final body = jsonDecode(request.body!) as Map<String, dynamic>;
      expect(body['item_types'], ['playlist']);
      return _json(jsonDecode(loadSodaFixture('car_account_collected.json')));
    });
    final api = SodaCarAccountApi(
      transport: transport,
      credential: testSodaCredential(),
      now: () => testSodaAccountNow,
    );
    final page = await api.fetchCollectedPlaylists();
    expect(page.items, hasLength(1));
    final playlist = page.items.single;
    expect(playlist.id, 'pl-col');
    expect(playlist.title, '收藏歌单');
    expect(playlist.isOwned, isFalse);
    expect(playlist.isLiked, isFalse);
    expect(playlist.ownerId, 'other');
  });

  test('读取歌单曲目：使用公开 client_token、解析 media_entities、收藏状态与游标分页', () async {
    var tokenRequests = 0;
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.host == 'open.qishui.com' &&
          uri.path == '/api/luna/v1/platform/client/token/get/') {
        tokenRequests += 1;
        expect(request.method, 'GET');
        expect(uri.queryParameters['trigger_type'], 'cold_start');
        expect(uri.queryParameters['device_id'], testSodaCarDeviceId);
        return _json({'client_token': 'client-token-1'});
      }
      expect(request.method, 'POST');
      expect(uri.host, 'open.douyin.com');
      expect(uri.path, '/api/luna/v1/platform/playlist/detail/');
      expect(uri.queryParameters['device_id'], testSodaCarDeviceId);
      expect(request.headers['access-token'], 'client-token-1');
      expect(request.headers.containsKey('bd-ticket-guard-version'), isFalse);
      final body = jsonDecode(request.body!) as Map<String, dynamic>;
      expect(body['playlist_id'], 'pl-1');
      expect(body['owner_id'], 'u1');
      expect(body['type'], isNull);
      expect(body['common_params'], {'user_id': '123456'});
      final cursor = body['cursor'];
      return _json(
        jsonDecode(
          loadSodaFixture(
            cursor == '0'
                ? 'car_account_playlist_detail.json'
                : 'car_account_playlist_detail_2.json',
          ),
        ),
      );
    });
    final api = SodaCarAccountApi(
      transport: transport,
      credential: testSodaCredential(),
      now: () => testSodaAccountNow,
    );
    const playlist = SodaAccountPlaylist(
      id: 'pl-1',
      title: '通勤歌单',
      ownerId: 'u1',
      trackCount: 2,
    );
    final first = await api.fetchPlaylistTracks(playlist);
    expect(first.tracks.map((track) => track.id), ['1001', '1002']);
    expect(first.tracks.first.title, '歌单一');
    expect(first.tracks.first.artist, '歌手甲');
    expect(first.tracks.first.album, '专辑一');
    expect(first.tracks.first.collected, isTrue);
    expect(first.tracks.last.collected, isFalse);
    expect(first.hasMore, isTrue);
    expect(first.nextCursor, 'c2');
    expect(first.playlist?.title, '通勤歌单');
    final second = await api.fetchPlaylistTracks(
      playlist,
      cursor: first.nextCursor,
    );
    expect(second.tracks.single.id, '1003');
    expect(second.hasMore, isFalse);
    expect(tokenRequests, 1);
  });

  test('喜欢歌单首屏使用空游标、公开 client_token 并默认标记为已收藏', () async {
    var tokenRequests = 0;
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.host == 'open.qishui.com' &&
          uri.path == '/api/luna/v1/platform/client/token/get/') {
        tokenRequests += 1;
        return _json({
          'data': {'client_token': 'client-token-liked'},
        });
      }
      expect(uri.host, 'open.douyin.com');
      expect(uri.path, '/api/luna/v1/platform/playlist/detail/');
      expect(request.headers['access-token'], 'client-token-liked');
      expect(
        request.headers.containsKey('bd-ticket-guard-client-cert'),
        isFalse,
      );
      final body = jsonDecode(request.body!) as Map<String, dynamic>;
      expect(body['type'], 1);
      expect(body['playlist_id'], 'liked-1');
      expect(body['owner_id'], 'u1');
      expect(body['cursor'], '');
      expect(body['common_params'], {'user_id': '123456'});
      return _json(jsonDecode(loadSodaFixture('car_account_liked.json')));
    });
    final api = SodaCarAccountApi(
      transport: transport,
      credential: testSodaCredential(),
      now: () => testSodaAccountNow,
    );
    const liked = SodaAccountPlaylist(
      id: 'liked-1',
      title: '我喜欢的音乐',
      ownerId: 'u1',
      isLiked: true,
    );
    final page = await api.fetchPlaylistTracks(liked);
    expect(page.tracks.map((track) => track.id), ['2001', '2002']);
    expect(page.tracks.every((track) => track.collected), isTrue);
    expect(tokenRequests, 1);
  });

  test('歌单曲目公开令牌过期 28001008 时刷新一次并重试', () async {
    var tokenCalls = 0;
    var detailCalls = 0;
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.host == 'open.qishui.com' &&
          uri.path == '/api/luna/v1/platform/client/token/get/') {
        tokenCalls += 1;
        return _json({'client_token': 'token-$tokenCalls'});
      }
      detailCalls += 1;
      expect(request.headers['access-token'], 'token-$detailCalls');
      if (detailCalls == 1) {
        return _json({'err_no': 28001008, 'err_msg': 'client token expired'});
      }
      return _json(jsonDecode(loadSodaFixture('car_account_liked.json')));
    });
    final api = SodaCarAccountApi(
      transport: transport,
      credential: testSodaCredential(),
      now: () => testSodaAccountNow,
    );
    const liked = SodaAccountPlaylist(
      id: 'liked-1',
      title: '我喜欢的音乐',
      ownerId: 'u1',
      isLiked: true,
    );
    final page = await api.fetchPlaylistTracks(liked);
    expect(page.tracks.map((track) => track.id), ['2001', '2002']);
    expect(tokenCalls, 2);
    expect(detailCalls, 2);
  });

  test('歌单曲目公开令牌重试后仍失败映射为暂时不可用，不误报登录失效', () async {
    var detailCalls = 0;
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.host == 'open.qishui.com' &&
          uri.path == '/api/luna/v1/platform/client/token/get/') {
        return _json({'client_token': 'token'});
      }
      detailCalls += 1;
      return _json({'err_no': 28001008, 'err_msg': 'expired'});
    });
    final api = SodaCarAccountApi(
      transport: transport,
      credential: testSodaCredential(),
      now: () => testSodaAccountNow,
    );
    const liked = SodaAccountPlaylist(
      id: 'liked-1',
      title: '我喜欢的音乐',
      ownerId: 'u1',
      isLiked: true,
    );
    await expectLater(
      api.fetchPlaylistTracks(liked),
      throwsA(
        isA<MusicFeedException>().having(
          (error) => error.code,
          'code',
          'UPSTREAM',
        ),
      ),
    );
    expect(detailCalls, 2);
  });

  test('收藏、取消收藏、加入歌单与移出歌单请求结构正确', () async {
    final requests = <MusicFeedHttpRequest>[];
    final transport = FakeMusicFeedTransport((request) {
      requests.add(request);
      // 写操作成功时平台可能不返回 data。
      return _json({'err_no': 0});
    });
    final api = SodaCarAccountApi(
      transport: transport,
      credential: testSodaCredential(),
      now: () => testSodaAccountNow,
    );
    await api.collectTrack('1001');
    await api.uncollectTrack('1001');
    await api.addTrackToPlaylist('pl-1', '1001');
    await api.removeTrackFromPlaylist('pl-1', '1001');

    expect(requests, hasLength(4));
    Map<String, dynamic> bodyAt(int index) =>
        jsonDecode(requests[index].body!) as Map<String, dynamic>;
    expect(
      Uri.parse(requests[0].url).path,
      '/api/luna/v1/platform/media/collect/',
    );
    expect(bodyAt(0)['media'], [
      {'id': '1001', 'type': 'track'},
    ]);
    expect(bodyAt(0)['collect_action'], 1);
    expect(
      Uri.parse(requests[1].url).path,
      '/api/luna/v1/platform/media/cancel/collect/',
    );
    expect(bodyAt(1)['media'], [
      {'id': '1001', 'type': 'track'},
    ]);
    expect(
      Uri.parse(requests[2].url).path,
      '/api/luna/v1/platform/playlist/append/',
    );
    expect(bodyAt(2)['playlist_id'], 'pl-1');
    expect(bodyAt(2)['media'], [
      {'id': '1001', 'type': 'track'},
    ]);
    expect(bodyAt(2)['common_params'], {'user_id': '123456'});
    expect(
      Uri.parse(requests[3].url).path,
      '/api/luna/v1/platform/playlist/delete/',
    );
    expect(bodyAt(3)['playlist_id'], 'pl-1');
  });

  test('登录失效与不支持的平台错误映射为明确错误码', () async {
    final authApi = SodaCarAccountApi(
      transport: FakeMusicFeedTransport(
        (_) => _json({'err_no': 28001003, 'err_msg': 'access_token无效'}),
      ),
      credential: testSodaCredential(),
      now: () => testSodaAccountNow,
    );
    await expectLater(
      authApi.fetchMyPlaylists(),
      throwsA(
        isA<MusicFeedException>().having(
          (error) => error.code,
          'code',
          'AUTH_EXPIRED',
        ),
      ),
    );
    final unsupportedApi = SodaCarAccountApi(
      transport: FakeMusicFeedTransport(
        (_) => _json({'err_no': 28035006, 'err_msg': '应用不支持'}),
      ),
      credential: testSodaCredential(),
      now: () => testSodaAccountNow,
    );
    await expectLater(
      unsupportedApi.addTrackToPlaylist('pl-1', '1001'),
      throwsA(
        isA<MusicFeedException>().having(
          (error) => error.code,
          'code',
          'UNSUPPORTED',
        ),
      ),
    );
  });
}
