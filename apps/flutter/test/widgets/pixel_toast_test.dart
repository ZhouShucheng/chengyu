import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  Future<BuildContext> pumpHost(
    WidgetTester tester, {
    Size size = const Size(400, 800),
    Widget? body,
    bool reduceMotion = false,
    MotionPreset? preset,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext captured;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: reduceMotion,
        preset: preset,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  captured = context;
                  return body ?? const SizedBox.expand();
                },
              ),
            ),
          ),
        ),
      ),
    );
    return captured;
  }

  testWidgets('原子组件默认使用主题 token，样式可逐项覆盖', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: const MaterialApp(
          home: Scaffold(
            body: Center(child: PixelToast(message: '默认提示')),
          ),
        ),
      ),
    );
    var box = tester.widget<Container>(
      find.descendant(
        of: find.byType(PixelToast),
        matching: find.byType(Container),
      ),
    );
    var decoration = box.decoration! as BoxDecoration;
    expect(decoration.color, defaultTheme.tokens.colors.accentDark);
    if (defaultTheme.tokens.metrics.flat) {
      expect(decoration.boxShadow, isNull);
    } else {
      expect(decoration.boxShadow, isNotEmpty);
    }
    final border = decoration.border! as Border;
    expect(border.top.color, defaultTheme.tokens.colors.accent);
    expect(border.top.width, defaultTheme.tokens.metrics.border);
    expect(decoration.borderRadius, defaultTheme.tokens.metrics.panelRadius);
    var text = tester.widget<Text>(find.text('默认提示'));
    expect(text.style!.color, defaultTheme.tokens.colors.onAccent);

    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: PixelToast(
                message: '自定义提示',
                style: const PixelToastStyle(
                  background: Color(0xFF112233),
                  foreground: Color(0xFFFFFFFF),
                  border: Color(0xFF445566),
                  borderWidth: 2,
                  borderRadius: BorderRadius.all(Radius.circular(6)),
                  padding: EdgeInsets.all(12),
                  textStyle: TextStyle(fontSize: 20),
                  maxWidth: 180,
                  shadow: false,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    box = tester.widget<Container>(
      find.descendant(
        of: find.byType(PixelToast),
        matching: find.byType(Container),
      ),
    );
    decoration = box.decoration! as BoxDecoration;
    expect(decoration.color, const Color(0xFF112233));
    expect(decoration.boxShadow, isNull);
    expect(box.padding, const EdgeInsets.all(12));
    expect(
      (decoration.borderRadius! as BorderRadius).topLeft,
      const Radius.circular(6),
    );
    final customBorder = decoration.border! as Border;
    expect(customBorder.top.color, const Color(0xFF445566));
    expect(customBorder.top.width, 2);
    text = tester.widget<Text>(find.text('自定义提示'));
    expect(text.style!.fontSize, 20);
    expect(text.style!.color, const Color(0xFFFFFFFF));
    final constrained = tester.widget<ConstrainedBox>(
      find.descendant(
        of: find.byType(PixelToast),
        matching: find.byType(ConstrainedBox),
      ),
    );
    expect(constrained.constraints.maxWidth, 180);
  });

  testWidgets('浮层轻提示不继承 MaterialApp 的调试文本样式', (tester) async {
    final host = await pumpHost(tester);
    showPixelToast(host, '已保存');
    await tester.pumpAndSettle();
    final style = tester
        .widget<RichText>(
          find.descendant(
            of: find.byType(PixelToast),
            matching: find.byType(RichText),
          ),
        )
        .text
        .style;
    expect(style?.decoration, anyOf(isNull, TextDecoration.none));
  });

  testWidgets('有锚点时在操作行下方居中显示', (tester) async {
    final anchorKey = GlobalKey();
    final host = await pumpHost(
      tester,
      body: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 120),
          child: SizedBox(
            key: anchorKey,
            width: 220,
            height: 48,
            child: const ColoredBox(color: Colors.black),
          ),
        ),
      ),
    );
    showPixelToast(host, '已保存', anchorKey: anchorKey);
    await tester.pumpAndSettle();

    final anchor = tester.getRect(find.byKey(anchorKey));
    final toast = tester.getRect(find.byType(PixelToast));
    final gap = defaultTheme.tokens.metrics.sm;
    expect(toast.top, closeTo(anchor.bottom + gap, 1.0));
    expect(toast.center.dx, closeTo(anchor.center.dx, 1.0));
  });

  testWidgets('下方空间不足时翻到锚点行上方', (tester) async {
    final anchorKey = GlobalKey();
    final host = await pumpHost(
      tester,
      body: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 40),
          child: SizedBox(
            key: anchorKey,
            width: 200,
            height: 48,
            child: const ColoredBox(color: Colors.black),
          ),
        ),
      ),
    );
    showPixelToast(host, '内置主题不能删除', anchorKey: anchorKey);
    await tester.pumpAndSettle();

    final anchor = tester.getRect(find.byKey(anchorKey));
    final toast = tester.getRect(find.byType(PixelToast));
    final gap = defaultTheme.tokens.metrics.sm;
    expect(toast.bottom, closeTo(anchor.top - gap, 1.0));
    expect(toast.center.dx, closeTo(anchor.center.dx, 1.0));
  });

  testWidgets('靠近屏幕边缘时夹在安全区内，无锚点回落到底部居中', (tester) async {
    final anchorKey = GlobalKey();
    final host = await pumpHost(
      tester,
      body: Align(
        alignment: Alignment.topRight,
        child: SizedBox(
          key: anchorKey,
          width: 20,
          height: 32,
          child: const ColoredBox(color: Colors.black),
        ),
      ),
    );
    showPixelToast(
      host,
      '这是一条比较长的提示，用来确认气泡宽度和水平位置被限制在安全区内',
      anchorKey: anchorKey,
    );
    await tester.pumpAndSettle();

    final margin = defaultTheme.tokens.metrics.lg;
    var toast = tester.getRect(find.byType(PixelToast));
    expect(toast.left, greaterThanOrEqualTo(margin));
    expect(toast.right, lessThanOrEqualTo(400 - margin));
    expect(toast.right, closeTo(400 - margin, 1.0));

    showPixelToast(host, '底部提示');
    await tester.pumpAndSettle();
    toast = tester.getRect(find.byType(PixelToast));
    expect(find.text('这是一条比较长的提示，用来确认气泡宽度和水平位置被限制在安全区内'), findsNothing);
    expect(find.text('底部提示'), findsOneWidget);
    expect(toast.center.dx, closeTo(200, 1.0));
    expect(toast.bottom, closeTo(800 - margin, 1.0));
  });

  testWidgets('居中落点显示在屏幕中间并优先于锚点', (tester) async {
    final anchorKey = GlobalKey();
    final host = await pumpHost(
      tester,
      body: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 80),
          child: SizedBox(
            key: anchorKey,
            width: 160,
            height: 40,
            child: const ColoredBox(color: Colors.black),
          ),
        ),
      ),
    );
    showPixelToast(
      host,
      '居中提示',
      anchorKey: anchorKey,
      placement: PixelToastPlacement.center,
    );
    await tester.pumpAndSettle();

    final toast = tester.getRect(find.byType(PixelToast));
    expect(toast.center.dx, closeTo(200, 1.0));
    expect(toast.center.dy, closeTo(400, 1.0));
  });

  testWidgets('自定义动画配方与停留时长生效，减少动画时保持可见', (tester) async {
    final base = defaultTheme.tokens.motion;
    final profile = snapshotMotionProfile(base)
        .withProgram(
          const MotionProgram(
            id: 'custom-toast',
            name: '淡入',
            layers: [MotionLayer(effect: MotionEffectKind.fade)],
            durationMs: 100,
            curveKey: 'linear',
          ),
        )
        .withBinding(
          const MotionBinding(
            trigger: MotionTriggerKind.surfaceOpen,
            scope: MotionTargetScope.global(),
            match: {'surface': 'toast'},
            programId: 'custom-toast',
          ),
        );
    final preset = MotionPreset(
      id: 'toast-test',
      name: '测试',
      colorIndex: 1,
      profile: profile,
    );
    final host = await pumpHost(tester, preset: preset);
    showPixelToast(
      host,
      '自定义动效',
      animation: const PixelToastAnimation(
        holdDuration: Duration(milliseconds: 200),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final opacity = tester.widget<Opacity>(
      find
          .ancestor(of: find.text('自定义动效'), matching: find.byType(Opacity))
          .first,
    );
    expect(opacity.opacity, inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('自定义动效'), findsNothing);

    final reduced = await pumpHost(tester, reduceMotion: true);
    showPixelToast(reduced, '减少动画');
    await tester.pump();
    expect(find.text('减少动画'), findsOneWidget);
    final staticOpacity = tester.widget<Opacity>(
      find
          .ancestor(of: find.text('减少动画'), matching: find.byType(Opacity))
          .first,
    );
    expect(staticOpacity.opacity, 1);
    await tester.pump(const Duration(milliseconds: 3500));
    await tester.pumpAndSettle();
    expect(find.text('减少动画'), findsNothing);
  });
}
