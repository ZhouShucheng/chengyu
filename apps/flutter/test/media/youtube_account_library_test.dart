import 'dart:convert';
import 'dart:io';

import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/youtube/youtube_credential.dart';
import 'package:chengyu_app/capabilities/platform_login/platform_login.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/youtube/youtube_login_provider.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/features/music/session/youtube_account_library_controller.dart';
import 'package:chengyu_app/features/platform_login/platform_login_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_music_feed.dart';

String _fixture(String name) =>
    File('test/fixtures/music_feed/youtube/$name').readAsStringSync();

MusicFeedHttpResponse _fixtureResponse(String name) =>
    MusicFeedHttpResponse(status: 200, body: _fixture(name));

Map<String, dynamic> _body(MusicFeedHttpRequest request) =>
    (jsonDecode(request.body ?? '{}') as Map).cast<String, dynamic>();

MusicTrack _track(String id, {String title = '曲目'}) => MusicTrack(
  title: title,
  artist: '频道',
  source: 'YouTube',
  remote: RemoteMusicInfo(id: id, sourceId: 'youtube', streamUrl: ''),
);

Future<(PlatformLoginController, MemoryCredentialVault)> _loggedIn() async {
  final vault = MemoryCredentialVault();
  final login = PlatformLoginController(
    vault: vault,
    providers: [
      YoutubeLoginProvider(
        transport: FakeMusicFeedTransport(
          (_) => const MusicFeedHttpResponse(status: 404, body: '{}'),
        ),
      ),
    ],
  );
  await login.completeLogin(
    'youtube',
    PlatformLoginResult(
      credential: const YoutubeCredential(
        cookies: {'SAPISID': 'sapi-value', 'SID': 'sid-value'},
        channelId: 'UC123',
        nickname: '测试频道',
      ).toJsonString(),
      profile: const PlatformAccountProfile(id: 'UC123', nickname: '测试频道'),
    ),
  );
  return (login, vault);
}

MusicFeedHttpResponse _accountHandler(MusicFeedHttpRequest request) {
  final path = Uri.parse(request.url).path;
  if (path == '/youtubei/v1/browse') {
    final body = _body(request);
    if (body['browseId'] == 'FEplaylist_aggregation') {
      return _fixtureResponse('account_playlists.json');
    }
    if (body['browseId'] == 'VLLL') {
      return _fixtureResponse('liked_tracks.json');
    }
    if (body['continuation'] == 'liked-cursor') {
      return _fixtureResponse('liked_tracks_page2.json');
    }
    if (body['browseId'] == 'VLPL_A') {
      return _fixtureResponse('playlist_tracks.json');
    }
  }
  if (path == '/youtubei/v1/like/like' ||
      path == '/youtubei/v1/like/removelike') {
    final target = _body(request)['target'];
    if (target is Map && target['videoId'] == 'L98') {
      return const MusicFeedHttpResponse(status: 500, body: '{}');
    }
    return _fixtureResponse('like_ok.json');
  }
  if (path == '/youtubei/v1/playlist/create') {
    return _fixtureResponse('create_playlist.json');
  }
  if (path == '/youtubei/v1/browse/edit_playlist') {
    return _fixtureResponse('edit_playlist_ok.json');
  }
  return const MusicFeedHttpResponse(status: 404, body: '{}');
}

void main() {
  test('YouTube 账号库：歌单列表、喜欢视频分页、歌单曲目与红心状态', () async {
    final (login, _) = await _loggedIn();
    addTearDown(login.dispose);
    final transport = FakeMusicFeedTransport((request) {
      if (Uri.parse(request.url).path == '/youtubei/v1/browse') {
        expect(request.headers['Cookie'], contains('SAPISID=sapi-value'));
        expect(request.headers['Authorization'], startsWith('SAPISIDHASH '));
        if (_body(request)['browseId'] == 'FEplaylist_aggregation') {
          expect(request.headers['Cookie'], contains('SAPISID=sapi-value'));
        }
      }
      return _accountHandler(request);
    });
    final library = YoutubeAccountLibraryController(
      platformLogin: login,
      transport: transport,
    );
    addTearDown(library.dispose);

    await library.refresh(includeLiked: true);
    expect(library.status, YoutubeLibraryStatus.ready);
    expect(library.playlists.map((playlist) => playlist.id), ['PL_A', 'PL_B']);
    expect(library.playlists.first.title, '我的歌单一');
    expect(library.playlists.first.trackCount, 2);
    expect(library.likedState.status, YoutubeTrackListStatus.ready);
    expect(library.likedTracks.map((track) => track.remote?.id).take(3), [
      'L1',
      'L2',
      'L3',
    ]);
    expect(library.likedTracks, hasLength(20));
    expect(library.likedState.hasMore, isTrue);
    expect(library.likedState.nextOffset, 20);
    expect(library.likedTracks.first.title, '喜欢视频一');
    expect(library.likedTracks.first.artist, '频道甲');
    expect(library.likedTracks.first.source, 'YouTube');
    expect(library.isFavorite(_track('L1')), isTrue);
    expect(library.isFavorite(_track('L21')), isFalse);

    await library.loadMoreLiked();
    expect(library.likedTracks.last.remote?.id, 'L21');
    expect(library.likedTracks, hasLength(21));
    expect(library.likedState.hasMore, isFalse);

    final playlist = library.playlistById('PL_A')!;
    await library.ensurePlaylistTracks(playlist);
    expect(
      library
          .playlistTracksState('PL_A')
          .tracks
          .map((track) => track.remote?.id),
      ['T1', 'T2'],
    );
    expect(library.playlistTracksState('PL_A').hasMore, isFalse);
    expect(library.playlistById('PL_A')?.trackCount, 2);
  });

  test('YouTube 账号库：红心乐观更新、失败回滚与喜欢状态补查', () async {
    final (login, _) = await _loggedIn();
    addTearDown(login.dispose);
    final transport = FakeMusicFeedTransport(_accountHandler);
    final library = YoutubeAccountLibraryController(
      platformLogin: login,
      transport: transport,
    );
    addTearDown(library.dispose);
    await library.refresh(includeLiked: true);

    final newTrack = _track('L99', title: '新喜欢');
    expect(await library.toggleFavorite(newTrack), isTrue);
    expect(library.isFavorite(newTrack), isTrue);
    expect(library.likedTracks.first.remote?.id, 'L99');
    final likeRequest = transport.requests.lastWhere(
      (request) => request.url.contains('/like/like'),
    );
    expect((_body(likeRequest)['target'] as Map)['videoId'], 'L99');
    expect(await library.toggleFavorite(newTrack), isFalse);
    expect(library.isFavorite(newTrack), isFalse);
    expect(
      library.likedTracks.any((track) => track.remote?.id == 'L99'),
      isFalse,
    );
    expect(
      transport.requests.any(
        (request) => request.url.contains('/like/removelike'),
      ),
      isTrue,
    );

    final failing = _track('L98', title: '失败');
    await expectLater(
      library.toggleFavorite(failing),
      throwsA(isA<MusicFeedException>()),
    );
    expect(library.isFavorite(failing), isFalse);
    expect(library.isFavoritePending('L98'), isFalse);

    // 未加载喜欢列表时进入播放页补查红心状态。
    final fresh = YoutubeAccountLibraryController(
      platformLogin: login,
      transport: transport,
    );
    addTearDown(fresh.dispose);
    await fresh.refresh();
    expect(fresh.likedState.status, YoutubeTrackListStatus.idle);
    await fresh.ensureFavoriteStatus(_track('L1'));
    expect(fresh.isFavorite(_track('L1')), isTrue);
  });

  test('YouTube 账号库：加入 / 移出歌单、新建歌单与登录态清空', () async {
    final (login, _) = await _loggedIn();
    addTearDown(login.dispose);
    final transport = FakeMusicFeedTransport(_accountHandler);
    final library = YoutubeAccountLibraryController(
      platformLogin: login,
      transport: transport,
    );
    addTearDown(library.dispose);
    await library.refresh();
    final playlist = library.playlistById('PL_A')!;
    await library.ensurePlaylistTracks(playlist);

    final extra = _track('T9', title: '新曲目');
    expect(await library.addToPlaylist(playlist, extra), isTrue);
    expect(library.playlistTracksState('PL_A').tracks.last.remote?.id, 'T9');
    expect(library.playlistById('PL_A')?.trackCount, 3);
    expect(await library.addToPlaylist(playlist, extra), isFalse);

    await library.removeFromPlaylist(playlist, _track('T1'));
    expect(
      library
          .playlistTracksState('PL_A')
          .tracks
          .map((track) => track.remote?.id),
      ['T2', 'T9'],
    );
    expect(library.playlistById('PL_A')?.trackCount, 2);
    final editRequest = transport.requests.lastWhere(
      (request) => request.url.contains('/browse/edit_playlist'),
    );
    final editBody = _body(editRequest);
    expect(editBody['playlistId'], 'PL_A');
    expect(
      (editBody['actions'] as List).first['action'],
      'ACTION_REMOVE_VIDEO',
    );
    expect((editBody['actions'] as List).first['removedVideoId'], 'T1');

    final created = await library.createPlaylist('新歌单');
    expect(created.id, 'PL_NEW');
    expect(library.playlists.last.id, 'PL_NEW');
    final createRequest = transport.requests.lastWhere(
      (request) => request.url.contains('/playlist/create'),
    );
    expect(_body(createRequest)['title'], '新歌单');

    await login.logout('youtube');
    expect(library.isLoggedIn, isFalse);
    expect(library.playlists, isEmpty);
    expect(library.likedTracks, isEmpty);
  });
}
