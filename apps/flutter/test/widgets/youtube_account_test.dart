import 'dart:convert';
import 'dart:io';

import 'package:chengyu_app/capabilities/music_feed/music_feed_charts.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_playlists.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/youtube/youtube_credential.dart';
import 'package:chengyu_app/capabilities/music_library/music_library.dart';
import 'package:chengyu_app/capabilities/platform_login/platform_login_types.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/youtube/youtube_login_provider.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/music/pages/charts_page.dart';
import 'package:chengyu_app/features/music/pages/music_home_page.dart';
import 'package:chengyu_app/features/music/pages/music_recommendation_settings_page.dart';
import 'package:chengyu_app/features/music/pages/recommended_playlists_page.dart';
import 'package:chengyu_app/features/music/player/shared/music_player_source_picker.dart';
import 'package:chengyu_app/features/music/session/music_charts_controller.dart';
import 'package:chengyu_app/features/music/session/music_library_controller.dart';
import 'package:chengyu_app/features/music/session/music_library_store.dart';
import 'package:chengyu_app/features/music/session/music_playlists_controller.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recommendation_controller.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/youtube_account_library_controller.dart';
import 'package:chengyu_app/features/platform_login/platform_login_controller.dart';
import 'package:chengyu_app/features/platform_login/platform_login_page.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';
import 'package:chengyu_app/ui/ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_music_feed.dart';
import '../support/fake_music_library.dart';
import '../support/fake_music_playback.dart';

String _fixture(String name) =>
    File('test/fixtures/music_feed/youtube/$name').readAsStringSync();

MusicFeedHttpResponse _fixtureResponse(String name) =>
    MusicFeedHttpResponse(status: 200, body: _fixture(name));

Map<String, dynamic> _body(MusicFeedHttpRequest request) =>
    (jsonDecode(request.body ?? '{}') as Map).cast<String, dynamic>();

FakeMusicFeedTransport _accountTransport() => FakeMusicFeedTransport((request) {
  final path = Uri.parse(request.url).path;
  if (path == '/youtubei/v1/browse') {
    final body = _body(request);
    if (body['browseId'] == 'FEplaylist_aggregation') {
      return _fixtureResponse('account_playlists.json');
    }
    if (body['browseId'] == 'VLLL') {
      return _fixtureResponse('liked_tracks.json');
    }
    if (body['browseId'] == 'VLPL_A') {
      return _fixtureResponse('playlist_tracks.json');
    }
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

MusicPlaybackSession _session() {
  final session = MusicPlaybackSession(
    engine: FakeMusicPlaybackEngine(),
    progressStore: MemoryMusicProgressStore(),
    sessionStore: MemoryMusicSessionStore(),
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
  testWidgets('音乐首页新增 YouTube tab：未登录空态，登录后展示喜欢视频与歌单并打开歌单详情', (tester) async {
    final session = _session();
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
      providers: [YoutubeLoginProvider(transport: _accountTransport())],
    );
    addTearDown(login.dispose);
    await login.init();
    final library = YoutubeAccountLibraryController(
      platformLogin: login,
      transport: _accountTransport(),
    );
    addTearDown(library.dispose);

    await _pump(
      tester,
      MusicHomePage(
        tasks: tasks,
        session: session,
        library: musicLibrary,
        youtubeLibrary: library,
      ),
    );
    expect(find.byKey(const ValueKey('music-tab-youtube')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('music-tab-youtube')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('music-tab-youtube')));
    for (var i = 0; i < 6; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('youtube-account-login')), findsOneWidget);
    expect(find.text('登录 YouTube 后查看喜欢视频和歌单。'), findsOneWidget);

    await login.completeLogin(
      'youtube',
      PlatformLoginResult(
        credential: const YoutubeCredential(
          cookies: {'SAPISID': 'sapi', 'SID': 'sid'},
          channelId: 'UC123',
          nickname: 'YouTube 测试用户',
        ).toJsonString(),
        profile: const PlatformAccountProfile(
          id: 'UC123',
          nickname: 'YouTube 测试用户',
        ),
      ),
    );
    for (var i = 0; i < 10; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(
      find.byKey(const ValueKey('youtube-account-refresh')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('youtube-favorite-L1')), findsOneWidget);
    expect(find.text('喜欢视频一'), findsOneWidget);

    await tester.tap(find.text('歌单').last);
    for (var i = 0; i < 6; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('youtube-playlist-PL_A')), findsOneWidget);
    expect(find.byKey(const ValueKey('youtube-playlist-PL_B')), findsOneWidget);
    expect(find.text('我的歌单一'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('youtube-playlist-PL_A')));
    for (var i = 0; i < 8; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('歌单曲目一'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('youtube-playlist-track-remote:youtube:T1')),
      findsOneWidget,
    );
  });

  testWidgets('推荐歌单 YouTube tab 支持搜索关键词', (tester) async {
    final session = _session();
    String? searched;
    final controller = MusicRecommendedPlaylistsController(
      tabStore: MemoryMusicPlaylistsTabStore('youtube'),
      playlistFetcher: (sourceId, {offset = 0, limit = 20}) async =>
          MusicFeedPlaylistPage(
            items: [MusicFeedPlaylist(id: 'PL1', title: '推荐歌单', trackCount: 2)],
            nextOffset: 1,
          ),
      searchFetcher: (sourceId, query, {offset = 0, limit = 20, cursor}) async {
        searched = query;
        return MusicFeedPlaylistPage(
          items: [MusicFeedPlaylist(id: 'PL9', title: '搜索结果歌单')],
          nextOffset: 1,
        );
      },
      tracksFetcher: (
        sourceId,
        playlistId, {
        offset = 0,
        limit = 100,
        cursor,
      }) async => const MusicFeedPlaylistTrackPage(items: []),
    );
    addTearDown(controller.dispose);
    await _pump(
      tester,
      RecommendedPlaylistsPage(session: session, controller: controller),
    );
    expect(controller.selected, 4);
    expect(find.text('YouTube'), findsOneWidget);
    expect(find.text('推荐歌单'), findsWidgets);
    await tester.enterText(
      find.byKey(const ValueKey('music-playlists-search-field')),
      '华语',
    );
    await tester.tap(
      find.byKey(const ValueKey('music-playlists-search-button')),
    );
    await tester.pumpAndSettle();
    expect(searched, '华语');
    expect(find.text('搜索结果歌单'), findsOneWidget);
  });

  testWidgets('榜单 YouTube tab：12 个内置榜单先展示 8 个并可查看更多', (tester) async {
    final session = _session();
    final controller = MusicRecommendedChartsController(
      tabStore: MemoryMusicChartsTabStore('youtube'),
      chartsFetcher: (sourceId) async => MusicFeedChartPage(
        items: [
          for (var i = 1; i <= 12; i += 1)
            MusicFeedChart(id: 'yt-$i', title: 'YouTube 榜$i'),
        ],
      ),
      tracksFetcher: (sourceId, chartId, {offset = 0, limit = 100}) async =>
          const MusicFeedChartTrackPage(items: []),
    );
    addTearDown(controller.dispose);
    await _pump(tester, ChartsPage(session: session, controller: controller));
    expect(controller.selected, 4);
    expect(find.byKey(const ValueKey('music-chart-card-yt-8')), findsOneWidget);
    expect(find.byKey(const ValueKey('music-chart-card-yt-9')), findsNothing);
    final loadMore = find.byKey(const ValueKey('music-charts-load-more'));
    final content = find.byKey(const ValueKey('music-charts-content'));
    await tester.drag(content, const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(loadMore);
    await tester.pumpAndSettle();
    expect(controller.stateAt(4).visibleCharts.length, 12);
    expect(find.byKey(const ValueKey('music-charts-load-more')), findsNothing);
  });

  testWidgets('推荐源面板、在线推荐设置页与平台登录管理显示 YouTube 入口与手动登录', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    await store.setMusicFeedSource('local');
    addTearDown(store.dispose);
    final login = PlatformLoginController(
      vault: MemoryCredentialVault(),
      providers: [
        YoutubeLoginProvider(
          transport: FakeMusicFeedTransport(
            (_) => const MusicFeedHttpResponse(status: 404, body: '{}'),
          ),
        ),
      ],
    );
    addTearDown(login.dispose);
    await login.init();
    final session = _session();
    final recommendations = MusicRecommendationController(
      session: session,
      settings: store,
      platformLogin: login,
      sourceFactory: fakeSourceFactory(
        FakeMusicFeedTransport(
          (_) => MusicFeedHttpResponse(
            status: 200,
            body: _fixture('search_ranking.json'),
          ),
        ),
      ),
    );
    addTearDown(recommendations.dispose);

    await _pump(
      tester,
      Builder(
        builder: (context) => Center(
          child: PixelButton(
            key: const ValueKey('open-picker'),
            label: '打开推荐源',
            onTap: () => showMusicFeedSourcePicker(context, recommendations),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open-picker')));
    await tester.pumpAndSettle();
    expect(find.text('YouTube').hitTestable(), findsOneWidget);
    await tester.tap(find.text('登录可选'));
    await tester.pumpAndSettle();
    expect(find.text('YouTube').hitTestable(), findsOneWidget);
    expect(find.text('未登录').hitTestable(), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await _pump(
      tester,
      MusicRecommendationSettingsPage(store: store, platformLogin: login),
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('music-feed-source-youtube')),
    );
    await tester.tap(find.byKey(const ValueKey('music-feed-source-youtube')));
    await tester.pumpAndSettle();
    expect(find.text('当前使用：YouTube'), findsOneWidget);
    expect(find.text('YouTube账号（可选）'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('music-feed-youtube-account-status')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('music-feed-youtube-login')),
      findsOneWidget,
    );
    expect(find.text('粘贴 Cookie 登录'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await _pump(tester, PlatformLoginPage(controller: login, settings: store));
    expect(
      find.byKey(const ValueKey('platform-login-panel-youtube')),
      findsOneWidget,
    );
    expect(find.text('粘贴 Cookie 登录'), findsOneWidget);
    expect(find.text('扫码登录'), findsNothing);
    await tester.tap(find.text('音乐').last);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('platform-login-panel-youtube')),
      findsOneWidget,
    );
  });
}
