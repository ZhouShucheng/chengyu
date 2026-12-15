import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/features/themes/motion_preview_page.dart';
import 'package:toolbox_app/ui/ui.dart';

void main() {
  Future<void> pumpPreview(
    WidgetTester tester, {
    AppTheme theme = const DeepseekLightTheme(),
    bool reduceMotion = false,
  }) async {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: reduceMotion,
        child: AppThemeScope(
          theme: theme,
          child: const MaterialApp(home: MotionPreviewPage()),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('当前主题列出全部事件并标出主题覆盖', (tester) async {
    final palette = ThemePalette.fromJson({
      'id': 'preview-theme',
      'name': '预览主题',
      'format': 'toolbox-theme',
      'motionEffects': {
        'itemRemoved': {'effect': 'shatter', 'preset': 'strong'},
      },
    }, base: const DeepseekLightTheme().palette)!;
    await pumpPreview(tester, theme: PaletteTheme(palette));
    await tester.pumpAndSettle();

    for (final event in MotionEvent.values) {
      expect(find.byKey(ValueKey('motion-theme-${event.key}')), findsOneWidget);
    }
    expect(find.text('主题覆盖'), findsOneWidget);
    expect(find.textContaining('itemRemoved · 粉碎 · 强硬'), findsOneWidget);
    expect(find.textContaining('progressUpdate · 进度填充 · 标准'), findsOneWidget);
    expect(find.textContaining('buttonPress · 按压 · 标准'), findsOneWidget);
    expect(find.textContaining('backgroundAmbient · 无动画 · 标准'), findsOneWidget);
    expect(find.textContaining('reorderLift · 抬起 · 标准'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('motion-theme-itemRemoved')));
    await tester.pump();
    expect(
      find.textContaining('itemRemoved · shatter · strong'),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('动画库列出全部事件，展开后可切换效果与预设并试播', (tester) async {
    await pumpPreview(tester);
    await tester.tap(find.text('动画库'));
    await tester.pumpAndSettle();

    for (final event in MotionEvent.values) {
      expect(
        find.byKey(ValueKey('motion-library-${event.key}')),
        findsOneWidget,
      );
    }
    expect(find.byKey(const ValueKey('motion-effect-split')), findsNothing);
    expect(find.textContaining('点击下方事件展开动画选项'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('motion-library-itemRemoved')));
    await tester.pump();
    expect(find.text('动画效果'), findsOneWidget);
    expect(find.text('预设'), findsOneWidget);
    for (final effect in MotionEvent.itemRemoved.allowedEffects) {
      if (effect == MotionEffectKind.none) continue;
      expect(
        find.byKey(ValueKey('motion-effect-${effect.key}')),
        findsOneWidget,
      );
    }
    expect(find.byKey(const ValueKey('motion-effect-fill')), findsNothing);
    expect(find.byKey(const ValueKey('motion-effect-press')), findsNothing);
    for (final preset in MotionPreset.values) {
      expect(
        find.byKey(ValueKey('motion-preset-${preset.key}')),
        findsOneWidget,
      );
    }
    expect(
      find.textContaining('itemRemoved · sizeFade · default'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('motion-effect-split')));
    await tester.pump();
    expect(
      find.textContaining('itemRemoved · split · default'),
      findsOneWidget,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('motion-effect-shatter')));
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.takeException(), isNull);
    expect(
      find.textContaining('itemRemoved · shatter · default'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('motion-preset-strong')));
    await tester.pump();
    expect(
      find.textContaining('itemRemoved · shatter · strong'),
      findsOneWidget,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('motion-library-pageEnter')));
    await tester.pump();
    expect(
      find.textContaining('pageEnter · slideFade · default'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('motion-effect-fade')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('motion-library-pageEnter')));
    await tester.pump();
    expect(find.byKey(const ValueKey('motion-effect-fade')), findsNothing);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  });

  testWidgets('动画库按事件白名单展开效果，进度条不能选撕开', (tester) async {
    await pumpPreview(tester);
    await tester.tap(find.text('动画库'));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('motion-library-progressUpdate')),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('motion-effect-fill')), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-split')), findsNothing);
    expect(find.byKey(const ValueKey('motion-effect-shake')), findsNothing);
    expect(
      find.textContaining('progressUpdate · fill · default'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('motion-preset-strong')));
    await tester.pump();
    expect(
      find.textContaining('progressUpdate · fill · strong'),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));

    await tester.tap(find.byKey(const ValueKey('motion-library-buttonPress')));
    await tester.pump();
    expect(find.byKey(const ValueKey('motion-effect-press')), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-fill')), findsNothing);
    expect(
      find.textContaining('buttonPress · press · default'),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));

    await tester.tap(
      find.byKey(const ValueKey('motion-library-backgroundAmbient')),
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('motion-effect-starfield')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('motion-effect-split')), findsNothing);
    expect(
      find.textContaining('backgroundAmbient · starfield · default'),
      findsOneWidget,
    );
    // 星点是持续环境动效，不调用 pumpAndSettle；结束前收起并停止 ticker。
    await tester.tap(
      find.byKey(const ValueKey('motion-library-backgroundAmbient')),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('motion-effect-starfield')), findsNothing);
  });

  testWidgets('减少动画时预览不播放但仍可展开和切换选项', (tester) async {
    await pumpPreview(tester, reduceMotion: true);
    expect(find.text('已开启减少动画，预览不播放动效。'), findsOneWidget);

    await tester.tap(find.text('动画库'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('motion-library-pageExit')));
    await tester.pump();
    expect(
      find.textContaining('pageExit · slideFade · default'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('motion-effect-dissolve')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('motion-preset-soft')));
    await tester.pump();
    expect(find.textContaining('pageExit · dissolve · soft'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
