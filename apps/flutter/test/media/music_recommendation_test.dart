import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/qq/qq_credential.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/capabilities/vault/vault.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recent_store.dart';
import 'package:chengyu_app/features/music/session/music_recommendation_controller.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';

import '../support/fake_music_playback.dart';

Future<void> _settle() async {
  for (var i = 0; i < 20; i += 1) {
    await Future<void>.delayed(Duration.zero);
  }
}

class _MemorySettingsSink implements MediaSettingsSink {
  MediaSettings settings = const MediaSettings();

  @override
  Future<MediaSettings> load() async => settings;

  @override
  Future<void> save(MediaSettings value) async {
    settings = value;
  }
}

class _FakeVault implements CredentialVault {
  final Map<String, String> values = {};

  @override
  bool get supported => true;

  @override
  Future<Map<String, String>> loadAll() async => Map.of(values);

  @override
  Future<void> save(String platform, String value) async {
    values[platform] = value;
  }

  @override
  Future<void> remove(String platform) async {
    values.remove(platform);
  }
}

MusicFeedHttpResponse _json(Object body, {int status = 200}) =>
    MusicFeedHttpResponse(status: status, body: jsonEncode(body));

Map<String, dynamic> _itemJson(
  String id, {
  String? title,
  String? source = '汽水音乐',
}) => {
  'id': id,
  'title': title ?? '推荐$id',
  'artist': '作者$id',
  'album': '专辑$id',
  'durationMs': 60000,
  'streamUrl': 'https://cdn.example.com/$id.mp3',
  'source': source,
};

MusicTrack _remoteTrack(String id, {String? url, DateTime? expiresAt}) =>
    MusicTrack(
      title: '远程$id',
      artist: '作者',
      source: '在线推荐',
      duration: const Duration(minutes: 1),
      remote: RemoteMusicInfo(
        id: id,
        streamUrl: url ?? 'https://cdn.example.com/$id.mp3',
        expiresAt: expiresAt,
      ),
    );

class _ScriptedTransport implements MusicFeedTransport {
  _ScriptedTransport(this.handler);

  MusicFeedHttpResponse Function(MusicFeedHttpRequest request) handler;
  final List<MusicFeedHttpRequest> requests = [];

  @override
  Future<MusicFeedHttpResponse> send(MusicFeedHttpRequest request) async {
    requests.add(request);
    return handler(request);
  }

  @override
  Future<void> close() async {}
}

class _Env {
  _Env({
    required this.session,
    required this.engine,
    required this.controller,
    required this.transport,
    required this.store,
    required this.sessionStore,
    required this.progress,
  });

  final MusicPlaybackSession session;
  final FakeMusicPlaybackEngine engine;
  final MusicRecommendationController controller;
  final _ScriptedTransport transport;
  final MediaSettingsStore store;
  final MemoryMusicSessionStore sessionStore;
  final MemoryMusicProgressStore progress;

  void dispose() {
    controller.dispose();
    session.dispose();
    store.dispose();
  }
}

Future<_Env> _createEnv(
  _ScriptedTransport transport, {
  bool enabled = true,
}) async {
  final store = MediaSettingsStore(
    sink: _MemorySettingsSink(),
    vault: _FakeVault(),
  );
  await store.init();
  await store.setMusicFeed(
    enabled: enabled,
    url: 'https://feed.example.com',
    token: 'token',
  );
  await store.setMusicFeedSource('custom');
  final engine = FakeMusicPlaybackEngine();
  final sessionStore = MemoryMusicSessionStore();
  final progress = MemoryMusicProgressStore();
  final session = MusicPlaybackSession(
    engine: engine,
    progressStore: progress,
    sessionStore: sessionStore,
    recentStore: MemoryMusicRecentStore(),
    audioFocus: const NoopAudioFocusService(),
  );
  final controller = MusicRecommendationController(
    session: session,
    settings: store,
    sourceFactory: (descriptor, settings) => CustomContractSource(
      baseUrl: settings.musicFeedUrl,
      token: settings.musicFeedToken,
      transport: transport,
    ),
  );
  return _Env(
    session: session,
    engine: engine,
    controller: controller,
    transport: transport,
    store: store,
    sessionStore: sessionStore,
    progress: progress,
  );
}

void main() {
  test('在线推荐曲目走过期刷新与失败重试，记录最近播放但不写会话快照与进度', () async {
    final engine = FakeMusicPlaybackEngine();
    final sessionStore = MemoryMusicSessionStore();
    final progress = MemoryMusicProgressStore();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: progress,
      sessionStore: sessionStore,
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    var refreshes = 0;
    session.refreshRemoteTrack = (track) async {
      refreshes += 1;
      final id = track.remote!.id;
      return track.copyWith(
        remote: RemoteMusicInfo(
          id: id,
          streamUrl: 'https://cdn.example.com/$id-fresh.mp3',
          expiresAt: DateTime.now().add(const Duration(hours: 1)),
          headers: const {'Referer': 'https://music.example.com/'},
        ),
      );
    };

    // 已过期的地址在打开前直接刷新。
    await session.playQueue([
      _remoteTrack(
        'old',
        url: 'https://cdn.example.com/old-expired.mp3',
        expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
      ),
    ], startIndex: 0);
    expect(refreshes, 1);
    expect(
      engine.remoteOpened.containsKey('https://cdn.example.com/old-fresh.mp3'),
      isTrue,
    );
    expect(session.isRecommendationQueue, isTrue);
    expect(
      session.currentTrack?.remote?.streamUrl,
      'https://cdn.example.com/old-fresh.mp3',
    );
    expect(
      engine.remoteSources.last.headers['Referer'],
      'https://music.example.com/',
    );
    expect(session.recentTracks.map((track) => track.remote?.id), ['old']);
    expect(sessionStore.snapshot, isNull);
    await session.flush();
    expect(progress.positions, isEmpty);

    // 未过期但播放失败：刷新一次后重新打开。
    engine.failRemoteUrls.add('https://cdn.example.com/bad.mp3');
    await session.playQueue([
      _remoteTrack(
        'bad',
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
      ),
    ], startIndex: 0);
    expect(refreshes, 2);
    expect(
      engine.remoteOpened.containsKey('https://cdn.example.com/bad-fresh.mp3'),
      isTrue,
    );
    expect(session.error, isNull);
    expect(sessionStore.snapshot, isNull);
    expect(session.recentTracks.map((track) => track.remote?.id), [
      'bad',
      'old',
    ]);
  });

  test('推荐控制器分页预取、追加不打断当前播放，失败可重试', () async {
    var failSecondPage = true;
    final transport = _ScriptedTransport((request) {
      if (request.url.endsWith('/playback')) {
        final id = Uri.decodeComponent(
          request.url.split('/v1/tracks/').last.replaceAll('/playback', ''),
        );
        return _json({
          'streamUrl': 'https://cdn.example.com/$id-refreshed.mp3',
          'expiresAt': DateTime.now()
              .add(const Duration(hours: 1))
              .toUtc()
              .toIso8601String(),
        });
      }
      final body = jsonDecode(request.body!) as Map<String, dynamic>;
      final cursor = body['cursor'];
      if (cursor == null) {
        return _json({
          'items': [for (var i = 1; i <= 4; i += 1) _itemJson('t$i')],
          'nextCursor': 'cursor-2',
          'hasMore': true,
        });
      }
      if (failSecondPage) {
        failSecondPage = false;
        return _json({'error': 'boom'}, status: 500);
      }
      return _json({
        'items': [for (var i = 5; i <= 7; i += 1) _itemJson('t$i')],
        'nextCursor': null,
        'hasMore': false,
      });
    });
    final env = await _createEnv(transport);
    addTearDown(env.dispose);

    await env.controller.startFresh();
    expect(env.controller.status, MusicRecommendationStatus.ready);
    expect(env.session.queue, hasLength(4));
    expect(env.session.index, 0);
    expect(env.session.currentTrack?.remote?.id, 't1');
    expect(env.session.currentTrack?.source, '汽水音乐');
    expect(
      env.engine.remoteOpened.containsKey('https://cdn.example.com/t1.mp3'),
      isTrue,
    );
    expect(transport.requests, hasLength(1));
    expect(env.sessionStore.snapshot, isNull);
    expect(env.session.recentTracks.map((track) => track.remote?.id), ['t1']);

    // 滑到倒数第三首时自动预取下一页；第二页失败不打断当前曲。
    await env.session.jumpTo(2);
    await _settle();
    expect(transport.requests, hasLength(2));
    expect(env.controller.moreError, '推荐服务暂时不可用，请稍后重试');
    expect(env.session.queue, hasLength(4));
    expect(env.session.index, 2);
    expect(env.session.currentTrack?.remote?.id, 't3');
    expect(env.session.error, isNull);
    expect(env.session.playing, isTrue);

    // 点按重试后追加第二页，当前曲与下标不变；之后自动播到下一页。
    await env.controller.retryMore();
    await _settle();
    expect(env.controller.moreError, isNull);
    expect(env.session.queue, hasLength(7));
    expect(env.session.index, 2);
    expect(env.session.currentTrack?.remote?.id, 't3');
    expect(env.controller.hasMore, isFalse);
    final secondBody =
        jsonDecode(transport.requests[2].body!) as Map<String, dynamic>;
    expect(secondBody['cursor'], 'cursor-2');
    expect(secondBody['excludeIds'], containsAll(['t1', 't2', 't3', 't4']));

    // 当前曲可正常切到追加的下一页。
    await env.session.skipNext();
    expect(env.session.currentTrack?.remote?.id, 't4');
    await env.session.skipNext();
    expect(env.session.currentTrack?.remote?.id, 't5');
    expect(
      env.engine.remoteOpened.containsKey('https://cdn.example.com/t5.mp3'),
      isTrue,
    );

    // 刷新播放地址走播放地址接口。
    final refreshed = await env.controller.refreshTrack(
      env.session.currentTrack!,
    );
    expect(
      refreshed?.remote?.streamUrl,
      'https://cdn.example.com/t5-refreshed.mp3',
    );
    expect(
      transport.requests.last.url,
      'https://feed.example.com/v1/tracks/t5/playback',
    );

    // 切回本地队列后推荐流不再生效，控制器不再预取。
    await env.session.playQueue([
      const MusicTrack(
        title: '本地曲',
        location: DownloadLocation.file('/local.m4a'),
      ),
    ]);
    expect(env.controller.active, isFalse);
    expect(env.session.isRecommendationQueue, isFalse);
  });

  test('未配置音源时开始推荐给出提示；空结果与无更多状态正常结束', () async {
    final transport = _ScriptedTransport(
      (_) => _json({'items': [], 'nextCursor': null, 'hasMore': false}),
    );
    final env = await _createEnv(transport, enabled: false);
    addTearDown(env.dispose);
    expect(env.controller.configured, isFalse);
    await env.controller.startFresh();
    expect(env.controller.status, MusicRecommendationStatus.error);
    expect(env.controller.error, '请先在设置中配置在线推荐音源');
    expect(env.session.hasTrack, isFalse);

    await env.store.setMusicFeed(
      enabled: true,
      url: 'https://feed.example.com',
      token: 'token',
    );
    expect(env.controller.configured, isTrue);
    await env.controller.startFresh();
    expect(env.controller.status, MusicRecommendationStatus.error);
    expect(env.controller.error, '暂时没有推荐歌曲，请稍后再试');
    expect(env.session.hasTrack, isFalse);
  });

  test('推荐流播完当前曲后新一页追加可自动继续播放', () async {
    var page = 0;
    final transport = _ScriptedTransport((request) {
      page += 1;
      if (page == 1) {
        return _json({
          'items': [_itemJson('a1')],
          'nextCursor': 'next',
          'hasMore': true,
        });
      }
      return _json({
        'items': [_itemJson('a2')],
        'nextCursor': null,
        'hasMore': false,
      });
    });
    final env = await _createEnv(transport);
    addTearDown(env.dispose);
    await env.controller.startFresh();
    expect(env.session.currentTrack?.remote?.id, 'a1');
    final first = env.engine.remoteOpened['https://cdn.example.com/a1.mp3']!;
    // 起始页只有 1 首且还有更多：控制器会自动预取，等第二页追加到队尾。
    await _settle();
    expect(env.session.queue, hasLength(2));

    // 自然播完首曲后自动进入下一首。
    first.complete();
    await _settle();
    expect(env.session.currentTrack?.remote?.id, 'a2');
    expect(
      env.engine.remoteOpened.containsKey('https://cdn.example.com/a2.mp3'),
      isTrue,
    );
  });

  test('仿汽水推荐流滑动窗口：初始 9 首、倒数第三补 6 首、上滑移除与下滑加回历史', () async {
    final limits = <int>[];
    final cursors = <String?>[];
    final transport = _ScriptedTransport((request) {
      final body = jsonDecode(request.body!) as Map<String, dynamic>;
      final limit = body['limit'] as int;
      final cursor = body['cursor'] as String?;
      limits.add(limit);
      cursors.add(cursor);
      final start = switch (cursor) {
        null => 1,
        'c2' => 10,
        'c3' => 16,
        'c4' => 22,
        _ => 100,
      };
      final next = switch (cursor) {
        null => 'c2',
        'c2' => 'c3',
        'c3' => 'c4',
        _ => null,
      };
      return _json({
        'items': [
          for (var i = start; i < start + limit; i += 1) _itemJson('t$i'),
        ],
        'nextCursor': next,
        'hasMore': next != null,
      });
    });
    final env = await _createEnv(transport);
    addTearDown(env.dispose);

    await env.controller.startFresh();
    await _settle();
    expect(limits, [9]);
    expect(cursors, [null]);
    expect(env.session.queue, hasLength(9));
    expect(env.session.activeQueueLength, 9);
    expect(env.session.activeQueue.map((t) => t.remote!.id), [
      for (var i = 1; i <= 9; i += 1) 't$i',
    ]);
    expect(env.session.currentTrack?.remote?.id, 't1');
    expect(env.session.isFeedQueue, isTrue);

    // 向上滑：当前曲从当前播放列表移走；尚未到倒数第三首不补歌。
    for (var i = 0; i < 5; i += 1) {
      await env.session.skipNext();
    }
    await _settle();
    expect(env.session.index, 5);
    expect(env.session.activeQueueLength, 4);
    expect(env.session.activeQueue.first.remote!.id, 't6');
    expect(limits, [9]);

    // 滑到倒数第三首（剩 3 首）时补 6 首，当前播放列表回到 9 首。
    await env.session.skipNext();
    await _settle();
    expect(env.session.index, 6);
    expect(limits, [9, 6]);
    expect(cursors, [null, 'c2']);
    expect(env.session.queue, hasLength(15));
    expect(env.session.activeQueueLength, 9);
    expect(env.session.activeQueue.first.remote!.id, 't7');
    expect(env.session.activeQueue.map((t) => t.remote!.id), [
      't7',
      't8',
      't9',
      't10',
      't11',
      't12',
      't13',
      't14',
      't15',
    ]);

    // 再滑 6 首到倒数第三首，再补 6 首。
    for (var i = 0; i < 6; i += 1) {
      await env.session.skipNext();
    }
    await _settle();
    expect(env.session.index, 12);
    expect(limits, [9, 6, 6]);
    expect(cursors, [null, 'c2', 'c3']);
    expect(env.session.queue, hasLength(21));
    expect(env.session.activeQueueLength, 9);
    expect(env.session.activeQueue.first.remote!.id, 't13');
    expect(env.session.activeQueue.map((t) => t.remote!.id), [
      't13',
      't14',
      't15',
      't16',
      't17',
      't18',
      't19',
      't20',
      't21',
    ]);

    // 向下滑回历史：上一首重新放到当前播放列表第一位，数量没有限制。
    await env.session.jumpTo(env.session.index - 1);
    await _settle();
    expect(env.session.index, 11);
    expect(env.session.activeQueueLength, 10);
    expect(env.session.activeQueue.first.remote!.id, 't12');
    await env.session.jumpTo(0);
    await _settle();
    expect(env.session.index, 0);
    expect(env.session.activeQueueLength, 21);
    expect(env.session.activeQueue.first.remote!.id, 't1');
    // 向下滑再向上滑不会重复补歌，回到历史已有位置。
    await env.session.skipNext();
    await _settle();
    expect(env.session.currentTrack?.remote?.id, 't2');
    expect(env.session.activeQueueLength, 20);
    expect(limits, [9, 6, 6]);
  });

  test('仿汽水推荐流自然播完按向上滑处理，到倒数第三首自动补歌', () async {
    final transport = _ScriptedTransport((request) {
      final body = jsonDecode(request.body!) as Map<String, dynamic>;
      final limit = body['limit'] as int;
      final cursor = body['cursor'] as String?;
      final start = cursor == null ? 1 : 10;
      return _json({
        'items': [
          for (var i = start; i < start + limit; i += 1) _itemJson('t$i'),
        ],
        'nextCursor': cursor == null ? 'c2' : null,
        'hasMore': cursor == null,
      });
    });
    final env = await _createEnv(transport);
    addTearDown(env.dispose);
    await env.controller.startFresh();
    await _settle();
    expect(env.session.queue, hasLength(9));
    // 前进到 t6（下一首 t7 是倒数第三首），自然播完自动切到 t7 并补 6 首。
    for (var i = 0; i < 5; i += 1) {
      await env.session.skipNext();
    }
    await _settle();
    expect(env.session.currentTrack?.remote?.id, 't6');
    expect(env.session.queue, hasLength(9));
    env.engine.remoteOpened['https://cdn.example.com/t6.mp3']!.complete();
    await _settle();
    expect(env.session.currentTrack?.remote?.id, 't7');
    expect(env.session.index, 6);
    expect(env.session.queue, hasLength(15));
    expect(env.session.activeQueueLength, 9);
    expect(transport.requests, hasLength(2));
  });

  test('QQ 音乐登录后推荐流：首批 9 首，滑过第 5 首后继续自动补歌', () async {
    final store = MediaSettingsStore(
      sink: _MemorySettingsSink(),
      vault: _FakeVault(),
    );
    await store.init();
    await store.setMusicFeedSource('qq');
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    var radioCalls = 0;
    final transport = _ScriptedTransport((request) {
      final body = request.body == null
          ? const <String, dynamic>{}
          : jsonDecode(request.body!) as Map<String, dynamic>;
      final block = body['req_0'] as Map<String, dynamic>? ?? const {};
      final module = block['module'] as String? ?? '';
      if (module == 'music.radioProxy.MbTrackRadioSvr') {
        radioCalls += 1;
        final start = (radioCalls - 1) * 5 + 1;
        return _json({
          'code': 0,
          'req_0': {
            'code': 0,
            'data': {
              'tracks': [
                for (var i = start; i < start + 5; i += 1)
                  {
                    'id': 800000 + i,
                    'mid': 'radio${i.toString().padLeft(4, '0')}',
                    'name': '电台歌曲$i',
                    'interval': 180,
                    'singer': [
                      {'name': '歌手$i'},
                    ],
                    'album': {'mid': 'alb$i', 'name': '专辑$i'},
                    'file': {
                      'media_mid': 'radio${i.toString().padLeft(4, '0')}',
                    },
                    'pay': {'pay_play': 0},
                  },
              ],
            },
          },
        });
      }
      if (module == 'music.vkey.GetVkey' || module == 'vkey.GetVkeyServer') {
        final param = block['param'] as Map<String, dynamic>? ?? const {};
        final filenames = (param['filename'] as List?) ?? const [];
        final filename = filenames.isEmpty ? '' : '${filenames.first}';
        return _json({
          'code': 0,
          'req_0': {
            'code': 0,
            'data': {
              'sip': ['https://isure.stream.qqmusic.qq.com/'],
              'midurlinfo': [
                {'purl': '$filename?vkey=test'},
              ],
            },
          },
        });
      }
      return _json({
        'code': 0,
        'req_0': {'code': 0, 'data': <String, dynamic>{}},
      });
    });
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: (descriptor, settings) => QqMusicFeedSource(
        transport: transport,
        identityStore: MemoryQqIdentityStore(),
        qqCredential: const QqCredential(
          uin: '10001',
          musicKey: 'music-key',
        ).toJsonString(),
      ),
    );
    addTearDown(controller.dispose);
    addTearDown(session.dispose);
    addTearDown(store.dispose);

    await controller.startFresh();
    await _settle();
    expect(controller.status, MusicRecommendationStatus.ready);
    expect(session.queue, hasLength(9));
    expect(session.queue.map((track) => track.remote?.id), [
      for (var i = 1; i <= 9; i += 1) 'radio${i.toString().padLeft(4, '0')}',
    ]);

    for (var i = 0; i < 6; i += 1) {
      await session.skipNext();
      await _settle();
    }
    expect(session.currentTrack?.remote?.id, 'radio0007');
    expect(session.queue, hasLength(15));
    expect(session.activeQueueLength, 9);
    expect(radioCalls, 3);
  });

  test('网易云音乐推荐流：首批 9 首，滑到倒数第三首自动补 6 首', () async {
    final store = MediaSettingsStore(
      sink: _MemorySettingsSink(),
      vault: _FakeVault(),
    );
    await store.init();
    await store.setMusicFeedSource('netease');
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    final transport = _ScriptedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/api/v3/discovery/recommend/songs')) {
        return _json({
          'code': 200,
          'data': {
            'dailySongs': [
              for (var i = 1; i <= 10; i += 1)
                {
                  'id': 1000 + i,
                  'name': '每日$i',
                  'ar': [
                    {'name': '歌手$i'},
                  ],
                  'al': {'name': '专辑$i'},
                  'dt': 180000,
                  'fee': 8,
                },
            ],
          },
        });
      }
      if (uri.path.endsWith('/api/personalized/newsong')) {
        return _json({
          'code': 200,
          'result': [
            for (var i = 1; i <= 10; i += 1)
              {
                'song': {
                  'id': 2000 + i,
                  'name': '新歌$i',
                  'artists': [
                    {'name': '新歌手$i'},
                  ],
                  'album': {'name': '新专辑$i'},
                  'duration': 190000,
                  'fee': 8,
                },
              },
          ],
        });
      }
      if (uri.path.endsWith('/api/v6/playlist/detail')) {
        return _json({
          'code': 200,
          'playlist': {
            'tracks': [
              for (var i = 1; i <= 10; i += 1)
                {
                  'id': 3000 + i,
                  'name': '榜单$i',
                  'ar': [
                    {'name': '榜单歌手$i'},
                  ],
                  'al': {'name': '榜单专辑$i'},
                  'dt': 200000,
                  'fee': 8,
                },
            ],
          },
        });
      }
      if (uri.path.endsWith('/api/song/enhance/player/url')) {
        final id = uri.queryParameters['id'] ?? '0';
        return _json({
          'code': 200,
          'data': [
            {
              'id': int.tryParse(id) ?? 0,
              'url': 'https://m701.music.126.net/$id.mp3',
              'br': 128000,
              'size': 3000000,
              'fee': 8,
              'time': 180000,
              'expi': 1200,
              'freeTrialInfo': null,
              'code': 200,
            },
          ],
        });
      }
      if (uri.path.endsWith('/api/song/lyric')) {
        return _json({
          'code': 200,
          'lrc': {'lyric': '[00:01.000]歌词'},
        });
      }
      return _json({'code': 200});
    });
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: (descriptor, settings) => NeteaseMusicFeedSource(
        transport: transport,
        identityStore: MemoryNeteaseIdentityStore(),
      ),
    );
    addTearDown(controller.dispose);
    addTearDown(session.dispose);
    addTearDown(store.dispose);

    await controller.startFresh();
    await _settle();
    expect(controller.status, MusicRecommendationStatus.ready);
    expect(session.queue, hasLength(9));
    expect(session.queue.map((track) => track.remote?.id), [
      '1001',
      '1002',
      '2001',
      '3001',
      '1003',
      '1004',
      '2002',
      '3002',
      '1005',
    ]);
    expect(
      session.queue.first.coverHeaders['User-Agent'],
      contains('Mozilla/5.0'),
    );

    for (var i = 0; i < 6; i += 1) {
      await session.skipNext();
      await _settle();
    }
    expect(session.currentTrack?.remote?.id, '2002');
    expect(session.queue, hasLength(15));
    expect(session.activeQueueLength, 9);
  });
}
