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
  String? album,
  String folder = 'Music',
  Duration duration = const Duration(minutes: 3),
  String? filePath,
  int modifiedDay = 10,
}) => LocalMusicItem(
  id: id,
  uri: 'content://media/external/audio/media/$id',
  title: title,
  artist: artist,
  album: album,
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
  MusicPlaybackSession session, {
  bool reduceMotion = true,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: reduceMotion,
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
    await tester.enterText(find.byType(TextField), '不存在的歌');
    await _frames(tester);
    expect(find.text('没有找到相关音乐。'), findsOneWidget);
    expect(find.byKey(const ValueKey('pixel-empty-visual')), findsOneWidget);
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

    // 「播放全部」已移除：点列表第一首就是从第一首开始播整表。
    expect(find.byKey(const ValueKey('local-music-play-all')), findsNothing);
    await tester.tap(find.text('晴天'));
    await _frames(tester);
    expect(session.currentTrack?.title, '晴天');
    expect(session.queue.map((track) => track.title), ['晴天', '夜曲', '稻香']);

    // 行尾更多 → 下一首播放。
    await tester.tap(find.byKey(const ValueKey('local-music-more-2')));
    await _frames(tester);
    await tester.tap(find.text('下一首播放'));
    await _frames(tester);
    expect(session.queue.map((track) => track.title), ['晴天', '稻香', '夜曲']);
  });

  testWidgets('条目较多时按字母分组，右侧索引条可跳转且随排序 / 搜索隐藏', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    // 26 个拉丁字母 + 数字 + 中文，够触发分组（>= 30 首）。
    final items = <LocalMusicItem>[
      for (var i = 0; i < 26; i += 1)
        _item('l$i', '${String.fromCharCode(65 + i)} 曲目$i', artist: '歌手$i'),
      _item('digit', '2002年的第一场雪', artist: '刀郎'),
      _item('cn-a', '安静', artist: '周杰伦'),
      _item('cn-d', '稻香', artist: '周杰伦'),
      _item('cn-q', '七里香', artist: '周杰伦'),
      _item('cn-y', '夜曲', artist: '周杰伦'),
    ];
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
      allItems: items,
    );
    final controller = MusicLibraryController(
      library: library,
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(controller.dispose);

    await _pump(tester, controller, session);
    expect(find.text('共 31 首音频'), findsOneWidget);

    // 分组标题与索引条都出现，顺序是数字 → A–Z。
    final bar = find.byKey(const ValueKey('local-music-index'));
    expect(bar, findsOneWidget);
    expect(
      find.byKey(const ValueKey('local-music-section-0-9')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('local-music-section-A')), findsOneWidget);

    // 按住索引条上的 M：屏幕中间出现大字母提示，松开后停一会儿再消失。
    final letter = find.descendant(of: bar, matching: find.text('M'));
    expect(letter, findsOneWidget);
    final gesture = await tester.startGesture(tester.getCenter(letter));
    await tester.pump();
    final bubble = find.byType(PixelIndexBubble);
    expect(bubble, findsOneWidget);
    expect(
      find.descendant(of: bubble, matching: find.text('M')),
      findsOneWidget,
    );
    expect(
      tester.getCenter(bubble).dy,
      closeTo(tester.getRect(find.byType(LocalMusicPage)).center.dy, 2),
    );

    await gesture.up();
    await tester.pump(const Duration(milliseconds: 100));
    // 停留期内还在，之后淡出。
    expect(bubble, findsOneWidget);
    await tester.pumpAndSettle();
    expect(bubble, findsNothing);

    // 松手即跳：列表停在 M 分组。
    expect(find.text('M 曲目12').hitTestable(), findsOneWidget);
    expect(find.text('A 曲目0').hitTestable(), findsNothing);

    // 搜索时隐藏索引条与分组标题。
    await tester.enterText(find.byType(TextField), '稻香');
    await _frames(tester);
    expect(bar, findsNothing);
    expect(find.byKey(const ValueKey('local-music-section-D')), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await _frames(tester);

    // 按时长排序没有字母概念，索引条隐藏。
    await tester.tap(find.byKey(const ValueKey('local-music-sort')));
    await _frames(tester);
    await tester.tap(find.text('按时长'));
    await _frames(tester);
    expect(bar, findsNothing);
  });

  testWidgets('首屏列表接入错峰动画时，字母索引仍按完整行高跳转', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final items = <LocalMusicItem>[
      for (var i = 0; i < 26; i += 1)
        _item('l$i', '${String.fromCharCode(65 + i)} 曲目$i', artist: '歌手$i'),
      _item('digit', '2002年的第一场雪', artist: '刀郎'),
      _item('cn-a', '安静', artist: '周杰伦'),
      _item('cn-d', '稻香', artist: '周杰伦'),
      _item('cn-q', '七里香', artist: '周杰伦'),
      _item('cn-y', '夜曲', artist: '周杰伦'),
    ];
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
      allItems: items,
    );
    final controller = MusicLibraryController(
      library: library,
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(controller.dispose);

    await _pump(tester, controller, session, reduceMotion: false);
    await tester.pumpAndSettle();
    expect(find.text('共 31 首音频'), findsOneWidget);
    expect(find.byType(PixelListReveal), findsWidgets);
    expect(
      find.descendant(
        of: find.byType(PixelListReveal).first,
        matching: find.byType(SizeTransition),
      ),
      findsOneWidget,
    );

    final bar = find.byKey(const ValueKey('local-music-index'));
    final letter = find.descendant(of: bar, matching: find.text('M'));
    final gesture = await tester.startGesture(tester.getCenter(letter));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('M 曲目12').hitTestable(), findsOneWidget);
    expect(find.text('A 曲目0').hitTestable(), findsNothing);
  });

  testWidgets('艺术家视图：按艺术家分组、索引条跳转、点开进入曲目列表', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final items = <LocalMusicItem>[
      for (var i = 0; i < 9; i += 1)
        for (var j = 0; j < 2; j += 1)
          _item(
            'a$i$j',
            '${String.fromCharCode(65 + i)} 的歌$j',
            artist: '${String.fromCharCode(65 + i)} 歌手',
            filePath: '/storage/emulated/0/Music/a$i$j.mp3',
          ),
      _item('n1', '无主', artist: null),
    ];
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
      allItems: items,
    );
    final controller = MusicLibraryController(
      library: library,
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(controller.dispose);

    await _pump(tester, controller, session);
    await tester.tap(find.byKey(const ValueKey('local-music-view-artists')));
    await _frames(tester);

    expect(find.text('共 10 位艺术家'), findsOneWidget);
    expect(find.byKey(const ValueKey('local-music-section-A')), findsOneWidget);
    expect(find.byKey(const ValueKey('local-music-index')), findsOneWidget);
    expect(find.text('A 歌手'), findsOneWidget);
    // 点第一个艺术家进入详情：曲目列表 + 播放全部。
    await tester.tap(find.byKey(const ValueKey('local-music-group-A 歌手')));
    await _frames(tester);
    expect(find.text('A 的歌0'), findsOneWidget);
    expect(find.text('A 的歌1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('local-music-group-play-all')));
    await tester.pump();
    expect(session.queue.length, 2);
    expect(session.currentTrack?.title, 'A 的歌0');
  });

  testWidgets('专辑视图：两列网格、按专辑 + 艺术家拆分、点开详情可播整张', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final items = <LocalMusicItem>[
      _item(
        '1',
        '晴天',
        artist: '周杰伦',
        album: '叶惠美',
        filePath: '/storage/emulated/0/Music/1.mp3',
      ),
      _item(
        '2',
        '以父之名',
        artist: '周杰伦',
        album: '叶惠美',
        filePath: '/storage/emulated/0/Music/2.mp3',
      ),
      _item(
        '3',
        '同名歌',
        artist: '别的歌手',
        album: '叶惠美',
        filePath: '/storage/emulated/0/Music/3.mp3',
      ),
    ];
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
      allItems: items,
    );
    final controller = MusicLibraryController(
      library: library,
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(controller.dispose);

    await _pump(tester, controller, session);
    await tester.tap(find.byKey(const ValueKey('local-music-view-albums')));
    await _frames(tester);

    // 同名专辑、艺术家不同 → 两张。
    expect(find.text('共 2 张专辑'), findsOneWidget);

    // 专辑名相同、艺术家不同 → 两张，前两张并排（同一行 y 相同）。
    expect(find.text('叶惠美'), findsNWidgets(2));
    final first = tester.getTopLeft(find.text('叶惠美').first);
    final second = tester.getTopLeft(find.text('叶惠美').last);
    expect(second.dy, closeTo(first.dy, 1));
    expect(second.dx, greaterThan(first.dx));

    // 点开周杰伦那张：详情页有封面头图与播放全部。
    await tester.tap(
      find.byKey(const ValueKey('local-music-album-叶惠美-周杰伦 · 2 首')),
    );
    await _frames(tester);
    expect(find.text('周杰伦 · 2 首'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('local-music-group-play-all')));
    await tester.pump();
    expect(session.queue.length, 2);
  });

  testWidgets('艺术家视图的来源用列表选择：可选已添加文件夹，且不影响歌曲列表', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
      allItems: [_item('1', '晴天', artist: '周杰伦')],
      folderItems: [_item('2', '夜曲', artist: '陈奕迅', folder: 'Music/陈奕迅')],
    );
    final store = MemoryMusicLibraryStore(
      const MusicLibraryData(
        folders: [MusicFolder(uri: 'tree://music', name: 'Music')],
      ),
    );
    final controller = MusicLibraryController(library: library, store: store);
    addTearDown(controller.dispose);

    await _pump(tester, controller, session);
    await tester.tap(find.byKey(const ValueKey('local-music-view-artists')));
    await _frames(tester);
    expect(find.text('共 1 位艺术家'), findsOneWidget);
    expect(find.text('周杰伦'), findsOneWidget);

    // 默认来源是全部音乐，按钮上直接写着当前来源。
    final source = find.byKey(const ValueKey('local-music-view-source'));
    expect(source, findsOneWidget);
    expect(
      find.descendant(of: source, matching: find.text('全部音乐')),
      findsOneWidget,
    );

    // 点开是列表：全部音乐 + 已添加的文件夹。
    await tester.tap(source);
    await _frames(tester);
    expect(find.text('浏览来源'), findsOneWidget);
    expect(find.text('Music'), findsOneWidget);
    await tester.tap(find.text('Music'));
    await _frames(tester);

    expect(controller.artistFolder, 'tree://music');
    expect(controller.sourceFor(artist: true), MusicLibraryMode.folders);
    expect(controller.mode, MusicLibraryMode.all);
    // 只剩文件夹里的那位艺术家，按钮也跟着换成文件夹名。
    expect(find.text('陈奕迅'), findsOneWidget);
    expect(find.text('周杰伦'), findsNothing);
    expect(
      find.descendant(of: source, matching: find.text('Music')),
      findsOneWidget,
    );

    // 回到歌曲列表仍是全部音乐，不受艺术家视图的来源影响。
    await tester.tap(find.byKey(const ValueKey('local-music-view-all')));
    await _frames(tester);
    expect(find.text('晴天'), findsOneWidget);
    expect(find.text('共 1 首音频'), findsOneWidget);
  });

  testWidgets('专辑视图来源同样可选文件夹，空文件夹给出对应空态', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
      allItems: [_item('1', '晴天', artist: '周杰伦', album: '叶惠美')],
      folderItems: const [],
    );
    final store = MemoryMusicLibraryStore(
      const MusicLibraryData(
        folders: [MusicFolder(uri: 'tree://music', name: 'Music')],
      ),
    );
    final controller = MusicLibraryController(library: library, store: store);
    addTearDown(controller.dispose);

    await _pump(tester, controller, session);
    await tester.tap(find.byKey(const ValueKey('local-music-view-albums')));
    await _frames(tester);
    expect(find.text('共 1 张专辑'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('local-music-view-source')));
    await _frames(tester);
    await tester.tap(find.text('Music'));
    await _frames(tester);

    expect(controller.albumFolder, 'tree://music');
    expect(controller.artistFolder, isNull);
    expect(find.text('这个文件夹里没有找到专辑信息。'), findsOneWidget);
    expect(find.byKey(const ValueKey('pixel-empty-visual')), findsOneWidget);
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
    expect(find.byKey(const ValueKey('pixel-empty-visual')), findsNothing);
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
    expect(find.byKey(const ValueKey('pixel-empty-visual')), findsNothing);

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
    expect(find.byKey(const ValueKey('pixel-empty-visual')), findsNothing);
  });
  testWidgets('本地音乐内嵌模式去掉标题与返回键，保留视图 / 搜索 / 刷新与管理动作', (tester) async {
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
                body: LocalMusicPage(
                  controller: controller,
                  session: session,
                  embedded: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await _frames(tester);
    expect(find.byType(PixelPageHeader), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is PixelIconButton && widget.label == '返回',
      ),
      findsNothing,
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is PixelIconButton && widget.label == '刷新',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is PixelIconButton && widget.label == '管理文件夹',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('local-music-views')), findsOneWidget);
    expect(find.byKey(const ValueKey('local-music-search')), findsOneWidget);
    expect(find.text('晴天'), findsOneWidget);
  });

  testWidgets('本地音乐内嵌模式不支持的平台在 tab 内显示说明', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = _session(engine);
    final controller = MusicLibraryController(
      library: FakeMusicLibrary(supported: false),
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(controller.dispose);
    await controller.load();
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
                body: LocalMusicPage(
                  controller: controller,
                  session: session,
                  embedded: true,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await _frames(tester);
    expect(find.byType(PixelPageHeader), findsNothing);
    expect(find.text('当前平台暂不支持本地音乐扫描。'), findsOneWidget);
  });
}
