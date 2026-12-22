import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/qq/qq_account.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/qq/qq_credential.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/qq/qq_models.dart';

import '../../support/fake_music_feed.dart';

String _fixture(String name) =>
    File('test/fixtures/music_feed/qq/$name').readAsStringSync();

MusicFeedHttpResponse _fixtureResponse(String name) =>
    MusicFeedHttpResponse(status: 200, body: _fixture(name));

void main() {
  final credential = const QqCredential(
    uin: '10001',
    musicKey: 'music-key',
    nickname: '测试用户',
  );

  test('QQ 账号库：读取自建 / 收藏歌单、我喜欢与歌单曲目', () async {
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.contains('fcg_user_created_diss')) {
        return _fixtureResponse('account_created.json');
      }
      if (uri.path.contains('fcg_get_profile_order_asset')) {
        return _fixtureResponse('account_collected.json');
      }
      final body = jsonDecode(request.body!) as Map<String, dynamic>;
      final block = body['req_0'] as Map<String, dynamic>;
      final method = block['method'] as String;
      if (method == 'CgiGetDiss') {
        return _fixtureResponse('account_liked.json');
      }
      if (method == 'uniform_get_Dissinfo') {
        return _fixtureResponse('account_playlist.json');
      }
      if (method == 'IsSongFanByMid') {
        return _fixtureResponse('favorite_status.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final api = QqAccountApi(transport: transport, credential: credential);
    final own = await api.fetchMyPlaylists();
    expect(own.items.map((p) => p.id), ['liked', '2002']);
    expect(own.items.first.isLiked, isTrue);
    expect(own.items.first.title, '我喜欢的音乐');
    expect(own.items.last.isEditable, isTrue);
    expect(own.items.last.trackCount, 1);

    final collected = await api.fetchCollectedPlaylists();
    expect(collected.items.single.id, '3001');
    expect(collected.items.single.isOwned, isFalse);
    expect(collected.items.single.title, '收藏歌单');

    final liked = own.items.first;
    final likedTracks = await api.fetchPlaylistTracks(liked);
    expect(likedTracks.tracks.single.id, '001lVP1700Fxgw');
    expect(likedTracks.tracks.single.collected, isTrue);
    expect(likedTracks.hasMore, isFalse);

    final playlist = own.items.last;
    final page = await api.fetchPlaylistTracks(playlist);
    expect(page.tracks.single.id, '001aOKKO2hKwPS');
    expect(page.playlist?.title, '我的歌单');

    final status = await api.fetchFavoriteStatus(['001lVP1700Fxgw']);
    expect(status['001lVP1700Fxgw'], isTrue);

    final requests = transport.requests;
    final created = requests.firstWhere(
      (r) => r.url.contains('fcg_user_created_diss'),
    );
    expect(Uri.parse(created.url).queryParameters['hostuin'], '10001');
    expect(created.headers['Cookie'], contains('qqmusic_key=music-key'));
    final likedRequest = requests.firstWhere(
      (r) => r.body?.contains('"method":"CgiGetDiss"') ?? false,
    );
    final likedBody = jsonDecode(likedRequest.body!) as Map<String, dynamic>;
    final likedParam = (likedBody['req_0'] as Map)['param'] as Map;
    expect(likedParam['dirid'], 201);
    expect(likedParam['disstid'], 0);
  });

  test('QQ 账号库：红心写走 musics.fcg 签名 + ag-1，自建歌单增删走登录态 musicu', () async {
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('musics.fcg')) {
        return const MusicFeedHttpResponse(
          status: 200,
          body: '{"code":0,"req_0":{"code":0,"data":{"retCode":0}}}',
        );
      }
      final body = request.body == null
          ? const <String, dynamic>{}
          : jsonDecode(request.body!) as Map<String, dynamic>;
      final block = body['req_0'] as Map<String, dynamic>? ?? const {};
      final method = block['method'] as String? ?? '';
      if (method == 'CgiGetTrackInfo') {
        return _fixtureResponse('account_track_info.json');
      }
      if (method == 'AddSonglist' || method == 'DelSonglist') {
        return const MusicFeedHttpResponse(
          status: 200,
          body: '{"code":0,"req_0":{"code":0,"data":{"retCode":0}}}',
        );
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final api = QqAccountApi(transport: transport, credential: credential);
    await api.collectTrack('001lVP1700Fxgw');
    final signed = transport.requests.last;
    final signedUri = Uri.parse(signed.url);
    // 必须使用与普通接口同一官方域名的签名网关；u6.y.qq.com 在部分网络
    // 解析到不可用节点，TLS 握手失败会导致收藏 / 取消收藏全部失败。
    expect(signedUri.host, 'u.y.qq.com');
    expect(signedUri.path, endsWith('/musics.fcg'));
    expect(signedUri.queryParameters['encoding'], 'ag-1');
    expect(signedUri.queryParameters['sign'], startsWith('zzc'));
    expect(signed.body, isNot(contains('AddSonglist')));
    expect(signed.headers['Cookie'], contains('uin=10001'));
    expect(signed.headers['Content-Type'], startsWith('text/plain'));

    await api.uncollectTrack('001lVP1700Fxgw');
    expect(transport.requests.last.url, contains('musics.fcg'));

    const playlist = QqAccountPlaylist(
      id: '2002',
      dirId: '500',
      title: '我的歌单',
      isOwned: true,
    );
    await api.addTrackToPlaylist(playlist, '001lVP1700Fxgw');
    final addRequest = transport.requests.last;
    expect(addRequest.url, endsWith('musicu.fcg'));
    final addBody = jsonDecode(addRequest.body!) as Map<String, dynamic>;
    final addBlock = addBody['req_0'] as Map<String, dynamic>;
    expect(addBlock['method'], 'AddSonglist');
    final addParam = addBlock['param'] as Map<String, dynamic>;
    expect(addParam['dirId'], 500);
    expect(addParam['tid'], 2002);
    expect((addParam['v_songInfo'] as List).single['songId'], 741099089);

    await api.removeTrackFromPlaylist(playlist, '001lVP1700Fxgw');
    final removeBody =
        jsonDecode(transport.requests.last.body!) as Map<String, dynamic>;
    expect((removeBody['req_0'] as Map)['method'], 'DelSonglist');
  });

  test('QQ 账号库：写接口失败抛出错误，未登录 / 无效凭据拒绝', () async {
    final failing = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('musics.fcg')) {
        return const MusicFeedHttpResponse(
          status: 200,
          body: '{"code":0,"req_0":{"code":0,"data":{"retCode":80105}}}',
        );
      }
      if (request.body?.contains('CgiGetTrackInfo') ?? false) {
        return _fixtureResponse('account_track_info.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final api = QqAccountApi(transport: failing, credential: credential);
    await expectLater(
      api.collectTrack('001lVP1700Fxgw'),
      throwsA(isA<MusicFeedException>()),
    );

    final read = FakeMusicFeedTransport(
      (request) => const MusicFeedHttpResponse(
        status: 200,
        body: '{"code":1000,"subcode":1000}',
      ),
    );
    final expired = QqAccountApi(transport: read, credential: credential);
    await expectLater(
      expired.fetchMyPlaylists(),
      throwsA(
        isA<MusicFeedException>().having((e) => e.code, 'code', 'AUTH_EXPIRED'),
      ),
    );
  });
}
