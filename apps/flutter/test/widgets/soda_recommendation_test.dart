import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/features/music/player/music_player_stage.dart';
import 'package:chengyu_app/features/music/session/music_player_mode.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recent_store.dart';
import 'package:chengyu_app/features/music/session/music_recommendation_controller.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_music_feed.dart';
import '../support/fake_music_playback.dart';
import '../support/soda_fixtures.dart';

MusicPlayerModeController _sodaMode() => MusicPlayerModeController(
  store: MemoryMusicPlayerModeStore(MusicPlayerMode.soda),
  initial: MusicPlayerMode.soda,
);

MusicPlaybackSession _session(FakeMusicPlaybackEngine engine) {
  final session = MusicPlaybackSession(
    engine: engine,
    progressStore: MemoryMusicProgressStore(),
    sessionStore: MemoryMusicSessionStore(),
    recentStore: MemoryMusicRecentStore(),
    audioFocus: const NoopAudioFocusService(),
  );
  addTearDown(session.dispose);
  return session;
}

class _DelayedSettingsSink implements MediaSettingsSink {
  final _loaded = Completer<MediaSettings>();

  void complete(MediaSettings settings) => _loaded.complete(settings);

  @override
  Future<MediaSettings> load() => _loaded.future;

  @override
  Future<void> save(MediaSettings settings) async {}
}

Future<void> _pumpStage(
  WidgetTester tester, {
  required MusicPlaybackSession session,
  required MusicRecommendationController controller,
  VoidCallback? onOpenRecommendationSettings,
  bool active = true,
  bool reduceMotion = true,
  MotionPreset? preset,
  bool screenTap = false,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final mode = _sodaMode();
  addTearDown(mode.dispose);
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: reduceMotion,
      preset: preset,
      child: AppThemeScope(
        theme: defaultTheme,
        child: AppUiScope(
          slots: AppUiSlots.empty,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            builder: screenTap
                ? (context, child) => MotionScreenTapLayer(
                    child: child ?? const SizedBox.shrink(),
                  )
                : null,
            home: Scaffold(
              body: MusicPlayerStage(
                session: session,
                modeController: mode,
                embedded: true,
                active: active,
                onCollapse: () {},
                onOpenLibrary: () {},
                onOpenLocal: () {},
                onOpenDownloaded: () {},
                onOpenRecommendationSettings: onOpenRecommendationSettings,
                recommendations: controller,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('仿汽水 tab 自动加载推荐流，上下滑切歌并预取下一页，曲目信息走远程字段', (tester) async {
    final store = await configuredFeedStore();
    addTearDown(store.dispose);
    final transport = FakeMusicFeedTransport((request) {
      final body = jsonDecode(request.body!) as Map<String, dynamic>;
      if (body['cursor'] == null) {
        return fakeFeedJson({
          'items': [
            for (var i = 1; i <= 4; i += 1)
              fakeFeedItemJson(
                't$i',
                title: '推荐曲$i',
                artist: '歌手$i',
                album: '专辑$i',
              ),
          ],
          'nextCursor': 'cursor-2',
          'hasMore': true,
        });
      }
      return fakeFeedJson({
        'items': [
          fakeFeedItemJson('t5', title: '推荐曲5', artist: '歌手5', album: '专辑5'),
          fakeFeedItemJson('t6', title: '推荐曲6', artist: '歌手6', album: '专辑6'),
        ],
        'nextCursor': null,
        'hasMore': false,
      });
    });
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: fakeSourceFactory(transport),
    );
    addTearDown(controller.dispose);

    await _pumpStage(tester, session: session, controller: controller);
    expect(session.queue, hasLength(4));
    expect(session.currentTrack?.title, '推荐曲1');
    expect(session.currentTrack?.isRemote, isTrue);
    expect(session.isRecommendationQueue, isTrue);
    expect(find.byKey(const ValueKey('soda-queue-info')), findsNothing);
    expect(find.textContaining('推荐 1'), findsNothing);
    expect(find.byKey(const ValueKey('soda-source-tag')), findsNothing);
    expect(find.byKey(const ValueKey('soda-recommend')), findsNothing);
    expect(find.byKey(const ValueKey('soda-source-switch')), findsOneWidget);
    expect(find.text('推荐源'), findsNothing);
    expect(find.byKey(const ValueKey('soda-source-arrow')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('soda-source-name'))).data,
      '自定义授权音源',
    );
    expect(
      engine.remoteOpened.containsKey('https://cdn.example.com/t1.mp3'),
      isTrue,
    );
    expect(transport.requests, hasLength(1));

    final feed = find.byKey(const ValueKey('soda-feed'));
    // 向上滑下一首；滑到倒数第三首时自动预取下一页。
    await tester.drag(feed, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(session.index, 1);
    expect(session.currentTrack?.title, '推荐曲2');
    expect(transport.requests, hasLength(2));
    final secondBody =
        jsonDecode(transport.requests[1].body!) as Map<String, dynamic>;
    expect(secondBody['cursor'], 'cursor-2');
    expect(secondBody['excludeIds'], containsAll(['t1', 't2', 't3', 't4']));
    expect(session.queue, hasLength(6));

    // 向下滑回上一首。
    await tester.drag(feed, const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(session.index, 0);
    expect(session.currentTrack?.title, '推荐曲1');

    // 追加的下一页可继续上下滑切换并打开远程播放地址。
    for (var expected = 1; expected <= 4; expected += 1) {
      await tester.drag(feed, const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(session.index, expected);
    }
    expect(session.currentTrack?.title, '推荐曲5');
    expect(
      engine.remoteOpened.containsKey('https://cdn.example.com/t5.mp3'),
      isTrue,
    );

    // 推荐流播放列表：无序号、第二行为「作者 · 专辑」，模式只有两态。
    await tester.tap(find.byKey(const ValueKey('soda-more')));
    await tester.pumpAndSettle();
    // 播放列表行不再显示序号与来源，第二行为「作者 · 专辑」。
    expect(find.text('歌手5 · 专辑5'), findsOneWidget);
    expect(find.textContaining('在线推荐'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('music-queue-remote:soda:t5')),
        matching: find.text('1'),
      ),
      findsNothing,
    );
    expect(find.text('顺序播放'), findsNWidgets(2));
    // 推荐流只有顺序播放 / 单曲循环两态，圆形按钮与胶囊都可切换。
    await tester.tap(find.byKey(const ValueKey('soda-more-playmode')));
    await tester.pumpAndSettle();
    expect(session.playMode, MusicPlayMode.repeatOne);
    expect(find.byKey(const ValueKey('soda-more-sheet')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('soda-more')));
    await tester.pumpAndSettle();
    expect(find.text('单曲循环'), findsNWidgets(2));
    await tester.tap(find.byKey(const ValueKey('soda-playlist-mode')));
    await tester.pump();
    expect(session.playMode, MusicPlayMode.sequential);
    expect(find.text('顺序播放'), findsNWidgets(2));
    await tester.pumpAndSettle();

    // 曲目信息弹窗显示在线曲目的专辑 / 平台 / 时长，不显示本地文件名。
    await tester.tap(find.byKey(const ValueKey('soda-more-info')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-info-sheet')), findsOneWidget);
    expect(find.text('专辑'), findsOneWidget);
    expect(find.text('专辑5'), findsOneWidget);
    expect(find.text('平台'), findsOneWidget);
    expect(find.text('时长'), findsOneWidget);
    expect(find.text('文件名'), findsNothing);
  });

  testWidgets('选择汽水公开源：无需配置自动加载热歌，播放时取地址并标记试听片段', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    await store.setMusicFeedSource('soda');
    addTearDown(store.dispose);
    expect(store.settings.musicFeedSource, 'soda');
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.contains('/charts/')) {
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('chart.json'),
        );
      }
      if (uri.path.endsWith('/discover/mix')) {
        return const MusicFeedHttpResponse(status: 500, body: '{}');
      }
      if (uri.path.endsWith('/h5/seo_track')) {
        final id = uri.queryParameters['track_id'];
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture(
            id == '1001' ? 'seo_track_full.json' : 'seo_track_preview.json',
          ),
        );
      }
      if (request.url == 'https://player.example.com/info/1001') {
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('player_info_full.json'),
        );
      }
      if (request.url == 'https://player.example.com/info/1002') {
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('player_info_preview.json'),
        );
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: (descriptor, settings) =>
          SodaMusicFeedSource(transport: transport),
    );
    addTearDown(controller.dispose);

    await _pumpStage(tester, session: session, controller: controller);
    expect(session.queue, hasLength(3));
    expect(session.currentTrack?.remote?.id, '1001');
    // 推荐列表不预取播放地址，打开播放时才向公开接口解析。
    expect(session.currentTrack?.remote?.preview, isFalse);
    expect(
      engine.remoteOpened.containsKey('https://cdn.example.com/full/1001.m4a'),
      isTrue,
    );
    expect(find.byKey(const ValueKey('soda-queue-info')), findsNothing);
    expect(find.textContaining('推荐 1'), findsNothing);
    expect(find.byKey(const ValueKey('soda-source-tag')), findsNothing);
    expect(find.text('试听'), findsNothing);

    final feed = find.byKey(const ValueKey('soda-feed'));
    await tester.drag(feed, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(session.currentTrack?.remote?.id, '1002');
    expect(session.currentTrack?.remote?.preview, isTrue);
    expect(
      engine.remoteOpened.containsKey(
        'https://cdn.example.com/preview/1002.m4a',
      ),
      isTrue,
    );
    expect(find.text('试听'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('soda-source-tag'))).data,
      '试听',
    );
    expect(find.text('汽水音乐 · 试听'), findsNothing);
    for (final request in transport.requests) {
      for (final key in request.headers.keys) {
        expect(key.toLowerCase(), isNot('cookie'));
      }
      expect(request.url, isNot(contains('/luna/pc/track_v2')));
    }
  });

  testWidgets('自定义音源未配置时保留本地空态并可进入配置页；鉴权失败显示错误', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    await store.setMusicFeedSource('custom');
    addTearDown(store.dispose);
    final transport = FakeMusicFeedTransport(
      (_) => fakeFeedJson({}, status: 401),
    );
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: fakeSourceFactory(transport),
    );
    addTearDown(controller.dispose);
    var configuredTapped = false;

    await _pumpStage(
      tester,
      session: session,
      controller: controller,
      onOpenRecommendationSettings: () => configuredTapped = true,
    );
    expect(controller.configured, isFalse);
    expect(transport.requests, isEmpty);
    expect(find.byKey(const ValueKey('soda-empty-local')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('soda-empty-configure-recommend')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('soda-empty-configure-recommend')),
    );
    expect(configuredTapped, isTrue);

    // 配置了但鉴权失败：显示错误与重试入口，不伪造歌曲。
    await store.setMusicFeed(
      enabled: true,
      url: 'https://feed.example.com',
      token: 'bad-token',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('soda-empty-recommend')));
    await tester.pumpAndSettle();
    expect(session.hasTrack, isFalse);
    expect(find.text('鉴权失败，请检查访问 Token'), findsOneWidget);
    expect(transport.requests, hasLength(1));
  });

  testWidgets('推荐预取失败在末页提示点按重试，重试后追加并清除提示', (tester) async {
    final store = await configuredFeedStore();
    addTearDown(store.dispose);
    var calls = 0;
    final transport = FakeMusicFeedTransport((request) {
      calls += 1;
      if (calls == 1) {
        return fakeFeedJson({
          'items': [fakeFeedItemJson('t1', title: '唯一推荐')],
          'nextCursor': 'next',
          'hasMore': true,
        });
      }
      if (calls == 2) {
        return fakeFeedJson({'error': 'boom'}, status: 500);
      }
      return fakeFeedJson({
        'items': [fakeFeedItemJson('t2', title: '下一页推荐')],
        'nextCursor': null,
        'hasMore': false,
      });
    });
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: fakeSourceFactory(transport),
    );
    addTearDown(controller.dispose);

    await _pumpStage(tester, session: session, controller: controller);
    expect(session.queue, hasLength(1));
    expect(controller.moreError, isNotNull);
    expect(find.byKey(const ValueKey('soda-feed-status')), findsOneWidget);
    expect(find.textContaining('推荐服务暂时不可用，请稍后重试 · 点按重试'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('soda-feed-status')));
    await tester.pumpAndSettle();
    expect(session.queue, hasLength(2));
    expect(session.currentTrack?.remote?.id, 't1');
    expect(controller.moreError, isNull);
    expect(find.byKey(const ValueKey('soda-feed-status')), findsNothing);
    expect(find.textContaining('点按重试'), findsNothing);
  });

  testWidgets('默认推荐源为本地：顶部居中只显示可点击的当前来源胶囊，自动加载合并队列，可切换并记住汽水', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    addTearDown(store.dispose);
    expect(store.settings.musicFeedSource, 'local');
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.contains('/charts/')) {
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('chart.json'),
        );
      }
      if (uri.path.endsWith('/discover/mix')) {
        return const MusicFeedHttpResponse(status: 500, body: '{}');
      }
      if (uri.path.endsWith('/h5/seo_track')) {
        final id = uri.queryParameters['track_id'];
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture(
            id == '1001' ? 'seo_track_full.json' : 'seo_track_preview.json',
          ),
        );
      }
      if (request.url == 'https://player.example.com/info/1001') {
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('player_info_full.json'),
        );
      }
      if (request.url == 'https://player.example.com/info/1002') {
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('player_info_preview.json'),
        );
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: (descriptor, settings) =>
          SodaMusicFeedSource(transport: transport),
      localSource: LocalMusicFeedSource(
        loadLocal: () async => const [
          MusicFeedLocalItem(
            id: 'local-a',
            title: '本地曲',
            location: DownloadLocation.file('/local/a.mp3'),
            source: '本地音乐',
            filePath: '/local/a.mp3',
          ),
        ],
        loadDownloaded: () async => const [
          MusicFeedLocalItem(
            id: 'download-b',
            title: '已下载曲',
            location: DownloadLocation.file('/download/b.m4a'),
            source: '抖音',
            filePath: '/download/b.m4a',
          ),
        ],
      ),
    );
    addTearDown(controller.dispose);

    await _pumpStage(tester, session: session, controller: controller);
    expect(session.queue, hasLength(2));
    expect(session.queue.map((track) => track.title).toSet(), {'本地曲', '已下载曲'});
    expect(session.currentTrack, isNotNull);
    expect(session.isRecommendationQueue, isFalse);
    expect(
      engine.opened.containsKey(session.currentTrack!.location.value),
      isTrue,
    );
    expect(find.byKey(const ValueKey('soda-recommend')), findsNothing);
    expect(find.byKey(const ValueKey('soda-source-switch')), findsOneWidget);
    expect(find.text('推荐源'), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('soda-source-name'))).data,
      '本地',
    );
    // 只显示当前来源文字（交互色），无箭头、常驻胶囊边框。
    final accent = defaultTheme.tokens.soda.played;
    final sourceName = tester.widget<Text>(
      find.byKey(const ValueKey('soda-source-name')),
    );
    expect(sourceName.style?.color, accent);
    final sourceButton = find.byKey(const ValueKey('soda-source-switch'));
    final nameFinder = find.byKey(const ValueKey('soda-source-name'));
    expect(
      find.descendant(of: sourceButton, matching: find.byType(PixelIcon)),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('soda-source-arrow')), findsNothing);
    // 热区只包住文字本身 + 极小触摸余量，不再占满整行。
    final tokens = defaultTheme.tokens;
    final buttonRect = tester.getRect(sourceButton);
    final textRect = tester.getRect(nameFinder);
    expect(
      buttonRect.width,
      closeTo(textRect.width + tokens.metrics.xs * 2, 0.5),
    );
    expect(
      buttonRect.height,
      closeTo(textRect.height + tokens.metrics.sm * 2, 0.5),
    );
    expect(buttonRect.width, lessThan(180));

    // 点头部空白处不触发面板。
    await tester.tapAt(
      Offset(buttonRect.left - tokens.metrics.xl, buttonRect.center.dy),
    );
    await tester.pumpAndSettle();
    expect(find.text('本地（当前）'), findsNothing);
    await tester.tapAt(
      Offset(buttonRect.right + tokens.metrics.xl, buttonRect.center.dy),
    );
    await tester.pumpAndSettle();
    expect(find.text('本地（当前）'), findsNothing);

    // 按下不出现旧按压态 / 整行底色闪烁，颜色始终为交互色。
    expect(
      find.descendant(of: sourceButton, matching: find.byType(MotionPress)),
      findsNothing,
    );
    expect(
      find.descendant(
        of: sourceButton,
        matching: find.byType(AnimatedContainer),
      ),
      findsNothing,
    );
    final gesture = await tester.startGesture(tester.getCenter(sourceButton));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.widget<Text>(nameFinder).style?.color, accent);
    expect(
      find.descendant(of: sourceButton, matching: find.byType(MotionPress)),
      findsNothing,
    );
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(find.text('本地（当前）'), findsNothing);

    // 点击顶部来源文字立即弹出选择面板；减少动画时不播放动效。
    await tester.tap(nameFinder);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(MotionParticleLayer), findsNothing);
    expect(find.byKey(const ValueKey('motion-screen-tap-0')), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('本地（当前）'), findsOneWidget);
    expect(find.text('汽水音乐'), findsOneWidget);
    expect(find.text('自定义授权音源'), findsOneWidget);
    await tester.tap(find.text('汽水音乐'));
    await tester.pumpAndSettle();
    expect(store.settings.musicFeedSource, 'soda');
    expect(session.currentTrack?.remote?.id, '1001');
    expect(session.isRecommendationQueue, isTrue);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('soda-source-name'))).data,
      '汽水音乐',
    );
    // 重新创建设置存储后仍记住上次选择的来源。
    final reloaded = MediaSettingsStore(sink: store.sink, vault: store.vault);
    await reloaded.init();
    expect(reloaded.settings.musicFeedSource, 'soda');
    reloaded.dispose();
  });

  testWidgets('点击推荐源文字播放默认飘雪且不触发全局烟花，其他位置点击播放烟花', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    addTearDown(store.dispose);
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: fakeSourceFactory(
        FakeMusicFeedTransport((_) => fakeFeedJson({}, status: 500)),
      ),
      localSource: LocalMusicFeedSource(
        loadLocal: () async => const [
          MusicFeedLocalItem(
            id: 'local-a',
            title: '本地曲',
            location: DownloadLocation.file('/local/a.mp3'),
            source: '本地音乐',
            filePath: '/local/a.mp3',
          ),
        ],
        loadDownloaded: () async => const [],
      ),
    );
    addTearDown(controller.dispose);

    await _pumpStage(
      tester,
      session: session,
      controller: controller,
      reduceMotion: false,
      screenTap: true,
    );
    final nameFinder = find.byKey(const ValueKey('soda-source-name'));
    expect(nameFinder, findsOneWidget);
    final sourceRect = tester.getRect(nameFinder);

    await tester.tap(nameFinder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    // 推荐源文字只播放特殊位置默认的飘雪，不叠加全局屏幕点击烟花。
    expect(find.byKey(const ValueKey('motion-screen-tap-0')), findsNothing);
    final sourceLayers = tester
        .widgetList<MotionParticleLayer>(find.byType(MotionParticleLayer))
        .toList();
    expect(sourceLayers, hasLength(1));
    expect(sourceLayers.single.recipe.effect, MotionEffectKind.snow);
    await tester.pumpAndSettle();
    expect(find.text('本地（当前）'), findsOneWidget);

    // 关掉选择面板后点击头部空白区域：触发全局屏幕点击烟花。
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.text('本地（当前）'), findsNothing);

    final otherTap = Offset(sourceRect.left - 40, sourceRect.center.dy);
    await tester.tapAt(otherTap);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final bursts = find.byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith(
            'motion-screen-tap-effect-',
          ),
    );
    expect(bursts, findsOneWidget);
    final screenLayers = tester
        .widgetList<MotionParticleLayer>(find.byType(MotionParticleLayer))
        .toList();
    expect(
      screenLayers.where(
        (layer) => layer.recipe.effect == MotionEffectKind.snow,
      ),
      isEmpty,
    );
    final firework = screenLayers.single;
    expect(firework.recipe.effect, MotionEffectKind.fireworks);
    expect(firework.origin, otherTap);
    await tester.pumpAndSettle();
    expect(find.byType(MotionParticleLayer, skipOffstage: false), findsNothing);
  });

  testWidgets('本地推荐为空时保留空态与本地 / 已下载入口，不显示在线推荐按钮和错误', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    addTearDown(store.dispose);
    final transport = FakeMusicFeedTransport(
      (_) => fakeFeedJson({}, status: 500),
    );
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: fakeSourceFactory(transport),
      localSource: LocalMusicFeedSource(
        loadLocal: () async => const [],
        loadDownloaded: () async => const [],
      ),
    );
    addTearDown(controller.dispose);

    await _pumpStage(tester, session: session, controller: controller);
    expect(session.hasTrack, isFalse);
    expect(transport.requests, isEmpty);
    expect(find.byKey(const ValueKey('soda-empty-title')), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-empty-local')), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-empty-downloaded')), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-empty-recommend')), findsNothing);
    expect(find.byKey(const ValueKey('soda-recommend-error')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('soda-source-name'))).data,
      '本地',
    );
  });

  testWidgets('启动时等待设置读取完成，再按上次保存的来源自动加载', (tester) async {
    final sink = _DelayedSettingsSink();
    final vault = MemoryCredentialVault();
    await vault.save('music_feed', 'saved-token');
    final store = MediaSettingsStore(sink: sink, vault: vault);
    final loading = store.init();
    addTearDown(store.dispose);
    final transport = FakeMusicFeedTransport(
      (_) => fakeFeedJson({
        'items': [fakeFeedItemJson('saved-1', title: '上次来源歌曲')],
        'nextCursor': null,
        'hasMore': false,
      }),
    );
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: fakeSourceFactory(transport),
    );
    addTearDown(controller.dispose);

    await _pumpStage(tester, session: session, controller: controller);
    expect(controller.ready, isFalse);
    expect(session.hasTrack, isFalse);
    expect(transport.requests, isEmpty);

    sink.complete(
      const MediaSettings(
        musicFeedSource: 'custom',
        musicFeedEnabled: true,
        musicFeedUrl: 'https://feed.example.com',
      ),
    );
    await loading;
    await tester.pumpAndSettle();
    expect(controller.ready, isTrue);
    expect(controller.currentSourceInfo.id, 'custom');
    expect(session.currentTrack?.remote?.id, 'saved-1');
    expect(transport.requests, hasLength(1));
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('soda-source-name'))).data,
      '自定义授权音源',
    );
  });

  testWidgets('更多面板第一位提供推荐源切换，选择后关闭面板并切换来源', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    addTearDown(store.dispose);
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.contains('/charts/')) {
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('chart.json'),
        );
      }
      if (uri.path.endsWith('/discover/mix')) {
        return const MusicFeedHttpResponse(status: 500, body: '{}');
      }
      if (uri.path.endsWith('/h5/seo_track')) {
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('seo_track_full.json'),
        );
      }
      if (request.url == 'https://player.example.com/info/1001') {
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('player_info_full.json'),
        );
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: (descriptor, settings) =>
          SodaMusicFeedSource(transport: transport),
      localSource: LocalMusicFeedSource(
        loadLocal: () async => const [
          MusicFeedLocalItem(
            id: 'local-a',
            title: '本地曲',
            location: DownloadLocation.file('/local/a.mp3'),
            source: '本地音乐',
            filePath: '/local/a.mp3',
          ),
        ],
        loadDownloaded: () async => const [],
      ),
    );
    addTearDown(controller.dispose);

    await _pumpStage(tester, session: session, controller: controller);
    expect(session.currentTrack?.title, '本地曲');
    await tester.tap(find.byKey(const ValueKey('soda-more')));
    await tester.pumpAndSettle();
    final sheet = find.byKey(const ValueKey('soda-more-sheet'));
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(
        of: sheet,
        matching: find.byKey(const ValueKey('soda-more-source')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('推荐源')),
      findsOneWidget,
    );
    // 「推荐源」位于圆形操作行第一位（加歌单左侧）。
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('soda-more-source'))).dx,
      lessThan(
        tester.getTopLeft(find.byKey(const ValueKey('soda-more-add'))).dx,
      ),
    );

    await tester.tap(find.byKey(const ValueKey('soda-more-source')));
    await tester.pumpAndSettle();
    expect(find.text('本地（当前）'), findsOneWidget);
    expect(find.text('汽水音乐'), findsOneWidget);
    await tester.tap(find.text('汽水音乐'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-more-sheet')), findsNothing);
    expect(store.settings.musicFeedSource, 'soda');
    expect(session.currentTrack?.remote?.id, '1001');
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('soda-source-name'))).data,
      '汽水音乐',
    );
  });

  testWidgets('仿汽水滑动窗口：倒数第三补 6 首，播放列表只显示当前及后续，下滑加回历史', (tester) async {
    final store = await configuredFeedStore();
    addTearDown(store.dispose);
    final limits = <int>[];
    final transport = FakeMusicFeedTransport((request) {
      final body = jsonDecode(request.body!) as Map<String, dynamic>;
      final limit = body['limit'] as int;
      final cursor = body['cursor'] as String?;
      limits.add(limit);
      final start = cursor == null ? 1 : 10;
      return fakeFeedJson({
        'items': [
          for (var i = start; i < start + limit; i += 1)
            fakeFeedItemJson('t$i', title: '推荐歌曲$i'),
        ],
        'nextCursor': cursor == null ? 'c2' : null,
        'hasMore': cursor == null,
      });
    });
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: fakeSourceFactory(transport),
    );
    addTearDown(controller.dispose);

    await _pumpStage(tester, session: session, controller: controller);
    expect(limits, [9]);
    expect(session.queue, hasLength(9));
    expect(session.currentTrack?.remote?.id, 't1');

    final feed = find.byKey(const ValueKey('soda-feed'));
    for (var i = 0; i < 5; i += 1) {
      await tester.drag(feed, const Offset(0, -500));
      await tester.pumpAndSettle();
    }
    expect(session.index, 5);
    expect(limits, [9]);
    // 滑到倒数第三首（t7）时补 6 首。
    await tester.drag(feed, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(session.index, 6);
    expect(session.currentTrack?.remote?.id, 't7');
    expect(limits, [9, 6]);
    expect(session.queue, hasLength(15));
    expect(session.activeQueueLength, 9);

    // 更多面板的播放列表只显示当前播放列表，不显示已经滑走的历史 t1。
    await tester.tap(find.byKey(const ValueKey('soda-more')));
    await tester.pumpAndSettle();
    final sheet = find.byKey(const ValueKey('soda-more-sheet'));
    expect(
      find.descendant(of: sheet, matching: find.text('推荐歌曲7')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('推荐歌曲1')),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('soda-playlist-expand')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: sheet, matching: find.text('推荐歌曲15')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('推荐歌曲1')),
      findsNothing,
    );
    // 关闭面板（点遮罩）。
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-more-sheet')), findsNothing);

    // 向下滑切上一首：历史歌曲 t6 重新放回当前播放列表第一位，数量可超过 9。
    await tester.drag(feed, const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(session.index, 5);
    expect(session.currentTrack?.remote?.id, 't6');
    expect(session.activeQueueLength, 10);
    expect(limits, [9, 6]);
  });

  testWidgets('旧会话快照进入仿汽水 tab 会丢弃并重新生成 9 首推荐流，播放列表不再显示上百首', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    addTearDown(store.dispose);
    final oldTracks = [
      for (var i = 1; i <= 120; i += 1)
        MusicTrack(
          title: '旧队列$i',
          location: DownloadLocation.file('/old/$i.m4a'),
          source: '本地音乐',
          filePath: '/old/$i.m4a',
        ),
    ];
    final sessionStore = MemoryMusicSessionStore()
      ..snapshot = MusicSessionSnapshot(
        queue: oldTracks,
        index: 80,
        position: Duration.zero,
        speed: 1,
        repeatMode: MusicRepeatMode.off,
        shuffle: false,
      );
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: sessionStore,
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    await session.init();
    expect(session.queue, hasLength(120));
    expect(session.restoredFromSnapshot, isTrue);
    expect(session.currentTrack?.title, '旧队列81');

    final localItems = [
      for (var i = 1; i <= 12; i += 1)
        MusicFeedLocalItem(
          id: 'local-$i',
          title: '本地推荐$i',
          source: '本地音乐',
          location: DownloadLocation.file('/local/$i.mp3'),
          filePath: '/local/$i.mp3',
        ),
    ];
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      localSource: LocalMusicFeedSource(
        loadLocal: () async => localItems,
        loadDownloaded: () async => const [],
      ),
    );
    addTearDown(controller.dispose);

    await _pumpStage(tester, session: session, controller: controller);
    expect(session.restoredFromSnapshot, isFalse);
    expect(session.isFeedQueue, isTrue);
    expect(controller.active, isTrue);
    expect(session.queue, hasLength(9));
    expect(session.activeQueueLength, 9);
    expect(
      session.queue.every((track) => track.title.startsWith('本地推荐')),
      isTrue,
    );
    await session.flush();
    expect(sessionStore.snapshot, isNull);

    // 更多面板只展示当前 9 首推荐流，旧队列不再出现。
    await tester.tap(find.byKey(const ValueKey('soda-more')));
    await tester.pumpAndSettle();
    final sheet = find.byKey(const ValueKey('soda-more-sheet'));
    expect(
      find.descendant(of: sheet, matching: find.text('旧队列81')),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('soda-playlist-expand')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: sheet, matching: find.textContaining('本地推荐')),
      findsNWidgets(9),
    );
    expect(
      find.descendant(of: sheet, matching: find.textContaining('旧队列')),
      findsNothing,
    );
  });

  testWidgets('仿汽水 tab 不可见时不替换旧快照，可见后才重新生成 9 首推荐流', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    addTearDown(store.dispose);
    final oldTracks = [
      for (var i = 1; i <= 40; i += 1)
        MusicTrack(
          title: '旧队列$i',
          location: DownloadLocation.file('/old/$i.m4a'),
          source: '本地音乐',
          filePath: '/old/$i.m4a',
        ),
    ];
    final sessionStore = MemoryMusicSessionStore()
      ..snapshot = MusicSessionSnapshot(
        queue: oldTracks,
        index: 0,
        position: Duration.zero,
        speed: 1,
        repeatMode: MusicRepeatMode.off,
        shuffle: false,
      );
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: sessionStore,
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    await session.init();
    final localItems = [
      for (var i = 1; i <= 12; i += 1)
        MusicFeedLocalItem(
          id: 'local-$i',
          title: '本地推荐$i',
          source: '本地音乐',
          location: DownloadLocation.file('/local/$i.mp3'),
          filePath: '/local/$i.mp3',
        ),
    ];
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      localSource: LocalMusicFeedSource(
        loadLocal: () async => localItems,
        loadDownloaded: () async => const [],
      ),
    );
    addTearDown(controller.dispose);

    await _pumpStage(
      tester,
      session: session,
      controller: controller,
      active: false,
    );
    expect(session.queue, hasLength(40));
    expect(session.isFeedQueue, isFalse);
    expect(controller.active, isFalse);

    await _pumpStage(
      tester,
      session: session,
      controller: controller,
      active: true,
    );
    expect(session.isFeedQueue, isTrue);
    expect(session.queue, hasLength(9));
    expect(session.restoredFromSnapshot, isFalse);
    await session.flush();
    expect(sessionStore.snapshot, isNull);
  });

  testWidgets('本次 app 内手动播放的普通队列进入仿汽水 tab 保持只换皮不打断', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    addTearDown(store.dispose);
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final manual = [
      for (var i = 1; i <= 20; i += 1)
        MusicTrack(
          title: '手动$i',
          location: DownloadLocation.file('/manual/$i.m4a'),
          source: '本地音乐',
          filePath: '/manual/$i.m4a',
        ),
    ];
    await session.playQueue(manual, startIndex: 0);
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      localSource: LocalMusicFeedSource(
        loadLocal: () async => const [],
        loadDownloaded: () async => const [],
      ),
    );
    addTearDown(controller.dispose);

    await _pumpStage(tester, session: session, controller: controller);
    expect(session.queue, hasLength(20));
    expect(session.currentTrack?.title, '手动1');
    expect(session.isFeedQueue, isFalse);
    expect(controller.active, isFalse);
  });
}
