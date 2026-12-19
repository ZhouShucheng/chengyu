import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/playback.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/features/media/media_viewer_page.dart';
import 'package:chengyu_app/features/media/playable.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/media/tasks_page.dart';
import 'package:chengyu_app/ui/ui.dart';

MediaPlayable _playable(MediaPlayableKind kind, String name, String location) =>
    MediaPlayable(
      kind: kind,
      name: name,
      location: DownloadLocation.file(location),
    );

Future<void> _pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: true,
      child: AppThemeScope(
        theme: defaultTheme,
        child: AppUiScope(
          slots: AppUiSlots.empty,
          child: MaterialApp(debugShowCheckedModeBanner: false, home: home),
        ),
      ),
    ),
  );
}

Future<void> _pumpViewer(
  WidgetTester tester, {
  required List<MediaPlayable> items,
  required _FakePlaybackEngine engine,
  String title = '示例作品',
}) async {
  await _pump(
    tester,
    MediaViewerPage(title: title, items: items, engine: engine),
  );
  await tester.pump();
  await tester.pump();
}

Finder _iconButton(String label) => find.byWidgetPredicate(
  (widget) => widget is PixelIconButton && widget.label == label,
);

void main() {
  testWidgets('视频播放、拖动进度并在同类型视频间切换', (tester) async {
    final engine = _FakePlaybackEngine();
    final first = _playable(MediaPlayableKind.video, '视频 1.mp4', '/v1.mp4');
    final second = _playable(MediaPlayableKind.video, '视频 2.mp4', '/v2.mp4');

    await _pumpViewer(tester, items: [first, second], engine: engine);
    await tester.pumpAndSettle();

    expect(find.byType(PixelChoiceChip), findsNothing);
    expect(find.text('1 / 2'), findsOneWidget);
    expect(find.byKey(const ValueKey('fake-video-view')), findsOneWidget);
    expect(find.text('00:00 / 01:00'), findsOneWidget);
    final firstController = engine.opened['/v1.mp4']!;
    expect(firstController.playCalls, 0);

    await tester.tap(_iconButton('播放'));
    await tester.pump();
    expect(firstController.playCalls, 1);
    expect(firstController.playing, isTrue);
    expect(_iconButton('暂停'), findsOneWidget);

    final slider = tester.getRect(find.byType(PixelSlider));
    await tester.tapAt(slider.center);
    await tester.pump();
    expect(firstController.seeks.last, const Duration(seconds: 30));
    expect(find.text('00:30 / 01:00'), findsOneWidget);

    await tester.tap(_iconButton('下一项'));
    await tester.pumpAndSettle();
    expect(firstController.closed, isTrue);
    expect(engine.opened['/v2.mp4'], isNotNull);
    expect(find.text('2 / 2'), findsOneWidget);
    expect(find.byKey(const ValueKey('fake-video-view')), findsOneWidget);

    final secondController = engine.opened['/v2.mp4']!;
    await tester.tap(_iconButton('上一项'));
    await tester.pumpAndSettle();
    expect(secondController.closed, isTrue);
    expect(find.text('1 / 2'), findsOneWidget);
    expect(engine.opened['/v1.mp4'], isNot(same(firstController)));
    expect(find.byKey(const ValueKey('fake-video-view')), findsOneWidget);
  });

  testWidgets('独立音频单类型播放，不显示视频或图片选项', (tester) async {
    final engine = _FakePlaybackEngine();
    final audio = _playable(MediaPlayableKind.audio, '音频.mp4', '/a.m4a');

    await _pumpViewer(tester, items: [audio], engine: engine);
    await tester.pumpAndSettle();

    expect(find.byType(PixelChoiceChip), findsNothing);
    expect(find.text('音频.mp4'), findsOneWidget);
    expect(find.byKey(const ValueKey('fake-video-view')), findsNothing);
    final controller = engine.opened['/a.m4a']!;
    await tester.tap(_iconButton('播放'));
    await tester.pump();
    expect(controller.playCalls, 1);
    expect(controller.playing, isTrue);
  });

  testWidgets('文件缺失时提示并可重试，切后台暂停播放', (tester) async {
    final engine = _FakePlaybackEngine();
    final video = _playable(MediaPlayableKind.video, '缺失.mp4', '/missing.mp4');
    engine.failLocations.add('/missing.mp4');

    await _pumpViewer(tester, items: [video], engine: engine);
    await tester.pumpAndSettle();
    expect(find.text('文件已不存在或无法打开'), findsOneWidget);

    engine.failLocations.clear();
    await tester.tap(find.widgetWithText(PixelButton, '重试'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fake-video-view')), findsOneWidget);

    final controller = engine.opened['/missing.mp4']!;
    await tester.tap(_iconButton('播放'));
    await tester.pump();
    expect(controller.playing, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(controller.playing, isFalse);
    expect(controller.pauseCalls, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
  });

  testWidgets('多图左右滑动翻页并同步当前图片', (tester) async {
    final engine = _FakePlaybackEngine();
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );
    engine.images['/1.png'] = Uint8List.fromList(png);
    engine.images['/2.png'] = Uint8List.fromList(png);
    final first = _playable(MediaPlayableKind.image, '1.png', '/1.png');
    final second = _playable(MediaPlayableKind.image, '2.png', '/2.png');

    await _pumpViewer(tester, items: [first, second], engine: engine);
    await tester.pumpAndSettle();

    expect(find.byType(PixelChoiceChip), findsNothing);
    expect(find.text('1 / 2'), findsNothing);
    final pager = find.byKey(const ValueKey('media-image-pager'));
    expect(pager, findsOneWidget);
    expect(tester.widget<PageView>(pager).controller?.page, closeTo(0, 0.001));

    await tester.drag(pager, const Offset(-300, 0));
    await tester.pumpAndSettle();

    expect(tester.widget<PageView>(pager).controller?.page, closeTo(1, 0.001));
  });

  testWidgets('图片缺失时显示错误占位', (tester) async {
    final engine = _FakePlaybackEngine();
    final image = _playable(MediaPlayableKind.image, '缺失.png', '/missing.png');

    await _pumpViewer(tester, items: [image], engine: engine);
    await tester.pumpAndSettle();

    expect(find.text('图片已不存在或无法打开'), findsOneWidget);
  });

  testWidgets('点击已完成且有位置的历史记录打开查看器，旧记录不可点', (tester) async {
    final engine = _FakePlaybackEngine();
    final store = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullHistory(),
    );
    addTearDown(store.dispose);
    store.entries.addAll([
      MediaHistoryEntry(
        title: '可播放作品',
        platform: 'bilibili',
        kind: 'video',
        state: TaskPhase.done,
        createdAt: DateTime(2026, 12, 16, 10),
        files: 1,
        bytes: 1024,
        playables: [_playable(MediaPlayableKind.video, '视频.mp4', '/v.mp4')],
      ),
      MediaHistoryEntry(
        title: '旧记录',
        platform: 'douyin',
        kind: 'images',
        state: TaskPhase.done,
        createdAt: DateTime(2026, 12, 15, 10),
        files: 2,
        bytes: 2048,
      ),
      MediaHistoryEntry(
        title: '失败记录',
        platform: 'kuaishou',
        kind: 'video',
        state: TaskPhase.failed,
        createdAt: DateTime(2026, 12, 14, 10),
        files: 0,
        bytes: 0,
        playables: [_playable(MediaPlayableKind.video, '片段.mp4', '/f.mp4')],
      ),
    ]);

    await _pump(tester, TasksPage(store: store, playback: engine));
    await tester.pumpAndSettle();

    await tester.tap(find.text('可播放作品'));
    await tester.pumpAndSettle();
    expect(find.byType(MediaViewerPage), findsOneWidget);
    expect(engine.opened['/v.mp4'], isNotNull);

    await tester.tap(_iconButton('返回'));
    await tester.pumpAndSettle();
    expect(find.byType(MediaViewerPage), findsNothing);

    await tester.tap(find.text('旧记录'));
    await tester.pumpAndSettle();
    expect(find.byType(MediaViewerPage), findsNothing);

    await tester.tap(find.text('失败记录'));
    await tester.pumpAndSettle();
    expect(find.byType(MediaViewerPage), findsNothing);
    expect(store.entries.first.canPlay, isTrue);
    expect(store.entries[1].canPlay, isFalse);
    expect(store.entries[2].canPlay, isFalse);
  });
}

class _FakePlaybackController extends MediaPlaybackController {
  _FakePlaybackController({this.aspectRatio = 16 / 9});

  @override
  final double? aspectRatio;

  bool _playing = false;
  Duration _position = Duration.zero;
  bool closed = false;
  int playCalls = 0;
  int pauseCalls = 0;
  final List<Duration> seeks = [];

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
    playCalls += 1;
    _playing = true;
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    pauseCalls += 1;
    _playing = false;
    notifyListeners();
  }

  @override
  Future<void> seek(Duration position) async {
    seeks.add(position);
    _position = position;
    notifyListeners();
  }

  @override
  Future<void> close() async {
    if (closed) return;
    closed = true;
    dispose();
  }
}

class _FakePlaybackEngine implements PlaybackEngine {
  final Map<String, _FakePlaybackController> opened = {};
  final Set<String> failLocations = {};
  final Map<String, Uint8List?> images = {};

  @override
  bool get supported => true;

  @override
  Future<MediaPlaybackController> openVideo(DownloadLocation location) async {
    if (failLocations.contains(location.value)) {
      throw StateError('missing');
    }
    final controller = _FakePlaybackController();
    opened[location.value] = controller;
    return controller;
  }

  @override
  Future<MediaPlaybackController> openAudio(DownloadLocation location) async {
    if (failLocations.contains(location.value)) {
      throw StateError('missing');
    }
    final controller = _FakePlaybackController(aspectRatio: null);
    opened[location.value] = controller;
    return controller;
  }

  @override
  Future<Uint8List?> loadImage(DownloadLocation location) async =>
      images[location.value];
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
