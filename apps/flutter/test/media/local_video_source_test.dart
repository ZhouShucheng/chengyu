import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/video_feed/video_feed.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  VideoFeedItem item(int index, {String? folder}) => VideoFeedItem(
    id: 'local:$index',
    title: '视频 $index',
    source: '本地视频',
    folder: folder,
    location: DownloadLocation.file('/v/$index.mp4'),
    episodes: const [],
  );

  test('按 limit 洗牌、去重并排除已出现', () async {
    final source = LocalVideoFeedSource(
      catalog: () async => [for (var i = 0; i < 5; i += 1) item(i)],
    );
    addTearDown(source.close);

    final first = await source.fetchRecommendations(
      const VideoFeedQuery(limit: 3),
    );
    expect(first.items.length, 3);
    expect(first.items.map((entry) => entry.id).toSet().length, 3);

    final second = await source.fetchRecommendations(
      VideoFeedQuery(
        limit: 5,
        excludeIds: [for (final entry in first.items) entry.id],
      ),
    );
    expect(second.items.length, 2);
    expect(
      second.items.map((entry) => entry.id),
      isNot(contains(first.items.first.id)),
    );
  });

  test('加权展开后同一条不会重复出现', () async {
    final source = LocalVideoFeedSource(
      catalog: () async => [for (var i = 0; i < 6; i += 1) item(i)],
      stats: () => const VideoFeedStats(
        favoriteIds: ['local:5', 'local:3'],
        recentIds: ['local:4'],
      ),
    );
    addTearDown(source.close);

    final page = await source.fetchRecommendations(
      const VideoFeedQuery(limit: 6),
    );
    expect(page.items.length, 6);
    expect(page.items.map((entry) => entry.id).toSet().length, 6);
  });

  test('搜索匹配标题与文件夹，空关键词返回空', () async {
    final source = LocalVideoFeedSource(
      catalog: () async => [
        item(1, folder: 'Download/chengyu'),
        item(2, folder: 'Movies/旅行'),
      ],
    );
    addTearDown(source.close);

    final byFolder = await source.search('旅行');
    expect(byFolder.items.map((entry) => entry.id), ['local:2']);

    final byTitle = await source.search('视频 1');
    expect(byTitle.items.map((entry) => entry.id), ['local:1']);

    expect((await source.search('  ')).items, isEmpty);
  });

  test('resolvePlayback 返回该集的位置，单集剧用自身位置', () async {
    final source = LocalVideoFeedSource(catalog: () async => [item(1)]);
    addTearDown(source.close);

    final playback = await source.resolvePlayback('local:1', 0);
    expect(playback.location?.value, '/v/1.mp4');
  });
}
