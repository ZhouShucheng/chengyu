import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/qq/qq_credential.dart';
import 'package:chengyu_app/capabilities/music_library/music_library.dart';
import 'package:chengyu_app/capabilities/platform_login/platform_login_types.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/qq/qq_login_provider.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/music/pages/music_home_page.dart';
import 'package:chengyu_app/features/music/session/music_library_controller.dart';
import 'package:chengyu_app/features/music/session/music_library_store.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recent_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/features/music/session/qq_account_library_controller.dart';
import 'package:chengyu_app/features/platform_login/platform_login_controller.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_music_feed.dart';
import '../support/fake_music_library.dart';
import '../support/fake_music_playback.dart';

String _fixture(String name) =>
    File('test/fixtures/music_feed/qq/$name').readAsStringSync();

MusicFeedHttpResponse _fixtureResponse(String name) =>
    MusicFeedHttpResponse(status: 200, body: _fixture(name));

FakeMusicFeedTransport _accountTransport() => FakeMusicFeedTransport((request) {
  final uri = Uri.parse(request.url);
  if (uri.path.endsWith('musics.fcg')) {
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
  final method = block['method'] as String? ?? '';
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
  testWidgets('音乐首页新增 QQ 音乐 tab：未登录空态，登录后展示收藏与歌单并打开歌单详情', (tester) async {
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
      providers: [QqLoginProvider(transport: _accountTransport())],
    );
    addTearDown(login.dispose);
    await login.init();
    final qqLibrary = QqAccountLibraryController(
      platformLogin: login,
      transport: _accountTransport(),
    );
    addTearDown(qqLibrary.dispose);

    await _pump(
      tester,
      MusicHomePage(
        tasks: tasks,
        session: session,
        library: musicLibrary,
        qqLibrary: qqLibrary,
      ),
    );
    expect(find.byKey(const ValueKey('music-tab-qq')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('music-tab-qq')));
    for (var i = 0; i < 6; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('music-home-add')), findsNothing);
    expect(find.byKey(const ValueKey('qq-account-login')), findsOneWidget);
    expect(find.text('登录 QQ 音乐后查看收藏和歌单。'), findsOneWidget);

    final credential = const QqCredential(
      uin: '10001',
      musicKey: 'music-key',
      nickname: 'QQ 测试用户',
    );
    await login.completeLogin(
      'qq',
      PlatformLoginResult(
        credential: credential.toJsonString(),
        profile: const PlatformAccountProfile(id: '10001', nickname: 'QQ 测试用户'),
      ),
    );
    for (var i = 0; i < 10; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('qq-account-refresh')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('qq-favorite-001lVP1700Fxgw')),
      findsOneWidget,
    );
    expect(find.text('时间线'), findsOneWidget);

    await tester.tap(find.text('歌单').last);
    for (var i = 0; i < 6; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('qq-liked-playlist')), findsOneWidget);
    expect(find.byKey(const ValueKey('qq-playlist-2002')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('qq-collected-playlist-3001')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('qq-playlist-2002')));
    for (var i = 0; i < 8; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('我的歌单'), findsWidgets);
    expect(
      find.byKey(const ValueKey('qq-playlist-track-remote:qq:001aOKKO2hKwPS')),
      findsOneWidget,
    );
  });

  test('QQ 账号库控制器：收藏 / 取消收藏与加入自建歌单同步账号数据', () async {
    final transport = _accountTransport();
    final login = PlatformLoginController(
      vault: MemoryCredentialVault(),
      providers: [QqLoginProvider(transport: transport)],
    );
    addTearDown(login.dispose);
    await login.init();
    final library = QqAccountLibraryController(
      platformLogin: login,
      transport: transport,
    );
    addTearDown(library.dispose);
    await login.completeLogin(
      'qq',
      PlatformLoginResult(
        credential: const QqCredential(
          uin: '10001',
          musicKey: 'key',
        ).toJsonString(),
        profile: const PlatformAccountProfile(id: '10001', nickname: '测试'),
      ),
    );
    await library.ensureLoaded();
    expect(library.status, QqLibraryStatus.ready);
    expect(library.likedPlaylist?.id, 'liked');
    expect(library.editablePlaylists.single.id, '2002');

    final track = MusicTrack(
      title: '时间线',
      artist: '于冬然',
      source: 'QQ 音乐',
      remote: const RemoteMusicInfo(
        id: '001lVP1700Fxgw',
        sourceId: 'qq',
        streamUrl: '',
      ),
    );
    final liked = await library.toggleFavorite(track);
    expect(liked, isTrue);
    expect(library.isFavorite(track), isTrue);
    await library.ensureFavoritesLoaded();
    expect(
      library.favorites.any((item) => item.remote?.id == '001lVP1700Fxgw'),
      isTrue,
    );
    final unliked = await library.toggleFavorite(track);
    expect(unliked, isFalse);
    expect(library.isFavorite(track), isFalse);

    final playlist = library.editablePlaylists.single;
    final added = await library.addToPlaylist(playlist, track);
    expect(added, isTrue);
    expect(library.isPlaylistPending(playlist.id), isFalse);
  });
}
