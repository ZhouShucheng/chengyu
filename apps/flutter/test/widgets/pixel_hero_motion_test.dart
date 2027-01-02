import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/features/themes/motion_preview_page.dart';
import 'package:chengyu_app/ui/ui.dart';

const _asset = 'assets/motion/hero_record.json';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  bool reduceMotion = false,
  double rate = 1,
  AppTheme? appTheme,
}) async {
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: reduceMotion,
      rate: rate,
      child: AppThemeScope(
        theme: appTheme ?? defaultTheme,
        child: AppUiScope(
          slots: AppUiSlots.empty,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(body: Center(child: child)),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final data = await rootBundle.load(_asset);
    final composition = await LottieComposition.fromByteData(data);
    expect(composition.duration, greaterThan(Duration.zero));
    await AssetLottie(_asset).load();
  });

  testWidgets('内置英雄动画播放推进，并把主题色映射到素材图层', (tester) async {
    await _pump(
      tester,
      const PixelHeroMotion(asset: _asset, size: 120, loop: false),
    );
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
    const boundaryKey = ValueKey('hero-pixel-boundary');
    final panel = defaultTheme.tokens.colors.panel;
    final accent = defaultTheme.tokens.colors.accent;
    await _pump(
      tester,
      RepaintBoundary(
        key: boundaryKey,
        child: ColoredBox(
          color: panel,
          child: const PixelHeroMotion(asset: _asset, size: 120),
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

  testWidgets('空状态传入 heroAsset 使用英雄动画，不传保留图标', (tester) async {
    await _pump(
      tester,
      const PixelEmptyState(
        message: '还没有内容。',
        heroAsset: PixelHeroAssets.record,
      ),
      reduceMotion: true,
    );
    final hero = tester.widget<PixelHeroMotion>(
      find.byKey(const ValueKey('pixel-empty-hero')),
    );
    expect(hero.asset, PixelHeroAssets.record);
    expect(hero.loop, isFalse);
    expect(hero.size, defaultTheme.tokens.metrics.historyThumb * 2);
    expect(hero.semanticLabel, isNull);
    expect(find.text('还没有内容。'), findsOneWidget);

    await _pump(
      tester,
      const PixelEmptyState(message: '还没有内容。'),
      reduceMotion: true,
    );
    expect(find.byKey(const ValueKey('pixel-empty-hero')), findsNothing);
    expect(find.byType(PixelHeroMotion), findsNothing);
    expect(find.byType(PixelIcon), findsOneWidget);
  });

  testWidgets('减少动画时只显示静态首帧且不创建 ticker', (tester) async {
    await _pump(
      tester,
      const PixelHeroMotion(asset: _asset, size: 120, loop: true),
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

  testWidgets('素材缺失或解析失败时回退到占位图标', (tester) async {
    final fallback = defaultTheme.tokens.icons.animation;
    await _pump(
      tester,
      PixelHeroMotion(
        asset: 'assets/motion/not-found.json',
        size: 120,
        fallbackIcon: fallback,
        loop: true,
      ),
      reduceMotion: true,
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(RawLottie), findsNothing);
    expect(find.byIcon(fallback.data), findsOneWidget);
  });

  testWidgets('可选语义标签：有标签时朗读，无标签时对读屏隐藏', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(
      tester,
      const PixelHeroMotion(asset: _asset, size: 120, semanticLabel: '唱片与声波动画'),
      reduceMotion: true,
    );
    expect(find.bySemanticsLabel('唱片与声波动画'), findsOneWidget);

    await _pump(
      tester,
      const PixelHeroMotion(asset: _asset, size: 120),
      reduceMotion: true,
    );
    expect(find.bySemanticsLabel('唱片与声波动画'), findsNothing);
    expect(find.byType(ExcludeSemantics), findsWidgets);
    semantics.dispose();
  });

  testWidgets('动画预览页展示英雄动画卡片，重播按钮重新开始', (tester) async {
    final ui = tester;
    await ui.pumpWidget(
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
    await ui.pump();
    await ui.pump();
    expect(find.byKey(const ValueKey('motion-hero-card')), findsOneWidget);
    expect(find.byType(PixelHeroMotion), findsOneWidget);
    final lottie = find.byType(RawLottie);
    expect(lottie, findsOneWidget);
    expect(ui.widget<RawLottie>(lottie).progress, 0);

    await ui.pump(const Duration(milliseconds: 500));
    expect(ui.widget<RawLottie>(lottie).progress, greaterThan(0));

    final replay = find.byKey(const ValueKey('motion-hero-replay'));
    expect(replay, findsOneWidget);
    await ui.tap(replay);
    await ui.pump();
    await ui.pump();
    expect(ui.widget<RawLottie>(find.byType(RawLottie)).progress, 0);
    await ui.pumpAndSettle();
  });
}
