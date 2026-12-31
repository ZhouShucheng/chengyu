import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/playback.dart';
import 'package:chengyu_app/capabilities/player_system/player_system.dart';
import 'package:chengyu_app/capabilities/video_library/video_library.dart';
import 'package:chengyu_app/features/video/player/video_series_player.dart';
import 'package:chengyu_app/features/video/session/video_progress_store.dart';
import 'package:chengyu_app/features/video_library/video_library_page.dart';
import 'package:chengyu_app/ui/ui.dart';

LocalVideoItem _video(
  String id,
  String name, {
  String folder = 'Download/chengyu/',
  Duration duration = const Duration(seconds: 60),
  int size = 1024 * 1024,
  int width = 1920,
  int height = 1080,
  DateTime? modified,
}) => LocalVideoItem(
  id: id,
  uri: 'content://media/external/video/media/$id',
  name: name,
  duration: duration,
  sizeBytes: size,
  width: width,
  height: height,
  modifiedAt: modified ?? DateTime(2026, 12, 18, 10),
  folder: folder,
);

Future<void> _pump(
  WidgetTester tester, {
  required _FakeVideoLibrary library,
  _FakePlaybackEngine? engine,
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
            home: Scaffold(
              body: LocalVideoLibraryPage(
                library: library,
                playback: engine ?? _FakePlaybackEngine(),
                playerSystem: _FakePlayerSystem(),
                progressStore: MemoryVideoProgressStore(),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('权限被拒绝显示说明，授权后加载视频网格', (tester) async {
    final library = _FakeVideoLibrary(
      permission: VideoLibraryPermission.denied,
      requestResult: VideoLibraryPermission.denied,
      items: [_video('1', '海边旅行.mp4')],
    );
    await _pump(tester, library: library);
    expect(find.text('允许访问本机视频'), findsOneWidget);

    library.requestResult = VideoLibraryPermission.granted;
    await tester.tap(find.widgetWithText(PixelButton, '去授权'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('海边旅行'), findsOneWidget);
    expect(find.text('共 1 个视频'), findsOneWidget);
  });

  testWidgets('网格展示缩略图与时长，支持搜索、排序与刷新', (tester) async {
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );
    final library = _FakeVideoLibrary(
      items: [
        _video(
          'b',
          'B 方案.mp4',
          modified: DateTime(2026, 12, 18),
          size: 2 * 1024 * 1024,
        ),
        _video(
          'a',
          'A 旅行.mp4',
          modified: DateTime(2026, 12, 17),
          size: 1024 * 1024,
          duration: const Duration(seconds: 125),
        ),
      ],
      thumbnails: {
        'content://media/external/video/media/a': Uint8List.fromList(png),
      },
    );
    await _pump(tester, library: library);

    expect(find.text('共 2 个视频'), findsOneWidget);
    expect(find.text('B 方案'), findsOneWidget);
    expect(find.text('A 旅行'), findsOneWidget);
    expect(find.text('02:05'), findsOneWidget);
    expect(library.thumbnailCalls, isNotEmpty);

    // 默认按修改时间倒序：B 在左，A 在右。
    final bBefore = tester.getTopLeft(
      find.byKey(const ValueKey('local-video-b')),
    );
    final aBefore = tester.getTopLeft(
      find.byKey(const ValueKey('local-video-a')),
    );
    expect(bBefore.dx, lessThan(aBefore.dx));

    await tester.tap(find.byKey(const ValueKey('video-library-sort')));
    await tester.pumpAndSettle();
    expect(find.text('排序方式'), findsOneWidget);
    await tester.tap(find.text('按名称'));
    await tester.pumpAndSettle();
    final aAfter = tester.getTopLeft(
      find.byKey(const ValueKey('local-video-a')),
    );
    final bAfter = tester.getTopLeft(
      find.byKey(const ValueKey('local-video-b')),
    );
    expect(aAfter.dx, lessThan(bAfter.dx));

    await tester.enterText(find.byType(TextField), '旅行');
    await tester.pump();
    expect(find.byKey(const ValueKey('local-video-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('local-video-b')), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();

    final callsBefore = library.listCalls;
    await tester.tap(find.byKey(const ValueKey('video-library-refresh')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(library.listCalls, callsBefore + 1);
  });

  testWidgets('点击视频打开默认竖屏播放器只播选中这一部，长按查看文件信息', (tester) async {
    final engine = _FakePlaybackEngine();
    final library = _FakeVideoLibrary(
      items: [
        _video('1', '第一段.mp4', modified: DateTime(2026, 12, 18, 12)),
        _video(
          '2',
          '第二段.mp4',
          modified: DateTime(2026, 12, 18, 11),
          width: 1280,
          height: 720,
        ),
      ],
    );
    await _pump(tester, library: library, engine: engine);

    await tester.longPress(find.byKey(const ValueKey('local-video-1')));
    await tester.pumpAndSettle();
    expect(find.text('文件信息'), findsOneWidget);
    expect(find.text('第一段.mp4'), findsOneWidget);
    expect(find.text('1920×1080'), findsOneWidget);
    expect(find.text('Download/chengyu/'), findsOneWidget);
    await tester.tap(find.widgetWithText(PixelButton, '关闭'));
    await tester.pumpAndSettle();

    final callsBefore = library.listCalls;
    await tester.tap(find.byKey(const ValueKey('local-video-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(VideoSeriesPlayer), findsOneWidget);
    final page = tester.widget<VideoSeriesPlayer>(
      find.byType(VideoSeriesPlayer),
    );
    expect(page.session.queue.map((item) => item.title), ['第一段']);
    expect(page.session.index, 0);
    expect(engine.opened, contains('content://media/external/video/media/1'));

    await tester.tap(find.byKey(const ValueKey('video-series-back')));
    await tester.pumpAndSettle();
    expect(find.byType(VideoSeriesPlayer), findsNothing);
    expect(library.listCalls, callsBefore + 1);
  });

  testWidgets('不支持系统媒体库的平台显示空态', (tester) async {
    final library = _FakeVideoLibrary(supported: false);
    await _pump(tester, library: library);
    expect(find.text('当前平台不支持本地视频库。'), findsOneWidget);
  });
}

class _FakeVideoLibrary implements VideoLibrary {
  _FakeVideoLibrary({
    this.supported = true,
    this.permission = VideoLibraryPermission.granted,
    this.requestResult = VideoLibraryPermission.granted,
    this.items = const [],
    this.thumbnails = const {},
  });

  @override
  final bool supported;

  VideoLibraryPermission permission;
  VideoLibraryPermission requestResult;
  List<LocalVideoItem> items;
  final Map<String, Uint8List?> thumbnails;
  int listCalls = 0;
  final List<String> thumbnailCalls = [];

  @override
  Future<VideoLibraryPermission> permissionStatus() async => permission;

  @override
  Future<VideoLibraryPermission> requestPermission() async {
    permission = requestResult;
    return permission;
  }

  @override
  Future<void> openSettings() async {}

  @override
  Future<List<LocalVideoItem>> listVideos() async {
    listCalls += 1;
    return items;
  }

  @override
  Future<Uint8List?> loadThumbnail(
    String uri, {
    int width = 320,
    int height = 320,
  }) async {
    thumbnailCalls.add(uri);
    return thumbnails[uri];
  }
}

class _FakePlaybackController extends MediaPlaybackController {
  bool _playing = false;

  @override
  double? get aspectRatio => 16 / 9;

  @override
  bool get playing => _playing;

  @override
  Duration get position => Duration.zero;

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
  Future<void> seek(Duration position) async {}

  @override
  Future<void> close() async {
    dispose();
  }
}

class _FakePlaybackEngine implements PlaybackEngine {
  final Set<String> opened = {};

  @override
  bool get supported => true;

  @override
  bool get supportsVideoTracks => false;

  @override
  bool get supportsVideoEqualizer => false;

  @override
  Future<MediaPlaybackController> openVideo(DownloadLocation location) async {
    opened.add(location.value);
    return _FakePlaybackController();
  }

  @override
  Future<MediaPlaybackController> openAudio(DownloadLocation location) =>
      Future.error(UnimplementedError());

  @override
  Future<Uint8List?> loadImage(DownloadLocation location) async => null;
}

class _FakePlayerSystem implements PlayerSystem {
  @override
  Future<double> getBrightness() async => 0.5;

  @override
  Future<void> setBrightness(double value) async {}

  @override
  Future<void> resetBrightness() async {}

  @override
  Future<double> getVolume() async => 0.5;

  @override
  Future<void> setVolume(double value) async {}

  @override
  Future<void> lockPortrait() async {}

  @override
  Future<void> lockLandscape() async {}

  @override
  Future<void> restoreOrientation() async {}

  @override
  Future<void> setImmersive(bool immersive) async {}

  @override
  Future<bool> supportsPictureInPicture() async => false;

  @override
  Future<bool> enterPictureInPicture({required double aspectRatio}) async =>
      false;

  @override
  Stream<bool> get pictureInPictureChanges => const Stream<bool>.empty();
}
