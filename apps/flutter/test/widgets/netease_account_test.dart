import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/netease/netease_credential.dart';
import 'package:chengyu_app/capabilities/music_library/music_library.dart';
import 'package:chengyu_app/capabilities/platform_login/platform_login_types.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/netease/netease_login_provider.dart';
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
import 'package:chengyu_app/features/music/session/music_recommendation_controller.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/netease_account_library_controller.dart';
import 'package:chengyu_app/features/platform_login/platform_login_controller.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_music_feed.dart';
import '../support/fake_music_library.dart';
import '../support/fake_music_playback.dart';

String _fixture(String name) =>
    File('test/fixtures/music_feed/netease/$name').readAsStringSync();

MusicFeedHttpResponse _fixtureResponse(String name) =>
    MusicFeedHttpResponse(status: 200, body: _fixture(name));

MusicFeedHttpResponse _profileResponse() => MusicFeedHttpResponse(
  status: 200,
  body: jsonEncode({
    'code': 200,
    'account': {'id': 42, 'userName': 'user'},
    'profile': {
      'userId': 42,
      'nickname': '网易云测试用户',
      'avatarUrl': 'http://p1.music.126.net/avatar.jpg',
      'vipType': 11,
    },
  }),
);

FakeMusicFeedTransport _neteaseTransport({
  List<MusicFeedHttpRequest>? writes,
}) => FakeMusicFeedTransport((request) {
  final uri = Uri.parse(request.url);
  if (uri.path == '/api/v3/discovery/recommend/songs') {
    return _fixtureResponse('daily_songs.json');
  }
  if (uri.path == '/api/personalized/newsong') {
    return _fixtureResponse('new_songs.json');
  }
  if (uri.path == '/api/v6/playlist/detail') {
    final id = uri.queryParameters['id'];
    if (id == '9001') return _fixtureResponse('account_liked_detail.json');
    if (id == '9002') return _fixtureResponse('account_playlist_detail.json');
    return _fixtureResponse('chart.json');
  }
  if (uri.path == '/api/v3/song/detail') {
    return _fixtureResponse('account_songs.json');
  }
  if (uri.path == '/api/user/playlist') {
    return _fixtureResponse('account_playlists.json');
  }
  if (uri.path == '/api/song/like/get') {
    return _fixtureResponse('account_liked_ids.json');
  }
  if (uri.path == '/api/song/enhance/player/url') {
    return _fixtureResponse('play_url.json');
  }
  if (uri.path == '/api/song/lyric') {
    return _fixtureResponse('lyric.json');
  }
  if (uri.path == '/api/nuser/account/get') {
    return _profileResponse();
  }
  if (uri.path == '/weapi/song/like' ||
      uri.path == '/weapi/v1/playlist/manipulate/tracks' ||
      uri.path == '/weapi/playlist/create') {
    writes?.add(request);
    if (uri.path == '/weapi/playlist/create') {
      return _fixtureResponse('account_playlist_create.json');
    }
    return const MusicFeedHttpResponse(status: 200, body: '{"code":200}');
  }
  return const MusicFeedHttpResponse(status: 404, body: '{}');
});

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
  for (var i = 0; i < 8; i += 1) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('音乐首页新增网易云音乐 tab：未登录空态，登录后展示收藏与歌单并打开歌单详情', (tester) async {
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
    final transport = _neteaseTransport();
    final login = PlatformLoginController(
      vault: MemoryCredentialVault(),
      providers: [NeteaseLoginProvider(transport: transport)],
    );
    addTearDown(login.dispose);
    await login.init();
    final library = NeteaseAccountLibraryController(
      platformLogin: login,
      transport: transport,
    );
    addTearDown(library.dispose);

    await _pump(
      tester,
      MusicHomePage(
        tasks: tasks,
        session: session,
        library: musicLibrary,
        neteaseLibrary: library,
      ),
    );
    expect(find.byKey(const ValueKey('music-tab-netease')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('music-tab-netease')));
    for (var i = 0; i < 6; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('netease-account-login')), findsOneWidget);
    expect(find.text('登录网易云音乐后查看收藏和歌单。'), findsOneWidget);

    await login.completeLogin(
      'netease',
      PlatformLoginResult(
        credential: const NeteaseCredential(
          musicU: 'music-u',
          csrf: 'csrf-token',
          uid: '42',
          nickname: '网易云测试用户',
        ).toJsonString(),
        profile: const PlatformAccountProfile(id: '42', nickname: '网易云测试用户'),
      ),
    );
    for (var i = 0; i < 12; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(
      find.byKey(const ValueKey('netease-account-refresh')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('netease-favorite-1001')), findsOneWidget);
    expect(find.text('收藏歌曲一'), findsOneWidget);

    await tester.tap(find.text('歌单').last);
    for (var i = 0; i < 6; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(
      find.byKey(const ValueKey('netease-liked-playlist')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('netease-playlist-9002')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('netease-collected-playlist-9003')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('netease-playlist-9002')));
    for (var i = 0; i < 10; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('我的歌单'), findsWidgets);
    expect(
      find.byKey(const ValueKey('netease-playlist-track-remote:netease:1001')),
      findsOneWidget,
    );
  });

  testWidgets('网易云音乐推荐流：登录后播放、显示歌词并同步收藏 / 加入歌单', (tester) async {
    final writes = <MusicFeedHttpRequest>[];
    final transport = _neteaseTransport(writes: writes);
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    await store.setMusicFeedSource('netease');
    addTearDown(store.dispose);
    final login = PlatformLoginController(
      vault: MemoryCredentialVault(),
      providers: [NeteaseLoginProvider(transport: transport)],
    );
    addTearDown(login.dispose);
    await login.init();
    await login.completeLogin(
      'netease',
      PlatformLoginResult(
        credential: const NeteaseCredential(
          musicU: 'music-u',
          csrf: 'csrf-token',
          uid: '42',
          nickname: '网易云测试用户',
        ).toJsonString(),
        profile: const PlatformAccountProfile(id: '42', nickname: '网易云测试用户'),
      ),
    );
    final library = NeteaseAccountLibraryController(
      platformLogin: login,
      transport: transport,
    );
    addTearDown(library.dispose);
    await library.ensureLoaded();
    await library.ensureFavoritesLoaded();

    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final mode = MusicPlayerModeController(
      store: MemoryMusicPlayerModeStore(MusicPlayerMode.soda),
      initial: MusicPlayerMode.soda,
    );
    addTearDown(mode.dispose);
    final recommendations = MusicRecommendationController(
      session: session,
      settings: store,
      platformLogin: login,
      sourceFactory: (descriptor, settings) => NeteaseMusicFeedSource(
        transport: transport,
        identityStore: MemoryNeteaseIdentityStore(),
        credentialProvider: () => login.credentialFor('netease'),
      ),
      shouldAutoPlay: () => true,
    );
    addTearDown(recommendations.dispose);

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
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: NeteaseAccountLibraryScope(
                controller: library,
                child: Scaffold(
                  body: MusicPlayerStage(
                    session: session,
                    modeController: mode,
                    embedded: true,
                    active: true,
                    onCollapse: () {},
                    onOpenLibrary: () {},
                    onOpenLocal: () {},
                    onOpenDownloaded: () {},
                    recommendations: recommendations,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 20; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(recommendations.status, MusicRecommendationStatus.ready);
    expect(session.currentTrack?.remote?.sourceId, 'netease');
    expect(find.text('每日歌曲一'), findsWidgets);
    expect(find.textContaining('第一句'), findsOneWidget);
    expect(session.error, isNull);

    final track = session.currentTrack!;
    expect(library.isFavorite(track), isTrue);
    await tester.tap(find.byKey(const ValueKey('soda-action-favorite')));
    for (var i = 0; i < 8; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(library.isFavorite(track), isFalse);
    expect(writes, isNotEmpty);
    await tester.tap(find.byKey(const ValueKey('soda-action-favorite')));
    for (var i = 0; i < 8; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(library.isFavorite(track), isTrue);

    await tester.tap(find.byKey(const ValueKey('soda-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('soda-more-add')));
    await tester.pumpAndSettle();
    expect(find.text('加入歌单'), findsOneWidget);
    expect(find.textContaining('我的歌单'), findsOneWidget);
    expect(find.text('新建歌单'), findsOneWidget);
    await tester.tap(find.textContaining('我的歌单').last);
    for (var i = 0; i < 8; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.textContaining('已加入歌单：我的歌单'), findsOneWidget);
  });
}
