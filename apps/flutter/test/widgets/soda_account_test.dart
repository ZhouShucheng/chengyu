import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/soda/soda_identity.dart';
import 'package:chengyu_app/capabilities/music_library/music_library.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/soda/soda_login_provider.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/music/pages/music_home_page.dart';
import 'package:chengyu_app/features/music/player/music_player_stage.dart';
import 'package:chengyu_app/features/music/session/music_library_controller.dart';
import 'package:chengyu_app/features/music/session/music_library_store.dart';
import 'package:chengyu_app/features/music/session/music_player_mode.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recent_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/features/music/session/soda_account_library_controller.dart';
import 'package:chengyu_app/features/platform_login/platform_login_controller.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_music_feed.dart';
import '../support/fake_music_library.dart';
import '../support/fake_music_playback.dart';
import '../support/soda_account_support.dart';
import '../support/soda_fixtures.dart';

PixelIcon _favoriteIcon(WidgetTester tester) => tester.widget<PixelIcon>(
  find.descendant(
    of: find.byKey(const ValueKey('soda-action-favorite')),
    matching: find.byType(PixelIcon),
  ),
);

MusicFeedHttpResponse _json(Object body) =>
    MusicFeedHttpResponse(status: 200, body: jsonEncode(body));

FakeMusicFeedTransport _accountTransport({
  void Function(String path, Map<String, dynamic> body)? onRequest,
  MusicFeedHttpResponse? Function(String path, Map<String, dynamic> body)?
  respond,
}) => FakeMusicFeedTransport((request) {
  final uri = Uri.parse(request.url);
  final path = uri.path;
  if (uri.host == 'open.qishui.com' &&
      path == '/api/luna/v1/platform/client/token/get/') {
    return _json({'client_token': 'client-token'});
  }
  final body = (jsonDecode(request.body!) as Map<String, dynamic>)
    ..remove('common_params');
  onRequest?.call(path, body);
  final custom = respond?.call(path, body);
  if (custom != null) return custom;
  if (path.endsWith('/me/playlist/')) {
    return _json(
      jsonDecode(
        loadSodaFixture(
          body['cursor'] == ''
              ? 'car_account_playlists.json'
              : 'car_account_playlists_2.json',
        ),
      ),
    );
  }
  if (path.endsWith('/me/collection/mixed/')) {
    return _json(jsonDecode(loadSodaFixture('car_account_collected.json')));
  }
  if (path.endsWith('/playlist/detail/')) {
    if (body['type'] == 1) {
      return _json(jsonDecode(loadSodaFixture('car_account_liked.json')));
    }
    return _json(
      jsonDecode(loadSodaFixture('car_account_playlist_detail.json')),
    );
  }
  return _json({'err_no': 0});
});

Map<String, dynamic> _playlistRow(
  String id,
  String title, {
  int? count,
  int type = 2,
}) => {
  'playlist': {
    'base_info': {
      'id': id,
      'title': title,
      'type': type,
      'owner_id': 'u1',
      'track_count': ?count,
    },
    'owner_info': {'id': 'u1', 'nickname': '测试用户'},
  },
};

Map<String, dynamic> _detailPage(
  String id,
  String title,
  List<String> trackIds, {
  int? count,
}) => {
  'err_no': 0,
  'data': {
    'has_more': false,
    'next_cursor': '',
    'playlist': {
      'base_info': {
        'id': id,
        'title': title,
        'type': 2,
        'owner_id': 'u1',
        'track_count': ?count,
      },
      'owner_info': {'id': 'u1', 'nickname': '测试用户'},
    },
    'media_entities': [
      for (final trackId in trackIds)
        {
          'track_entity': {
            'base_info': {
              'id': trackId,
              'name': '曲目$trackId',
              'duration_ms': 180000,
            },
            'related_info': {
              'artist_links': [
                {'id': 'ar-$trackId', 'name': '歌手'},
              ],
            },
          },
        },
    ],
  },
};

class _NoopRunner implements MediaTaskRunner {
  @override
  bool get supportsAudioExtraction => true;

  @override
  bool get supportsClip => true;

  @override
  Future<void> run(
    MediaTask task, {
    required CancelToken cancel,
    required void Function() onUpdate,
  }) async {}
}

class _NullHistory implements MediaHistorySink {
  @override
  Future<List<MediaHistoryEntry>> load({
    int offset = 0,
    int limit = MediaTaskStore.pageSize,
  }) async => const [];

  @override
  Future<void> add(MediaHistoryEntry entry) async {}

  @override
  Future<void> clear() async {}
}

MusicPlaybackSession _session(FakeMusicPlaybackEngine engine) {
  final session = MusicPlaybackSession(
    engine: engine,
    progressStore: MemoryMusicProgressStore(),
    sessionStore: MemoryMusicSessionStore(),
    recentStore: MemoryMusicRecentStore(),
    audioFocus: const NoopAudioFocusService(),
    snapshotEnabled: false,
  );
  addTearDown(session.dispose);
  return session;
}

MusicPlayerModeController _sodaMode() {
  final mode = MusicPlayerModeController(
    store: MemoryMusicPlayerModeStore(MusicPlayerMode.soda),
    initial: MusicPlayerMode.soda,
  );
  addTearDown(mode.dispose);
  return mode;
}

Future<void> _pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: true,
      child: AppThemeScope(
        theme: defaultTheme,
        child: AppUiScope(
          slots: AppUiSlots.empty,
          child: MaterialApp(debugShowCheckedModeBanner: false, home: home),
        ),
      ),
    ),
  );
  for (var i = 0; i < 6; i += 1) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i += 1) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('音乐首页在收藏右侧新增汽水音乐 tab，未登录显示登录空态', (tester) async {
    final session = _session(FakeMusicPlaybackEngine());
    final tasks = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(tasks.dispose);
    final musicLibrary = MusicLibraryController(
      library: FakeMusicLibrary(permission: MusicLibraryPermission.granted),
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(musicLibrary.dispose);
    final login = PlatformLoginController(
      vault: MemoryCredentialVault(),
      providers: const [],
    );
    addTearDown(login.dispose);
    await login.init();
    final sodaLibrary = SodaAccountLibraryController(
      platformLogin: login,
      transport: _accountTransport(),
      now: () => testSodaAccountNow,
    );
    addTearDown(sodaLibrary.dispose);

    await _pump(
      tester,
      MusicHomePage(
        tasks: tasks,
        session: session,
        library: musicLibrary,
        sodaLibrary: sodaLibrary,
      ),
    );
    expect(find.byKey(const ValueKey('music-tab-mine')), findsOneWidget);
    expect(find.byKey(const ValueKey('music-tab-favorites')), findsOneWidget);
    expect(find.byKey(const ValueKey('music-tab-soda')), findsOneWidget);
    expect(find.text('汽水音乐'), findsOneWidget);
    // 本地「我的」与「收藏」内容保持不变。
    expect(find.text('已下载音乐'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('music-tab-soda')));
    await _frames(tester);
    expect(find.byKey(const ValueKey('music-home-add')), findsNothing);
    expect(find.byKey(const ValueKey('soda-account-login')), findsOneWidget);
    expect(find.text('登录汽水音乐后查看收藏和歌单。'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('soda-account-login-button')),
      findsOneWidget,
    );
    expect(find.text('已下载音乐'), findsNothing);
  });

  testWidgets('汽水 tab 未登录点按登录按钮打开车机扫码弹窗', (tester) async {
    const pngBase64 =
        'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEUlEQVR4nGNwWZWGFTEMLQkALjdVAUX2xHMAAAAASUVORK5CYII=';
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/oauth/get_qrcode/') {
        return _json({
          'message': 'success',
          'data': {'error_code': 0, 'token': 'qr-token', 'qrcode': pngBase64},
        });
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final login = PlatformLoginController(
      vault: MemoryCredentialVault(),
      providers: [
        SodaLoginProvider(
          transport: transport,
          identityStore: MemorySodaIdentityStore(
            const SodaAnonymousIdentity(
              deviceId: '1000000000000001',
              installId: '1000000000000002',
              fp: '1000000000000001',
              carDeviceId: testSodaCarDeviceId,
            ),
          ),
        ),
      ],
    );
    addTearDown(login.dispose);
    await login.init();
    final sodaLibrary = SodaAccountLibraryController(
      platformLogin: login,
      transport: _accountTransport(),
      now: () => testSodaAccountNow,
    );
    addTearDown(sodaLibrary.dispose);
    final session = _session(FakeMusicPlaybackEngine());
    final tasks = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(tasks.dispose);
    final musicLibrary = MusicLibraryController(
      library: FakeMusicLibrary(permission: MusicLibraryPermission.granted),
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(musicLibrary.dispose);

    await _pump(
      tester,
      MusicHomePage(
        tasks: tasks,
        session: session,
        library: musicLibrary,
        sodaLibrary: sodaLibrary,
      ),
    );
    await tester.tap(find.byKey(const ValueKey('music-tab-soda')));
    await _frames(tester);
    await tester.tap(find.byKey(const ValueKey('soda-account-login-button')));
    await tester.pumpAndSettle();
    await _frames(tester);
    expect(find.text('汽水音乐扫码登录'), findsOneWidget);
    expect(
      transport.requests.where(
        (request) => request.url.contains('/oauth/get_qrcode/'),
      ),
      hasLength(1),
    );
    expect(find.byKey(const ValueKey('platform-qr-image')), findsOneWidget);
    expect(find.text('等待扫码'), findsOneWidget);
  });

  testWidgets('登录后汽水 tab 展示官方收藏与歌单，可打开歌单详情并播放', (tester) async {
    final login = await loggedInSodaLoginController();
    addTearDown(login.dispose);
    final transport = _accountTransport();
    final sodaLibrary = SodaAccountLibraryController(
      platformLogin: login,
      transport: transport,
      now: () => testSodaAccountNow,
    );
    addTearDown(sodaLibrary.dispose);
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    session.refreshRemoteTrack = (track) async => track.copyWith(
      remote: track.remote!.copyWith(
        streamUrl: 'https://cdn.example.com/${track.remote!.id}.m4a',
      ),
    );
    final tasks = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(tasks.dispose);
    final musicLibrary = MusicLibraryController(
      library: FakeMusicLibrary(permission: MusicLibraryPermission.granted),
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(musicLibrary.dispose);

    await _pump(
      tester,
      MusicHomePage(
        tasks: tasks,
        session: session,
        library: musicLibrary,
        sodaLibrary: sodaLibrary,
      ),
    );
    await tester.tap(find.byKey(const ValueKey('music-tab-soda')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('music-home-add')), findsNothing);
    expect(find.byKey(const ValueKey('soda-favorite-2001')), findsOneWidget);
    expect(find.text('喜欢一'), findsOneWidget);
    expect(find.text('喜欢二'), findsOneWidget);

    // 切到歌单：展示我喜欢的音乐、自建歌单与收藏歌单。
    await tester.tap(find.text('歌单').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-liked-playlist')), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-playlist-pl-1')), findsOneWidget);
    expect(find.text('通勤歌单'), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-playlist-pl-2')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('soda-system-playlist-pl-system')),
      findsOneWidget,
    );
    expect(find.text('系统歌单'), findsOneWidget);
    expect(find.text('抖音收藏的音乐'), findsOneWidget);
    expect(find.text('1 首 · 只读'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('soda-collected-playlist-pl-col')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('soda-playlist-pl-1')));
    await tester.pumpAndSettle();
    expect(find.text('歌单一'), findsOneWidget);
    expect(find.text('歌单二'), findsOneWidget);

    await tester.tap(find.text('歌单一'));
    await tester.pumpAndSettle();
    expect(session.currentTrack?.remote?.id, '1001');
    expect(
      engine.remoteOpened.containsKey('https://cdn.example.com/1001.m4a'),
      isTrue,
    );
  });

  testWidgets('收藏加载失败时停留错误态不自动重试，点重试后恢复', (tester) async {
    final login = await loggedInSodaLoginController();
    addTearDown(login.dispose);
    var failDetail = true;
    var detailCalls = 0;
    final transport = _accountTransport(
      respond: (path, body) {
        if (path.endsWith('/playlist/detail/') && body['type'] == 1) {
          detailCalls += 1;
          if (failDetail) {
            return _json({'err_no': 28035006, 'err_msg': 'busy'});
          }
        }
        return null;
      },
    );
    final sodaLibrary = SodaAccountLibraryController(
      platformLogin: login,
      transport: transport,
      now: () => testSodaAccountNow,
    );
    addTearDown(sodaLibrary.dispose);
    final session = _session(FakeMusicPlaybackEngine());
    final tasks = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(tasks.dispose);
    final musicLibrary = MusicLibraryController(
      library: FakeMusicLibrary(permission: MusicLibraryPermission.granted),
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(musicLibrary.dispose);

    await _pump(
      tester,
      MusicHomePage(
        tasks: tasks,
        session: session,
        library: musicLibrary,
        sodaLibrary: sodaLibrary,
      ),
    );
    await tester.tap(find.byKey(const ValueKey('music-tab-soda')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-favorites-error')), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-favorites-retry')), findsOneWidget);
    expect(detailCalls, 1);

    await _frames(tester);
    await _frames(tester);
    expect(detailCalls, 1);
    expect(find.byKey(const ValueKey('soda-favorites-loading')), findsNothing);

    failDetail = false;
    await tester.tap(find.byKey(const ValueKey('soda-favorites-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-favorite-2001')), findsOneWidget);
    expect(detailCalls, 2);
  });

  testWidgets('仿汽水播放页收藏后进入汽水 tab 收藏可见', (tester) async {
    final login = await loggedInSodaLoginController();
    addTearDown(login.dispose);
    final sodaLibrary = SodaAccountLibraryController(
      platformLogin: login,
      transport: _accountTransport(),
      now: () => testSodaAccountNow,
    );
    addTearDown(sodaLibrary.dispose);
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playFeedQueue([
      const MusicTrack(
        title: '推荐曲目',
        artist: '推荐歌手',
        source: '汽水音乐',
        remote: RemoteMusicInfo(
          id: '9999',
          sourceId: 'soda',
          streamUrl: 'https://cdn.example.com/9999.m4a',
          collected: false,
        ),
      ),
    ], autoPlay: false);
    final mode = _sodaMode();
    await _pump(
      tester,
      Scaffold(
        body: MusicPlayerStage(
          session: session,
          modeController: mode,
          sodaLibrary: sodaLibrary,
          embedded: true,
          active: true,
          onCollapse: () {},
          onOpenLibrary: () {},
          onOpenLocal: () {},
          onOpenDownloaded: () {},
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('soda-action-favorite')));
    await tester.pumpAndSettle();
    expect(
      _favoriteIcon(tester).icon.data,
      tester
          .element(find.byKey(const ValueKey('soda-action-favorite')))
          .tokens
          .icons
          .sodaFavorite
          .data,
    );

    final tasks = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(tasks.dispose);
    final musicLibrary = MusicLibraryController(
      library: FakeMusicLibrary(permission: MusicLibraryPermission.granted),
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(musicLibrary.dispose);
    await _pump(
      tester,
      MusicHomePage(
        tasks: tasks,
        session: session,
        library: musicLibrary,
        sodaLibrary: sodaLibrary,
      ),
    );
    await tester.tap(find.byKey(const ValueKey('music-tab-soda')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-favorite-9999')), findsOneWidget);
    expect(find.text('推荐曲目'), findsOneWidget);
  });

  testWidgets('仿汽水播放页收藏按钮同步官方账号并更新状态', (tester) async {
    final login = await loggedInSodaLoginController();
    addTearDown(login.dispose);
    final requests = <String>[];
    final transport = _accountTransport(
      onRequest: (path, body) => requests.add('$path:${jsonEncode(body)}'),
    );
    final sodaLibrary = SodaAccountLibraryController(
      platformLogin: login,
      transport: transport,
      now: () => testSodaAccountNow,
    );
    addTearDown(sodaLibrary.dispose);
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playFeedQueue([
      const MusicTrack(
        title: '推荐曲目',
        artist: '推荐歌手',
        source: '汽水音乐',
        remote: RemoteMusicInfo(
          id: '1001',
          sourceId: 'soda',
          streamUrl: 'https://cdn.example.com/1001.m4a',
          collected: false,
        ),
      ),
    ], autoPlay: false);
    final mode = _sodaMode();
    await _pump(
      tester,
      Scaffold(
        body: MusicPlayerStage(
          session: session,
          modeController: mode,
          sodaLibrary: sodaLibrary,
          embedded: true,
          active: true,
          onCollapse: () {},
          onOpenLibrary: () {},
          onOpenLocal: () {},
          onOpenDownloaded: () {},
        ),
      ),
    );
    expect(
      _favoriteIcon(tester).icon.data,
      tester
          .element(find.byKey(const ValueKey('soda-action-favorite')))
          .tokens
          .icons
          .sodaFavorite
          .data,
    );
    await tester.tap(find.byKey(const ValueKey('soda-action-favorite')));
    await tester.pumpAndSettle();
    expect(
      _favoriteIcon(tester).icon.data,
      tester
          .element(find.byKey(const ValueKey('soda-action-favorite')))
          .tokens
          .icons
          .sodaFavorite
          .data,
    );
    expect(
      requests.any(
        (request) =>
            request.contains('/media/collect/') &&
            request.contains('"id":"1001"'),
      ),
      isTrue,
    );

    await tester.tap(find.byKey(const ValueKey('soda-action-favorite')));
    await tester.pumpAndSettle();
    expect(
      _favoriteIcon(tester).icon.data,
      tester
          .element(find.byKey(const ValueKey('soda-action-favorite')))
          .tokens
          .icons
          .sodaFavorite
          .data,
    );
    expect(
      requests.any((request) => request.contains('/media/cancel/collect/')),
      isTrue,
    );
  });

  testWidgets('仿汽水更多面板加歌单只列出可写目标，不提供新建歌单', (tester) async {
    final login = await loggedInSodaLoginController();
    addTearDown(login.dispose);
    final requests = <String>[];
    final transport = _accountTransport(
      onRequest: (path, body) => requests.add('$path:${jsonEncode(body)}'),
    );
    final sodaLibrary = SodaAccountLibraryController(
      platformLogin: login,
      transport: transport,
      now: () => testSodaAccountNow,
    );
    addTearDown(sodaLibrary.dispose);
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    await session.playFeedQueue([
      const MusicTrack(
        title: '推荐曲目',
        artist: '推荐歌手',
        source: '汽水音乐',
        remote: RemoteMusicInfo(
          id: '1001',
          sourceId: 'soda',
          streamUrl: 'https://cdn.example.com/1001.m4a',
        ),
      ),
    ], autoPlay: false);
    final mode = _sodaMode();
    await _pump(
      tester,
      Scaffold(
        body: MusicPlayerStage(
          session: session,
          modeController: mode,
          sodaLibrary: sodaLibrary,
          embedded: true,
          active: true,
          onCollapse: () {},
          onOpenLibrary: () {},
          onOpenLocal: () {},
          onOpenDownloaded: () {},
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('soda-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('soda-more-add')));
    await tester.pumpAndSettle();
    expect(find.text('我喜欢的音乐（2）'), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-more-sheet')), findsNothing);
    expect(find.text('通勤歌单（2）'), findsOneWidget);
    expect(find.text('新建歌单'), findsNothing);
    expect(find.textContaining('抖音收藏的音乐'), findsNothing);
    await tester.tap(find.text('通勤歌单（2）'));
    await tester.pumpAndSettle();
    expect(
      requests.any(
        (request) =>
            request.contains('/playlist/append/') &&
            request.contains('"playlist_id":"pl-1"'),
      ),
      isTrue,
    );
    expect(find.text('已加入歌单：通勤歌单'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();

    // 可加入「我喜欢的音乐」，走官方收藏接口。
    await tester.tap(find.byKey(const ValueKey('soda-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('soda-more-add')));
    await tester.pumpAndSettle();
    expect(find.text('通勤歌单（3）'), findsOneWidget);
    await tester.tap(find.text('我喜欢的音乐（2）'));
    await tester.pumpAndSettle();
    expect(
      requests.any(
        (request) =>
            request.contains('/media/collect/') &&
            request.contains('"id":"1001"'),
      ),
      isTrue,
    );
    expect(find.text('已加入歌单：我喜欢的音乐'), findsOneWidget);
  });

  testWidgets('列表缺少歌曲数时显示详情补齐后的数量，刷新后不归零', (tester) async {
    final login = await loggedInSodaLoginController();
    addTearDown(login.dispose);
    final transport = _accountTransport(
      respond: (path, body) {
        if (path.endsWith('/me/playlist/')) {
          return _json({
            'err_no': 0,
            'data': {
              'has_more': false,
              'playlists': [_playlistRow('pl-1', '通勤歌单')],
            },
          });
        }
        if (path.endsWith('/me/collection/mixed/')) {
          return _json({
            'err_no': 0,
            'data': {'has_more': false, 'mixed_collections': []},
          });
        }
        if (path.endsWith('/playlist/detail/')) {
          return _json(_detailPage('pl-1', '通勤歌单', ['1001', '1002'], count: 2));
        }
        return null;
      },
    );
    final sodaLibrary = SodaAccountLibraryController(
      platformLogin: login,
      transport: transport,
      now: () => testSodaAccountNow,
    );
    addTearDown(sodaLibrary.dispose);
    final session = _session(FakeMusicPlaybackEngine());
    final tasks = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(tasks.dispose);
    final musicLibrary = MusicLibraryController(
      library: FakeMusicLibrary(permission: MusicLibraryPermission.granted),
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(musicLibrary.dispose);

    await _pump(
      tester,
      MusicHomePage(
        tasks: tasks,
        session: session,
        library: musicLibrary,
        sodaLibrary: sodaLibrary,
      ),
    );
    await tester.tap(find.byKey(const ValueKey('music-tab-soda')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('歌单').last);
    await tester.pumpAndSettle();
    expect(find.text('2 首'), findsOneWidget);
    expect(find.text('0 首'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('soda-playlist-pl-1')));
    await tester.pumpAndSettle();
    expect(find.text('共 2 首歌曲'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('soda-playlist-refresh')));
    await tester.pumpAndSettle();
    expect(find.text('共 2 首歌曲'), findsOneWidget);
  });
}
