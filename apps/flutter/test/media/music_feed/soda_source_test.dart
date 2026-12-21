import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/soda/soda_models.dart';

import '../../support/fake_ios_files.dart';
import '../../support/fake_music_feed.dart';

String _fixture(String name) =>
    File('test/fixtures/music_feed/soda/$name').readAsStringSync();

MusicFeedHttpResponse _fixtureResponse(String name) =>
    MusicFeedHttpResponse(status: 200, body: _fixture(name));

FakeMusicFeedTransport _poolTransport() => FakeMusicFeedTransport((request) {
  final uri = Uri.parse(request.url);
  if (uri.path.endsWith('/luna/discover')) {
    return _fixtureResponse('discover.json');
  }
  if (uri.path.endsWith('/luna/feed/radio/tracks')) {
    final body = jsonDecode(request.body!) as Map<String, dynamic>;
    return _fixtureResponse('radio_${body['radio_id']}.json');
  }
  if (uri.path.endsWith('/luna/playlist/detail')) {
    final body = jsonDecode(request.body!) as Map<String, dynamic>;
    return _fixtureResponse('playlist_${body['playlist_id']}.json');
  }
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
  test('汽水公开音源：发现页电台 + 推荐歌单混合分页、排除 id、轮换电台且不带 Cookie', () async {
    final transport = _poolTransport();
    final identityStore = MemorySodaIdentityStore();
    final source = SodaMusicFeedSource(
      transport: transport,
      identityStore: identityStore,
      now: () => DateTime(2026, 12, 20),
    );

    final first = await source.fetchRecommendations(
      const MusicFeedQuery(limit: 3),
    );
    expect(first.items.map((item) => item.id), ['3001', '3002', '2001']);
    expect(first.hasMore, isTrue);
    expect(first.nextCursor, isNotNull);
    final radio = first.items.first;
    expect(radio.title, '电台一');
    expect(radio.artist, '电台歌手甲');
    expect(radio.album, '电台专辑一');
    expect(radio.duration, const Duration(minutes: 3));
    expect(radio.source, '汽水音乐');
    expect(radio.streamUrl, isEmpty);
    expect(
      radio.coverUrl,
      'https://p3-luna.douyinpic.com/img/radio-track1.jpg~c5_375x375.jpg',
    );
    expect(first.items[2].artist, '推荐歌手甲');

    final second = await source.fetchRecommendations(
      MusicFeedQuery(cursor: first.nextCursor, limit: 3),
    );
    expect(second.items.map((item) => item.id), ['3003', '3004', '2002']);
    expect(second.hasMore, isFalse);
    expect(second.nextCursor, isNull);

    // 请求都是公开匿名 App 接口：不带 Cookie 或签名头，热歌榜只在兜底时请求。
    final requests = transport.requests;
    expect(requests, hasLength(4));
    final discoverRequest = requests.firstWhere(
      (request) => Uri.parse(request.url).path.endsWith('/luna/discover'),
    );
    expect(discoverRequest.method, 'POST');
    expect(discoverRequest.url, startsWith('https://beta-luna.douyin.com'));
    expect(discoverRequest.headers['User-Agent'], 'Luna/19.1.0 Android');
    final discoverBody =
        jsonDecode(discoverRequest.body!) as Map<String, dynamic>;
    expect(discoverBody['first_request'], isTrue);

    final radioRequests = requests
        .where(
          (request) =>
              Uri.parse(request.url).path.endsWith('/luna/feed/radio/tracks'),
        )
        .toList();
    expect(radioRequests, hasLength(2));
    expect(
      radioRequests.map(
        (request) => (jsonDecode(request.body!) as Map)['radio_id'],
      ),
      ['radio-1', 'radio-2'],
    );
    for (final request in radioRequests) {
      expect(request.method, 'POST');
      expect(request.headers['User-Agent'], 'Luna/19.1.0 Android');
      final body = jsonDecode(request.body!) as Map<String, dynamic>;
      expect(body['count'], 10);
      expect(body['cursor'], '');
    }

    final playlistRequest = requests.firstWhere(
      (request) =>
          Uri.parse(request.url).path.endsWith('/luna/playlist/detail'),
    );
    expect(playlistRequest.method, 'POST');
    final playlistBody =
        jsonDecode(playlistRequest.body!) as Map<String, dynamic>;
    expect(playlistBody['playlist_id'], 'pl1');
    expect(playlistBody['count'], 100);
    expect(
      requests.any((request) => request.url.contains('/charts/')),
      isFalse,
    );
    for (final request in requests) {
      for (final key in request.headers.keys) {
        expect(key.toLowerCase(), isNot('cookie'));
      }
      expect(request.headers.containsKey('x-helios'), isFalse);
      expect(request.headers.containsKey('x-medusa'), isFalse);
    }
    expect(identityStore.identity.rotation, 1);

    // 下一次重新加载推荐池会轮换到下一组电台与歌单，起到「换一批」的效果。
    final rotatedTransport = _poolTransport();
    final rotatedSource = SodaMusicFeedSource(
      transport: rotatedTransport,
      identityStore: identityStore,
      now: () => DateTime(2026, 12, 20),
    );
    final rotated = await rotatedSource.fetchRecommendations(
      const MusicFeedQuery(limit: 3),
    );
    expect(rotated.items.first.id, '3005');
    final rotatedRadioRequests = rotatedTransport.requests
        .where(
          (request) =>
              Uri.parse(request.url).path.endsWith('/luna/feed/radio/tracks'),
        )
        .map((request) => (jsonDecode(request.body!) as Map)['radio_id'])
        .toList();
    expect(rotatedRadioRequests, ['radio-3', 'radio-1']);
    final rotatedPlaylistRequest = rotatedTransport.requests.firstWhere(
      (request) =>
          Uri.parse(request.url).path.endsWith('/luna/playlist/detail'),
    );
    expect(
      (jsonDecode(rotatedPlaylistRequest.body!) as Map)['playlist_id'],
      'pl2',
    );
  });

  test('汽水公开音源：excludeIds 与 recentTrackIds 过滤被排除歌曲', () async {
    final transport = _poolTransport();
    final source = SodaMusicFeedSource(transport: transport);
    final page = await source.fetchRecommendations(
      const MusicFeedQuery(
        limit: 10,
        excludeIds: ['3001', '3003'],
        recentTrackIds: ['2002'],
      ),
    );
    expect(page.items.map((item) => item.id), ['3002', '2001', '3004']);
    expect(page.hasMore, isFalse);
  });

  test('匿名身份持久化并在 PC 兜底接口复用稳定设备参数', () async {
    final files = FakeIosFiles();
    final store = JsonSodaIdentityStore(files: files, random: Random(1));
    final first = await store.load();
    expect(first.deviceId, hasLength(16));
    expect(first.installId, hasLength(16));
    expect(first.fp, first.deviceId);
    expect(first.rotation, 0);
    expect(
      files.files.keys,
      contains('/library/application-support/soda-anonymous.json'),
    );

    final reloaded = await JsonSodaIdentityStore(
      files: files,
      random: Random(2),
    ).load();
    expect(reloaded.deviceId, first.deviceId);
    expect(reloaded.installId, first.installId);
    final advanced = await store.advanceRotation();
    expect(advanced.rotation, 1);
    final afterAdvance = await JsonSodaIdentityStore(files: files).load();
    expect(afterAdvance.rotation, 1);

    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.contains('/charts/')) return _fixtureResponse('chart.json');
      return const MusicFeedHttpResponse(status: 500, body: '{}');
    });
    final identityStore = MemorySodaIdentityStore(
      const SodaAnonymousIdentity(
        deviceId: '1111111111111111',
        installId: '2222222222222222',
        fp: '3333333333333333',
      ),
    );
    final source = SodaMusicFeedSource(
      transport: transport,
      identityStore: identityStore,
    );
    final page = await source.fetchRecommendations(
      const MusicFeedQuery(limit: 3),
    );
    expect(page.items.map((item) => item.id), ['1001', '1002', '1003']);
    final chartRequest = transport.requests.firstWhere(
      (request) => request.url.contains('/charts/'),
    );
    final chartUri = Uri.parse(chartRequest.url);
    expect(chartUri.queryParameters['device_id'], '1111111111111111');
    expect(chartUri.queryParameters['iid'], '2222222222222222');
    expect(chartUri.queryParameters['fp'], '3333333333333333');
    expect(chartUri.queryParameters['device_platform'], 'windows');
    expect(chartUri.queryParameters['aid'], '386088');
    expect(chartRequest.headers['User-Agent'], 'LunaPC/3.3.0(359450208)');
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

    // App 发现页失败时回退 PC 发现页歌单；歌单详情走 App 接口失败再回退 PC。
    final chartFail = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.contains('/charts/')) {
        return const MusicFeedHttpResponse(status: 500, body: '{}');
      }
      if (uri.path.endsWith('/discover/mix')) {
        return _fixtureResponse('discover_mix.json');
      }
      if (uri.path.endsWith('/playlist/detail')) {
        final id =
            uri.queryParameters['playlist_id'] ??
            (request.body == null
                ? null
                : (jsonDecode(request.body!) as Map)['playlist_id']);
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
      containsAll(['2001', '2002']),
    );

    // 电台歌曲流全部失败时仍保留发现页推荐歌单。
    final radioFail = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/luna/discover')) {
        return _fixtureResponse('discover.json');
      }
      if (uri.path.endsWith('/luna/feed/radio/tracks')) {
        return const MusicFeedHttpResponse(status: 500, body: '{}');
      }
      if (uri.path.endsWith('/luna/playlist/detail')) {
        final body = jsonDecode(request.body!) as Map<String, dynamic>;
        return _fixtureResponse('playlist_${body['playlist_id']}.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final radioFallback = SodaMusicFeedSource(transport: radioFail);
    final radioPage = await radioFallback.fetchRecommendations(
      const MusicFeedQuery(limit: 10),
    );
    expect(radioPage.items.map((item) => item.id), ['2001', '2002']);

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
  test('登录态请求携带完整 Cookie，播放解析保持匿名不带 Cookie', () async {
    final transport = _poolTransport();
    final source = SodaMusicFeedSource(
      transport: transport,
      identityStore: MemorySodaIdentityStore(),
      sodaSession: 'sessionid=session-abc; sid_guard=guard-value',
    );
    final page = await source.fetchRecommendations(
      const MusicFeedQuery(limit: 3),
    );
    expect(page.items, isNotEmpty);
    expect(transport.requests, isNotEmpty);
    for (final request in transport.requests) {
      expect(
        request.headers['Cookie'],
        'sessionid=session-abc; sid_guard=guard-value;',
      );
      expect(request.url, isNot(contains('session-abc')));
    }

    final playbackTransport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/h5/seo_track')) {
        return _fixtureResponse('seo_track_full.json');
      }
      if (request.url == 'https://player.example.com/info/1001') {
        return _fixtureResponse('player_info_full.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final playbackSource = SodaMusicFeedSource(
      transport: playbackTransport,
      sodaSession: 'sessionid=session-abc; sid_guard=guard-value',
    );
    final playback = await playbackSource.resolvePlayback('1001');
    expect(playback.streamUrl, 'https://cdn.example.com/full/1001.m4a');
    for (final request in playbackTransport.requests) {
      expect(request.headers.containsKey('Cookie'), isFalse);
    }
  });
}
