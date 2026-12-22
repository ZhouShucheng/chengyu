import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/qq/qq_credential.dart';
import 'package:chengyu_app/capabilities/platform_login/platform_login_types.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/qq/qq_login_provider.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/features/music/player/music_player_stage.dart';
import 'package:chengyu_app/features/music/session/music_player_mode.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recent_store.dart';
import 'package:chengyu_app/features/music/session/music_recommendation_controller.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/qq_account_library_controller.dart';
import 'package:chengyu_app/features/platform_login/platform_login_controller.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_music_feed.dart';
import '../support/fake_music_playback.dart';

String _fixture(String name) =>
    File('test/fixtures/music_feed/qq/$name').readAsStringSync();

MusicFeedHttpResponse _fixtureResponse(String name) =>
    MusicFeedHttpResponse(status: 200, body: _fixture(name));

FakeMusicFeedTransport _qqTransport({
  List<MusicFeedHttpRequest>? signed,
  bool trialOnly = false,
  bool emptyVkey = false,
}) => FakeMusicFeedTransport((request) {
  final uri = Uri.parse(request.url);
  if (uri.path.endsWith('musics.fcg')) {
    signed?.add(request);
    return const MusicFeedHttpResponse(
      status: 200,
      body: '{"code":0,"req_0":{"code":0,"data":{"retCode":0}}}',
    );
  }
  if (uri.path.contains('fcg_user_created_diss')) {
    return _fixtureResponse('account_created.json');
  }
  if (uri.path.contains('fcg_get_profile_order_asset')) {
    return _fixtureResponse('account_collected.json');
  }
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
    return _fixtureResponse('playlist_1001.json');
  }
  if (module == 'newsong.NewSongServer') {
    return _fixtureResponse('new_songs.json');
  }
  if (module == 'music.vkey.GetVkey' || module == 'vkey.GetVkeyServer') {
    if (emptyVkey) return _fixtureResponse('vkey_empty.json');
    if (trialOnly) {
      final param = block['param'] as Map? ?? const {};
      final filenames = (param['filename'] as List?) ?? const [];
      final trial = filenames.any(
        (name) => name is String && name.startsWith('RS02'),
      );
      return _fixtureResponse(trial ? 'vkey_trial.json' : 'vkey_empty.json');
    }
    return _fixtureResponse('vkey.json');
  }
  if (module == 'music.musichallSong.PlayLyricInfo') {
    return _fixtureResponse('lyric.json');
  }
  if (method == 'CgiGetDiss') return _fixtureResponse('account_liked.json');
  if (method == 'uniform_get_Dissinfo') {
    return _fixtureResponse('account_playlist.json');
  }
  if (method == 'CgiGetTrackInfo') {
    return _fixtureResponse('account_track_info.json');
  }
  if (method == 'IsSongFanByMid') {
    return _fixtureResponse('favorite_status.json');
  }
  if (method == 'AddSonglist' || method == 'DelSonglist') {
    return const MusicFeedHttpResponse(
      status: 200,
      body: '{"code":0,"req_0":{"code":0,"data":{"retCode":0}}}',
    );
  }
  return const MusicFeedHttpResponse(status: 404, body: '{}');
});

Future<
  ({
    MusicPlaybackSession session,
    FakeMusicFeedTransport transport,
    MusicRecommendationController recommendations,
  })
>
_pumpAnonymousQqStage(
  WidgetTester tester, {
  required FakeMusicFeedTransport transport,
  bool failEmptyRemote = false,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = MediaSettingsStore(
    sink: MemoryMediaSettingsSink(),
    vault: MemoryCredentialVault(),
  );
  await store.init();
  await store.setMusicFeedSource('qq');
  addTearDown(store.dispose);
  final login = PlatformLoginController(
    vault: MemoryCredentialVault(),
    providers: [QqLoginProvider(transport: transport)],
  );
  addTearDown(login.dispose);
  await login.init();
  final qqLibrary = QqAccountLibraryController(
    platformLogin: login,
    transport: transport,
  );
  addTearDown(qqLibrary.dispose);
  final engine = FakeMusicPlaybackEngine();
  if (failEmptyRemote) engine.failRemoteUrls.add('');
  final session = MusicPlaybackSession(
    engine: engine,
    progressStore: MemoryMusicProgressStore(),
    sessionStore: MemoryMusicSessionStore(),
    recentStore: MemoryMusicRecentStore(),
    audioFocus: const NoopAudioFocusService(),
    snapshotEnabled: false,
  );
  addTearDown(session.dispose);
  final mode = MusicPlayerModeController(
    store: MemoryMusicPlayerModeStore(MusicPlayerMode.soda),
    initial: MusicPlayerMode.soda,
  );
  addTearDown(mode.dispose);
  final recommendations = MusicRecommendationController(
    session: session,
    settings: store,
    platformLogin: login,
    sourceFactory: (descriptor, settings) => QqMusicFeedSource(
      transport: transport,
      identityStore: MemoryQqIdentityStore(),
      credentialProvider: () => login.credentialFor('qq'),
    ),
    shouldAutoPlay: () => true,
  );
  addTearDown(recommendations.dispose);
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: true,
      child: AppThemeScope(
        theme: defaultTheme,
        child: AppUiScope(
          slots: AppUiSlots.empty,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: QqAccountLibraryScope(
              controller: qqLibrary,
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
  for (var i = 0; i < 12; i += 1) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return (
    session: session,
    transport: transport,
    recommendations: recommendations,
  );
}

void main() {
  testWidgets('QQ 音乐推荐流：匿名加载后登录播放、显示歌词并同步收藏 / 加入歌单', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final signed = <MusicFeedHttpRequest>[];
    final transport = _qqTransport(signed: signed);
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    await store.setMusicFeedSource('qq');
    addTearDown(store.dispose);
    final login = PlatformLoginController(
      vault: MemoryCredentialVault(),
      providers: [QqLoginProvider(transport: transport)],
    );
    addTearDown(login.dispose);
    await login.init();
    await login.completeLogin(
      'qq',
      PlatformLoginResult(
        credential: const QqCredential(
          uin: '10001',
          musicKey: 'music-key',
          nickname: 'QQ 测试用户',
        ).toJsonString(),
        profile: const PlatformAccountProfile(id: '10001', nickname: 'QQ 测试用户'),
      ),
    );
    final qqLibrary = QqAccountLibraryController(
      platformLogin: login,
      transport: transport,
    );
    addTearDown(qqLibrary.dispose);
    await qqLibrary.ensureLoaded();
    await qqLibrary.ensureFavoritesLoaded();

    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
      snapshotEnabled: false,
    );
    addTearDown(session.dispose);
    final mode = MusicPlayerModeController(
      store: MemoryMusicPlayerModeStore(MusicPlayerMode.soda),
      initial: MusicPlayerMode.soda,
    );
    addTearDown(mode.dispose);
    final recommendations = MusicRecommendationController(
      session: session,
      settings: store,
      platformLogin: login,
      sourceFactory: (descriptor, settings) => QqMusicFeedSource(
        transport: transport,
        identityStore: MemoryQqIdentityStore(),
        credentialProvider: () => login.credentialFor('qq'),
      ),
      shouldAutoPlay: () => true,
    );
    addTearDown(recommendations.dispose);

    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: AppUiScope(
            slots: AppUiSlots.empty,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: QqAccountLibraryScope(
                controller: qqLibrary,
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
    for (var i = 0; i < 12; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(recommendations.status, MusicRecommendationStatus.ready);
    expect(session.currentTrack?.remote?.sourceId, 'qq');
    expect(find.text('时间线'), findsWidgets);
    expect(find.textContaining('第一句'), findsOneWidget);
    expect(session.error, isNull);

    final track = session.currentTrack!;
    expect(qqLibrary.isFavorite(track), isTrue);
    await tester.tap(find.byKey(const ValueKey('soda-action-favorite')));
    for (var i = 0; i < 8; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(qqLibrary.isFavorite(track), isFalse);
    expect(signed, isNotEmpty);
    await tester.tap(find.byKey(const ValueKey('soda-action-favorite')));
    for (var i = 0; i < 8; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(qqLibrary.isFavorite(track), isTrue);

    await tester.tap(find.byKey(const ValueKey('soda-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('soda-more-add')));
    await tester.pumpAndSettle();
    expect(find.text('加入歌单'), findsOneWidget);
    expect(find.textContaining('我的歌单'), findsOneWidget);
    await tester.tap(find.textContaining('我的歌单').last);
    for (var i = 0; i < 8; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.textContaining('已加入歌单：我的歌单'), findsOneWidget);
  });

  testWidgets('QQ 音乐未登录点播：免费歌曲直接播放', (tester) async {
    final transport = _qqTransport();
    final result = await _pumpAnonymousQqStage(tester, transport: transport);
    final session = result.session;
    expect(result.recommendations.status, MusicRecommendationStatus.ready);
    expect(session.error, isNull);
    expect(session.currentTrack?.remote?.sourceId, 'qq');
    expect(session.currentTrack?.remote?.preview, isFalse);
    expect(find.text('时间线'), findsWidgets);
    final vkeyRequest = transport.requests.lastWhere(
      (request) =>
          (request.body?.contains('music.vkey.GetVkey') ?? false) ||
          (request.body?.contains('vkey.GetVkeyServer') ?? false),
    );
    final body = jsonDecode(vkeyRequest.body!) as Map<String, dynamic>;
    final param = (body['req_0'] as Map)['param'] as Map;
    expect(param['uin'], '0');
    expect(param['loginflag'], 0);
    expect(vkeyRequest.headers['Cookie'], isNull);
  });

  testWidgets('QQ 音乐未登录点播：会员歌曲播放试听片段并显示「试听」', (tester) async {
    final transport = _qqTransport(trialOnly: true);
    final result = await _pumpAnonymousQqStage(tester, transport: transport);
    final session = result.session;
    expect(result.recommendations.status, MusicRecommendationStatus.ready);
    expect(session.error, isNull);
    expect(session.currentTrack?.remote?.preview, isTrue);
    expect(find.text('试听'), findsWidgets);
  });

  testWidgets('QQ 音乐未登录点播：无可用地址显示错误与重试按钮', (tester) async {
    final transport = _qqTransport(emptyVkey: true);
    final result = await _pumpAnonymousQqStage(
      tester,
      transport: transport,
      failEmptyRemote: true,
    );
    for (var i = 0; i < 40; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final session = result.session;
    expect(session.error, '该歌曲需要会员或暂无版权，暂不支持播放');
    expect(find.text('该歌曲需要会员或暂无版权，暂不支持播放'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(find.text('登录 QQ 音乐'), findsNothing);
  });
}
