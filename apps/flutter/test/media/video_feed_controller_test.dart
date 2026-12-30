import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/video_feed/video_feed.dart';
import 'package:chengyu_app/features/video/session/video_feed_controller.dart';
import 'package:chengyu_app/features/video/session/video_feed_session.dart';
import 'package:chengyu_app/features/video/session/video_prefs_controller.dart';
import 'package:chengyu_app/features/video/session/video_progress_store.dart';
import 'package:chengyu_app/features/video/session/video_stores.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/video_fakes.dart';

void main() {
  late FakeVideoEngine engine;
  late VideoCollectionStore collection;
  late VideoPrefsController prefs;
  late VideoFeedSession session;
  late VideoFeedController controller;
  late FakeVideoFeedSource source;

  void build({int total = 30}) {
    source = FakeVideoFeedSource(total: total);
    session = VideoFeedSession(
      engine: engine,
      progress: MemoryVideoProgressStore(),
      collection: collection,
      prefs: prefs,
      resolvePlayback:
          (
            id,
            episode, {
            String? qualityId,
            void Function(double)? onProgress,
            CancelToken? cancel,
          }) async {
            final index = int.tryParse(id.split(':').last) ?? 0;
            return VideoFeedPlayback(
              location: DownloadLocation.file('/videos/$index.mp4'),
            );
          },
    );
    controller = VideoFeedController(
      collection: collection,
      session: session,
      prefs: prefs,
      sourceFactory: (_) => source,
    );
  }

  setUp(() async {
    engine = FakeVideoEngine();
    collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    await collection.load();
    build();
  });

  tearDown(() {
    controller.dispose();
    session.dispose();
    collection.dispose();
    prefs.dispose();
  });

  test('ensureStarted 拉首批 9 部并写入会话队列', () async {
    await controller.ensureStarted();

    expect(controller.status, VideoFeedLoadStatus.ready);
    expect(session.queue.length, 9);
    expect(session.queue.first.title, '第 0 部');
    expect(source.queries.single.limit, 9);
    expect(source.queries.single.excludeIds, isEmpty);
  });

  test('滑到尾巴附近自动补 6 部并按已出现去重', () async {
    await controller.ensureStarted();
    await session.jumpTo(6, play: true);
    // 触发 controller 的补量（异步）。
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(session.queue.length, greaterThan(9));
    expect(source.queries.length, greaterThan(1));
    final second = source.queries[1];
    expect(second.limit, 6);
    expect(second.excludeIds.length, 9);
    expect(second.excludeIds, contains('fake:0'));
  });

  test('补到没有更多后标记 hasMore=false 并停止请求', () async {
    controller.dispose();
    session.dispose();
    build(total: 9);
    await controller.ensureStarted();
    expect(controller.hasMore, isFalse);

    await controller.loadMore();
    expect(source.queries.length, 1);
    expect(session.queue.length, 9);
  });

  test('切换未接通的来源给出明确提示，不动当前队列', () async {
    await controller.ensureStarted();

    await controller.switchSource('hongguo');

    expect(controller.error, '红果短剧还没接通。');
    expect(prefs.sourceId, 'local');
    expect(session.queue.length, 9);
  });

  test('空来源只保留空态，不打开播放器', () async {
    controller.dispose();
    session.dispose();
    build(total: 0);

    await controller.ensureStarted();

    expect(controller.status, VideoFeedLoadStatus.ready);
    expect(session.hasQueue, isFalse);
    expect(engine.opened, isEmpty);
  });
}
