import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/app/app_shell.dart';
import 'package:toolbox_app/features/themes/theme_controller.dart';
import 'package:toolbox_app/ui/ui.dart';

import '../support/fake_ios_files.dart';

void main() {
  Future<ThemeController> pumpShell(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final files = FakeIosFiles();
    final theme = ThemeController(files: files);
    await theme.init();
    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: MaterialApp(
          home: ListenableBuilder(
            listenable: theme,
            builder: (context, _) => AppShell(theme: theme),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return theme;
  }

  testWidgets('快捷主题按钮长按可拖动，松手后保存位置并可继续点击切换主题', (tester) async {
    final theme = await pumpShell(tester);
    final button = find.byType(PixelFloatingButton);
    expect(button, findsOneWidget);
    expect(theme.quickButtonPosition, isNull);

    final start = tester.getCenter(button);
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(const Offset(120, 250));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    final position = theme.quickButtonPosition;
    expect(position, isNotNull);
    expect(tester.getCenter(button).dx, closeTo(120, 1.0));
    expect(tester.getCenter(button).dy, closeTo(250, 1.0));

    final reloaded = ThemeController(files: theme.files);
    await reloaded.init();
    expect(reloaded.quickButtonPosition, position);
    reloaded.dispose();

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(theme.currentId, 'dark');
    await tester.pumpWidget(const SizedBox());
    theme.dispose();
  });

  testWidgets('拖动越界时按钮仍完整留在安全内容区域', (tester) async {
    final theme = await pumpShell(tester);
    final button = find.byType(PixelFloatingButton);
    final gesture = await tester.startGesture(tester.getCenter(button));
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveTo(const Offset(1000, 1000));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    final t = defaultTheme.tokens;
    final side = t.metrics.md + 2;
    final rect = tester.getRect(button);
    expect(rect.left, greaterThanOrEqualTo(side));
    expect(rect.right, lessThanOrEqualTo(390 - side));
    expect(rect.top, greaterThanOrEqualTo(side));
    expect(
      rect.bottom,
      lessThanOrEqualTo(844 - (t.metrics.tabBarHeight + t.metrics.lg)),
    );
    expect(theme.quickButtonPosition, isNotNull);
    await tester.pumpWidget(const SizedBox());
    theme.dispose();
  });
}
