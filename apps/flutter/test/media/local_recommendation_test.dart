import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';

MusicFeedLocalItem _item(String id, {String? title}) => MusicFeedLocalItem(
  id: id,
  title: title ?? id,
  source: '本地音乐',
  location: DownloadLocation.file('/music/$id.mp3'),
  filePath: '/music/$id.mp3',
);

void main() {
  final now = DateTime(2026, 12, 21, 12);

  test('本地推荐权重：收藏、歌单、播放次数、完播、跳过、少推荐与最近播放', () {
    final item = _item('a');
    final plain = localRecommendationWeight(item, null, now: now);
    final favorite = localRecommendationWeight(
      item,
      const LocalTrackTaste(favorite: true),
      now: now,
    );
    expect(favorite, greaterThan(plain));

    final playlistOne = localRecommendationWeight(
      item,
      const LocalTrackTaste(playlistAdds: 1),
      now: now,
    );
    final playlistMany = localRecommendationWeight(
      item,
      const LocalTrackTaste(playlistAdds: 5),
      now: now,
    );
    expect(playlistOne, greaterThan(plain));
    expect(playlistMany, greaterThan(playlistOne));
    expect(
      localRecommendationWeight(
        item,
        const LocalTrackTaste(playlistAdds: 5),
        now: now,
      ),
      localRecommendationWeight(
        item,
        const LocalTrackTaste(playlistAdds: 3),
        now: now,
      ),
    );

    final played = localRecommendationWeight(
      item,
      const LocalTrackTaste(playCount: 3),
      now: now,
    );
    final completed = localRecommendationWeight(
      item,
      const LocalTrackTaste(playCount: 3, completedCount: 3),
      now: now,
    );
    expect(played, greaterThan(plain));
    expect(completed, greaterThan(played));

    final skipped = localRecommendationWeight(
      item,
      const LocalTrackTaste(playCount: 2, completedCount: 1, skipCount: 2),
      now: now,
    );
    final notSkipped = localRecommendationWeight(
      item,
      const LocalTrackTaste(playCount: 2, completedCount: 1),
      now: now,
    );
    expect(skipped, lessThan(notSkipped));

    final disliked = localRecommendationWeight(
      item,
      const LocalTrackTaste(favorite: true, disliked: true),
      now: now,
    );
    expect(disliked, lessThan(plain));

    // 最近刚听过会降权；超过 30 天未听会获得重新曝光加分。
    final recent = localRecommendationWeight(
      item,
      LocalTrackTaste(
        playCount: 1,
        completedCount: 1,
        lastPlayedAt: now.subtract(const Duration(hours: 2)),
      ),
      now: now,
    );
    final weekAgo = localRecommendationWeight(
      item,
      LocalTrackTaste(
        playCount: 1,
        completedCount: 1,
        lastPlayedAt: now.subtract(const Duration(days: 2)),
      ),
      now: now,
    );
    final never = localRecommendationWeight(
      item,
      const LocalTrackTaste(playCount: 1, completedCount: 1),
      now: now,
    );
    expect(recent, lessThan(weekAgo));
    expect(weekAgo, lessThan(never));

    final oldFavorite = localRecommendationWeight(
      item,
      LocalTrackTaste(
        favorite: true,
        playCount: 1,
        completedCount: 1,
        lastPlayedAt: now.subtract(const Duration(days: 40)),
      ),
      now: now,
    );
    final freshFavorite = localRecommendationWeight(
      item,
      const LocalTrackTaste(favorite: true, playCount: 1, completedCount: 1),
      now: now,
    );
    expect(oldFavorite, greaterThan(freshFavorite));
  });

  test('本地推荐排序：加权随机、结果可复现、队列不重复且收藏更靠前', () {
    final catalog = [
      _item('fav'),
      _item('disliked'),
      for (var i = 1; i <= 8; i += 1) _item('plain-$i'),
    ];
    final favKey = _item('fav').progressKey;
    final dislikedKey = _item('disliked').progressKey;
    final taste = {
      favKey: const LocalTrackTaste(favorite: true),
      dislikedKey: const LocalTrackTaste(disliked: true),
    };
    final first = recommendLocalTracks(
      catalog,
      taste: taste,
      now: now,
      random: math.Random(7),
    );
    final again = recommendLocalTracks(
      catalog,
      taste: taste,
      now: now,
      random: math.Random(7),
    );
    final other = recommendLocalTracks(
      catalog,
      taste: taste,
      now: now,
      random: math.Random(8),
    );
    expect(
      first.map((item) => item.progressKey).toList(),
      again.map((item) => item.progressKey).toList(),
    );
    expect(
      first.map((item) => item.progressKey).toSet().length,
      catalog.length,
    );
    expect(
      first.map((item) => item.progressKey).toList(),
      isNot(other.map((item) => item.progressKey).toList()),
    );

    var favoritePosition = 0.0;
    var plainPosition = 0.0;
    var dislikedPosition = 0.0;
    const rounds = 120;
    for (var seed = 0; seed < rounds; seed += 1) {
      final order = recommendLocalTracks(
        catalog,
        taste: taste,
        now: now,
        random: math.Random(seed),
      );
      final ids = order.map((item) => item.id).toList();
      favoritePosition += ids.indexOf('fav');
      plainPosition += ids.indexOf('plain-1');
      dislikedPosition += ids.indexOf('disliked');
    }
    expect(favoritePosition / rounds, lessThan(plainPosition / rounds - 0.8));
    expect(
      dislikedPosition / rounds,
      greaterThan(plainPosition / rounds + 0.5),
    );
  });

  test('本地源接入口味信号并按加权随机生成顺序', () async {
    var tasteLoads = 0;
    final source = LocalMusicFeedSource(
      loadLocal: () async => [_item('fav'), _item('plain')],
      loadDownloaded: () async => [
        _item('fav'), // 与本地重复，应去重
        _item('download'),
      ],
      loadTaste: () async {
        tasteLoads += 1;
        return {
          _item('fav').progressKey: const LocalTrackTaste(favorite: true),
        };
      },
      random: math.Random(11),
      now: () => now,
    );
    final tracks = await source.loadTracks();
    expect(tasteLoads, 1);
    expect(tracks, hasLength(3));
    expect(tracks.map((item) => item.progressKey).toSet(), {
      'file:/music/fav.mp3',
      'file:/music/plain.mp3',
      'file:/music/download.mp3',
    });
    // 同一随机种子与时间下结果可复现。
    final expected = recommendLocalTracks(
      [_item('fav'), _item('plain'), _item('download')],
      taste: {'file:/music/fav.mp3': const LocalTrackTaste(favorite: true)},
      now: now,
      random: math.Random(11),
    );
    expect(
      tracks.map((item) => item.progressKey).toList(),
      expected.map((item) => item.progressKey).toList(),
    );
  });

  test('本地源分批补歌：排除当前播放列表、曲库不足时循环取回', () async {
    final catalog = [for (var i = 1; i <= 12; i += 1) _item('song-$i')];
    final source = LocalMusicFeedSource(
      loadLocal: () async => catalog,
      loadDownloaded: () async => const [],
      random: math.Random(5),
      now: () => now,
    );
    final loadedCatalog = await source.loadCatalog();
    expect(loadedCatalog, hasLength(12));
    final exclude = {
      _item('song-1').progressKey,
      _item('song-2').progressKey,
      _item('song-3').progressKey,
    };
    final batch = await source.loadBatch(
      catalog: loadedCatalog,
      excludeKeys: exclude,
      limit: 6,
    );
    expect(batch, hasLength(6));
    expect(batch.map((item) => item.progressKey).toSet(), hasLength(6));
    expect(batch.any((item) => exclude.contains(item.progressKey)), isFalse);

    // 当前播放列表已包含全部曲库时本轮不再追加，避免当前列表内重复。
    final all = catalog.map((item) => item.progressKey).toSet();
    final empty = await source.loadBatch(
      catalog: loadedCatalog,
      excludeKeys: all,
      limit: 6,
    );
    expect(empty, isEmpty);

    // 本地只有一首歌时允许循环取回，用于持续补歌。
    final single = await source.loadBatch(
      catalog: [_item('only')],
      excludeKeys: {_item('only').progressKey},
      limit: 6,
    );
    expect(single.single.id, 'only');
  });
}
