import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/soda/soda_models.dart';

import '../../support/fake_music_feed.dart';

String _fixture(String name) =>
    File('test/fixtures/music_feed/soda/$name').readAsStringSync();

MusicFeedHttpResponse _fixtureResponse(String name) =>
    MusicFeedHttpResponse(status: 200, body: _fixture(name));

FakeMusicFeedTransport _poolTransport() => FakeMusicFeedTransport((request) {
  final uri = Uri.parse(request.url);
  if (uri.path.contains('/charts/')) {
    return _fixtureResponse('chart.json');
  }
  if (uri.path.endsWith('/discover/mix')) {
    return _fixtureResponse('discover_mix.json');
  }
  if (uri.path.endsWith('/playlist/detail')) {
    final id = uri.queryParameters['playlist_id'];
    return _fixtureResponse('playlist_$id.json');
  }
  return const MusicFeedHttpResponse(status: 404, body: '{}');
});

void main() {
  test('汽水公开音源：热歌榜 + 推荐歌单混合分页、排除 id、轮转换一批且不带 Cookie', () async {
    final transport = _poolTransport();
    final source = SodaMusicFeedSource(
      transport: transport,
      now: () => DateTime(2026, 12, 20),
    );

    final first = await source.fetchRecommendations(
      const MusicFeedQuery(limit: 3),
    );
    expect(first.items.map((item) => item.id), ['1001', '1002', '2001']);
    expect(first.hasMore, isTrue);
    expect(first.nextCursor, isNotNull);
    final hot = first.items.first;
    expect(hot.title, '热歌一');
    expect(hot.artist, '歌手甲');
    expect(hot.album, '专辑一');
    expect(hot.duration, const Duration(minutes: 3));
    expect(hot.source, '汽水音乐');
    expect(hot.streamUrl, isEmpty);
    expect(
      hot.coverUrl,
      'https://p3-luna.douyinpic.com/img/cover1.jpg~c5_375x375.jpg',
    );
    expect(first.items[2].artist, '推荐歌手甲');

    final second = await source.fetchRecommendations(
      MusicFeedQuery(cursor: first.nextCursor, limit: 3),
    );
    expect(second.items.map((item) => item.id), ['1003', '2002', '2003']);
    expect(second.hasMore, isFalse);
    expect(second.nextCursor, isNull);

    // 请求都是公开匿名接口：不带 Cookie，PC 接口带静态应用头与参数。
    final requests = transport.requests;
    expect(requests, hasLength(4));
    expect(requests[0].method, 'GET');
    expect(requests[0].url, contains('/luna/pc/charts/7036274230471712007'));
    final chartUri = Uri.parse(requests[0].url);
    expect(chartUri.queryParameters['device_platform'], 'windows');
    expect(chartUri.queryParameters['aid'], '386088');
    expect(requests[0].headers['User-Agent'], 'LunaPC/3.3.0(359450208)');
    expect(requests[1].method, 'POST');
    expect(requests[1].url, contains('/luna/pc/discover/mix'));
    final mixBody = jsonDecode(requests[1].body!) as Map<String, dynamic>;
    expect(mixBody['block_type'], 'discover_playlist_mix');
    expect(mixBody['sub_channel_id'], 0);
    for (final request in requests) {
      for (final key in request.headers.keys) {
        expect(key.toLowerCase(), isNot('cookie'));
      }
      expect(request.headers.containsKey('x-helios'), isFalse);
      expect(request.headers.containsKey('x-medusa'), isFalse);
    }

    // 下一次从头拉取会按上一批长度轮转，起到「换一批」的效果。
    final rotated = await source.fetchRecommendations(
      const MusicFeedQuery(limit: 3),
    );
    expect(rotated.items.first.id, '1003');
  });

  test('汽水公开音源：excludeIds 与 recentTrackIds 过滤被排除歌曲', () async {
    final transport = _poolTransport();
    final source = SodaMusicFeedSource(transport: transport);
    final page = await source.fetchRecommendations(
      const MusicFeedQuery(
        limit: 10,
        excludeIds: ['1001', '1003'],
        recentTrackIds: ['2002'],
      ),
    );
    expect(page.items.map((item) => item.id), ['1002', '2001', '2003']);
    expect(page.hasMore, isFalse);
  });

  test('免费歌曲解析公开完整播放地址，不返回 VIP 整曲或解密请求', () async {
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/h5/seo_track')) {
        return _fixtureResponse('seo_track_full.json');
      }
      if (request.url == 'https://player.example.com/info/1001') {
        return _fixtureResponse('player_info_full.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = SodaMusicFeedSource(transport: transport);
    final playback = await source.resolvePlayback('1001');
    expect(playback.streamUrl, 'https://cdn.example.com/full/1001.m4a');
    expect(playback.preview, isFalse);
    expect(playback.headers['User-Agent'], isNotEmpty);
    expect(transport.requests, hasLength(2));
    expect(transport.requests.map((request) => request.method), ['GET', 'GET']);
    for (final request in transport.requests) {
      for (final key in request.headers.keys) {
        expect(key.toLowerCase(), isNot('cookie'));
      }
      expect(request.url, isNot(contains('/luna/pc/track_v2')));
    }
  });

  test('VIP 试听片段标记 preview=true，需要 PlayAuth 的流直接拒绝', () async {
    final previewTransport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/h5/seo_track')) {
        return _fixtureResponse('seo_track_preview.json');
      }
      if (request.url == 'https://player.example.com/info/1002') {
        return _fixtureResponse('player_info_preview.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final previewSource = SodaMusicFeedSource(transport: previewTransport);
    final preview = await previewSource.resolvePlayback('1002');
    expect(preview.preview, isTrue);
    expect(preview.streamUrl, 'https://cdn.example.com/preview/1002.m4a');

    final authTransport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/h5/seo_track')) {
        return _fixtureResponse('seo_track_preview.json');
      }
      if (request.url == 'https://player.example.com/info/1002') {
        return _fixtureResponse('player_info_auth.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final authSource = SodaMusicFeedSource(transport: authTransport);
    await expectLater(
      authSource.resolvePlayback('1002'),
      throwsA(
        isA<MusicFeedException>()
            .having((e) => e.code, 'code', 'VIP_REQUIRES_AUTH')
            .having((e) => e.message, 'message', '该歌曲需要会员，暂不支持播放完整版本'),
      ),
    );
    expect(authTransport.requests, hasLength(2));
    expect(
      authTransport.requests.every((request) => request.method == 'GET'),
      isTrue,
    );
  });

  test('公开 SEO 接口失败时回退到 Web track_v2，仍只请求匿名公开接口', () async {
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/h5/seo_track')) {
        return const MusicFeedHttpResponse(status: 503, body: '{}');
      }
      if (uri.path.endsWith('/track_v2')) {
        return _fixtureResponse('web_track.json');
      }
      if (request.url == 'https://player.example.com/info/1001') {
        return _fixtureResponse('player_info_full.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = SodaMusicFeedSource(transport: transport);
    final playback = await source.resolvePlayback('1001');
    expect(playback.streamUrl, 'https://cdn.example.com/full/1001.m4a');
    expect(transport.requests[1].url, contains('/luna/pc/track_v2'));
    expect(transport.requests[1].headers['User-Agent'], isNotEmpty);
  });

  test('推荐池部分上游失败时降级使用仍可用的热歌或推荐歌单', () async {
    final discoverFail = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.contains('/charts/')) return _fixtureResponse('chart.json');
      return const MusicFeedHttpResponse(status: 500, body: '{}');
    });
    final hotOnly = SodaMusicFeedSource(transport: discoverFail);
    final hotPage = await hotOnly.fetchRecommendations(
      const MusicFeedQuery(limit: 10),
    );
    expect(hotPage.items.map((item) => item.id), ['1001', '1002', '1003']);

    final chartFail = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.contains('/charts/')) {
        return const MusicFeedHttpResponse(status: 500, body: '{}');
      }
      if (uri.path.endsWith('/discover/mix')) {
        return _fixtureResponse('discover_mix.json');
      }
      if (uri.path.endsWith('/playlist/detail')) {
        final id = uri.queryParameters['playlist_id'];
        return _fixtureResponse('playlist_$id.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final playlistOnly = SodaMusicFeedSource(transport: chartFail);
    final playlistPage = await playlistOnly.fetchRecommendations(
      const MusicFeedQuery(limit: 10),
    );
    expect(
      playlistPage.items.map((item) => item.id),
      containsAll(['2001', '2002', '2003']),
    );

    final allFail = FakeMusicFeedTransport(
      (_) => const MusicFeedHttpResponse(status: 500, body: '{}'),
    );
    final failed = SodaMusicFeedSource(transport: allFail);
    await expectLater(
      failed.fetchRecommendations(const MusicFeedQuery(limit: 10)),
      throwsA(
        isA<MusicFeedException>().having(
          (e) => e.message,
          'message',
          '汽水音乐暂时不可用，请稍后重试',
        ),
      ),
    );
  });

  test('播放候选优先选择无需解密的流；全部需要 PlayAuth 时拒绝', () {
    const paid = SodaPlaybackCandidate(
      url: 'https://cdn.example.com/paid.m4a',
      playAuth: 'secret',
      format: 'm4a',
      bitrate: 320,
      size: 8000000,
      durationSeconds: 200,
      quality: 'high',
    );
    const preview = SodaPlaybackCandidate(
      url: 'https://cdn.example.com/preview.m4a',
      playAuth: '',
      format: 'm4a',
      bitrate: 64,
      size: 240000,
      durationSeconds: 30,
      quality: 'preview',
    );
    const free = SodaPlaybackCandidate(
      url: 'https://cdn.example.com/free.m4a',
      playAuth: '',
      format: 'm4a',
      bitrate: 128,
      size: 2880000,
      durationSeconds: 180,
      quality: 'standard',
    );
    expect(
      pickSodaPlaybackCandidate([
        paid,
        preview,
        free,
      ], fullDurationSeconds: 180).url,
      'https://cdn.example.com/free.m4a',
    );
    expect(
      pickSodaPlaybackCandidate([
        preview,
      ], fullDurationSeconds: 180).isPreview(180),
      isTrue,
    );
    expect(
      () => pickSodaPlaybackCandidate([paid], fullDurationSeconds: 200),
      throwsA(isA<MusicFeedException>()),
    );
  });
}
