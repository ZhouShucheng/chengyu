import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/features/music/widgets/music_artwork.dart';
import 'package:chengyu_app/features/music/widgets/music_artwork_loader.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/ui/ui.dart';

const _uri = 'content://media/external/audio/media/1';

const _coverTrack = MusicTrack(
  title: '本地歌曲',
  location: DownloadLocation.contentUri(_uri),
  cover: 'embedded:$_uri',
);

Widget _wrap(Widget child) => AppThemeScope(
  theme: defaultTheme,
  child: AppUiScope(
    slots: AppUiSlots.empty,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(body: Center(child: child)),
    ),
  ),
);

String _png() =>
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';

void main() {
  testWidgets('内嵌封面在父组件频繁重建时保持图片且只加载一次', (tester) async {
    MusicArtworkCache.resetForTest();
    addTearDown(MusicArtworkCache.resetForTest);
    var calls = 0;
    MusicArtworkCache.loaderOverride = (uri) async {
      calls += 1;
      return base64Decode(_png());
    };
    final rebuild = ValueNotifier<int>(0);
    addTearDown(rebuild.dispose);

    await tester.pumpWidget(
      _wrap(
        ValueListenableBuilder<int>(
          valueListenable: rebuild,
          builder: (_, _, _) =>
              const MusicArtwork(track: _coverTrack, size: 120),
        ),
      ),
    );
    expect(find.byType(Image), findsNothing);
    expect(find.byType(PixelIcon), findsOneWidget);

    await tester.pump();
    expect(find.byType(Image), findsOneWidget);
    expect(calls, 1);

    for (var i = 0; i < 6; i += 1) {
      rebuild.value += 1;
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
      expect(find.byType(PixelIcon), findsNothing);
    }
    expect(calls, 1);
  });

  testWidgets('已缓存的内嵌封面在新组件首帧同步显示，不闪占位图', (tester) async {
    MusicArtworkCache.resetForTest();
    addTearDown(MusicArtworkCache.resetForTest);
    var calls = 0;
    MusicArtworkCache.loaderOverride = (uri) async {
      calls += 1;
      return base64Decode(_png());
    };
    await MusicArtworkCache.load(_uri);
    expect(calls, 1);

    await tester.pumpWidget(
      _wrap(const MusicArtwork(track: _coverTrack, size: 80)),
    );
    expect(find.byType(Image), findsOneWidget);
    expect(find.byType(PixelIcon), findsNothing);
    expect(calls, 1);
  });

  testWidgets('没有内嵌封面的曲目只查询一次并保持主题占位', (tester) async {
    MusicArtworkCache.resetForTest();
    addTearDown(MusicArtworkCache.resetForTest);
    var calls = 0;
    MusicArtworkCache.loaderOverride = (uri) async {
      calls += 1;
      return null;
    };
    final rebuild = ValueNotifier<int>(0);
    addTearDown(rebuild.dispose);

    await tester.pumpWidget(
      _wrap(
        ValueListenableBuilder<int>(
          valueListenable: rebuild,
          builder: (_, _, _) =>
              const MusicArtwork(track: _coverTrack, size: 80),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(Image), findsNothing);
    expect(find.byType(PixelIcon), findsOneWidget);
    expect(calls, 1);

    for (var i = 0; i < 4; i += 1) {
      rebuild.value += 1;
      await tester.pump();
      expect(find.byType(PixelIcon), findsOneWidget);
    }
    expect(calls, 1);
  });
}
