import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/video_feed/video_feed.dart';
import 'package:chengyu_app/features/video/session/video_feed_session.dart';
import 'package:chengyu_app/features/video/session/video_models.dart';
import 'package:chengyu_app/features/video/session/video_prefs_controller.dart';
import 'package:chengyu_app/features/video/session/video_progress_store.dart';
import 'package:chengyu_app/features/video/session/video_stores.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/video_fakes.dart';

void main() {
  test('在线分集首次解析后补齐选集与清晰度，切档重载并保留位置', () async {
    final engine = FakeVideoEngine();
    final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    final progress = MemoryVideoProgressStore();
    await collection.load();
    final calls = <String?>[];
    final series = const VideoSeries(
      id: 's1',
      title: '在线短剧',
      sourceId: 'hongguo',
      sourceLabel: '红果短剧',
      totalEpisodes: 3,
      episodes: [],
    );
    final session = VideoFeedSession(
      engine: engine,
      progress: progress,
      collection: collection,
      prefs: prefs,
      resolvePlayback:
          (
            id,
            episode, {
            String? qualityId,
            void Function(double progress)? onProgress,
            CancelToken? cancel,
          }) async {
            calls.add(qualityId);
            onProgress?.call(1);
            return VideoFeedPlayback(
              location: DownloadLocation.file(
                '/tmp/${qualityId ?? 'default'}-$episode.mp4',
              ),
              totalEpisodes: 3,
              episodes: const [
                VideoFeedEpisode(index: 0, title: '第1集'),
                VideoFeedEpisode(index: 1, title: '第2集'),
                VideoFeedEpisode(index: 2, title: '第3集'),
              ],
              qualities: const [
                VideoFeedQuality(id: '360p', label: '360P', shortSide: 360),
                VideoFeedQuality(
                  id: '720p',
                  label: '720P',
                  shortSide: 720,
                  selected: true,
                ),
                VideoFeedQuality(id: '1080p', label: '1080P', shortSide: 1080),
              ],
            );
          },
    );
    addTearDown(session.dispose);
    addTearDown(collection.dispose);
    addTearDown(prefs.dispose);

    await session.playQueue([series]);
    expect(session.currentSeries?.episodes.length, 3);
    expect(session.currentSeries?.qualityOptions.length, 3);
    expect(engine.opened.last, '/tmp/default-0.mp4');

    engine.controllers.last.seek(const Duration(seconds: 5));
    await session.setQuality(
      const VideoQualityOption(id: '1080p', label: '1080P', shortSide: 1080),
    );
    expect(calls, [null, '1080p']);
    expect(engine.opened.last, '/tmp/1080p-0.mp4');
    expect(engine.controllers.last.seeks, contains(const Duration(seconds: 5)));
  });

  test('在线收藏 / 最近条目支持无本地位置序列化、恢复原集并在切剧时取消旧解析', () async {
    final entry = VideoCollectionEntry(
      id: 'hongguo-99',
      title: '在线测试剧',
      sourceId: 'hongguo',
      sourceLabel: '红果短剧',
      coverUrl: 'https://img.example/99.jpg',
      totalEpisodes: 10,
      episodeIndex: 3,
      position: const Duration(seconds: 18),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(1000),
    );
    final restored = VideoCollectionEntry.tryParse(entry.toJson());
    expect(restored, isNotNull);
    expect(restored!.isRemote, isTrue);
    expect(restored.location, isNull);
    expect(restored.episodeIndex, 3);
    expect(restored.totalEpisodes, 10);

    final engine = FakeVideoEngine();
    final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    final progress = MemoryVideoProgressStore();
    await collection.load();
    final tokens = <CancelToken?>[];
    var failSecond = false;
    final session = VideoFeedSession(
      engine: engine,
      progress: progress,
      collection: collection,
      prefs: prefs,
      resolvePlayback:
          (
            id,
            episode, {
            String? qualityId,
            void Function(double progress)? onProgress,
            CancelToken? cancel,
          }) async {
            tokens.add(cancel);
            if (failSecond) {
              throw const VideoFeedException('FAILED', '切档失败');
            }
            return VideoFeedPlayback(
              location: DownloadLocation.file(
                '/tmp/${qualityId ?? '720p'}-$episode.mp4',
              ),
              totalEpisodes: 10,
              qualities: const [
                VideoFeedQuality(
                  id: '720p',
                  label: '720P',
                  shortSide: 720,
                  selected: true,
                ),
                VideoFeedQuality(id: '1080p', label: '1080P', shortSide: 1080),
              ],
            );
          },
    );
    addTearDown(session.dispose);
    addTearDown(collection.dispose);
    addTearDown(prefs.dispose);

    await session.playQueue([restored.toSeries()], initialEpisode: 3);
    expect(session.episodeIndex, 3);
    expect(engine.opened.last, '/tmp/720p-3.mp4');

    failSecond = true;
    await session.setQuality(
      const VideoQualityOption(id: '1080p', label: '1080P', shortSide: 1080),
    );
    expect(session.status, VideoFeedStatus.error);
    expect(tokens.first?.isCanceled, isTrue);

    failSecond = false;
    await session.retry();
    expect(session.status, VideoFeedStatus.ready);
    expect(engine.opened.last, '/tmp/720p-3.mp4');
  });
}
