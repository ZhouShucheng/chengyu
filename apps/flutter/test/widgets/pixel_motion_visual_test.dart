import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/features/themes/motion_preview_page.dart';
import 'package:chengyu_app/ui/ui.dart';

const _visual = MotionVisualKind.musicRecord;

MotionPreset _preset(Map<String, String> overrides) => MotionPreset(
  id: 'test-preset',
  name: '测试预设',
  colorIndex: 1,
  selections: {...defaultMotionSelections(), ...overrides},
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  bool reduceMotion = false,
  double rate = 1,
  AppTheme? appTheme,
  MotionPreset? preset,
  AssetBundle? bundle,
}) async {
  Widget content = child;
  if (bundle != null) {
    content = DefaultAssetBundle(bundle: bundle, child: content);
  }
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: reduceMotion,
      rate: rate,
      preset: preset,
      child: AppThemeScope(
        theme: appTheme ?? defaultTheme,
        child: AppUiScope(
          slots: AppUiSlots.empty,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(body: Center(child: content)),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

class _FailingBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => throw FlutterError('missing');

  @override
  Future<T> loadStructuredData<T>(
    String key,
    Future<T> Function(String value) parser,
  ) => throw FlutterError('missing');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    const asset = 'assets/motion/empty_music_record.json';
    final data = await rootBundle.load(asset);
    final composition = await LottieComposition.fromByteData(data);
    expect(composition.duration, greaterThan(Duration.zero));
    await AssetLottie(asset, bundle: rootBundle).load();
  });

  testWidgets('内置视觉动效播放推进，并把主题色映射到素材图层', (tester) async {
    await _pump(tester, const PixelMotionVisual(visual: _visual, size: 120));
    final lottie = find.byType(RawLottie);
    expect(lottie, findsOneWidget);
    expect(tester.widget<RawLottie>(lottie).progress, 0);

    final tokens = defaultTheme.tokens;
    final colors = tester
        .widget<RawLottie>(lottie)
        .delegates!
        .values!
        .map((delegate) => delegate.value)
        .whereType<Color>();
    expect(colors, contains(tokens.colors.accent));
    expect(colors, contains(tokens.colors.accentDark));
    expect(colors, contains(tokens.colors.text));
    expect(colors, contains(tokens.colors.muted));

    await tester.pump(const Duration(milliseconds: 500));
    final progress = tester.widget<RawLottie>(lottie).progress;
    expect(progress, greaterThan(0));
    expect(progress, lessThan(1));
    await tester.pump(const Duration(seconds: 4));
    expect(tester.widget<RawLottie>(lottie).progress, 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('主题色实际绘制到素材唱片上', (tester) async {
    const boundaryKey = ValueKey('visual-pixel-boundary');
    final panel = defaultTheme.tokens.colors.panel;
    final accent = defaultTheme.tokens.colors.accent;
    await _pump(
      tester,
      RepaintBoundary(
        key: boundaryKey,
        child: ColoredBox(
          color: panel,
          child: const PixelMotionVisual(visual: _visual, size: 120),
        ),
      ),
      reduceMotion: true,
    );
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(boundaryKey),
    );
    final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 1));
    final data = await tester.runAsync(
      () => image!.toByteData(format: ui.ImageByteFormat.rawRgba),
    );
    image!.dispose();
    final bytes = data!.buffer.asUint8List();
    const x = 78;
    const y = 60;
    final offset = (y * 120 + x) * 4;
    final pixel = Color.fromARGB(
      bytes[offset + 3],
      bytes[offset],
      bytes[offset + 1],
      bytes[offset + 2],
    );
    expect(pixel, accent);
  });

  testWidgets('空状态默认跟随全局无动效，音乐空状态默认显示唱片声波', (tester) async {
    await _pump(
      tester,
      const PixelEmptyState(message: '还没有内容。'),
      reduceMotion: true,
    );
    expect(find.byKey(const ValueKey('pixel-empty-visual')), findsNothing);
    expect(find.byType(PixelMotionVisual), findsNothing);
    expect(find.byType(PixelIcon), findsOneWidget);

    await _pump(
      tester,
      const PixelEmptyState(
        message: '还没有收藏歌曲。',
        motionTarget: MotionAnchorIds.musicEmptyTarget,
      ),
      reduceMotion: true,
    );
    final visual = tester.widget<PixelMotionVisual>(
      find.byKey(const ValueKey('pixel-empty-visual')),
    );
    expect(visual.visual, MotionVisualKind.musicRecord);
    expect(visual.loop, isFalse);
    expect(visual.size, defaultTheme.tokens.metrics.historyThumb * 2);
    expect(visual.semanticLabel, isNull);
    expect(find.text('还没有收藏歌曲。'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.widget<RawLottie>(find.byType(RawLottie)).progress, 0);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('空状态选择通用入场时由 MotionReplay 按空状态出现播放', (tester) async {
    await _pump(
      tester,
      const PixelEmptyState(
        message: '还没有收藏歌曲。',
        motionTarget: MotionAnchorIds.musicEmptyTarget,
      ),
      preset: _preset({'emptyMusic': 'builtin.fade'}),
    );
    final replay = tester.widget<MotionReplay>(find.byType(MotionReplay));
    expect(replay.trigger, MotionTriggerKind.emptyReveal);
    expect(replay.target?.anchorId, MotionAnchorIds.musicEmpty);
    expect(find.byType(PixelMotionVisual), findsNothing);
    expect(find.byType(PixelIcon), findsOneWidget);
    final opacity = tester.widget<Opacity>(find.byType(Opacity));
    expect(opacity.opacity, 0);
    await tester.pump(const Duration(milliseconds: 40));
    expect(
      tester.widget<Opacity>(find.byType(Opacity)).opacity,
      greaterThan(0),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 1);
  });

  testWidgets('空状态事件可按预设切换全局视觉与特殊位置覆盖', (tester) async {
    // 全局「空状态出现」改成唱片声波：普通空状态也显示视觉动效。
    await _pump(
      tester,
      const PixelEmptyState(message: '书签为空。'),
      reduceMotion: true,
      preset: _preset({'empty.reveal': 'builtin.empty.musicRecord'}),
    );
    expect(find.byType(PixelMotionVisual), findsOneWidget);

    // 全局改成通用淡入：不显示视觉素材，保留静态图标，由 MotionReplay 接管。
    await _pump(
      tester,
      const PixelEmptyState(message: '书签为空。'),
      reduceMotion: true,
      preset: _preset({'empty.reveal': 'builtin.fade'}),
    );
    expect(find.byType(PixelMotionVisual), findsNothing);
    expect(find.byType(PixelIcon), findsOneWidget);
    final replay = tester.widget<MotionReplay>(find.byType(MotionReplay));
    expect(replay.trigger, MotionTriggerKind.emptyReveal);
    expect(replay.target, isNull);

    // 音乐空状态特殊位置可显式改成无动效，覆盖全局默认。
    await _pump(
      tester,
      const PixelEmptyState(
        message: '还没有收藏歌曲。',
        motionTarget: MotionAnchorIds.musicEmptyTarget,
      ),
      reduceMotion: true,
      preset: _preset({'emptyMusic': builtinNoneProgramId}),
    );
    expect(find.byType(PixelMotionVisual), findsNothing);
    expect(find.byType(PixelIcon), findsOneWidget);

    // 音乐空状态选择跟随全局：跟随全局无动效，不显示视觉素材。
    await _pump(
      tester,
      const PixelEmptyState(
        message: '还没有收藏歌曲。',
        motionTarget: MotionAnchorIds.musicEmptyTarget,
      ),
      reduceMotion: true,
      preset: _preset({'emptyMusic': motionInheritSelection}),
    );
    expect(find.byType(PixelMotionVisual), findsNothing);
    expect(find.byType(PixelIcon), findsOneWidget);
  });

  testWidgets('减少动画时只显示静态首帧且不创建 ticker', (tester) async {
    await _pump(
      tester,
      const PixelMotionVisual(visual: _visual, size: 120, loop: true),
      reduceMotion: true,
    );
    final lottie = find.byType(RawLottie);
    expect(lottie, findsOneWidget);
    expect(tester.widget<RawLottie>(lottie).progress, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<RawLottie>(lottie).progress, 0);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('素材加载失败时回退到占位图标', (tester) async {
    final fallback = defaultTheme.tokens.icons.animation;
    await _pump(
      tester,
      PixelMotionVisual(
        visual: _visual,
        size: 120,
        fallbackIcon: fallback,
        loop: true,
      ),
      reduceMotion: true,
      bundle: _FailingBundle(),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(RawLottie), findsNothing);
    expect(find.byIcon(fallback.data), findsOneWidget);
  });

  testWidgets('可选语义标签：有标签时朗读，无标签时对读屏隐藏', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(
      tester,
      const PixelMotionVisual(
        visual: _visual,
        size: 120,
        semanticLabel: '唱片与声波动画',
      ),
      reduceMotion: true,
    );
    expect(find.bySemanticsLabel('唱片与声波动画'), findsOneWidget);

    await _pump(
      tester,
      const PixelMotionVisual(visual: _visual, size: 120),
      reduceMotion: true,
    );
    expect(find.bySemanticsLabel('唱片与声波动画'), findsNothing);
    expect(find.byType(ExcludeSemantics), findsWidgets);
    semantics.dispose();
  });

  testWidgets('动画预览从空状态事件白名单试播视觉成品', (tester) async {
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: false,
        child: AppThemeScope(
          theme: defaultTheme,
          child: AppUiScope(
            slots: AppUiSlots.empty,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: const MotionPreviewPage(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('动画目录'));
    await tester.pump();
    await tester.pump();
    final row = find.byKey(const ValueKey('motion-catalog-row-empty.reveal'));
    await tester.ensureVisible(row);
    await tester.pump();
    await tester.tap(row);
    await tester.pump();
    await tester.pump();
    // 默认全局成品为无动效，不显示视觉素材。
    expect(find.byType(PixelMotionVisual), findsNothing);

    final option = find.byKey(
      const ValueKey('motion-catalog-empty.reveal-builtin.empty.musicRecord'),
    );
    await tester.ensureVisible(option);
    await tester.pump();
    await tester.tap(option);
    await tester.pump();
    await tester.pump();
    expect(find.text('空状态预览'), findsOneWidget);
    expect(find.byType(PixelMotionVisual), findsOneWidget);
    final lottie = find.byType(RawLottie);
    expect(lottie, findsOneWidget);
    expect(tester.widget<RawLottie>(lottie).progress, 0);
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<RawLottie>(lottie).progress, greaterThan(0));

    // 切到通用淡入：空状态预览仍保留示例，不再显示视觉素材。
    final fade = find.byKey(
      const ValueKey('motion-catalog-empty.reveal-builtin.fade'),
    );
    await tester.ensureVisible(fade);
    await tester.pump();
    await tester.tap(fade);
    await tester.pump();
    expect(find.text('空状态预览'), findsOneWidget);
    expect(find.byType(PixelMotionVisual), findsNothing);
    expect(
      tester
          .widgetList<Opacity>(find.byType(Opacity))
          .any((widget) => widget.opacity == 0),
      isTrue,
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
