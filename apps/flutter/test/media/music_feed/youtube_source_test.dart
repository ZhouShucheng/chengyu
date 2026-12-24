import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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

bool _isMediaProbeRequest(MusicFeedHttpRequest request) {
  if (request.method != 'GET') return false;
  final uri = Uri.tryParse(request.url);
  if (uri == null) return false;
  final host = uri.host.toLowerCase();
  if (host != 'googlevideo.com' && !host.endsWith('.googlevideo.com')) {
    return false;
  }
  final path = uri.path.toLowerCase();
  return !path.endsWith('.m3u8') &&
      !path.contains('hls_playlist') &&
      !path.contains('hls_variant');
}

MusicFeedHttpResponse _probeOk() => MusicFeedHttpResponse(
  status: 206,
  body: '',
  headers: const {'content-type': 'audio/mp4'},
  bodyBytes: Uint8List.fromList(const [1, 2, 3, 4]),
);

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
      if (_isMediaProbeRequest(request)) return _probeOk();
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
    expect(playback.headers['User-Agent'], contains('Safari'));
    expect(playback.headers['Referer'], 'https://www.youtube.com/');
    expect(playback.expiresAt?.millisecondsSinceEpoch, 1798000000 * 1000);
    expect(playback.preview, isFalse);
    final firstPlayer = transport.requests.firstWhere(
      (request) => _path(request) == 'player',
    );
    expect(
      firstPlayer.headers['Range'],
      isNull,
      reason: 'player 请求不应带媒体探测 Range',
    );
    final probe = transport.requests.firstWhere(_isMediaProbeRequest);
    expect(probe.headers['Range'], 'bytes=0-1023');
    expect(probe.headers['User-Agent'], contains('Safari'));
    expect(probe.headers['Cookie'], isNull);
    final playerBody = _body(firstPlayer);
    expect((playerBody['context'] as Map)['client']['clientName'], 'VISIONOS');
    await source.close();

    final fallbackTransport = FakeMusicFeedTransport((request) {
      if (_isMediaProbeRequest(request)) return _probeOk();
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
    final playerRequests = fallbackTransport.requests
        .where((request) => _path(request) == 'player')
        .toList();
    expect(playerRequests, hasLength(4));
    expect(
      playerRequests[0].headers['Authorization'],
      startsWith('SAPISIDHASH '),
    );
    expect(playerRequests[0].headers['Cookie'], isNotNull);
    expect(playerRequests[0].headers['Cookie'], contains('SAPISID'));
    expect(playerRequests[1].headers['Cookie'], isNotNull);
    expect(playerRequests[2].headers['X-Youtube-Bootstrap-Logged-In'], 'true');
    expect(playerRequests[3].headers['Cookie'], isNull);
    expect(
      (_body(playerRequests[3])['context'] as Map)['client']['clientName'],
      'VISIONOS',
    );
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

  test('YouTube 播放：首个客户端机器人校验或无直链时回退下一个客户端', () async {
    final requests = <MusicFeedHttpRequest>[];
    final transport = FakeMusicFeedTransport((request) {
      requests.add(request);
      if (_isMediaProbeRequest(request)) return _probeOk();
      if (_path(request) != 'player') {
        return const MusicFeedHttpResponse(status: 404, body: '{}');
      }
      final client = (_body(request)['context'] as Map)['client']['clientName'];
      if (client == 'VISIONOS') {
        return fakeFeedJson({
          'playabilityStatus': {
            'status': 'LOGIN_REQUIRED',
            'reason': '请登录，以便我们确认你不是聊天机器人',
          },
          'videoDetails': {'videoId': 'v1'},
        });
      }
      if (client == 'IOS_PRODUCER') {
        return fakeFeedJson({
          'playabilityStatus': {'status': 'OK'},
          'streamingData': {
            'adaptiveFormats': [
              {
                'itag': 140,
                'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                'bitrate': 128000,
                'url': 'https://rr1---sn.googlevideo.com/videoplayback?id=ios&expire=1798000000',
              },
            ],
          },
        });
      }
      return _fixtureResponse('player_audio.json');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      now: () => DateTime(2026, 12, 23, 12),
    );
    final playback = await source.resolvePlayback('v1');
    expect(playback.streamUrl, contains('id=ios'));
    expect(playback.headers['User-Agent'], contains('youtubeproducer'));
    final players = requests
        .where((request) => _path(request) == 'player')
        .toList();
    expect(players, hasLength(2));
    expect(
      (_body(players[0])['context'] as Map)['client']['clientName'],
      'VISIONOS',
    );
    expect(
      (_body(players[1])['context'] as Map)['client']['clientName'],
      'IOS_PRODUCER',
    );
    await source.close();
  });

  test('YouTube 播放：登录态客户端与匿名客户端都被机器人校验时提示会话验证', () async {
    final requests = <MusicFeedHttpRequest>[];
    final transport = FakeMusicFeedTransport((request) {
      requests.add(request);
      if (_path(request) != 'player') {
        return const MusicFeedHttpResponse(status: 404, body: '{}');
      }
      final body = _body(request);
      final client = (body['context'] as Map)['client']['clientName'];
      if (client == 'WEB_EMBEDDED_PLAYER' || client == 'WEB') {
        return fakeFeedJson({
          'playabilityStatus': {
            'status': 'LOGIN_REQUIRED',
            'reason': '请登录，以便我们确认你不是聊天机器人',
          },
        });
      }
      return fakeFeedJson({
        'playabilityStatus': {
          'status': 'LOGIN_REQUIRED',
          'reason': '请登录，以便我们确认你不是聊天机器人',
        },
      });
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      credentialProvider: () => _credential().toJsonString(),
    );
    await expectLater(
      source.resolvePlayback('v1'),
      throwsA(
        isA<MusicFeedException>().having(
          (error) => error.message,
          'message',
          'YouTube 要求登录验证，请重新粘贴当前浏览器的完整 Cookie，或切换网络后重试',
        ),
      ),
    );
    final playerRequests = requests
        .where((request) => _path(request) == 'player')
        .toList();
    expect(playerRequests, hasLength(6));
    expect(
      playerRequests[0].headers['Authorization'],
      startsWith('SAPISIDHASH '),
    );
    expect(playerRequests[0].headers['Cookie'], isNotNull);
    expect(playerRequests[3].headers['Cookie'], isNull);
    final requestCount = requests.length;
    await expectLater(
      source.resolvePlayback('v1'),
      throwsA(
        isA<MusicFeedException>().having(
          (error) => error.message,
          'message',
          'YouTube 要求登录验证，请重新粘贴当前浏览器的完整 Cookie，或切换网络后重试',
        ),
      ),
    );
    expect(requests, hasLength(requestCount));
    await source.close();
  });

  test('YouTube 匿名身份：从首页获取并持久化 visitorData，响应 visitorData 同步更新', () async {
    final identity = MemoryYoutubeIdentityStore(
      const YoutubeAnonymousIdentity(),
    );
    final transport = FakeMusicFeedTransport((request) {
      if (request.method == 'GET' && request.url == 'https://www.youtube.com') {
        return MusicFeedHttpResponse(
          status: 200,
          body: '<html>"INNERTUBE_API_KEY":"key-1","INNERTUBE_CLIENT_VERSION":"2.20261222.00.00","VISITOR_DATA":"home-visitor"</html>',
        );
      }
      if (_path(request) == 'search') {
        final body = _body(request);
        final client = (body['context'] as Map)['client'];
        if (body['query'] == youtubeChartDefinitions[0].query) {
          expect(client['visitorData'], 'home-visitor');
          expect(request.headers['X-Goog-Visitor-Id'], 'home-visitor');
          final ranking = jsonDecode(
            _fixture('search_ranking.json'),
          ) as Map<String, dynamic>;
          ranking['responseContext'] = {'visitorData': 'fresh-visitor'};
          return MusicFeedHttpResponse(status: 200, body: jsonEncode(ranking));
        }
        if (body['query'] == youtubeRecommendationQueries[0]) {
          expect(client['visitorData'], 'fresh-visitor');
          expect(request.headers['X-Goog-Visitor-Id'], 'fresh-visitor');
          final latest = jsonDecode(
            _fixture('search_latest.json'),
          ) as Map<String, dynamic>;
          latest['responseContext'] = {'visitorData': 'fresh-visitor'};
          return MusicFeedHttpResponse(status: 200, body: jsonEncode(latest));
        }
      }
      if (_path(request) == 'next') {
        final body = _body(request);
        expect(
          (body['context'] as Map)['client']['visitorData'],
          'fresh-visitor',
        );
        expect(request.headers['X-Goog-Visitor-Id'], 'fresh-visitor');
        return _fixtureResponse('search_related.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: identity,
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
    await Future<void>.delayed(Duration.zero);
    expect(identity.identity.visitorData, 'fresh-visitor');
    expect(transport.requests.first.method, 'GET');
    await source.close();
  });

  test(
    'YouTube 登录态播放：读取登录首页会话并携带会话 visitorData / 上下文 / Cookie 命中内嵌直链',
    () async {
      const sessionHtml = '''
<html><script>ytcfg.set({"INNERTUBE_API_KEY":"login-key","INNERTUBE_CLIENT_VERSION":"2.20261223.00.00","VISITOR_DATA":"login-visitor","LOGGED_IN":true,"SESSION_INDEX":2,"DELEGATED_SESSION_ID":"delegated-1","STS":20802,"INNERTUBE_CONTEXT":{"client":{"clientName":"WEB","clientVersion":"2.20261223.00.00","hl":"zh-CN","gl":"US","userAgent":"Mozilla/5.0","visitorData":"login-visitor","platform":"DESKTOP"}}});</script></html>
''';
      final transport = FakeMusicFeedTransport((request) {
        if (request.method == 'GET' &&
            request.url == 'https://www.youtube.com') {
          expect(request.headers['Cookie'], contains('SAPISID=sapisid-value'));
          expect(request.headers['Authorization'], isNull);
          return const MusicFeedHttpResponse(status: 200, body: sessionHtml);
        }
        if (_path(request) == 'player') {
          expect(request.url, contains('key=login-key'));
          final body = _body(request);
          final context = body['context'] as Map;
          final client = context['client'] as Map;
          if (client['clientName'] == 'WEB_CREATOR') {
            expect(client['clientVersion'], youtubeWebCreatorClientVersion);
            expect(client['visitorData'], 'login-visitor');
            expect(request.headers['X-YouTube-Client-Name'], '62');
            expect(
              request.headers['X-YouTube-Client-Version'],
              youtubeWebCreatorClientVersion,
            );
            expect(
              request.headers['Cookie'],
              contains('SAPISID=sapisid-value'),
            );
            expect(
              request.headers['Authorization'],
              startsWith('SAPISIDHASH '),
            );
            expect(request.headers['User-Agent'], contains('Safari'));
            return fakeFeedJson({
              'playabilityStatus': {
                'status': 'LOGIN_REQUIRED',
                'reason': '请登录',
              },
            });
          }
          expect(client['clientName'], 'WEB_EMBEDDED_PLAYER');
          expect(client['clientVersion'], '2.20261223.00.00');
          expect(client['visitorData'], 'login-visitor');
          expect(client['platform'], 'DESKTOP');
          expect(
            (context['thirdParty'] as Map)['embedUrl'],
            contains('reddit'),
          );
          expect(request.headers['X-Goog-Visitor-Id'], 'login-visitor');
          expect(request.headers['Cookie'], contains('SAPISID=sapisid-value'));
          expect(request.headers['Authorization'], startsWith('SAPISIDHASH '));
          expect(request.headers['X-Youtube-Bootstrap-Logged-In'], 'true');
          expect(request.headers['X-Goog-AuthUser'], '2');
          expect(request.headers['X-Goog-PageId'], 'delegated-1');
          expect(request.headers['X-YouTube-Client-Name'], '56');
          expect(
            (body['playbackContext']
                as Map)['contentPlaybackContext']['signatureTimestamp'],
            20802,
          );
          expect(body['contentCheckOk'], isTrue);
          expect(body['racyCheckOk'], isTrue);
          return _fixtureResponse('player_audio.json');
        }
        if (_isMediaProbeRequest(request)) return _probeOk();
        return const MusicFeedHttpResponse(status: 404, body: '{}');
      });
      final source = YoutubeMusicFeedSource(
        transport: transport,
        identityStore: MemoryYoutubeIdentityStore(),
        credentialProvider: () => _credential().toJsonString(),
        now: () => DateTime(2026, 12, 23, 12),
      );
      final playback = await source.resolvePlayback('v1');
      expect(playback.streamUrl, contains('id=aac128'));
      expect(playback.headers['User-Agent'], contains('Safari'));
      expect(
        transport.requests.where(
          (request) =>
              request.method == 'GET' &&
              request.url == 'https://www.youtube.com',
        ),
        hasLength(1),
      );
      await source.resolvePlayback('v1');
      expect(
        transport.requests.where(
          (request) =>
              request.method == 'GET' &&
              request.url == 'https://www.youtube.com',
        ),
        hasLength(1),
      );
      await source.close();
    },
  );

  test('YouTube 登录态播放：WEB_SAFARI 返回 HLS 时解析音频子清单并取路径过期时间', () async {
    const sessionHtml =
        '<html>"INNERTUBE_API_KEY":"key-1",'
        '"INNERTUBE_CLIENT_VERSION":"2.20261223.00.00",'
        '"VISITOR_DATA":"login-visitor"</html>';
    const manifestUrl =
        'https://manifest.googlevideo.com/api/manifest/hls_playlist/'
        'expire/1798031683/id/abc/playlist/index.m3u8';
    const manifest = '''
#EXTM3U
#EXT-X-MEDIA:URI="audio-low.m3u8",TYPE=AUDIO,GROUP-ID="low",DEFAULT=YES,AUTOSELECT=YES
#EXT-X-MEDIA:URI="audio-high.m3u8",TYPE=AUDIO,GROUP-ID="high",DEFAULT=YES,AUTOSELECT=YES
#EXT-X-STREAM-INF:BANDWIDTH=300000,AUDIO="low"
video-low.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=1200000,AUDIO="high"
video-high.m3u8
''';
    final transport = FakeMusicFeedTransport((request) {
      if (request.method == 'GET' && request.url == 'https://www.youtube.com') {
        return const MusicFeedHttpResponse(status: 200, body: sessionHtml);
      }
      if (request.method == 'GET' && request.url == manifestUrl) {
        expect(request.headers['Cookie'], isNull);
        expect(request.headers['User-Agent'], contains('Safari'));
        return const MusicFeedHttpResponse(status: 200, body: manifest);
      }
      if (request.method == 'GET' &&
          request.url.endsWith('/playlist/audio-high.m3u8')) {
        expect(request.headers['Cookie'], isNull);
        expect(request.headers['User-Agent'], contains('Safari'));
        expect(request.headers['Origin'], 'https://www.youtube.com');
        expect(request.headers['Range'], isNull);
        return const MusicFeedHttpResponse(
          status: 200,
          body:
              '#EXTM3U\n#EXTINF:10,\n'
              'https://rr1---sn.googlevideo.com/videoplayback?id=seg-audio\n'
              '#EXT-X-ENDLIST\n',
        );
      }
      if (_isMediaProbeRequest(request)) {
        expect(request.url, contains('id=seg-audio'));
        expect(request.headers['Range'], 'bytes=0-1023');
        expect(request.headers['Origin'], 'https://www.youtube.com');
        return _probeOk();
      }
      if (_path(request) == 'player') {
        final client = (_body(request)['context'] as Map)['client'] as Map;
        if (client['clientName'] == 'WEB_CREATOR') {
          return fakeFeedJson({
            'playabilityStatus': {'status': 'LOGIN_REQUIRED', 'reason': '请登录'},
          });
        }
        if (client['clientName'] == 'WEB_EMBEDDED_PLAYER') {
          return fakeFeedJson({
            'playabilityStatus': {'status': 'OK'},
            'streamingData': {
              'adaptiveFormats': [
                {
                  'itag': 140,
                  'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                  'bitrate': 128000,
                  'signatureCipher': 's=abc&url=https%3A%2F%2Fexample.com',
                },
              ],
            },
          });
        }
        expect(client['clientName'], 'WEB');
        expect(client['visitorData'], 'login-visitor');
        expect(request.headers['X-YouTube-Client-Name'], '1');
        expect(request.headers['X-YouTube-Client-Version'], '2.20261223.00.00');
        return fakeFeedJson({
          'playabilityStatus': {'status': 'OK'},
          'streamingData': {'hlsManifestUrl': manifestUrl},
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      credentialProvider: () => _credential().toJsonString(),
      now: () => DateTime(2026, 12, 23, 12),
    );
    final playback = await source.resolvePlayback('v1');
    expect(playback.streamUrl, endsWith('/playlist/audio-high.m3u8'));
    expect(playback.expiresAt?.millisecondsSinceEpoch, 1798031683 * 1000);
    expect(playback.headers['User-Agent'], contains('Safari'));
    expect(
      transport.requests.where((request) => _path(request) == 'player'),
      hasLength(3),
    );
    await source.close();
  });

  test('YouTube 登录态播放：embed 页 visitor 与 encryptedHostFlags 命中内嵌直链', () async {
    const embedUrl = 'https://www.youtube.com/embed/v1?html5=1';
    const embedJsUrl = 'https://www.youtube.com/s/player/embed.js';
    const embedHtml = '''
<html><script>ytcfg.set({"INNERTUBE_API_KEY":"embed-key","INNERTUBE_CLIENT_VERSION":"2.20261223.00.00","VISITOR_DATA":"embed-visitor","LOGGED_IN":true,"INNERTUBE_CONTEXT":{"client":{"clientName":"WEB_EMBEDDED_PLAYER","clientVersion":"2.20261223.00.00","hl":"zh-CN","gl":"US","userAgent":"Safari","visitorData":"embed-visitor","originalUrl":"https://www.youtube.com/embed/v1?html5=1","browserName":"Safari","deviceMake":"Apple"}},"WEB_PLAYER_CONTEXT_CONFIGS":{"WEB_PLAYER_CONTEXT_CONFIG_ID_EMBEDDED_PLAYER":{"jsUrl":"/s/player/embed.js","encryptedHostFlags":"flags-123"}}});</script></html>
''';
    final transport = FakeMusicFeedTransport((request) {
      if (request.method == 'GET' && request.url == embedUrl) {
        expect(request.headers['Cookie'], contains('SAPISID=sapisid-value'));
        expect(request.headers['User-Agent'], contains('Safari'));
        expect(request.headers['Referer'], 'https://www.reddit.com/');
        return const MusicFeedHttpResponse(status: 200, body: embedHtml);
      }
      if (request.method == 'GET' && request.url == embedJsUrl) {
        expect(request.headers['Cookie'], isNull);
        expect(request.headers['User-Agent'], contains('Safari'));
        return const MusicFeedHttpResponse(
          status: 200,
          body: 'var x={signatureTimestamp:20999};',
        );
      }
      if (_path(request) == 'player') {
        final body = _body(request);
        final context = body['context'] as Map;
        final client = context['client'] as Map;
        if (client['clientName'] == 'WEB_CREATOR') {
          return fakeFeedJson({
            'playabilityStatus': {'status': 'LOGIN_REQUIRED', 'reason': '请登录'},
          });
        }
        expect(request.url, contains('key=embed-key'));
        expect(client['clientName'], 'WEB_EMBEDDED_PLAYER');
        expect(client['clientVersion'], '2.20261223.00.00');
        expect(client['visitorData'], 'embed-visitor');
        expect(client['originalUrl'], embedUrl);
        expect(client['browserName'], 'Safari');
        expect(client['deviceMake'], 'Apple');
        expect((context['thirdParty'] as Map)['embedUrl'], contains('reddit'));
        expect(request.headers['X-Goog-Visitor-Id'], 'embed-visitor');
        expect(request.headers['Cookie'], contains('SAPISID=sapisid-value'));
        expect(request.headers['Authorization'], startsWith('SAPISIDHASH '));
        expect(request.headers['X-Youtube-Bootstrap-Logged-In'], 'true');
        expect(request.headers['X-YouTube-Client-Name'], '56');
        final playbackContext =
            (body['playbackContext'] as Map)['contentPlaybackContext'] as Map;
        expect(playbackContext['encryptedHostFlags'], 'flags-123');
        expect(playbackContext['signatureTimestamp'], 20999);
        expect(body['contentCheckOk'], isTrue);
        return _fixtureResponse('player_audio.json');
      }
      if (_isMediaProbeRequest(request)) return _probeOk();
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      credentialProvider: () => _credential().toJsonString(),
      now: () => DateTime(2026, 12, 23, 12),
    );
    final playback = await source.resolvePlayback('v1');
    expect(playback.streamUrl, contains('id=aac128'));
    expect(playback.headers['User-Agent'], contains('Safari'));
    await source.resolvePlayback('v1');
    expect(
      transport.requests.where((request) => request.url == embedUrl),
      hasLength(1),
    );
    expect(
      transport.requests.where((request) => request.url == embedJsUrl),
      hasLength(1),
    );
    await source.close();
  });

  test(
    'YouTube 登录态播放：内嵌 / Safari 未拿到直链时回退 TVHTML5 + Cookie + STS 直链',
    () async {
      const embedUrl = 'https://www.youtube.com/embed/v1?html5=1';
      const tvJsUrl = 'https://www.youtube.com/s/player/tv.js';
      const sessionHtml =
          '<html>"INNERTUBE_API_KEY":"home-key",'
          '"INNERTUBE_CLIENT_VERSION":"2.20261223.00.00",'
          '"VISITOR_DATA":"login-visitor","STS":20802,'
          '"INNERTUBE_CONTEXT":{"client":{"clientName":"WEB",'
          '"clientVersion":"2.20261223.00.00","hl":"zh-CN","gl":"US",'
          '"userAgent":"Mozilla/5.0","visitorData":"login-visitor"}}</html>';
      const tvHtml = '''
<html><script>ytcfg.set({"INNERTUBE_API_KEY":"tv-key","INNERTUBE_CLIENT_VERSION":"7.20261220.19.00","VISITOR_DATA":"tv-visitor","LOGGED_IN":true,"SESSION_INDEX":1,"INNERTUBE_CONTEXT":{"client":{"clientName":"TVHTML5","clientVersion":"7.20261220.19.00","hl":"zh-CN","gl":"US","userAgent":"Tizen","visitorData":"tv-visitor","deviceMake":"Samsung","deviceModel":"SmartTV","osName":"Tizen","osVersion":"2.4.0","browserName":"Safari","originalUrl":"https://www.youtube.com/tv"}},"WEB_PLAYER_CONTEXT_CONFIGS":{"WEB_PLAYER_CONTEXT_CONFIG_ID_LIVING_ROOM_WATCH":{"jsUrl":"/s/player/tv.js"}}});</script></html>
''';
      final transport = FakeMusicFeedTransport((request) {
        if (request.method == 'GET' && request.url == embedUrl) {
          return const MusicFeedHttpResponse(status: 404, body: '{}');
        }
        if (request.method == 'GET' &&
            request.url == 'https://www.youtube.com') {
          return const MusicFeedHttpResponse(status: 200, body: sessionHtml);
        }
        if (request.method == 'GET' &&
            request.url == 'https://www.youtube.com/tv') {
          expect(request.headers['Cookie'], contains('SAPISID=sapisid-value'));
          expect(request.headers['User-Agent'], contains('SMART-TV'));
          return const MusicFeedHttpResponse(status: 200, body: tvHtml);
        }
        if (request.method == 'GET' && request.url == tvJsUrl) {
          expect(request.headers['Cookie'], isNull);
          expect(request.headers['User-Agent'], contains('SMART-TV'));
          return const MusicFeedHttpResponse(
            status: 200,
            body: 'var x={signatureTimestamp:20888};',
          );
        }
        if (_path(request) == 'player') {
          final body = _body(request);
          final client = (body['context'] as Map)['client'] as Map;
          if (client['clientName'] == 'WEB_CREATOR') {
            return fakeFeedJson({
              'playabilityStatus': {
                'status': 'LOGIN_REQUIRED',
                'reason': '请登录',
              },
            });
          }
          if (client['clientName'] == 'WEB_EMBEDDED_PLAYER' ||
              client['clientName'] == 'WEB') {
            if (client['clientName'] == 'WEB_EMBEDDED_PLAYER') {
              return fakeFeedJson({
                'playabilityStatus': {
                  'status': 'LOGIN_REQUIRED',
                  'reason': '请登录，以便我们确认你不是聊天机器人',
                },
              });
            }
            return fakeFeedJson({
              'playabilityStatus': {'status': 'OK'},
              'streamingData': {
                'serverAbrStreamingUrl':
                    'https://rr1---sn.googlevideo.com/videoplayback?id=sabr',
                'adaptiveFormats': [
                  {
                    'itag': 140,
                    'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                    'bitrate': 128000,
                  },
                ],
              },
            });
          }
          expect(client['clientName'], 'TVHTML5');
          expect(client['visitorData'], 'tv-visitor');
          expect(client['deviceMake'], 'Samsung');
          expect(client['osName'], 'Tizen');
          expect(request.url, contains('key=tv-key'));
          expect(request.headers['X-Goog-Visitor-Id'], 'tv-visitor');
          expect(request.headers['Cookie'], contains('SAPISID=sapisid-value'));
          expect(request.headers['Authorization'], startsWith('SAPISIDHASH '));
          expect(request.headers['X-Youtube-Bootstrap-Logged-In'], 'true');
          expect(request.headers['X-Goog-AuthUser'], '1');
          expect(request.headers['X-YouTube-Client-Name'], '7');
          expect(
            request.headers['X-YouTube-Client-Version'],
            '7.20261220.19.00',
          );
          expect(request.headers['User-Agent'], contains('SMART-TV'));
          final playbackContext =
              (body['playbackContext'] as Map)['contentPlaybackContext'] as Map;
          expect(playbackContext['signatureTimestamp'], 20888);
          return _fixtureResponse('player_audio.json');
        }
        if (_isMediaProbeRequest(request)) return _probeOk();
        return const MusicFeedHttpResponse(status: 404, body: '{}');
      });
      final source = YoutubeMusicFeedSource(
        transport: transport,
        identityStore: MemoryYoutubeIdentityStore(),
        credentialProvider: () => _credential().toJsonString(),
        now: () => DateTime(2026, 12, 23, 12),
      );
      final playback = await source.resolvePlayback('v1');
      expect(playback.streamUrl, contains('id=aac128'));
      expect(playback.headers['User-Agent'], contains('SMART-TV'));
      final players = transport.requests
          .where((request) => _path(request) == 'player')
          .toList();
      expect(players, hasLength(4));
      expect(
        players.map(
          (request) =>
              (_body(request)['context'] as Map)['client']['clientName'],
        ),
        ['WEB_CREATOR', 'WEB_EMBEDDED_PLAYER', 'WEB', 'TVHTML5'],
      );
      await source.close();
    },
  );

  test('YouTube 登录态播放：重新粘贴完整 Cookie 后清掉旧冷却并恢复播放', () async {
    final transport = FakeMusicFeedTransport((request) {
      if (_isMediaProbeRequest(request)) return _probeOk();
      if (_path(request) != 'player') {
        return const MusicFeedHttpResponse(status: 404, body: '{}');
      }
      final cookie = request.headers['Cookie'] ?? '';
      if (cookie.contains('__Secure-1PSIDTS=ts-value')) {
        return _fixtureResponse('player_audio.json');
      }
      return fakeFeedJson({
        'playabilityStatus': {
          'status': 'LOGIN_REQUIRED',
          'reason': '请登录，以便我们确认你不是聊天机器人',
        },
      });
    });
    var credentialJson = _credential().toJsonString();
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      credentialProvider: () => credentialJson,
      now: () => DateTime(2026, 12, 23, 12),
    );
    await expectLater(
      source.resolvePlayback('v1'),
      throwsA(
        isA<MusicFeedException>().having(
          (error) => error.message,
          'message',
          'YouTube 要求登录验证，请重新粘贴当前浏览器的完整 Cookie，或切换网络后重试',
        ),
      ),
    );
    final afterFirst = transport.requests.length;
    credentialJson = const YoutubeCredential(
      cookies: {
        'SAPISID': 'sapisid-value',
        'SID': 'sid-value',
        '__Secure-1PSIDTS': 'ts-value',
      },
      channelId: 'UC1',
      nickname: '测试频道',
    ).toJsonString();
    final playback = await source.resolvePlayback('v1');
    expect(playback.streamUrl, contains('id=aac128'));
    expect(transport.requests.length, greaterThan(afterFirst));
    final lastPlayer = transport.requests
        .where((request) => _path(request) == 'player')
        .last;
    expect(lastPlayer.headers['Cookie'], contains('1PSIDTS'));
    await source.close();
  });

  test('YouTube 登录态播放：TV 只返回 DRM 格式时跳过并回退匿名可用直链', () async {
    const embedUrl = 'https://www.youtube.com/embed/v1?html5=1';
    const tvHtml = '''
<html><script>ytcfg.set({"INNERTUBE_API_KEY":"tv-key","INNERTUBE_CLIENT_VERSION":"7.20261220.19.00","VISITOR_DATA":"tv-visitor","LOGGED_IN":true,"SESSION_INDEX":1,"STS":20888,"INNERTUBE_CONTEXT":{"client":{"clientName":"TVHTML5","clientVersion":"7.20261220.19.00","hl":"zh-CN","gl":"US","userAgent":"Tizen","visitorData":"tv-visitor","deviceMake":"Samsung","deviceModel":"SmartTV","osName":"Tizen","osVersion":"2.4.0","browserName":"Safari","originalUrl":"https://www.youtube.com/tv"}}});</script></html>
''';
    final transport = FakeMusicFeedTransport((request) {
      if (request.method == 'GET' && request.url == embedUrl) {
        return const MusicFeedHttpResponse(status: 404, body: '{}');
      }
      if (request.method == 'GET' && request.url == 'https://www.youtube.com') {
        return const MusicFeedHttpResponse(status: 404, body: '{}');
      }
      if (request.method == 'GET' &&
          request.url == 'https://www.youtube.com/tv') {
        return const MusicFeedHttpResponse(status: 200, body: tvHtml);
      }
      if (_isMediaProbeRequest(request)) {
        expect(request.url, contains('id=vision'));
        return _probeOk();
      }
      if (_path(request) == 'player') {
        final client =
            (_body(request)['context'] as Map)['client']['clientName'];
        if (client == 'WEB_CREATOR') {
          return fakeFeedJson({
            'playabilityStatus': {'status': 'OK'},
            'streamingData': {
              'serverAbrStreamingUrl':
                  'https://rr1---sn.googlevideo.com/videoplayback?id=sabr',
            },
          });
        }
        if (client == 'WEB_EMBEDDED_PLAYER' || client == 'WEB') {
          return fakeFeedJson({
            'playabilityStatus': {'status': 'OK'},
            'streamingData': {
              'serverAbrStreamingUrl':
                  'https://rr1---sn.googlevideo.com/videoplayback?id=sabr',
            },
          });
        }
        if (client == 'TVHTML5') {
          expect(request.headers['X-Goog-AuthUser'], '1');
          return fakeFeedJson({
            'playabilityStatus': {'status': 'OK'},
            'streamingData': {
              'licenseInfos': [
                {'licenseUrl': 'https://license.example/drm'},
              ],
              'adaptiveFormats': [
                {
                  'itag': 140,
                  'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                  'bitrate': 128000,
                  'url': 'https://rr1---sn.googlevideo.com/videoplayback?id=tv-drm',
                },
              ],
            },
          });
        }
        expect(client, 'VISIONOS');
        return fakeFeedJson({
          'playabilityStatus': {'status': 'OK'},
          'streamingData': {
            'adaptiveFormats': [
              {
                'itag': 140,
                'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                'bitrate': 128000,
                'url':
                    'https://rr1---sn.googlevideo.com/videoplayback?id=vision',
              },
            ],
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      credentialProvider: () => _credential().toJsonString(),
      now: () => DateTime(2026, 12, 23, 12),
    );
    final playback = await source.resolvePlayback('v1');
    expect(playback.streamUrl, contains('id=vision'));
    expect(playback.headers['User-Agent'], contains('Macintosh'));
    expect(
      transport.requests.where(
        (request) =>
            _isMediaProbeRequest(request) && request.url.contains('tv-drm'),
      ),
      isEmpty,
    );
    final players = transport.requests
        .where((request) => _path(request) == 'player')
        .map(
          (request) =>
              (_body(request)['context'] as Map)['client']['clientName'],
        )
        .toList();
    expect(players, [
      'WEB_CREATOR',
      'WEB_EMBEDDED_PLAYER',
      'WEB',
      'TVHTML5',
      'VISIONOS',
    ]);
    await source.close();
  });

  test('YouTube 播放：直链探测 403 时跳过该格式并继续同一客户端的下一个候选', () async {
    final transport = FakeMusicFeedTransport((request) {
      if (_isMediaProbeRequest(request)) {
        if (request.url.contains('id=aac128')) {
          return const MusicFeedHttpResponse(
            status: 403,
            body: '',
            headers: {'content-type': 'audio/mp4'},
          );
        }
        return _probeOk();
      }
      if (_path(request) == 'player') {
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
    expect(playback.streamUrl, contains('id=aac64'));
    final probes = transport.requests
        .where(_isMediaProbeRequest)
        .map((request) => request.url)
        .toList();
    expect(probes, hasLength(2));
    expect(probes[0], contains('id=aac128'));
    expect(probes[1], contains('id=aac64'));
    await source.close();
  });

  test('YouTube 播放：DRM 加密的 HLS 子清单不会交给播放器，继续回退下一个客户端', () async {
    const manifestUrl =
        'https://manifest.googlevideo.com/api/manifest/hls_playlist/'
        'expire/1798031683/id/hls/playlist/index.m3u8';
    const audioUrl =
        'https://manifest.googlevideo.com/api/manifest/hls_playlist/'
        'expire/1798031683/id/hls/playlist/audio-high.m3u8';
    const master = '''
#EXTM3U
#EXT-X-MEDIA:URI="audio-high.m3u8",TYPE=AUDIO,GROUP-ID="high",DEFAULT=YES,AUTOSELECT=YES
#EXT-X-STREAM-INF:BANDWIDTH=1200000,AUDIO="high"
video-high.m3u8
''';
    const encryptedChild = '''
#EXTM3U
#EXT-X-TARGETDURATION:10
#EXT-X-KEY:METHOD=SAMPLE-AES,URI="skd://fairplay"
#EXTINF:10,
segment.m4s
''';
    final transport = FakeMusicFeedTransport((request) {
      if (request.method == 'GET' && request.url == manifestUrl) {
        return const MusicFeedHttpResponse(status: 200, body: master);
      }
      if (request.method == 'GET' && request.url == audioUrl) {
        return const MusicFeedHttpResponse(status: 200, body: encryptedChild);
      }
      if (_isMediaProbeRequest(request)) {
        expect(request.url, contains('id=ios-good'));
        return _probeOk();
      }
      if (_path(request) == 'player') {
        final client =
            (_body(request)['context'] as Map)['client']['clientName'];
        if (client == 'VISIONOS') {
          return fakeFeedJson({
            'playabilityStatus': {'status': 'OK'},
            'streamingData': {'hlsManifestUrl': manifestUrl},
          });
        }
        if (client == 'IOS_PRODUCER') {
          return fakeFeedJson({
            'playabilityStatus': {'status': 'OK'},
            'streamingData': {
              'adaptiveFormats': [
                {
                  'itag': 140,
                  'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                  'bitrate': 128000,
                  'url': 'https://rr1---sn.googlevideo.com/videoplayback?id=ios-good',
                },
              ],
            },
          });
        }
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      now: () => DateTime(2026, 12, 23, 12),
    );
    final playback = await source.resolvePlayback('v1');
    expect(playback.streamUrl, contains('id=ios-good'));
    await source.close();
  });

  test('YouTube 播放：所有直链探测被拒绝或全部受 DRM 保护时给出明确错误', () async {
    final denied = FakeMusicFeedTransport((request) {
      if (_isMediaProbeRequest(request)) {
        return const MusicFeedHttpResponse(
          status: 403,
          body: '',
          headers: {'content-type': 'audio/mp4'},
        );
      }
      if (_path(request) == 'player') {
        return _fixtureResponse('player_audio.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final deniedSource = YoutubeMusicFeedSource(
      transport: denied,
      identityStore: MemoryYoutubeIdentityStore(),
      now: () => DateTime(2026, 12, 23, 12),
    );
    await expectLater(
      deniedSource.resolvePlayback('v1'),
      throwsA(
        isA<MusicFeedException>().having(
          (error) => error.message,
          'message',
          'YouTube 音频地址无法访问，请切换网络后重试',
        ),
      ),
    );
    await deniedSource.close();

    const drmBody = {
      'playabilityStatus': {'status': 'OK'},
      'streamingData': {
        'licenseInfos': [
          {'licenseUrl': 'https://license.example/drm'},
        ],
        'adaptiveFormats': [
          {
            'itag': 140,
            'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
            'bitrate': 128000,
            'url': 'https://rr1---sn.googlevideo.com/videoplayback?id=drm',
          },
        ],
      },
    };
    final drm = FakeMusicFeedTransport((request) {
      if (_path(request) == 'player') return fakeFeedJson(drmBody);
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final drmSource = YoutubeMusicFeedSource(
      transport: drm,
      identityStore: MemoryYoutubeIdentityStore(),
      now: () => DateTime(2026, 12, 23, 12),
    );
    await expectLater(
      drmSource.resolvePlayback('v1'),
      throwsA(
        isA<MusicFeedException>().having(
          (error) => error.message,
          'message',
          '该视频的音频受保护，暂不支持播放',
        ),
      ),
    );
    expect(drm.requests.where(_isMediaProbeRequest), isEmpty);
    await drmSource.close();
  });

  test('YouTube 播放：上报失效地址后下次解析跳过该地址', () async {
    final transport = FakeMusicFeedTransport((request) {
      if (_isMediaProbeRequest(request)) return _probeOk();
      if (_path(request) == 'player') {
        return _fixtureResponse('player_audio.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      now: () => DateTime(2026, 12, 23, 12),
    );
    final first = await source.resolvePlayback('v1');
    expect(first.streamUrl, contains('id=aac128'));
    source.reportPlaybackFailure(first.streamUrl);
    final second = await source.resolvePlayback('v1');
    expect(second.streamUrl, contains('id=aac64'));
    expect(
      transport.requests.where(
        (request) =>
            _isMediaProbeRequest(request) && request.url.contains('id=aac128'),
      ),
      hasLength(1),
    );
    await source.close();
  });

  test('YouTube 登录态播放：embed 页缺少会话序号 / STS 时从首页登录会话补齐', () async {
    const embedUrl = 'https://www.youtube.com/embed/v1?html5=1';
    const sessionHtml = '''
<html><script>ytcfg.set({"INNERTUBE_API_KEY":"home-key","INNERTUBE_CLIENT_VERSION":"2.20261223.00.00","VISITOR_DATA":"login-visitor","LOGGED_IN":true,"SESSION_INDEX":2,"DELEGATED_SESSION_ID":"delegated-1","STS":20802,"INNERTUBE_CONTEXT":{"client":{"clientName":"WEB","clientVersion":"2.20261223.00.00","hl":"zh-CN","gl":"US","userAgent":"Mozilla/5.0","visitorData":"login-visitor"}}});</script></html>
''';
    const embedHtml = '''
<html><script>ytcfg.set({"INNERTUBE_API_KEY":"embed-key","INNERTUBE_CLIENT_VERSION":"2.20261223.00.00","VISITOR_DATA":"embed-visitor","LOGGED_IN":true,"INNERTUBE_CONTEXT":{"client":{"clientName":"WEB_EMBEDDED_PLAYER","clientVersion":"2.20261223.00.00","hl":"zh-CN","gl":"US","userAgent":"Safari","visitorData":"embed-visitor","originalUrl":"https://www.youtube.com/embed/v1?html5=1","browserName":"Safari","deviceMake":"Apple"}},"WEB_PLAYER_CONTEXT_CONFIGS":{"WEB_PLAYER_CONTEXT_CONFIG_ID_EMBEDDED_PLAYER":{"encryptedHostFlags":"flags-123"}}});</script></html>
''';
    final transport = FakeMusicFeedTransport((request) {
      if (request.method == 'GET' && request.url == embedUrl) {
        return const MusicFeedHttpResponse(status: 200, body: embedHtml);
      }
      if (request.method == 'GET' && request.url == 'https://www.youtube.com') {
        return const MusicFeedHttpResponse(status: 200, body: sessionHtml);
      }
      if (_isMediaProbeRequest(request)) return _probeOk();
      if (_path(request) == 'player') {
        final body = _body(request);
        final client = (body['context'] as Map)['client'] as Map;
        if (client['clientName'] == 'WEB_CREATOR') {
          return fakeFeedJson({
            'playabilityStatus': {'status': 'LOGIN_REQUIRED', 'reason': '请登录'},
          });
        }
        expect(request.headers['X-Goog-AuthUser'], '2');
        expect(request.headers['X-Goog-PageId'], 'delegated-1');
        final playbackContext =
            (body['playbackContext'] as Map)['contentPlaybackContext'] as Map;
        expect(playbackContext['signatureTimestamp'], 20802);
        expect(playbackContext['encryptedHostFlags'], 'flags-123');
        return _fixtureResponse('player_audio.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      credentialProvider: () => _credential().toJsonString(),
      now: () => DateTime(2026, 12, 23, 12),
    );
    final playback = await source.resolvePlayback('v1');
    expect(playback.streamUrl, contains('id=aac128'));
    await source.close();
  });

  test(
    'YouTube 登录态播放优先 WEB_CREATOR：独立 1.x 版本与 Safari UA 返回预签名 HLS 并通过首分片预检',
    () async {
      const sessionHtml = '''
<html><script>ytcfg.set({"INNERTUBE_API_KEY":"login-key","INNERTUBE_CLIENT_VERSION":"2.20261223.00.00","VISITOR_DATA":"login-visitor","LOGGED_IN":true,"SESSION_INDEX":2,"DELEGATED_SESSION_ID":"delegated-1","STS":20802,"INNERTUBE_CONTEXT":{"client":{"clientName":"WEB","clientVersion":"2.20261223.00.00","hl":"zh-CN","gl":"US","userAgent":"Mozilla/5.0","visitorData":"login-visitor"}}});</script></html>
''';
      const manifestUrl =
          'https://manifest.googlevideo.com/api/manifest/hls_playlist/'
          'expire/1798031683/id/creator/playlist/index.m3u8';
      const audioUrl =
          'https://manifest.googlevideo.com/api/manifest/hls_playlist/'
          'expire/1798031683/id/creator/playlist/audio-high.m3u8';
      final transport = FakeMusicFeedTransport((request) {
        if (request.method == 'GET' &&
            request.url == 'https://www.youtube.com') {
          return const MusicFeedHttpResponse(status: 200, body: sessionHtml);
        }
        if (request.method == 'GET' && request.url == manifestUrl) {
          expect(request.headers['Origin'], 'https://www.youtube.com');
          return const MusicFeedHttpResponse(
            status: 200,
            body:
                '#EXTM3U\n'
                '#EXT-X-MEDIA:URI="audio-high.m3u8",TYPE=AUDIO,GROUP-ID="high",DEFAULT=YES,AUTOSELECT=YES\n'
                '#EXT-X-STREAM-INF:BANDWIDTH=1200000,AUDIO="high"\n'
                'video-high.m3u8\n',
          );
        }
        if (request.method == 'GET' && request.url == audioUrl) {
          return const MusicFeedHttpResponse(
            status: 200,
            body:
                '#EXTM3U\n#EXTINF:10,\n'
                'https://rr1---sn.googlevideo.com/videoplayback?id=creator-seg&expire=1798031683\n'
                '#EXT-X-ENDLIST\n',
          );
        }
        if (_isMediaProbeRequest(request)) {
          expect(request.url, contains('id=creator-seg'));
          expect(request.headers['Range'], 'bytes=0-1023');
          expect(request.headers['Origin'], 'https://www.youtube.com');
          return _probeOk();
        }
        if (_path(request) == 'player') {
          final body = _body(request);
          final client = (body['context'] as Map)['client'] as Map;
          expect(client['clientName'], 'WEB_CREATOR');
          expect(client['clientVersion'], youtubeWebCreatorClientVersion);
          expect(client['visitorData'], 'login-visitor');
          expect(client['browserName'], 'Safari');
          expect(request.url, contains('key=login-key'));
          expect(request.headers['X-YouTube-Client-Name'], '62');
          expect(
            request.headers['X-YouTube-Client-Version'],
            youtubeWebCreatorClientVersion,
          );
          expect(request.headers['Cookie'], contains('SAPISID=sapisid-value'));
          expect(request.headers['Authorization'], startsWith('SAPISIDHASH '));
          expect(request.headers['User-Agent'], contains('Safari'));
          expect(request.headers['X-Goog-AuthUser'], '2');
          return fakeFeedJson({
            'playabilityStatus': {'status': 'OK'},
            'streamingData': {'hlsManifestUrl': manifestUrl},
          });
        }
        return const MusicFeedHttpResponse(status: 404, body: '{}');
      });
      final source = YoutubeMusicFeedSource(
        transport: transport,
        identityStore: MemoryYoutubeIdentityStore(),
        credentialProvider: () => _credential().toJsonString(),
        now: () => DateTime(2026, 12, 23, 12),
      );
      final playback = await source.resolvePlayback('v1');
      expect(playback.streamUrl, audioUrl);
      expect(playback.expiresAt?.millisecondsSinceEpoch, 1798031683 * 1000);
      expect(playback.headers['Origin'], 'https://www.youtube.com');
      expect(
        transport.requests.where((request) => _path(request) == 'player'),
        hasLength(1),
      );
      await source.close();
    },
  );

  test('YouTube 播放：SABR 200 OK 空响应体不视为可播放，继续下一候选', () async {
    final transport = FakeMusicFeedTransport((request) {
      if (_isMediaProbeRequest(request)) {
        if (request.url.contains('id=aac128')) {
          return const MusicFeedHttpResponse(
            status: 200,
            body: '',
            headers: {'content-type': 'audio/mp4'},
          );
        }
        return _probeOk();
      }
      if (_path(request) == 'player') {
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
    expect(playback.streamUrl, contains('id=aac64'));
    final probes = transport.requests
        .where(_isMediaProbeRequest)
        .map((request) => request.url)
        .toList();
    expect(probes, hasLength(2));
    await source.close();
  });

  test('YouTube 播放：HLS 首分片 403 时跳过该阶段并继续下一客户端，10 分钟内不再先试失败阶段', () async {
    const manifestUrl =
        'https://manifest.googlevideo.com/api/manifest/hls_playlist/'
        'expire/1798031683/id/hls403/playlist/index.m3u8';
    const audioUrl =
        'https://manifest.googlevideo.com/api/manifest/hls_playlist/'
        'expire/1798031683/id/hls403/playlist/audio-high.m3u8';
    final transport = FakeMusicFeedTransport((request) {
      if (request.method == 'GET' && request.url == manifestUrl) {
        return const MusicFeedHttpResponse(
          status: 200,
          body:
              '#EXTM3U\n'
              '#EXT-X-MEDIA:URI="audio-high.m3u8",TYPE=AUDIO,GROUP-ID="high",DEFAULT=YES,AUTOSELECT=YES\n'
              '#EXT-X-STREAM-INF:BANDWIDTH=1200000,AUDIO="high"\n'
              'video-high.m3u8\n',
        );
      }
      if (request.method == 'GET' && request.url == audioUrl) {
        return const MusicFeedHttpResponse(
          status: 200,
          body:
              '#EXTM3U\n#EXTINF:10,\n'
              'https://rr1---sn.googlevideo.com/videoplayback?id=hls403-seg\n'
              '#EXT-X-ENDLIST\n',
        );
      }
      if (_isMediaProbeRequest(request)) {
        if (request.url.contains('id=hls403-seg')) {
          return const MusicFeedHttpResponse(
            status: 403,
            body: '',
            headers: {'content-type': 'audio/mp4'},
          );
        }
        return _probeOk();
      }
      if (_path(request) == 'player') {
        final client =
            (_body(request)['context'] as Map)['client']['clientName'];
        if (client == 'VISIONOS') {
          return fakeFeedJson({
            'playabilityStatus': {'status': 'OK'},
            'streamingData': {'hlsManifestUrl': manifestUrl},
          });
        }
        if (client == 'IOS_PRODUCER') {
          return fakeFeedJson({
            'playabilityStatus': {'status': 'OK'},
            'streamingData': {
              'adaptiveFormats': [
                {
                  'itag': 140,
                  'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                  'bitrate': 128000,
                  'url': 'https://rr1---sn.googlevideo.com/videoplayback?id=ios-ok',
                },
              ],
            },
          });
        }
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      now: () => DateTime(2026, 12, 23, 12),
    );
    final first = await source.resolvePlayback('v1');
    expect(first.streamUrl, contains('id=ios-ok'));
    final firstPlayers = transport.requests
        .where((request) => _path(request) == 'player')
        .map(
          (request) =>
              (_body(request)['context'] as Map)['client']['clientName'],
        )
        .toList();
    expect(firstPlayers, ['VISIONOS', 'IOS_PRODUCER']);

    final second = await source.resolvePlayback('v1');
    expect(second.streamUrl, contains('id=ios-ok'));
    final allPlayers = transport.requests
        .where((request) => _path(request) == 'player')
        .map(
          (request) =>
              (_body(request)['context'] as Map)['client']['clientName'],
        )
        .toList();
    expect(allPlayers, ['VISIONOS', 'IOS_PRODUCER', 'IOS_PRODUCER']);
    await source.close();
  });

  test('YouTube 登录态播放：内嵌限制不终止回退，继续尝试后续可用客户端', () async {
    final transport = FakeMusicFeedTransport((request) {
      if (_isMediaProbeRequest(request)) {
        expect(request.url, contains('id=vision-ok'));
        return _probeOk();
      }
      if (_path(request) == 'player') {
        final client =
            (_body(request)['context'] as Map)['client']['clientName'];
        if (client == 'WEB_CREATOR') {
          return fakeFeedJson({
            'playabilityStatus': {'status': 'LOGIN_REQUIRED', 'reason': '请登录'},
          });
        }
        if (client == 'WEB_EMBEDDED_PLAYER') {
          return fakeFeedJson({
            'playabilityStatus': {
              'status': 'UNPLAYABLE',
              'reason': 'Playback on other websites has been disabled by the video owner',
            },
          });
        }
        if (client == 'WEB') {
          return fakeFeedJson({
            'playabilityStatus': {'status': 'LOGIN_REQUIRED', 'reason': '请登录'},
          });
        }
        expect(client, 'VISIONOS');
        return fakeFeedJson({
          'playabilityStatus': {'status': 'OK'},
          'streamingData': {
            'adaptiveFormats': [
              {
                'itag': 140,
                'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                'bitrate': 128000,
                'url': 'https://rr1---sn.googlevideo.com/videoplayback?id=vision-ok',
              },
            ],
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      credentialProvider: () => _credential().toJsonString(),
      now: () => DateTime(2026, 12, 23, 12),
    );
    final playback = await source.resolvePlayback('v1');
    expect(playback.streamUrl, contains('id=vision-ok'));
    final players = transport.requests
        .where((request) => _path(request) == 'player')
        .map(
          (request) =>
              (_body(request)['context'] as Map)['client']['clientName'],
        )
        .toList();
    expect(players, containsAllInOrder(['WEB_EMBEDDED_PLAYER', 'VISIONOS']));
    await source.close();
  });

  test('YouTube 签名服务：带未解 n 的直链先换地址再探测，播放使用解签名后的地址', () async {
    const sessionHtml =
        '<html><script>ytcfg.set({'
        '"INNERTUBE_API_KEY":"login-key",'
        '"INNERTUBE_CLIENT_VERSION":"2.20261223.00.00",'
        '"VISITOR_DATA":"login-visitor","LOGGED_IN":true,'
        '"STS":20802,'
        '"PLAYER_JS_URL":"https://www.youtube.com/s/player/abc/player_ias.vflset/en_US/base.js"'
        '});</script></html>';
    const rawUrl =
        'https://rr1---sn-abc.googlevideo.com/videoplayback'
        '?id=audio&expire=1798031683&n=raw-challenge';
    const fixedUrl =
        'https://rr1---sn-abc.googlevideo.com/videoplayback'
        '?id=audio&expire=1798031683&n=solved-value';
    final transport = FakeMusicFeedTransport((request) {
      if (request.method == 'GET' && request.url == 'https://www.youtube.com') {
        return const MusicFeedHttpResponse(status: 200, body: sessionHtml);
      }
      if (request.method == 'POST' &&
          request.url == 'https://sign.example.com/api/youtube/nsig') {
        expect(request.headers['Authorization'], 'Bearer sign-token');
        final body = _body(request);
        expect(
          body['jsUrl'],
          'https://www.youtube.com/s/player/abc/player_ias.vflset/en_US/base.js',
        );
        expect(body['urls'], [rawUrl]);
        return fakeFeedJson({
          'urls': [fixedUrl],
          'solved': 1,
          'cached': 0,
        });
      }
      if (_isMediaProbeRequest(request)) {
        expect(request.url, fixedUrl);
        return _probeOk();
      }
      if (_path(request) == 'player') {
        return fakeFeedJson({
          'playabilityStatus': {'status': 'OK'},
          'streamingData': {
            'adaptiveFormats': [
              {
                'itag': 140,
                'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                'bitrate': 128000,
                'url': rawUrl,
              },
            ],
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      credentialProvider: () => _credential().toJsonString(),
      youtubeSignUrl: 'https://sign.example.com/',
      youtubeSignToken: 'sign-token',
      now: () => DateTime(2026, 12, 23, 12),
    );
    final playback = await source.resolvePlayback('v1');
    expect(playback.streamUrl, fixedUrl);
    expect(playback.streamUrl, isNot(contains('raw-challenge')));
    await source.close();
  });

  test('YouTube 签名服务：服务不可用时报告需要签名设置，不误报成网络问题', () async {
    const sessionHtml =
        '<html><script>ytcfg.set({'
        '"INNERTUBE_API_KEY":"login-key",'
        '"VISITOR_DATA":"login-visitor","LOGGED_IN":true,'
        '"PLAYER_JS_URL":"https://www.youtube.com/s/player/abc/player_ias.vflset/en_US/base.js"'
        '});</script></html>';
    const rawUrl =
        'https://rr1---sn-abc.googlevideo.com/videoplayback'
        '?id=audio&expire=1798031683&n=raw-challenge';
    final transport = FakeMusicFeedTransport((request) {
      if (request.method == 'GET' && request.url == 'https://www.youtube.com') {
        return const MusicFeedHttpResponse(status: 200, body: sessionHtml);
      }
      if (request.method == 'POST' &&
          request.url == 'https://sign.example.com/api/youtube/nsig') {
        return const MusicFeedHttpResponse(status: 503, body: '{}');
      }
      if (_isMediaProbeRequest(request)) {
        return const MusicFeedHttpResponse(status: 403, body: '');
      }
      if (_path(request) == 'player') {
        return fakeFeedJson({
          'playabilityStatus': {'status': 'OK'},
          'streamingData': {
            'adaptiveFormats': [
              {
                'itag': 140,
                'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                'bitrate': 128000,
                'url': rawUrl,
              },
            ],
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      credentialProvider: () => _credential().toJsonString(),
      youtubeSignUrl: 'https://sign.example.com',
      youtubeSignToken: 'sign-token',
      now: () => DateTime(2026, 12, 23, 12),
    );
    await expectLater(
      source.resolvePlayback('v1'),
      throwsA(
        isA<MusicFeedException>()
            .having((error) => error.code, 'code', 'SIGN_REQUIRED')
            .having((error) => error.message, 'message', contains('无法完成签名计算')),
      ),
    );
    await source.close();
  });

  test('YouTube 会话：页面请求放宽体积上限，相对播放器脚本地址补成绝对地址', () async {
    const sessionHtml =
        '<html><script>ytcfg.set({'
        '"INNERTUBE_API_KEY":"login-key",'
        '"VISITOR_DATA":"login-visitor","LOGGED_IN":true,"STS":20802,'
        '"PLAYER_JS_URL":"/s/player/abc/player_ias.vflset/en_US/base.js"'
        '});</script></html>';
    const rawUrl =
        'https://rr1---sn-abc.googlevideo.com/videoplayback'
        '?id=audio&expire=1798031683&n=raw-challenge';
    const fixedUrl =
        'https://rr1---sn-abc.googlevideo.com/videoplayback'
        '?id=audio&expire=1798031683&n=solved-value';
    var sessionBytesLimit = 0;
    final transport = FakeMusicFeedTransport((request) {
      if (request.method == 'GET' && request.url == 'https://www.youtube.com') {
        sessionBytesLimit = request.maxBodyBytes ?? 0;
        return const MusicFeedHttpResponse(status: 200, body: sessionHtml);
      }
      if (request.method == 'POST' &&
          request.url == 'https://sign.example.com/api/youtube/nsig') {
        expect(
          _body(request)['jsUrl'],
          'https://www.youtube.com/s/player/abc/player_ias.vflset/en_US/base.js',
        );
        return fakeFeedJson({
          'urls': [fixedUrl],
          'solved': 1,
          'cached': 0,
        });
      }
      if (_isMediaProbeRequest(request)) {
        expect(request.url, fixedUrl);
        return _probeOk();
      }
      if (_path(request) == 'player') {
        expect(
          (_body(request)['playbackContext']
              as Map)['contentPlaybackContext']['signatureTimestamp'],
          20802,
        );
        return fakeFeedJson({
          'playabilityStatus': {'status': 'OK'},
          'streamingData': {
            'adaptiveFormats': [
              {
                'itag': 140,
                'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                'bitrate': 128000,
                'url': rawUrl,
              },
            ],
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      credentialProvider: () => _credential().toJsonString(),
      youtubeSignUrl: 'https://sign.example.com',
      youtubeSignToken: 'sign-token',
      now: () => DateTime(2026, 12, 23, 12),
    );
    final playback = await source.resolvePlayback('v1');
    expect(playback.streamUrl, fixedUrl);
    // 首页 HTML 已经 2 MB 以上，必须放宽到 2 MB 默认上限之上才能拿到 STS。
    expect(sessionBytesLimit, greaterThanOrEqualTo(4 * 1024 * 1024));
    await source.close();
  });

  test('YouTube 签名服务：只有 signatureCipher 的音频也能换出可播放地址', () async {
    const sessionHtml =
        '<html><script>ytcfg.set({'
        '"INNERTUBE_API_KEY":"login-key",'
        '"VISITOR_DATA":"login-visitor","LOGGED_IN":true,"STS":20802,'
        '"PLAYER_JS_URL":"https://www.youtube.com/s/player/abc/player_ias.vflset/en_US/base.js"'
        '});</script></html>';
    const cipherUrl =
        'https://rr1---sn-abc.googlevideo.com/videoplayback'
        '?id=audio&expire=1798031683&n=raw-challenge';
    const fixedUrl =
        'https://rr1---sn-abc.googlevideo.com/videoplayback'
        '?id=audio&expire=1798031683&n=solved-value&signature=signed-value';
    final transport = FakeMusicFeedTransport((request) {
      if (request.method == 'GET' && request.url == 'https://www.youtube.com') {
        return const MusicFeedHttpResponse(status: 200, body: sessionHtml);
      }
      if (request.method == 'POST' &&
          request.url == 'https://sign.example.com/api/youtube/nsig') {
        final body = _body(request);
        expect(body['urls'], isNull);
        final ciphers = body['ciphers'] as List;
        expect(ciphers.length, 1);
        expect((ciphers.first as Map)['url'], cipherUrl);
        expect((ciphers.first as Map)['s'], 'raw-signature');
        expect((ciphers.first as Map)['sp'], 'signature');
        return fakeFeedJson({
          'urls': const [],
          'ciphers': [fixedUrl],
          'solved': 2,
          'cached': 0,
        });
      }
      if (_isMediaProbeRequest(request)) {
        expect(request.url, fixedUrl);
        return _probeOk();
      }
      if (_path(request) == 'player') {
        return fakeFeedJson({
          'playabilityStatus': {'status': 'OK'},
          'streamingData': {
            'adaptiveFormats': [
              {
                'itag': 140,
                'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                'bitrate': 128000,
                'signatureCipher':
                    'url=${Uri.encodeComponent(cipherUrl)}'
                    '&s=raw-signature&sp=signature',
              },
            ],
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      credentialProvider: () => _credential().toJsonString(),
      youtubeSignUrl: 'https://sign.example.com',
      youtubeSignToken: 'sign-token',
      now: () => DateTime(2026, 12, 23, 12),
    );
    final playback = await source.resolvePlayback('v1');
    expect(playback.streamUrl, fixedUrl);
    await source.close();
  });

  test('YouTube 签名服务：5xx 自动重试一次后成功', () async {
    const sessionHtml =
        '<html><script>ytcfg.set({'
        '"INNERTUBE_API_KEY":"login-key",'
        '"VISITOR_DATA":"login-visitor","LOGGED_IN":true,"STS":20802,'
        '"PLAYER_JS_URL":"https://www.youtube.com/s/player/abc/player_ias.vflset/en_US/base.js"'
        '});</script></html>';
    const rawUrl =
        'https://rr1---sn-abc.googlevideo.com/videoplayback'
        '?id=audio&expire=1798031683&n=raw-challenge';
    const fixedUrl =
        'https://rr1---sn-abc.googlevideo.com/videoplayback'
        '?id=audio&expire=1798031683&n=solved-value';
    var signCalls = 0;
    final transport = FakeMusicFeedTransport((request) {
      if (request.method == 'GET' && request.url == 'https://www.youtube.com') {
        return const MusicFeedHttpResponse(status: 200, body: sessionHtml);
      }
      if (request.method == 'POST' &&
          request.url == 'https://sign.example.com/api/youtube/nsig') {
        signCalls += 1;
        if (signCalls == 1) {
          // 容器刚被重启 / 正在冷启动时的典型响应。
          return const MusicFeedHttpResponse(status: 502, body: '{}');
        }
        return fakeFeedJson({
          'urls': [fixedUrl],
          'solved': 1,
          'cached': 0,
        });
      }
      if (_isMediaProbeRequest(request)) return _probeOk();
      if (_path(request) == 'player') {
        return fakeFeedJson({
          'playabilityStatus': {'status': 'OK'},
          'streamingData': {
            'adaptiveFormats': [
              {
                'itag': 140,
                'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                'bitrate': 128000,
                'url': rawUrl,
              },
            ],
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      credentialProvider: () => _credential().toJsonString(),
      youtubeSignUrl: 'https://sign.example.com',
      youtubeSignToken: 'sign-token',
      now: () => DateTime(2026, 12, 23, 12),
    );
    final playback = await source.resolvePlayback('v1');
    expect(playback.streamUrl, fixedUrl);
    expect(signCalls, 2);
    await source.close();
  });

  test('YouTube 签名服务：401 不重试，提示检查 Token', () async {
    const sessionHtml =
        '<html><script>ytcfg.set({'
        '"INNERTUBE_API_KEY":"login-key",'
        '"VISITOR_DATA":"login-visitor","LOGGED_IN":true,"STS":20802,'
        '"PLAYER_JS_URL":"https://www.youtube.com/s/player/abc/player_ias.vflset/en_US/base.js"'
        '});</script></html>';
    const rawUrl =
        'https://rr1---sn-abc.googlevideo.com/videoplayback'
        '?id=audio&expire=1798031683&n=raw-challenge';
    var signCalls = 0;
    final transport = FakeMusicFeedTransport((request) {
      if (request.method == 'GET' && request.url == 'https://www.youtube.com') {
        return const MusicFeedHttpResponse(status: 200, body: sessionHtml);
      }
      if (request.method == 'POST' &&
          request.url == 'https://sign.example.com/api/youtube/nsig') {
        signCalls += 1;
        return const MusicFeedHttpResponse(status: 401, body: '{}');
      }
      if (_isMediaProbeRequest(request)) {
        return const MusicFeedHttpResponse(status: 403, body: '');
      }
      if (_path(request) == 'player') {
        return fakeFeedJson({
          'playabilityStatus': {'status': 'OK'},
          'streamingData': {
            'adaptiveFormats': [
              {
                'itag': 140,
                'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                'bitrate': 128000,
                'url': rawUrl,
              },
            ],
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      credentialProvider: () => _credential().toJsonString(),
      youtubeSignUrl: 'https://sign.example.com',
      youtubeSignToken: 'bad-token',
      now: () => DateTime(2026, 12, 23, 12),
    );
    await expectLater(
      source.resolvePlayback('v1'),
      throwsA(
        isA<MusicFeedException>()
            .having((error) => error.code, 'code', 'SIGN_REQUIRED')
            .having((error) => error.message, 'message', contains('鉴权失败')),
      ),
    );
    expect(signCalls, 1);
    await source.close();
  });

  test('YouTube 签名服务：解析播放时后台预热一次，不重复打请求', () async {
    const sessionHtml =
        '<html><script>ytcfg.set({'
        '"INNERTUBE_API_KEY":"login-key",'
        '"VISITOR_DATA":"login-visitor","LOGGED_IN":true,"STS":20802,'
        '"PLAYER_JS_URL":"https://www.youtube.com/s/player/abc/player_ias.vflset/en_US/base.js"'
        '});</script></html>';
    const directUrl =
        'https://rr1---sn-abc.googlevideo.com/videoplayback'
        '?id=audio&expire=1798031683';
    var warmups = 0;
    final transport = FakeMusicFeedTransport((request) {
      if (request.method == 'GET' && request.url == 'https://www.youtube.com') {
        return const MusicFeedHttpResponse(status: 200, body: sessionHtml);
      }
      if (request.method == 'GET' &&
          request.url == 'https://sign.example.com/api/config') {
        warmups += 1;
        return const MusicFeedHttpResponse(status: 200, body: '{}');
      }
      if (_isMediaProbeRequest(request)) return _probeOk();
      if (_path(request) == 'player') {
        return fakeFeedJson({
          'playabilityStatus': {'status': 'OK'},
          'streamingData': {
            'adaptiveFormats': [
              {
                'itag': 140,
                'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                'bitrate': 128000,
                'url': directUrl,
              },
            ],
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      credentialProvider: () => _credential().toJsonString(),
      youtubeSignUrl: 'https://sign.example.com',
      youtubeSignToken: 'sign-token',
      now: () => DateTime(2026, 12, 23, 12),
    );
    await source.resolvePlayback('v1');
    await source.resolvePlayback('v2');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(warmups, 1);
    await source.close();
  });

  test('YouTube 会话：STS 过期时重取会话并重试同一线路', () async {
    const sessionHtml =
        '<html><script>ytcfg.set({'
        '"INNERTUBE_API_KEY":"login-key",'
        '"VISITOR_DATA":"login-visitor","LOGGED_IN":true,"STS":20802,'
        '"PLAYER_JS_URL":"https://www.youtube.com/s/player/abc/player_ias.vflset/en_US/base.js"'
        '});</script></html>';
    const directUrl =
        'https://rr1---sn-abc.googlevideo.com/videoplayback'
        '?id=audio&expire=1798031683';
    var sessions = 0;
    var creators = 0;
    final transport = FakeMusicFeedTransport((request) {
      if (request.method == 'GET' && request.url == 'https://www.youtube.com') {
        sessions += 1;
        return const MusicFeedHttpResponse(status: 200, body: sessionHtml);
      }
      if (_isMediaProbeRequest(request)) return _probeOk();
      if (_path(request) == 'player') {
        final client = (_body(request)['context'] as Map)['client'] as Map;
        if (client['clientName'] == 'WEB_CREATOR') {
          creators += 1;
          if (creators == 1) {
            return fakeFeedJson({
              'playabilityStatus': {
                'status': 'UNPLAYABLE',
                'reason': '需要重新加载页面。',
              },
            });
          }
        }
        return fakeFeedJson({
          'playabilityStatus': {'status': 'OK'},
          'streamingData': {
            'adaptiveFormats': [
              {
                'itag': 140,
                'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                'bitrate': 128000,
                'url': directUrl,
              },
            ],
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      credentialProvider: () => _credential().toJsonString(),
      now: () => DateTime(2026, 12, 23, 12),
    );
    final playback = await source.resolvePlayback('v1');
    expect(playback.streamUrl, directUrl);
    expect(creators, 2);
    expect(sessions, greaterThanOrEqualTo(2));
    await source.close();
  });

  test('YouTube 播放诊断：报告 STS 与签名服务状态，HLS 清单 200 不算可播放', () async {
    const sessionHtml =
        '<html><script>ytcfg.set({'
        '"INNERTUBE_API_KEY":"login-key",'
        '"VISITOR_DATA":"login-visitor","LOGGED_IN":true,"STS":20802,'
        '"PLAYER_JS_URL":"/s/player/abc/player_ias.vflset/en_US/base.js"'
        '});</script></html>';
    const manifestUrl =
        'https://manifest.googlevideo.com/api/manifest/hls_playlist/'
        'expire/1798031683/id/abc/playlist/index.m3u8';
    const manifestBody =
        '#EXTM3U\n'
        '#EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="aud",URI="'
        'https://manifest.googlevideo.com/api/manifest/hls_playlist/'
        'expire/1798031683/id/abc/audio/index.m3u8"\n';
    final transport = FakeMusicFeedTransport((request) {
      if (request.method == 'GET' && request.url == 'https://www.youtube.com') {
        return const MusicFeedHttpResponse(status: 200, body: sessionHtml);
      }
      if (request.url.startsWith('https://manifest.googlevideo.com/')) {
        return const MusicFeedHttpResponse(status: 200, body: manifestBody);
      }
      if (_isMediaProbeRequest(request)) {
        return const MusicFeedHttpResponse(status: 403, body: '');
      }
      if (_path(request) == 'player') {
        return fakeFeedJson({
          'playabilityStatus': {'status': 'OK'},
          'streamingData': {
            'hlsManifestUrl': manifestUrl,
            'adaptiveFormats': [
              {
                'itag': 140,
                'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                'bitrate': 128000,
                'signatureCipher':
                    'url=https%3A%2F%2Frr1---sn-abc.googlevideo.com'
                    '%2Fvideoplayback%3Fid%3Daudio%26expire%3D1798031683'
                    '&s=raw-signature&sp=signature',
              },
            ],
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      credentialProvider: () => _credential().toJsonString(),
      now: () => DateTime(2026, 12, 23, 16),
    );

    final text = await source.diagnosePlayback();

    expect(text, contains('STS 有'));
    expect(text, contains('签名服务：未配置'));
    expect(text, contains('仅签名 1'));
    expect(text, contains('HLS 主清单 有'));
    expect(text, contains('结论：该线路不可播放'));
    expect(text, contains('不可用：音乐视频（曾播放失败） 无'));
    expect(text, isNot(contains('hls_playlist/expire')));
    await source.close();
  });

  test('YouTube 播放诊断：逐条线路记录状态与分片结果，未登录只跑匿名线路且不泄露 Cookie', () async {
    final transport = FakeMusicFeedTransport((request) {
      if (_isMediaProbeRequest(request)) {
        if (request.url.contains('id=control-audio')) {
          return MusicFeedHttpResponse(
            status: 206,
            body: '',
            headers: const {'content-type': 'audio/mp4'},
            bodyBytes: Uint8List.fromList(const [1, 2, 3, 4]),
          );
        }
        return const MusicFeedHttpResponse(status: 403, body: '');
      }
      if (_path(request) == 'player') {
        final videoId = _body(request)['videoId'];
        if (videoId == 'jBNw6ojz_Ps') {
          return fakeFeedJson({
            'playabilityStatus': {
              'status': 'LOGIN_REQUIRED',
              'reason': 'Sign in to confirm you’re not a bot',
            },
          });
        }
        return fakeFeedJson({
          'playabilityStatus': {'status': 'OK'},
          'streamingData': {
            'adaptiveFormats': [
              {
                'itag': 140,
                'mimeType': 'audio/mp4; codecs="mp4a.40.2"',
                'bitrate': 128000,
                'url':
                    'https://rr1---sn-abc.googlevideo.com/videoplayback'
                    '?id=control-audio&expire=1798031683',
              },
            ],
          },
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final source = YoutubeMusicFeedSource(
      transport: transport,
      identityStore: MemoryYoutubeIdentityStore(),
      now: () => DateTime(2026, 12, 23, 15, 4, 5),
    );

    final text = await source.diagnosePlayback();

    expect(text, contains('登录状态：未登录'));
    expect(text, contains('【音乐视频（曾播放失败）｜jBNw6ojz_Ps】'));
    expect(text, contains('可播放状态 LOGIN_REQUIRED'));
    expect(text, contains('原因：Sign in to confirm you’re not a bot'));
    expect(text, contains('音频直链 1'));
    expect(text, contains('rr1---sn-abc.googlevideo.com'));
    expect(text, contains('HTTP 206，4 字节'));
    expect(text, contains('签名服务：未配置'));
    expect(text, contains('可用线路：对照视频（公开可用） → VISIONOS（匿名）'));
    expect(text, isNot(contains('WEB_CREATOR')));
    expect(text, isNot(contains('sapisid-value')));
    expect(text, isNot(contains('expire=')));
    final players = transport.requests
        .where((request) => _path(request) == 'player')
        .map(
          (request) =>
              (_body(request)['context'] as Map)['client']['clientName'],
        )
        .toList();
    // 音乐视频被拒后跑完 3 条匿名线路，对照视频在第一条可用线路就停止。
    expect(players, ['VISIONOS', 'IOS_PRODUCER', 'ANDROID_VR', 'VISIONOS']);
    // 直链探测要拉 512 KB 量速度，响应体上限必须放宽，否则会被误判成响应过大。
    final probe = transport.requests.firstWhere(
      (request) =>
          request.headers['Range'] == 'bytes=0-524287' &&
          request.url.contains('googlevideo.com'),
    );
    expect(probe.maxBodyBytes, greaterThanOrEqualTo(512 * 1024));
    await source.close();
  });
}
