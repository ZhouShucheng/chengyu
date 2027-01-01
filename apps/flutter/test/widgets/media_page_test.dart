import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/download/browser_download.dart';
import 'package:chengyu_app/capabilities/download/download_types.dart';
import 'package:chengyu_app/capabilities/parse/parse_engine.dart';
import 'package:chengyu_app/capabilities/vault/vault.dart';
import 'package:chengyu_app/core/media/failure.dart';
import 'package:chengyu_app/core/media/plan.dart';
import 'package:chengyu_app/features/media/media_page.dart';
import 'package:chengyu_app/features/media/media_result_card.dart';
import 'package:chengyu_app/features/media/media_result_skeleton.dart';
import 'package:chengyu_app/features/settings/media_settings.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_ios_files.dart';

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
      fileName: 'sample.mp4',
      url: 'https://example.com/sample.mp4',
      size: 1024,
    ),
  ],
);

const _multiPlan = MediaPlan(
  platform: 'kuaishou',
  kind: MediaPlanKind.video,
  title: '多档位示例',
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
      url: 'https://example.com/v1080.mp4',
      width: 1080,
      height: 1920,
      codec: 'avc',
      bitrate: 2300000,
      size: 5 * 1024 * 1024,
    ),
    MediaAsset(
      index: 1,
      role: MediaAssetRole.video,
      label: '720p',
      fileName: 'v720.mp4',
      url: 'https://example.com/v720.mp4',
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
      url: 'https://example.com/v480.mp4',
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
      url: 'https://example.com/a64.m4a',
      codec: 'aac',
      bitrate: 64000,
      size: 1024 * 1024,
    ),
    MediaAsset(
      index: 4,
      role: MediaAssetRole.audio,
      label: '音频（AAC）',
      fileName: 'audio192.m4a',
      url: 'https://example.com/a192.m4a',
      codec: 'aac',
      bitrate: 192000,
      size: 2560 * 1024,
    ),
  ],
);

void main() {
  Future<MediaSettingsStore> buildSettings() async {
    final store = MediaSettingsStore(
      sink: JsonMediaSettingsSink(FakeIosFiles()),
      vault: _FakeVault(),
    );
    await store.init();
    return store;
  }

  MotionPreset loadingPreset(String programId) {
    final base = defaultTheme.tokens.motion;
    final profile = snapshotMotionProfile(base).withBinding(
      MotionBinding(
        trigger: MotionTriggerKind.loadingLoop,
        scope: const MotionTargetScope(
          MotionScopeLevel.anchor,
          MotionAnchorIds.parsingCard,
        ),
        programId: programId,
      ),
    );
    return MotionPreset(
      id: 'parse-loading-$programId',
      name: '解析中卡片测试',
      colorIndex: 1,
      profile: profile,
    );
  }

  Future<void> pumpMedia(
    WidgetTester tester, {
    required MediaSettingsStore settings,
    required ParseEngine engine,
    BrowserDownloader? browserDownloader,
    MotionPreset? preset,
    bool reduceMotion = false,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: reduceMotion,
        preset: preset,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              body: MediaPage(
                settings: settings,
                engine: engine,
                browserDownloader: browserDownloader,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> startParse(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField), 'https://example.com/v');
    await tester.tap(find.widgetWithText(PixelButton, '解析'));
    await tester.pump();
  }

  testWidgets('解析前提示顶部间距收窄，解析中轮廓卡持续呼吸循环直到结果返回', (tester) async {
    final settings = await buildSettings();
    final engine = _PendingParseEngine();
    await pumpMedia(tester, settings: settings, engine: engine);

    final list = tester.widget<ListView>(find.byType(ListView).first);
    expect(
      list.padding,
      defaultTheme.tokens.metrics.pagePadding.copyWith(
        top: defaultTheme.tokens.metrics.sm,
      ),
    );
    expect(find.byType(MediaResultSkeleton), findsNothing);

    await startParse(tester);

    expect(find.byKey(const ValueKey('media-result-skeleton')), findsOneWidget);
    expect(find.byType(MediaResultSkeleton), findsOneWidget);
    expect(find.byType(MediaResultCard), findsNothing);
    final loop = find.byWidgetPredicate(
      (widget) =>
          widget is MotionLoop &&
          widget.trigger == MotionTriggerKind.loadingLoop &&
          widget.target.anchorId == MotionAnchorIds.parsingCard,
    );
    expect(loop, findsOneWidget);
    final pulse = find.descendant(of: loop, matching: find.byType(Opacity));
    expect(pulse, findsWidgets);
    final before = tester.widget<Opacity>(pulse.first).opacity;
    expect(before, closeTo(1, 0.001));
    final border = find.byKey(const ValueKey('motion-border-pulse'));
    expect(border, findsOneWidget);
    final borderPainter = tester.widget<CustomPaint>(border).painter;
    await tester.pump(const Duration(milliseconds: 1100));
    final low = tester.widget<Opacity>(pulse.first).opacity;
    expect(low, lessThan(0.6));
    expect(
      identical(tester.widget<CustomPaint>(border).painter, borderPainter),
      isFalse,
    );
    await tester.pump(const Duration(milliseconds: 1100));
    final back = tester.widget<Opacity>(pulse.first).opacity;
    expect(back, greaterThan(low));
    expect(back, closeTo(before, 0.05));
    await tester.pump(const Duration(milliseconds: 400));
    final movingAgain = tester.widget<Opacity>(pulse.first).opacity;
    expect(movingAgain, lessThan(back));

    engine.completer.complete(_samplePlan);
    await tester.pump();
    await tester.pump();

    expect(find.byType(MediaResultSkeleton), findsNothing);
    expect(find.byType(MediaResultCard), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-border-pulse')), findsNothing);
    expect(find.byType(MotionLoop), findsNothing);
    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });

  testWidgets('浏览器模式隐藏下载任务入口并直接保存或打开所选资源', (tester) async {
    final settings = await buildSettings();
    final downloader = _FakeBrowserDownloader();
    await pumpMedia(
      tester,
      settings: settings,
      engine: _CompletedParseEngine(_samplePlan),
      browserDownloader: downloader,
    );

    await startParse(tester);
    await tester.pump();
    expect(find.byType(MediaResultCard), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is PixelIconButton && widget.label == '下载任务',
      ),
      findsNothing,
    );
    expect(find.textContaining('将打开链接'), findsOneWidget);

    await tester.tap(find.widgetWithText(PixelButton, '下载'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(downloader.calls, hasLength(1));
    expect(downloader.calls.single.fileName, 'sample.mp4');
    expect(downloader.calls.single.openUrl, 'https://example.com/sample.mp4');
    expect(downloader.calls.single.fetchUrl, isNull);
    expect(find.textContaining('已打开 1 个链接'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });

  testWidgets('设置画质只决定默认视频档位，视频与音频下载项独立勾选', (tester) async {
    final settings = await buildSettings();
    await settings.setMaxHeight(720);
    await pumpMedia(
      tester,
      settings: settings,
      engine: _CompletedParseEngine(_multiPlan),
    );

    await startParse(tester);
    await tester.pump();

    expect(find.text('视频画质'), findsOneWidget);
    expect(find.text('音频格式'), findsOneWidget);
    expect(find.text('720p · H.264'), findsOneWidget);
    expect(find.text('AAC · 192 kbps'), findsOneWidget);
    expect(find.text('视频 · 720p · 3 MB'), findsOneWidget);
    expect(find.text('音频（AAC） · 2.5 MB'), findsOneWidget);
    expect(find.text('已选 1 项'), findsOneWidget);
    expect(find.text('全选'), findsNothing);
    expect(find.text('全不选'), findsNothing);

    var checks = tester
        .widgetList<PixelCheckbox>(find.byType(PixelCheckbox))
        .toList();
    expect(checks, hasLength(2));
    expect(checks[0].checked, isTrue);
    expect(checks[1].checked, isFalse);

    await tester.tap(find.byKey(const ValueKey('media-video-select')));
    await tester.pumpAndSettle();
    expect(find.text('选择视频画质'), findsOneWidget);
    expect(find.text('仅音频'), findsNothing);
    await tester.tap(find.text('480p'));
    await tester.pumpAndSettle();
    expect(find.text('480p · H.264'), findsOneWidget);
    expect(find.text('视频 · 480p · 2 MB'), findsOneWidget);
    expect(find.text('已选 1 项'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('media-audio-select')));
    await tester.pumpAndSettle();
    expect(find.text('选择音频格式'), findsOneWidget);
    await tester.tap(find.textContaining('64 kbps · M4A'));
    await tester.pumpAndSettle();
    expect(find.text('AAC · 64 kbps'), findsOneWidget);
    expect(find.text('音频（AAC） · 1 MB'), findsOneWidget);
    expect(find.text('已选 1 项'), findsOneWidget);

    // 解析后修改设置不覆盖卡片里已经手动改选的档位。
    await settings.setMaxHeight(1080);
    await tester.pump();
    expect(find.text('480p · H.264'), findsOneWidget);
    expect(find.text('AAC · 64 kbps'), findsOneWidget);

    // 勾选音频下载项才额外选中当前 64 kbps 音轨。
    await tester.tap(find.text('音频（AAC） · 1 MB'));
    await tester.pump();
    expect(find.text('已选 2 项'), findsOneWidget);
    checks = tester
        .widgetList<PixelCheckbox>(find.byType(PixelCheckbox))
        .toList();
    expect(checks[0].checked, isTrue);
    expect(checks[1].checked, isTrue);

    // 取消视频下载项后只剩音频，仍可下载。
    await tester.tap(find.text('视频 · 480p · 2 MB'));
    await tester.pump();
    expect(find.text('已选 1 项'), findsOneWidget);
    expect(find.text('480p · H.264'), findsOneWidget);
    expect(find.text('AAC · 64 kbps'), findsOneWidget);
    checks = tester
        .widgetList<PixelCheckbox>(find.byType(PixelCheckbox))
        .toList();
    expect(checks[0].checked, isFalse);
    expect(checks[1].checked, isTrue);

    await tester.tap(find.widgetWithText(PixelButton, '下载'));
    await tester.pump();
    expect(find.text('已加入下载任务'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });

  testWidgets('视频与音频下载项都取消后下载按钮禁用', (tester) async {
    final settings = await buildSettings();
    await pumpMedia(
      tester,
      settings: settings,
      engine: _CompletedParseEngine(_multiPlan),
    );

    await startParse(tester);
    await tester.pump();
    expect(find.text('已选 1 项'), findsOneWidget);

    await tester.tap(find.text('视频 · 1080p · 5 MB'));
    await tester.pump();
    expect(find.text('已选 0 项'), findsOneWidget);
    final download = tester.widget<PixelButton>(
      find.widgetWithText(PixelButton, '下载'),
    );
    expect(download.onTap, isNull);

    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });

  testWidgets('解析中卡片可选择流光扫过并持续扫过轮廓', (tester) async {
    final settings = await buildSettings();
    final engine = _PendingParseEngine();
    await pumpMedia(
      tester,
      settings: settings,
      engine: engine,
      preset: loadingPreset('builtin.loading.shimmer'),
    );

    await startParse(tester);
    final band = find.byKey(const ValueKey('motion-shimmer-band'));
    expect(band, findsOneWidget);
    final before = tester.getTopLeft(band).dx;
    await tester.pump(const Duration(milliseconds: 300));
    final after = tester.getTopLeft(band).dx;
    expect(after, greaterThan(before));
    expect(find.byType(MediaResultSkeleton), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });

  testWidgets('解析中卡片可选择扫描线并持续向下扫描', (tester) async {
    final settings = await buildSettings();
    final engine = _PendingParseEngine();
    await pumpMedia(
      tester,
      settings: settings,
      engine: engine,
      preset: loadingPreset('builtin.loading.scan'),
    );

    await startParse(tester);
    final line = find.byKey(const ValueKey('motion-scan-line'));
    expect(line, findsOneWidget);
    final before = tester.getTopLeft(line).dy;
    await tester.pump(const Duration(milliseconds: 350));
    final after = tester.getTopLeft(line).dy;
    expect(after, greaterThan(before));
    expect(find.byType(MediaResultSkeleton), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });

  testWidgets('解析中卡片开启减少动画时保持静态，解析失败后移除轮廓', (tester) async {
    final settings = await buildSettings();
    final engine = _PendingParseEngine();
    await pumpMedia(
      tester,
      settings: settings,
      engine: engine,
      preset: loadingPreset('builtin.loading.scan'),
      reduceMotion: true,
    );

    await startParse(tester);
    expect(find.byType(MediaResultSkeleton), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-scan-line')), findsNothing);

    engine.completer.completeError(
      const MediaFailure(code: 'RESOLVE_FAILED', message: '解析失败示例'),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(MediaResultSkeleton), findsNothing);
    expect(find.byType(MediaResultCard), findsNothing);
    expect(find.text('解析失败'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });
}

class _PendingParseEngine implements ParseEngine {
  final Completer<MediaPlan> completer = Completer<MediaPlan>();

  @override
  Future<MediaPlan> resolve(
    String input, {
    ParseOptions options = const ParseOptions(),
    CancelToken? cancel,
  }) => completer.future;

  @override
  Future<void> close() async {}
}

class _CompletedParseEngine implements ParseEngine {
  _CompletedParseEngine(this.plan);

  final MediaPlan plan;

  @override
  Future<MediaPlan> resolve(
    String input, {
    ParseOptions options = const ParseOptions(),
    CancelToken? cancel,
  }) async => plan;

  @override
  Future<void> close() async {}
}

class _FakeBrowserDownloader implements BrowserDownloader {
  final List<({String fileName, String? fetchUrl, String? openUrl, int? size})>
  calls = [];

  @override
  bool get supported => true;

  @override
  Future<BrowserSaveOutcome> saveOrOpen({
    required String fileName,
    String? fetchUrl,
    String? openUrl,
    int? size,
    DownloadProgress? onProgress,
    CancelToken? cancel,
  }) async {
    calls.add((
      fileName: fileName,
      fetchUrl: fetchUrl,
      openUrl: openUrl,
      size: size,
    ));
    return fetchUrl == null
        ? BrowserSaveOutcome.opened
        : BrowserSaveOutcome.saved;
  }

  @override
  Future<void> saveZip({
    required String fileName,
    required List<BrowserZipItem> items,
    void Function(int done, int total)? onProgress,
    CancelToken? cancel,
  }) async {}

  @override
  Future<void> openUrl(String url) async {}
}

class _FakeVault implements CredentialVault {
  @override
  bool get supported => true;

  @override
  Future<Map<String, String>> loadAll() async => const {};

  @override
  Future<void> remove(String platform) async {}

  @override
  Future<void> save(String platform, String value) async {}
}
