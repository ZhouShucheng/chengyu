import 'dart:async';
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
  MusicFeedHttpResponse? Function(String path, Map<String, dynamic> body)?
  respond,
}) => FakeMusicFeedTransport((request) {
  final uri = Uri.parse(request.url);
  final path = uri.path;
  if (uri.host == 'open.qishui.com' &&
      path == '/api/luna/v1/platform/client/token/get/') {
    return _json({'client_token': 'client-token'});
  }
  final body = (jsonDecode(request.body!) as Map<String, dynamic>)
    ..remove('common_params');
  onRequest?.call(path, body);
  final custom = respond?.call(path, body);
  if (custom != null) return custom;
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
  return _json({'err_no': 0});
});

class _DelayedMyPlaylistsTransport implements MusicFeedTransport {
  _DelayedMyPlaylistsTransport(this.inner);

  final FakeMusicFeedTransport inner;
  final Completer<void> gate = Completer<void>();

  @override
  Future<MusicFeedHttpResponse> send(MusicFeedHttpRequest request) async {
    if (Uri.parse(request.url).path.endsWith('/me/playlist/')) {
      await gate.future;
    }
    return inner.send(request);
  }

  @override
  Future<void> close() async {}
}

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
      'pl-system',
      'pl-2',
    ]);
    expect(library.likedPlaylist?.id, 'liked-1');
    expect(library.editablePlaylists.map((playlist) => playlist.id), [
      'pl-1',
      'pl-2',
    ]);
    expect(library.systemPlaylists.map((playlist) => playlist.id), [
      'pl-system',
    ]);
    expect(library.playlistById('pl-system')?.isReadOnly, isTrue);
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

  test('加入歌单、移出自建歌单并更新数量与缓存', () async {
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

  test('系统歌单只读：不可加入或移除歌曲，也不会发写请求', () async {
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
    final system = library.playlistById('pl-system')!;
    expect(system.isSystem, isTrue);
    expect(library.editablePlaylists, isNot(contains(system)));
    final track = _sodaTrack('1001');

    await expectLater(
      library.addToPlaylist(system, track),
      throwsA(
        isA<MusicFeedException>().having(
          (error) => error.code,
          'code',
          'UNSUPPORTED',
        ),
      ),
    );
    await expectLater(
      library.removeFromPlaylist(system, track),
      throwsA(
        isA<MusicFeedException>().having(
          (error) => error.code,
          'code',
          'UNSUPPORTED',
        ),
      ),
    );
    expect(
      requests.where(
        (request) =>
            request.contains('/playlist/append/') ||
            request.contains('/playlist/delete/'),
      ),
      isEmpty,
    );
  });

  test('写操作登录失效时不自动换票重放', () async {
    final loginRequests = <String>[];
    final loginTransport = FakeMusicFeedTransport((request) {
      loginRequests.add(request.url);
      return _json({'err_no': 0, 'data': {}});
    });
    final login = await loggedInSodaLoginController(transport: loginTransport);
    addTearDown(login.dispose);
    var collectCalls = 0;
    final transport = _accountTransport(
      respond: (path, body) {
        if (path.endsWith('/media/collect/')) {
          collectCalls += 1;
          return _json({'err_no': 28001003, 'err_msg': 'access_token无效'});
        }
        return null;
      },
    );
    final library = SodaAccountLibraryController(
      platformLogin: login,
      transport: transport,
      now: () => testSodaAccountNow,
    );
    addTearDown(library.dispose);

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
    expect(collectCalls, 1);
    expect(loginRequests, isEmpty);
    expect(library.isFavorite(_sodaTrack('1001')), isFalse);
  });

  test('收藏接口无 data 时仍成功，未加载收藏列表也能看到新收藏歌曲', () async {
    final login = await loggedInSodaLoginController();
    addTearDown(login.dispose);
    final library = SodaAccountLibraryController(
      platformLogin: login,
      transport: _accountTransport(),
      now: () => testSodaAccountNow,
    );
    addTearDown(library.dispose);
    final track = _sodaTrack('9999');
    expect(await library.toggleFavorite(track), isTrue);
    expect(library.isFavorite(track), isTrue);

    await library.ensureFavoritesLoaded();
    expect(library.favoritesState.status, SodaTrackListStatus.ready);
    expect(library.favorites.first.remote?.id, '9999');
    expect(
      library.favorites.map((item) => item.remote?.id),
      containsAll(['9999', '2001', '2002']),
    );

    expect(await library.toggleFavorite(track), isFalse);
    expect(
      library.favorites.map((item) => item.remote?.id),
      isNot(contains('9999')),
    );
  });

  test('收藏列表加载失败后不自动重试，显式刷新可恢复', () async {
    final login = await loggedInSodaLoginController();
    addTearDown(login.dispose);
    var detailCalls = 0;
    var failDetail = true;
    final transport = _accountTransport(
      respond: (path, body) {
        if (path.endsWith('/playlist/detail/') && body['type'] == 1) {
          detailCalls += 1;
          if (failDetail) {
            return _json({'err_no': 28035006, 'err_msg': 'busy'});
          }
        }
        return null;
      },
    );
    final library = SodaAccountLibraryController(
      platformLogin: login,
      transport: transport,
      now: () => testSodaAccountNow,
    );
    addTearDown(library.dispose);
    await library.ensureLoaded();
    await library.ensureFavoritesLoaded();
    expect(library.favoritesState.status, SodaTrackListStatus.error);
    expect(detailCalls, 1);

    await library.ensureFavoritesLoaded();
    await library.ensureFavoritesLoaded();
    expect(detailCalls, 1);

    failDetail = false;
    await library.loadFavorites(refresh: true);
    expect(library.favoritesState.status, SodaTrackListStatus.ready);
    expect(library.favorites.map((track) => track.remote?.id), [
      '2001',
      '2002',
    ]);
    expect(detailCalls, 2);
  });

  test('歌单曲目加载失败后不自动重试，显式刷新可恢复', () async {
    final login = await loggedInSodaLoginController();
    addTearDown(login.dispose);
    var detailCalls = 0;
    var failDetail = true;
    final transport = _accountTransport(
      respond: (path, body) {
        if (path.endsWith('/playlist/detail/') && body['type'] == null) {
          detailCalls += 1;
          if (failDetail) {
            return _json({'err_no': 28035006, 'err_msg': 'busy'});
          }
        }
        return null;
      },
    );
    final library = SodaAccountLibraryController(
      platformLogin: login,
      transport: transport,
      now: () => testSodaAccountNow,
    );
    addTearDown(library.dispose);
    await library.ensureLoaded();
    final playlist = library.playlistById('pl-1')!;
    await library.ensurePlaylistTracks(playlist);
    expect(
      library.playlistTracksState('pl-1').status,
      SodaTrackListStatus.error,
    );
    expect(detailCalls, 1);

    await library.ensurePlaylistTracks(playlist);
    expect(detailCalls, 1);

    failDetail = false;
    await library.loadPlaylistTracks(playlist, refresh: true);
    expect(
      library.playlistTracksState('pl-1').status,
      SodaTrackListStatus.ready,
    );
    expect(
      library.playlistTracksState('pl-1').tracks.map((t) => t.remote?.id),
      ['1001', '1002'],
    );
    expect(detailCalls, 2);
  });

  test('并发 ensureLoaded 会等待正在进行的歌单刷新，不会提前把收藏标成空', () async {
    final login = await loggedInSodaLoginController();
    addTearDown(login.dispose);
    final inner = _accountTransport();
    final transport = _DelayedMyPlaylistsTransport(inner);
    final library = SodaAccountLibraryController(
      platformLogin: login,
      transport: transport,
      now: () => testSodaAccountNow,
    );
    addTearDown(library.dispose);

    final loading = library.ensureLoaded();
    final favorites = library.ensureFavoritesLoaded();
    await Future<void>.delayed(Duration.zero);
    expect(library.status, SodaLibraryStatus.loading);
    expect(library.favoritesState.status, SodaTrackListStatus.idle);

    transport.gate.complete();
    await Future.wait([loading, favorites]);
    expect(library.favoritesState.status, SodaTrackListStatus.ready);
    expect(library.favorites.map((track) => track.remote?.id), [
      '2001',
      '2002',
    ]);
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
