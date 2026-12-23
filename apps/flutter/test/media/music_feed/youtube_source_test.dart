import 'dart:convert';
import 'dart:io';

import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/youtube/youtube_credential.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/youtube/youtube_endpoints.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_music_feed.dart';

String _fixture(String name) =>
    File('test/fixtures/music_feed/youtube/$name').readAsStringSync();

MusicFeedHttpResponse _fixtureResponse(String name) =>
    MusicFeedHttpResponse(status: 200, body: _fixture(name));

Map<String, dynamic> _body(MusicFeedHttpRequest request) =>
    (jsonDecode(request.body ?? '{}') as Map).cast<String, dynamic>();

String? _path(MusicFeedHttpRequest request) {
  final path = Uri.parse(request.url).path;
  const prefix = '/youtubei/v1/';
  if (!path.startsWith(prefix)) return null;
  return path.substring(prefix.length);
}

YoutubeCredential _credential() => const YoutubeCredential(
  cookies: {'SAPISID': 'sapisid-value', 'SID': 'sid-value'},
  channelId: 'UC1',
  nickname: '测试频道',
);

MusicFeedHttpResponse _recommendationHandler(MusicFeedHttpRequest request) {
  final path = _path(request);
  if (path == 'search') {
    final query = _body(request)['query'];
    if (query == youtubeChartDefinitions[0].query ||
        query == youtubeChartDefinitions[1].query) {
      return _fixtureResponse('search_ranking.json');
    }
    if (query == youtubeRecommendationQueries[0] ||
        query == youtubeRecommendationQueries[1]) {
      return _fixtureResponse('search_latest.json');
    }
  }
  if (path == 'next') {
    return _fixtureResponse('search_related.json');
  }
  return const MusicFeedHttpResponse(status: 404, body: '{}');
}

void main() {
  test('YouTube 匿名推荐池：主题榜单 + 新歌 + 相关推荐 2:1:1 去重，过滤直播', () async {
    final transport = FakeMusicFeedTransport(_recommendationHandler);
    final identity = MemoryYoutubeIdentityStore();
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: identity,
      now: () => DateTime(2026, 12, 23, 12),
    );
    expect(source.info.id, 'youtube');
    expect(source.info.name, 'YouTube');
    expect(source.info.requiresConfig, isFalse);
    expect(source.info.supportsLyrics, isFalse);

    final page = await source.fetchRecommendations(
      const MusicFeedQuery(limit: 9),
    );
    expect(page.items.map((item) => item.id), [
      'v1',
      'v2',
      'v3',
      'v4',
      'v6',
      'v5',
    ]);
    expect(page.hasMore, isFalse);
    final first = page.items.first;
    expect(first.title, '榜单视频一');
    expect(first.artist, '频道甲');
    expect(first.duration, const Duration(seconds: 210));
    expect(first.coverUrl, 'https://i.ytimg.com/vi/v1/hqdefault.jpg');
    expect(first.coverHeaders['User-Agent'], contains('Mozilla/5.0'));
    expect(first.source, 'YouTube');
    expect(page.items[3].title, '相关视频四');
    expect(page.items[3].artist, '频道己');
    expect(identity.identity.rotation, 1);

    expect(transport.requests, hasLength(3));
    final firstRequest = transport.requests[0];
    expect(_path(firstRequest), 'search');
    final firstBody = _body(firstRequest);
    expect(firstBody['query'], youtubeChartDefinitions[0].query);
    expect((firstBody['context'] as Map)['client']['clientName'], 'WEB');
    expect(
      (firstBody['context'] as Map)['client']['visitorData'],
      'test-visitor',
    );
    expect(firstRequest.headers['Cookie'], isNull);
    expect(firstRequest.headers['X-Goog-Visitor-Id'], 'test-visitor');
    final nextRequest = transport.requests[2];
    expect(_path(nextRequest), 'next');
    expect(_body(nextRequest)['videoId'], 'v1');
    await source.close();
  });

  test('YouTube 匿名推荐池：轮换计数改变搜索主题、相关推荐种子与池起点', () async {
    final transport = FakeMusicFeedTransport(_recommendationHandler);
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(
        const YoutubeAnonymousIdentity(
          visitorData: 'test-visitor',
          rotation: 1,
        ),
      ),
      now: () => DateTime(2026, 12, 23, 12),
    );
    final page = await source.fetchRecommendations(
      const MusicFeedQuery(limit: 9),
    );
    expect(page.items.map((item) => item.id), [
      'v4',
      'v6',
      'v5',
      'v1',
      'v2',
      'v3',
    ]);
    expect(
      _body(transport.requests[0])['query'],
      youtubeChartDefinitions[1].query,
    );
    expect(
      _body(transport.requests[1])['query'],
      youtubeRecommendationQueries[1],
    );
    final next = transport.requests.firstWhere((r) => _path(r) == 'next');
    expect(_body(next)['videoId'], 'v2');
    await source.close();
  });

  test('YouTube 登录后推荐：喜欢视频作为种子并携带 Cookie / SAPISIDHASH，失败回退匿名池', () async {
    final transport = FakeMusicFeedTransport((request) {
      final path = _path(request);
      if (path == 'browse') {
        expect(request.headers['Cookie'], contains('SAPISID=sapisid-value'));
        expect(request.headers['Authorization'], startsWith('SAPISIDHASH '));
        expect(request.headers['X-Origin'], 'https://www.youtube.com');
        expect(_body(request)['browseId'], 'VLLL');
        return _fixtureResponse('liked_tracks.json');
      }
      if (path == 'next') return _fixtureResponse('search_related.json');
      return _recommendationHandler(request);
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      credentialProvider: () => _credential().toJsonString(),
      now: () => DateTime(2026, 12, 23, 12),
    );
    final page = await source.fetchRecommendations(
      const MusicFeedQuery(limit: 9),
    );
    expect(page.items.map((item) => item.id), [
      'v1',
      'v2',
      'v3',
      'v4',
      'v6',
      'v5',
    ]);
    final browse = transport.requests.firstWhere((r) => _path(r) == 'browse');
    expect(browse.headers['Authorization'], startsWith('SAPISIDHASH '));
    expect(browse.headers['Cookie'], contains('SID=sid-value'));
    await source.close();

    final fallbackTransport = FakeMusicFeedTransport((request) {
      if (_path(request) == 'browse') {
        return const MusicFeedHttpResponse(status: 401, body: '{}');
      }
      return _recommendationHandler(request);
    });
    final fallback = YoutubeMusicFeedSource(
      transport: fallbackTransport,
      identityStore: MemoryYoutubeIdentityStore(),
      credentialProvider: () => _credential().toJsonString(),
      now: () => DateTime(2026, 12, 23, 12),
    );
    final fallbackPage = await fallback.fetchRecommendations(
      const MusicFeedQuery(limit: 9),
    );
    expect(fallbackPage.items.map((item) => item.id), [
      'v1',
      'v2',
      'v3',
      'v4',
      'v6',
      'v5',
    ]);
    final next = fallbackTransport.requests.firstWhere(
      (r) => _path(r) == 'next',
    );
    expect(_body(next)['videoId'], 'v1');
    await fallback.close();
  });

  test('YouTube 播放：AAC 优先与码率排序、请求头、过期时间与登录回退匿名流', () async {
    final transport = FakeMusicFeedTransport((request) {
      final path = _path(request);
      if (path == 'player') {
        if ((request.headers['Cookie'] ?? '').isNotEmpty) {
          return const MusicFeedHttpResponse(status: 401, body: '{}');
        }
        return _fixtureResponse('player_audio.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      now: () => DateTime(2026, 12, 23, 12),
    );
    final playback = await source.resolvePlayback('v1');
    expect(
      playback.streamUrl,
      'https://rr1---sn.googlevideo.com/videoplayback?id=aac128&expire=1798000000',
    );
    expect(playback.headers['User-Agent'], contains('youtube.vr.oculus'));
    expect(playback.headers['Referer'], 'https://www.youtube.com/');
    expect(playback.expiresAt?.millisecondsSinceEpoch, 1798000000 * 1000);
    expect(playback.preview, isFalse);
    final playerBody = _body(transport.requests.single);
    expect(
      (playerBody['context'] as Map)['client']['clientName'],
      'ANDROID_VR',
    );
    await source.close();

    final fallbackTransport = FakeMusicFeedTransport((request) {
      if (_path(request) != 'player') {
        return const MusicFeedHttpResponse(status: 404, body: '{}');
      }
      if ((request.headers['Cookie'] ?? '').isNotEmpty) {
        return const MusicFeedHttpResponse(status: 401, body: '{}');
      }
      return _fixtureResponse('player_audio.json');
    });
    final loggedIn = YoutubeMusicFeedSource(
      transport: fallbackTransport,
      identityStore: MemoryYoutubeIdentityStore(),
      credentialProvider: () => _credential().toJsonString(),
      now: () => DateTime(2026, 12, 23, 12),
    );
    final result = await loggedIn.resolvePlayback('v1');
    expect(result.streamUrl, contains('id=aac128'));
    expect(fallbackTransport.requests, hasLength(2));
    expect(
      fallbackTransport.requests[0].headers['Authorization'],
      startsWith('SAPISIDHASH '),
    );
    expect(fallbackTransport.requests[1].headers['Cookie'], isNull);
    await loggedIn.close();
  });

  test('YouTube 播放：直播、会员、年龄、地区限制映射为可读错误', () async {
    final fixtures = {
      'live': ('player_live.json', '直播暂不支持播放'),
      'members': ('player_members.json', '该视频需要频道会员，暂不支持播放'),
      'age': ('player_age.json', '该视频有年龄限制，暂不支持播放'),
      'region': ('player_region.json', '该视频在当前地区不可用'),
    };
    for (final entry in fixtures.entries) {
      final transport = FakeMusicFeedTransport((request) {
        if (_path(request) == 'player') {
          return _fixtureResponse(entry.value.$1);
        }
        return const MusicFeedHttpResponse(status: 404, body: '{}');
      });
      final source = YoutubeMusicFeedSource(
        transport: transport,
        identityStore: MemoryYoutubeIdentityStore(),
      );
      await expectLater(
        source.resolvePlayback(entry.key),
        throwsA(
          isA<MusicFeedException>().having(
            (error) => error.message,
            'message',
            entry.value.$2,
          ),
        ),
      );
      await source.close();
    }
  });

  test('YouTube 推荐歌单：主题搜索轮换、关键词搜索与 continuation 分页', () async {
    final transport = FakeMusicFeedTransport((request) {
      if (_path(request) != 'search') {
        return const MusicFeedHttpResponse(status: 404, body: '{}');
      }
      final body = _body(request);
      if (body['continuation'] == 'pl-cursor') {
        return _fixtureResponse('search_playlists_page2.json');
      }
      return _fixtureResponse('search_playlists.json');
    });
    final identity = MemoryYoutubeIdentityStore();
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: identity,
      now: () => DateTime(2026, 12, 23, 12),
    );
    final page = await source.fetchPlaylists(offset: 0, limit: 20);
    expect(page.items.map((item) => item.id), ['PL1', 'PL2']);
    expect(page.items.first.title, '华语精选歌单');
    expect(page.items.first.owner, '歌单作者甲');
    expect(page.items.first.trackCount, 70);
    expect(
      page.items.first.coverUrl,
      'https://i.ytimg.com/vi/PL1/hqdefault.jpg',
    );
    expect(page.hasMore, isFalse);
    expect(identity.identity.rotation, 1);
    final queries = [
      for (final request in transport.requests) _body(request)['query'],
    ];
    expect(queries, [youtubePlaylistQueries[0], youtubePlaylistQueries[1]]);
    expect(
      _body(transport.requests.first)['params'],
      youtubePlaylistSearchParams,
    );

    transport.requests.clear();
    final search = await source.searchPlaylists('华语', offset: 0, limit: 20);
    expect(search.items.map((item) => item.id), ['PL1', 'PL2']);
    expect(search.nextCursor, 'pl-cursor');
    expect(search.hasMore, isTrue);
    final next = await source.searchPlaylists(
      '华语',
      offset: 2,
      limit: 20,
      cursor: 'pl-cursor',
    );
    expect(next.items.map((item) => item.id), ['PL3']);
    expect(next.hasMore, isFalse);
    expect(_body(transport.requests[1])['continuation'], 'pl-cursor');
    await source.close();
  });

  test('YouTube 公开歌单详情：continuation 分页', () async {
    final transport = FakeMusicFeedTransport((request) {
      if (_path(request) != 'browse') {
        return const MusicFeedHttpResponse(status: 404, body: '{}');
      }
      final body = _body(request);
      if (body['continuation'] == 'detail-cursor') {
        return _fixtureResponse('playlist_detail_page2.json');
      }
      expect(body['browseId'], 'VLPL1');
      return _fixtureResponse('playlist_detail.json');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
    );
    final first = await source.fetchPlaylistTracks(
      'PL1',
      offset: 0,
      limit: 100,
    );
    expect(first.items.map((item) => item.id), ['v6', 'v7']);
    expect(first.items.first.title, '歌单歌曲一');
    expect(first.items.first.artist, '频道甲');
    expect(first.items.first.duration, const Duration(seconds: 225));
    expect(first.hasMore, isTrue);
    expect(first.nextCursor, 'detail-cursor');
    final second = await source.fetchPlaylistTracks(
      'PL1',
      offset: 2,
      limit: 100,
      cursor: 'detail-cursor',
    );
    expect(second.items.map((item) => item.id), ['v8']);
    expect(second.hasMore, isFalse);
    await source.close();
  });

  test('YouTube 榜单：12 个内置主题榜单与搜索 continuation 分页', () async {
    final transport = FakeMusicFeedTransport((request) {
      if (_path(request) != 'search') {
        return const MusicFeedHttpResponse(status: 404, body: '{}');
      }
      final body = _body(request);
      if (body['continuation'] == 'chart-cursor') {
        return _fixtureResponse('search_chart_page2.json');
      }
      expect(body['query'], youtubeChartDefinitions[0].query);
      return _fixtureResponse('search_chart_page1.json');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      now: () => DateTime(2026, 12, 23, 12),
    );
    final directory = await source.fetchCharts();
    expect(directory.items, hasLength(12));
    expect(directory.items.first.id, 'popular-mv');
    expect(directory.items.first.title, '音乐热门 MV');
    expect(directory.items.last.id, 'instrumental');

    final page = await source.fetchChartTracks(
      'popular-mv',
      offset: 0,
      limit: 100,
    );
    expect(page.items.map((item) => item.id), ['c1', 'c2', 'c3']);
    expect(page.hasMore, isFalse);
    expect(page.chart?.title, '音乐热门 MV');
    expect(page.chart?.trackCount, 3);
    expect(page.chart?.coverUrl, 'https://i.ytimg.com/vi/c1/hqdefault.jpg');
    expect(transport.requests, hasLength(2));
    expect(_body(transport.requests[1])['continuation'], 'chart-cursor');
    await source.close();
  });
}
