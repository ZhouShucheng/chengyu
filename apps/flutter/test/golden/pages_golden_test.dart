import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/app/app_shell.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/vault/vault.dart';
import 'package:chengyu_app/capabilities/playback/audio_focus.dart';
import 'package:chengyu_app/capabilities/playback/playback.dart';
import 'package:chengyu_app/capabilities/player_system/player_system.dart';
import 'package:chengyu_app/capabilities/share/share.dart';
import 'package:chengyu_app/capabilities/video_library/video_library.dart';
import 'package:chengyu_app/features/media/media_viewer_page.dart';
import 'package:chengyu_app/features/media/playable.dart';
import 'package:chengyu_app/capabilities/video_feed/video_feed.dart';
import 'package:chengyu_app/features/video/pages/video_home_page.dart';
import 'package:chengyu_app/features/video/pages/video_settings_page.dart';
import 'package:chengyu_app/features/video/pages/video_lists_page.dart';
import 'package:chengyu_app/features/video/player/video_feed_player.dart';
import 'package:chengyu_app/features/video/player/video_hud_editor.dart';
import 'package:chengyu_app/features/video/player/video_series_player.dart';
import 'package:chengyu_app/features/video/session/video_catalog.dart';
import 'package:chengyu_app/features/video/session/video_feed_session.dart';
import 'package:chengyu_app/features/video/session/video_models.dart';
import 'package:chengyu_app/features/video/session/video_prefs_controller.dart';
import 'package:chengyu_app/features/video/session/video_progress_store.dart';
import 'package:chengyu_app/features/video/session/video_stores.dart';
import 'package:chengyu_app/features/video_library/video_library_page.dart';
import 'package:chengyu_app/features/themes/motion_preset_controller.dart';
import 'package:chengyu_app/features/themes/motion_program_editor_page.dart';
import 'package:chengyu_app/features/themes/motion_targets_page.dart';
import 'package:chengyu_app/features/themes/motion_preset_page.dart';
import 'package:chengyu_app/ui/ui.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/core/media/plan.dart';
import 'package:chengyu_app/features/media/parse_history_page.dart';
import 'package:chengyu_app/features/media/media_clip_dialog.dart';
import 'package:chengyu_app/features/media/media_result_card.dart';
import 'package:chengyu_app/features/media/media_result_skeleton.dart';
import 'package:chengyu_app/features/media/parse_session.dart';
import 'package:chengyu_app/features/media/task.dart';
import 'package:chengyu_app/features/media/tasks_page.dart';
import 'package:chengyu_app/capabilities/music_library/music_library.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/netease/netease_credential.dart';
import 'package:chengyu_app/capabilities/music_feed/sources/qq/qq_credential.dart';
import 'package:chengyu_app/features/music/pages/downloaded_music_page.dart';
import 'package:chengyu_app/features/music/pages/local_music_page.dart';
import 'package:chengyu_app/features/music/widgets/mini_music_player.dart';
import 'package:chengyu_app/features/music/widgets/netease_account_tab.dart';
import 'package:chengyu_app/features/music/widgets/qq_account_tab.dart';
import 'package:chengyu_app/features/music/widgets/music_artwork_loader.dart';
import 'package:chengyu_app/features/music/pages/music_mine_tab.dart';
import 'package:chengyu_app/features/music/session/music_library_controller.dart';
import 'package:chengyu_app/features/music/session/music_library_store.dart';
import 'package:chengyu_app/features/music/pages/music_recommendation_settings_page.dart';
import 'package:chengyu_app/features/music/pages/recommended_playlist_page.dart';
import 'package:chengyu_app/features/music/pages/recommended_playlists_page.dart';
import 'package:chengyu_app/features/music/pages/chart_detail_page.dart';
import 'package:chengyu_app/features/music/pages/charts_page.dart';
import 'package:chengyu_app/features/music/session/music_playlists_controller.dart';
import 'package:chengyu_app/features/music/session/music_charts_controller.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/netease/netease_login_provider.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/qq/qq_login_provider.dart';
import 'package:chengyu_app/capabilities/platform_login/providers/soda/soda_login_provider.dart';
import 'package:chengyu_app/capabilities/platform_login/platform_login_types.dart';
import 'package:chengyu_app/features/platform_login/platform_login_controller.dart';
import 'package:chengyu_app/features/platform_login/platform_login_page.dart';
import 'package:chengyu_app/features/bookmarks/bookmark_store.dart';
import 'package:chengyu_app/features/bookmarks/bookmarks_page.dart';
import 'package:chengyu_app/features/music/player/music_player_page.dart';
import 'package:chengyu_app/features/music/player/music_player_stage.dart';
import 'package:chengyu_app/features/music/session/music_cover_color.dart';
import 'package:chengyu_app/features/music/session/music_player_mode.dart';
import 'package:chengyu_app/features/music/session/music_progress_store.dart';
import 'package:chengyu_app/features/music/session/music_recent_store.dart';
import 'package:chengyu_app/features/music/session/music_recommendation_controller.dart';
import 'package:chengyu_app/features/music/session/music_session.dart';
import 'package:chengyu_app/features/music/session/music_session_store.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/features/music/session/netease_account_library_controller.dart';
import 'package:chengyu_app/features/music/session/qq_account_library_controller.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';

import '../support/fake_ios_files.dart';
import '../support/fake_music_feed.dart';
import '../support/fake_music_library.dart';
import '../support/fake_music_playback.dart';
import '../support/soda_fixtures.dart';
import '../support/video_fakes.dart';

/// 音乐播放器 golden 允许 0.1% 像素差异：黑胶唱片、唱臂与渐变光晕由
/// CustomPainter 绘制，arm64 本机与 x64 CI 的抗锯齿边缘会有极少量取整差异。
Future<void> _expectMusicGolden(Finder finder, String golden) async {
  await _expectTolerantGolden(finder, golden);
}

/// 视频长按预览 golden 含预览帧缩放，同样允许跨架构 0.1% 取整差异。
Future<void> _expectVideoScrubGolden(Finder finder, String golden) async {
  await _expectTolerantGolden(finder, golden);
}

Future<void> _expectTolerantGolden(Finder finder, String golden) async {
  final previous = goldenFileComparator;
  goldenFileComparator = _TolerantGoldenComparator(
    Uri.parse('test/golden/pages_golden_test.dart'),
    precisionTolerance: 0.001,
  );
  try {
    await expectLater(finder, matchesGoldenFile(golden));
  } finally {
    goldenFileComparator = previous;
  }
}

class _TolerantGoldenComparator extends LocalFileComparator {
  _TolerantGoldenComparator(super.testFile, {required this.precisionTolerance});

  final double precisionTolerance;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    final passed = result.passed || result.diffPercent <= precisionTolerance;
    if (passed) {
      result.dispose();
      return true;
    }
    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }
}

/// Spike C 的视觉基线：390×844，1x，像素主题。
///
/// 用 golden 而不是浏览器截图：这台机器没有 GPU，headless Chromium 的 WebGL
/// 上下文会反复丢失；golden 走软件光栅化，结果稳定。
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final font = rootBundle.load(
      'assets/fonts/fusion-pixel-12px-proportional-sc.ttf',
    );
    final pixel = FontLoader(PixelDarkTheme().tokens.type.family)
      ..addFont(font);
    final sans = FontLoader('sans-serif')..addFont(font);
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await Future.wait([pixel.load(), sans.load(), icons.load()]);
  });

  Future<void> renderPage(
    WidgetTester tester,
    Widget page, {
    Size size = const Size(390, 844),
    AppTheme? theme,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final actualTheme = theme ?? defaultTheme;
    final tokens = actualTheme.tokens;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: actualTheme,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              useMaterial3: true,
              fontFamily: tokens.type.family,
              scaffoldBackgroundColor: tokens.colors.page,
              splashFactory: NoSplash.splashFactory,
            ),
            home: page,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> render(WidgetTester tester, int tab) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final tokens = defaultTheme.tokens;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              useMaterial3: true,
              fontFamily: tokens.type.family,
              scaffoldBackgroundColor: tokens.colors.page,
              splashFactory: NoSplash.splashFactory,
            ),
            home: AppShell(
              initialIndex: tab,
              videoLibrary: const _GoldenVideoLibrary(),
              videoProgressStore: MemoryVideoProgressStore(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('设置页', (tester) async {
    await render(tester, 4);
    await expectLater(
      find.byType(AppShell),
      matchesGoldenFile('goldens/settings.png'),
    );
  });

  testWidgets('书签页', (tester) async {
    final files = _GoldenFiles();
    final store = BookmarkStore(
      sink: JsonBookmarkSink(files),
      trashSink: JsonBookmarkTrashSink(files),
    );
    addTearDown(store.dispose);
    await store.init();
    final dev = store.addFolder('root', '开发')!;
    store.addBookmark(dev.id, 'Flutter 文档', 'https://flutter.dev');
    store.addBookmark(
      'root',
      '成屿仓库',
      'https://github.com/ZhouShucheng/chengyu',
    );
    await renderPage(
      tester,
      PixelPage(
        child: BookmarksPage(store: store, files: files, showBack: true),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(BookmarksPage),
      matchesGoldenFile('goldens/bookmarks.png'),
    );
  });

  testWidgets('工具页', (tester) async {
    await render(tester, 3);
    await expectLater(
      find.byType(AppShell),
      matchesGoldenFile('goldens/tools.png'),
    );
  });

  testWidgets('首页', (tester) async {
    await render(tester, 0);
    expect(find.byKey(const ValueKey('home-tile-parse')), findsOneWidget);
    await expectLater(
      find.byType(AppShell),
      matchesGoldenFile('goldens/home.png'),
    );
  });

  testWidgets('解析页', (tester) async {
    await render(tester, 0);
    await tester.tap(find.byKey(const ValueKey('top-tab-2')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AppShell),
      matchesGoldenFile('goldens/media.png'),
    );
  });

  testWidgets('首页编辑态', (tester) async {
    await render(tester, 0);
    await tester.tap(find.byKey(const ValueKey('home-edit-toggle')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AppShell),
      matchesGoldenFile('goldens/home_edit.png'),
    );
  });

  testWidgets('侧边栏', (tester) async {
    await render(tester, 0);
    await tester.tap(find.byKey(const ValueKey('open-menu')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AppShell),
      matchesGoldenFile('goldens/drawer.png'),
    );
  });

  testWidgets('侧边栏（错峰折叠）', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tokens = defaultTheme.tokens;
    const drawerTarget = MotionTargetScope(
      MotionScopeLevel.anchor,
      MotionAnchorIds.drawer,
    );
    const drawerMatch = {'surface': 'drawer'};
    final profile = snapshotMotionProfile(tokens.motion)
        .withBinding(
          const MotionBinding(
            trigger: MotionTriggerKind.surfaceOpen,
            scope: drawerTarget,
            match: drawerMatch,
            programId: 'builtin.drawer.open.stagger',
          ),
        )
        .withBinding(
          const MotionBinding(
            trigger: MotionTriggerKind.surfaceClose,
            scope: drawerTarget,
            match: drawerMatch,
            programId: 'builtin.drawer.open.stagger',
          ),
        );
    final preset = MotionPreset(
      id: 'golden-drawer-stagger',
      name: '错峰',
      colorIndex: 1,
      profile: profile,
    );
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        preset: preset,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              useMaterial3: true,
              fontFamily: tokens.type.family,
              scaffoldBackgroundColor: tokens.colors.page,
              splashFactory: NoSplash.splashFactory,
            ),
            home: const AppShell(initialIndex: 0),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-menu')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AppShell),
      matchesGoldenFile('goldens/drawer_stagger.png'),
    );
  });

  testWidgets('占位页', (tester) async {
    await render(tester, 0);
    await tester.tap(find.byKey(const ValueKey('top-tab-0')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AppShell),
      matchesGoldenFile('goldens/placeholder.png'),
    );
  });

  testWidgets('解析结果（视频 + 音频 + 封面）', (tester) async {
    await renderPage(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          padding: defaultTheme.tokens.metrics.pagePadding,
          child: MediaResultCard(
            plan: _mixedPlan,
            audioExtraction: true,
            selected: const {0, 2, 3},
            videoVariantIndex: null,
            audioVariantIndex: null,
            coverSelected: false,
            submitted: false,
            clipSupported: true,
            onClip: () {},
            onToggle: (_, _) {},
            onCoverChanged: (_) {},
            onSelectAllImages: (_, _) {},
            onSelectVideo: (_) {},
            onSelectAudio: (_) {},
            onDownload: () {},
            onOpenTasks: () {},
            onDownloadCover: (_) {},
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(MediaResultCard),
      matchesGoldenFile('goldens/media_result_video.png'),
    );
  });

  testWidgets('解析结果（图文 + 音频）', (tester) async {
    await renderPage(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          padding: defaultTheme.tokens.metrics.pagePadding,
          child: MediaResultCard(
            plan: _imagesPlan,
            audioExtraction: true,
            selected: const {0, 1, 2, 3},
            videoVariantIndex: null,
            audioVariantIndex: null,
            coverSelected: true,
            submitted: false,
            onToggle: (_, _) {},
            onCoverChanged: (_) {},
            onSelectAllImages: (_, _) {},
            onSelectVideo: (_) {},
            onSelectAudio: (_) {},
            onDownload: () {},
            onOpenTasks: () {},
            onDownloadCover: (_) {},
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(MediaResultCard),
      matchesGoldenFile('goldens/media_result_images.png'),
    );
  });

  testWidgets('解析结果（可裁剪视频）', (tester) async {
    await renderPage(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          padding: defaultTheme.tokens.metrics.pagePadding,
          child: MediaResultCard(
            plan: _clipPlan,
            audioExtraction: true,
            selected: const {0, 3},
            videoVariantIndex: 0,
            audioVariantIndex: 3,
            coverSelected: false,
            submitted: false,
            clipSupported: true,
            onClip: () {},
            onToggle: (_, _) {},
            onCoverChanged: (_) {},
            onSelectAllImages: (_, _) {},
            onSelectVideo: (_) {},
            onSelectAudio: (_) {},
            onDownload: () {},
            onOpenTasks: () {},
            onDownloadCover: (_) {},
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(MediaResultCard),
      matchesGoldenFile('goldens/media_result_clip.png'),
    );
  });

  testWidgets('选择视频画质弹层', (tester) async {
    await renderPage(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => PixelButton(
            label: '打开画质',
            onTap: () {
              showPixelChoiceDialog<int>(
                context: context,
                title: '选择视频画质',
                options: const [
                  PixelChoiceOption(
                    value: 0,
                    title: '1080p',
                    detail: 'H.264 · 4.1 Mbps · 67.4 MB',
                    selected: true,
                  ),
                  PixelChoiceOption(
                    value: 1,
                    title: '720p',
                    detail: 'H.264 · 1.5 Mbps · 24.5 MB',
                  ),
                  PixelChoiceOption(
                    value: 2,
                    title: '480p',
                    detail: 'H.264 · 794 kbps · 13 MB',
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开画质'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(Dialog),
      matchesGoldenFile('goldens/media_choice_dialog.png'),
    );
  });

  testWidgets('推荐源分组动作表', (tester) async {
    final tokens = defaultTheme.tokens;
    await renderPage(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => PixelButton(
            label: '打开推荐源',
            onTap: () {
              showPixelTabbedActionSheet<String>(
                context: context,
                title: '推荐源',
                tabs: [
                  PixelSheetTab(
                    icon: tokens.icons.playlist,
                    label: '推荐源',
                    actions: [
                      PixelSheetAction(
                        icon: tokens.icons.folder,
                        label: '本地',
                        value: 'local',
                      ),
                      PixelSheetAction(
                        icon: tokens.icons.flame,
                        label: '汽水音乐（当前）',
                        value: 'soda',
                      ),
                      PixelSheetAction(
                        icon: tokens.icons.music,
                        label: 'QQ 音乐',
                        value: 'qq',
                      ),
                      PixelSheetAction(
                        icon: tokens.icons.music,
                        label: '网易云音乐',
                        value: 'netease',
                      ),
                      PixelSheetAction(
                        icon: tokens.icons.public,
                        label: '自定义授权音源',
                        value: 'custom',
                      ),
                    ],
                  ),
                  PixelSheetTab(
                    icon: tokens.icons.person,
                    label: '登录可选',
                    actions: [
                      PixelSheetAction(
                        icon: tokens.icons.person,
                        label: '汽水音乐',
                        trailing: '未登录',
                        value: 'soda-account',
                      ),
                      PixelSheetAction(
                        icon: tokens.icons.person,
                        label: 'QQ 音乐',
                        trailing: '未登录',
                        value: 'qq-account',
                      ),
                      PixelSheetAction(
                        icon: tokens.icons.person,
                        label: '网易云音乐',
                        trailing: '云村用户',
                        value: 'netease-account',
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开推荐源'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/sheet_tabs_source.png'),
    );
    await tester.tap(find.text('登录可选'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/sheet_tabs_account.png'),
    );
  });

  testWidgets('只下载其中一段弹窗', (tester) async {
    await renderPage(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => PixelButton(
            label: '打开片段',
            onTap: () {
              showMediaClipDialog(
                context,
                durationMs: 137000,
                media: const [
                  MediaAsset(
                    index: 0,
                    role: MediaAssetRole.video,
                    label: '1080P',
                    fileName: '示例.mp4',
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开片段'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(Dialog),
      matchesGoldenFile('goldens/media_clip_dialog.png'),
    );
  });

  testWidgets('解析结果轮廓', (tester) async {
    await renderPage(
      tester,
      const Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.all(16),
          child: MediaResultSkeleton(),
        ),
      ),
    );
    await expectLater(
      find.byType(MediaResultSkeleton),
      matchesGoldenFile('goldens/media_result_skeleton.png'),
    );
  });

  testWidgets('下载任务页', (tester) async {
    final store = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullMediaHistory(),
    );
    store.tasks.add(
      MediaTask(
          id: 't1',
          plan: _samplePlan,
          selectedIndices: {0},
          createdAt: DateTime(2026, 12, 12, 8, 30),
        )
        ..phase = TaskPhase.paused
        ..progress = 0.42
        ..files.add('Download/示例作品.mp4')
        ..savedFiles = 1
        ..bytes = 8 * 1024 * 1024,
    );
    store.entries.add(
      MediaHistoryEntry(
        title: '示例作品',
        platform: 'douyin',
        kind: 'video',
        state: TaskPhase.done,
        createdAt: DateTime(2026, 12, 12, 7, 10),
        files: 3,
        bytes: 2831155,
        author: '示例作者',
        durationMs: 15000,
        playables: const [
          MediaPlayable(
            kind: MediaPlayableKind.video,
            name: '示例视频.mp4',
            location: DownloadLocation.file('/tmp/示例视频.mp4'),
          ),
          MediaPlayable(
            kind: MediaPlayableKind.audio,
            name: '示例音频.m4a',
            location: DownloadLocation.file('/tmp/示例音频.m4a'),
          ),
          MediaPlayable(
            kind: MediaPlayableKind.image,
            name: '示例封面.jpg',
            location: DownloadLocation.file('/tmp/示例封面.jpg'),
          ),
        ],
      ),
    );
    await renderPage(tester, TasksPage(store: store));
    await expectLater(
      find.byType(TasksPage),
      matchesGoldenFile('goldens/tasks.png'),
    );
  });

  testWidgets('媒体查看器', (tester) async {
    final engine = _GoldenPlaybackEngine(
      images: {
        '/tmp/示例图片.png': base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
        ),
      },
    );
    await renderPage(
      tester,
      MediaViewerPage(
        title: '示例作品',
        engine: engine,
        items: const [
          MediaPlayable(
            kind: MediaPlayableKind.image,
            name: '示例图片.png',
            location: DownloadLocation.file('/tmp/示例图片.png'),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MediaViewerPage),
      matchesGoldenFile('goldens/media_viewer.png'),
    );
  });

  Future<MusicPlaybackSession> musicGoldenSession() async {
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 3),
    );
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    await session.playQueue([
      const MusicTrack(
        title: '示例音频',
        location: DownloadLocation.file('/tmp/示例音频.m4a'),
        artist: '示例作者',
        source: '抖音',
        fileName: '示例音频_音频.m4a',
        duration: Duration(minutes: 3),
      ),
      const MusicTrack(
        title: '下一首音频',
        location: DownloadLocation.file('/tmp/下一首音频.m4a'),
        artist: '示例作者',
        source: '抖音',
        fileName: '下一首音频_音频.m4a',
        duration: Duration(minutes: 2),
      ),
    ], startIndex: 0);
    engine.opened['/tmp/示例音频.m4a']!.setPosition(const Duration(seconds: 42));
    addTearDown(session.dispose);
    return session;
  }

  testWidgets('音乐播放器', (tester) async {
    final session = await musicGoldenSession();
    await renderPage(tester, MusicPlayerPage(session: session));
    await _expectMusicGolden(
      find.byType(MusicPlayerPage),
      'goldens/music_player.png',
    );
  });

  testWidgets('音乐播放器（浅色）', (tester) async {
    final session = await musicGoldenSession();
    await renderPage(
      tester,
      MusicPlayerPage(session: session),
      theme: DeepseekLightTheme(),
    );
    await _expectMusicGolden(
      find.byType(MusicPlayerPage),
      'goldens/music_player_light.png',
    );
  });

  testWidgets('音乐播放器（夜间）', (tester) async {
    final session = await musicGoldenSession();
    await renderPage(
      tester,
      MusicPlayerPage(session: session),
      theme: DeepseekDarkTheme(),
    );
    await _expectMusicGolden(
      find.byType(MusicPlayerPage),
      'goldens/music_player_dark.png',
    );
  });

  MusicPlayerModeController sodaMode() {
    final controller = MusicPlayerModeController(
      store: MemoryMusicPlayerModeStore(),
      initial: MusicPlayerMode.soda,
    );
    addTearDown(controller.dispose);
    return controller;
  }

  testWidgets('音乐播放器（仿汽水）', (tester) async {
    final session = await musicGoldenSession();
    final mode = sodaMode();
    await renderPage(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MusicPlayerPage),
      matchesGoldenFile('goldens/soda_music_player.png'),
    );
  });

  testWidgets('音乐播放器（仿汽水 · 浅色）', (tester) async {
    final session = await musicGoldenSession();
    final mode = sodaMode();
    await renderPage(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
      theme: DeepseekLightTheme(),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MusicPlayerPage),
      matchesGoldenFile('goldens/soda_music_player_light.png'),
    );
  });

  testWidgets('音乐播放器（仿汽水 · 夜间）', (tester) async {
    final session = await musicGoldenSession();
    final mode = sodaMode();
    await renderPage(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
      theme: DeepseekDarkTheme(),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MusicPlayerPage),
      matchesGoldenFile('goldens/soda_music_player_dark.png'),
    );
  });

  testWidgets('音乐播放器（仿汽水 · 空态）', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final mode = sodaMode();
    await renderPage(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MusicPlayerPage),
      matchesGoldenFile('goldens/soda_music_player_empty.png'),
    );
  });

  testWidgets('音乐播放器（仿汽水 · 更多面板）', (tester) async {
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 3),
    );
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    await session.playQueue([
      for (var i = 1; i <= 5; i += 1)
        MusicTrack(
          title: '示例音频 $i',
          location: DownloadLocation.file('/tmp/示例音频$i.m4a'),
          artist: '示例作者',
          source: '抖音',
          fileName: '示例音频${i}_音频.m4a',
          duration: const Duration(minutes: 3),
        ),
    ], startIndex: 0);
    engine.opened['/tmp/示例音频1.m4a']!.setPosition(const Duration(seconds: 42));
    addTearDown(session.dispose);
    final mode = sodaMode();
    await renderPage(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
    );
    await tester.tap(find.byKey(const ValueKey('soda-more')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/soda_more_sheet.png'),
    );
  });

  testWidgets('推荐歌单页', (tester) async {
    final session = MusicPlaybackSession(
      engine: FakeMusicPlaybackEngine(),
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final controller = MusicRecommendedPlaylistsController(
      tabStore: MemoryMusicPlaylistsTabStore('soda'),
      playlistFetcher: (sourceId, {offset = 0, limit = 20}) async =>
          const MusicFeedPlaylistPage(
            items: [
              MusicFeedPlaylist(id: 'pl-1', title: '深夜松弛歌单', trackCount: 42),
              MusicFeedPlaylist(id: 'pl-2', title: '通勤路上的低音炮', trackCount: 18),
              MusicFeedPlaylist(id: 'pl-3', title: '午后咖啡馆爵士', trackCount: 27),
              MusicFeedPlaylist(id: 'pl-4', title: '周末公路旅行', trackCount: 35),
            ],
            nextOffset: 4,
          ),
      tracksFetcher: (
        sourceId,
        playlistId, {
        offset = 0,
        limit = 100,
        cursor,
      }) async => const MusicFeedPlaylistTrackPage(items: []),
    );
    addTearDown(controller.dispose);
    await renderPage(
      tester,
      RecommendedPlaylistsPage(session: session, controller: controller),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/recommended_playlists.png'),
    );
  });

  testWidgets('推荐歌单详情页', (tester) async {
    final session = MusicPlaybackSession(
      engine: FakeMusicPlaybackEngine(),
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final controller = MusicRecommendedPlaylistsController(
      tabStore: MemoryMusicPlaylistsTabStore('soda'),
      playlistFetcher: (sourceId, {offset = 0, limit = 20}) async =>
          const MusicFeedPlaylistPage(items: []),
      tracksFetcher:
          (sourceId, playlistId, {offset = 0, limit = 100, cursor}) async =>
              const MusicFeedPlaylistTrackPage(
                items: [
                  MusicFeedItem(
                    id: 't1',
                    title: '晚风',
                    artist: '示例歌手甲',
                    source: '汽水音乐',
                  ),
                  MusicFeedItem(
                    id: 't2',
                    title: '雨停之前',
                    artist: '示例歌手乙',
                    source: '汽水音乐',
                  ),
                  MusicFeedItem(
                    id: 't3',
                    title: '旧唱片',
                    artist: '示例歌手丙',
                    source: '汽水音乐',
                  ),
                ],
                nextOffset: 3,
                playlist: MusicFeedPlaylist(
                  id: 'pl-1',
                  title: '深夜松弛歌单',
                  trackCount: 3,
                  owner: '汽水音乐',
                  description: '给加班后的夜晚一点留白。',
                ),
              ),
    );
    addTearDown(controller.dispose);
    await renderPage(
      tester,
      RecommendedPlaylistPage(
        session: session,
        controller: controller,
        sourceId: 'soda',
        playlist: const MusicFeedPlaylist(
          id: 'pl-1',
          title: '深夜松弛歌单',
          trackCount: 3,
        ),
      ),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/recommended_playlist.png'),
    );
  });

  testWidgets('榜单页', (tester) async {
    final session = MusicPlaybackSession(
      engine: FakeMusicPlaybackEngine(),
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final controller = MusicRecommendedChartsController(
      tabStore: MemoryMusicChartsTabStore('soda'),
      chartsFetcher: (sourceId) async => MusicFeedChartPage(
        items: [
          for (var i = 1; i <= 9; i += 1)
            MusicFeedChart(
              id: 'ch-$i',
              title: i == 1 ? '热歌榜' : '汽水榜 $i',
              updateFrequency: i == 1 ? '每周四更新' : null,
              trackCount: i == 1 ? 50 : null,
            ),
        ],
      ),
      tracksFetcher: (sourceId, chartId, {offset = 0, limit = 100}) async =>
          const MusicFeedChartTrackPage(items: []),
    );
    addTearDown(controller.dispose);
    await renderPage(
      tester,
      ChartsPage(session: session, controller: controller),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/charts.png'),
    );
  });

  testWidgets('榜单详情页', (tester) async {
    final session = MusicPlaybackSession(
      engine: FakeMusicPlaybackEngine(),
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final controller = MusicRecommendedChartsController(
      tabStore: MemoryMusicChartsTabStore('soda'),
      chartsFetcher: (sourceId) async => const MusicFeedChartPage(items: []),
      tracksFetcher: (sourceId, chartId, {offset = 0, limit = 100}) async =>
          const MusicFeedChartTrackPage(
            items: [
              MusicFeedItem(
                id: 't1',
                title: '晚风',
                artist: '示例歌手甲',
                source: '汽水音乐',
              ),
              MusicFeedItem(
                id: 't2',
                title: '雨停之前',
                artist: '示例歌手乙',
                source: '汽水音乐',
              ),
              MusicFeedItem(
                id: 't3',
                title: '旧唱片',
                artist: '示例歌手丙',
                source: '汽水音乐',
              ),
            ],
            nextOffset: 3,
            chart: MusicFeedChart(
              id: 'ch-1',
              title: '热歌榜',
              trackCount: 3,
              description: '汽水音乐内每周热度最高的50首歌，每周四更新',
            ),
          ),
    );
    addTearDown(controller.dispose);
    await renderPage(
      tester,
      ChartDetailPage(
        session: session,
        controller: controller,
        sourceId: 'soda',
        chart: const MusicFeedChart(id: 'ch-1', title: '热歌榜', trackCount: 3),
      ),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/chart_detail.png'),
    );
  });

  testWidgets('音乐播放器（仿汽水 · 倍速弹窗）', (tester) async {
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 3),
    );
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    await session.playQueue([
      const MusicTrack(
        title: '示例音频',
        location: DownloadLocation.file('/tmp/示例音频.m4a'),
        artist: '示例作者',
        source: '抖音',
        fileName: '示例音频_音频.m4a',
        duration: Duration(minutes: 3),
      ),
    ], startIndex: 0);
    await session.setSpeed(1.1);
    addTearDown(session.dispose);
    final mode = sodaMode();
    await renderPage(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
    );
    await tester.tap(find.byKey(const ValueKey('soda-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('soda-more-speed')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/soda_speed_sheet.png'),
    );
  });

  testWidgets('音乐播放器（仿汽水 · 推荐流）', (tester) async {
    final store = await configuredFeedStore();
    addTearDown(store.dispose);
    final transport = FakeMusicFeedTransport(
      (_) => fakeFeedJson({
        'items': [
          fakeFeedItemJson('t1', title: '推荐歌曲一', artist: '示例歌手', album: '示例专辑'),
          fakeFeedItemJson('t2', title: '推荐歌曲二', artist: '示例歌手', album: '示例专辑'),
        ],
        'nextCursor': null,
        'hasMore': false,
      }),
    );
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 3),
    );
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: fakeSourceFactory(transport),
    );
    addTearDown(controller.dispose);
    final mode = sodaMode();
    await renderPage(
      tester,
      MusicPlayerStage(
        session: session,
        modeController: mode,
        embedded: true,
        onCollapse: () {},
        onOpenLibrary: () {},
        recommendations: controller,
      ),
    );
    await tester.pumpAndSettle();
    expect(session.currentTrack?.remote?.id, 't1');
    await expectLater(
      find.byType(MusicPlayerStage),
      matchesGoldenFile('goldens/soda_recommend_feed.png'),
    );
  });

  testWidgets('音乐播放器（仿汽水 · 推荐流播放列表）', (tester) async {
    final store = await configuredFeedStore();
    addTearDown(store.dispose);
    final transport = FakeMusicFeedTransport(
      (_) => fakeFeedJson({
        'items': [
          for (var i = 1; i <= 6; i += 1)
            fakeFeedItemJson(
              't$i',
              title: '推荐歌曲$i',
              artist: '示例歌手',
              album: '示例专辑',
            ),
        ],
        'nextCursor': null,
        'hasMore': false,
      }),
    );
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 3),
    );
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: fakeSourceFactory(transport),
    );
    addTearDown(controller.dispose);
    final mode = sodaMode();
    await renderPage(
      tester,
      MusicPlayerStage(
        session: session,
        modeController: mode,
        embedded: true,
        onCollapse: () {},
        onOpenLibrary: () {},
        recommendations: controller,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('soda-more')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('soda-playlist-expand')),
    );
    await tester.tap(find.byKey(const ValueKey('soda-playlist-expand')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/soda_recommend_playlist.png'),
    );
  });

  testWidgets('音乐播放器（仿汽水 · 歌词与全屏歌词）', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    await store.setMusicFeedSource('soda');
    addTearDown(store.dispose);
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.endsWith('/h5/seo_track')) {
        final id = uri.queryParameters['track_id'];
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture(
            id == '1001' ? 'seo_track_lyrics.json' : 'seo_track_preview.json',
          ),
        );
      }
      if (uri.path.contains('/charts/')) {
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('chart.json'),
        );
      }
      if (request.url == 'https://player.example.com/info/1001') {
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('player_info_full.json'),
        );
      }
      if (request.url == 'https://player.example.com/info/1002') {
        return MusicFeedHttpResponse(
          status: 200,
          body: loadSodaFixture('player_info_preview.json'),
        );
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 3),
    );
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
      snapshotEnabled: false,
    );
    addTearDown(session.dispose);
    final controller = MusicRecommendationController(
      session: session,
      settings: store,
      sourceFactory: (descriptor, settings) =>
          SodaMusicFeedSource(transport: transport),
    );
    addTearDown(controller.dispose);
    final mode = sodaMode();
    await renderPage(
      tester,
      MusicPlayerStage(
        session: session,
        modeController: mode,
        embedded: true,
        active: true,
        onCollapse: () {},
        onOpenLibrary: () {},
        recommendations: controller,
      ),
    );
    await tester.pumpAndSettle();
    expect(session.currentTrack?.remote?.id, '1001');
    final remote =
        engine.remoteOpened['https://cdn.example.com/full/1001.m4a']!;
    remote.setPosition(const Duration(milliseconds: 2500));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MusicPlayerStage),
      matchesGoldenFile('goldens/soda_recommend_lyrics.png'),
    );
    await tester.tap(find.byKey(const ValueKey('soda-lyric-open')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/soda_lyrics_overlay.png'),
    );
  });

  testWidgets('在线推荐设置页', (tester) async {
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: MemoryCredentialVault(),
    );
    await store.init();
    addTearDown(store.dispose);
    await renderPage(tester, MusicRecommendationSettingsPage(store: store));
    await expectLater(
      find.byType(MusicRecommendationSettingsPage),
      matchesGoldenFile('goldens/music_recommendation_settings.png'),
    );
  });

  testWidgets('平台登录管理（全部 / 解析）', (tester) async {
    final vault = MemoryCredentialVault();
    final controller = PlatformLoginController(
      vault: vault,
      providers: [
        SodaLoginProvider(),
        QqLoginProvider(),
        NeteaseLoginProvider(),
      ],
    );
    await controller.init();
    addTearDown(controller.dispose);
    final store = MediaSettingsStore(
      sink: MemoryMediaSettingsSink(),
      vault: vault,
    );
    await store.init();
    addTearDown(store.dispose);
    await renderPage(
      tester,
      PlatformLoginPage(controller: controller, settings: store),
    );
    await expectLater(
      find.byType(PlatformLoginPage),
      matchesGoldenFile('goldens/platform_login_all.png'),
    );
    await tester.tap(find.text('解析'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(PlatformLoginPage),
      matchesGoldenFile('goldens/platform_login_parse.png'),
    );
  });

  testWidgets('音乐播放器（仿汽水 · 封面取色）', (tester) async {
    const green = Color(0xFF44AA66);
    MusicCoverColorCache.resetForTest();
    MusicArtworkCache.resetForTest();
    addTearDown(MusicCoverColorCache.resetForTest);
    addTearDown(MusicArtworkCache.resetForTest);
    MusicCoverColorCache.profileLoaderOverride = (_) async =>
        const MusicCoverProfile(color: green, lightDirection: Offset(-1, -1));
    MusicArtworkCache.loaderOverride = (_) async => base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEUlEQVR4nGNwWZWGFTEMLQkALjdVAUX2xHMAAAAASUVORK5CYII=',
    );
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 3),
    );
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    await session.playQueue([
      const MusicTrack(
        title: '示例音频',
        location: DownloadLocation.file('/tmp/示例音频.m4a'),
        artist: '示例作者',
        source: '抖音',
        fileName: '示例音频_音频.m4a',
        duration: Duration(minutes: 3),
        cover: 'embedded:content://art/1',
      ),
    ], startIndex: 0);
    engine.opened['/tmp/示例音频.m4a']!.setPosition(const Duration(seconds: 42));
    addTearDown(session.dispose);
    final mode = sodaMode();
    await renderPage(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MusicPlayerPage),
      matchesGoldenFile('goldens/soda_music_player_tint.png'),
    );
  });

  testWidgets('音乐播放器（仿汽水 · 封面取色 · 日间氛围底）', (tester) async {
    const dominant = Color(0xFFD9A7B0);
    const ambient = Color(0xFFEDE8E1);
    MusicCoverColorCache.resetForTest();
    MusicArtworkCache.resetForTest();
    addTearDown(MusicCoverColorCache.resetForTest);
    addTearDown(MusicArtworkCache.resetForTest);
    MusicCoverColorCache.profileLoaderOverride = (_) async =>
        const MusicCoverProfile(
          color: dominant,
          ambientColor: ambient,
          lightDirection: Offset(-1, -1),
        );
    MusicArtworkCache.loaderOverride = (_) async => base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEUlEQVR4nGNwWZWGFTEMLQkALjdVAUX2xHMAAAAASUVORK5CYII=',
    );
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 3),
    );
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    await session.playQueue([
      const MusicTrack(
        title: '须尽欢 (DJKK版)',
        location: DownloadLocation.file('/tmp/须尽欢.m4a'),
        artist: '浅影阿',
        source: '本地音乐',
        fileName: '须尽欢_音频.m4a',
        duration: Duration(minutes: 3, seconds: 39),
        cover: 'embedded:content://art/1',
      ),
    ], startIndex: 0);
    engine.opened['/tmp/须尽欢.m4a']!.setPosition(const Duration(seconds: 13));
    addTearDown(session.dispose);
    final mode = sodaMode();
    await renderPage(
      tester,
      MusicPlayerPage(session: session, modeController: mode),
      theme: DeepseekLightTheme(),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MusicPlayerPage),
      matchesGoldenFile('goldens/soda_music_player_tint_day.png'),
    );
  });

  testWidgets('仿汽水音乐 tab（封面取色、播放键覆盖与更多面板盖住 tab 栏）', (tester) async {
    const green = Color(0xFF44AA66);
    MusicCoverColorCache.resetForTest();
    MusicArtworkCache.resetForTest();
    addTearDown(MusicCoverColorCache.resetForTest);
    addTearDown(MusicArtworkCache.resetForTest);
    MusicCoverColorCache.profileLoaderOverride = (_) async =>
        const MusicCoverProfile(color: green, lightDirection: Offset(-1, -1));
    MusicArtworkCache.loaderOverride = (_) async => base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEUlEQVR4nGNwWZWGFTEMLQkALjdVAUX2xHMAAAAASUVORK5CYII=',
    );
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 3),
    );
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final feedSession = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
      snapshotEnabled: false,
    );
    await feedSession.playFeedQueue([
      const MusicTrack(
        title: '示例音频',
        location: DownloadLocation.file('/tmp/示例音频.m4a'),
        artist: '示例作者',
        source: '抖音',
        fileName: '示例音频_音频.m4a',
        duration: Duration(minutes: 3),
        cover: 'embedded:content://art/1',
      ),
    ], startIndex: 0);
    addTearDown(feedSession.dispose);
    final mode = sodaMode();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tokens = defaultTheme.tokens;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              useMaterial3: true,
              fontFamily: tokens.type.family,
              scaffoldBackgroundColor: tokens.colors.page,
              splashFactory: NoSplash.splashFactory,
            ),
            home: AppShell(
              initialIndex: 2,
              files: FakeIosFiles(),
              videoLibrary: const _GoldenVideoLibrary(),
              videoProgressStore: MemoryVideoProgressStore(),
              musicSession: session,
              musicFeedSession: feedSession,
              musicPlayerMode: mode,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AppShell),
      matchesGoldenFile('goldens/soda_music_tab.png'),
    );
    await tester.tap(find.byKey(const ValueKey('soda-more')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/soda_music_tab_more.png'),
    );
  });

  testWidgets('音乐 tab（经典模式推荐页）', (tester) async {
    MusicCoverColorCache.resetForTest();
    MusicArtworkCache.resetForTest();
    addTearDown(MusicCoverColorCache.resetForTest);
    addTearDown(MusicArtworkCache.resetForTest);
    MusicCoverColorCache.profileLoaderOverride = (_) async => null;
    MusicArtworkCache.loaderOverride = (_) async => null;
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 3),
    );
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final feedSession = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
      snapshotEnabled: false,
    );
    await feedSession.playFeedQueue([
      const MusicTrack(
        title: '示例音频',
        location: DownloadLocation.file('/tmp/示例音频.m4a'),
        artist: '示例作者',
        source: '抖音',
        fileName: '示例音频_音频.m4a',
        duration: Duration(minutes: 3),
      ),
    ], startIndex: 0);
    addTearDown(feedSession.dispose);
    final mode = MusicPlayerModeController(
      store: MemoryMusicPlayerModeStore(MusicPlayerMode.classic),
      initial: MusicPlayerMode.classic,
    );
    addTearDown(mode.dispose);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tokens = defaultTheme.tokens;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              useMaterial3: true,
              fontFamily: tokens.type.family,
              scaffoldBackgroundColor: tokens.colors.page,
              splashFactory: NoSplash.splashFactory,
            ),
            home: AppShell(
              initialIndex: 2,
              files: FakeIosFiles(),
              videoLibrary: const _GoldenVideoLibrary(),
              videoProgressStore: MemoryVideoProgressStore(),
              musicSession: session,
              musicFeedSession: feedSession,
              musicPlayerMode: mode,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _expectMusicGolden(
      find.byType(AppShell),
      'goldens/music_tab_classic.png',
    );
  });

  testWidgets('仿汽水音乐 tab（普通播放器迷你条在 tab 栏上方）', (tester) async {
    MusicCoverColorCache.resetForTest();
    MusicArtworkCache.resetForTest();
    addTearDown(MusicCoverColorCache.resetForTest);
    addTearDown(MusicArtworkCache.resetForTest);
    MusicCoverColorCache.profileLoaderOverride = (_) async => null;
    MusicArtworkCache.loaderOverride = (_) async => null;
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 3),
    );
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    await session.playQueue([
      const MusicTrack(
        title: '歌单歌曲',
        location: DownloadLocation.file('/tmp/normal.m4a'),
        artist: '歌单作者',
        source: '抖音',
        duration: Duration(minutes: 3),
      ),
    ], startIndex: 0);
    addTearDown(session.dispose);
    final feedSession = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
      snapshotEnabled: false,
    );
    await feedSession.playFeedQueue([
      const MusicTrack(
        title: '推荐歌曲',
        location: DownloadLocation.file('/tmp/feed.m4a'),
        artist: '推荐歌手',
        source: '本地音乐',
        duration: Duration(minutes: 3),
      ),
    ], autoPlay: false);
    addTearDown(feedSession.dispose);
    final mode = sodaMode();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tokens = defaultTheme.tokens;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              useMaterial3: true,
              fontFamily: tokens.type.family,
              scaffoldBackgroundColor: tokens.colors.page,
              splashFactory: NoSplash.splashFactory,
            ),
            home: AppShell(
              initialIndex: 2,
              files: FakeIosFiles(),
              videoLibrary: const _GoldenVideoLibrary(),
              videoProgressStore: MemoryVideoProgressStore(),
              musicSession: session,
              musicFeedSession: feedSession,
              musicPlayerMode: mode,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AppShell),
      matchesGoldenFile('goldens/soda_music_tab_mini_player.png'),
    );
  });

  testWidgets('仿汽水推荐流播放时其它 tab 的音乐缩略图均衡器', (tester) async {
    MusicCoverColorCache.resetForTest();
    MusicArtworkCache.resetForTest();
    addTearDown(MusicCoverColorCache.resetForTest);
    addTearDown(MusicArtworkCache.resetForTest);
    MusicCoverColorCache.profileLoaderOverride = (_) async => null;
    MusicArtworkCache.loaderOverride = (_) async => base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEUlEQVR4nGNwWZWGFTEMLQkALjdVAUX2xHMAAAAASUVORK5CYII=',
    );
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 3),
    );
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final feedSession = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
      snapshotEnabled: false,
    );
    await feedSession.playFeedQueue([
      const MusicTrack(
        title: '推荐歌曲',
        location: DownloadLocation.file('/tmp/feed.m4a'),
        artist: '推荐歌手',
        source: '本地音乐',
        duration: Duration(minutes: 3),
        cover: 'embedded:content://art/feed',
      ),
    ], startIndex: 0);
    addTearDown(feedSession.dispose);
    final mode = sodaMode();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tokens = defaultTheme.tokens;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              useMaterial3: true,
              fontFamily: tokens.type.family,
              scaffoldBackgroundColor: tokens.colors.page,
              splashFactory: NoSplash.splashFactory,
            ),
            home: AppShell(
              initialIndex: 0,
              files: FakeIosFiles(),
              videoLibrary: const _GoldenVideoLibrary(),
              videoProgressStore: MemoryVideoProgressStore(),
              musicSession: session,
              musicFeedSession: feedSession,
              musicPlayerMode: mode,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AppShell),
      matchesGoldenFile('goldens/soda_tab_equalizer.png'),
    );
  });

  Future<MusicPlaybackSession> miniGoldenSession() async {
    final engine = FakeMusicPlaybackEngine(
      duration: const Duration(minutes: 3),
    );
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    await session.playQueue([
      const MusicTrack(
        title: '示例音频',
        location: DownloadLocation.file('/tmp/示例音频.m4a'),
        artist: '示例作者',
        source: '抖音',
        fileName: '示例音频_音频.m4a',
        duration: Duration(minutes: 3),
      ),
    ], startIndex: 0);
    engine.opened['/tmp/示例音频.m4a']!.setPosition(const Duration(seconds: 42));
    addTearDown(session.dispose);
    return session;
  }

  Future<void> renderMiniGolden(WidgetTester tester, {AppTheme? theme}) async {
    final session = await miniGoldenSession();
    await renderPage(
      tester,
      PixelPage(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: Text(
                  '示例页面',
                  style: (theme ?? defaultTheme).tokens.type.body,
                ),
              ),
            ),
            MusicMiniPlayer(session: session, onOpen: () {}),
          ],
        ),
      ),
      theme: theme,
    );
  }

  testWidgets('迷你播放条', (tester) async {
    await renderMiniGolden(tester);
    await expectLater(
      find.byType(PixelPage),
      matchesGoldenFile('goldens/music_mini_player.png'),
    );
  });

  testWidgets('迷你播放条（浅色）', (tester) async {
    await renderMiniGolden(tester, theme: DeepseekLightTheme());
    await expectLater(
      find.byType(PixelPage),
      matchesGoldenFile('goldens/music_mini_player_light.png'),
    );
  });

  testWidgets('迷你播放条（夜间）', (tester) async {
    await renderMiniGolden(tester, theme: DeepseekDarkTheme());
    await expectLater(
      find.byType(PixelPage),
      matchesGoldenFile('goldens/music_mini_player_dark.png'),
    );
  });

  Future<({MediaTaskStore store, MusicPlaybackSession session})>
  downloadedMusicFixture() async {
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    final store = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullMediaHistory(),
    );
    addTearDown(session.dispose);
    addTearDown(store.dispose);
    store.entries.addAll([
      MediaHistoryEntry(
        title: '示例音频作品',
        platform: 'douyin',
        kind: 'video',
        state: TaskPhase.done,
        createdAt: DateTime(2026, 12, 19, 10),
        files: 1,
        bytes: 1024,
        author: '示例作者',
        durationMs: 125000,
        playables: const [
          MediaPlayable(
            kind: MediaPlayableKind.audio,
            name: '示例音频作品_音频.m4a',
            location: DownloadLocation.file('/tmp/示例音频作品_音频.m4a'),
          ),
        ],
      ),
      MediaHistoryEntry(
        title: '另一条音频',
        platform: 'bilibili',
        kind: 'video',
        state: TaskPhase.done,
        createdAt: DateTime(2026, 12, 18, 10),
        files: 1,
        bytes: 1024,
        playables: const [
          MediaPlayable(
            kind: MediaPlayableKind.audio,
            name: '另一条音频_音频.m4a',
            location: DownloadLocation.file('/tmp/另一条音频_音频.m4a'),
          ),
        ],
      ),
    ]);
    return (store: store, session: session);
  }

  Future<
    ({
      MediaTaskStore store,
      MusicPlaybackSession session,
      MusicLibraryController library,
    })
  >
  musicHomeFixture() async {
    final fixture = await downloadedMusicFixture();
    await fixture.session.playQueue([
      const MusicTrack(
        title: '示例音频作品',
        location: DownloadLocation.file('/tmp/示例音频作品_音频.m4a'),
        artist: '示例作者',
        source: '抖音',
      ),
    ], startIndex: 0);
    final library = MusicLibraryController(
      library: FakeMusicLibrary(permission: MusicLibraryPermission.granted),
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(library.dispose);
    await library.load();
    return (store: fixture.store, session: fixture.session, library: library);
  }

  testWidgets('下载音频列表', (tester) async {
    final fixture = await downloadedMusicFixture();
    await renderPage(
      tester,
      DownloadedMusicPage(tasks: fixture.store, session: fixture.session),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(DownloadedMusicPage),
      matchesGoldenFile('goldens/music_library.png'),
    );
  });

  testWidgets('音乐首页', (tester) async {
    final fixture = await musicHomeFixture();
    await renderPage(
      tester,
      PixelPage(
        child: MusicMineTab(
          tasks: fixture.store,
          session: fixture.session,
          library: fixture.library,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(PixelPage),
      matchesGoldenFile('goldens/music_home.png'),
    );
  });

  testWidgets('QQ 音乐账号 tab', (tester) async {
    final fixture = await musicHomeFixture();
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path.contains('fcg_user_created_diss')) {
        return MusicFeedHttpResponse(
          status: 200,
          body: File('test/fixtures/music_feed/qq/account_created.json')
              .readAsStringSync(),
        );
      }
      if (uri.path.contains('fcg_get_profile_order_asset')) {
        return MusicFeedHttpResponse(
          status: 200,
          body: File('test/fixtures/music_feed/qq/account_collected.json')
              .readAsStringSync(),
        );
      }
      if (request.body?.contains('CgiGetDiss') ?? false) {
        return MusicFeedHttpResponse(
          status: 200,
          body: File('test/fixtures/music_feed/qq/account_liked.json')
              .readAsStringSync(),
        );
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final login = PlatformLoginController(
      vault: MemoryCredentialVault(),
      providers: [QqLoginProvider(transport: transport)],
    );
    await login.init();
    addTearDown(login.dispose);
    await login.completeLogin(
      'qq',
      PlatformLoginResult(
        credential: const QqCredential(
          uin: '10001',
          musicKey: 'music-key',
          nickname: 'QQ 测试用户',
        ).toJsonString(),
        profile: const PlatformAccountProfile(id: '10001', nickname: 'QQ 测试用户'),
      ),
    );
    final library = QqAccountLibraryController(
      platformLogin: login,
      transport: transport,
    );
    addTearDown(library.dispose);
    await library.ensureLoaded();
    await library.ensureFavoritesLoaded();
    await renderPage(
      tester,
      PixelPage(
        child: QqAccountTab(library: library, session: fixture.session),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(PixelPage),
      matchesGoldenFile('goldens/qq_account_tab.png'),
    );
  });

  testWidgets('网易云音乐账号 tab', (tester) async {
    final fixture = await musicHomeFixture();
    String fixtureText(String name) =>
        File('test/fixtures/music_feed/netease/$name').readAsStringSync();
    MusicFeedHttpResponse fixtureResponse(String name) =>
        MusicFeedHttpResponse(status: 200, body: fixtureText(name));
    final transport = FakeMusicFeedTransport((request) {
      final uri = Uri.parse(request.url);
      if (uri.path == '/api/user/playlist') {
        return fixtureResponse('account_playlists.json');
      }
      if (uri.path == '/api/v6/playlist/detail') {
        return fixtureResponse('account_liked_detail.json');
      }
      if (uri.path == '/api/v3/song/detail') {
        return fixtureResponse('account_songs.json');
      }
      if (uri.path == '/api/song/like/get') {
        return fixtureResponse('account_liked_ids.json');
      }
      return const MusicFeedHttpResponse(status: 404, body: '{}');
    });
    final login = PlatformLoginController(
      vault: MemoryCredentialVault(),
      providers: [NeteaseLoginProvider(transport: transport)],
    );
    await login.init();
    addTearDown(login.dispose);
    await login.completeLogin(
      'netease',
      PlatformLoginResult(
        credential: const NeteaseCredential(
          musicU: 'music-u',
          csrf: 'csrf-token',
          uid: '42',
          nickname: '网易云测试用户',
        ).toJsonString(),
        profile: const PlatformAccountProfile(id: '42', nickname: '网易云测试用户'),
      ),
    );
    final library = NeteaseAccountLibraryController(
      platformLogin: login,
      transport: transport,
    );
    addTearDown(library.dispose);
    await library.ensureLoaded();
    await library.ensureFavoritesLoaded();
    await renderPage(
      tester,
      PixelPage(
        child: NeteaseAccountTab(library: library, session: fixture.session),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(PixelPage),
      matchesGoldenFile('goldens/netease_account_tab.png'),
    );
  });

  testWidgets('音乐首页（浅色）', (tester) async {
    final fixture = await musicHomeFixture();
    await renderPage(
      tester,
      PixelPage(
        child: MusicMineTab(
          tasks: fixture.store,
          session: fixture.session,
          library: fixture.library,
        ),
      ),
      theme: DeepseekLightTheme(),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(PixelPage),
      matchesGoldenFile('goldens/music_home_light.png'),
    );
  });

  testWidgets('音乐首页（夜间）', (tester) async {
    final fixture = await musicHomeFixture();
    await renderPage(
      tester,
      PixelPage(
        child: MusicMineTab(
          tasks: fixture.store,
          session: fixture.session,
          library: fixture.library,
        ),
      ),
      theme: DeepseekDarkTheme(),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(PixelPage),
      matchesGoldenFile('goldens/music_home_dark.png'),
    );
  });

  testWidgets('统一音乐页顶部 tab 切到我的', (tester) async {
    final fixture = await musicHomeFixture();
    final mode = MusicPlayerModeController(
      store: MemoryMusicPlayerModeStore(),
      initial: MusicPlayerMode.classic,
    );
    addTearDown(mode.dispose);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tokens = defaultTheme.tokens;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              useMaterial3: true,
              fontFamily: tokens.type.family,
              scaffoldBackgroundColor: tokens.colors.page,
              splashFactory: NoSplash.splashFactory,
            ),
            home: AppShell(
              initialIndex: 2,
              files: FakeIosFiles(),
              videoLibrary: const _GoldenVideoLibrary(),
              videoProgressStore: MemoryVideoProgressStore(),
              musicSession: fixture.session,
              musicLibrary: fixture.library,
              mediaTasks: fixture.store,
              musicPlayerMode: mode,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('music-top-tab-3')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AppShell),
      matchesGoldenFile('goldens/music_tab_mine.png'),
    );
  });

  testWidgets('本地音乐', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
      allItems: [
        LocalMusicItem(
          id: '1',
          uri: 'content://media/external/audio/media/1',
          title: '晴天',
          artist: '周杰伦',
          duration: const Duration(minutes: 4, seconds: 29),
          modifiedAt: DateTime(2026, 12, 19, 10),
          folder: 'Music/周杰伦',
          filePath: '/storage/emulated/0/Music/周杰伦/晴天.mp3',
        ),
        LocalMusicItem(
          id: '2',
          uri: 'content://media/external/audio/media/2',
          title: '夜曲',
          artist: '周杰伦',
          duration: const Duration(minutes: 3, seconds: 46),
          modifiedAt: DateTime(2026, 12, 18, 10),
          folder: 'Music/周杰伦',
          filePath: '/storage/emulated/0/Music/周杰伦/夜曲.mp3',
        ),
        LocalMusicItem(
          id: '3',
          uri: 'content://media/external/audio/media/3',
          title: '稻香',
          duration: const Duration(minutes: 3, seconds: 43),
          modifiedAt: DateTime(2026, 12, 17, 10),
          folder: 'Download',
          filePath: '/storage/emulated/0/Download/稻香.mp3',
        ),
      ],
    );
    final controller = MusicLibraryController(
      library: library,
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(controller.dispose);
    await renderPage(
      tester,
      LocalMusicPage(controller: controller, session: session),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(LocalMusicPage),
      matchesGoldenFile('goldens/local_music.png'),
    );
  });

  testWidgets('本地音乐（字母索引）', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
      allItems: [
        for (var i = 0; i < 26; i += 1)
          LocalMusicItem(
            id: 'l$i',
            uri: 'content://media/external/audio/media/l$i',
            title: '${String.fromCharCode(65 + i)} 示例曲目',
            artist: '歌手$i',
            duration: const Duration(minutes: 3),
            modifiedAt: DateTime(2026, 12, 19 - (i % 18)),
            folder: 'Music',
            filePath: '/storage/emulated/0/Music/l$i.mp3',
          ),
        LocalMusicItem(
          id: 'digit',
          uri: 'content://media/external/audio/media/digit',
          title: '2002年的第一场雪',
          artist: '刀郎',
          duration: const Duration(minutes: 4),
          modifiedAt: DateTime(2026, 12, 17),
          folder: 'Music',
          filePath: '/storage/emulated/0/Music/digit.mp3',
        ),
        LocalMusicItem(
          id: 'cn1',
          uri: 'content://media/external/audio/media/cn1',
          title: '安静',
          artist: '周杰伦',
          duration: const Duration(minutes: 5),
          modifiedAt: DateTime(2026, 12, 16),
          folder: 'Music/周杰伦',
          filePath: '/storage/emulated/0/Music/cn1.mp3',
        ),
        LocalMusicItem(
          id: 'cn2',
          uri: 'content://media/external/audio/media/cn2',
          title: '稻香',
          artist: '周杰伦',
          duration: const Duration(minutes: 3),
          modifiedAt: DateTime(2026, 12, 15),
          folder: 'Music/周杰伦',
          filePath: '/storage/emulated/0/Music/cn2.mp3',
        ),
        LocalMusicItem(
          id: 'cn3',
          uri: 'content://media/external/audio/media/cn3',
          title: '七里香',
          artist: '周杰伦',
          duration: const Duration(minutes: 4),
          modifiedAt: DateTime(2026, 12, 14),
          folder: 'Music/周杰伦',
          filePath: '/storage/emulated/0/Music/cn3.mp3',
        ),
        LocalMusicItem(
          id: 'cn4',
          uri: 'content://media/external/audio/media/cn4',
          title: '夜曲',
          artist: '周杰伦',
          duration: const Duration(minutes: 4),
          modifiedAt: DateTime(2026, 12, 13),
          folder: 'Music/周杰伦',
          filePath: '/storage/emulated/0/Music/cn4.mp3',
        ),
      ],
    );
    final controller = MusicLibraryController(
      library: library,
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(controller.dispose);
    await renderPage(
      tester,
      LocalMusicPage(controller: controller, session: session),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(LocalMusicPage),
      matchesGoldenFile('goldens/local_music_indexed.png'),
    );
  });

  testWidgets('本地音乐（艺术家 / 专辑视图）', (tester) async {
    final engine = FakeMusicPlaybackEngine();
    final session = MusicPlaybackSession(
      engine: engine,
      progressStore: MemoryMusicProgressStore(),
      sessionStore: MemoryMusicSessionStore(),
      recentStore: MemoryMusicRecentStore(),
      audioFocus: const NoopAudioFocusService(),
    );
    addTearDown(session.dispose);
    final artists = [
      'A 歌手',
      'B 歌手',
      '周杰伦',
      '陈奕迅',
      'Coldplay',
      '林俊杰',
      '五月天',
      '薛之谦',
      '李荣浩',
      '邓紫棋',
    ];
    final albums = [
      '叶惠美',
      '十一月的萧邦',
      'U87',
      '认了吧',
      'Parachutes',
      '第二天堂',
      '自传',
      '绅士',
      '模特',
      '新的心跳',
    ];
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
      allItems: [
        for (var i = 0; i < 10; i += 1)
          for (var j = 0; j < 2; j += 1)
            LocalMusicItem(
              id: 'g$i$j',
              uri: 'content://media/external/audio/media/g$i$j',
              title: '${artists[i]} 的曲目$j',
              artist: artists[i],
              album: albums[i],
              duration: const Duration(minutes: 3),
              folder: 'Music',
              filePath: '/storage/emulated/0/Music/g$i$j.mp3',
            ),
      ],
    );
    final controller = MusicLibraryController(
      library: library,
      store: MemoryMusicLibraryStore(),
    );
    addTearDown(controller.dispose);
    await renderPage(
      tester,
      LocalMusicPage(controller: controller, session: session),
    );
    await tester.tap(find.byKey(const ValueKey('local-music-view-artists')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(LocalMusicPage),
      matchesGoldenFile('goldens/local_music_artists.png'),
    );

    await tester.tap(find.byKey(const ValueKey('local-music-view-albums')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(LocalMusicPage),
      matchesGoldenFile('goldens/local_music_albums.png'),
    );
  });

  Future<VideoFeedSession> videoGoldenSession(
    _GoldenPlaybackEngine engine, {
    List<String> titles = const ['空间系异能从F级开始', '海边旅行'],
    bool autoPlay = true,
  }) async {
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    final series = [
      for (var index = 0; index < titles.length; index += 1)
        VideoSeries(
          id: 'local:file:/tmp/golden_$index.mp4',
          title: titles[index],
          sourceLabel: '本地视频',
          folder: 'Download/chengyu',
          duration: Duration(minutes: 2 + index),
          width: 1080,
          height: 1920,
          episodes: [
            VideoEpisodeInfo(
              index: 0,
              title: titles[index],
              location: DownloadLocation.file('/tmp/golden_$index.mp4'),
              duration: Duration(minutes: 2 + index),
            ),
          ],
        ),
    ];
    final session = VideoFeedSession(
      engine: engine,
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
          }) async {
            final item = series.firstWhere((entry) => entry.id == id);
            return VideoFeedPlayback(location: item.episodes.first.location);
          },
    );
    addTearDown(session.dispose);
    addTearDown(prefs.dispose);
    addTearDown(collection.dispose);
    await session.playQueue(series, autoPlay: autoPlay);
    return session;
  }

  testWidgets('视频首页', (tester) async {
    final tasks = MediaTaskStore(
      runner: _NoopRunner(),
      history: _NullMediaHistory(),
    );
    addTearDown(tasks.dispose);
    final session = await videoGoldenSession(
      _GoldenPlaybackEngine(),
      autoPlay: false,
    );
    await renderPage(
      tester,
      Scaffold(
        body: VideoHomePage(
          session: session,
          prefs: VideoPrefsController(sink: MemoryVideoPrefsSink()),
          collection: session.collection,
          catalog: VideoCatalog(
            library: const _GoldenVideoLibrary(),
            tasks: tasks,
          ),
          library: const _GoldenVideoLibrary(),
          tasks: tasks,
          playback: _GoldenPlaybackEngine(),
          progressStore: MemoryVideoProgressStore(),
          onOpenFeed: () {},
          onBack: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(VideoHomePage),
      matchesGoldenFile('goldens/video_home.png'),
    );
  });

  testWidgets('视频竖向推荐流', (tester) async {
    final session = await videoGoldenSession(
      _GoldenPlaybackEngine(aspect: 9 / 16),
    );
    await renderPage(
      tester,
      Scaffold(
        backgroundColor: defaultTheme.tokens.player.background,
        body: VideoFeedPlayer(
          session: session,
          prefs: session.prefs,
          embedded: false,
          onHome: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(VideoFeedPlayer),
      matchesGoldenFile('goldens/video_feed.png'),
    );
  });

  testWidgets('视频竖向推荐流（底部栏与圆角画面）', (tester) async {
    final session = await videoGoldenSession(
      _GoldenPlaybackEngine(aspect: 9 / 16),
    );
    final t = defaultTheme.tokens;
    await renderPage(
      tester,
      Scaffold(
        backgroundColor: t.player.background,
        body: Stack(
          children: [
            Positioned.fill(
              child: VideoFeedPlayer(
                session: session,
                prefs: session.prefs,
                embedded: true,
                bottomInset: t.metrics.tabBarHeight,
                onHome: () {},
                onOpenSeries: () {},
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: PixelTabBar(
                items: const [
                  PixelTabItem(label: '首页'),
                  PixelTabItem(label: '视频'),
                  PixelTabItem(label: '音乐'),
                  PixelTabItem(label: '工具'),
                  PixelTabItem(label: '设置'),
                ],
                index: 1,
                onChanged: (_) {},
                overlay: true,
                overlaySelectedColor: t.player.foreground,
                overlayUnselectedColor: t.player.tabMuted,
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/video_feed_tab_bar.png'),
    );
  });

  testWidgets('视频竖向推荐流（横屏片全屏按钮）', (tester) async {
    final session = await videoGoldenSession(
      _GoldenPlaybackEngine(aspect: 16 / 9),
    );
    await renderPage(
      tester,
      Scaffold(
        backgroundColor: defaultTheme.tokens.player.background,
        body: VideoFeedPlayer(
          session: session,
          prefs: session.prefs,
          embedded: false,
          onHome: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(VideoFeedPlayer),
      matchesGoldenFile('goldens/video_feed_fullscreen_pill.png'),
    );
  });

  Future<VideoFeedSession> videoSeriesGoldenSession(
    _GoldenPlaybackEngine engine, {
    bool autoPlay = true,
  }) async {
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    final collection = VideoCollectionStore(sink: MemoryVideoCollectionSink());
    final series = VideoSeries(
      id: 'local:series:golden',
      title: '空间系异能从F级开始',
      sourceLabel: '本地视频',
      folder: 'Download/chengyu',
      duration: const Duration(minutes: 2),
      width: 1920,
      height: 1080,
      episodes: [
        for (var index = 0; index < 3; index += 1)
          VideoEpisodeInfo(
            index: index,
            title: '第 ${index + 1} 集',
            location: DownloadLocation.file('/tmp/golden_ep_$index.mp4'),
            duration: const Duration(minutes: 2),
          ),
      ],
    );
    final session = VideoFeedSession(
      engine: engine,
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
          }) async {
            final index = episode.clamp(0, series.episodes.length - 1);
            return VideoFeedPlayback(location: series.episodes[index].location);
          },
    );
    addTearDown(session.dispose);
    addTearDown(prefs.dispose);
    addTearDown(collection.dispose);
    await session.playQueue([series], autoPlay: autoPlay);
    return session;
  }

  testWidgets('视频更多面板', (tester) async {
    final session = await videoGoldenSession(
      _GoldenPlaybackEngine(aspect: 9 / 16),
    );
    await renderPage(
      tester,
      Scaffold(
        backgroundColor: defaultTheme.tokens.player.background,
        body: VideoFeedPlayer(
          session: session,
          prefs: session.prefs,
          embedded: false,
          onHome: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/video_more_panel.png'),
    );
  });

  testWidgets('视频更多面板（工具页签）', (tester) async {
    final session = await videoGoldenSession(
      _GoldenPlaybackEngine(aspect: 9 / 16),
    );
    await renderPage(
      tester,
      Scaffold(
        backgroundColor: defaultTheme.tokens.player.background,
        body: VideoFeedPlayer(
          session: session,
          prefs: session.prefs,
          embedded: false,
          onHome: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('工具'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/video_more_tools_tab.png'),
    );
  });

  testWidgets('视频更多面板（倍速气泡）', (tester) async {
    final session = await videoGoldenSession(
      _GoldenPlaybackEngine(aspect: 9 / 16),
    );
    await renderPage(
      tester,
      Scaffold(
        backgroundColor: defaultTheme.tokens.player.background,
        body: VideoFeedPlayer(
          session: session,
          prefs: session.prefs,
          embedded: false,
          onHome: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-feed-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-more-speed')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/video_more_popover.png'),
    );
  });

  testWidgets('整剧更多面板（清晰度与清屏三档）', (tester) async {
    final session = await videoSeriesGoldenSession(
      _GoldenPlaybackEngine(aspect: 9 / 16),
      autoPlay: false,
    );
    await renderPage(
      tester,
      PixelMediaStage(
        child: VideoSeriesPlayer(
          session: session,
          prefs: session.prefs,
          system: const _GoldenPlayerSystem(),
          share: _GoldenShare(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-series-more')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/video_series_more_panel.png'),
    );
  });

  testWidgets('视频字幕浮层（大字号底块）', (tester) async {
    final session = await videoGoldenSession(
      _GoldenPlaybackEngine(
        aspect: 9 / 16,
        subtitleCues: const ['第一行字幕测试', '第二行字幕测试'],
      ),
    );
    session.prefs.setSubtitleSize(VideoSubtitleSize.large);
    session.prefs.setSubtitleStyle(VideoSubtitleStyle.box);
    await renderPage(
      tester,
      Scaffold(
        backgroundColor: defaultTheme.tokens.player.background,
        body: VideoFeedPlayer(
          session: session,
          prefs: session.prefs,
          embedded: false,
          onHome: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/video_subtitles.png'),
    );
  });

  testWidgets('整剧更多面板（画面滤镜详情）', (tester) async {
    final session = await videoSeriesGoldenSession(
      _GoldenPlaybackEngine(
        aspect: 9 / 16,
        supportsTracks: true,
        supportsEqualizer: true,
      ),
      autoPlay: false,
    );
    await renderPage(
      tester,
      PixelMediaStage(
        child: VideoSeriesPlayer(
          session: session,
          prefs: session.prefs,
          system: const _GoldenPlayerSystem(),
          share: _GoldenShare(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-series-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('画面'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-more-filter')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/video_filter_panel.png'),
    );
  });

  testWidgets('整剧完整级', (tester) async {
    final session = await videoSeriesGoldenSession(
      _GoldenPlaybackEngine(aspect: 9 / 16),
      autoPlay: false,
    );
    await renderPage(
      tester,
      PixelMediaStage(
        child: VideoSeriesPlayer(
          session: session,
          prefs: session.prefs,
          system: const _GoldenPlayerSystem(),
          share: _GoldenShare(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(VideoSeriesPlayer),
      matchesGoldenFile('goldens/video_series_full.png'),
    );
  });

  testWidgets('整剧精简级', (tester) async {
    final session = await videoSeriesGoldenSession(
      _GoldenPlaybackEngine(aspect: 9 / 16),
      autoPlay: false,
    );
    await renderPage(
      tester,
      PixelMediaStage(
        child: VideoSeriesPlayer(
          session: session,
          prefs: session.prefs,
          system: const _GoldenPlayerSystem(),
          share: _GoldenShare(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();
    await expectLater(
      find.byType(VideoSeriesPlayer),
      matchesGoldenFile('goldens/video_series_lean.png'),
    );
  });

  testWidgets('整剧全清', (tester) async {
    final session = await videoSeriesGoldenSession(
      _GoldenPlaybackEngine(aspect: 9 / 16),
      autoPlay: false,
    );
    await renderPage(
      tester,
      PixelMediaStage(
        child: VideoSeriesPlayer(
          session: session,
          prefs: session.prefs,
          system: const _GoldenPlayerSystem(),
          share: _GoldenShare(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();
    await expectLater(
      find.byType(VideoSeriesPlayer),
      matchesGoldenFile('goldens/video_series_clean.png'),
    );
  });

  testWidgets('整剧全屏控件', (tester) async {
    final session = await videoSeriesGoldenSession(
      _GoldenPlaybackEngine(aspect: 9 / 16),
      autoPlay: false,
    );
    await renderPage(
      tester,
      PixelMediaStage(
        child: VideoSeriesPlayer(
          session: session,
          prefs: session.prefs,
          system: const _GoldenPlayerSystem(),
          share: _GoldenShare(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('video-series-clear')));
    await tester.pump();
    await tester.tapAt(const Offset(100, 300));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    await expectLater(
      find.byType(VideoSeriesPlayer),
      matchesGoldenFile('goldens/video_series_clean_controls.png'),
    );
  });

  testWidgets('整剧横屏全屏', (tester) async {
    final session = await videoSeriesGoldenSession(
      _GoldenPlaybackEngine(),
      autoPlay: false,
    );
    await renderPage(
      tester,
      PixelMediaStage(
        child: VideoSeriesPlayer(
          session: session,
          prefs: session.prefs,
          system: const _GoldenPlayerSystem(),
          share: _GoldenShare(),
        ),
      ),
      size: const Size(844, 390),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('video-series-fullscreen')));
    await tester.pump();
    await expectLater(
      find.byType(VideoSeriesPlayer),
      matchesGoldenFile('goldens/video_series_landscape.png'),
    );
  });

  testWidgets('整剧长按进度条预览', (tester) async {
    final frame = File('test/fixtures/video_frame.jpg').readAsBytesSync();
    final session = await videoSeriesGoldenSession(
      _GoldenPlaybackEngine(aspect: 9 / 16, frameBytes: frame),
      autoPlay: false,
    );
    await renderPage(
      tester,
      PixelMediaStage(
        child: VideoSeriesPlayer(
          session: session,
          prefs: session.prefs,
          system: const _GoldenPlayerSystem(),
          share: _GoldenShare(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final bar = tester.getRect(
      find.descendant(
        of: find.byKey(const ValueKey('video-series-seek')),
        matching: find.byKey(const ValueKey('video-seek-track')),
      ),
    );
    final gesture = await tester.startGesture(
      Offset(bar.left + bar.width * 0.5, bar.center.dy),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 300));
    await gesture.moveTo(Offset(bar.left + bar.width * 0.75, bar.center.dy));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    await _expectVideoScrubGolden(
      find.byType(VideoSeriesPlayer),
      'goldens/video_series_scrub.png',
    );
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('视频收藏列表', (tester) async {
    final collection = VideoCollectionStore(
      sink: MemoryVideoCollectionSink(
        VideoCollection(
          favorites: [
            VideoCollectionEntry(
              id: 'local:file:/tmp/golden_0.mp4',
              title: '空间系异能从F级开始',
              sourceLabel: '本地视频',
              location: DownloadLocation.file('/tmp/golden_0.mp4'),
              folder: 'Download/chengyu',
              duration: const Duration(minutes: 3, seconds: 20),
              width: 1080,
              height: 1920,
              updatedAt: DateTime(2026, 12, 20, 10),
            ),
          ],
        ),
      ),
    );
    addTearDown(collection.dispose);
    await collection.load();
    await renderPage(
      tester,
      VideoCollectionPage(
        kind: VideoCollectionKind.favorites,
        collection: collection,
        library: const _GoldenVideoLibrary(),
        playback: _GoldenPlaybackEngine(),
        progressStore: MemoryVideoProgressStore(),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(VideoCollectionPage),
      matchesGoldenFile('goldens/video_collection.png'),
    );
  });

  testWidgets('本地视频库', (tester) async {
    await renderPage(
      tester,
      Scaffold(
        body: LocalVideoLibraryPage(
          library: const _GoldenVideoLibrary(),
          playback: _GoldenPlaybackEngine(),
          playerSystem: const _GoldenPlayerSystem(),
          progressStore: MemoryVideoProgressStore(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(LocalVideoLibraryPage),
      matchesGoldenFile('goldens/video_library.png'),
    );
  });

  testWidgets('自定义动画页', (tester) async {
    final store = MotionPresetStore(files: _GoldenFiles());
    await store.init();
    await store.createCopy(
      name: 'Claude 经典',
      themeMotion: defaultTheme.tokens.motion,
    );
    await store.createCopy(
      name: '迷雾蓝',
      themeMotion: defaultTheme.tokens.motion,
    );
    await store.select('custom-1');
    await renderPage(tester, MotionPresetPage(store: store));
    await expectLater(
      find.byType(MotionPresetPage),
      matchesGoldenFile('goldens/custom_motion.png'),
    );
    store.dispose();
  });

  testWidgets('位置与控件页', (tester) async {
    final motion = defaultTheme.tokens.motion;
    const custom = MotionProgram(
      id: 'custom-clip-1',
      name: '三重按压',
      durationMs: 220,
      curveKey: 'easeOutCubic',
      layers: [
        MotionLayer(effect: MotionEffectKind.press),
        MotionLayer(effect: MotionEffectKind.squish),
      ],
    );
    final profile = snapshotMotionProfile(motion)
        .withProgram(custom)
        .withBinding(
          const MotionBinding(
            trigger: MotionTriggerKind.routeEnter,
            scope: MotionTargetScope(
              MotionScopeLevel.anchor,
              MotionAnchorIds.homeCard,
            ),
            programId: 'builtin.card.open.slide',
          ),
        )
        .withBinding(
          const MotionBinding(
            trigger: MotionTriggerKind.surfaceOpen,
            scope: MotionTargetScope(
              MotionScopeLevel.anchor,
              MotionAnchorIds.drawer,
            ),
            match: {'surface': 'drawer'},
            programId: 'builtin.drawer.open.stagger',
          ),
        )
        .withBinding(
          const MotionBinding(
            trigger: MotionTriggerKind.press,
            scope: MotionTargetScope(
              MotionScopeLevel.anchor,
              MotionAnchorIds.parseSubmit,
            ),
            programId: 'custom-clip-1',
          ),
        );
    await renderPage(
      tester,
      MotionTargetsPage(initialProfile: profile, editable: true),
    );
    await expectLater(
      find.byType(MotionTargetsPage),
      matchesGoldenFile('goldens/motion_clips.png'),
    );
  });

  testWidgets('位置与控件页（推荐源点击）', (tester) async {
    final motion = defaultTheme.tokens.motion;
    final profile = snapshotMotionProfile(motion).withBinding(
      const MotionBinding(
        trigger: MotionTriggerKind.tap,
        scope: MotionTargetScope(
          MotionScopeLevel.anchor,
          MotionAnchorIds.recommendSource,
        ),
        programId: 'builtin.tap.snow.pop',
      ),
    );
    await renderPage(
      tester,
      MotionTargetsPage(initialProfile: profile, editable: true),
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('motion-target-row-recommendSourceTap')),
      220,
      scrollable: find.byType(Scrollable).last,
      maxScrolls: 80,
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('motion-target-row-recommendSourceTap')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('飘雪回弹'), findsWidgets);
    await expectLater(
      find.byType(MotionTargetsPage),
      matchesGoldenFile('goldens/motion_clips_tap.png'),
    );
  });

  testWidgets('动画编辑器页', (tester) async {
    await renderPage(
      tester,
      const MotionProgramEditorPage(
        initial: MotionProgram(
          id: 'custom-clip-1',
          name: '卡片打开示例',
          durationMs: 240,
          curveKey: 'easeOutBack',
          tier: MotionTier.strong,
          strength: 1.25,
          layers: [
            MotionLayer(effect: MotionEffectKind.scaleFade),
            MotionLayer(effect: MotionEffectKind.slideFade),
          ],
        ),
        title: '编辑动画',
        trigger: MotionTriggerKind.routeEnter,
        allowedEffects: [
          MotionEffectKind.fade,
          MotionEffectKind.slideFade,
          MotionEffectKind.scaleFade,
          MotionEffectKind.sizeFade,
          MotionEffectKind.dissolve,
        ],
      ),
    );
    await expectLater(
      find.byType(MotionProgramEditorPage),
      matchesGoldenFile('goldens/motion_clip_editor.png'),
    );
  });

  testWidgets('解析历史页', (tester) async {
    final store = ParseHistoryStore(_NullParseHistory());
    store.entries.addAll([
      ParseHistoryEntry(
        input: 'https://www.bilibili.com/video/BV1test',
        title: '示例作品',
        platform: 'bilibili',
        kind: 'video',
        at: DateTime(2026, 12, 12, 8, 30),
      ),
      ParseHistoryEntry(
        input: 'https://v.douyin.com/abcdef/',
        title: '另一条作品',
        platform: 'douyin',
        kind: 'images',
        at: DateTime(2026, 12, 11, 21, 5),
      ),
    ]);
    await renderPage(tester, ParseHistoryPage(store: store));
    await expectLater(
      find.byType(ParseHistoryPage),
      matchesGoldenFile('goldens/parse_history.png'),
    );
  });
  testWidgets('播放器设置页', (tester) async {
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    addTearDown(prefs.dispose);
    await renderPage(
      tester,
      VideoSettingsPage(
        prefs: prefs,
        files: FakeSubtitleFiles(),
        vault: _GoldenVault(),
      ),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/video_settings.png'),
    );
  });

  testWidgets('播放器 HUD 编排面板', (tester) async {
    final prefs = VideoPrefsController(sink: MemoryVideoPrefsSink());
    addTearDown(prefs.dispose);
    await renderPage(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: PixelButton(
              key: const ValueKey('open-hud-editor'),
              label: '打开 HUD 编排',
              onTap: () => showVideoHudEditor(context, prefs),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('open-hud-editor')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/video_hud_editor.png'),
    );
  });
}

const _clipPlan = MediaPlan(
  platform: 'bilibili',
  kind: MediaPlanKind.video,
  title: '示例视频作品',
  format: 'progressive',
  requiresMerge: false,
  authRequired: false,
  notices: [],
  cover: 'https://i0.hdslb.com/cover.jpg',
  durationMs: 137000,
  author: '示例作者',
  assets: [
    MediaAsset(
      index: 0,
      role: MediaAssetRole.video,
      label: '1080p',
      fileName: '示例视频作品_1080p.mp4',
      url: 'https://cdn.example.com/video1080.mp4',
      size: 18 * 1024 * 1024,
      width: 1080,
      height: 1920,
      codec: 'avc',
      bitrate: 2300000,
    ),
    MediaAsset(
      index: 1,
      role: MediaAssetRole.video,
      label: '720p',
      fileName: '示例视频作品_720p.mp4',
      url: 'https://cdn.example.com/video720.mp4',
      size: 9 * 1024 * 1024,
      width: 720,
      height: 1280,
      codec: 'avc',
      bitrate: 1200000,
    ),
    MediaAsset(
      index: 2,
      role: MediaAssetRole.video,
      label: '480p',
      fileName: '示例视频作品_480p.mp4',
      url: 'https://cdn.example.com/video480.mp4',
      size: 4 * 1024 * 1024,
      width: 480,
      height: 854,
      codec: 'avc',
      bitrate: 600000,
    ),
    MediaAsset(
      index: 3,
      role: MediaAssetRole.audio,
      label: '音频（AAC）',
      fileName: '示例视频作品_音频.m4a',
      url: 'https://cdn.example.com/audio192.m4a',
      size: 2 * 1024 * 1024,
      codec: 'aac',
      bitrate: 192000,
    ),
    MediaAsset(
      index: 4,
      role: MediaAssetRole.audio,
      label: '音频（AAC）',
      fileName: '示例视频作品_音频_64k.m4a',
      url: 'https://cdn.example.com/audio64.m4a',
      size: 700 * 1024,
      codec: 'aac',
      bitrate: 64000,
    ),
  ],
);

const _samplePlan = MediaPlan(
  platform: 'bilibili',
  kind: MediaPlanKind.video,
  title: '示例作品',
  format: 'progressive',
  requiresMerge: false,
  authRequired: false,
  notices: [],
  assets: [
    MediaAsset(
      index: 0,
      role: MediaAssetRole.video,
      label: '720p',
      fileName: '示例作品.mp4',
      url: 'https://cdn.example.com/video.mp4',
    ),
  ],
);

const _mixedPlan = MediaPlan(
  platform: 'douyin',
  kind: MediaPlanKind.live,
  title: '示例实况作品',
  format: 'live',
  requiresMerge: false,
  authRequired: false,
  notices: ['实况动图按平台提供的片段下载。'],
  cover: 'https://p3.douyinpic.com/cover.jpg',
  durationMs: 8300,
  author: '示例作者',
  assets: [
    MediaAsset(
      index: 0,
      role: MediaAssetRole.video,
      label: '实况动图 1',
      fileName: '示例实况作品_1.mp4',
      url: 'https://cdn.example.com/motion.mp4',
      size: 4 * 1024 * 1024,
    ),
    MediaAsset(
      index: 1,
      role: MediaAssetRole.audio,
      label: '音频（AAC_抽轨）',
      fileName: '示例实况作品_音频.m4a',
      extractFromIndex: 0,
      size: 1200 * 1024,
    ),
    MediaAsset(
      index: 2,
      role: MediaAssetRole.image,
      label: '1696×2560',
      fileName: '示例实况作品_1.jpg',
      url: 'https://p3.douyinpic.com/cover.jpg',
      size: 600 * 1024,
      width: 1696,
      height: 2560,
    ),
    MediaAsset(
      index: 3,
      role: MediaAssetRole.image,
      label: '1080×1440',
      fileName: '示例实况作品_2.jpg',
      url: 'https://p3.douyinpic.com/2.jpg',
      size: 320 * 1024,
      width: 1080,
      height: 1440,
    ),
    MediaAsset(
      index: 4,
      role: MediaAssetRole.image,
      label: '1080×1440',
      fileName: '示例实况作品_3.jpg',
      url: 'https://p3.douyinpic.com/3.jpg',
      size: 280 * 1024,
      width: 1080,
      height: 1440,
    ),
  ],
);

const _imagesPlan = MediaPlan(
  platform: 'douyin',
  kind: MediaPlanKind.images,
  title: '示例图文作品',
  format: 'image',
  requiresMerge: false,
  authRequired: false,
  notices: [],
  cover: 'https://p3.douyinpic.com/cover.jpg',
  author: '示例作者',
  assets: [
    MediaAsset(
      index: 0,
      role: MediaAssetRole.image,
      label: '1696×2560',
      fileName: '示例图文作品_1.jpg',
      url: 'https://p3.douyinpic.com/cover.jpg',
      size: 600 * 1024,
      width: 1696,
      height: 2560,
    ),
    MediaAsset(
      index: 1,
      role: MediaAssetRole.image,
      label: '1080×1440',
      fileName: '示例图文作品_2.jpg',
      url: 'https://p3.douyinpic.com/2.jpg',
      size: 320 * 1024,
      width: 1080,
      height: 1440,
    ),
    MediaAsset(
      index: 2,
      role: MediaAssetRole.image,
      label: '1080×1440',
      fileName: '示例图文作品_3.jpg',
      url: 'https://p3.douyinpic.com/3.jpg',
      size: 280 * 1024,
      width: 1080,
      height: 1440,
    ),
    MediaAsset(
      index: 3,
      role: MediaAssetRole.image,
      label: '1080×1440',
      fileName: '示例图文作品_4.jpg',
      url: 'https://p3.douyinpic.com/4.jpg',
      size: 260 * 1024,
      width: 1080,
      height: 1440,
    ),
    MediaAsset(
      index: 4,
      role: MediaAssetRole.audio,
      label: '音频（AAC）',
      fileName: '示例图文作品_音频.m4a',
      url: 'https://cdn.example.com/audio.m4a',
      size: 900 * 1024,
    ),
  ],
);

class _GoldenVault implements CredentialVault {
  @override
  bool get supported => true;

  @override
  Future<Map<String, String>> loadAll() async => const <String, String>{};

  @override
  Future<void> remove(String platform) async {}

  @override
  Future<void> save(String platform, String value) async {}
}

class _GoldenVideoLibrary implements VideoLibrary {
  const _GoldenVideoLibrary();

  @override
  bool get supported => true;

  @override
  Future<VideoLibraryPermission> permissionStatus() async =>
      VideoLibraryPermission.granted;

  @override
  Future<VideoLibraryPermission> requestPermission() async =>
      VideoLibraryPermission.granted;

  @override
  Future<void> openSettings() async {}

  @override
  Future<List<LocalVideoItem>> listVideos() async => [
    LocalVideoItem(
      id: '1',
      uri: 'content://media/external/video/media/1',
      name: '海边旅行.mp4',
      duration: const Duration(minutes: 2, seconds: 5),
      sizeBytes: 12 * 1024 * 1024,
      width: 1920,
      height: 1080,
      modifiedAt: DateTime(2026, 12, 18, 10),
      folder: 'Download/chengyu/',
    ),
    LocalVideoItem(
      id: '2',
      uri: 'content://media/external/video/media/2',
      name: '周末记录.mp4',
      duration: const Duration(seconds: 48),
      sizeBytes: 3 * 1024 * 1024,
      width: 1080,
      height: 1920,
      modifiedAt: DateTime(2026, 12, 17, 20),
      folder: 'Download/chengyu/',
    ),
    LocalVideoItem(
      id: '3',
      uri: 'content://media/external/video/media/3',
      name: '演示片段.mp4',
      duration: const Duration(seconds: 15),
      sizeBytes: 900 * 1024,
      width: 1280,
      height: 720,
      modifiedAt: DateTime(2026, 12, 16, 9),
      folder: 'Movies/',
    ),
  ];

  @override
  Future<Uint8List?> loadThumbnail(
    String uri, {
    int width = 320,
    int height = 320,
  }) async => null;
}

class _GoldenShare implements MediaShare {
  const _GoldenShare();

  @override
  bool get supported => true;

  @override
  Future<void> shareFile(DownloadLocation location, {String? title}) async {}
}

class _GoldenPlayerSystem implements PlayerSystem {
  const _GoldenPlayerSystem();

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
  Future<bool> supportsPictureInPicture() async => true;

  @override
  Future<bool> enterPictureInPicture({required double aspectRatio}) async =>
      true;

  @override
  Stream<bool> get pictureInPictureChanges => const Stream<bool>.empty();
}

class _GoldenPlaybackEngine implements PlaybackEngine {
  _GoldenPlaybackEngine({
    this.images = const {},
    this.aspect = 16 / 9,
    this.frameBytes,
    this.supportsTracks = false,
    this.supportsEqualizer = false,
    this.subtitleCues = const [],
  });

  final Map<String, Uint8List> images;
  final double aspect;
  final Uint8List? frameBytes;
  final bool supportsTracks;
  final bool supportsEqualizer;
  final List<String> subtitleCues;

  @override
  bool get supported => true;

  @override
  bool get supportsVideoTracks => supportsTracks;

  @override
  bool get supportsVideoEqualizer => supportsEqualizer;

  @override
  Future<MediaPlaybackController> openVideo(DownloadLocation location) async =>
      _GoldenPlaybackController(
        aspect: aspect,
        frameBytes: frameBytes,
        supportsTracks: supportsTracks,
        supportsEqualizer: supportsEqualizer,
        subtitleCues: subtitleCues,
      );

  @override
  Future<MediaPlaybackController> openAudio(DownloadLocation location) async =>
      _GoldenPlaybackController(
        aspect: aspect,
        frameBytes: frameBytes,
        supportsTracks: supportsTracks,
        supportsEqualizer: supportsEqualizer,
        subtitleCues: subtitleCues,
      );

  @override
  Future<Uint8List?> loadImage(DownloadLocation location) async =>
      images[location.value];
}

class _GoldenPlaybackController extends MediaPlaybackController {
  _GoldenPlaybackController({
    required this.aspect,
    this.frameBytes,
    this.supportsTracks = false,
    this.supportsEqualizer = false,
    this.subtitleCues = const [],
  });

  final double aspect;
  final Uint8List? frameBytes;

  @override
  final bool supportsTracks;

  @override
  final bool supportsEqualizer;

  @override
  final List<String> subtitleCues;

  @override
  double? get aspectRatio => aspect;

  @override
  bool get playing => false;

  @override
  Duration get position => Duration.zero;

  @override
  Duration get duration => const Duration(seconds: 60);

  @override
  Widget buildVideoView(BuildContext context) {
    final t = context.tokens;
    return ColoredBox(
      color: t.colors.sunk,
      child: Center(
        child: PixelIcon(
          t.icons.movie,
          size: t.metrics.icon,
          color: t.colors.icon,
        ),
      ),
    );
  }

  @override
  Future<Uint8List?> loadVideoFrame(
    Duration position, {
    int width = 320,
    int height = 180,
  }) async => frameBytes;

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> close() async {
    dispose();
  }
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

class _NullMediaHistory implements MediaHistorySink {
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

class _NullParseHistory implements ParseHistorySink {
  @override
  Future<List<ParseHistoryEntry>> load({
    int offset = 0,
    int limit = ParseHistoryStore.pageSize,
  }) async => const [];

  @override
  Future<void> upsert(ParseHistoryEntry entry) async {}

  @override
  Future<void> delete(String input) async {}

  @override
  Future<void> clear() async {}
}

class _GoldenFiles implements AppFiles, BinaryAppFiles {
  final Map<String, String> files = {};

  @override
  Future<String> supportDir() async => '/tmp/golden-presets';
  @override
  Future<String> downloadsDir() async => '/tmp/golden-presets/downloads';
  @override
  Future<String?> readText(String path) async => files[path];
  @override
  Future<void> writeText(String path, String content) async {
    files[path] = content;
  }

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {}
  @override
  Future<List<int>?> pickFile() async => null;
  @override
  Future<String> saveToDownloads(String sourcePath, String fileName) async =>
      sourcePath;
  @override
  Future<void> deleteFile(String path) async {
    files.remove(path);
  }

  @override
  Future<List<int>?> readBytes(String path) async => null;
  @override
  Future<List<String>> listFiles(String path) async {
    final prefix = '$path/';
    final names = <String>{};
    for (final key in files.keys) {
      if (!key.startsWith(prefix)) continue;
      final rest = key.substring(prefix.length);
      if (rest.contains('/')) continue;
      names.add(rest);
    }
    return names.toList()..sort();
  }

  @override
  Future<int?> fileSize(String path) async => null;
  @override
  Future<List<String>> listSubdirs(String path) async => const [];
  @override
  Future<void> deleteDir(String path) async {}
  @override
  Future<void> createZip(String zipPath, Map<String, String> entries) async {}
}
