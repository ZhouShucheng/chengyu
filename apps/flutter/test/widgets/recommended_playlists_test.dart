import 'package:chengyu_app/capabilities/music_feed/music_feed_playlists.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/features/music/pages/recommended_playlists_page.dart';
import 'package:chengyu_app/features/music/session/music_playlists_controller.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/widgets/music_hero_tags.dart';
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

Future<void> _pump(
  WidgetTester tester,
  RecommendedPlaylistsPage page, {
  bool reduceMotion = true,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: reduceMotion,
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
    expect(find.byKey(const ValueKey('pixel-empty-visual')), findsNothing);
  });

  testWidgets('推荐歌单页：固定顶栏不随内容滚动，底部查看更多追加并显示没有更多', (tester) async {
    final session = _session();
    final controller = MusicRecommendedPlaylistsController(
      tabStore: MemoryMusicPlaylistsTabStore('soda'),
      playlistFetcher: (sourceId, {offset = 0, limit = 20}) async {
        if (offset == 0) {
          return MusicFeedPlaylistPage(
            items: [
              for (var i = 1; i <= 8; i += 1)
                _playlist('s$i', '歌单$i', trackCount: i),
            ],
            hasMore: true,
            nextOffset: 8,
          );
        }
        return MusicFeedPlaylistPage(
          items: [_playlist('s9', '追加歌单九', trackCount: 9)],
          nextOffset: 9,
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

    final titleBefore = tester.getTopLeft(find.text('推荐歌单'));
    final tabs = find.byKey(const ValueKey('music-playlists-tabs'));
    final tabsBefore = tester.getTopLeft(tabs);
    final content = find.byKey(const ValueKey('music-playlists-content'));
    expect(content, findsOneWidget);
    await tester.drag(content, const Offset(0, -400));
    await tester.pumpAndSettle();

    // 顶部标题、搜索行与平台 tab 仍固定在原位且可点击。
    expect(tester.getTopLeft(find.text('推荐歌单')), titleBefore);
    expect(tester.getTopLeft(tabs), tabsBefore);
    expect(
      find.byKey(const ValueKey('music-playlists-tab-soda')).hitTestable(),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('music-playlists-search-field')).hitTestable(),
      findsOneWidget,
    );

    final loadMore = find.byKey(const ValueKey('music-playlists-load-more'));
    await tester.ensureVisible(loadMore);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('推荐歌单')), titleBefore);
    await tester.tap(loadMore);
    await tester.pumpAndSettle();

    expect(find.text('追加歌单九'), findsOneWidget);
    await tester.dragUntilVisible(
      find.byKey(const ValueKey('music-playlists-no-more')),
      content,
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    expect(find.text('没有更多歌单了'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('music-playlists-load-more')),
      findsNothing,
    );
  });

  testWidgets('推荐歌单页：搜索按钮 / 回车、空关键词提示、清除恢复推荐、每 tab 独立搜索', (tester) async {
    final session = _session();
    final searchCalls = <String>[];
    final controller = MusicRecommendedPlaylistsController(
      tabStore: MemoryMusicPlaylistsTabStore('soda'),
      playlistFetcher: (sourceId, {offset = 0, limit = 20}) async =>
          MusicFeedPlaylistPage(
            items: [_playlist('$sourceId-rec', '$sourceId 推荐歌单')],
            nextOffset: 1,
          ),
      searchFetcher: (sourceId, query, {offset = 0, limit = 20, cursor}) async {
        searchCalls.add('$sourceId:$query:$offset');
        return MusicFeedPlaylistPage(
          items: [
            _playlist('$sourceId-search-1', '$sourceId 搜索一 $query'),
            _playlist('$sourceId-search-2', '$sourceId 搜索二 $query'),
          ],
          hasMore: true,
          nextOffset: 2,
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

    final field = find.descendant(
      of: find.byKey(const ValueKey('music-playlists-search-field')),
      matching: find.byType(TextField),
    );
    expect(find.text('soda 推荐歌单'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('music-playlists-change-batch')),
      findsOneWidget,
    );

    // 空关键词只提示，不改动当前推荐列表。
    await tester.tap(
      find.byKey(const ValueKey('music-playlists-search-button')),
    );
    await tester.pump();
    expect(find.text('请输入搜索关键词'), findsOneWidget);
    expect(find.text('soda 推荐歌单'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));

    // 回车触发搜索：展示搜索结果，隐藏换一批。
    await tester.enterText(field, '周杰伦');
    await tester.pump();
    expect(
      find.byKey(const ValueKey('music-playlists-search-clear')),
      findsOneWidget,
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('soda 搜索一 周杰伦'), findsOneWidget);
    expect(find.text('soda 推荐歌单'), findsNothing);
    expect(
      find.byKey(const ValueKey('music-playlists-change-batch')),
      findsNothing,
    );
    expect(searchCalls, ['soda:周杰伦:0']);

    // 切到 QQ：搜索框反映该 tab 自己的状态，不自动发搜索请求。
    await tester.tap(find.text('QQ 音乐'));
    await tester.pumpAndSettle();
    expect(find.text('qq 推荐歌单'), findsOneWidget);
    expect(find.text('soda 搜索一 周杰伦'), findsNothing);
    PixelTextField qqField = tester.widget<PixelTextField>(
      find.byKey(const ValueKey('music-playlists-search-field')),
    );
    expect(qqField.controller.text, isEmpty);
    expect(
      find.byKey(const ValueKey('music-playlists-change-batch')),
      findsOneWidget,
    );
    expect(searchCalls.length, 1);

    // 在 QQ 搜索后切回汽水，两边各自保留搜索结果与关键词。
    await tester.enterText(field, '林俊杰');
    await tester.tap(
      find.byKey(const ValueKey('music-playlists-search-button')),
    );
    await tester.pumpAndSettle();
    expect(find.text('qq 搜索一 林俊杰'), findsOneWidget);
    expect(searchCalls, ['soda:周杰伦:0', 'qq:林俊杰:0']);

    await tester.tap(find.text('汽水音乐'));
    await tester.pumpAndSettle();
    expect(find.text('soda 搜索一 周杰伦'), findsOneWidget);
    PixelTextField sodaField = tester.widget<PixelTextField>(
      find.byKey(const ValueKey('music-playlists-search-field')),
    );
    expect(sodaField.controller.text, '周杰伦');
    expect(
      find.byKey(const ValueKey('music-playlists-change-batch')),
      findsNothing,
    );

    await tester.tap(find.text('QQ 音乐'));
    await tester.pumpAndSettle();
    expect(find.text('qq 搜索一 林俊杰'), findsOneWidget);
    expect(searchCalls.length, 2);

    // 清除搜索回到推荐列表，恢复换一批，不重发请求。
    await tester.tap(
      find.byKey(const ValueKey('music-playlists-search-clear')),
    );
    await tester.pumpAndSettle();
    expect(find.text('qq 推荐歌单'), findsOneWidget);
    expect(find.text('qq 搜索一 林俊杰'), findsNothing);
    qqField = tester.widget<PixelTextField>(
      find.byKey(const ValueKey('music-playlists-search-field')),
    );
    expect(qqField.controller.text, isEmpty);
    expect(
      find.byKey(const ValueKey('music-playlists-change-batch')),
      findsOneWidget,
    );
    expect(searchCalls.length, 2);
  });

  testWidgets('推荐歌单页：搜索失败重试、无结果空态与搜索结果查看更多', (tester) async {
    final session = _session();
    var failSearch = true;
    final searchRequests = <String>[];
    final controller = MusicRecommendedPlaylistsController(
      tabStore: MemoryMusicPlaylistsTabStore('soda'),
      playlistFetcher: (sourceId, {offset = 0, limit = 20}) async =>
          MusicFeedPlaylistPage(
            items: [_playlist('rec', '初始歌单')],
            nextOffset: 1,
          ),
      searchFetcher: (sourceId, query, {offset = 0, limit = 20, cursor}) async {
        searchRequests.add('$query@$offset@${cursor ?? ''}');
        if (query == '错误' && failSearch) {
          throw const MusicFeedException('UPSTREAM', '搜索暂时不可用');
        }
        if (query == '没有') {
          return const MusicFeedPlaylistPage(items: []);
        }
        if (offset == 0) {
          return MusicFeedPlaylistPage(
            items: [
              _playlist('$query-1', '$query结果一'),
              _playlist('$query-2', '$query结果二'),
            ],
            hasMore: true,
            nextOffset: 2,
            nextCursor: '$query-next',
          );
        }
        return MusicFeedPlaylistPage(
          items: [_playlist('$query-3', '$query结果三')],
          nextOffset: 3,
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

    final field = find.descendant(
      of: find.byKey(const ValueKey('music-playlists-search-field')),
      matching: find.byType(TextField),
    );
    final searchButton = find.byKey(
      const ValueKey('music-playlists-search-button'),
    );

    await tester.enterText(field, '错误');
    await tester.tap(searchButton);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('music-playlists-error')), findsOneWidget);
    expect(find.text('搜索暂时不可用'), findsOneWidget);
    PixelTextField errorField = tester.widget<PixelTextField>(
      find.byKey(const ValueKey('music-playlists-search-field')),
    );
    expect(errorField.controller.text, '错误');
    expect(find.text('初始歌单'), findsNothing);

    failSearch = false;
    await tester.tap(find.byKey(const ValueKey('music-playlists-retry')));
    await tester.pumpAndSettle();
    expect(find.text('错误结果一'), findsOneWidget);
    expect(find.text('错误结果二'), findsOneWidget);

    await tester.enterText(field, '没有');
    await tester.tap(searchButton);
    await tester.pumpAndSettle();
    expect(find.text('没有找到相关歌单'), findsOneWidget);
    expect(find.text('错误结果一'), findsNothing);

    await tester.enterText(field, '分页');
    await tester.tap(searchButton);
    await tester.pumpAndSettle();
    expect(find.text('分页结果一'), findsOneWidget);
    final loadMore = find.byKey(const ValueKey('music-playlists-load-more'));
    await tester.ensureVisible(loadMore);
    await tester.pumpAndSettle();
    await tester.tap(loadMore);
    await tester.pumpAndSettle();
    expect(find.text('分页结果三'), findsOneWidget);
    expect(find.text('没有更多歌单了'), findsOneWidget);
    expect(searchRequests, contains('分页@2@分页-next'));
  });

  testWidgets('推荐歌单页：恢复上次 YouTube tab 时滚进视野，滑回左侧可切汽水', (tester) async {
    final session = _session();
    final controller = MusicRecommendedPlaylistsController(
      tabStore: MemoryMusicPlaylistsTabStore('youtube'),
      playlistFetcher: (sourceId, {offset = 0, limit = 20}) async =>
          MusicFeedPlaylistPage(
            items: [_playlist('$sourceId-1', '$sourceId 歌单')],
            nextOffset: 1,
          ),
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

    // 平台列表比一屏宽，上次的 YouTube 会自动滚到可见位置。
    expect(
      find.byKey(const ValueKey('music-playlists-tab-youtube')).hitTestable(),
      findsOneWidget,
    );
    expect(find.text('youtube 歌单'), findsOneWidget);

    // 往左滑回开头，汽水 tab 重新可见并可点。
    final tabs = find.byKey(const ValueKey('music-playlists-tabs'));
    await tester.drag(tabs, const Offset(320, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('music-playlists-tab-soda')));
    await tester.pumpAndSettle();
    expect(find.text('soda 歌单'), findsOneWidget);
  });
  testWidgets('推荐歌单内嵌模式去掉标题与返回键，保留搜索、平台标签与换一批', (tester) async {
    final session = _session();
    final controller = _controller(
      pages: {
        'soda': [_playlist('s1', '汽水歌单一', trackCount: 3)],
      },
    );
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
              home: Scaffold(
                body: RecommendedPlaylistsPage(
                  session: session,
                  controller: controller,
                  embedded: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PixelPageHeader), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is PixelIconButton && widget.label == '返回',
      ),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('music-playlists-search-field')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('music-playlists-tabs')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('music-playlists-change-batch')),
      findsOneWidget,
    );
    expect(find.text('汽水歌单一'), findsOneWidget);
  });

  testWidgets('推荐歌单卡片首屏按索引错峰，前 8 项外直接显示', (tester) async {
    final session = _session();
    final controller = _controller(
      pages: {
        'soda': [for (var i = 1; i <= 10; i += 1) _playlist('s$i', '歌单$i')],
      },
    );
    await _pump(
      tester,
      RecommendedPlaylistsPage(session: session, controller: controller),
      reduceMotion: false,
    );

    final reveals = find.byType(PixelListReveal);
    expect(reveals, findsNWidgets(10));
    expect(tester.widget<PixelListReveal>(reveals.at(0)).index, 0);
    expect(tester.widget<PixelListReveal>(reveals.at(7)).index, 7);
    expect(tester.widget<PixelListReveal>(reveals.at(8)).index, 8);
    expect(
      find.descendant(of: reveals.at(0), matching: find.byType(SizeTransition)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: reveals.at(7), matching: find.byType(SizeTransition)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: reveals.at(8), matching: find.byType(SizeTransition)),
      findsNothing,
    );
  });

  testWidgets('推荐歌单封面与详情页共享 Hero tag，返回复位', (tester) async {
    final session = _session();
    final controller = MusicRecommendedPlaylistsController(
      tabStore: MemoryMusicPlaylistsTabStore('soda'),
      playlistFetcher: (sourceId, {offset = 0, limit = 20}) async =>
          const MusicFeedPlaylistPage(
            items: [
              MusicFeedPlaylist(
                id: 's1',
                title: '带封面的歌单',
                coverUrl: 'https://example.com/cover.png',
                trackCount: 3,
              ),
            ],
            nextOffset: 1,
          ),
      tracksFetcher:
          (sourceId, playlistId, {offset = 0, limit = 100, cursor}) async =>
              const MusicFeedPlaylistTrackPage(
                items: [MusicFeedItem(id: 's1-1', title: '第一首', artist: '歌手')],
                playlist: MusicFeedPlaylist(
                  id: 's1',
                  title: '带封面的歌单',
                  coverUrl: 'https://example.com/other-cover.png',
                  trackCount: 3,
                ),
              ),
    );
    addTearDown(controller.dispose);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: false,
        child: AppThemeScope(
          theme: defaultTheme,
          child: AppUiScope(
            slots: AppUiSlots.empty,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: RecommendedPlaylistsPage(
                session: session,
                controller: controller,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tag = musicPlaylistCoverTag('soda', 's1');
    final sourceHeroes = tester.widgetList<Hero>(find.byType(Hero));
    expect(sourceHeroes, hasLength(1));
    expect(sourceHeroes.single.tag, tag);
    final sourceThumb = tester.widget<PixelSharedThumb>(
      find.byType(PixelSharedThumb),
    );
    final sourceProvider = tester
        .widget<Image>(
          find.descendant(
            of: find.byType(PixelSharedThumb),
            matching: find.byType(Image),
          ),
        )
        .image;
    expect(
      sourceThumb.cacheWidth,
      musicHeroCoverCacheWidth(tester.element(find.byType(PixelSharedThumb))),
    );

    await tester.tap(find.byKey(const ValueKey('music-playlist-card-s1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.takeException(), isNull);
    expect(
      tester.widgetList<Hero>(find.byType(Hero)).map((hero) => hero.tag),
      everyElement(tag),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('music-playlist-play-all')),
      findsOneWidget,
    );
    // 详情加载返回的元数据带不同封面时也不得替换飞行用的原封面，且两端
    // 解码宽度 / ImageProvider 完全相同，Hero shuttle 直接命中已加载缓存。
    final detailThumb = tester.widget<PixelSharedThumb>(
      find.byType(PixelSharedThumb),
    );
    expect(detailThumb.url, sourceThumb.url);
    expect(detailThumb.cacheWidth, sourceThumb.cacheWidth);
    expect(
      tester
          .widget<Image>(
            find.descendant(
              of: find.byType(PixelSharedThumb),
              matching: find.byType(Image),
            ),
          )
          .image,
      sourceProvider,
    );

    Navigator.of(
      tester.element(find.byKey(const ValueKey('music-playlist-play-all'))),
    ).pop();
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('music-playlist-card-s1')),
      findsOneWidget,
    );
  });

  testWidgets('推荐歌单详情为空时显示音乐空状态唱片声波', (tester) async {
    final session = _session();
    final controller = MusicRecommendedPlaylistsController(
      tabStore: MemoryMusicPlaylistsTabStore('soda'),
      playlistFetcher: (sourceId, {offset = 0, limit = 20}) async =>
          MusicFeedPlaylistPage(
            items: [_playlist('s1', '空歌单', trackCount: 0)],
            nextOffset: 1,
          ),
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
    await tester.tap(find.byKey(const ValueKey('music-playlist-card-s1')));
    await tester.pumpAndSettle();
    expect(find.text('这个歌单暂时没有歌曲。'), findsOneWidget);
    expect(find.byKey(const ValueKey('pixel-empty-visual')), findsOneWidget);
    final empty = tester.widget<PixelEmptyState>(find.byType(PixelEmptyState));
    expect(empty.motionTarget?.anchorId, MotionAnchorIds.musicEmpty);
  });
}
