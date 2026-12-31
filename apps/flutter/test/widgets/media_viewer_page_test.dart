import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/playback.dart';
import 'package:chengyu_app/features/media/media_viewer_page.dart';
import 'package:chengyu_app/features/media/playable.dart';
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

void main() {
  testWidgets('音频与视频不再由媒体查看器播放，提示使用对应播放器', (tester) async {
    final engine = _FakePlaybackEngine();
    final audio = _playable(MediaPlayableKind.audio, '音频.mp4', '/a.m4a');
    await _pumpViewer(tester, items: [audio], engine: engine);
    await tester.pumpAndSettle();
    expect(find.text('请使用音乐播放器打开。'), findsOneWidget);
    expect(engine.openedAudio, isEmpty);

    final video = _playable(MediaPlayableKind.video, '视频.mp4', '/v.mp4');
    await _pumpViewer(tester, items: [video], engine: engine);
    await tester.pumpAndSettle();
    expect(find.text('请使用视频播放器打开。'), findsOneWidget);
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
}

class _FakePlaybackEngine implements PlaybackEngine {
  final Map<String, Uint8List?> images = {};
  final List<String> openedAudio = [];

  @override
  bool get supported => true;

  @override
  bool get supportsVideoTracks => false;

  @override
  bool get supportsVideoEqualizer => false;

  @override
  Future<MediaPlaybackController> openVideo(DownloadLocation location) {
    throw StateError('not used');
  }

  @override
  Future<MediaPlaybackController> openAudio(DownloadLocation location) {
    openedAudio.add(location.value);
    throw StateError('not used');
  }

  @override
  Future<Uint8List?> loadImage(DownloadLocation location) async =>
      images[location.value];
}
