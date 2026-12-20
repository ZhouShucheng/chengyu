import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/music_library/music_library.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/features/music/pages/local_music_page.dart';
import 'package:chengyu_app/features/music/widgets/music_artwork_loader.dart';
import 'package:chengyu_app/features/music/session/music_library_controller.dart';
import 'package:chengyu_app/features/music/session/music_library_store.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recent_store.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_music_library.dart';
import '../support/fake_music_playback.dart';

LocalMusicItem _item(
  String id,
  String title, {
  String? artist = '歌手',
  String folder = 'Music',
  Duration duration = const Duration(minutes: 3),
  String? filePath,
  int modifiedDay = 10,
}) => LocalMusicItem(
  id: id,
  uri: 'content://media/external/audio/media/$id',
  title: title,
  artist: artist,
  duration: duration,
  folder: folder,
  filePath: filePath ?? '/storage/emulated/0/Music/$id.mp3',
  modifiedAt: DateTime(2026, 12, modifiedDay),
);

MusicPlaybackSession _session(FakeMusicPlaybackEngine engine) {
  final session = MusicPlaybackSession(
    engine: engine,
    progressStore: MemoryMusicProgressStore(),
    sessionStore: MemoryMusicSessionStore(),
    recentStore: MemoryMusicRecentStore(),
    audioFocus: const NoopAudioFocusService(),
  );
  addTearDown(session.dispose);
  return session;
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i += 1) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _pump(
  WidgetTester tester,
  MusicLibraryController controller,
  MusicPlaybackSession session,
) async {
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
            home: LocalMusicPage(controller: controller, session: session),
          ),
        ),
      ),
    ),
  );
  await _frames(tester);
}

void main() {
  testWidgets('首次进入全部音乐自动请求一次权限，扫描后展示、搜索、排序与播放', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.denied,
      requestResult: MusicLibraryPermission.granted,
      allItems: [
        _item('1', '晴天', artist: '周杰伦', duration: const Duration(minutes: 5)),
        _item('2', '稻香', artist: '周杰伦', duration: const Duration(minutes: 3)),
        _item('3', '夜曲', artist: null, duration: const Duration(minutes: 4)),
      ],
    );
    final controller = MusicLibraryController(
      library: library,
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(controller.dispose);

    await _pump(tester, controller, session);
    expect(library.permissionRequests, 1);
    expect(controller.askedAudioPermission, isTrue);
    expect(library.allScans, 1);
    expect(find.text('晴天'), findsOneWidget);
    expect(find.text('稻香'), findsOneWidget);
    expect(find.text('夜曲'), findsOneWidget);
    expect(find.text('未知作者 · Music'), findsOneWidget);
    expect(find.text('共 3 首音频'), findsOneWidget);

    // 搜索过滤。
    await tester.enterText(find.byType(TextField), '稻香');
    await _frames(tester);
    expect(find.text('稻香'), findsWidgets);
    expect(
      find.descendant(of: find.byType(ListView), matching: find.text('稻香')),
      findsOneWidget,
    );
    expect(find.text('晴天'), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await _frames(tester);

    // 切换排序为按时长。
    await tester.tap(find.byKey(const ValueKey('local-music-sort')));
    await _frames(tester);
    await tester.tap(find.text('按时长'));
    await _frames(tester);
    expect(
      tester.getTopLeft(find.text('晴天')).dy,
      lessThan(tester.getTopLeft(find.text('夜曲')).dy),
    );
    expect(
      tester.getTopLeft(find.text('夜曲')).dy,
      lessThan(tester.getTopLeft(find.text('稻香')).dy),
    );

    // 点击曲目以当前列表为队列播放。
    await tester.tap(find.text('夜曲'));
    await _frames(tester);
    expect(session.currentTrack?.title, '夜曲');
    expect(session.queue.map((track) => track.title), ['晴天', '夜曲', '稻香']);
    expect(session.currentTrack?.source, '本地音乐');
    expect(
      engine.opened.containsKey('content://media/external/audio/media/3'),
      isTrue,
    );

    // 播放全部从第一首开始。
    await tester.tap(find.byKey(const ValueKey('local-music-play-all')));
    await _frames(tester);
    expect(session.currentTrack?.title, '晴天');

    // 行尾更多 → 下一首播放。
    await tester.tap(find.byKey(const ValueKey('local-music-more-2')));
    await _frames(tester);
    await tester.tap(find.text('下一首播放'));
    await _frames(tester);
    expect(session.queue.map((track) => track.title), ['晴天', '稻香', '夜曲']);
  });

  testWidgets('权限被拒绝时显示去授权与打开设置，授权后加载列表', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.denied,
      requestResult: MusicLibraryPermission.denied,
      allItems: [_item('1', '晴天')],
    );
    final controller = MusicLibraryController(
      library: library,
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(controller.dispose);

    await _pump(tester, controller, session);
    expect(library.permissionRequests, 1);
    expect(find.text('允许访问本机音乐'), findsOneWidget);
    expect(find.byKey(const ValueKey('local-music-grant')), findsOneWidget);
    expect(find.byKey(const ValueKey('local-music-settings')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('local-music-settings')));
    await _frames(tester);
    expect(library.openedSettings, isTrue);

    library.requestResult = MusicLibraryPermission.granted;
    await tester.tap(find.byKey(const ValueKey('local-music-grant')));
    await _frames(tester);
    expect(library.permissionRequests, 2);
    expect(find.text('晴天'), findsOneWidget);
  });

  testWidgets('指定文件夹模式不依赖系统权限，支持管理文件夹与空态', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.denied,
      allItems: [_item('all', '系统歌曲')],
      folderItems: [_item('folder', '文件夹歌曲', folder: 'Music/周杰伦')],
    )..nextFolder = const MusicFolder(uri: 'tree://music', name: 'Music');
    final controller = MusicLibraryController(
      library: library,
      store: MemoryMusicLibraryStore(
        const MusicLibraryData(
          mode: MusicLibraryMode.folders,
          askedAudioPermission: true,
        ),
      ),
    );
    addTearDown(controller.dispose);

    await _pump(tester, controller, session);
    expect(library.permissionRequests, 0);
    expect(library.allScans, 0);
    expect(find.text('还没有添加扫描文件夹。'), findsOneWidget);

    // 空态按钮添加文件夹后扫描。
    await tester.tap(
      find.byKey(const ValueKey('local-music-add-folder-empty')),
    );
    await _frames(tester);
    expect(controller.folders.single.name, 'Music');
    expect(library.scannedTreeUris, ['tree://music']);
    expect(find.text('文件夹歌曲'), findsOneWidget);

    // 菜单打开文件夹管理，可移除文件夹并释放授权。
    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is PixelIconButton && widget.label == '管理文件夹',
      ),
    );
    await _frames(tester);
    expect(find.text('扫描文件夹'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('music-folder-remove-0')));
    await _frames(tester);
    expect(library.releasedTreeUris, ['tree://music']);
    expect(controller.folders, isEmpty);
    await tester.tap(find.text('关闭'));
    await _frames(tester);
    expect(find.text('还没有添加扫描文件夹。'), findsOneWidget);

    // 切回全部音乐模式会刷新显示系统音频（仍无权限时显示权限说明）。
    await tester.tap(find.text('全部音乐'));
    await _frames(tester);
    expect(controller.mode, MusicLibraryMode.all);
    expect(find.text('允许访问本机音乐'), findsOneWidget);
  });

  testWidgets('本地音乐按需读取内嵌封面并显示图片', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
      allItems: [_item('1', '晴天')],
    );
    final controller = MusicLibraryController(
      library: library,
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(controller.dispose);
    final loadedUris = <String>[];
    MusicArtworkCache.resetForTest();
    MusicArtworkCache.loaderOverride = (uri) async {
      loadedUris.add(uri);
      return base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      );
    };
    addTearDown(MusicArtworkCache.resetForTest);

    await _pump(tester, controller, session);
    expect(loadedUris, contains('content://media/external/audio/media/1'));
    expect(find.byType(Image), findsOneWidget);
    await _frames(tester);
    expect(loadedUris, ['content://media/external/audio/media/1']);
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('不支持的平台显示占位空态', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final library = FakeMusicLibrary(supported: false);
    final controller = MusicLibraryController(
      library: library,
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(controller.dispose);
    await _pump(tester, controller, session);
    expect(find.text('当前平台暂不支持本地音乐扫描。'), findsOneWidget);
  });
}
