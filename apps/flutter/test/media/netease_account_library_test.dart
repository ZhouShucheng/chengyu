import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/netease/netease_credential.dart';
import 'package:chengyu_app/capabilities/platform_login/platform_login_types.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/netease/netease_login_provider.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/features/music/session/netease_account_library_controller.dart';
import 'package:chengyu_app/features/platform_login/platform_login_controller.dart';

import '../support/fake_music_feed.dart';

String _fixture(String name) =>
    File('test/fixtures/music_feed/netease/$name').readAsStringSync();

MusicFeedHttpResponse _fixtureResponse(String name) =>
    MusicFeedHttpResponse(status: 200, body: _fixture(name));

MusicFeedHttpResponse _profileResponse() => MusicFeedHttpResponse(
  status: 200,
  body: jsonEncode({
    'code': 200,
    'account': {'id': 42, 'userName': 'user'},
    'profile': {
      'userId': 42,
      'nickname': '网易云测试用户',
      'avatarUrl': 'http://p1.music.126.net/avatar.jpg',
      'vipType': 11,
    },
  }),
);

FakeMusicFeedTransport _transport({
  int likeCode = 200,
  int manipulateCode = 200,
  void Function(MusicFeedHttpRequest request)? onRequest,
}) => FakeMusicFeedTransport((request) {
  onRequest?.call(request);
  final uri = Uri.parse(request.url);
  if (uri.path == '/api/user/playlist') {
    return _fixtureResponse('account_playlists.json');
  }
  if (uri.path == '/api/v6/playlist/detail') {
    final id = uri.queryParameters['id'];
    if (id == '9001') return _fixtureResponse('account_liked_detail.json');
    if (id == '9002') return _fixtureResponse('account_playlist_detail.json');
    return _fixtureResponse('account_playlist_detail.json');
  }
  if (uri.path == '/api/v3/song/detail') {
    return _fixtureResponse('account_songs.json');
  }
  if (uri.path == '/api/song/like/get') {
    return _fixtureResponse('account_liked_ids.json');
  }
  if (uri.path == '/weapi/song/like') {
    return MusicFeedHttpResponse(status: 200, body: '{"code":$likeCode}');
  }
  if (uri.path == '/weapi/v1/playlist/manipulate/tracks') {
    return MusicFeedHttpResponse(status: 200, body: '{"code":$manipulateCode}');
  }
  if (uri.path == '/weapi/playlist/create') {
    return _fixtureResponse('account_playlist_create.json');
  }
  if (uri.path == '/api/nuser/account/get') {
    return _profileResponse();
  }
  return const MusicFeedHttpResponse(status: 404, body: '{}');
});

Future<
  ({
    PlatformLoginController login,
    NeteaseAccountLibraryController library,
    FakeMusicFeedTransport transport,
  })
>
_createEnv(FakeMusicFeedTransport transport) async {
  final login = PlatformLoginController(
    vault: MemoryCredentialVault(),
    providers: [NeteaseLoginProvider(transport: transport)],
  );
  await login.init();
  final library = NeteaseAccountLibraryController(
    platformLogin: login,
    transport: transport,
  );
  addTearDown(() {
    library.dispose();
    login.dispose();
  });
  await login.completeLogin(
    'netease',
    PlatformLoginResult(
      credential: const NeteaseCredential(
        musicU: 'music-u',
        csrf: 'csrf-token',
        uid: '42',
        nickname: '网易云测试用户',
      ).toJsonString(),
      profile: const PlatformAccountProfile(id: '42', nickname: '网易云测试用户'),
    ),
  );
  return (login: login, library: library, transport: transport);
}

MusicTrack _track(String id) => MusicTrack(
  title: '歌曲$id',
  artist: '歌手',
  source: '网易云音乐',
  remote: RemoteMusicInfo(id: id, sourceId: 'netease', streamUrl: ''),
);

void main() {
  test('网易云账号库：登录后加载歌单 / 收藏，收藏与歌单增删 / 新建同步账号', () async {
    final env = await _createEnv(_transport());
    final library = env.library;
    await library.ensureLoaded();
    expect(library.status, NeteaseLibraryStatus.ready);
    expect(library.likedPlaylist?.id, '9001');
    expect(library.editablePlaylists.map((playlist) => playlist.id), ['9002']);
    expect(library.collectedPlaylists.map((playlist) => playlist.id), ['9003']);

    await library.ensureFavoritesLoaded();
    expect(library.favorites.map((track) => track.remote?.id), [
      '1001',
      '1002',
    ]);
    expect(library.favorites.first.source, '网易云音乐');
    expect(
      library.favorites.first.coverHeaders['User-Agent'],
      contains('Mozilla/5.0'),
    );

    final first = _track('1001');
    await library.ensureFavoriteStatus(first);
    expect(library.isFavorite(first), isTrue);
    final third = _track('1003');
    await library.ensureFavoriteStatus(third);
    expect(library.isFavorite(third), isFalse);

    final unliked = await library.toggleFavorite(first);
    expect(unliked, isFalse);
    expect(library.isFavorite(first), isFalse);
    final liked = await library.toggleFavorite(third);
    expect(liked, isTrue);
    expect(library.isFavorite(third), isTrue);
    expect(
      library.favorites.any((track) => track.remote?.id == '1003'),
      isTrue,
    );

    final playlist = library.editablePlaylists.single;
    await library.ensurePlaylistTracks(playlist);
    expect(
      library
          .playlistTracksState(playlist.id)
          .tracks
          .map((track) => track.remote?.id),
      ['1001', '1002'],
    );
    final added = await library.addToPlaylist(playlist, third);
    expect(added, isTrue);
    final addedAgain = await library.addToPlaylist(playlist, third);
    expect(addedAgain, isFalse);
    expect(
      library
          .playlistTracksState(playlist.id)
          .tracks
          .map((track) => track.remote?.id),
      ['1001', '1002', '1003'],
    );
    await library.removeFromPlaylist(playlist, third);
    expect(
      library
          .playlistTracksState(playlist.id)
          .tracks
          .any((track) => track.remote?.id == '1003'),
      isFalse,
    );

    final created = await library.createPlaylist('新歌单');
    expect(created.id, '9010');
    expect(
      library.editablePlaylists.any((playlist) => playlist.id == '9010'),
      isTrue,
    );
    final createdAdded = await library.addToPlaylist(created, third);
    expect(createdAdded, isTrue);

    await env.login.logout('netease');
    expect(library.isLoggedIn, isFalse);
    expect(library.playlists, isEmpty);
    expect(library.favorites, isEmpty);
  });

  test('网易云账号库：收藏失败回滚；写操作登录失效不自动重试', () async {
    final failed = _transport(likeCode: 405);
    final env = await _createEnv(failed);
    final library = env.library;
    await library.ensureLoaded();
    final track = _track('1003');
    await library.ensureFavoriteStatus(track);
    expect(library.isFavorite(track), isFalse);
    await expectLater(
      library.toggleFavorite(track),
      throwsA(
        isA<MusicFeedException>().having(
          (error) => error.code,
          'code',
          'RATE_LIMITED',
        ),
      ),
    );
    expect(library.isFavorite(track), isFalse);
    expect(library.isFavoritePending('1003'), isFalse);

    var likeRequests = 0;
    final expiredTransport = _transport(
      likeCode: 301,
      onRequest: (request) {
        if (Uri.parse(request.url).path == '/weapi/song/like') {
          likeRequests += 1;
        }
      },
    );
    final expiredEnv = await _createEnv(expiredTransport);
    final expiredLibrary = expiredEnv.library;
    await expiredLibrary.ensureLoaded();
    await expectLater(
      expiredLibrary.toggleFavorite(track),
      throwsA(
        isA<MusicFeedException>().having(
          (error) => error.code,
          'code',
          'AUTH_EXPIRED',
        ),
      ),
    );
    expect(likeRequests, 1);
    expect(expiredEnv.login.isLoggedIn('netease'), isTrue);
  });
}
