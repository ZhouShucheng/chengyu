import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/capabilities/video_feed/video_feed.dart';
import 'package:chengyu_app/capabilities/video_library/video_library.dart';
import 'package:chengyu_app/capabilities/video_remote/video_remote_types.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/video/pages/video_cache_page.dart';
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
      resolvePlayback:
          (
            id,
            episode, {
            String? qualityId,
            void Function(double)? onProgress,
            CancelToken? cancel,
          }) async =>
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

  testWidgets('解析页识别红果链接并引导到在线来源', (tester) async {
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

    expect(find.textContaining('请到视频 tab 切到「红果短剧」来源'), findsOneWidget);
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

  testWidgets('搜索页支持切换在线来源并分页加载', (tester) async {
    final onlineSource = _FakeOnlineSearchSource();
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
              home: VideoSearchPage(
                catalog: catalog,
                library: library,
                playback: FakeVideoEngine(),
                progressStore: MemoryVideoProgressStore(),
                remoteSource: onlineSource,
                initialOnline: true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('输入关键词搜索红果短剧。'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '总裁');
    await tester.pumpAndSettle();
    expect(find.text('总裁第一部'), findsOneWidget);
    expect(find.text('加载更多'), findsOneWidget);

    await tester.tap(find.text('加载更多'));
    await tester.pumpAndSettle();
    expect(find.text('总裁第二部'), findsOneWidget);
    expect(find.text('加载更多'), findsNothing);
  });

  testWidgets('视频缓存页展示已缓存分集，支持删除单条与清空', (tester) async {
    final cache = _FakeVideoCacheController(
      initial: [
        const RemoteVideoCacheEntry(
          key: 'k1',
          hash: 'h1',
          seriesId: 's1',
          episodeIndex: 1,
          title: '短剧甲',
          qualityLabel: '720P',
          totalSize: 20 * 1024 * 1024,
          cachedBytes: 10 * 1024 * 1024,
        ),
        const RemoteVideoCacheEntry(
          key: 'k2',
          hash: 'h2',
          seriesId: 's2',
          episodeIndex: 0,
          title: '短剧乙',
          qualityLabel: '1080P',
          totalSize: 40 * 1024 * 1024,
          cachedBytes: 40 * 1024 * 1024,
        ),
      ],
    );
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: AppUiScope(
            slots: AppUiSlots.empty,
            child: MaterialApp(
              home: VideoCachePage(
                cache: cache,
                library: library,
                playback: FakeVideoEngine(),
                progressStore: MemoryVideoProgressStore(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('短剧甲'), findsOneWidget);
    expect(find.text('短剧乙'), findsOneWidget);
    expect(find.text('已用 50.0 MB · 上限 3 GB'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('video-cache-delete-h1')));
    await tester.pumpAndSettle();
    expect(find.text('短剧甲'), findsNothing);
    expect(find.text('短剧乙'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('清空'));
    await tester.pumpAndSettle();
    expect(find.text('清空视频缓存'), findsOneWidget);
    await tester.tap(find.text('清空'));
    await tester.pumpAndSettle();
    expect(find.text('短剧乙'), findsNothing);
    expect(find.text('还没有视频缓存。观看过的在线视频会自动缓存在这里。'), findsOneWidget);
  });
}

class _FakeVideoCacheController extends RemoteVideoCacheController {
  _FakeVideoCacheController({List<RemoteVideoCacheEntry> initial = const []})
    : _entries = List<RemoteVideoCacheEntry>.of(initial);

  final List<RemoteVideoCacheEntry> _entries;
  int _maxBytes = defaultRemoteVideoCacheLimitMb * 1024 * 1024;

  @override
  bool get supported => true;

  @override
  bool get loaded => true;

  @override
  List<RemoteVideoCacheEntry> get entries =>
      List<RemoteVideoCacheEntry>.unmodifiable(_entries);

  @override
  int get totalBytes =>
      _entries.fold<int>(0, (sum, entry) => sum + entry.cachedBytes);

  @override
  int get maxBytes => _maxBytes;

  @override
  Future<void> load() async {}

  @override
  Future<void> refresh() async {}

  @override
  Future<void> setMaxBytes(int bytes) async {
    _maxBytes = bytes;
    notifyListeners();
  }

  @override
  Future<void> remove(String key) async {
    _entries.removeWhere((entry) => entry.key == key);
    notifyListeners();
  }

  @override
  Future<void> clear() async {
    _entries.clear();
    notifyListeners();
  }
}

class _FakeOnlineSearchSource
    implements VideoFeedSource, VideoFeedSearchSource {
  @override
  VideoFeedSourceInfo get info => const VideoFeedSourceInfo(
    id: 'hongguo',
    name: '红果短剧',
    description: 'test',
    available: true,
    supportsSearch: true,
  );

  @override
  Future<VideoFeedPage> fetchRecommendations(VideoFeedQuery query) async =>
      const VideoFeedPage(items: [], nextCursor: null, hasMore: false);

  @override
  Future<VideoFeedItem> fetchSeries(String id) async =>
      throw const VideoFeedException('NOT_FOUND', 'none');

  @override
  Future<VideoFeedPlayback> resolvePlayback(
    String seriesId,
    int episodeIndex, {
    String? qualityId,
    void Function(double progress)? onProgress,
    CancelToken? cancel,
  }) async => const VideoFeedPlayback();

  @override
  Future<VideoFeedPage> search(
    String keyword, {
    String? cursor,
    int limit = 20,
  }) async {
    if (keyword.trim().isEmpty) {
      return const VideoFeedPage(items: [], nextCursor: null, hasMore: false);
    }
    if (cursor == 'p2') {
      return const VideoFeedPage(
        items: [
          VideoFeedItem(
            id: 'h2',
            title: '总裁第二部',
            sourceId: 'hongguo',
            source: '红果短剧',
            totalEpisodes: 60,
          ),
        ],
        nextCursor: null,
        hasMore: false,
      );
    }
    return const VideoFeedPage(
      items: [
        VideoFeedItem(
          id: 'h1',
          title: '总裁第一部',
          sourceId: 'hongguo',
          source: '红果短剧',
          totalEpisodes: 80,
        ),
      ],
      nextCursor: 'p2',
      hasMore: true,
    );
  }

  @override
  Future<void> close() async {}
}
