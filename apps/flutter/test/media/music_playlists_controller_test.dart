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
}
