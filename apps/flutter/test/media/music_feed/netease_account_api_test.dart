import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/netease/netease_account.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/netease/netease_credential.dart';

import '../../support/fake_music_feed.dart';

String _fixture(String name) =>
    File('test/fixtures/music_feed/netease/$name').readAsStringSync();

MusicFeedHttpResponse _fixtureResponse(String name) =>
    MusicFeedHttpResponse(status: 200, body: _fixture(name));

NeteaseCredential get _credential =>
    const NeteaseCredential(musicU: 'music-u', csrf: 'csrf-token', uid: '42');

void main() {
  test('网易云账号 API：歌单分页、喜欢歌单识别与歌单曲目按 trackIds 分批取详情', () async {
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/api/user/playlist') {
        expect(request.headers['Cookie'], contains('MUSIC_U=music-u'));
        expect(uri.queryParameters['uid'], '42');
        return _fixtureResponse('account_playlists.json');
      }
      if (uri.path == '/api/v6/playlist/detail') {
        final id = uri.queryParameters['id'];
        if (id == '9001') return _fixtureResponse('account_liked_detail.json');
        return _fixtureResponse('account_playlist_detail.json');
      }
      if (uri.path == '/api/v3/song/detail') {
        return _fixtureResponse('account_songs.json');
      }
      if (uri.path == '/api/song/like/get') {
        expect(uri.queryParameters['uid'], '42');
        return _fixtureResponse('account_liked_ids.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final api = NeteaseAccountApi(
      transport: transport,
      credential: _credential,
    );

    final page = await api.fetchMyPlaylists();
    expect(page.hasMore, isFalse);
    expect(page.items.map((playlist) => playlist.id), ['9001', '9002', '9003']);
    final liked = page.items.first;
    expect(liked.isLiked, isTrue);
    expect(liked.isOwned, isTrue);
    expect(liked.coverUrl, 'https://p1.music.126.net/liked.jpg');
    expect(page.items[1].isEditable, isTrue);
    expect(page.items[2].isOwned, isFalse);
    expect(page.items[2].isReadOnly, isTrue);

    final firstPage = await api.fetchPlaylistTracks(liked, offset: 0, limit: 1);
    expect(firstPage.playlist?.title, '我喜欢的音乐');
    expect(firstPage.tracks.map((track) => track.id), ['1001']);
    expect(firstPage.hasMore, isTrue);
    expect(firstPage.nextOffset, 1);
    expect(
      firstPage.tracks.first.coverUrl,
      'https://p1.music.126.net/cover1.jpg',
    );

    final secondPage = await api.fetchPlaylistTracks(
      liked,
      offset: 1,
      limit: 1,
    );
    expect(secondPage.tracks.map((track) => track.id), ['1002']);
    expect(secondPage.hasMore, isFalse);

    final likedIds = await api.fetchLikedIds();
    expect(likedIds, {'1001', '1002'});
  });

  test('网易云账号写接口：weapi 表单、红心 / 歌单增删 / 512 重试 / 新建歌单与错误映射', () async {
    var addCalls = 0;
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/weapi/radio/like') {
        expect(request.method, 'POST');
        expect(request.headers['Cookie'], 'MUSIC_U=music-u; __csrf=csrf-token');
        final body = Uri.splitQueryString(request.body ?? '');
        expect(body['params'], isNotEmpty);
        expect(body['encSecKey'], hasLength(256));
        return const MusicFeedHttpResponse(status: 200, body: '{"code":200}');
      }
      if (uri.path == '/weapi/playlist/manipulate/tracks') {
        addCalls += 1;
        final body = Uri.splitQueryString(request.body ?? '');
        expect(body['params'], isNotEmpty);
        expect(body['encSecKey'], hasLength(256));
        if (addCalls == 1) {
          return const MusicFeedHttpResponse(status: 200, body: '{"code":512}');
        }
        if (addCalls == 3) {
          return const MusicFeedHttpResponse(status: 200, body: '{"code":502}');
        }
        return const MusicFeedHttpResponse(status: 200, body: '{"code":200}');
      }
      if (uri.path == '/weapi/playlist/create') {
        final body = Uri.splitQueryString(request.body ?? '');
        expect(body['params'], isNotEmpty);
        expect(body['encSecKey'], hasLength(256));
        return _fixtureResponse('account_playlist_create.json');
      }
      if (uri.path == '/api/user/playlist') {
        return const MusicFeedHttpResponse(
          status: 200,
          body: '{"code":301,"message":"需要登录"}',
        );
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final api = NeteaseAccountApi(
      transport: transport,
      credential: _credential,
    );

    await api.setLiked('1001', true);
    await api.setLiked('1001', false);
    final added = await api.addTrackToPlaylist('9002', '1001');
    expect(added, isTrue);
    expect(addCalls, 2);
    final duplicate = await api.addTrackToPlaylist('9002', '1001');
    expect(duplicate, isFalse);
    await api.removeTrackFromPlaylist('9002', '1001');
    final createdId = await api.createPlaylist('新歌单');
    expect(createdId, '9010');

    await expectLater(
      api.fetchMyPlaylists(),
      throwsA(
        isA<MusicFeedException>().having(
          (error) => error.code,
          'code',
          'AUTH_EXPIRED',
        ),
      ),
    );

    final rateLimited = NeteaseAccountApi(
      transport: FakeMusicFeedTransport(
        (_) => const MusicFeedHttpResponse(
          status: 200,
          body: '{"code":405,"message":"操作过于频繁"}',
        ),
      ),
      credential: _credential,
    );
    await expectLater(
      rateLimited.setLiked('1001', true),
      throwsA(
        isA<MusicFeedException>().having(
          (error) => error.code,
          'code',
          'RATE_LIMITED',
        ),
      ),
    );

    final unavailable = NeteaseAccountApi(
      transport: FakeMusicFeedTransport(
        (_) => const MusicFeedHttpResponse(
          status: 200,
          body: '{"code":400,"message":"当前歌曲已下架，无法收藏哦"}',
        ),
      ),
      credential: _credential,
    );
    await expectLater(
      unavailable.setLiked('1001', true),
      throwsA(
        isA<MusicFeedException>()
            .having((error) => error.code, 'code', 'UNSUPPORTED')
            .having((error) => error.message, 'message', '当前歌曲已下架，无法收藏哦'),
      ),
    );
  });
}
