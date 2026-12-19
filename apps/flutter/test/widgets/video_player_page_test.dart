import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/playback.dart';
import 'package:chengyu_app/capabilities/player_system/player_system.dart';
import 'package:chengyu_app/features/player/video_player_models.dart';
import 'package:chengyu_app/features/player/video_player_page.dart';
import 'package:chengyu_app/features/player/video_progress_store.dart';
import 'package:chengyu_app/ui/ui.dart';

VideoPlayerItem _item(String title, String path, {VideoMediaInfo? info}) =>
    VideoPlayerItem(
      title: title,
      location: DownloadLocation.file(path),
      info: info,
    );

Future<void> _pump(
  WidgetTester tester, {
  required List<VideoPlayerItem> items,
  required _FakePlaybackEngine engine,
  _FakePlayerSystem? system,
  MemoryVideoProgressStore? progress,
  bool autoPlayNext = true,
  int initialIndex = 0,
}) async {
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
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: VideoPlayerPage(
              items: items,
              initialIndex: initialIndex,
              engine: engine,
              system: system ?? _FakePlayerSystem(),
              progressStore: progress ?? MemoryVideoProgressStore(),
              autoPlayNext: autoPlayNext,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 20));
}

void main() {
  testWidgets('打开自动播放，播放中 3 秒自动隐藏控件，点击重新显示', (tester) async {
    final engine = _FakePlaybackEngine();
    await _pump(tester, items: [_item('示例视频', '/v.mp4')], engine: engine);
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const ValueKey('fake-video-view')), findsOneWidget);
    expect(find.text('示例视频'), findsOneWidget);
    expect(find.text('00:00 / 01:00'), findsOneWidget);
    expect(find.text('1.0x'), findsOneWidget);
    final controller = engine.opened['/v.mp4']!;
    expect(controller.playCalls, 1);
    expect(controller.playing, isTrue);
    expect(find.byKey(const ValueKey('player-play')), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.byKey(const ValueKey('player-play')), findsNothing);

    await tester.tapAt(const Offset(80, 320));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('player-play')), findsOneWidget);
  });

  testWidgets('暂停保持控件显示，进度条拖动和双击左右快进快退', (tester) async {
    final engine = _FakePlaybackEngine();
    await _pump(tester, items: [_item('示例视频', '/v.mp4')], engine: engine);
    await tester.pump(const Duration(milliseconds: 50));
    final controller = engine.opened['/v.mp4']!;

    await tester.tap(find.byKey(const ValueKey('player-play')));
    await tester.pump();
    expect(controller.pauseCalls, 1);
    await tester.pump(const Duration(seconds: 4));
    expect(find.byKey(const ValueKey('player-play')), findsOneWidget);
    expect(find.text('00:00 / 01:00'), findsOneWidget);

    final progress = find.byKey(const ValueKey('player-progress'));
    await tester.tapAt(tester.getCenter(progress));
    await tester.pump();
    expect(controller.seeks.last, const Duration(seconds: 30));
    expect(find.text('00:30 / 01:00'), findsOneWidget);

    Future<void> doubleTapAt(Offset position) async {
      await tester.tapAt(position);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(position);
      await tester.pump(const Duration(milliseconds: 350));
    }

    await doubleTapAt(const Offset(70, 320));
    expect(controller.seeks.last, const Duration(seconds: 20));
    expect(find.text('快退 10 秒'), findsOneWidget);

    await doubleTapAt(const Offset(320, 320));
    expect(controller.seeks.last, const Duration(seconds: 30));
    expect(find.text('快进 10 秒'), findsOneWidget);
  });

  testWidgets('锁定后隐藏控件，点击显示解锁按钮再解除锁定', (tester) async {
    final engine = _FakePlaybackEngine();
    await _pump(tester, items: [_item('示例视频', '/v.mp4')], engine: engine);
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byKey(const ValueKey('player-lock')));
    await tester.pump();
    expect(find.byKey(const ValueKey('player-play')), findsNothing);
    expect(find.byKey(const ValueKey('player-locked')), findsOneWidget);

    await tester.tapAt(const Offset(70, 320));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('player-unlock')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('player-unlock')));
    await tester.pump();
    expect(find.byKey(const ValueKey('player-play')), findsOneWidget);
  });

  testWidgets('倍速面板、长按临时 2x 与画面比例面板', (tester) async {
    final engine = _FakePlaybackEngine();
    await _pump(tester, items: [_item('示例视频', '/v.mp4')], engine: engine);
    await tester.pump(const Duration(milliseconds: 50));
    final controller = engine.opened['/v.mp4']!;

    await tester.tap(find.byKey(const ValueKey('player-speed')));
    await tester.pump();
    expect(find.text('播放速度'), findsOneWidget);
    await tester.tap(find.text('1.5x'));
    await tester.pump();
    expect(controller.speedCalls.last, 1.5);
    expect(find.text('1.5x'), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));
    await tester.tapAt(const Offset(100, 320));
    await tester.pump(const Duration(milliseconds: 400));
    final gesture = await tester.startGesture(const Offset(90, 320));
    await tester.pump(const Duration(milliseconds: 600));
    expect(controller.speedCalls.last, 2.0);
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 100));
    expect(controller.speedCalls.last, 1.5);

    await tester.tap(find.byKey(const ValueKey('player-aspect')));
    await tester.pump();
    expect(find.text('画面比例'), findsOneWidget);
    expect(find.text('适应屏幕'), findsOneWidget);
    expect(find.text('填充裁剪'), findsOneWidget);
    await tester.tap(find.text('16:9'));
    await tester.pump();
    expect(find.text('画面比例'), findsNothing);
  });

  testWidgets('左右滑动调进度，左右半屏上下滑调亮度与音量', (tester) async {
    final engine = _FakePlaybackEngine();
    final system = _FakePlayerSystem();
    await _pump(
      tester,
      items: [_item('示例视频', '/v.mp4')],
      engine: engine,
      system: system,
    );
    await tester.pump(const Duration(milliseconds: 50));
    final controller = engine.opened['/v.mp4']!;

    final seek = await tester.startGesture(const Offset(120, 300));
    await seek.moveBy(const Offset(20, 0));
    await tester.pump();
    await seek.moveBy(const Offset(100, 0));
    await tester.pump();
    await seek.up();
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.seeks, isNotEmpty);
    expect(controller.seeks.last.inSeconds, greaterThan(0));

    final brightness = await tester.startGesture(const Offset(70, 520));
    await brightness.moveBy(const Offset(0, -20));
    await tester.pump();
    await brightness.moveBy(const Offset(0, -100));
    await tester.pump();
    await brightness.up();
    await tester.pump(const Duration(milliseconds: 50));
    expect(system.brightnessCalls, isNotEmpty);
    expect(system.brightness, greaterThan(0.5));

    final volume = await tester.startGesture(const Offset(320, 520));
    await volume.moveBy(const Offset(0, 20));
    await tester.pump();
    await volume.moveBy(const Offset(0, 100));
    await tester.pump();
    await volume.up();
    await tester.pump(const Duration(milliseconds: 50));
    expect(system.volumeCalls, isNotEmpty);
    expect(system.volume, lessThan(0.5));
  });

  testWidgets('续播提示，播完自动播放队列下一项', (tester) async {
    final engine = _FakePlaybackEngine();
    final progress = MemoryVideoProgressStore()
      ..positions['file:/v1.mp4'] = const Duration(seconds: 12);
    await _pump(
      tester,
      items: [_item('第一项', '/v1.mp4'), _item('第二项', '/v2.mp4')],
      engine: engine,
      progress: progress,
    );
    await tester.pump(const Duration(milliseconds: 50));
    final first = engine.opened['/v1.mp4']!;
    expect(first.seeks.last, const Duration(seconds: 12));
    expect(find.text('已从 00:12 继续'), findsOneWidget);
    expect(find.text('1 / 2'), findsNothing);

    first.complete();
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pump(const Duration(milliseconds: 50));
    expect(engine.opened['/v2.mp4'], isNotNull);
    expect(engine.opened['/v2.mp4']!.playCalls, 1);
    expect(find.text('第二项'), findsOneWidget);
  });

  testWidgets('更多面板展示文件信息、方向和播放队列并可切换队列', (tester) async {
    final engine = _FakePlaybackEngine();
    final item = _item(
      '带信息视频',
      '/v1.mp4',
      info: VideoMediaInfo(
        duration: const Duration(seconds: 60),
        width: 1920,
        height: 1080,
        sizeBytes: 2 * 1024 * 1024,
        modifiedAt: DateTime(2026, 12, 18, 10, 30),
        folder: 'Download/chengyu/',
      ),
    );
    await _pump(tester, items: [item, _item('第二项', '/v2.mp4')], engine: engine);
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byKey(const ValueKey('player-more')));
    await tester.pump();
    expect(find.text('文件信息'), findsOneWidget);
    expect(find.text('1920×1080'), findsOneWidget);
    expect(find.text('2.0 MB'), findsOneWidget);
    expect(find.text('Download/chengyu/'), findsOneWidget);
    expect(find.text('屏幕方向'), findsOneWidget);
    expect(find.text('播放队列'), findsOneWidget);
    expect(find.text('第二项'), findsOneWidget);

    await tester.tap(find.text('第二项'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(engine.opened['/v2.mp4'], isNotNull);
    expect(find.text('第二项'), findsOneWidget);
  });

  testWidgets('文件缺失提示并可重试，切后台暂停播放', (tester) async {
    final engine = _FakePlaybackEngine();
    engine.failLocations.add('/missing.mp4');
    await _pump(tester, items: [_item('缺失视频', '/missing.mp4')], engine: engine);
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('文件已不存在或无法打开'), findsOneWidget);

    engine.failLocations.clear();
    await tester.tap(find.byKey(const ValueKey('player-retry')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const ValueKey('fake-video-view')), findsOneWidget);
    final controller = engine.opened['/missing.mp4']!;
    expect(controller.playing, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(controller.playing, isFalse);
    expect(controller.pauseCalls, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
  });
}

class _FakePlaybackController extends MediaPlaybackController {
  @override
  double? get aspectRatio => 16 / 9;

  bool _playing = false;
  Duration _position = Duration.zero;
  double _speed = 1.0;
  bool _completed = false;
  final bool _buffering = false;
  bool closed = false;
  int playCalls = 0;
  int pauseCalls = 0;
  final List<Duration> seeks = [];
  final List<double> speedCalls = [];
  final List<double> volumeCalls = [];

  @override
  bool get playing => _playing;

  @override
  Duration get position => _position;

  @override
  Duration get duration => const Duration(seconds: 60);

  @override
  double get speed => _speed;

  @override
  bool get buffering => _buffering;

  @override
  bool get completed => _completed;

  @override
  Widget buildVideoView(BuildContext context) =>
      const SizedBox(key: ValueKey('fake-video-view'));

  @override
  Future<void> play() async {
    playCalls += 1;
    _playing = true;
    _completed = false;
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
  Future<void> setSpeed(double speed) async {
    speedCalls.add(speed);
    _speed = speed;
    notifyListeners();
  }

  @override
  Future<void> setVolume(double volume) async {
    volumeCalls.add(volume);
    notifyListeners();
  }

  void complete() {
    _playing = false;
    _completed = true;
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
  Future<MediaPlaybackController> openAudio(DownloadLocation location) =>
      Future.error(UnimplementedError());

  @override
  Future<Uint8List?> loadImage(DownloadLocation location) async => null;
}

class _FakePlayerSystem implements PlayerSystem {
  double brightness = 0.5;
  double volume = 0.5;
  final List<double> brightnessCalls = [];
  final List<double> volumeCalls = [];

  @override
  Future<double> getBrightness() async => brightness;

  @override
  Future<void> setBrightness(double value) async {
    brightness = value;
    brightnessCalls.add(value);
  }

  @override
  Future<void> resetBrightness() async {
    brightness = 0.5;
  }

  @override
  Future<double> getVolume() async => volume;

  @override
  Future<void> setVolume(double value) async {
    volume = value;
    volumeCalls.add(value);
  }
}
