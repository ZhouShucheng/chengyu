import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';

class _FakeTransport implements MusicFeedTransport {
  _FakeTransport(this.handler);

  final MusicFeedHttpResponse Function(MusicFeedHttpRequest request) handler;
  final List<MusicFeedHttpRequest> requests = [];

  @override
  Future<MusicFeedHttpResponse> send(MusicFeedHttpRequest request) async {
    requests.add(request);
    return handler(request);
  }

  @override
  Future<void> close() async {}
}

MusicFeedHttpResponse _json(Object body, {int status = 200}) =>
    MusicFeedHttpResponse(status: status, body: jsonEncode(body));

void main() {
  test('音源地址只允许 HTTPS，本机联调允许 localhost', () {
    expect(validateMusicFeedBaseUrl('https://feed.example.com'), isNull);
    expect(validateMusicFeedBaseUrl('https://feed.example.com/base/'), isNull);
    expect(validateMusicFeedBaseUrl('http://localhost:3000'), isNull);
    expect(validateMusicFeedBaseUrl('http://127.0.0.1:8787'), isNull);
    expect(validateMusicFeedBaseUrl('http://feed.example.com'), isNotNull);
    expect(validateMusicFeedBaseUrl('ftp://feed.example.com'), isNotNull);
    expect(validateMusicFeedBaseUrl('https://feed.example.com?x=1'), isNotNull);
    expect(validateMusicFeedBaseUrl(''), isNotNull);
  });

  test('推荐请求携带 Bearer Token 与游标，解析歌曲并校验响应字段', () async {
    final transport = _FakeTransport(
      (request) => _json({
        'items': [
          {
            'id': 't1',
            'title': '第一首',
            'artist': '作者甲',
            'album': '专辑一',
            'durationMs': 180000,
            'coverUrl': 'https://cdn.example.com/c1.jpg',
            'streamUrl': 'https://cdn.example.com/t1.mp3',
            'source': '汽水音乐',
            'expiresAt': '2026-12-20T12:00:00Z',
            'headers': {'Referer': 'https://music.example.com/'},
          },
        ],
        'nextCursor': 'cursor-2',
        'hasMore': true,
      }),
    );
    final client = CustomContractSource(
      baseUrl: 'https://feed.example.com/',
      token: 'secret-token',
      transport: transport,
    );
    final page = await client.fetchRecommendations(
      const MusicFeedQuery(
        cursor: 'cursor-1',
        limit: 10,
        excludeIds: ['old-1'],
        recentTrackIds: ['recent-1'],
      ),
    );
    expect(transport.requests, hasLength(1));
    final request = transport.requests.single;
    expect(request.url, 'https://feed.example.com/v1/recommendations');
    expect(request.method, 'POST');
    expect(request.headers['Authorization'], 'Bearer secret-token');
    final body = jsonDecode(request.body!) as Map<String, dynamic>;
    expect(body['cursor'], 'cursor-1');
    expect(body['limit'], 10);
    expect(body['excludeIds'], ['old-1']);
    expect(body['recentTrackIds'], ['recent-1']);
    expect(body['likedTrackIds'], isEmpty);

    expect(page.items, hasLength(1));
    final item = page.items.single;
    expect(item.id, 't1');
    expect(item.title, '第一首');
    expect(item.artist, '作者甲');
    expect(item.album, '专辑一');
    expect(item.duration, const Duration(minutes: 3));
    expect(item.streamUrl, 'https://cdn.example.com/t1.mp3');
    expect(item.headers['Referer'], 'https://music.example.com/');
    expect(page.nextCursor, 'cursor-2');
    expect(page.hasMore, isTrue);
  });

  test('播放地址刷新接口按 id 请求并解析新地址', () async {
    final transport = _FakeTransport(
      (request) => _json({
        'streamUrl': 'https://cdn.example.com/new.mp3',
        'expiresAt': '2026-12-21T00:00:00Z',
        'headers': {'User-Agent': 'Chengyu'},
      }),
    );
    final client = CustomContractSource(
      baseUrl: 'https://feed.example.com',
      token: 'token',
      transport: transport,
    );
    final playback = await client.resolvePlayback('track/1');
    expect(
      transport.requests.single.url,
      'https://feed.example.com/v1/tracks/track%2F1/playback',
    );
    expect(playback.streamUrl, 'https://cdn.example.com/new.mp3');
    expect(playback.headers['User-Agent'], 'Chengyu');
    expect(playback.expiresAt, DateTime.parse('2026-12-21T00:00:00Z'));
  });

  test('鉴权失败、非 JSON 与非法媒体地址映射为可读错误', () async {
    final unauthorized = CustomContractSource(
      baseUrl: 'https://feed.example.com',
      token: 'bad',
      transport: _FakeTransport(
        (_) => const MusicFeedHttpResponse(status: 401, body: '{}'),
      ),
    );
    await expectLater(
      unauthorized.fetchRecommendations(const MusicFeedQuery()),
      throwsA(
        isA<MusicFeedException>().having(
          (e) => e.message,
          'message',
          '鉴权失败，请检查访问 Token',
        ),
      ),
    );

    final badJson = CustomContractSource(
      baseUrl: 'https://feed.example.com',
      token: 'token',
      transport: _FakeTransport(
        (_) => const MusicFeedHttpResponse(status: 200, body: 'not json'),
      ),
    );
    await expectLater(
      badJson.fetchRecommendations(const MusicFeedQuery()),
      throwsA(isA<MusicFeedException>()),
    );

    final insecureMedia = CustomContractSource(
      baseUrl: 'https://feed.example.com',
      token: 'token',
      transport: _FakeTransport(
        (_) => _json({
          'items': [
            {
              'id': 't1',
              'title': '歌',
              'artist': '作者',
              'streamUrl': 'http://cdn.example.com/t1.mp3',
            },
          ],
          'hasMore': false,
        }),
      ),
    );
    await expectLater(
      insecureMedia.fetchRecommendations(const MusicFeedQuery()),
      throwsA(
        isA<MusicFeedException>().having(
          (e) => e.message,
          'message',
          '播放地址必须使用 HTTPS',
        ),
      ),
    );

    final missingToken = CustomContractSource(
      baseUrl: 'https://feed.example.com',
      token: '',
      transport: _FakeTransport((_) => _json({})),
    );
    await expectLater(
      missingToken.fetchRecommendations(const MusicFeedQuery()),
      throwsA(
        isA<MusicFeedException>().having(
          (e) => e.code,
          'code',
          'INVALID_CONFIG',
        ),
      ),
    );
  });

  test('响应头包含非法换行时拒绝播放请求头', () async {
    final client = CustomContractSource(
      baseUrl: 'https://feed.example.com',
      token: 'token',
      transport: _FakeTransport(
        (_) => _json({
          'items': [
            {
              'id': 't1',
              'title': '歌',
              'artist': '作者',
              'streamUrl': 'https://cdn.example.com/t1.mp3',
              'headers': {'X-Test': 'bad\r\nInjected: 1'},
            },
          ],
          'hasMore': false,
        }),
      ),
    );
    await expectLater(
      client.fetchRecommendations(const MusicFeedQuery()),
      throwsA(
        isA<MusicFeedException>().having(
          (e) => e.message,
          'message',
          '播放请求头格式不正确',
        ),
      ),
    );
  });
  test('推荐列表允许省略 streamUrl，播放地址可标记试听片段', () async {
    final transport = _FakeTransport((request) {
      if (request.url.endsWith('/playback')) {
        return _json({
          'streamUrl': 'https://cdn.example.com/preview.m4a',
          'preview': true,
        });
      }
      return _json({
        'items': [
          {'id': 'lazy-1', 'title': '延迟取流', 'artist': '作者', 'source': '自定义'},
        ],
        'hasMore': false,
      });
    });
    final client = CustomContractSource(
      baseUrl: 'https://feed.example.com',
      token: 'token',
      transport: transport,
    );
    final page = await client.fetchRecommendations(const MusicFeedQuery());
    expect(page.items.single.streamUrl, isEmpty);
    expect(page.items.single.preview, isFalse);
    final playback = await client.resolvePlayback('lazy-1');
    expect(playback.streamUrl, 'https://cdn.example.com/preview.m4a');
    expect(playback.preview, isTrue);
  });
}
