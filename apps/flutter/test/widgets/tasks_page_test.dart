import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/capabilities/playback/playback.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/core/media/plan.dart';
import 'package:chengyu_app/features/media/media_viewer_page.dart';
import 'package:chengyu_app/features/media/playable.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/media/tasks_page.dart';
import 'package:chengyu_app/features/music/player/music_player_page.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/features/video/player/video_series_player.dart';
import 'package:chengyu_app/features/video/session/video_progress_store.dart';
import 'package:chengyu_app/ui/ui.dart';

MediaPlayable _playable(MediaPlayableKind kind, String name, String location) =>
    MediaPlayable(
      kind: kind,
      name: name,
      location: DownloadLocation.file(location),
    );

MediaHistoryEntry _doneEntry({
  required String title,
  List<MediaPlayable> playables = const [],
  int files = 0,
  int bytes = 0,
  String author = '',
  int? durationMs,
  String platform = 'douyin',
  String kind = 'video',
}) {
  return MediaHistoryEntry(
    title: title,
    platform: platform,
    kind: kind,
    state: TaskPhase.done,
    createdAt: DateTime(2026, 12, 16, 10),
    files: files,
    bytes: bytes,
    author: author.isEmpty ? null : author,
    durationMs: durationMs,
    playables: playables,
  );
}

Future<void> _pumpTasks(
  WidgetTester tester,
  MediaTaskStore store, {
  PlaybackEngine? playback,
  MusicPlaybackSession? musicSession,
  VoidCallback? onVideoPlaybackStarted,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final session =
      musicSession ??
      MusicPlaybackSession(
        engine: playback ?? _FakePlaybackEngine(),
        progressStore: MemoryMusicProgressStore(),
        sessionStore: MemoryMusicSessionStore(),
        audioFocus: const NoopAudioFocusService(),
      );
  if (musicSession == null) addTearDown(session.dispose);
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: true,
      child: AppThemeScope(
        theme: defaultTheme,
        child: AppUiScope(
          slots: AppUiSlots.empty,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: TasksPage(
              store: store,
              playback: playback,
              progressStore: MemoryVideoProgressStore(),
              musicSession: session,
              onVideoPlaybackStarted: onVideoPlaybackStarted,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _iconButton(String label) => find.byWidgetPredicate(
  (widget) => widget is PixelIconButton && widget.label == label,
);

void main() {
  testWidgets('已完成任务卡显示头部、文件统计与已下载类型按钮，并可按类型打开', (tester) async {
    final engine = _FakePlaybackEngine();
    final store = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(store.dispose);
    store.entries.add(
      _doneEntry(
        title: '少爷又在玩贴纸',
        author: '寻找有缘人',
        durationMs: 15000,
        files: 1,
        bytes: 2831155,
        playables: [
          _playable(MediaPlayableKind.video, '视频.mp4', '/v.mp4'),
          _playable(MediaPlayableKind.audio, '音频.m4a', '/a.m4a'),
          _playable(MediaPlayableKind.image, '封面.jpg', '/cover.jpg'),
        ],
      ),
    );

    await _pumpTasks(tester, store, playback: engine);

    expect(find.text('少爷又在玩贴纸'), findsOneWidget);
    expect(find.text('寻找有缘人'), findsOneWidget);
    expect(find.text('抖音'), findsOneWidget);
    expect(find.text('00:15'), findsOneWidget);
    expect(find.text('3 个文件 · 2.7 MB'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('3 个文件 · 2.7 MB'),
        matching: find.byType(PixelWell),
      ),
      findsNothing,
    );
    final stats = tester.widget<Text>(find.text('3 个文件 · 2.7 MB'));
    expect(
      stats.style?.fontSize,
      lessThan(defaultTheme.tokens.type.button.fontSize!),
    );

    final historyButtons = [
      for (final button in tester.widgetList<PixelButton>(
        find.byType(PixelButton),
      ))
        if (button.label != '清空历史' && button.label != '打开下载') button.label,
    ];
    expect(historyButtons, ['图片', '音频', '视频']);

    final panelRect = tester.getRect(find.byType(PixelPanel));
    final videoRect = tester.getRect(find.widgetWithText(PixelButton, '视频'));
    expect(
      videoRect.right,
      closeTo(
        panelRect.right - defaultTheme.tokens.metrics.panelPadding.right,
        3,
      ),
    );

    Future<void> openButton(String label) async {
      await tester.tap(find.widgetWithText(PixelButton, label));
      await tester.pumpAndSettle();
    }

    await openButton('视频');
    expect(find.byType(VideoSeriesPlayer), findsOneWidget);
    final videoPage = tester.widget<VideoSeriesPlayer>(
      find.byType(VideoSeriesPlayer),
    );
    expect(videoPage.session.queue.map((item) => item.title), ['视频.mp4']);
    expect(engine.videoLocations, ['/v.mp4']);
    expect(find.byType(PixelChoiceChip), findsNothing);
    await tester.tap(find.byKey(const ValueKey('video-series-back')));
    await tester.pumpAndSettle();
    expect(find.byType(TasksPage), findsOneWidget);

    await openButton('音频');
    expect(find.byType(MusicPlayerPage), findsOneWidget);
    final musicPage = tester.widget<MusicPlayerPage>(
      find.byType(MusicPlayerPage),
    );
    expect(musicPage.session.queue.map((track) => track.fileName), ['音频.m4a']);
    expect(musicPage.session.currentTrack?.title, '少爷又在玩贴纸');
    expect(musicPage.session.currentTrack?.artist, '寻找有缘人');
    expect(engine.audioLocations, ['/a.m4a']);
    await tester.tap(find.byKey(const ValueKey('music-collapse')));
    await tester.pumpAndSettle();
    expect(find.byType(TasksPage), findsOneWidget);

    await openButton('图片');
    expect(find.byType(MediaViewerPage), findsOneWidget);
    expect(
      tester
          .widget<MediaViewerPage>(find.byType(MediaViewerPage))
          .items
          .map((item) => item.kind),
      [MediaPlayableKind.image],
    );
    expect(engine.imageLocations, ['/cover.jpg']);
    await tester.tap(_iconButton('返回'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('少爷又在玩贴纸'));
    await tester.pumpAndSettle();
    expect(find.byType(VideoSeriesPlayer), findsOneWidget);
    final defaultPage = tester.widget<VideoSeriesPlayer>(
      find.byType(VideoSeriesPlayer),
    );
    expect(defaultPage.session.queue.map((item) => item.title), ['视频.mp4']);
  });

  testWidgets('下载历史音频按钮用任务内全部音频替换队列并打开播放器；视频开始播放时暂停音乐', (tester) async {
    final engine = _FakePlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    await session.playQueue([
      const MusicTrack(
        title: '正在播放',
        location: DownloadLocation.file('/old.m4a'),
      ),
    ], startIndex: 0);
    expect(session.playing, isTrue);

    final store = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(store.dispose);
    store.entries.add(
      _doneEntry(
        title: '多音频作品',
        author: '作者',
        playables: [
          _playable(MediaPlayableKind.audio, '音频一.m4a', '/a1.m4a'),
          _playable(MediaPlayableKind.audio, '音频二.m4a', '/a2.m4a'),
          _playable(MediaPlayableKind.video, '视频.mp4', '/v.mp4'),
        ],
      ),
    );
    await _pumpTasks(
      tester,
      store,
      playback: engine,
      musicSession: session,
      onVideoPlaybackStarted: () => session.pause(),
    );

    await tester.tap(find.widgetWithText(PixelButton, '音频'));
    await tester.pumpAndSettle();
    expect(find.byType(MusicPlayerPage), findsOneWidget);
    expect(session.queue.map((track) => track.fileName), [
      '音频一.m4a',
      '音频二.m4a',
    ]);
    expect(session.currentTrack?.fileName, '音频一.m4a');
    expect(session.currentTrack?.title, '多音频作品');
    expect(engine.audioLocations.last, '/a1.m4a');
    expect(engine.audioLocations, contains('/old.m4a'));

    await tester.tap(find.byKey(const ValueKey('music-collapse')));
    await tester.pumpAndSettle();
    expect(session.playing, isTrue);
    await tester.tap(find.widgetWithText(PixelButton, '视频'));
    await tester.pumpAndSettle();
    expect(find.byType(VideoSeriesPlayer), findsOneWidget);
    expect(session.playing, isFalse);
    expect(session.currentTrack?.fileName, '音频一.m4a');
  });

  testWidgets('类型按钮只显示已下载的类型，旧记录和失败 / 取消记录不显示', (tester) async {
    final store = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(store.dispose);
    store.entries.addAll([
      _doneEntry(
        title: '只有视频',
        files: 1,
        bytes: 100,
        playables: [_playable(MediaPlayableKind.video, '视频.mp4', '/v.mp4')],
      ),
      _doneEntry(
        title: '一堆图片',
        kind: 'images',
        files: 1,
        bytes: 12 * 100,
        playables: [
          for (var index = 0; index < 12; index += 1)
            _playable(MediaPlayableKind.image, '$index.jpg', '/$index.jpg'),
        ],
      ),
      _doneEntry(title: '旧记录', files: 2, bytes: 2048),
      MediaHistoryEntry(
        title: '失败记录',
        platform: 'kuaishou',
        kind: 'video',
        state: TaskPhase.failed,
        createdAt: DateTime(2026, 12, 15, 10),
      ),
      MediaHistoryEntry(
        title: '取消记录',
        platform: 'bilibili',
        kind: 'video',
        state: TaskPhase.canceled,
        createdAt: DateTime(2026, 12, 14, 10),
      ),
    ]);

    await _pumpTasks(tester, store);

    expect(find.widgetWithText(PixelButton, '视频'), findsOneWidget);
    expect(find.widgetWithText(PixelButton, '图片'), findsOneWidget);
    expect(find.widgetWithText(PixelButton, '音频'), findsNothing);
    expect(find.text('1 个文件 · 100 B'), findsOneWidget);
    expect(find.text('12 个文件 · 1.2 KB'), findsOneWidget);
    expect(find.text('2 个文件 · 2 KB'), findsOneWidget);

    // 旧记录没有可播放位置，卡片不可点击。
    expect(find.text('失败'), findsOneWidget);
    expect(find.text('已取消'), findsOneWidget);
    await tester.tap(find.text('旧记录'));
    await tester.pumpAndSettle();
    expect(find.byType(MediaViewerPage), findsNothing);
    expect(find.byType(VideoSeriesPlayer), findsNothing);
    await tester.tap(find.text('失败记录'));
    await tester.pumpAndSettle();
    expect(find.byType(MediaViewerPage), findsNothing);
    expect(find.byType(VideoSeriesPlayer), findsNothing);
  });

  testWidgets('进行中 / 已暂停任务卡使用统一头部并保留进度与操作', (tester) async {
    final store = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(store.dispose);
    final plan = const MediaPlan(
      platform: 'douyin',
      kind: MediaPlanKind.video,
      title: '暂停作品',
      format: 'progressive',
      requiresMerge: false,
      authRequired: false,
      notices: [],
      author: '暂停作者',
      durationMs: 15000,
      assets: [
        MediaAsset(
          index: 0,
          role: MediaAssetRole.video,
          label: '1080p',
          fileName: '暂停作品.mp4',
          url: 'https://cdn/video.mp4',
        ),
      ],
    );
    store.tasks.add(
      MediaTask(
          id: 'paused-1',
          plan: plan,
          selectedIndices: {0},
          createdAt: DateTime(2026, 12, 16, 10),
        )
        ..phase = TaskPhase.paused
        ..progress = 0.42
        ..savedFiles = 2
        ..bytes = 2048,
    );

    await _pumpTasks(tester, store);

    expect(find.text('暂停作品'), findsOneWidget);
    expect(find.text('暂停作者'), findsOneWidget);
    expect(find.text('抖音'), findsOneWidget);
    expect(find.text('00:15'), findsOneWidget);
    expect(find.text('已暂停 42%'), findsOneWidget);
    expect(find.widgetWithText(PixelButton, '继续'), findsOneWidget);
    expect(find.widgetWithText(PixelButton, '取消'), findsOneWidget);
    expect(find.widgetWithText(PixelButton, '暂停'), findsNothing);
    expect(find.text('2 个文件 · 2 KB'), findsOneWidget);
    expect(find.widgetWithText(PixelButton, '视频'), findsNothing);
    expect(find.widgetWithText(PixelButton, '图片'), findsNothing);
    expect(find.widgetWithText(PixelButton, '音频'), findsNothing);
  });
}

class _FakePlaybackController extends MediaPlaybackController {
  @override
  double? get aspectRatio => 16 / 9;

  bool _playing = false;
  Duration _position = Duration.zero;

  @override
  bool get playing => _playing;

  @override
  Duration get position => _position;

  @override
  Duration get duration => const Duration(seconds: 60);

  @override
  Widget buildVideoView(BuildContext context) =>
      const SizedBox(key: ValueKey('fake-video-view'));

  @override
  Future<void> play() async {
    _playing = true;
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    _playing = false;
    notifyListeners();
  }

  @override
  Future<void> seek(Duration position) async {
    _position = position;
    notifyListeners();
  }

  @override
  Future<void> close() async {
    dispose();
  }
}

class _FakePlaybackEngine implements PlaybackEngine {
  final List<String> videoLocations = [];
  final List<String> audioLocations = [];
  final List<String> imageLocations = [];

  @override
  bool get supported => true;

  @override
  bool get supportsVideoTracks => false;

  @override
  bool get supportsVideoEqualizer => false;

  @override
  Future<MediaPlaybackController> openVideo(DownloadLocation location) async {
    videoLocations.add(location.value);
    return _FakePlaybackController();
  }

  @override
  Future<MediaPlaybackController> openAudio(DownloadLocation location) async {
    audioLocations.add(location.value);
    return _FakePlaybackController();
  }

  @override
  Future<Uint8List?> loadImage(DownloadLocation location) async {
    imageLocations.add(location.value);
    return null;
  }
}

class _NoopRunner implements MediaTaskRunner {
  @override
  bool get supportsAudioExtraction => true;

  @override
  bool get supportsClip => true;

  @override
  Future<void> run(
    MediaTask task, {
    required CancelToken cancel,
    required void Function() onUpdate,
  }) async {}
}

class _NullHistory implements MediaHistorySink {
  @override
  Future<List<MediaHistoryEntry>> load({
    int offset = 0,
    int limit = MediaTaskStore.pageSize,
  }) async => const [];

  @override
  Future<void> add(MediaHistoryEntry entry) async {}

  @override
  Future<void> clear() async {}
}
