import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/app/app_shell.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/playback/playback.dart';
import 'package:chengyu_app/capabilities/player_system/player_system.dart';
import 'package:chengyu_app/capabilities/share/share.dart';
import 'package:chengyu_app/capabilities/system/system_navigation.dart';
import 'package:chengyu_app/capabilities/video_library/video_library.dart';
import 'package:chengyu_app/features/video/pages/video_home_page.dart';
import 'package:chengyu_app/features/video/player/video_feed_player.dart';
import 'package:chengyu_app/features/video/player/video_series_player.dart';
import 'package:chengyu_app/features/video/session/video_prefs_controller.dart';
import 'package:chengyu_app/features/video/session/video_stores.dart';
import 'package:chengyu_app/features/bookmarks/bookmark_store.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/video_fakes.dart';

void main() {
  const confirmText = '再返回一次回到桌面';

  Future<void> pressSystemBack(WidgetTester tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    await messenger.handlePlatformMessage(
      SystemChannels.navigation.name,
      SystemChannels.navigation.codec.encodeMethodCall(
        const MethodCall('popRoute'),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpShell(
    WidgetTester tester, {
    required _FakeFiles files,
    required _FakeSystemNavigation navigation,
    int initialIndex = 0,
    VideoLibrary? videoLibrary,
    PlaybackEngine? playback,
    PlayerSystem? playerSystem,
    VideoPrefsController? videoPrefs,
    VideoCollectionStore? videoCollection,
    MediaShare? videoShare,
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
            slots: AppUiSlots(const []),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: AppShell(
                initialIndex: initialIndex,
                files: files,
                systemNavigation: navigation,
                videoLibrary: videoLibrary,
                playback: playback,
                playerSystem: playerSystem,
                videoPrefs: videoPrefs,
                videoCollection: videoCollection,
                videoShare: videoShare,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> seedNestedBookmarks(_FakeFiles files) async {
    final store = BookmarkStore(
      sink: JsonBookmarkSink(files),
      trashSink: JsonBookmarkTrashSink(files),
    );
    await store.init();
    final dev = store.addFolder('root', '开发')!;
    final flutter = store.addFolder(dev.id, 'Flutter')!;
    store.addBookmark(flutter.id, '深层书签', 'https://flutter.dev');
    store.addBookmark(dev.id, '开发书签', 'https://dev.example');
    await store.sink.save(store.root, store.sortMode);
    store.dispose();
  }

  testWidgets('书签页从工具页打开后，系统返回按弹层、搜索、管理与文件夹层级回退', (tester) async {
    final files = _FakeFiles();
    await seedNestedBookmarks(files);
    final navigation = _FakeSystemNavigation();
    await pumpShell(tester, files: files, navigation: navigation);
    await tester.tap(
      find.descendant(of: find.byType(PixelTabBar), matching: find.text('工具')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tools-bookmarks')));
    await tester.pumpAndSettle();

    expect(find.text('开发'), findsOneWidget);
    await tester.tap(find.text('开发'));
    await tester.pumpAndSettle();
    expect(find.text('Flutter'), findsOneWidget);
    expect(find.text('开发书签'), findsOneWidget);

    // 浮层打开时系统返回先关闭浮层，不切换目录。
    final more = find.byWidgetPredicate(
      (widget) => widget is PixelIconButton && widget.label == '更多',
    );
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pixel-popover-menu')), findsOneWidget);
    await pressSystemBack(tester);
    expect(find.byKey(const ValueKey('pixel-popover-menu')), findsNothing);
    expect(find.text('开发书签'), findsOneWidget);
    expect(navigation.moveCount, 0);

    await tester.tap(find.text('Flutter'));
    await tester.pumpAndSettle();
    expect(find.text('深层书签'), findsOneWidget);

    // 搜索打开时返回先退出搜索，仍留在当前文件夹。
    final search = find.byWidgetPredicate(
      (widget) => widget is PixelIconButton && widget.label == '搜索',
    );
    await tester.tap(search);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '深层');
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await pressSystemBack(tester);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('深层书签'), findsOneWidget);
    expect(navigation.moveCount, 0);

    // 逐级返回上一级文件夹。
    await pressSystemBack(tester);
    expect(find.text('开发书签'), findsOneWidget);
    expect(find.text('深层书签'), findsNothing);
    await pressSystemBack(tester);
    expect(find.text('开发'), findsOneWidget);
    expect(find.text('开发书签'), findsNothing);

    // 批量管理模式下返回先退出管理，不退出应用。
    await tester.tap(find.text('管理'));
    await tester.pumpAndSettle();
    expect(find.text('完成'), findsOneWidget);
    await pressSystemBack(tester);
    expect(find.text('管理'), findsOneWidget);
    expect(find.text('完成'), findsNothing);
    expect(navigation.moveCount, 0);

    // 根目录再返回一次关闭书签页（回到工具 tab），之后才开始退出确认。
    await pressSystemBack(tester);
    expect(find.text('开发'), findsNothing);
    expect(find.text(confirmText), findsNothing);
    expect(navigation.moveCount, 0);

    await pressSystemBack(tester);
    expect(find.text(confirmText), findsOneWidget);
    final toast = tester.getRect(find.byType(PixelToast));
    expect(toast.center.dx, closeTo(195, 1.0));
    expect(toast.center.dy, closeTo(422, 1.0));
    expect(navigation.moveCount, 0);
    await pressSystemBack(tester);
    expect(navigation.moveCount, 1);
    expect(find.text(confirmText), findsNothing);
  });

  testWidgets('视频从推荐流进首页后，返回先回推荐流；推荐流根返回才退出确认', (tester) async {
    final navigation = _FakeSystemNavigation();
    final library = FakeVideoLibrary(
      items: [
        LocalVideoItem(
          id: '1',
          uri: 'content://media/external/video/media/1',
          name: '海边旅行.mp4',
          duration: const Duration(minutes: 1),
          sizeBytes: 1024,
          width: 1080,
          height: 1920,
          modifiedAt: DateTime(2026, 12, 20),
          folder: 'Download/chengyu/',
        ),
      ],
    );
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    await prefs.load();
    final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    await collection.load();
    addTearDown(prefs.dispose);
    addTearDown(collection.dispose);
    final engine = FakeVideoEngine();
    await pumpShell(
      tester,
      files: _FakeFiles(),
      navigation: navigation,
      initialIndex: 1,
      videoLibrary: library,
      playback: engine,
      playerSystem: FakePlayerSystem(),
      videoPrefs: prefs,
      videoCollection: collection,
      videoShare: FakeMediaShare(),
    );

    expect(find.byType(VideoFeedPlayer), findsOneWidget);
    expect(find.text('海边旅行'), findsOneWidget);
    expect(engine.controllers.single.playing, isTrue);

    // 推荐流画面止于 App 底部栏上沿，底部栏独立显示。
    final viewport = tester.getRect(
      find.byKey(const ValueKey('video-feed-viewport')),
    );
    final tabBar = tester.getRect(find.byType(PixelTabBar));
    expect(viewport.bottom, closeTo(tabBar.top, 0.01));

    await tester.tap(find.byKey(const ValueKey('video-feed-home')));
    await tester.pumpAndSettle();
    expect(find.byType(VideoHomePage), findsOneWidget);
    expect(find.byType(PixelTabBar), findsNothing);
    // 视频首页打开时推荐流暂停，返回后恢复播放并保留控制器。
    expect(engine.controllers.single.playing, isFalse);

    // 首页回推荐流，不进入退出确认。
    await pressSystemBack(tester);
    await tester.pumpAndSettle();
    expect(find.byType(VideoFeedPlayer), findsOneWidget);
    expect(find.byType(VideoHomePage), findsNothing);
    expect(find.byType(PixelTabBar), findsOneWidget);
    expect(engine.controllers.single.playing, isTrue);
    expect(engine.opened.length, 1);
    expect(find.text(confirmText), findsNothing);
    expect(navigation.moveCount, 0);

    // 推荐流自己是根表面：第一次提示，第二次回桌面。
    await pressSystemBack(tester);
    expect(find.text(confirmText), findsOneWidget);
    await pressSystemBack(tester);
    expect(navigation.moveCount, 1);
  });

  testWidgets('视频首页「开始刷剧」与返回键都回到推荐流并恢复播放', (tester) async {
    final navigation = _FakeSystemNavigation();
    final library = FakeVideoLibrary(
      items: [
        LocalVideoItem(
          id: '1',
          uri: 'content://media/external/video/media/1',
          name: '海边旅行.mp4',
          duration: const Duration(minutes: 1),
          sizeBytes: 1024,
          width: 1080,
          height: 1920,
          modifiedAt: DateTime(2026, 12, 20),
          folder: 'Download/chengyu/',
        ),
      ],
    );
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    await prefs.load();
    final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    await collection.load();
    addTearDown(prefs.dispose);
    addTearDown(collection.dispose);
    final engine = FakeVideoEngine();
    await pumpShell(
      tester,
      files: _FakeFiles(),
      navigation: navigation,
      initialIndex: 1,
      videoLibrary: library,
      playback: engine,
      playerSystem: FakePlayerSystem(),
      videoPrefs: prefs,
      videoCollection: collection,
      videoShare: FakeMediaShare(),
    );

    await tester.tap(find.byKey(const ValueKey('video-feed-home')));
    await tester.pumpAndSettle();
    expect(find.byType(VideoHomePage), findsOneWidget);
    expect(engine.controllers.single.playing, isFalse);

    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is PixelIconButton && widget.label == '开始刷剧',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(VideoFeedPlayer), findsOneWidget);
    expect(find.byType(VideoHomePage), findsNothing);
    expect(engine.controllers.single.playing, isTrue);

    await tester.tap(find.byKey(const ValueKey('video-feed-home')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is PixelIconButton && widget.label == '返回',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(VideoFeedPlayer), findsOneWidget);
    expect(find.byType(VideoHomePage), findsNothing);
    expect(engine.controllers.single.playing, isTrue);
  });

  testWidgets('旧版 video-feed.json 停在 home 时进入视频 tab 仍直接到推荐流', (tester) async {
    final navigation = _FakeSystemNavigation();
    final library = FakeVideoLibrary(
      items: [
        LocalVideoItem(
          id: '1',
          uri: 'content://media/external/video/media/1',
          name: '海边旅行.mp4',
          duration: const Duration(minutes: 1),
          sizeBytes: 1024,
          width: 1080,
          height: 1920,
          modifiedAt: DateTime(2026, 12, 20),
          folder: 'Download/chengyu/',
        ),
      ],
    );
    final files = _FakeFiles();
    files.texts['/tmp/app-system-back/video-feed.json'] =
        '{"version":1,"surface":"home","sourceId":"local","speed":1,'
        '"fit":"contain","sleepTimerMinutes":0}';
    final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    await collection.load();
    addTearDown(collection.dispose);
    await pumpShell(
      tester,
      files: files,
      navigation: navigation,
      initialIndex: 1,
      videoLibrary: library,
      playback: FakeVideoEngine(),
      playerSystem: FakePlayerSystem(),
      videoCollection: collection,
      videoShare: FakeMediaShare(),
    );

    expect(find.byType(VideoFeedPlayer), findsOneWidget);
    expect(find.byType(VideoHomePage), findsNothing);
    expect(find.text('海边旅行'), findsOneWidget);
  });

  testWidgets('推荐流点标题进整剧页，返回回推荐流并保留播放状态', (tester) async {
    final navigation = _FakeSystemNavigation();
    final library = FakeVideoLibrary(
      items: [
        LocalVideoItem(
          id: '1',
          uri: 'content://media/external/video/media/1',
          name: '海边旅行.mp4',
          duration: const Duration(minutes: 1),
          sizeBytes: 1024,
          width: 1080,
          height: 1920,
          modifiedAt: DateTime(2026, 12, 20),
          folder: 'Download/chengyu/',
        ),
      ],
    );
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    await prefs.load();
    final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    await collection.load();
    addTearDown(prefs.dispose);
    addTearDown(collection.dispose);
    final engine = FakeVideoEngine();
    await pumpShell(
      tester,
      files: _FakeFiles(),
      navigation: navigation,
      initialIndex: 1,
      videoLibrary: library,
      playback: engine,
      playerSystem: FakePlayerSystem(),
      videoPrefs: prefs,
      videoCollection: collection,
      videoShare: FakeMediaShare(),
    );

    expect(find.byType(VideoFeedPlayer), findsOneWidget);
    expect(engine.controllers.single.playing, isTrue);
    await tester.tap(find.byKey(const ValueKey('video-feed-open-series')));
    await tester.pumpAndSettle();

    expect(find.byType(VideoSeriesPlayer), findsOneWidget);
    expect(find.byType(PixelTabBar), findsNothing);
    expect(engine.opened.length, 1);
    expect(engine.controllers.single.playing, isTrue);

    await pressSystemBack(tester);
    expect(find.byType(VideoSeriesPlayer), findsNothing);
    expect(find.byType(VideoFeedPlayer), findsOneWidget);
    expect(find.text(confirmText), findsNothing);
    expect(engine.opened.length, 1);
    expect(engine.controllers.single.playing, isTrue);
    expect(navigation.moveCount, 0);
  });

  testWidgets('视频推荐流横屏全屏时隐藏 tab 栏，返回只退出横屏', (tester) async {
    final navigation = _FakeSystemNavigation();
    final library = FakeVideoLibrary(
      items: [
        LocalVideoItem(
          id: '1',
          uri: 'content://media/external/video/media/1',
          name: '横屏视频.mp4',
          duration: const Duration(minutes: 1),
          sizeBytes: 1024,
          width: 1920,
          height: 1080,
          modifiedAt: DateTime(2026, 12, 20),
          folder: 'Download/chengyu/',
        ),
      ],
    );
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    await prefs.load();
    final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    await collection.load();
    addTearDown(prefs.dispose);
    addTearDown(collection.dispose);
    await pumpShell(
      tester,
      files: _FakeFiles(),
      navigation: navigation,
      initialIndex: 1,
      videoLibrary: library,
      playback: FakeVideoEngine(aspect: 16 / 9),
      playerSystem: FakePlayerSystem(),
      videoPrefs: prefs,
      videoCollection: collection,
      videoShare: FakeMediaShare(),
    );

    expect(find.byType(PixelTabBar), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('video-feed-fullscreen')));
    await tester.pumpAndSettle();
    expect(find.byType(PixelTabBar), findsNothing);
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsOneWidget);

    await pressSystemBack(tester);
    expect(find.text(confirmText), findsNothing);
    expect(find.byKey(const ValueKey('video-landscape-exit')), findsNothing);
    expect(find.byType(PixelTabBar), findsOneWidget);
    expect(find.byKey(const ValueKey('video-feed-fullscreen')), findsOneWidget);
    expect(navigation.moveCount, 0);

    await pressSystemBack(tester);
    expect(find.text(confirmText), findsOneWidget);
  });

  for (final label in ['首页', '视频', '工具', '设置']) {
    testWidgets('$label 根页面系统返回第一次提示，第二次回到桌面', (tester) async {
      final navigation = _FakeSystemNavigation();
      await pumpShell(tester, files: _FakeFiles(), navigation: navigation);
      final bar = tester.widget<PixelTabBar>(find.byType(PixelTabBar));
      final index = bar.items.indexWhere((item) => item.label == label);
      await tester.tap(
        find.descendant(
          of: find.byType(PixelTabBar),
          matching: find.text(label),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<PixelTabBar>(find.byType(PixelTabBar)).index, index);

      await pressSystemBack(tester);
      expect(find.text(confirmText), findsOneWidget);
      expect(navigation.moveCount, 0);

      await pressSystemBack(tester);
      expect(navigation.moveCount, 1);
      expect(find.text(confirmText), findsNothing);
    });
  }

  testWidgets('返回确认超时后再次返回会重新提示', (tester) async {
    final navigation = _FakeSystemNavigation();
    await pumpShell(tester, files: _FakeFiles(), navigation: navigation);

    await pressSystemBack(tester);
    expect(find.text(confirmText), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2100));
    await tester.pumpAndSettle();
    expect(find.text(confirmText), findsNothing);

    await pressSystemBack(tester);
    expect(find.text(confirmText), findsOneWidget);
    expect(navigation.moveCount, 0);
    await pressSystemBack(tester);
    expect(navigation.moveCount, 1);
  });

  testWidgets('切换底部标签会取消上一次返回确认', (tester) async {
    final navigation = _FakeSystemNavigation();
    await pumpShell(tester, files: _FakeFiles(), navigation: navigation);

    await pressSystemBack(tester);
    expect(find.text(confirmText), findsOneWidget);
    final tabBar = find.byType(PixelTabBar);
    final targetIndex = tester
        .widget<PixelTabBar>(tabBar)
        .items
        .indexWhere((item) => item.label == '工具');
    await tester.tap(find.descendant(of: tabBar, matching: find.text('工具')));
    await tester.pumpAndSettle();
    expect(find.text(confirmText), findsNothing);
    expect(tester.widget<PixelTabBar>(tabBar).index, targetIndex);

    await pressSystemBack(tester);
    expect(find.text(confirmText), findsOneWidget);
    expect(navigation.moveCount, 0);
    await pressSystemBack(tester);
    expect(navigation.moveCount, 1);
  });

  testWidgets('触碰屏幕会立即收起返回提示并取消本次确认', (tester) async {
    final navigation = _FakeSystemNavigation();
    await pumpShell(tester, files: _FakeFiles(), navigation: navigation);

    await pressSystemBack(tester);
    expect(find.text(confirmText), findsOneWidget);
    expect(navigation.moveCount, 0);

    final gesture = await tester.startGesture(const Offset(12, 420));
    await tester.pump();
    expect(find.text(confirmText), findsNothing);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(navigation.moveCount, 0);

    // 触碰后确认已取消，下一次返回需要重新提示。
    await pressSystemBack(tester);
    expect(find.text(confirmText), findsOneWidget);
    expect(navigation.moveCount, 0);
    await pressSystemBack(tester);
    expect(navigation.moveCount, 1);
  });

  testWidgets('抽屉打开时系统返回先关闭抽屉，不触发退出确认', (tester) async {
    final navigation = _FakeSystemNavigation();
    await pumpShell(tester, files: _FakeFiles(), navigation: navigation);

    await tester.tap(find.byKey(const ValueKey('open-menu')));
    await tester.pumpAndSettle();
    expect(tester.widget<PixelDrawer>(find.byType(PixelDrawer)).open, isTrue);

    await pressSystemBack(tester);
    expect(tester.widget<PixelDrawer>(find.byType(PixelDrawer)).open, isFalse);
    expect(find.text(confirmText), findsNothing);
    expect(navigation.moveCount, 0);
  });
}

class _FakeSystemNavigation implements SystemNavigation {
  int moveCount = 0;

  @override
  bool get supportsDoubleBackToHome => true;

  @override
  Future<void> moveToBackground() async {
    moveCount += 1;
  }

  @override
  Future<bool> openExternalUrl(String url) async => true;
}

class _FakeFiles implements AppFiles {
  final Map<String, String> texts = {};

  @override
  Future<String> supportDir() async => '/tmp/app-system-back';

  @override
  Future<String> downloadsDir() async => '/tmp/app-system-back/downloads';

  @override
  Future<String?> readText(String path) async => texts[path];

  @override
  Future<void> writeText(String path, String content) async {
    texts[path] = content;
  }

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {}

  @override
  Future<List<int>?> pickFile() async => null;

  @override
  Future<String> saveToDownloads(String sourcePath, String fileName) async =>
      sourcePath;

  @override
  Future<void> deleteFile(String path) async {}

  @override
  Future<int?> fileSize(String path) async => null;

  @override
  Future<List<String>> listSubdirs(String path) async => const [];

  @override
  Future<void> deleteDir(String path) async {}

  @override
  Future<void> createZip(String zipPath, Map<String, String> entries) async {}
}
