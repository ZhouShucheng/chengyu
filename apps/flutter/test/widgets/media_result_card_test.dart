import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/core/media/plan.dart';
import 'package:chengyu_app/features/media/media_result_card.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  Future<void> pumpCard(WidgetTester tester, MediaResultCard card) async {
    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: AppUiScope(
          slots: AppUiSlots.empty,
          child: MaterialApp(
            home: Scaffold(body: SingleChildScrollView(child: card)),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('点击封面缩略图打开预览弹窗并可下载封面', (tester) async {
    MediaAsset? downloaded;
    await pumpCard(
      tester,
      MediaResultCard(
        plan: _videoPlan,
        audioExtraction: true,
        selected: const {0},
        videoVariantIndex: 0,
        audioVariantIndex: 1,
        coverSelected: false,
        submitted: false,
        onToggle: (_, _) {},
        onCoverChanged: (_) {},
        onSelectAllImages: (_, _) {},
        onSelectVideo: (_) {},
        onSelectAudio: (_) {},
        onDownload: () {},
        onOpenTasks: () {},
        onDownloadCover: (asset) => downloaded = asset,
      ),
    );

    await tester.tap(find.byType(PixelThumb));
    await tester.pumpAndSettle();

    expect(find.text('封面预览'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    final dialogDownload = find.descendant(
      of: find.byType(Dialog),
      matching: find.text('下载'),
    );
    expect(dialogDownload, findsOneWidget);

    await tester.tap(dialogDownload);
    await tester.pumpAndSettle();

    expect(downloaded?.url, _videoPlan.cover);
    expect(find.text('封面预览'), findsNothing);
  });

  testWidgets('浏览器直存模式提示只能打开的资源，并在保存时禁用按钮', (tester) async {
    await pumpCard(
      tester,
      MediaResultCard(
        plan: _videoPlan,
        audioExtraction: false,
        selected: const {0},
        videoVariantIndex: 0,
        audioVariantIndex: 1,
        coverSelected: false,
        submitted: false,
        browserDownloads: true,
        busy: true,
        onToggle: (_, _) {},
        onCoverChanged: (_) {},
        onSelectAllImages: (_, _) {},
        onSelectVideo: (_) {},
        onSelectAudio: (_) {},
        onDownload: () {},
        onOpenTasks: () {},
        onDownloadCover: (_) {},
      ),
    );

    expect(find.textContaining('将打开链接'), findsNWidgets(3));
    expect(find.text('保存中…'), findsOneWidget);
  });

  testWidgets('长按图文图片打开预览弹窗且不切换勾选', (tester) async {
    var toggles = 0;
    await pumpCard(
      tester,
      MediaResultCard(
        plan: _imagesPlan,
        audioExtraction: true,
        selected: const {0},
        videoVariantIndex: null,
        audioVariantIndex: null,
        coverSelected: false,
        submitted: false,
        onToggle: (_, _) => toggles += 1,
        onCoverChanged: (_) {},
        onSelectAllImages: (_, _) {},
        onSelectVideo: (_) {},
        onSelectAudio: (_) {},
        onDownload: () {},
        onOpenTasks: () {},
        onDownloadCover: (_) {},
      ),
    );

    await tester.longPress(find.byType(PixelSelectableTile));
    await tester.pumpAndSettle();

    expect(find.text('图片预览'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(toggles, 0);

    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(find.text('图片预览'), findsNothing);
  });

  testWidgets('去掉顶部全选按钮，新增视频画质与音频格式选择器，剪刀位于下载左侧', (tester) async {
    var clipped = 0;
    await pumpCard(
      tester,
      MediaResultCard(
        plan: _videoPlan,
        audioExtraction: true,
        selected: const {0},
        videoVariantIndex: 0,
        audioVariantIndex: 1,
        coverSelected: false,
        submitted: false,
        clipSupported: true,
        onClip: () => clipped += 1,
        onToggle: (_, _) {},
        onCoverChanged: (_) {},
        onSelectAllImages: (_, _) {},
        onSelectVideo: (_) {},
        onSelectAudio: (_) {},
        onDownload: () {},
        onOpenTasks: () {},
        onDownloadCover: (_) {},
      ),
    );

    expect(find.text('开始下载'), findsNothing);
    expect(find.text('全选'), findsNothing);
    expect(find.text('全不选'), findsNothing);
    expect(find.text('视频画质'), findsOneWidget);
    expect(find.text('音频格式'), findsOneWidget);
    expect(find.byKey(const ValueKey('media-video-select')), findsOneWidget);
    expect(find.byKey(const ValueKey('media-audio-select')), findsOneWidget);
    final clip = find.byWidgetPredicate(
      (widget) => widget is PixelIconButton && widget.label == '只下载其中一段',
    );
    final download = find.widgetWithText(PixelButton, '下载');
    expect(clip, findsOneWidget);
    expect(download, findsOneWidget);
    expect(tester.getCenter(clip).dx, lessThan(tester.getCenter(download).dx));

    await tester.tap(clip);
    expect(clipped, 1);
  });

  testWidgets('视频画质与音频格式选择器列出全部选项，只改类型不改变勾选', (tester) async {
    int? pickedVideo;
    int? pickedAudio;
    var toggles = 0;
    await pumpCard(
      tester,
      MediaResultCard(
        plan: _multiVariantPlan,
        audioExtraction: true,
        selected: const {0},
        videoVariantIndex: 0,
        audioVariantIndex: 4,
        coverSelected: false,
        submitted: false,
        onToggle: (_, _) => toggles += 1,
        onCoverChanged: (_) {},
        onSelectAllImages: (_, _) {},
        onSelectVideo: (index) => pickedVideo = index,
        onSelectAudio: (index) => pickedAudio = index,
        onDownload: () {},
        onOpenTasks: () {},
        onDownloadCover: (_) {},
      ),
    );

    expect(find.text('1080p · H.265'), findsOneWidget);
    expect(find.text('AAC · 192 kbps'), findsOneWidget);
    expect(find.text('视频 · 1080p · 5 MB'), findsOneWidget);
    expect(find.text('音频（AAC） · 2.5 MB'), findsOneWidget);
    final checks = tester
        .widgetList<PixelCheckbox>(find.byType(PixelCheckbox))
        .toList();
    expect(checks, hasLength(2));
    expect(checks[0].checked, isTrue);
    expect(checks[1].checked, isFalse);

    await tester.tap(find.byKey(const ValueKey('media-video-select')));
    await tester.pumpAndSettle();
    expect(find.text('选择视频画质'), findsOneWidget);
    expect(find.text('1080p'), findsOneWidget);
    expect(find.text('720p'), findsOneWidget);
    expect(find.text('仅音频'), findsNothing);
    expect(find.textContaining('H.265 · 2.3 Mbps'), findsOneWidget);
    await tester.tap(find.text('720p'));
    await tester.pumpAndSettle();
    expect(pickedVideo, 1);
    expect(toggles, 0);

    await tester.tap(find.byKey(const ValueKey('media-audio-select')));
    await tester.pumpAndSettle();
    expect(find.text('选择音频格式'), findsOneWidget);
    expect(find.textContaining('64 kbps · M4A'), findsOneWidget);
    expect(find.textContaining('192 kbps · M4A'), findsOneWidget);
    await tester.tap(find.textContaining('192 kbps · M4A'));
    await tester.pumpAndSettle();
    expect(pickedAudio, 4);
    expect(toggles, 0);
  });

  testWidgets('视频与音频下载项各自勾选，未勾选音频时仍显示所选格式', (tester) async {
    final toggles = <(int, bool)>[];
    await pumpCard(
      tester,
      MediaResultCard(
        plan: _multiVariantPlan,
        audioExtraction: true,
        selected: const {4},
        videoVariantIndex: 0,
        audioVariantIndex: 4,
        coverSelected: false,
        submitted: false,
        onToggle: (index, value) => toggles.add((index, value)),
        onCoverChanged: (_) {},
        onSelectAllImages: (_, _) {},
        onSelectVideo: (_) {},
        onSelectAudio: (_) {},
        onDownload: () {},
        onOpenTasks: () {},
        onDownloadCover: (_) {},
      ),
    );

    expect(find.text('视频 · 1080p · 5 MB'), findsOneWidget);
    expect(find.text('音频（AAC） · 2.5 MB'), findsOneWidget);
    final checks = tester
        .widgetList<PixelCheckbox>(find.byType(PixelCheckbox))
        .toList();
    expect(checks, hasLength(2));
    expect(checks[0].checked, isFalse);
    expect(checks[1].checked, isTrue);

    await tester.tap(find.text('视频 · 1080p · 5 MB'));
    await tester.pump();
    expect(toggles.last, (0, true));

    await tester.tap(find.text('音频（AAC） · 2.5 MB'));
    await tester.pump();
    expect(toggles.last, (4, false));
  });

  testWidgets('图文保留图片整组全选复选框与单张图片勾选', (tester) async {
    final toggles = <int>[];
    var groupCalls = 0;
    await pumpCard(
      tester,
      MediaResultCard(
        plan: _multiImagePlan,
        audioExtraction: true,
        selected: const {0},
        videoVariantIndex: null,
        audioVariantIndex: null,
        coverSelected: false,
        submitted: false,
        onToggle: (index, _) => toggles.add(index),
        onCoverChanged: (_) {},
        onSelectAllImages: (images, selected) => groupCalls += 1,
        onSelectVideo: (_) {},
        onSelectAudio: (_) {},
        onDownload: () {},
        onOpenTasks: () {},
        onDownloadCover: (_) {},
      ),
    );

    expect(find.text('图片 2 张'), findsOneWidget);
    expect(find.text('全选'), findsNothing);
    expect(find.text('视频画质'), findsNothing);
    await tester.tap(find.byType(PixelCheckbox));
    expect(groupCalls, 1);
    await tester.tap(find.byType(PixelSelectableTile).first);
    expect(toggles, [0]);
  });

  testWidgets('未选视频或音频时剪刀按钮禁用，不支持的平台隐藏', (tester) async {
    await pumpCard(
      tester,
      MediaResultCard(
        plan: _videoPlan,
        audioExtraction: true,
        selected: const {},
        videoVariantIndex: 0,
        audioVariantIndex: 1,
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
    );
    final clip = find.byWidgetPredicate(
      (widget) => widget is PixelIconButton && widget.label == '只下载其中一段',
    );
    expect(clip, findsOneWidget);
    expect(tester.widget<PixelIconButton>(clip).onTap, isNull);

    await pumpCard(
      tester,
      MediaResultCard(
        plan: _videoPlan,
        audioExtraction: true,
        selected: const {0},
        videoVariantIndex: 0,
        audioVariantIndex: 1,
        coverSelected: false,
        submitted: false,
        clipSupported: false,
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
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is PixelIconButton && widget.label == '只下载其中一段',
      ),
      findsNothing,
    );
  });
}

const _videoPlan = MediaPlan(
  platform: 'bilibili',
  kind: MediaPlanKind.video,
  title: '示例视频',
  format: 'dash',
  requiresMerge: true,
  authRequired: false,
  notices: [],
  cover: 'https://i0.hdslb.com/cover.jpg',
  coverFileName: 'B站_示例视频_封面.jpg',
  assets: [
    MediaAsset(
      index: 0,
      role: MediaAssetRole.video,
      label: '1920×1080',
      fileName: '示例视频.mp4',
      url: 'https://cdn.example.com/video.m4s',
      size: 5 * 1024 * 1024,
    ),
    MediaAsset(
      index: 1,
      role: MediaAssetRole.audio,
      label: '音频（AAC）',
      fileName: '示例视频_音频.m4a',
      url: 'https://cdn.example.com/audio.m4s',
      size: 800 * 1024,
    ),
  ],
);

const _multiVariantPlan = MediaPlan(
  platform: 'kuaishou',
  kind: MediaPlanKind.video,
  title: '多档位视频',
  format: 'progressive',
  requiresMerge: false,
  authRequired: false,
  notices: [],
  assets: [
    MediaAsset(
      index: 0,
      role: MediaAssetRole.video,
      label: '1080p',
      fileName: 'v1080.mp4',
      url: 'https://cdn/v1080.mp4',
      width: 1080,
      height: 1920,
      codec: 'hevc',
      bitrate: 2300000,
      size: 5 * 1024 * 1024,
    ),
    MediaAsset(
      index: 1,
      role: MediaAssetRole.video,
      label: '720p',
      fileName: 'v720.mp4',
      url: 'https://cdn/v720.mp4',
      width: 720,
      height: 1280,
      codec: 'avc',
      bitrate: 1200000,
      size: 3 * 1024 * 1024,
    ),
    MediaAsset(
      index: 2,
      role: MediaAssetRole.video,
      label: '480p',
      fileName: 'v480.mp4',
      url: 'https://cdn/v480.mp4',
      width: 480,
      height: 854,
      codec: 'avc',
      bitrate: 700000,
      size: 2 * 1024 * 1024,
    ),
    MediaAsset(
      index: 3,
      role: MediaAssetRole.audio,
      label: '音频（AAC）',
      fileName: 'audio64.m4a',
      url: 'https://cdn/a64.m4a',
      codec: 'aac',
      bitrate: 64000,
      size: 1024 * 1024,
    ),
    MediaAsset(
      index: 4,
      role: MediaAssetRole.audio,
      label: '音频（AAC）',
      fileName: 'audio192.m4a',
      url: 'https://cdn/a192.m4a',
      codec: 'aac',
      bitrate: 192000,
      size: 2560 * 1024,
    ),
  ],
);

const _multiImagePlan = MediaPlan(
  platform: 'weibo',
  kind: MediaPlanKind.images,
  title: '两张图片',
  format: 'image',
  requiresMerge: false,
  authRequired: false,
  notices: [],
  assets: [
    MediaAsset(
      index: 0,
      role: MediaAssetRole.image,
      label: '1080×1440',
      fileName: 'a_1.jpg',
      url: 'https://cdn/a.jpg',
      width: 1080,
      height: 1440,
    ),
    MediaAsset(
      index: 1,
      role: MediaAssetRole.image,
      label: '1080×1440',
      fileName: 'a_2.jpg',
      url: 'https://cdn/b.jpg',
      width: 1080,
      height: 1440,
    ),
  ],
);

const _imagesPlan = MediaPlan(
  platform: 'douyin',
  kind: MediaPlanKind.images,
  title: '示例图文',
  format: 'image',
  requiresMerge: false,
  authRequired: false,
  notices: [],
  assets: [
    MediaAsset(
      index: 0,
      role: MediaAssetRole.image,
      label: '1080×1440',
      fileName: '示例图文_1.jpg',
      url: 'https://p3.douyinpic.com/1.jpg',
      width: 1080,
      height: 1440,
      size: 600 * 1024,
    ),
  ],
);
