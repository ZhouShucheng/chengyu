import 'dart:io';

import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/bilibili/bilibili_credential.dart';
import 'package:chengyu_app/capabilities/platform_login/platform_login.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/bilibili/bilibili_login_provider.dart';
import 'package:chengyu_app/features/music/session/bilibili_account_library_controller.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/features/platform_login/platform_login_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_music_feed.dart';

String _fixture(String name) =>
    File('test/fixtures/music_feed/bilibili/$name').readAsStringSync();

MusicFeedHttpResponse _fixtureResponse(String name) =>
    MusicFeedHttpResponse(status: 200, body: _fixture(name));

MusicTrack _track(String id, {String title = '曲目'}) => MusicTrack(
  title: title,
  artist: 'UP主',
  source: 'B 站',
  remote: RemoteMusicInfo(id: id, sourceId: 'bilibili', streamUrl: ''),
);

Future<(PlatformLoginController, MemoryCredentialVault)> _loggedIn() async {
  final vault = MemoryCredentialVault();
  final login = PlatformLoginController(
    vault: vault,
    providers: [
      BilibiliLoginProvider(
        transport: FakeMusicFeedTransport(
          (_) => const MusicFeedHttpResponse(status: 404, body: '{}'),
        ),
      ),
    ],
  );
  await login.completeLogin(
    'bilibili',
    PlatformLoginResult(
      credential: const BilibiliCredential(
        sessData: 'sess',
        biliJct: 'csrf-token',
        mid: '1',
        nickname: 'B站用户',
      ).toJsonString(),
      profile: const PlatformAccountProfile(id: '1', nickname: 'B站用户'),
    ),
  );
  return (login, vault);
}

void main() {
  test('B 站账号库：默认收藏夹排第一、收藏与收藏夹曲目分页、元数据回写', () async {
    final (login, _) = await _loggedIn();
    addTearDown(login.dispose);
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/x/v3/fav/folder/created/list-all') {
        expect(uri.queryParameters['up_mid'], '1');
        expect(request.headers['Cookie'], contains('SESSDATA=sess'));
        return _fixtureResponse('folders.json');
      }
      if (uri.path == '/x/v3/fav/resource/list') {
        final mediaId = uri.queryParameters['media_id'];
        if (mediaId == '2002') {
          return fakeFeedJson({
            'code': 0,
            'data': {
              'info': {'id': 2002, 'title': '跑步', 'media_count': 1},
              'medias': [
                {
                  'id': 104,
                  'bvid': 'BV4',
                  'title': '跑步一',
                  'upper': {'name': 'UP丁'},
                  'duration': 150,
                },
              ],
              'has_more': false,
            },
          });
        }
        return _fixtureResponse('folder_tracks.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final library = BilibiliAccountLibraryController(
      platformLogin: login,
      transport: transport,
    );
    addTearDown(library.dispose);

    await library.refresh(includeFavorites: true);
    expect(library.status, BilibiliLibraryStatus.ready);
    expect(library.folders.map((folder) => folder.title), ['默认收藏夹', '跑步']);
    expect(library.defaultFolder?.id, '2001');
    expect(library.favoritesState.status, BilibiliTrackListStatus.ready);
    expect(library.favorites.map((track) => track.remote?.id), ['BV1', 'BV2']);
    expect(library.favoritesState.hasMore, isFalse);
    expect(library.favoritesState.nextOffset, 2);
    expect(library.favorites.first.title, '收藏一');
    expect(library.favorites.first.artist, 'UP甲');
    expect(library.favorites.first.source, 'B 站');
    expect(library.isFavorite(_track('BV1')), isTrue);
    expect(library.isFavorite(_track('BV9')), isFalse);
    expect(library.playlistById('2001')?.trackCount, 2);

    final running = library.playlistById('2002')!;
    await library.ensurePlaylistTracks(running);
    expect(library.playlistTracksState('2002').tracks.single.remote?.id, 'BV4');
    expect(library.playlistTracksState('2002').hasMore, isFalse);
    final folderRequest = transport.requests.firstWhere(
      (request) => request.url.contains('media_id=2001'),
    );
    expect(folderRequest.headers['Cookie'], contains('SESSDATA=sess'));
    expect(folderRequest.url, contains('ps=20'));
  });

  test('B 站账号库：收藏乐观更新、失败回滚、加歌单与移除、新建收藏夹', () async {
    final (login, _) = await _loggedIn();
    addTearDown(login.dispose);
    var failWrite = false;
    final writes = <MusicFeedHttpRequest>[];
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/x/v3/fav/folder/created/list-all') {
        return _fixtureResponse('folders.json');
      }
      if (uri.path == '/x/v3/fav/resource/list') {
        if (uri.queryParameters['media_id'] == '2002') {
          return fakeFeedJson({
            'code': 0,
            'data': {
              'info': {'id': 2002, 'title': '跑步', 'media_count': 0},
              'medias': <Object>[],
              'has_more': false,
            },
          });
        }
        return _fixtureResponse('folder_tracks.json');
      }
      if (uri.path == '/x/v3/fav/resource/deal') {
        writes.add(request);
        if (failWrite) {
          return fakeFeedJson({'code': -111, 'message': 'csrf 校验失败'});
        }
        expect(request.method, 'POST');
        expect(request.headers['Cookie'], contains('bili_jct=csrf-token'));
        expect(request.headers['Content-Type'], contains('form-urlencoded'));
        return fakeFeedJson({'code': 0, 'data': {}});
      }
      if (uri.path == '/x/v3/fav/folder/add') {
        writes.add(request);
        return fakeFeedJson({
          'code': 0,
          'data': {'id': 2003, 'title': '新收藏夹', 'media_count': 0},
        });
      }
      if (uri.path == '/x/web-interface/view') {
        final bvid = uri.queryParameters['bvid'] ?? '';
        final aid = switch (bvid) {
          'BV4' => 104,
          'BV5' => 105,
          'BV9' => 109,
          _ => 999,
        };
        return fakeFeedJson({
          'code': 0,
          'data': {'bvid': bvid, 'aid': aid, 'cid': aid * 10, 'title': '视频'},
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final library = BilibiliAccountLibraryController(
      platformLogin: login,
      transport: transport,
    );
    addTearDown(library.dispose);
    await library.refresh(includeFavorites: true);

    // 收藏 BV4（aid 104 来自已加载列表）
    final bv4 = _track('BV4', title: '相关四');
    expect(await library.toggleFavorite(bv4), isTrue);
    expect(library.isFavorite(bv4), isTrue);
    expect(library.favorites.first.remote?.id, 'BV4');
    var form = Uri.splitQueryString(writes.last.body!);
    expect(form['rid'], '104');
    expect(form['type'], '2');
    expect(form['add_media_ids'], '2001');
    expect(form['csrf'], 'csrf-token');

    // 取消收藏
    expect(await library.toggleFavorite(bv4), isFalse);
    form = Uri.splitQueryString(writes.last.body!);
    expect(form['del_media_ids'], '2001');
    expect(library.isFavorite(bv4), isFalse);
    expect(
      library.favorites.any((track) => track.remote?.id == 'BV4'),
      isFalse,
    );

    // 写失败回滚
    failWrite = true;
    final bv5 = _track('BV5', title: '原创一');
    await expectLater(
      library.toggleFavorite(bv5),
      throwsA(isA<MusicFeedException>()),
    );
    expect(library.isFavorite(bv5), isFalse);
    expect(library.isFavoritePending('BV5'), isFalse);
    expect(
      library.favorites.any((track) => track.remote?.id == 'BV5'),
      isFalse,
    );
    failWrite = false;

    // 加歌单 / 重复加歌单 / 移出
    final running = library.playlistById('2002')!;
    await library.loadPlaylistTracks(running, refresh: true);
    expect(await library.addToPlaylist(running, bv4), isTrue);
    expect(await library.addToPlaylist(running, bv4), isFalse);
    expect(
      library.playlistTracksState('2002').tracks.map((t) => t.remote?.id),
      ['BV4'],
    );
    expect(library.playlistById('2002')?.trackCount, 1);
    await library.removeFromPlaylist(running, bv4);
    expect(library.playlistTracksState('2002').tracks, isEmpty);
    expect(library.playlistById('2002')?.trackCount, 0);

    // 新建收藏夹
    final created = await library.createPlaylist('新收藏夹');
    expect(created.id, '2003');
    expect(created.title, '新收藏夹');
    expect(library.playlistById('2003')?.title, '新收藏夹');
    final createForm = Uri.splitQueryString(writes.last.body!);
    expect(createForm['title'], '新收藏夹');
    expect(createForm['privacy'], '0');
    expect(createForm['csrf'], 'csrf-token');

    // 退出登录清空缓存
    await login.logout('bilibili');
    expect(library.isLoggedIn, isFalse);
    expect(library.folders, isEmpty);
    expect(library.status, BilibiliLibraryStatus.idle);
  });

  test('B 站账号库：没有收藏夹时收藏自动新建默认收藏夹；收藏状态补查', () async {
    final (login, _) = await _loggedIn();
    addTearDown(login.dispose);
    final writes = <MusicFeedHttpRequest>[];
    var relationFavorite = true;
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/x/v3/fav/folder/created/list-all') {
        return fakeFeedJson({
          'code': 0,
          'data': {'count': 0, 'list': <Object>[]},
        });
      }
      if (uri.path == '/x/v3/fav/folder/add') {
        writes.add(request);
        return fakeFeedJson({
          'code': 0,
          'data': {'id': 3001, 'title': '默认收藏夹'},
        });
      }
      if (uri.path == '/x/v3/fav/resource/deal') {
        writes.add(request);
        return fakeFeedJson({'code': 0, 'data': {}});
      }
      if (uri.path == '/x/web-interface/view') {
        return fakeFeedJson({
          'code': 0,
          'data': {'bvid': 'BV9', 'aid': 109, 'cid': 1009, 'title': '新歌'},
        });
      }
      if (uri.path == '/x/web-interface/archive/relation') {
        return fakeFeedJson({
          'code': 0,
          'data': {'favorite': relationFavorite},
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final library = BilibiliAccountLibraryController(
      platformLogin: login,
      transport: transport,
    );
    addTearDown(library.dispose);
    await library.refresh(includeFavorites: true);
    expect(library.folders, isEmpty);
    expect(library.defaultFolder, isNull);
    expect(library.favoritesState.status, BilibiliTrackListStatus.ready);

    final bv9 = _track('BV9', title: '新歌');
    expect(await library.toggleFavorite(bv9), isTrue);
    expect(library.defaultFolder?.id, '3001');
    expect(library.defaultFolder?.title, '默认收藏夹');
    expect(library.favorites.map((track) => track.remote?.id), ['BV9']);
    final addFolderForm = Uri.splitQueryString(writes[0].body!);
    expect(addFolderForm['title'], '默认收藏夹');
    final dealForm = Uri.splitQueryString(writes[1].body!);
    expect(dealForm['rid'], '109');
    expect(dealForm['add_media_ids'], '3001');

    final other = _track('BV1', title: '热歌一');
    relationFavorite = true;
    await library.ensureFavoriteStatus(other);
    expect(library.isFavorite(other), isTrue);
    relationFavorite = false;
    final other2 = _track('BV2', title: '热歌二');
    await library.ensureFavoriteStatus(other2);
    expect(library.isFavorite(other2), isFalse);
  });

  test('B 站账号库：收藏夹曲目按 20 条分页追加', () async {
    final (login, _) = await _loggedIn();
    addTearDown(login.dispose);
    final firstPage = [
      for (var i = 1; i <= 20; i += 1)
        {
          'id': 100 + i,
          'bvid': 'BVP$i',
          'title': '分页$i',
          'cover': 'http://i0.hdslb.com/bfs/archive/$i.jpg',
          'upper': {'name': 'UP$i'},
          'duration': 100 + i,
        },
    ];
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/x/v3/fav/folder/created/list-all') {
        return fakeFeedJson({
          'code': 0,
          'data': {
            'count': 1,
            'list': [
              {'id': 2001, 'title': '默认收藏夹', 'media_count': 21},
            ],
          },
        });
      }
      if (uri.path == '/x/v3/fav/resource/list') {
        final page = uri.queryParameters['pn'];
        if (page == '2') {
          return fakeFeedJson({
            'code': 0,
            'data': {
              'info': {'id': 2001, 'title': '默认收藏夹', 'media_count': 21},
              'medias': [
                {
                  'id': 121,
                  'bvid': 'BVP21',
                  'title': '分页21',
                  'upper': {'name': 'UP21'},
                  'duration': 121,
                },
              ],
              'has_more': false,
            },
          });
        }
        return fakeFeedJson({
          'code': 0,
          'data': {
            'info': {'id': 2001, 'title': '默认收藏夹', 'media_count': 21},
            'medias': firstPage,
            'has_more': true,
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final library = BilibiliAccountLibraryController(
      platformLogin: login,
      transport: transport,
    );
    addTearDown(library.dispose);
    await library.refresh(includeFavorites: true);
    expect(library.favorites, hasLength(20));
    expect(library.favoritesState.hasMore, isTrue);
    expect(library.favoritesState.nextOffset, 20);

    await library.loadMoreFavorites();
    expect(library.favorites, hasLength(21));
    expect(library.favorites.last.remote?.id, 'BVP21');
    expect(library.favoritesState.hasMore, isFalse);
    expect(library.playlistById('2001')?.trackCount, 21);
    final secondPage = transport.requests.firstWhere(
      (request) => request.url.contains('pn=2'),
    );
    expect(Uri.parse(secondPage.url).queryParameters['ps'], '20');
  });
}
