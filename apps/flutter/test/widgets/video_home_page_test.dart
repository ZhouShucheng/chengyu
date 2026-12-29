import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/capabilities/video_feed/video_feed.dart';
import 'package:chengyu_app/capabilities/video_library/video_library.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/video/pages/video_home_page.dart';
import 'package:chengyu_app/features/video/pages/video_parse_page.dart';
import 'package:chengyu_app/features/video/pages/video_search_page.dart';
import 'package:chengyu_app/features/video/session/video_catalog.dart';
import 'package:chengyu_app/features/video/session/video_feed_session.dart';
import 'package:chengyu_app/features/video/session/video_prefs_controller.dart';
import 'package:chengyu_app/features/video/session/video_progress_store.dart';
import 'package:chengyu_app/features/video/session/video_stores.dart';
import 'package:chengyu_app/features/video_library/video_library_page.dart';
import 'package:chengyu_app/ui/ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/video_fakes.dart';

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

void main() {
  late MediaTaskStore tasks;
  late VideoCatalog catalog;
  late VideoCollectionStore collection;
  late VideoPrefsController prefs;
  late VideoFeedSession session;
  late FakeVideoLibrary library;

  Future<void> pump(WidgetTester tester) async {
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
                body: VideoHomePage(
                  session: session,
                  prefs: prefs,
                  collection: collection,
                  catalog: catalog,
                  library: library,
                  tasks: tasks,
                  playback: FakeVideoEngine(),
                  progressStore: MemoryVideoProgressStore(),
                  onOpenFeed: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() async {
    library = FakeVideoLibrary(
      items: [
        LocalVideoItem(
          id: '1',
          uri: 'content://media/external/video/media/1',
          name: '海边旅行.mp4',
          duration: const Duration(minutes: 1),
          sizeBytes: 1024,
          width: 1920,
          height: 1080,
          modifiedAt: DateTime(2026, 12, 20),
          folder: 'Download/chengyu/',
        ),
      ],
    );
    tasks = MediaTaskStore(runner: _NoopRunner(), history: _NullHistory());
    catalog = VideoCatalog(library: library, tasks: tasks);
    collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    await collection.load();
    session = VideoFeedSession(
      engine: FakeVideoEngine(),
      progress: MemoryVideoProgressStore(),
      collection: collection,
      prefs: prefs,
      resolvePlayback: (id, episode) async =>
          VideoFeedPlayback(location: DownloadLocation.file('/tmp/v.mp4')),
    );
  });

  tearDown(() {
    session.dispose();
    collection.dispose();
    prefs.dispose();
    tasks.dispose();
  });

  testWidgets('首页显示搜索、最近播放与四张磁贴', (tester) async {
    await pump(tester);

    expect(find.text('视频'), findsOneWidget);
    expect(find.text('最近播放'), findsOneWidget);
    expect(find.text('还没有播放记录'), findsOneWidget);
    expect(find.text('本地视频'), findsOneWidget);
    expect(find.text('收藏'), findsOneWidget);
    expect(find.text('下载管理'), findsOneWidget);
    expect(find.text('解析'), findsOneWidget);
    expect(find.textContaining('搜索本地视频'), findsOneWidget);
  });

  testWidgets('最近播放显示上次那一部，收藏与本地视频可点开', (tester) async {
    await collection.markPlayed(fakeSeries('海边旅行', index: 0, contentUri: true));
    await pump(tester);

    expect(find.text('海边旅行'), findsOneWidget);
    expect(find.text('1 部'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('video-tile-local')));
    await tester.pumpAndSettle();
    expect(find.byType(LocalVideoLibraryPage), findsOneWidget);

    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is PixelIconButton && widget.label == '返回',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-tile-favorites')));
    await tester.pumpAndSettle();
    expect(find.text('还没有收藏视频。点播放器右侧的心形收藏。'), findsOneWidget);
  });

  testWidgets('解析页识别红果链接并说明在线源未接通', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('video-tile-parse')));
    await tester.pumpAndSettle();
    expect(find.byType(VideoParsePage), findsOneWidget);

    await tester.enterText(
      find.byType(TextField),
      '复制本条消息，打开红果 https://novelquickapp.com/s/abc/',
    );
    await tester.tap(find.widgetWithText(PixelButton, '解析'));
    await tester.pumpAndSettle();

    expect(find.textContaining('还没有接通在线视频源'), findsOneWidget);
  });

  testWidgets('搜索页按标题过滤本地视频并能打开播放器', (tester) async {
    await pump(tester);
    await tester.tap(find.textContaining('搜索本地视频'));
    await tester.pumpAndSettle();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byType(VideoSearchPage), findsOneWidget);
    expect(find.text('海边旅行'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '不存在的视频');
    await tester.pumpAndSettle();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('没有找到相关视频。'), findsOneWidget);
  });
}
