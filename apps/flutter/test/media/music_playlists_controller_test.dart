import 'package:chengyu_app/capabilities/music_feed/music_feed_playlists.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';
import 'package:chengyu_app/features/music/session/music_playlists_controller.dart';
import 'package:flutter_test/flutter_test.dart';

MusicFeedPlaylist _playlist(String id, {String? coverUrl, int? trackCount}) =>
    MusicFeedPlaylist(
      id: id,
      title: '歌单$id',
      coverUrl: coverUrl,
      trackCount: trackCount,
    );

Future<void> _drain() async {
  for (var i = 0; i < 40; i += 1) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('推荐歌单控制器：读取上次 tab、换一批替换列表、重复批次返回 false', () async {
    final store = MemoryMusicPlaylistsTabStore('qq');
    final requests = <String>[];
    var returnSame = false;
    final controller = MusicRecommendedPlaylistsController(
      pageSize: 20,
      tabStore: store,
      playlistFetcher: (sourceId, {offset = 0, limit = 20}) async {
        requests.add('$sourceId@$offset');
        if (sourceId == 'qq' && returnSame) {
          return MusicFeedPlaylistPage(
            items: [_playlist('qq-2-a'), _playlist('qq-2-b')],
            hasMore: true,
            nextOffset: 40,
          );
        }
        return MusicFeedPlaylistPage(
          items: [
            _playlist('$sourceId-$offset-a'),
            _playlist('$sourceId-$offset-b'),
          ],
          hasMore: true,
          nextOffset: offset + 2,
        );
      },
      tracksFetcher:
          (sourceId, playlistId, {offset = 0, limit = 100, cursor}) async =>
              MusicFeedPlaylistTrackPage(
                items: const [],
                playlist: _playlist(
                  playlistId,
                  coverUrl: 'https://cdn.example.com/$playlistId.jpg',
                  trackCount: 8,
                ),
              ),
    );
    addTearDown(controller.dispose);

    await controller.init();
    expect(controller.selected, 1);
    expect(controller.currentState.status, MusicPlaylistsStatus.ready);
    expect(controller.currentState.playlists.map((item) => item.id), [
      'qq-0-a',
      'qq-0-b',
    ]);
    expect(requests, ['qq@0']);

    // QQ 卡片后台补封面与歌曲数。
    await _drain();
    final backfilled = controller.currentState.playlists;
    expect(backfilled.first.coverUrl, 'https://cdn.example.com/qq-0-a.jpg');
    expect(backfilled.first.trackCount, 8);

    final changed = await controller.changeBatch();
    expect(changed, isTrue);
    expect(controller.currentState.playlists.map((item) => item.id), [
      'qq-2-a',
      'qq-2-b',
    ]);
    expect(requests.last, 'qq@2');

    returnSame = true;
    final repeated = await controller.changeBatch();
    expect(repeated, isFalse);
    expect(controller.currentState.playlists.map((item) => item.id), [
      'qq-2-a',
      'qq-2-b',
    ]);

    controller.selectTab(2);
    expect(controller.selected, 2);
    await _drain();
    expect(store.tab, 'netease');
    expect(controller.stateAt(2).status, MusicPlaylistsStatus.ready);
  });

  test('推荐歌单控制器：失败进入错误态，重试可恢复', () async {
    var fail = true;
    final controller = MusicRecommendedPlaylistsController(
      tabStore: MemoryMusicPlaylistsTabStore('soda'),
      playlistFetcher: (sourceId, {offset = 0, limit = 20}) async {
        if (fail) throw const MusicFeedException('UPSTREAM', '汽水音乐暂时不可用');
        return MusicFeedPlaylistPage(
          items: [_playlist('soda-1')],
          nextOffset: 1,
        );
      },
    );
    addTearDown(controller.dispose);

    await controller.init();
    expect(controller.currentState.status, MusicPlaylistsStatus.error);
    expect(controller.currentState.error, '汽水音乐暂时不可用');

    fail = false;
    await controller.load(0, force: true);
    expect(controller.currentState.status, MusicPlaylistsStatus.ready);
    expect(controller.currentState.playlists.single.id, 'soda-1');
  });

  test('QQ 歌单补封面：待补 id 固定分批，6 张卡片全部补齐', () async {
    final controller = MusicRecommendedPlaylistsController(
      tabStore: MemoryMusicPlaylistsTabStore('qq'),
      playlistFetcher: (sourceId, {offset = 0, limit = 20}) async =>
          MusicFeedPlaylistPage(
            items: [for (var i = 0; i < 6; i += 1) _playlist('qq-$i')],
            nextOffset: 6,
          ),
      tracksFetcher:
          (sourceId, playlistId, {offset = 0, limit = 100, cursor}) async =>
              MusicFeedPlaylistTrackPage(
                items: const [],
                playlist: _playlist(
                  playlistId,
                  coverUrl: 'https://cdn.example.com/$playlistId.jpg',
                  trackCount: 5,
                ),
              ),
    );
    addTearDown(controller.dispose);

    await controller.init();
    await _drain();
    final playlists = controller.currentState.playlists;
    expect(playlists.map((item) => item.id).toList(), [
      'qq-0',
      'qq-1',
      'qq-2',
      'qq-3',
      'qq-4',
      'qq-5',
    ]);
    for (var i = 0; i < 6; i += 1) {
      expect(playlists[i].coverUrl, 'https://cdn.example.com/qq-$i.jpg');
      expect(playlists[i].trackCount, 5);
    }
  });

  test('推荐歌单控制器：搜索按 tab 独立保留、清搜索恢复推荐、搜索翻页去重', () async {
    final searchCalls = <String>[];
    final controller = MusicRecommendedPlaylistsController(
      tabStore: MemoryMusicPlaylistsTabStore('soda'),
      playlistFetcher: (sourceId, {offset = 0, limit = 20}) async =>
          MusicFeedPlaylistPage(
            items: [_playlist('$sourceId-rec')],
            nextOffset: 1,
          ),
      searchFetcher: (sourceId, query, {offset = 0, limit = 20, cursor}) async {
        searchCalls.add('$sourceId:$query:$offset:${cursor ?? ''}');
        if (offset == 0) {
          return MusicFeedPlaylistPage(
            items: [
              _playlist('$sourceId-$query-a'),
              _playlist('$sourceId-$query-b'),
            ],
            hasMore: true,
            nextOffset: 2,
            nextCursor: 'cursor-2',
          );
        }
        return MusicFeedPlaylistPage(
          items: [
            _playlist('$sourceId-$query-b'),
            _playlist('$sourceId-$query-c'),
          ],
          nextOffset: 4,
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

    await controller.init();
    expect(controller.currentState.search.isActive, isFalse);
    await controller.search('jay');
    expect(controller.currentState.search.status, MusicPlaylistsStatus.ready);
    expect(controller.currentState.search.query, 'jay');
    expect(controller.currentState.search.playlists.map((item) => item.id), [
      'soda-jay-a',
      'soda-jay-b',
    ]);
    expect(controller.currentState.search.hasMore, isTrue);
    expect(controller.currentState.search.nextCursor, 'cursor-2');
    expect(controller.currentState.playlists.map((item) => item.id), [
      'soda-rec',
    ]);

    await controller.loadMore();
    expect(searchCalls.last, 'soda:jay:2:cursor-2');
    expect(controller.currentState.search.playlists.map((item) => item.id), [
      'soda-jay-a',
      'soda-jay-b',
      'soda-jay-c',
    ]);
    expect(controller.currentState.search.hasMore, isFalse);
    expect(controller.currentState.search.nextCursor, isNull);

    controller.selectTab(1);
    await _drain();
    expect(controller.currentState.search.isActive, isFalse);
    expect(controller.currentState.playlists.map((item) => item.id), [
      'qq-rec',
    ]);
    await controller.search('jay');
    expect(controller.currentState.search.playlists.map((item) => item.id), [
      'qq-jay-a',
      'qq-jay-b',
    ]);

    controller.selectTab(0);
    await _drain();
    expect(controller.currentState.search.isActive, isTrue);
    expect(controller.currentState.search.query, 'jay');
    expect(controller.currentState.search.playlists.map((item) => item.id), [
      'soda-jay-a',
      'soda-jay-b',
      'soda-jay-c',
    ]);

    controller.clearSearch();
    expect(controller.currentState.search.isActive, isFalse);
    expect(controller.currentState.search.status, MusicPlaylistsStatus.idle);
    expect(controller.currentState.playlists.map((item) => item.id), [
      'soda-rec',
    ]);

    controller.selectTab(1);
    expect(controller.currentState.search.query, 'jay');
    expect(controller.currentState.search.playlists.map((item) => item.id), [
      'qq-jay-a',
      'qq-jay-b',
    ]);
    controller.clearSearch();
    expect(controller.currentState.playlists.map((item) => item.id), [
      'qq-rec',
    ]);
  });

  test('推荐歌单控制器：搜索失败保留关键词与推荐状态，重试可恢复，空结果为空列表', () async {
    var mode = 'fail';
    final controller = MusicRecommendedPlaylistsController(
      tabStore: MemoryMusicPlaylistsTabStore('netease'),
      playlistFetcher: (sourceId, {offset = 0, limit = 20}) async =>
          MusicFeedPlaylistPage(
            items: [_playlist('netease-rec')],
            nextOffset: 1,
          ),
      searchFetcher: (sourceId, query, {offset = 0, limit = 20, cursor}) async {
        if (mode == 'fail') {
          throw const MusicFeedException('UPSTREAM', '搜索暂时不可用');
        }
        if (query == 'none') {
          return const MusicFeedPlaylistPage(items: []);
        }
        return MusicFeedPlaylistPage(
          items: [_playlist('found')],
          nextOffset: 1,
        );
      },
    );
    addTearDown(controller.dispose);

    await controller.init();
    expect(controller.currentState.playlists.single.id, 'netease-rec');

    await controller.search('bad');
    expect(controller.currentState.search.status, MusicPlaylistsStatus.error);
    expect(controller.currentState.search.query, 'bad');
    expect(controller.currentState.search.error, '搜索暂时不可用');
    expect(controller.currentState.playlists.single.id, 'netease-rec');

    mode = 'ok';
    await controller.search(controller.currentState.search.query);
    expect(controller.currentState.search.status, MusicPlaylistsStatus.ready);
    expect(controller.currentState.search.playlists.single.id, 'found');

    await controller.search('none');
    expect(controller.currentState.search.status, MusicPlaylistsStatus.ready);
    expect(controller.currentState.search.playlists, isEmpty);
    expect(controller.currentState.search.hasMore, isFalse);

    controller.clearSearch();
    expect(controller.currentState.search.isActive, isFalse);
    expect(controller.currentState.playlists.single.id, 'netease-rec');
  });

  test('推荐歌单查看更多：去重追加、hasMore=false 后不再请求、失败保留列表可重试', () async {
    var failMore = true;
    final requests = <String>[];
    final controller = MusicRecommendedPlaylistsController(
      tabStore: MemoryMusicPlaylistsTabStore('soda'),
      playlistFetcher: (sourceId, {offset = 0, limit = 20}) async {
        requests.add('$sourceId@$offset');
        if (offset == 0) {
          return MusicFeedPlaylistPage(
            items: [_playlist('a'), _playlist('b')],
            hasMore: true,
            nextOffset: 2,
          );
        }
        if (failMore) {
          throw const MusicFeedException('UPSTREAM', '加载更多失败');
        }
        return MusicFeedPlaylistPage(
          items: [_playlist('b'), _playlist('c')],
          nextOffset: 4,
        );
      },
    );
    addTearDown(controller.dispose);

    await controller.init();
    await controller.loadMore();
    expect(requests, ['soda@0', 'soda@2']);
    expect(controller.currentState.status, MusicPlaylistsStatus.ready);
    expect(controller.currentState.playlists.map((item) => item.id), [
      'a',
      'b',
    ]);
    expect(controller.currentState.loadMoreError, '加载更多失败');
    expect(controller.currentState.loadingMore, isFalse);

    failMore = false;
    await controller.loadMore();
    expect(controller.currentState.playlists.map((item) => item.id), [
      'a',
      'b',
      'c',
    ]);
    expect(controller.currentState.hasMore, isFalse);
    expect(controller.currentState.loadMoreError, isNull);

    await controller.loadMore();
    expect(requests, ['soda@0', 'soda@2', 'soda@2']);
  });

  test('QQ 搜索缺封面时按详情补齐搜索状态，不影响推荐列表', () async {
    final controller = MusicRecommendedPlaylistsController(
      tabStore: MemoryMusicPlaylistsTabStore('qq'),
      playlistFetcher: (sourceId, {offset = 0, limit = 20}) async =>
          MusicFeedPlaylistPage(items: [_playlist('qq-rec')], nextOffset: 1),
      searchFetcher:
          (sourceId, query, {offset = 0, limit = 20, cursor}) async =>
              MusicFeedPlaylistPage(
                items: [_playlist('qq-search')],
                nextOffset: 1,
              ),
      tracksFetcher:
          (sourceId, playlistId, {offset = 0, limit = 100, cursor}) async =>
              MusicFeedPlaylistTrackPage(
                items: const [],
                playlist: _playlist(
                  playlistId,
                  coverUrl: 'https://cdn.example.com/$playlistId.jpg',
                  trackCount: 12,
                ),
              ),
    );
    addTearDown(controller.dispose);

    await controller.init();
    await _drain();
    await controller.search('jay');
    await _drain();
    expect(
      controller.currentState.search.playlists.single.coverUrl,
      'https://cdn.example.com/qq-search.jpg',
    );
    expect(controller.currentState.search.playlists.single.trackCount, 12);
    expect(controller.currentState.playlists.single.id, 'qq-rec');
  });
}
