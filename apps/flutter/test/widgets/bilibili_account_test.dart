import 'dart:io';

import 'package:chengyu_app/capabilities/music_feed/music_feed_charts.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_playlists.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/bilibili/bilibili_credential.dart';
import 'package:chengyu_app/capabilities/music_library/music_library.dart';
import 'package:chengyu_app/capabilities/platform_login/platform_login_types.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/bilibili/bilibili_login_provider.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/music/pages/charts_page.dart';
import 'package:chengyu_app/features/music/pages/music_home_page.dart';
import 'package:chengyu_app/features/music/pages/music_recommendation_settings_page.dart';
import 'package:chengyu_app/features/music/player/shared/music_player_source_picker.dart';
import 'package:chengyu_app/features/music/session/music_recommendation_controller.dart';
import 'package:chengyu_app/features/music/pages/recommended_playlists_page.dart';
import 'package:chengyu_app/features/music/session/bilibili_account_library_controller.dart';
import 'package:chengyu_app/features/music/session/music_charts_controller.dart';
import 'package:chengyu_app/features/music/session/music_library_controller.dart';
import 'package:chengyu_app/features/music/session/music_library_store.dart';
import 'package:chengyu_app/features/music/session/music_playlists_controller.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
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
    File('test/fixtures/music_feed/bilibili/$name').readAsStringSync();

MusicFeedHttpResponse _fixtureResponse(String name) =>
    MusicFeedHttpResponse(status: 200, body: _fixture(name));

FakeMusicFeedTransport _accountTransport() => FakeMusicFeedTransport((request) {
  final uri = Uri.parse(request.url);
  if (uri.path == '/x/v3/fav/folder/created/list-all') {
    return _fixtureResponse('folders.json');
  }
  if (uri.path == '/x/v3/fav/resource/list') {
    if (uri.queryParameters['media_id'] == '2002') {
      return fakeFeedJson({
        'code': 0,
        'data': {
          'info': {'id': 2002, 'title': '跑步', 'media_count': 1},
          'medias': [
            {
              'id': 104,
              'bvid': 'BV4',
              'title': '跑步一',
              'cover': 'http://i3.hdslb.com/bfs/archive/d.jpg',
              'upper': {'name': 'UP丁'},
              'duration': 150,
            },
          ],
          'has_more': false,
        },
      });
    }
    return _fixtureResponse('folder_tracks.json');
  }
  if (uri.path == '/x/v3/fav/folder/add') {
    return fakeFeedJson({
      'code': 0,
      'data': {'id': 2003, 'title': '新收藏夹', 'media_count': 0},
    });
  }
  if (uri.path == '/x/web-interface/view') {
    return fakeFeedJson({
      'code': 0,
      'data': {'bvid': 'BV4', 'aid': 104, 'cid': 1004, 'title': '跑步一'},
    });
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
  testWidgets('音乐首页新增 B 站 tab：未登录空态，登录后展示收藏与歌单并打开收藏夹详情', (tester) async {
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
      providers: [BilibiliLoginProvider(transport: _accountTransport())],
    );
    addTearDown(login.dispose);
    await login.init();
    final bilibiliLibrary = BilibiliAccountLibraryController(
      platformLogin: login,
      transport: _accountTransport(),
    );
    addTearDown(bilibiliLibrary.dispose);

    await _pump(
      tester,
      MusicHomePage(
        tasks: tasks,
        session: session,
        library: musicLibrary,
        bilibiliLibrary: bilibiliLibrary,
      ),
    );
    expect(find.byKey(const ValueKey('music-tab-bilibili')), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(const ValueKey('music-tab-bilibili')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('music-tab-bilibili')));
    for (var i = 0; i < 6; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey('music-home-add')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('bilibili-account-login')),
      findsOneWidget,
    );
    expect(find.text('登录 B 站后查看收藏和歌单。'), findsOneWidget);

    await login.completeLogin(
      'bilibili',
      PlatformLoginResult(
        credential: const BilibiliCredential(
          sessData: 'sess',
          biliJct: 'csrf',
          mid: '1',
          nickname: 'B 站测试用户',
        ).toJsonString(),
        profile: const PlatformAccountProfile(id: '1', nickname: 'B 站测试用户'),
      ),
    );
    for (var i = 0; i < 10; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(
      find.byKey(const ValueKey('bilibili-account-refresh')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('bilibili-favorite-BV1')), findsOneWidget);
    expect(find.text('收藏一'), findsOneWidget);

    await tester.tap(find.text('歌单').last);
    for (var i = 0; i < 6; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(
      find.byKey(const ValueKey('bilibili-playlist-2001')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('bilibili-playlist-2002')),
      findsOneWidget,
    );
    expect(find.text('默认收藏夹'), findsWidgets);
    expect(find.text('跑步'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('bilibili-playlist-2002')));
    for (var i = 0; i < 8; i += 1) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('跑步一'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('bilibili-playlist-track-remote:bilibili:BV4')),
      findsOneWidget,
    );
  });

  testWidgets('推荐歌单 B 站 tab 保留搜索框，提交搜索提示暂不支持', (tester) async {
    final session = _session();
    var searchCalls = 0;
    final controller = MusicRecommendedPlaylistsController(
      tabStore: MemoryMusicPlaylistsTabStore('bilibili'),
      playlistFetcher: (sourceId, {offset = 0, limit = 20}) async =>
          MusicFeedPlaylistPage(
            items: [
              MusicFeedPlaylist(
                id: '500:9001',
                title: '循环歌单合集',
                trackCount: 2,
                owner: '歌单UP',
              ),
            ],
            nextOffset: 1,
          ),
      searchFetcher: (sourceId, query, {offset = 0, limit = 20, cursor}) async {
        searchCalls += 1;
        return const MusicFeedPlaylistPage(items: []);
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
    expect(
      find.byKey(const ValueKey('music-playlists-search-field')),
      findsOneWidget,
    );
    expect(find.text('循环歌单合集'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('music-playlists-search-field')),
      '华语',
    );
    await tester.tap(
      find.byKey(const ValueKey('music-playlists-search-button')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('B 站暂不支持搜索歌单'), findsOneWidget);
    expect(searchCalls, 0);
    expect(find.text('循环歌单合集'), findsOneWidget);
  });

  testWidgets('榜单 B 站 tab：12 个内置榜单先展示 8 个并可查看更多', (tester) async {
    final session = _session();
    final controller = MusicRecommendedChartsController(
      tabStore: MemoryMusicChartsTabStore('bilibili'),
      chartsFetcher: (sourceId) async => MusicFeedChartPage(
        items: [
          for (var i = 1; i <= 12; i += 1)
            MusicFeedChart(id: 'b-$i', title: 'B 站榜$i'),
        ],
      ),
      tracksFetcher: (sourceId, chartId, {offset = 0, limit = 100}) async =>
          const MusicFeedChartTrackPage(items: []),
    );
    addTearDown(controller.dispose);
    await _pump(tester, ChartsPage(session: session, controller: controller));
    expect(find.text('B 站'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-chart-card-b-8')), findsOneWidget);
    expect(find.byKey(const ValueKey('music-chart-card-b-9')), findsNothing);
    final loadMore = find.byKey(const ValueKey('music-charts-load-more'));
    final content = find.byKey(const ValueKey('music-charts-content'));
    await tester.drag(content, const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(loadMore);
    await tester.pumpAndSettle();
    expect(controller.stateAt(3).visibleCharts.length, 12);
    expect(find.byKey(const ValueKey('music-charts-load-more')), findsNothing);
  });

  testWidgets('推荐源面板、在线推荐设置页与平台登录管理显示 B 站入口', (tester) async {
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
        BilibiliLoginProvider(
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
    expect(find.text('B 站').hitTestable(), findsOneWidget);
    await tester.tap(find.text('登录可选'));
    await tester.pumpAndSettle();
    expect(find.text('B 站').hitTestable(), findsOneWidget);
    expect(find.text('未登录').hitTestable(), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await _pump(
      tester,
      MusicRecommendationSettingsPage(store: store, platformLogin: login),
    );
    await tester.tap(find.byKey(const ValueKey('music-feed-source-bilibili')));
    await tester.pumpAndSettle();
    expect(find.text('当前使用：B 站'), findsOneWidget);
    expect(find.text('无需登录即可播放公开视频音频；登录后可同步收藏夹并播放账号权益内内容。'), findsOneWidget);
    expect(find.text('B 站账号（可选）'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('music-feed-bilibili-account-status')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('music-feed-bilibili-login')),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await _pump(tester, PlatformLoginPage(controller: login, settings: store));
    expect(
      find.byKey(const ValueKey('platform-login-panel-bilibili')),
      findsOneWidget,
    );
    await tester.tap(find.text('音乐').last);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('platform-login-panel-bilibili')),
      findsOneWidget,
    );
  });
}
