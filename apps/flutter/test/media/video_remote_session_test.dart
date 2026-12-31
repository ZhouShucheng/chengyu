import 'dart:async';

import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/playback.dart';
import 'package:chengyu_app/capabilities/video_feed/video_feed.dart';
import 'package:chengyu_app/capabilities/video_remote/video_remote_types.dart';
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

  test('在线流打开回环地址，缓冲区间透出并跟随播放状态更新', () async {
    final engine = FakeVideoEngine();
    final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    final progress = MemoryVideoProgressStore();
    await collection.load();
    final stream = _FakeRemoteStream();
    final series = const VideoSeries(
      id: 's-remote',
      title: '在线流短剧',
      sourceId: 'hongguo',
      sourceLabel: '红果短剧',
      totalEpisodes: 1,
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
          }) async => VideoFeedPlayback(
            remoteStream: stream,
            totalEpisodes: 1,
            episodes: const [VideoFeedEpisode(index: 0, title: '第1集')],
            qualities: const [
              VideoFeedQuality(
                id: '720p',
                label: '720P',
                shortSide: 720,
                selected: true,
              ),
            ],
          ),
    );
    addTearDown(session.dispose);
    addTearDown(collection.dispose);
    addTearDown(prefs.dispose);

    await session.playQueue([series]);
    expect(session.status, VideoFeedStatus.ready);
    expect(engine.openedRemote, [stream.uri.toString()]);
    expect(engine.openedRemoteFormats, [RemoteVideoPlaybackFormat.progressive]);

    final controller = engine.controllers.last;
    controller.setBufferedRanges(const [
      PlaybackBufferedRange(
        start: Duration(seconds: 2),
        end: Duration(seconds: 18),
      ),
    ]);
    expect(session.bufferedRanges.single.end, const Duration(seconds: 18));

    await session.pause();
    expect(stream.states.last.playing, isFalse);
    await session.close();
    expect(stream.closed, isTrue);
    expect(stream.states.last.playing, isFalse);
  });

  test('续播与缓冲中（isPlaying=false）仍向流控报告播放意图，避免缓冲死锁', () async {
    final engine = FakeVideoEngine(duration: const Duration(seconds: 60));
    final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    final progress = MemoryVideoProgressStore();
    await collection.load();
    final series = const VideoSeries(
      id: 's-deadlock',
      title: '续播缓冲剧',
      sourceId: 'hongguo',
      sourceLabel: '红果短剧',
      totalEpisodes: 1,
      episodes: [],
    );
    await progress.save(
      's-deadlock#0',
      const Duration(seconds: 15),
      const Duration(seconds: 60),
    );
    final stream = _FakeRemoteStream(name: 'resume');
    final session = VideoFeedSession(
      engine: engine,
      progress: progress,
      collection: collection,
      prefs: prefs,
      resolvePlayback: (
        id,
        episode, {
        String? qualityId,
        void Function(double progress)? onProgress,
        CancelToken? cancel,
      }) async => VideoFeedPlayback(remoteStream: stream),
    );
    addTearDown(session.dispose);
    addTearDown(collection.dispose);
    addTearDown(prefs.dispose);

    await session.playQueue([series]);
    expect(stream.states, isNotEmpty);
    // 即使控制器在续播/缓冲期间 playing 仍为 false，流控闸门必须收到 playing=true。
    expect(stream.states.every((state) => state.playing), isTrue);

    final controller = engine.controllers.last;
    controller.setBuffering(true);
    await session.seek(const Duration(seconds: 25));
    expect(stream.states.last.position, const Duration(seconds: 25));
    expect(stream.states.last.playing, isTrue);

    // 只有显式暂停后才应把 playing 置为 false。
    await session.pause();
    expect(stream.states.last.playing, isFalse);
  });

  test('剩余 15 秒时预取下一集 4 秒前缀并在切集时复用不重复解析', () async {
    final engine = FakeVideoEngine(duration: const Duration(seconds: 30));
    final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    final progress = MemoryVideoProgressStore();
    await collection.load();
    final streams = [
      _FakeRemoteStream(name: 'ep0'),
      _FakeRemoteStream(name: 'ep1'),
    ];
    final resolved = <(int, String?)>[];
    final series = const VideoSeries(
      id: 's-prefetch',
      title: '多集在线剧',
      sourceId: 'hongguo',
      sourceLabel: '红果短剧',
      totalEpisodes: 2,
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
            resolved.add((episode, qualityId));
            return VideoFeedPlayback(
              remoteStream: streams[episode.clamp(0, 1)],
              totalEpisodes: 2,
              episodes: const [
                VideoFeedEpisode(index: 0, title: '第1集'),
                VideoFeedEpisode(index: 1, title: '第2集'),
              ],
              qualities: const [
                VideoFeedQuality(
                  id: '720p',
                  label: '720P',
                  shortSide: 720,
                  selected: true,
                ),
              ],
            );
          },
    );
    addTearDown(session.dispose);
    addTearDown(collection.dispose);
    addTearDown(prefs.dispose);

    await session.playQueue([series]);
    expect(resolved, [(0, null)]);
    final controller = engine.controllers.last;
    await controller.play();
    controller.advance(const Duration(seconds: 20));
    await pumpEventQueue();
    expect(resolved, [(0, null), (1, '720p')]);
    expect(streams[1].prefetchCalls, [const Duration(seconds: 4)]);
    expect(streams[1].closed, isFalse);

    await session.setEpisode(1);
    await pumpEventQueue();
    expect(session.episodeIndex, 1);
    expect(session.status, VideoFeedStatus.ready);
    expect(resolved, [(0, null), (1, '720p')]);
    expect(engine.openedRemote.last, streams[1].uri.toString());
    expect(streams[0].closed, isTrue);
    expect(streams[1].closed, isFalse);
    await session.close();
  });

  test('暂停会取消在途下一集预取并释放预取流', () async {
    final engine = FakeVideoEngine(duration: const Duration(seconds: 30));
    final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    final progress = MemoryVideoProgressStore();
    await collection.load();
    final streams = [
      _FakeRemoteStream(name: 'ep0'),
      _FakeRemoteStream(name: 'ep1', blockPrefetch: true),
    ];
    final series = const VideoSeries(
      id: 's-prefetch-pause',
      title: '预取暂停测试',
      sourceId: 'hongguo',
      sourceLabel: '红果短剧',
      totalEpisodes: 2,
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
          }) async => VideoFeedPlayback(
            remoteStream: streams[episode.clamp(0, 1)],
            totalEpisodes: 2,
            episodes: const [
              VideoFeedEpisode(index: 0, title: '第1集'),
              VideoFeedEpisode(index: 1, title: '第2集'),
            ],
          ),
    );
    addTearDown(session.dispose);
    addTearDown(collection.dispose);
    addTearDown(prefs.dispose);

    await session.playQueue([series]);
    await engine.controllers.last.play();
    engine.controllers.last.advance(const Duration(seconds: 20));
    await pumpEventQueue();
    expect(streams[1].prefetchStarted, isTrue);
    await session.pause();
    streams[1].releasePrefetch();
    await pumpEventQueue();
    expect(streams[1].closed, isTrue);
  });

  test('下一集预取失败不重复请求，且不预取队列里的下一部剧', () async {
    final engine = FakeVideoEngine(duration: const Duration(seconds: 30));
    final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    final progress = MemoryVideoProgressStore();
    await collection.load();
    final calls = <String>[];
    const episodes = [
      VideoFeedEpisode(index: 0, title: '第1集'),
      VideoFeedEpisode(index: 1, title: '第2集'),
    ];
    const qualities = [
      VideoFeedQuality(
        id: '720p',
        label: '720P',
        shortSide: 720,
        selected: true,
      ),
    ];
    const first = VideoSeries(
      id: 'series-a',
      title: '剧 A',
      sourceId: 'hongguo',
      sourceLabel: '红果短剧',
      totalEpisodes: 2,
      episodes: [],
    );
    const second = VideoSeries(
      id: 'series-b',
      title: '剧 B',
      sourceId: 'hongguo',
      sourceLabel: '红果短剧',
      totalEpisodes: 2,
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
            calls.add('$id#$episode#${qualityId ?? ''}');
            if (id == first.id && episode == 1) {
              throw const VideoFeedException('FAILED', '预取失败');
            }
            return VideoFeedPlayback(
              remoteStream: _FakeRemoteStream(name: '$id-$episode'),
              totalEpisodes: 2,
              episodes: episodes,
              qualities: qualities,
            );
          },
    );
    addTearDown(session.dispose);
    addTearDown(collection.dispose);
    addTearDown(prefs.dispose);

    await session.playQueue([first, second]);
    final controller = engine.controllers.last;
    await controller.play();
    controller.advance(const Duration(seconds: 20));
    await pumpEventQueue();
    controller.advance(const Duration(seconds: 1));
    await pumpEventQueue();
    expect(calls, ['series-a#0#', 'series-a#1#720p']);
    expect(calls.where((call) => call.startsWith('series-b')), isEmpty);
  });
}

class _FakeRemoteStream implements RemoteVideoStream {
  _FakeRemoteStream({this.name = 'stream', this.blockPrefetch = false});

  final String name;
  final bool blockPrefetch;
  final List<Duration> prefetchCalls = [];
  final List<({Duration position, bool playing})> states = [];
  final Completer<void> _prefetchGate = Completer<void>();
  bool prefetchStarted = false;
  bool closed = false;

  void releasePrefetch() {
    if (!_prefetchGate.isCompleted) _prefetchGate.complete();
  }

  @override
  RemoteVideoFormat get format => RemoteVideoFormat.progressive;

  @override
  Uri get uri => Uri.parse('http://127.0.0.1:9/v/$name/video.mp4');

  @override
  Future<void> prefetch(Duration duration, {CancelToken? cancel}) async {
    prefetchCalls.add(duration);
    prefetchStarted = true;
    if (blockPrefetch) {
      await Future.any([
        _prefetchGate.future,
        if (cancel != null) cancel.whenStopped,
      ]);
      cancel?.throwIfCanceled();
    }
  }

  @override
  void updatePlaybackState(
    Duration position, {
    required bool playing,
    bool seek = false,
  }) {
    states.add((position: position, playing: playing));
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}
