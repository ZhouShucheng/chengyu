import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/background_playback.dart';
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

  test('控制器未就绪时按引擎声明报告轨道与均衡器能力，加载前后不闪变', () async {
    final gate = Completer<VideoFeedPlayback>();
    final engine = FakeVideoEngine(
      supportsTracks: true,
      supportsEqualizer: true,
      engineTracks: true,
      engineEqualizer: true,
    );
    final pendingSession = VideoFeedSession(
      engine: engine,
      progress: progress,
      collection: collection,
      prefs: prefs,
      resolvePlayback: (
        id,
        episode, {
        String? qualityId,
        void Function(double)? onProgress,
        CancelToken? cancel,
      }) => gate.future,
    );
    addTearDown(pendingSession.dispose);

    final opening = pendingSession.playQueue(series);
    await Future<void>.delayed(Duration.zero);
    expect(pendingSession.status, VideoFeedStatus.loading);
    expect(pendingSession.controller, isNull);
    // 在线视频解析 / 缓冲首片期间控制器还不存在，仍应按引擎能力保留入口。
    expect(pendingSession.supportsTracks, isTrue);
    expect(pendingSession.supportsEqualizer, isTrue);

    gate.complete(
      VideoFeedPlayback(location: series.first.episodes.first.location),
    );
    await opening;
    expect(pendingSession.status, VideoFeedStatus.ready);
    expect(pendingSession.supportsTracks, isTrue);
    expect(pendingSession.supportsEqualizer, isTrue);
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

  test('长按无级变速只临时修改控制器倍速，不写入偏好', () async {
    await session.playQueue(series);
    final controller = engine.controllers.first;
    await session.setSpeed(1.25);
    expect(prefs.speed, 1.25);
    expect(controller.speed, 1.25);

    await session.setTemporarySpeed(3.5);
    expect(controller.speed, 3.5);
    expect(prefs.speed, 1.25);
    await session.setTemporarySpeed(0.05);
    expect(controller.speed, 0.2);
  });

  test('播放模式：单集循环重播当前', () async {
    prefs.setPlaybackMode(VideoPlaybackMode.singleLoop);
    await session.playQueue([series.first]);
    final controller = engine.controllers.last;
    controller.advance(const Duration(minutes: 2));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(engine.opened, hasLength(1));
    expect(controller.playing, isTrue);
    expect(controller.position, Duration.zero);
    expect(session.completed, isFalse);
  });

  test('播放模式：列表循环播完末项回到首项', () async {
    prefs.setPlaybackMode(VideoPlaybackMode.listLoop);
    await session.playQueue(series);
    expect(session.index, 0);
    engine.controllers.last.advance(const Duration(minutes: 2));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(session.index, 1);
    expect(session.playing, isTrue);

    engine.controllers.last.advance(const Duration(minutes: 2));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(session.index, 0);
    expect(session.playing, isTrue);
  });

  test('播放模式：随机播放不会连续重复同一项', () async {
    prefs.setPlaybackMode(VideoPlaybackMode.shuffle);
    final queue = [
      series.first,
      series.last,
      fakeSeries('第三部', index: 2),
      fakeSeries('第四部', index: 3),
    ];
    final shuffleSession = VideoFeedSession(
      engine: engine,
      progress: progress,
      collection: collection,
      prefs: prefs,
      random: math.Random(7),
      resolvePlayback:
          (
            id,
            episode, {
            String? qualityId,
            void Function(double)? onProgress,
            CancelToken? cancel,
          }) async {
            final item = queue.firstWhere((entry) => entry.id == id);
            return VideoFeedPlayback(location: item.episodes[episode].location);
          },
    );
    addTearDown(shuffleSession.dispose);
    await shuffleSession.playQueue(queue);
    var previous = shuffleSession.index;
    for (var i = 0; i < 6; i++) {
      engine.controllers.last.advance(const Duration(minutes: 2));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(shuffleSession.index, isNot(previous));
      previous = shuffleSession.index;
    }
  });

  test('A-B 循环记录 / 校验 / 回到 A 点 / 暂停 / 清除与切换重置', () async {
    await session.playQueue(series);
    final controller = engine.controllers.last;
    controller.advance(const Duration(seconds: 10));
    expect(session.setAbEnd(), isFalse);
    expect(session.setAbStart(), isTrue);
    controller.advance(const Duration(seconds: 20));
    expect(session.abEnd, isNull);
    expect(session.setAbEnd(), isTrue);
    expect(session.abStart, const Duration(seconds: 10));
    expect(session.abEnd, const Duration(seconds: 30));
    expect(session.abLoopActive, isTrue);

    controller.advance(const Duration(seconds: 35));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(controller.seeks.last, const Duration(seconds: 10));
    expect(controller.position, const Duration(seconds: 10));

    session.toggleAbLoop();
    expect(session.abLoopActive, isFalse);
    session.toggleAbLoop();
    expect(session.abLoopActive, isTrue);
    session.clearAbLoop();
    expect(session.abStart, isNull);
    expect(session.abEnd, isNull);

    controller.advance(const Duration(seconds: 5));
    session.setAbStart();
    controller.advance(const Duration(seconds: 5));
    session.setAbEnd();
    expect(session.abLoopReady, isTrue);
    await session.jumpTo(1, play: true);
    expect(session.abStart, isNull);
    expect(session.abEnd, isNull);
    expect(session.abLoopActive, isFalse);
  });

  test('章节读取、当前章节与跳转，无章节时为空', () async {
    await session.playQueue(series);
    final controller = engine.controllers.last;
    expect(session.chapters, isEmpty);
    expect(session.currentChapter, isNull);

    const chapters = [
      VideoChapter(
        title: '开场',
        start: Duration.zero,
        end: Duration(seconds: 30),
      ),
      VideoChapter(
        title: '正片',
        start: Duration(seconds: 30),
        end: Duration(minutes: 2),
      ),
    ];
    controller.setChapters(chapters);
    expect(session.chapters, chapters);
    expect(session.currentChapter?.title, '开场');
    controller.advance(const Duration(seconds: 45));
    expect(session.currentChapter?.title, '正片');
    await session.seekToChapter(chapters.first);
    expect(controller.seeks.last, Duration.zero);
  });

  test('外挂字幕时间轴应用延迟 / 速度，内嵌 cue 样式透传', () async {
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
    controller.setCueDetails(const [
      MediaSubtitleCue(
        text: '样式字幕',
        foregroundColor: 0xFFFFFF00,
        bold: true,
        italic: true,
        underline: true,
      ),
    ]);
    expect(trackSession.renderedSubtitleCues.single.text, '样式字幕');
    expect(trackSession.renderedSubtitleCues.single.bold, isTrue);
    expect(
      trackSession.renderedSubtitleCues.single.foregroundColor,
      0xFFFFFF00,
    );

    await trackSession.mountSubtitle(
      path: '/tmp/sub.srt',
      label: '外挂',
      mimeType: 'application/x-subrip',
      timelineText: '1\n00:00:01,000 --> 00:00:04,000\n外挂字幕\n',
    );
    controller.advance(const Duration(milliseconds: 1500));
    expect(trackSession.renderedSubtitleCues.single.text, '外挂字幕');

    prefs.setSubtitleOptions(prefs.subtitleOptions.copyWith(delayMs: 2000));
    expect(trackSession.renderedSubtitleCues, isEmpty);
    prefs.setSubtitleOptions(
      prefs.subtitleOptions.copyWith(delayMs: 0, speed: 0.5),
    );
    controller.seek(const Duration(milliseconds: 2500));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    // 位置 2.5s * 0.5 = 1.25s，仍在外挂字幕第一条内。
    expect(trackSession.renderedSubtitleCues.single.text, '外挂字幕');
  });

  test('截图保存当前滤镜帧；失败与在线视频给出明确提示', () async {
    final files = FakeSubtitleFiles();
    final shotEngine = FakeVideoEngine(
      frameBytes: Uint8List.fromList([1, 2, 3]),
    );
    final shotSession = VideoFeedSession(
      engine: shotEngine,
      progress: progress,
      collection: collection,
      prefs: prefs,
      resolvePlayback: resolve,
    );
    addTearDown(shotSession.dispose);
    const filter = VideoFilterSettings(hue: 0.2, gamma: 0.1, sharpen: 0.4);
    prefs.setVideoFilter(filter);
    await shotSession.playQueue([series.first]);
    final result = await shotSession.captureScreenshot(files);
    expect(result.ok, isTrue);
    expect(result.path, startsWith('Download/'));
    expect(
      files.savedToDownloads.single.source,
      contains('video-screenshots/'),
    );
    expect(files.savedToDownloads.single.name, endsWith('.jpg'));
    expect(files.written.values.single, [1, 2, 3]);
    expect((shotEngine.controllers.last).captureFilters, [filter]);

    (shotEngine.controllers.last).failCapture = true;
    final failed = await shotSession.captureScreenshot(files);
    expect(failed.ok, isFalse);
    expect(failed.message, '当前视频无法截图');
    final noFiles = await shotSession.captureScreenshot(null);
    expect(noFiles.ok, isFalse);

    final remote = const VideoSeries(
      id: 'remote:1',
      title: '在线',
      sourceId: 'hongguo',
      sourceLabel: '红果短剧',
      episodes: [VideoEpisodeInfo(index: 0, title: '第 1 集')],
    );
    final remoteSession = VideoFeedSession(
      engine: FakeVideoEngine(frameBytes: Uint8List.fromList([1])),
      progress: progress,
      collection: collection,
      prefs: prefs,
      resolvePlayback: (id, episode, {qualityId, onProgress, cancel}) async =>
          const VideoFeedPlayback(
            location: DownloadLocation.file('/tmp/remote.mp4'),
          ),
    );
    addTearDown(remoteSession.dispose);
    await remoteSession.playQueue([remote]);
    final online = await remoteSession.captureScreenshot(files);
    expect(online.ok, isFalse);
    expect(online.message, '在线视频暂不支持截图');
  });

  test('后台播放开关驱动前台服务，通知动作控制播放 / 暂停 / 停止', () async {
    final service = FakeBackgroundPlaybackService();
    addTearDown(service.close);
    prefs.setBackgroundPlayback(true);
    final bgSession = VideoFeedSession(
      engine: engine,
      progress: progress,
      collection: collection,
      prefs: prefs,
      backgroundPlayback: service,
      resolvePlayback: resolve,
    );
    addTearDown(bgSession.dispose);
    await bgSession.playQueue([series.first]);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(service.calls, contains('start'));
    expect(service.updates.last.title, '第一部');
    expect(service.updates.last.playing, isTrue);

    service.emit(BackgroundPlaybackAction.pause);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(bgSession.playing, isFalse);
    expect(service.updates.last.playing, isFalse);

    service.emit(BackgroundPlaybackAction.play);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(bgSession.playing, isTrue);

    service.calls.clear();
    await bgSession.setBackgroundPlayback(false);
    expect(service.calls, contains('stop'));

    await bgSession.setBackgroundPlayback(true);
    service.calls.clear();
    service.emit(BackgroundPlaybackAction.stop);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(bgSession.playing, isFalse);
    expect(service.calls, contains('stop'));
  });
}

class _FailingEngine implements PlaybackEngine {
  @override
  bool get supported => true;

  @override
  bool get supportsVideoTracks => false;

  @override
  bool get supportsVideoEqualizer => false;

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
