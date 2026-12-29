import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/features/video/session/video_models.dart';
import 'package:chengyu_app/features/video/session/video_stores.dart';
import 'package:flutter_test/flutter_test.dart';

VideoSeries series(String title, {int index = 0}) => VideoSeries(
  id: 'local:file:/videos/$index.mp4',
  title: title,
  sourceLabel: '本地视频',
  folder: 'Download/chengyu',
  duration: const Duration(minutes: 2),
  episodes: [
    VideoEpisodeInfo(
      index: 0,
      title: title,
      location: DownloadLocation.file('/videos/$index.mp4'),
    ),
  ],
);

void main() {
  test('收藏写入 / 取消都落盘，重新载入仍在', () async {
    final sink = MemoryVideoCollectionSink();
    final store = VideoCollectionStore(sink: sink);
    await store.load();

    expect(await store.toggleFavorite(series('第一部')), isTrue);
    expect(store.favorites.single.title, '第一部');
    await store.flush();

    final reloaded = VideoCollectionStore(sink: sink);
    await reloaded.load();
    expect(reloaded.isFavorite('local:file:/videos/0.mp4'), isTrue);

    await reloaded.toggleFavorite(series('第一部'));
    await reloaded.flush();
    expect(reloaded.favorites, isEmpty);
    store.dispose();
    reloaded.dispose();
  });

  test('最近播放同一部只留一条并置顶，上限 200 条', () async {
    final store = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    await store.load();

    await store.markPlayed(series('第一部', index: 0));
    await store.markPlayed(series('第二部', index: 1));
    await store.markPlayed(series('第一部', index: 0));

    expect(store.recent.map((entry) => entry.title), ['第一部', '第二部']);

    for (var index = 0; index < 210; index += 1) {
      await store.markPlayed(series('第 $index 部', index: index + 10));
    }
    expect(store.recent.length, 200);
    store.dispose();
  });

  test('updateProgress 只更新已在最近播放里的条目', () async {
    final store = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    await store.load();
    final first = series('第一部', index: 0);
    await store.markPlayed(first);

    await store.updateProgress(first, position: const Duration(seconds: 42));

    expect(store.recent.single.position, const Duration(seconds: 42));

    await store.updateProgress(
      series('没播过', index: 9),
      position: const Duration(seconds: 5),
    );
    expect(store.recent.length, 1);
    store.dispose();
  });

  test('移除单条与清空最近播放', () async {
    final store = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    await store.load();
    await store.markPlayed(series('第一部', index: 0));
    await store.markPlayed(series('第二部', index: 1));

    await store.removeRecent('local:file:/videos/1.mp4');
    expect(store.recent.map((entry) => entry.title), ['第一部']);

    await store.clearRecent();
    expect(store.recent, isEmpty);
    store.dispose();
  });
}
