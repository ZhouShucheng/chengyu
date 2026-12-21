import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/features/music/session/soda_account_library_controller.dart';

import '../support/fake_music_feed.dart';
import '../support/soda_account_support.dart';
import '../support/soda_fixtures.dart';

MusicFeedHttpResponse _json(Object body, {int status = 200}) =>
    MusicFeedHttpResponse(status: status, body: jsonEncode(body));

MusicTrack _sodaTrack(String id, {bool collected = false}) => MusicTrack(
  title: '曲目$id',
  artist: '歌手',
  source: '汽水音乐',
  remote: RemoteMusicInfo(
    id: id,
    sourceId: 'soda',
    streamUrl: '',
    collected: collected,
  ),
);

FakeMusicFeedTransport _accountTransport({
  void Function(String path, Map<String, dynamic> body)? onRequest,
}) => FakeMusicFeedTransport((request) {
  final path = Uri.parse(request.url).path;
  final body = (jsonDecode(request.body!) as Map<String, dynamic>)
    ..remove('common_params');
  onRequest?.call(path, body);
  if (path.endsWith('/me/playlist/')) {
    return _json(
      jsonDecode(
        loadSodaFixture(
          body['cursor'] == ''
              ? 'car_account_playlists.json'
              : 'car_account_playlists_2.json',
        ),
      ),
    );
  }
  if (path.endsWith('/me/collection/mixed/')) {
    return _json(jsonDecode(loadSodaFixture('car_account_collected.json')));
  }
  if (path.endsWith('/playlist/detail/')) {
    if (body['type'] == 1) {
      return _json(jsonDecode(loadSodaFixture('car_account_liked.json')));
    }
    return _json(
      jsonDecode(
        loadSodaFixture(
          body['cursor'] == '0'
              ? 'car_account_playlist_detail.json'
              : 'car_account_playlist_detail_2.json',
        ),
      ),
    );
  }
  if (path.endsWith('/playlist/create/')) {
    return _json(jsonDecode(loadSodaFixture('car_account_create.json')));
  }
  return _json({'err_no': 0, 'data': <String, dynamic>{}});
});

void main() {
  test('登录后加载官方歌单与收藏歌单，喜欢歌单单独标记并懒加载收藏歌曲', () async {
    final login = await loggedInSodaLoginController();
    addTearDown(login.dispose);
    final transport = _accountTransport();
    final library = SodaAccountLibraryController(
      platformLogin: login,
      transport: transport,
      now: () => testSodaAccountNow,
    );
    addTearDown(library.dispose);

    await library.ensureLoaded();
    expect(library.status, SodaLibraryStatus.ready);
    expect(library.playlists.map((playlist) => playlist.id), [
      'liked-1',
      'pl-1',
      'pl-2',
    ]);
    expect(library.likedPlaylist?.id, 'liked-1');
    expect(library.editablePlaylists.map((playlist) => playlist.id), [
      'pl-1',
      'pl-2',
    ]);
    expect(library.collectedPlaylists.single.id, 'pl-col');
    expect(library.favorites, isEmpty);

    await library.ensureFavoritesLoaded();
    expect(library.favorites.map((track) => track.remote?.id), [
      '2001',
      '2002',
    ]);
    expect(
      library.favorites.every((track) => track.remote?.collected == true),
      isTrue,
    );
    expect(library.isFavorite(_sodaTrack('2001')), isTrue);
  });

  test('收藏 / 取消收藏直接调用官方接口并更新列表，失败回滚状态', () async {
    final login = await loggedInSodaLoginController();
    addTearDown(login.dispose);
    final requests = <String>[];
    final transport = _accountTransport(
      onRequest: (path, body) => requests.add('$path:${jsonEncode(body)}'),
    );
    final library = SodaAccountLibraryController(
      platformLogin: login,
      transport: transport,
      now: () => testSodaAccountNow,
    );
    addTearDown(library.dispose);
    await library.ensureFavoritesLoaded();
    final track = _sodaTrack('1001');
    expect(library.isFavorite(track), isFalse);

    expect(await library.toggleFavorite(track), isTrue);
    expect(library.isFavorite(track), isTrue);
    expect(
      requests.any(
        (request) =>
            request.contains('/media/collect/') &&
            request.contains('"id":"1001"'),
      ),
      isTrue,
    );
    expect(library.favorites.first.remote?.id, '1001');

    expect(await library.toggleFavorite(track), isFalse);
    expect(library.isFavorite(track), isFalse);
    expect(
      requests.any((request) => request.contains('/media/cancel/collect/')),
      isTrue,
    );
    expect(library.favorites.any((item) => item.remote?.id == '1001'), isFalse);

    transport.handler = (_) =>
        _json({'err_no': 28001003, 'err_msg': 'access_token无效'});
    await expectLater(
      library.toggleFavorite(track),
      throwsA(isA<MusicFeedException>()),
    );
    expect(library.isFavorite(track), isFalse);
  });

  test('新建歌单、加入歌单、移出自建歌单并更新数量与缓存', () async {
    final login = await loggedInSodaLoginController();
    addTearDown(login.dispose);
    final requests = <String>[];
    final transport = _accountTransport(
      onRequest: (path, body) => requests.add('$path:${jsonEncode(body)}'),
    );
    final library = SodaAccountLibraryController(
      platformLogin: login,
      transport: transport,
      now: () => testSodaAccountNow,
    );
    addTearDown(library.dispose);
    await library.ensureLoaded();

    final created = await library.createPlaylist('新歌单');
    expect(created.id, 'pl-new');
    expect(library.playlistById('pl-new')?.title, '新歌单');
    expect(
      requests.any((request) => request.contains('/playlist/create/')),
      isTrue,
    );

    final own = library.playlistById('pl-1')!;
    await library.ensurePlaylistTracks(own);
    expect(library.playlistTracksState('pl-1').tracks, hasLength(2));
    final track = _sodaTrack('1003');
    expect(await library.addToPlaylist(own, track), isTrue);
    expect(library.playlistById('pl-1')?.trackCount, 3);
    expect(library.playlistTracksState('pl-1').tracks, hasLength(3));
    expect(
      requests.any(
        (request) =>
            request.contains('/playlist/append/') &&
            request.contains('"playlist_id":"pl-1"'),
      ),
      isTrue,
    );

    await library.removeFromPlaylist(own, track);
    expect(library.playlistById('pl-1')?.trackCount, 2);
    expect(library.playlistTracksState('pl-1').tracks, hasLength(2));
    expect(
      requests.any((request) => request.contains('/playlist/delete/')),
      isTrue,
    );
  });

  test('退出登录立即清空账号数据，未登录时操作提示登录', () async {
    final login = await loggedInSodaLoginController();
    addTearDown(login.dispose);
    final library = SodaAccountLibraryController(
      platformLogin: login,
      transport: _accountTransport(),
      now: () => testSodaAccountNow,
    );
    addTearDown(library.dispose);
    await library.ensureLoaded();
    expect(library.playlists, isNotEmpty);

    await login.logout('soda');
    expect(library.isLoggedIn, isFalse);
    expect(library.playlists, isEmpty);
    expect(library.collectedPlaylists, isEmpty);
    expect(library.status, SodaLibraryStatus.idle);

    await expectLater(
      library.toggleFavorite(_sodaTrack('1001')),
      throwsA(
        isA<MusicFeedException>().having(
          (error) => error.code,
          'code',
          'AUTH_EXPIRED',
        ),
      ),
    );
  });
}
