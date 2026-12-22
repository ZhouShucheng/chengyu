import 'package:chengyu_app/capabilities/music_feed/music_feed_playlists.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/features/music/pages/recommended_playlists_page.dart';
import 'package:chengyu_app/features/music/session/music_playlists_controller.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/ui/ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_music_playback.dart';

MusicFeedPlaylist _playlist(
  String id,
  String title, {
  int? trackCount,
  int? playCount,
}) => MusicFeedPlaylist(
  id: id,
  title: title,
  trackCount: trackCount,
  playCount: playCount,
);

MusicFeedItem _item(String id, String title) =>
    MusicFeedItem(id: id, title: title, artist: '歌手$id', source: '汽水音乐');

MusicPlaybackSession _session() {
  final session = MusicPlaybackSession(
    engine: FakeMusicPlaybackEngine(),
    progressStore: MemoryMusicProgressStore(),
    sessionStore: MemoryMusicSessionStore(),
  );
  addTearDown(session.dispose);
  return session;
}

MusicRecommendedPlaylistsController _controller({
  bool failSoda = false,
  Map<String, List<MusicFeedPlaylist>>? pages,
}) {
  final controller = MusicRecommendedPlaylistsController(
    tabStore: MemoryMusicPlaylistsTabStore('soda'),
    playlistFetcher: (sourceId, {offset = 0, limit = 20}) async {
      if (failSoda && sourceId == 'soda') {
        throw const MusicFeedException('UPSTREAM', '汽水音乐暂时不可用');
      }
      final items = pages?[sourceId] ?? const <MusicFeedPlaylist>[];
      return MusicFeedPlaylistPage(items: items, nextOffset: items.length);
    },
    tracksFetcher:
        (sourceId, playlistId, {offset = 0, limit = 100, cursor}) async {
          if (offset == 0) {
            return MusicFeedPlaylistTrackPage(
              items: [
                _item('$playlistId-1', '第一首'),
                _item('$playlistId-2', '第二首'),
              ],
              hasMore: true,
              nextOffset: 2,
              playlist: _playlist(playlistId, '汽水歌单一', trackCount: 3),
            );
          }
          return MusicFeedPlaylistTrackPage(
            items: [_item('$playlistId-3', '第三首')],
            hasMore: false,
            nextOffset: 3,
          );
        },
  );
  addTearDown(controller.dispose);
  return controller;
}

Future<void> _pump(WidgetTester tester, RecommendedPlaylistsPage page) async {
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
          child: MaterialApp(debugShowCheckedModeBanner: false, home: page),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('推荐歌单页：平台 tab、打开歌单、播放全部、加载更多与下一首播放', (tester) async {
    final session = _session();
    final controller = _controller(
      pages: {
        'soda': [
          _playlist('s1', '汽水歌单一', trackCount: 3),
          _playlist('s2', '汽水歌单二'),
        ],
        'qq': [_playlist('q1', 'QQ 歌单一')],
        'netease': [_playlist('n1', '云村歌单一', playCount: 12345)],
      },
    );
    await _pump(
      tester,
      RecommendedPlaylistsPage(session: session, controller: controller),
    );

    expect(find.text('推荐歌单'), findsOneWidget);
    expect(find.text('汽水歌单一'), findsOneWidget);
    expect(find.text('3 首'), findsOneWidget);

    // 切到 QQ 音乐 tab：只显示该平台的推荐歌单。
    await tester.tap(find.text('QQ 音乐'));
    await tester.pumpAndSettle();
    expect(find.text('QQ 歌单一'), findsOneWidget);
    expect(find.text('汽水歌单一'), findsNothing);

    // 切到网易云：卡片显示播放量。
    await tester.tap(find.text('网易云音乐'));
    await tester.pumpAndSettle();
    expect(find.text('云村歌单一'), findsOneWidget);
    expect(find.text('1.2 万次播放'), findsOneWidget);

    // 回到汽水音乐并打开歌单详情。
    await tester.tap(find.text('汽水音乐'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('music-playlist-card-s1')));
    await tester.pumpAndSettle();
    expect(find.text('第一首'), findsOneWidget);
    expect(find.text('第二首'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('music-playlist-play-all')),
      findsOneWidget,
    );

    // 加载更多追加第三首。
    await tester.tap(find.byKey(const ValueKey('music-playlist-load-more')));
    await tester.pumpAndSettle();
    expect(find.text('第三首'), findsOneWidget);

    // 播放全部：整张歌单进入队列。
    await tester.tap(find.byKey(const ValueKey('music-playlist-play-all')));
    await tester.pump();
    expect(session.queue.length, 3);
    expect(session.currentTrack?.title, '第一首');

    // 曲目行「更多」只有下一首播放；已在队列里的歌移到下一位。
    await tester.tap(find.byKey(const ValueKey('music-playlist-more-2')));
    await tester.pumpAndSettle();
    expect(find.text('下一首播放'), findsOneWidget);
    await tester.tap(find.text('下一首播放'));
    await tester.pumpAndSettle();
    expect(session.queue.length, 3);
    expect(session.queue[1].title, '第三首');
  });

  testWidgets('推荐歌单页：加载失败显示错误与重试', (tester) async {
    final session = _session();
    final controller = _controller(failSoda: true);
    await _pump(
      tester,
      RecommendedPlaylistsPage(session: session, controller: controller),
    );

    expect(find.byKey(const ValueKey('music-playlists-error')), findsOneWidget);
    expect(find.text('汽水音乐暂时不可用'), findsOneWidget);
    expect(find.byKey(const ValueKey('music-playlists-retry')), findsOneWidget);
  });
}
