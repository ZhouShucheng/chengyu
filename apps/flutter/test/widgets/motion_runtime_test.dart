import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/ui/ui.dart';

void main() {
  Future<BuildContext> pumpHost(
    WidgetTester tester, {
    AppTheme theme = const DeepseekLightTheme(),
    bool reduceMotion = false,
  }) async {
    late BuildContext captured;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: reduceMotion,
        child: AppThemeScope(
          theme: theme,
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                captured = context;
                return const SizedBox();
              },
            ),
          ),
        ),
      ),
    );
    return captured;
  }

  testWidgets('页面转场读取主题配方并支持分别设置进出时长', (tester) async {
    final context = await pumpHost(tester);
    final route = pixelRoute<void>(
      context,
      (_) => const SizedBox(),
    ) as TransitionRoute<void>;
    expect(route.transitionDuration, const Duration(milliseconds: 200));
    expect(route.reverseTransitionDuration, const Duration(milliseconds: 200));

    final palette = ThemePalette.fromJson({
      'id': 'custom',
      'name': '自定义',
      'format': 'toolbox-theme',
      'motionEffects': {
        'pageEnter': {'duration': 420},
        'pageExit': {'duration': 90},
      },
    }, base: const DeepseekLightTheme().palette)!;
    final context2 = await pumpHost(tester, theme: PaletteTheme(palette));
    final custom = pixelRoute<void>(
      context2,
      (_) => const SizedBox(),
    ) as TransitionRoute<void>;
    expect(custom.transitionDuration, const Duration(milliseconds: 420));
    expect(custom.reverseTransitionDuration, const Duration(milliseconds: 90));
  });

  testWidgets('减少动画时页面转场时长为 0', (tester) async {
    final context = await pumpHost(tester, reduceMotion: true);
    final route = pixelRoute<void>(
      context,
      (_) => const SizedBox(),
    ) as TransitionRoute<void>;
    expect(route.transitionDuration, Duration.zero);
    expect(route.reverseTransitionDuration, Duration.zero);
  });

  testWidgets('删除项按 itemRemoved 配方退场后通知页面移除', (tester) async {
    var done = false;
    await tester.pumpWidget(
      AppThemeScope(
        theme: const DeepseekLightTheme(),
        child: MaterialApp(
          home: Scaffold(
            body: PixelMotionExit(
              onDone: () => done = true,
              child: const SizedBox(height: 40, child: Text('待删除行')),
            ),
          ),
        ),
      ),
    );
    expect(find.text('待删除行'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 60));
    expect(done, isFalse);
    final opacity = tester.widget<Opacity>(find.byType(Opacity).first);
    expect(opacity.opacity, inExclusiveRange(0, 1));

    await tester.pumpAndSettle();
    expect(done, isTrue);
  });

  testWidgets('减少动画时删除立即完成，不播放过渡', (tester) async {
    var done = false;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: const DeepseekLightTheme(),
          child: MaterialApp(
            home: Scaffold(
              body: PixelMotionExit(
                onDone: () => done = true,
                child: const SizedBox(height: 40, child: Text('待删除行')),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(done, isTrue);
    expect(find.byType(Opacity), findsNothing);
  });

  test('倍速换算：半速时长翻倍，减少动画为 0', () {
    const base = Duration(milliseconds: 200);
    expect(scaleMotionDuration(base, reduceMotion: false), base);
    expect(
      scaleMotionDuration(base, reduceMotion: false, rate: 0.5),
      const Duration(milliseconds: 400),
    );
    expect(
      scaleMotionDuration(base, reduceMotion: true, rate: 0.5),
      Duration.zero,
    );
  });
}
