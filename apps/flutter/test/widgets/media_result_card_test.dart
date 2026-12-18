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
        coverSelected: false,
        submitted: false,
        onToggle: (_, _) {},
        onCoverChanged: (_) {},
        onSelectAllImages: (_, _) {},
        onToggleAll: (_) {},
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
        coverSelected: false,
        submitted: false,
        browserDownloads: true,
        busy: true,
        onToggle: (_, _) {},
        onCoverChanged: (_) {},
        onSelectAllImages: (_, _) {},
        onToggleAll: (_) {},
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
        coverSelected: false,
        submitted: false,
        onToggle: (_, _) => toggles += 1,
        onCoverChanged: (_) {},
        onSelectAllImages: (_, _) {},
        onToggleAll: (_) {},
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

  testWidgets('下载按钮改名，剪刀按钮位于全选与下载之间并触发回调', (tester) async {
    var clipped = 0;
    await pumpCard(
      tester,
      MediaResultCard(
        plan: _videoPlan,
        audioExtraction: true,
        selected: const {0},
        coverSelected: false,
        submitted: false,
        clipSupported: true,
        onClip: () => clipped += 1,
        onToggle: (_, _) {},
        onCoverChanged: (_) {},
        onSelectAllImages: (_, _) {},
        onToggleAll: (_) {},
        onDownload: () {},
        onOpenTasks: () {},
        onDownloadCover: (_) {},
      ),
    );

    expect(find.text('开始下载'), findsNothing);
    final selectAll = find.widgetWithText(PixelButton, '全选');
    final clip = find.byWidgetPredicate(
      (widget) => widget is PixelIconButton && widget.label == '只下载其中一段',
    );
    final download = find.widgetWithText(PixelButton, '下载');
    expect(selectAll, findsOneWidget);
    expect(clip, findsOneWidget);
    expect(download, findsOneWidget);
    expect(tester.getCenter(selectAll).dx, lessThan(tester.getCenter(clip).dx));
    expect(tester.getCenter(clip).dx, lessThan(tester.getCenter(download).dx));

    await tester.tap(clip);
    expect(clipped, 1);
  });

  testWidgets('未选视频或音频时剪刀按钮禁用，不支持的平台隐藏', (tester) async {
    await pumpCard(
      tester,
      MediaResultCard(
        plan: _videoPlan,
        audioExtraction: true,
        selected: const {},
        coverSelected: false,
        submitted: false,
        clipSupported: true,
        onClip: () {},
        onToggle: (_, _) {},
        onCoverChanged: (_) {},
        onSelectAllImages: (_, _) {},
        onToggleAll: (_) {},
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
        coverSelected: false,
        submitted: false,
        clipSupported: false,
        onClip: () {},
        onToggle: (_, _) {},
        onCoverChanged: (_) {},
        onSelectAllImages: (_, _) {},
        onToggleAll: (_) {},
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
