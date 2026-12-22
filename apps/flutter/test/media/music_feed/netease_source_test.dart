import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/netease/netease_credential.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/netease/netease_models.dart';

import '../../support/fake_music_feed.dart';

String _fixture(String name) =>
    File('test/fixtures/music_feed/netease/$name').readAsStringSync();

MusicFeedHttpResponse _fixtureResponse(String name) =>
    MusicFeedHttpResponse(status: 200, body: _fixture(name));

MusicFeedHttpResponse _handler(MusicFeedHttpRequest request) {
  final uri = Uri.parse(request.url);
  if (uri.path.endsWith('/api/v3/discovery/recommend/songs')) {
    return _fixtureResponse('daily_songs.json');
  }
  if (uri.path.endsWith('/api/personalized/newsong')) {
    return _fixtureResponse('new_songs.json');
  }
  if (uri.path.endsWith('/api/v6/playlist/detail')) {
    return _fixtureResponse('chart.json');
  }
  if (uri.path.endsWith('/api/song/enhance/player/url')) {
    final id = uri.queryParameters['id'];
    if (id == '1003') return _fixtureResponse('play_url_trial.json');
    if (id == '3003') return _fixtureResponse('play_url_empty.json');
    return _fixtureResponse('play_url.json');
  }
  if (uri.path.endsWith('/api/song/lyric')) {
    final id = uri.queryParameters['id'];
    if (id == '1002') return _fixtureResponse('lyric_empty.json');
    return _fixtureResponse('lyric.json');
  }
  return const MusicFeedHttpResponse(status: 404, body: '{}');
}

void main() {
  test('网易云曲目封面：跳过空 picUrl 回退 blurPicUrl 与顶层字段', () {
    final albumFallback = parseNeteaseTrack({
      'id': 9001,
      'name': '封面回退',
      'ar': [
        {'name': '歌手'},
      ],
      'al': {
        'name': '专辑',
        'picUrl': '',
        'blurPicUrl': 'http://p1.music.126.net/fallback.jpg',
      },
      'dt': 180000,
      'fee': 0,
    });
    expect(albumFallback?.coverUrl, 'https://p1.music.126.net/fallback.jpg');

    final topLevel = parseNeteaseTrack({
      'id': 9002,
      'name': '顶层封面',
      'ar': [
        {'name': '歌手'},
      ],
      'al': {'name': '专辑'},
      'picUrl': 'https://p2.music.126.net/top.jpg',
      'dt': 180000,
      'fee': 0,
    });
    expect(topLevel?.coverUrl, 'https://p2.music.126.net/top.jpg');
  });

  test('网易云音乐推荐源：每日推荐 + 新歌 + 榜单混合去重，过滤付费专辑且匿名无 Cookie', () async {
    final transport = FakeMusicFeedTransport(_handler);
    final identity = MemoryNeteaseIdentityStore();
    final source = NeteaseMusicFeedSource(
      transport: transport,
      identityStore: identity,
      now: () => DateTime(2026, 12, 22),
    );
    expect(source.info.id, 'netease');
    expect(source.info.name, '网易云音乐');
    expect(source.info.requiresConfig, isFalse);
    expect(source.info.supportsLyrics, isTrue);

    final page = await source.fetchRecommendations(
      const MusicFeedQuery(limit: 9),
    );
    expect(page.items.map((item) => item.id), [
      '1001',
      '1002',
      '2001',
      '3001',
      '1003',
      '2002',
      '3002',
    ]);
    expect(page.items.map((item) => item.id), isNot(contains('2003')));
    expect(page.items.map((item) => item.id), isNot(contains('3003')));
    expect(page.hasMore, isFalse);
    expect(identity.identity.rotation, 1);

    final first = page.items.first;
    expect(first.title, '每日歌曲一');
    expect(first.artist, '歌手甲');
    expect(first.album, '专辑甲');
    expect(first.duration, const Duration(seconds: 200));
    expect(first.coverUrl, 'https://p1.music.126.net/cover1.jpg');
    expect(first.coverHeaders['User-Agent'], contains('Mozilla/5.0'));
    expect(first.source, '网易云音乐');
    expect(page.items[1].artist, '歌手乙 / 歌手丙');
    expect(page.items[2].coverUrl, 'https://p2.music.126.net/newcover1.jpg');
    expect(page.items[3].coverUrl, 'https://p1.music.126.net/chartcover1.jpg');

    final poolRequests = transport.requests
        .where((request) => !request.url.contains('player/url'))
        .toList();
    expect(poolRequests, hasLength(3));
    expect(
      poolRequests.first.url,
      contains('/api/v3/discovery/recommend/songs'),
    );
    expect(poolRequests[1].url, contains('/api/personalized/newsong'));
    expect(Uri.parse(poolRequests[1].url).queryParameters['limit'], '100');
    expect(poolRequests[2].url, contains('/api/v6/playlist/detail'));
    expect(Uri.parse(poolRequests[2].url).queryParameters['id'], '19723756');
    expect(Uri.parse(poolRequests[2].url).queryParameters['n'], '100');
    for (final request in poolRequests) {
      expect(request.headers.containsKey('Cookie'), isFalse);
      expect(request.headers['Referer'], 'https://music.163.com/');
    }
    await source.close();
  });

  test('网易云音乐推荐源：轮换计数切换榜单并旋转推荐池起点', () async {
    final transport = FakeMusicFeedTransport(_handler);
    final source = NeteaseMusicFeedSource(
      transport: transport,
      identityStore: MemoryNeteaseIdentityStore(
        const NeteaseAnonymousIdentity(rotation: 1),
      ),
      now: () => DateTime(2026, 12, 22),
    );
    final page = await source.fetchRecommendations(
      const MusicFeedQuery(limit: 3),
    );
    expect(page.items.map((item) => item.id), ['2001', '3001', '1003']);
    expect(page.hasMore, isTrue);
    final chartRequest = transport.requests.firstWhere(
      (request) => request.url.contains('/api/v6/playlist/detail'),
    );
    expect(Uri.parse(chartRequest.url).queryParameters['id'], '3779629');
    await source.close();
  });

  test('网易云音乐推荐源：单个子接口失败时降级，全部失败提示不可用', () async {
    final dailyAndNewFail = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/api/v6/playlist/detail')) {
        return _fixtureResponse('chart.json');
      }
      return const MusicFeedHttpResponse(status: 500, body: '{}');
    });
    final chartOnly = NeteaseMusicFeedSource(
      transport: dailyAndNewFail,
      identityStore: MemoryNeteaseIdentityStore(),
    );
    final chartPage = await chartOnly.fetchRecommendations(
      const MusicFeedQuery(limit: 5),
    );
    expect(chartPage.items.map((item) => item.id), ['3001', '3002']);
    await chartOnly.close();

    final newsongOnly = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/api/personalized/newsong')) {
        return _fixtureResponse('new_songs.json');
      }
      return const MusicFeedHttpResponse(status: 500, body: '{}');
    });
    final newsongSource = NeteaseMusicFeedSource(
      transport: newsongOnly,
      identityStore: MemoryNeteaseIdentityStore(),
    );
    final newsongPage = await newsongSource.fetchRecommendations(
      const MusicFeedQuery(limit: 5),
    );
    expect(newsongPage.items.map((item) => item.id), ['2001', '2002']);
    await newsongSource.close();

    final allFail = FakeMusicFeedTransport(
      (_) => const MusicFeedHttpResponse(status: 500, body: '{}'),
    );
    final failed = NeteaseMusicFeedSource(
      transport: allFail,
      identityStore: MemoryNeteaseIdentityStore(),
    );
    await expectLater(
      failed.fetchRecommendations(const MusicFeedQuery(limit: 5)),
      throwsA(
        isA<MusicFeedException>()
            .having((error) => error.code, 'code', 'UPSTREAM')
            .having((error) => error.message, 'message', '网易云音乐暂时不可用，请稍后重试'),
      ),
    );
    await failed.close();
  });

  test('网易云音乐匿名播放：免费歌曲完整播放，会员歌曲试听标记 preview', () async {
    final transport = FakeMusicFeedTransport(_handler);
    final now = DateTime(2026, 12, 22, 12);
    final source = NeteaseMusicFeedSource(
      transport: transport,
      identityStore: MemoryNeteaseIdentityStore(),
      now: () => now,
    );

    final free = await source.resolvePlayback('1001');
    expect(free.streamUrl, 'https://m701.music.126.net/test.mp3?x=1');
    expect(free.preview, isFalse);
    expect(free.headers, isEmpty);
    expect(free.expiresAt, now.add(const Duration(seconds: 1200)));
    final freeRequest = transport.requests.last;
    final freeUri = Uri.parse(freeRequest.url);
    expect(freeUri.path, endsWith('/api/song/enhance/player/url'));
    expect(freeUri.queryParameters['id'], '1001');
    expect(freeUri.queryParameters['ids'], '[1001]');
    expect(freeUri.queryParameters['br'], '128000');
    expect(freeRequest.headers['Cookie'], 'os=pc; appver=8.9.70');
    expect(freeRequest.headers['Cookie'], isNot(contains('MUSIC_U')));
    expect(freeRequest.headers['Cookie'], isNot(contains('uin')));

    final trial = await source.resolvePlayback('1003');
    expect(trial.streamUrl, 'https://m801.music.126.net/trial.mp3');
    expect(trial.preview, isTrue);
    expect(trial.expiresAt, now.add(const Duration(seconds: 1200)));
    await source.close();
  });

  test('网易云音乐匿名播放：付费专辑无地址提示，非法地址与空标识拒绝', () async {
    final transport = FakeMusicFeedTransport(_handler);
    final source = NeteaseMusicFeedSource(
      transport: transport,
      identityStore: MemoryNeteaseIdentityStore(),
    );
    await expectLater(
      source.resolvePlayback('3003'),
      throwsA(
        isA<MusicFeedException>()
            .having((error) => error.code, 'code', 'UNSUPPORTED')
            .having((error) => error.message, 'message', '该歌曲需要会员或暂无版权，暂不支持播放'),
      ),
    );
    await expectLater(
      source.resolvePlayback('  '),
      throwsA(
        isA<MusicFeedException>().having(
          (error) => error.message,
          'message',
          '歌曲标识不能为空',
        ),
      ),
    );
    await source.close();

    final badHost = FakeMusicFeedTransport((request) {
      return MusicFeedHttpResponse(
        status: 200,
        body: _fixture('play_url.json').replaceAll(
          'http://m701.music.126.net/test.mp3?x=1',
          'http://evil.example.com/test.mp3',
        ),
      );
    });
    final badSource = NeteaseMusicFeedSource(
      transport: badHost,
      identityStore: MemoryNeteaseIdentityStore(),
    );
    await expectLater(
      badSource.resolvePlayback('1001'),
      throwsA(
        isA<MusicFeedException>()
            .having((error) => error.code, 'code', 'BAD_RESPONSE')
            .having((error) => error.message, 'message', '播放地址不合法'),
      ),
    );
    await badSource.close();
  });

  test('网易云音乐歌词：解析 LRC 并缓存，空歌词返回 null，失败可重试', () async {
    final transport = FakeMusicFeedTransport(_handler);
    final source = NeteaseMusicFeedSource(
      transport: transport,
      identityStore: MemoryNeteaseIdentityStore(),
    );
    final lyrics = await source.fetchLyrics('1001');
    expect(lyrics, isNotNull);
    expect(lyrics!.type, 'lrc');
    expect(lyrics.lines.map((line) => line.text), ['第一句', '第二句']);
    expect(
      lyrics.lines.first.start,
      const Duration(seconds: 12, milliseconds: 500),
    );
    expect(
      lyrics.lines.first.duration,
      const Duration(seconds: 7, milliseconds: 500),
    );
    final lyricRequests = transport.requests
        .where((request) => request.url.contains('/api/song/lyric'))
        .toList();
    expect(lyricRequests, hasLength(1));
    final lyricUri = Uri.parse(lyricRequests.single.url);
    expect(lyricUri.queryParameters['id'], '1001');
    expect(lyricUri.queryParameters['lv'], '1');
    expect(lyricUri.queryParameters['kv'], '1');
    expect(lyricUri.queryParameters['tv'], '-1');
    expect(lyricRequests.single.headers.containsKey('Cookie'), isFalse);

    final cached = await source.fetchLyrics('1001');
    expect(identical(cached, lyrics), isTrue);
    expect(
      transport.requests
          .where((request) => request.url.contains('/api/song/lyric'))
          .length,
      1,
    );

    final empty = await source.fetchLyrics('1002');
    expect(empty, isNull);
    await source.close();

    final failing = NeteaseMusicFeedSource(
      transport: FakeMusicFeedTransport(
        (_) => const MusicFeedHttpResponse(status: 500, body: '{}'),
      ),
      identityStore: MemoryNeteaseIdentityStore(),
    );
    await expectLater(
      failing.fetchLyrics('1001'),
      throwsA(
        isA<MusicFeedException>().having(
          (error) => error.message,
          'message',
          '网易云音乐暂时不可用，请稍后重试',
        ),
      ),
    );
    await failing.close();
  });

  test('网易云音乐登录播放：携带账号 Cookie 完整播放，无地址回退匿名试听', () async {
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/api/song/enhance/player/url')) {
        final cookie = request.headers['Cookie'] ?? '';
        final id = uri.queryParameters['id'];
        if (cookie.contains('MUSIC_U=user-token')) {
          if (id == '1003') return _fixtureResponse('play_url_empty.json');
          return _fixtureResponse('play_url.json');
        }
        return _fixtureResponse('play_url_trial.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final credential = const NeteaseCredential(
      musicU: 'user-token',
      csrf: 'csrf-token',
      uid: '42',
    ).toJsonString();
    final source = NeteaseMusicFeedSource(
      transport: transport,
      identityStore: MemoryNeteaseIdentityStore(),
      credentialProvider: () => credential,
    );

    final free = await source.resolvePlayback('1001');
    expect(free.streamUrl, 'https://m701.music.126.net/test.mp3?x=1');
    expect(free.preview, isFalse);
    final firstRequest = transport.requests.last;
    expect(
      firstRequest.headers['Cookie'],
      'MUSIC_U=user-token; __csrf=csrf-token; os=pc; appver=8.9.70',
    );

    final trial = await source.resolvePlayback('1003');
    expect(trial.streamUrl, 'https://m801.music.126.net/trial.mp3');
    expect(trial.preview, isTrue);
    final playbackRequests = transport.requests
        .where((request) => request.url.contains('player/url'))
        .toList();
    expect(playbackRequests, hasLength(3));
    expect(
      playbackRequests[1].headers['Cookie'],
      contains('MUSIC_U=user-token'),
    );
    expect(playbackRequests[2].headers['Cookie'], isNot(contains('MUSIC_U')));
    await source.close();
  });

  test('网易云音乐登录推荐池：每日推荐携带账号 Cookie，失败回退匿名每日推荐', () async {
    var failLoggedInDaily = false;
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/api/v3/discovery/recommend/songs')) {
        final cookie = request.headers['Cookie'] ?? '';
        if (cookie.contains('MUSIC_U=user-token')) {
          if (failLoggedInDaily) {
            return const MusicFeedHttpResponse(status: 500, body: '{}');
          }
          return MusicFeedHttpResponse(
            status: 200,
            body: jsonEncode({
              'code': 200,
              'data': {
                'dailySongs': [
                  {
                    'id': 4001,
                    'name': '账号每日推荐',
                    'ar': [
                      {'name': '账号歌手'},
                    ],
                    'al': {
                      'name': '账号专辑',
                      'picUrl': 'http://p1.music.126.net/account.jpg',
                    },
                    'dt': 200000,
                    'fee': 8,
                  },
                ],
              },
            }),
          );
        }
        return _fixtureResponse('daily_songs.json');
      }
      return _handler(request);
    });
    final credential = const NeteaseCredential(
      musicU: 'user-token',
      csrf: 'csrf-token',
      uid: '42',
    ).toJsonString();
    final source = NeteaseMusicFeedSource(
      transport: transport,
      identityStore: MemoryNeteaseIdentityStore(),
      credentialProvider: () => credential,
    );
    final page = await source.fetchRecommendations(
      const MusicFeedQuery(limit: 9),
    );
    expect(page.items.first.id, '4001');
    final dailyRequest = transport.requests.firstWhere(
      (request) => request.url.contains('/api/v3/discovery/recommend/songs'),
    );
    expect(dailyRequest.headers['Cookie'], contains('MUSIC_U=user-token'));
    await source.close();

    failLoggedInDaily = true;
    final fallbackTransport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/api/v3/discovery/recommend/songs')) {
        final cookie = request.headers['Cookie'] ?? '';
        if (cookie.contains('MUSIC_U=user-token')) {
          return const MusicFeedHttpResponse(status: 500, body: '{}');
        }
        return _fixtureResponse('daily_songs.json');
      }
      return _handler(request);
    });
    final fallbackSource = NeteaseMusicFeedSource(
      transport: fallbackTransport,
      identityStore: MemoryNeteaseIdentityStore(),
      credentialProvider: () => credential,
    );
    final fallbackPage = await fallbackSource.fetchRecommendations(
      const MusicFeedQuery(limit: 9),
    );
    expect(fallbackPage.items.first.id, '1001');
    final dailyRequests = fallbackTransport.requests
        .where(
          (request) =>
              request.url.contains('/api/v3/discovery/recommend/songs'),
        )
        .toList();
    expect(dailyRequests, hasLength(2));
    expect(
      dailyRequests.first.headers['Cookie'],
      contains('MUSIC_U=user-token'),
    );
    expect(dailyRequests.last.headers.containsKey('Cookie'), isFalse);
    await fallbackSource.close();
  });
}
