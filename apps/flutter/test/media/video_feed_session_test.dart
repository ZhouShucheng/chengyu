import 'dart:typed_data';

import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/playback.dart';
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
  late FakeVideoEngine engine;
  late VideoCollectionStore collection;
  late VideoPrefsController prefs;
  late MemoryVideoProgressStore progress;
  late List<VideoSeries> series;
  late VideoFeedSession session;

  Future<VideoFeedPlayback> resolve(
    String id,
    int episode, {
    String? qualityId,
    void Function(double)? onProgress,
    CancelToken? cancel,
  }) async {
    final item = series.firstWhere((entry) => entry.id == id);
    return VideoFeedPlayback(location: item.episodes[episode].location);
  }

  setUp(() async {
    engine = FakeVideoEngine();
    collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    progress = MemoryVideoProgressStore();
    await collection.load();
    series = <VideoSeries>[
      fakeSeries('第一部', index: 0),
      fakeSeries('第二部', index: 1),
    ];
    session = VideoFeedSession(
      engine: engine,
      progress: progress,
      collection: collection,
      prefs: prefs,
      resolvePlayback: resolve,
    );
  });

  tearDown(() {
    session.dispose();
    collection.dispose();
    prefs.dispose();
  });

  test('playQueue 打开第一部、写入最近播放并开始播放', () async {
    await session.playQueue(series);

    expect(session.index, 0);
    expect(session.currentSeries?.title, '第一部');
    expect(engine.opened, ['/videos/0.mp4']);
    expect(session.playing, isTrue);
    expect(collection.recent.single.title, '第一部');
    expect(session.status, VideoFeedStatus.ready);
  });

  test('跳页先释放旧控制器再打开新的', () async {
    await session.playQueue(series);
    final first = engine.controllers.first;

    await session.jumpTo(1, play: true);

    expect(first.closed, isTrue);
    expect(engine.opened, ['/videos/0.mp4', '/videos/1.mp4']);
    expect(session.currentSeries?.title, '第二部');
    expect(session.index, 1);
  });

  test('续播：恢复上次位置，播完清掉进度', () async {
    await session.playQueue(series);
    final controller = engine.controllers.first;
    controller.advance(const Duration(seconds: 30));
    await session.pause();
    final key = '${series.first.id}#0';
    expect(progress.positions[key], const Duration(seconds: 30));

    controller.advance(const Duration(minutes: 5));
    await Future<void>.delayed(Duration.zero);
    expect(session.completed, isTrue);
    expect(progress.positions[key], isNull);
  });

  test('播完后 seek 或重播会清掉 completed，暂停中不会残留重播状态', () async {
    await session.playQueue([series.first]);
    final controller = engine.controllers.first;
    controller.advance(const Duration(minutes: 2));
    await Future<void>.delayed(Duration.zero);
    expect(session.completed, isTrue);

    await session.seek(const Duration(seconds: 30));
    expect(session.completed, isFalse);

    controller.advance(const Duration(minutes: 2));
    await Future<void>.delayed(Duration.zero);
    expect(session.completed, isTrue);

    await session.togglePlay();
    expect(session.playing, isTrue);
    expect(session.completed, isFalse);
    expect(controller.position, Duration.zero);

    await session.pause();
    expect(session.playing, isFalse);
    expect(session.completed, isFalse);
  });

  test('appendToQueue 去重并接着补到队尾', () async {
    await session.playQueue(series);

    await session.appendToQueue([series.first, fakeSeries('第三部', index: 2)]);

    expect(session.queue.map((item) => item.title), ['第一部', '第二部', '第三部']);
  });

  test('收藏写入与取消都持久化', () async {
    await session.playQueue(series);

    expect(await session.toggleFavorite(), isTrue);
    expect(collection.isFavorite(series.first.id), isTrue);
    expect(session.isFavorite, isTrue);

    expect(await session.toggleFavorite(), isFalse);
    expect(collection.isFavorite(series.first.id), isFalse);
  });

  test('倍速与画幅写进偏好并应用到控制器', () async {
    await session.playQueue(series);

    await session.setSpeed(1.5);
    expect(prefs.speed, 1.5);
    expect(engine.controllers.first.speed, 1.5);

    session.setFit(VideoFitMode.cover);
    expect(prefs.fit, VideoFitMode.cover);
  });

  test('播放失败给出可读提示并可重试', () async {
    final failing = VideoFeedSession(
      engine: _FailingEngine(),
      progress: MemoryVideoProgressStore(),
      collection: collection,
      prefs: prefs,
      resolvePlayback: resolve,
    );
    addTearDown(failing.dispose);

    await failing.playQueue([series.first]);

    expect(failing.status, VideoFeedStatus.error);
    expect(failing.error, '这个视频格式播不了。');
  });

  test('切集先按旧集落盘，保留暂停状态且不会写到新集', () async {
    final multi = fakeMultiEpisodeSeries('短剧', episodes: 3);
    final list = <VideoSeries>[multi];
    final multiSession = VideoFeedSession(
      engine: engine,
      progress: progress,
      collection: collection,
      prefs: prefs,
      resolvePlayback:
          (
            id,
            episode, {
            String? qualityId,
            void Function(double)? onProgress,
            CancelToken? cancel,
          }) async => VideoFeedPlayback(
            location: list.first.episodes[episode].location,
          ),
    );
    addTearDown(multiSession.dispose);
    await multiSession.playQueue(list);
    final first = engine.controllers.last;
    first.advance(const Duration(seconds: 24));
    await multiSession.pause();

    await multiSession.setEpisode(1);

    expect(progress.positions['${multi.id}#0'], const Duration(seconds: 24));
    expect(progress.positions['${multi.id}#1'], isNull);
    expect(multiSession.playing, isFalse);
    expect(engine.controllers.last.playing, isFalse);
  });

  test('多集播完自动进下一集并开始播放，最后一集停在重播', () async {
    final multi = fakeMultiEpisodeSeries('短剧', episodes: 2);
    final list = <VideoSeries>[multi];
    final multiSession = VideoFeedSession(
      engine: engine,
      progress: progress,
      collection: collection,
      prefs: prefs,
      resolvePlayback:
          (
            id,
            episode, {
            String? qualityId,
            void Function(double)? onProgress,
            CancelToken? cancel,
          }) async => VideoFeedPlayback(
            location: list.first.episodes[episode].location,
          ),
    );
    addTearDown(multiSession.dispose);
    await multiSession.playQueue(list);
    engine.controllers.last.advance(const Duration(minutes: 2));
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(multiSession.episodeIndex, 1);
    expect(engine.opened.last, '/videos/短剧.1.mp4');
    expect(multiSession.playing, isTrue);

    engine.controllers.last.advance(const Duration(minutes: 2));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(multiSession.episodeIndex, 1);
    expect(multiSession.completed, isTrue);
  });

  test('多集剧切集只换位置，不换剧', () async {
    final multi = fakeMultiEpisodeSeries('短剧', episodes: 3);
    final list = <VideoSeries>[multi];
    final multiSession = VideoFeedSession(
      engine: engine,
      progress: progress,
      collection: collection,
      prefs: prefs,
      resolvePlayback:
          (
            id,
            episode, {
            String? qualityId,
            void Function(double)? onProgress,
            CancelToken? cancel,
          }) async => VideoFeedPlayback(
            location: list.first.episodes[episode].location,
          ),
    );
    addTearDown(multiSession.dispose);
    await multiSession.playQueue(list);

    await multiSession.setEpisode(2);

    expect(multiSession.episodeIndex, 2);
    expect(engine.opened.last, '/videos/短剧.2.mp4');
  });

  test('播放器静音应用到控制器并在切集后续用', () async {
    await session.playQueue(series);
    await session.setMuted(true);
    expect(prefs.muted, isTrue);
    expect((engine.controllers.last).volume, 0);

    await session.jumpTo(1, play: true);
    expect((engine.controllers.last).volume, 0);

    await session.setMuted(false);
    expect((engine.controllers.last).volume, 1);
  });

  test('播放标记按剧集分开保存，支持重命名、删除与跳转', () async {
    final multi = fakeMultiEpisodeSeries('短剧', episodes: 2);
    final list = <VideoSeries>[multi];
    final multiSession = VideoFeedSession(
      engine: engine,
      progress: progress,
      collection: collection,
      prefs: prefs,
      resolvePlayback:
          (
            id,
            episode, {
            String? qualityId,
            void Function(double)? onProgress,
            CancelToken? cancel,
          }) async => VideoFeedPlayback(
            location: list.first.episodes[episode].location,
          ),
    );
    addTearDown(multiSession.dispose);
    await multiSession.playQueue(list);
    final controller = engine.controllers.last;
    controller.advance(const Duration(seconds: 30));

    final first = await multiSession.addBookmark();
    expect(first, isNotNull);
    expect(multiSession.currentBookmarks, hasLength(1));
    expect(first!.position, const Duration(seconds: 30));

    await multiSession.renameBookmark(first.id, '名场面');
    expect(multiSession.currentBookmarks.single.label, '名场面');

    controller.advance(const Duration(seconds: 40));
    await multiSession.addBookmark();
    expect(multiSession.currentBookmarks, hasLength(2));

    await multiSession.jumpToBookmark(multiSession.currentBookmarks.first);
    expect(controller.seeks.last, const Duration(seconds: 30));

    await multiSession.removeBookmark(first.id);
    expect(multiSession.currentBookmarks, hasLength(1));
    expect(
      multiSession.currentBookmarks.single.position,
      const Duration(seconds: 70),
    );

    await multiSession.setEpisode(1);
    expect(multiSession.currentBookmarks, isEmpty);
  });

  test('播完本集结束后不再自动接下一集并消费触发标记', () async {
    final multi = fakeMultiEpisodeSeries('短剧', episodes: 2);
    final list = <VideoSeries>[multi];
    final multiSession = VideoFeedSession(
      engine: engine,
      progress: progress,
      collection: collection,
      prefs: prefs,
      resolvePlayback:
          (
            id,
            episode, {
            String? qualityId,
            void Function(double)? onProgress,
            CancelToken? cancel,
          }) async => VideoFeedPlayback(
            location: list.first.episodes[episode].location,
          ),
    );
    addTearDown(multiSession.dispose);
    await multiSession.playQueue(list);
    multiSession.setStopAfterEpisode(true);

    engine.controllers.last.advance(const Duration(minutes: 2));
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(multiSession.episodeIndex, 0);
    expect(multiSession.status, VideoFeedStatus.ready);
    expect(multiSession.playing, isFalse);
    expect(multiSession.stopAfterEpisode, isFalse);
    expect(multiSession.consumeSleepEpisodeTriggered(), isTrue);
    expect(multiSession.consumeSleepEpisodeTriggered(), isFalse);
  });

  test('滤镜 / 均衡器 / 解码器偏好打开时应用，修改后写入偏好并在换页后续用', () async {
    final trackEngine = FakeVideoEngine(
      supportsTracks: true,
      supportsEqualizer: true,
    );
    const filter = VideoFilterSettings(
      brightness: 0.2,
      contrast: -0.1,
      saturation: 0.3,
    );
    const equalizer = VideoEqualizerSettings(
      enabled: true,
      bands: [0.3, 0.1, 0, -0.2, 0.4],
    );
    prefs.setVideoFilter(filter);
    prefs.setEqualizer(equalizer);
    prefs.setDecoderPreference(VideoDecoderPreference.software);
    final trackSession = VideoFeedSession(
      engine: trackEngine,
      progress: progress,
      collection: collection,
      prefs: prefs,
      resolvePlayback: resolve,
    );
    addTearDown(trackSession.dispose);
    await trackSession.playQueue(series);
    final first = trackEngine.controllers.last;
    expect(first.videoFilters, [filter]);
    expect(first.equalizers, [equalizer]);
    expect(first.decoderPreferences, [VideoDecoderPreference.software]);
    expect(trackSession.decoderName, 'c2.android.avc.decoder');
    expect(trackSession.supportsTracks, isTrue);
    expect(trackSession.supportsEqualizer, isTrue);

    const nextFilter = VideoFilterSettings(contrast: 0.5);
    await trackSession.setVideoFilter(nextFilter);
    expect(prefs.videoFilter, nextFilter);
    expect(first.videoFilters.last, nextFilter);

    const nextEqualizer = VideoEqualizerSettings(
      enabled: true,
      bands: [0, 0.5, 0, 0, 0],
    );
    await trackSession.setEqualizer(nextEqualizer);
    expect(prefs.equalizer, nextEqualizer);
    expect(first.equalizers.last, nextEqualizer);

    await trackSession.setDecoderPreference(VideoDecoderPreference.hardware);
    expect(prefs.decoderPreference, VideoDecoderPreference.hardware);
    expect(first.decoderPreferences.last, VideoDecoderPreference.hardware);
    await trackSession.setDecoderPreference(VideoDecoderPreference.hardware);
    expect(
      first.decoderPreferences
          .where((value) => value == VideoDecoderPreference.hardware)
          .length,
      1,
    );

    await trackSession.jumpTo(1, play: true);
    final second = trackEngine.controllers.last;
    expect(second.videoFilters, [nextFilter]);
    expect(second.equalizers, [nextEqualizer]);
    expect(second.decoderPreferences, [VideoDecoderPreference.hardware]);
  });

  test('音轨 / 字幕轨切换、外挂字幕挂载与字幕内容透传', () async {
    final trackEngine = FakeVideoEngine(supportsTracks: true);
    final trackSession = VideoFeedSession(
      engine: trackEngine,
      progress: progress,
      collection: collection,
      prefs: prefs,
      resolvePlayback: resolve,
    );
    addTearDown(trackSession.dispose);
    await trackSession.playQueue(series);
    final controller = trackEngine.controllers.last;

    controller.setTracks(
      audioTracks: const [
        MediaAudioTrack(id: 'audio:0:0', label: '中文', selected: true),
        MediaAudioTrack(
          id: 'audio:0:1',
          label: 'English',
          language: 'en',
          channels: 6,
        ),
      ],
      subtitleTracks: const [
        MediaSubtitleTrack(id: 'text:0:0', label: '简体中文', language: 'zh'),
      ],
    );
    expect(trackSession.audioTracks, hasLength(2));
    expect(trackSession.subtitleTracks.single.label, '简体中文');

    await trackSession.selectAudioTrack('audio:0:1');
    expect(controller.selectedAudio, ['audio:0:1']);
    expect(trackSession.audioTracks[1].selected, isTrue);

    await trackSession.selectSubtitleTrack('text:0:0');
    expect(controller.selectedSubtitles, ['text:0:0']);
    expect(trackSession.subtitleTracks.first.selected, isTrue);

    controller.setCues(['第一行字幕', 'second line']);
    expect(trackSession.subtitleCues, ['第一行字幕', 'second line']);

    await trackSession.mountSubtitle(
      path: '/tmp/video-subtitles/1-demo.vtt',
      label: 'demo',
      language: 'und',
      mimeType: 'text/vtt',
    );
    expect(controller.externalSubtitles.single, {
      'path': '/tmp/video-subtitles/1-demo.vtt',
      'label': 'demo',
      'language': 'und',
      'mimeType': 'text/vtt',
    });
    expect(trackSession.subtitleTracks.last.external, isTrue);
    expect(trackSession.subtitleTracks.last.selected, isTrue);

    await trackSession.selectSubtitleTrack(null);
    expect(controller.selectedSubtitles.last, isNull);
    expect(trackSession.subtitleCues, isEmpty);
  });
}

class _FailingEngine implements PlaybackEngine {
  @override
  bool get supported => true;

  @override
  Future<MediaPlaybackController> openVideo(DownloadLocation location) async {
    throw MediaPlaybackFailure.fromCode('format', 'unsupported format');
  }

  @override
  Future<MediaPlaybackController> openAudio(DownloadLocation location) =>
      Future.error(UnsupportedError('audio'));

  @override
  Future<Uint8List?> loadImage(DownloadLocation location) async => null;
}
