import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/features/music/player/music_player_stage.dart';
import 'package:chengyu_app/features/music/session/music_player_mode.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recent_store.dart';
import 'package:chengyu_app/features/music/session/music_recommendation_controller.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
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
    snapshotEnabled: false,
  );
  addTearDown(session.dispose);
  return session;
}

Future<MediaSettingsStore> _sodaStore() async {
  final store = MediaSettingsStore(
    sink: MemoryMediaSettingsSink(),
    vault: MemoryCredentialVault(),
  );
  await store.init();
  await store.setMusicFeedSource('soda');
  addTearDown(store.dispose);
  return store;
}

FakeMusicFeedTransport _sodaLyricsTransport() =>
    FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/h5/seo_track')) {
        final id = uri.queryParameters['track_id'];
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture(
            id == '1001' ? 'seo_track_lyrics.json' : 'seo_track_preview.json',
          ),
        );
      }
      if (uri.path.contains('/charts/')) {
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('chart.json'),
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

Future<void> _pumpStage(
  WidgetTester tester, {
  required MusicPlaybackSession session,
  required MusicRecommendationController controller,
  bool reduceMotion = true,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final mode = _sodaMode();
  addTearDown(mode.dispose);
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: reduceMotion,
      child: AppThemeScope(
        theme: defaultTheme,
        child: AppUiScope(
          slots: AppUiSlots.empty,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              body: MusicPlayerStage(
                session: session,
                modeController: mode,
                embedded: true,
                active: true,
                onCollapse: () {},
                onOpenLibrary: () {},
                onOpenLocal: () {},
                onOpenDownloaded: () {},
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
  testWidgets('汽水推荐曲目在歌名上方显示两行歌词，点按打开全屏歌词并可跳转 / 关闭 / 返回', (tester) async {
    final store = await _sodaStore();
    final transport = _sodaLyricsTransport();
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 3),
    );
    final session = _session(engine);
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: (descriptor, settings) =>
          SodaMusicFeedSource(transport: transport),
    );
    addTearDown(controller.dispose);

    await _pumpStage(tester, session: session, controller: controller);
    expect(session.currentTrack?.remote?.id, '1001');
    expect(find.text('第一句歌词'), findsOneWidget);
    expect(find.text('第二句歌词'), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-lyric-open')), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-queue-info')), findsNothing);
    expect(find.textContaining('推荐 1'), findsNothing);

    // 歌词使用独立样式：当前行中等字重、下一句常规字重，均不与歌名一样粗；
    // 两行左对齐且与歌名共用同一左边距，背后有局部磨砂层。
    final currentLine = tester.widget<Text>(
      find.byKey(const ValueKey('soda-lyric-row-0')),
    );
    final nextLine = tester.widget<Text>(
      find.byKey(const ValueKey('soda-lyric-row-1')),
    );
    final title = tester.widget<Text>(find.byKey(const ValueKey('soda-title')));
    expect(title.style?.fontWeight, FontWeight.w700);
    expect(currentLine.style?.fontWeight, FontWeight.w500);
    expect(nextLine.style?.fontWeight, FontWeight.w400);
    expect(
      currentLine.style?.fontSize,
      greaterThan(nextLine.style?.fontSize ?? 0),
    );
    expect(
      nextLine.style?.fontSize,
      greaterThan(defaultTheme.tokens.type.body.fontSize ?? 0),
    );
    expect(currentLine.style?.color, isNot(nextLine.style?.color));
    expect(currentLine.textAlign, TextAlign.left);
    expect(nextLine.textAlign, TextAlign.left);
    expect(
      tester.getRect(find.byKey(const ValueKey('soda-lyric-row-0'))).left,
      closeTo(
        tester.getRect(find.byKey(const ValueKey('soda-title'))).left,
        0.1,
      ),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('soda-lyric-row-1'))).left,
      closeTo(
        tester.getRect(find.byKey(const ValueKey('soda-title'))).left,
        0.1,
      ),
    );
    expect(find.byKey(const ValueKey('soda-lyric-frost')), findsOneWidget);
    expect(
      tester.getRect(find.byKey(const ValueKey('soda-lyric-open'))).bottom,
      lessThanOrEqualTo(
        tester.getRect(find.byKey(const ValueKey('soda-title'))).top,
      ),
    );

    final remote =
        engine.remoteOpened['https://cdn.example.com/full/1001.m4a']!;
    remote.setPosition(const Duration(milliseconds: 2500));
    await tester.pump();
    expect(find.text('第二句歌词'), findsOneWidget);
    expect(find.text('第三句歌词'), findsOneWidget);
    expect(find.text('第一句歌词'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('soda-lyric-open')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-lyrics-overlay')), findsOneWidget);
    expect(find.text('歌词'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('soda-lyrics-track-title')),
      findsOneWidget,
    );
    expect(find.text('第四句歌词'), findsOneWidget);
    final firstStyle = tester.widget<Text>(
      find.byKey(const ValueKey('soda-lyric-0')),
    );
    final activeStyle = tester.widget<Text>(
      find.byKey(const ValueKey('soda-lyric-1')),
    );
    expect(activeStyle.style?.color, isNot(firstStyle.style?.color));
    expect(activeStyle.style?.fontSize, isNot(firstStyle.style?.fontSize));

    await tester.tap(find.byKey(const ValueKey('soda-lyric-tap-2')));
    await tester.pump();
    expect(remote.seeks, contains(const Duration(seconds: 4)));

    await tester.tap(find.byKey(const ValueKey('soda-lyrics-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-lyrics-overlay')), findsNothing);
    expect(find.text('第三句歌词'), findsOneWidget);
    expect(find.text('第四句歌词'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('soda-lyric-open')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-lyrics-overlay')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-lyrics-overlay')), findsNothing);

    for (final request in transport.requests) {
      for (final key in request.headers.keys) {
        expect(key.toLowerCase(), isNot('cookie'));
        expect(key.toLowerCase(), isNot('authorization'));
      }
    }
  });

  testWidgets('汽水曲目没有歌词时显示暂无歌词，不显示歌词打开入口', (tester) async {
    final store = await _sodaStore();
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/h5/seo_track')) {
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('seo_track_full.json'),
        );
      }
      if (uri.path.contains('/charts/')) {
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('chart.json'),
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
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 3),
    );
    final session = _session(engine);
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: (descriptor, settings) =>
          SodaMusicFeedSource(transport: transport),
    );
    addTearDown(controller.dispose);

    await _pumpStage(tester, session: session, controller: controller);
    expect(find.text('暂无歌词'), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-lyric-open')), findsNothing);
    final emptyText = tester.widget<Text>(find.text('暂无歌词'));
    expect(emptyText.textAlign, TextAlign.left);
    expect(
      tester.getRect(find.text('暂无歌词')).left,
      closeTo(
        tester.getRect(find.byKey(const ValueKey('soda-title'))).left,
        0.1,
      ),
    );
  });

  testWidgets('歌词加载中显示占位，失败后点按重试可恢复并打开歌词面板', (tester) async {
    final store = await _sodaStore();
    final gate = Completer<MusicFeedLyrics?>();
    final source = _FakeLyricsSource(gate: gate);
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 3),
    );
    final session = _session(engine);
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: (descriptor, settings) => source,
    );
    addTearDown(controller.dispose);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final mode = _sodaMode();
    addTearDown(mode.dispose);
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: AppUiScope(
            slots: AppUiSlots.empty,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: Scaffold(
                body: MusicPlayerStage(
                  session: session,
                  modeController: mode,
                  embedded: true,
                  active: true,
                  onCollapse: () {},
                  onOpenLibrary: () {},
                  recommendations: controller,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(session.currentTrack?.remote?.id, 't1');
    expect(find.text('歌词加载中…'), findsOneWidget);
    expect(tester.widget<Text>(find.text('歌词加载中…')).textAlign, TextAlign.left);

    gate.completeError(const MusicFeedException('UPSTREAM', '歌词暂时不可用'));
    await tester.pumpAndSettle();
    expect(find.text('歌词加载失败，点按重试'), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-lyric-retry')), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('歌词加载失败，点按重试')).textAlign,
      TextAlign.left,
    );
    expect(
      tester.getRect(find.text('歌词加载失败，点按重试')).left,
      closeTo(
        tester.getRect(find.byKey(const ValueKey('soda-title'))).left,
        0.1,
      ),
    );

    source.nextLyrics = const MusicFeedLyrics(
      type: 'krc',
      lines: [MusicFeedLyricLine(start: Duration.zero, text: '重试后的歌词')],
    );
    await tester.tap(find.byKey(const ValueKey('soda-lyric-retry')));
    await tester.pumpAndSettle();
    expect(find.text('重试后的歌词'), findsOneWidget);
    expect(find.byKey(const ValueKey('soda-lyric-open')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('soda-lyric-open')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('soda-lyrics-overlay')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('soda-lyrics-overlay')),
        matching: find.text('重试后的歌词'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('歌词面板打开后自动滚动到当前行，播放推进时继续跟随', (tester) async {
    final store = await _sodaStore();
    final lines = [
      for (var i = 0; i < 24; i += 1)
        MusicFeedLyricLine(
          start: Duration(seconds: i * 10),
          text: '第${i + 1}行歌词',
        ),
    ];
    final source = _FakeLyricsSource(
      nextLyrics: MusicFeedLyrics(type: 'krc', lines: lines),
    );
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 5),
    );
    final session = _session(engine);
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: (descriptor, settings) => source,
    );
    addTearDown(controller.dispose);
    await _pumpStage(tester, session: session, controller: controller);
    final remote = engine.remoteOpened['https://cdn.example.com/t1.m4a']!;
    remote.setPosition(const Duration(seconds: 200));
    await tester.pump();
    expect(find.text('第21行歌词'), findsOneWidget);
    expect(find.text('第22行歌词'), findsOneWidget);
    expect(find.text('第20行歌词'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('soda-lyric-open')));
    await tester.pumpAndSettle();
    final line20 = tester.getRect(find.byKey(const ValueKey('soda-lyric-20')));
    expect(line20.top, greaterThanOrEqualTo(0));
    expect(line20.bottom, lessThanOrEqualTo(844));

    remote.setPosition(const Duration(seconds: 230));
    await tester.pumpAndSettle();
    final line23 = tester.getRect(find.byKey(const ValueKey('soda-lyric-23')));
    expect(line23.top, greaterThanOrEqualTo(0));
    expect(line23.bottom, lessThanOrEqualTo(844));
  });

  testWidgets('播放推进时两行歌词向上滚动过渡，结束后下一句成为当前行', (tester) async {
    final store = await _sodaStore();
    final source = _FakeLyricsSource(
      nextLyrics: const MusicFeedLyrics(
        type: 'krc',
        lines: [
          MusicFeedLyricLine(start: Duration.zero, text: '第一句'),
          MusicFeedLyricLine(start: Duration(seconds: 1), text: '第二句'),
          MusicFeedLyricLine(start: Duration(seconds: 2), text: '第三句'),
        ],
      ),
    );
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 3),
    );
    final session = _session(engine);
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: (descriptor, settings) => source,
    );
    addTearDown(controller.dispose);
    await _pumpStage(
      tester,
      session: session,
      controller: controller,
      reduceMotion: false,
    );
    final stripTop = tester
        .getRect(find.byKey(const ValueKey('soda-lyric-open')))
        .top;
    final firstBefore = tester
        .getRect(find.byKey(const ValueKey('soda-lyric-row-0')))
        .top;
    final secondBefore = tester
        .getRect(find.byKey(const ValueKey('soda-lyric-row-1')))
        .top;

    final remote = engine.remoteOpened['https://cdn.example.com/t1.m4a']!;
    remote.setPosition(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final secondMid = tester
        .getRect(find.byKey(const ValueKey('soda-lyric-row-1')))
        .top;
    expect(secondMid, lessThan(secondBefore));
    expect(secondMid, greaterThanOrEqualTo(stripTop));

    await tester.pumpAndSettle();
    expect(find.text('第一句'), findsNothing);
    expect(find.text('第二句'), findsOneWidget);
    expect(find.text('第三句'), findsOneWidget);
    expect(
      tester.getRect(find.byKey(const ValueKey('soda-lyric-row-1'))).top,
      closeTo(firstBefore, 0.1),
    );
  });

  testWidgets('本地 / 自定义音源不显示歌词区域', (tester) async {
    final store = await configuredFeedStore();
    addTearDown(store.dispose);
    final transport = FakeMusicFeedTransport(
      (_) => fakeFeedJson({
        'items': [fakeFeedItemJson('c1', title: '自定义歌曲')],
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
    expect(session.currentTrack?.remote?.id, 'c1');
    expect(find.byKey(const ValueKey('soda-lyric-line')), findsNothing);
    expect(find.byKey(const ValueKey('soda-lyric-open')), findsNothing);
  });
}

class _FakeLyricsSource implements MusicFeedSource, MusicFeedLyricsSource {
  _FakeLyricsSource({this.gate, this.nextLyrics});

  final Completer<MusicFeedLyrics?>? gate;
  MusicFeedLyrics? nextLyrics;
  int calls = 0;

  @override
  MusicFeedSourceInfo get info => const MusicFeedSourceInfo(
    id: 'soda',
    name: '汽水音乐',
    description: '测试',
    supportsLyrics: true,
  );

  @override
  Future<MusicFeedPage> fetchRecommendations(MusicFeedQuery query) async =>
      const MusicFeedPage(
        items: [
          MusicFeedItem(
            id: 't1',
            title: '测试歌曲',
            artist: '测试歌手',
            duration: Duration(minutes: 2),
            streamUrl: 'https://cdn.example.com/t1.m4a',
            source: '汽水音乐',
          ),
        ],
        nextCursor: null,
        hasMore: false,
      );

  @override
  Future<MusicFeedPlayback> resolvePlayback(String trackId) async =>
      const MusicFeedPlayback(streamUrl: 'https://cdn.example.com/t1.m4a');

  @override
  Future<MusicFeedLyrics?> fetchLyrics(String trackId) async {
    calls += 1;
    final pending = gate;
    if (calls == 1 && pending != null) return pending.future;
    return nextLyrics;
  }

  @override
  Future<void> close() async {}
}
