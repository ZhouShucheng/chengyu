import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/qq/qq_crypto.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/qq/qq_credential.dart';

import '../../support/fake_music_feed.dart';

String _fixture(String name) =>
    File('test/fixtures/music_feed/qq/$name').readAsStringSync();

MusicFeedHttpResponse _fixtureResponse(String name) =>
    MusicFeedHttpResponse(status: 200, body: _fixture(name));

MusicFeedHttpResponse _poolHandler(
  MusicFeedHttpRequest request, {
  String playlistId = '1001',
}) {
  final body = request.body == null
      ? const <String, dynamic>{}
      : jsonDecode(request.body!) as Map<String, dynamic>;
  final block = body['req_0'] as Map<String, dynamic>? ?? const {};
  final module = block['module'] as String? ?? '';
  final method = block['method'] as String? ?? '';
  if (module == 'music.playlist.PlaylistSquare') {
    return _fixtureResponse('recommend_playlists.json');
  }
  if (module == 'music.srfDissInfo.aiDissInfo' &&
      method == 'uniform_get_Dissinfo') {
    return _fixtureResponse('playlist_$playlistId.json');
  }
  if (module == 'newsong.NewSongServer') {
    return _fixtureResponse('new_songs.json');
  }
  if (module == 'musicToplist.ToplistInfoServer') {
    return _fixtureResponse('chart.json');
  }
  return const MusicFeedHttpResponse(status: 404, body: '{}');
}

MusicFeedHttpResponse _radioResponse(Iterable<int> indexes) =>
    MusicFeedHttpResponse(
      status: 200,
      body: jsonEncode({
        'code': 0,
        'req_0': {
          'code': 0,
          'data': {
            'tracks': [
              for (final index in indexes)
                {
                  'id': 800000 + index,
                  'mid': 'radio${index.toString().padLeft(4, '0')}',
                  'name': '电台歌曲$index',
                  'interval': 180,
                  'singer': [
                    {'name': '电台歌手$index'},
                  ],
                  'album': {'mid': 'radioalb$index', 'name': '电台专辑$index'},
                  'file': {
                    'media_mid': 'radio${index.toString().padLeft(4, '0')}',
                  },
                  'pay': {'pay_play': 0},
                },
            ],
          },
        },
      }),
    );

void main() {
  test('QQ 音乐推荐源：公开推荐歌单 + 推荐新歌混合分页、过滤已播放且匿名无 Cookie', () async {
    final transport = FakeMusicFeedTransport(_poolHandler);
    final source = QqMusicFeedSource(
      transport: transport,
      identityStore: MemoryQqIdentityStore(),
      now: () => DateTime(2026, 12, 22),
    );

    final first = await source.fetchRecommendations(
      const MusicFeedQuery(limit: 3),
    );
    expect(first.items.map((item) => item.id), [
      '001lVP1700Fxgw',
      '001aOKKO2hKwPS',
      '000Ray702S8K40',
    ]);
    expect(first.hasMore, isTrue);
    expect(first.nextCursor, isNotNull);
    final item = first.items.first;
    expect(item.title, '时间线');
    expect(item.artist, '于冬然');
    expect(item.album, '时间线');
    expect(item.duration, const Duration(seconds: 200));
    expect(item.source, 'QQ 音乐');
    expect(item.streamUrl, isEmpty);
    expect(
      item.coverUrl,
      'https://y.qq.com/music/photo_new/T002R300x300M000alb1.jpg',
    );
    expect(item.coverHeaders['User-Agent'], contains('Mozilla'));
    expect(item.coverHeaders['Referer'], 'https://y.qq.com/');

    final second = await source.fetchRecommendations(
      MusicFeedQuery(cursor: first.nextCursor, limit: 3),
    );
    expect(second.items.map((item) => item.id), ['003s1uFu49Hz1Z']);
    expect(second.hasMore, isFalse);
    expect(second.nextCursor, isNull);

    for (final request in transport.requests) {
      expect(request.headers['Cookie'], isNull);
      expect(request.headers['Referer'], 'https://y.qq.com/');
    }
    expect(
      transport.requests.where((r) => r.url.contains('musicu.fcg')),
      hasLength(3),
    );
    expect(source.info.id, 'qq');
    expect(source.info.name, 'QQ 音乐');
    expect(source.info.supportsLyrics, isTrue);
    await source.close();
  });

  test('QQ 音乐推荐源：轮换计数切换推荐歌单，歌单 / 新歌全部失败时回退热歌榜', () async {
    final transport = FakeMusicFeedTransport(
      (request) => _poolHandler(request, playlistId: '1002'),
    );
    final source = QqMusicFeedSource(
      transport: transport,
      identityStore: MemoryQqIdentityStore(
        const QqAnonymousIdentity(guid: '10000', rotation: 1),
      ),
    );
    final page = await source.fetchRecommendations(
      const MusicFeedQuery(limit: 4),
    );
    expect(page.items.map((item) => item.id), [
      '001aOKKO2hKwPS',
      '0029Zemv0kR1ur',
      '000Ray702S8K40',
      '003s1uFu49Hz1Z',
    ]);
    await source.close();

    final fallbackTransport = FakeMusicFeedTransport((request) {
      final body = jsonDecode(request.body!) as Map<String, dynamic>;
      final module = (body['req_0'] as Map)['module'] as String;
      if (module == 'musicToplist.ToplistInfoServer') {
        return _fixtureResponse('chart.json');
      }
      return const MusicFeedHttpResponse(
        status: 200,
        body: '{"code":0,"req_0":{"code":0,"data":{}}}',
      );
    });
    final fallback = QqMusicFeedSource(transport: fallbackTransport);
    final fallbackPage = await fallback.fetchRecommendations(
      const MusicFeedQuery(limit: 3),
    );
    expect(fallbackPage.items.map((item) => item.id), ['0029Zemv0kR1ur']);
    await fallback.close();
  });

  test('QQ 音乐匿名播放：免费歌曲完整播放且不携带登录态', () async {
    final transport = FakeMusicFeedTransport((request) {
      final body = request.body == null
          ? const <String, dynamic>{}
          : jsonDecode(request.body!) as Map<String, dynamic>;
      final block = body['req_0'] as Map<String, dynamic>? ?? const {};
      final module = block['module'] as String? ?? '';
      if (module == 'music.vkey.GetVkey' || module == 'vkey.GetVkeyServer') {
        return _fixtureResponse('vkey.json');
      }
      if (module == 'music.trackInfo.UniformRuleCtrl') {
        return _fixtureResponse('account_track_info.json');
      }
      return _poolHandler(request);
    });
    final source = QqMusicFeedSource(
      transport: transport,
      identityStore: MemoryQqIdentityStore(),
    );
    await source.fetchRecommendations(const MusicFeedQuery(limit: 1));
    final playback = await source.resolvePlayback('001lVP1700Fxgw');
    expect(
      playback.streamUrl,
      'https://isure.stream.qqmusic.qq.com/M500001lVP1700Fxgw001lVP1700Fxgw.mp3?vkey=abc',
    );
    expect(playback.preview, isFalse);
    expect(playback.headers['Referer'], 'https://y.qq.com/');
    final vkeyRequest = transport.requests.lastWhere(
      (r) => r.body?.contains('music.vkey.GetVkey') ?? false,
    );
    final vkeyBody = jsonDecode(vkeyRequest.body!) as Map<String, dynamic>;
    final param = (vkeyBody['req_0'] as Map)['param'] as Map;
    expect(param['guid'], '10000');
    expect(param['uin'], '0');
    expect(param['loginflag'], 0);
    expect(param['filename'], ['M500001lVP1700Fxgw001lVP1700Fxgw.mp3']);
    final comm = vkeyBody['comm'] as Map;
    expect(comm['uin'], '0');
    expect(comm['authst'], isNull);
    expect(vkeyRequest.headers['Cookie'], isNull);
    await source.close();
  });

  test('QQ 音乐匿名播放：会员歌曲回退 RS02 公开试听并标记 preview', () async {
    final transport = FakeMusicFeedTransport((request) {
      final body = request.body == null
          ? const <String, dynamic>{}
          : jsonDecode(request.body!) as Map<String, dynamic>;
      final block = body['req_0'] as Map<String, dynamic>? ?? const {};
      final module = block['module'] as String? ?? '';
      if (module == 'music.vkey.GetVkey' || module == 'vkey.GetVkeyServer') {
        final param = block['param'] as Map? ?? const {};
        final filenames = (param['filename'] as List?) ?? const [];
        final trial = filenames.any(
          (name) => name is String && name.startsWith('RS02'),
        );
        return _fixtureResponse(trial ? 'vkey_trial.json' : 'vkey_empty.json');
      }
      if (module == 'music.trackInfo.UniformRuleCtrl') {
        return _fixtureResponse('account_track_info.json');
      }
      return _poolHandler(request);
    });
    final source = QqMusicFeedSource(
      transport: transport,
      identityStore: MemoryQqIdentityStore(),
    );
    await source.fetchRecommendations(const MusicFeedQuery(limit: 1));
    final playback = await source.resolvePlayback('001lVP1700Fxgw');
    expect(
      playback.streamUrl,
      'https://isure.stream.qqmusic.qq.com/RS02001lVP1700Fxgw.mp3?vkey=trial',
    );
    expect(playback.preview, isTrue);
    final trialRequest = transport.requests.lastWhere((request) {
      final raw = request.body;
      if (raw == null) return false;
      final body = jsonDecode(raw) as Map<String, dynamic>;
      final block = body['req_0'] as Map<String, dynamic>? ?? const {};
      final module = block['module'] as String? ?? '';
      if (module != 'music.vkey.GetVkey' && module != 'vkey.GetVkeyServer') {
        return false;
      }
      final param = block['param'] as Map? ?? const {};
      final filenames = (param['filename'] as List?) ?? const [];
      return filenames.any((name) => name is String && name.startsWith('RS02'));
    });
    final trialBody = jsonDecode(trialRequest.body!) as Map<String, dynamic>;
    final trialParam = (trialBody['req_0'] as Map)['param'] as Map;
    expect(trialParam['filename'], ['RS02001lVP1700Fxgw.mp3']);
    expect(trialParam['uin'], '0');
    expect(trialParam['loginflag'], 0);
    expect(trialRequest.headers['Cookie'], isNull);
    await source.close();
  });

  test('QQ 音乐登录后猜你喜欢：每批 5 首多批去重，持续按需补歌', () async {
    var radioCalls = 0;
    const batches = <List<int>>[
      [1, 2, 3, 4, 5],
      [6, 7, 8, 9, 10],
      [9, 10, 11, 12, 13],
      [12, 13, 14, 15, 16],
    ];
    final transport = FakeMusicFeedTransport((request) {
      final body = request.body == null
          ? const <String, dynamic>{}
          : jsonDecode(request.body!) as Map<String, dynamic>;
      final block = body['req_0'] as Map<String, dynamic>? ?? const {};
      if (block['module'] == 'music.radioProxy.MbTrackRadioSvr') {
        final param = block['param'] as Map<String, dynamic>;
        expect(param['num'], 5);
        final batch = batches[radioCalls.clamp(0, batches.length - 1)];
        radioCalls += 1;
        return _radioResponse(batch);
      }
      return _poolHandler(request);
    });
    final credential = const QqCredential(uin: '10001', musicKey: 'music-key');
    final source = QqMusicFeedSource(
      transport: transport,
      identityStore: MemoryQqIdentityStore(),
      qqCredential: credential.toJsonString(),
    );

    final first = await source.fetchRecommendations(
      const MusicFeedQuery(limit: 9),
    );
    expect(first.items.map((item) => item.id), [
      for (var i = 1; i <= 9; i += 1) 'radio${i.toString().padLeft(4, '0')}',
    ]);
    expect(first.hasMore, isTrue);
    expect(radioCalls, 2);
    expect(
      transport.requests.first.headers['Cookie'],
      contains('qm_keyst=music-key'),
    );

    final second = await source.fetchRecommendations(
      MusicFeedQuery(
        limit: 6,
        excludeIds: first.items.map((item) => item.id).toList(),
      ),
    );
    expect(second.items.map((item) => item.id), [
      'radio0010',
      'radio0011',
      'radio0012',
      'radio0013',
      'radio0014',
      'radio0015',
    ]);
    expect(second.hasMore, isTrue);
    expect(radioCalls, 4);
    expect(
      transport.requests.where(
        (request) => request.body?.contains('PlaylistSquare') ?? false,
      ),
      isEmpty,
    );
    await source.close();
  });

  test('QQ 音乐登录后猜你喜欢：重复批次有界并回退公开池', () async {
    var radioCalls = 0;
    final transport = FakeMusicFeedTransport((request) {
      final body = request.body == null
          ? const <String, dynamic>{}
          : jsonDecode(request.body!) as Map<String, dynamic>;
      final block = body['req_0'] as Map<String, dynamic>? ?? const {};
      if (block['module'] == 'music.radioProxy.MbTrackRadioSvr') {
        radioCalls += 1;
        return _radioResponse(const [1, 2, 3, 4, 5]);
      }
      return _poolHandler(request);
    });
    final credential = const QqCredential(uin: '10001', musicKey: 'music-key');
    final source = QqMusicFeedSource(
      transport: transport,
      identityStore: MemoryQqIdentityStore(),
      qqCredential: credential.toJsonString(),
    );

    final page = await source.fetchRecommendations(
      const MusicFeedQuery(limit: 9),
    );
    expect(radioCalls, 8);
    expect(page.items, isNotEmpty);
    expect(page.items.first.id, '001lVP1700Fxgw');
    await source.close();
  });

  test('QQ 音乐登录后播放：请求 vkey 普通 / 试听，无权益回退试听，无可用地址提示', () async {
    var vkeyMode = 'full';
    final transport = FakeMusicFeedTransport((request) {
      final body = request.body == null
          ? const <String, dynamic>{}
          : jsonDecode(request.body!) as Map<String, dynamic>;
      final block = body['req_0'] as Map<String, dynamic>? ?? const {};
      final module = block['module'] as String? ?? '';
      if (module == 'music.vkey.GetVkey' || module == 'vkey.GetVkeyServer') {
        final param = block['param'] as Map? ?? const {};
        final filenames = (param['filename'] as List?) ?? const [];
        final trial = filenames.any(
          (name) => name is String && name.startsWith('RS02'),
        );
        if (vkeyMode == 'full') return _fixtureResponse('vkey.json');
        if (vkeyMode == 'preview') return _fixtureResponse('vkey_preview.json');
        if (vkeyMode == 'trialFallback') {
          return _fixtureResponse(
            trial ? 'vkey_trial.json' : 'vkey_empty.json',
          );
        }
        return _fixtureResponse('vkey_empty.json');
      }
      if (module == 'music.trackInfo.UniformRuleCtrl') {
        return _fixtureResponse('account_track_info.json');
      }
      return _poolHandler(request);
    });
    final credential = const QqCredential(uin: '10001', musicKey: 'music-key');
    final source = QqMusicFeedSource(
      transport: transport,
      identityStore: MemoryQqIdentityStore(),
      qqCredential: credential.toJsonString(),
    );
    await source.fetchRecommendations(const MusicFeedQuery(limit: 1));
    final full = await source.resolvePlayback('001lVP1700Fxgw');
    expect(
      full.streamUrl,
      'https://isure.stream.qqmusic.qq.com/M500001lVP1700Fxgw001lVP1700Fxgw.mp3?vkey=abc',
    );
    expect(full.preview, isFalse);
    expect(full.headers['Referer'], 'https://y.qq.com/');
    final vkeyRequest = transport.requests.lastWhere(
      (r) => r.body?.contains('music.vkey.GetVkey') ?? false,
    );
    final vkeyBody = jsonDecode(vkeyRequest.body!) as Map<String, dynamic>;
    final param = (vkeyBody['req_0'] as Map)['param'] as Map;
    expect(param['songmid'], ['001lVP1700Fxgw']);
    expect(param['filename'], ['M500001lVP1700Fxgw001lVP1700Fxgw.mp3']);
    expect(param['uin'], '10001');
    expect(param['loginflag'], 1);
    final comm = vkeyBody['comm'] as Map;
    expect(comm['authst'], 'music-key');
    expect(vkeyRequest.headers['Cookie'], contains('qm_keyst=music-key'));

    vkeyMode = 'preview';
    final preview = await source.resolvePlayback('001lVP1700Fxgw');
    expect(preview.preview, isTrue);

    vkeyMode = 'trialFallback';
    final fallback = await source.resolvePlayback('001lVP1700Fxgw');
    expect(fallback.preview, isTrue);
    expect(fallback.streamUrl, contains('RS02001lVP1700Fxgw.mp3'));

    vkeyMode = 'empty';
    await expectLater(
      source.resolvePlayback('001lVP1700Fxgw'),
      throwsA(
        isA<MusicFeedException>().having((e) => e.code, 'code', 'UNSUPPORTED'),
      ),
    );
    await source.close();
  });

  test('QQ 音乐歌词：主接口解析 LRC 并缓存，失败时回退旧 CGI', () async {
    final transport = FakeMusicFeedTransport((request) {
      final body = request.body == null
          ? const <String, dynamic>{}
          : jsonDecode(request.body!) as Map<String, dynamic>;
      final block = body['req_0'] as Map<String, dynamic>? ?? const {};
      final module = block['module'] as String? ?? '';
      if (module == 'music.musichallSong.PlayLyricInfo') {
        return _fixtureResponse('lyric.json');
      }
      return _poolHandler(request);
    });
    final source = QqMusicFeedSource(transport: transport);
    final lyrics = await source.fetchLyrics('001lVP1700Fxgw');
    expect(lyrics, isNotNull);
    expect(lyrics!.lines.map((line) => line.text), ['第一句', '第二句', '第三句']);
    expect(lyrics.lines.first.start, const Duration(seconds: 1));
    final again = await source.fetchLyrics('001lVP1700Fxgw');
    expect(identical(lyrics, again), isTrue);
    expect(
      transport.requests.where(
        (r) => r.body?.contains('PlayLyricInfo') ?? false,
      ),
      hasLength(1),
    );
    await source.close();

    final fallbackTransport = FakeMusicFeedTransport((request) {
      if (request.url.contains('fcg_query_lyric_new.fcg')) {
        return _fixtureResponse('legacy_lyric.json');
      }
      return const MusicFeedHttpResponse(
        status: 200,
        body: '{"code":0,"req_0":{"code":0,"data":{"lyric":""}}}',
      );
    });
    final fallback = QqMusicFeedSource(transport: fallbackTransport);
    final fallbackLyrics = await fallback.fetchLyrics('001lVP1700Fxgw');
    expect(fallbackLyrics?.lines.map((line) => line.text), ['兜底第一句', '兜底第二句']);
    final legacyRequest = fallbackTransport.requests.last;
    expect(legacyRequest.headers['Cookie'], isNull);
    await fallback.close();
  });

  test('QQ 请求签名与 ag-1 加密固定向量', () {
    const body =
        r'{"comm":{"ct":24},"req_0":{"module":"m","method":"x","param":{}}}';
    final nonce = Uint8List.fromList(List.generate(12, (index) => index));
    expect(
      qqEncryptAg1(body, nonce: nonce),
      'AAECAwQFBgcICQoLKpKtOA1Q5TspuJH/gb3nZVwXzQga/hCR0PTb/ET7i0zcAotpHJA3J0D+qQpzu6rgdY5FKSJwcv1flCU4BSlFhJIAZ6YWlh2qvwcoTSQTJRKU',
    );
    expect(
      qqWebSign(r'{"comm":{"ct":11}}'),
      'zzc59fd0a5v8pablerq2e9axkocuvf4gymq5s0e895b63',
    );
    expect(qqHash33('abc', init: 5381), 193485963);
  });
}
