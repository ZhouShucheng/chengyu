import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/ui/ui.dart';

void main() {
  Future<void> pumpButton(WidgetTester tester, VoidCallback? onTap) async {
    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: MaterialApp(
          home: Scaffold(
            body: PixelButton(label: '开始下载', primary: true, onTap: onTap),
          ),
        ),
      ),
    );
  }

  testWidgets('没有回调时按钮呈禁用态', (tester) async {
    await pumpButton(tester, null);
    final opacity = tester.widget<Opacity>(
      find.descendant(
        of: find.byType(PixelButton),
        matching: find.byType(Opacity),
      ),
    );
    expect(opacity.opacity, lessThan(1));
  });

  testWidgets('有回调时按钮正常', (tester) async {
    await pumpButton(tester, () {});
    expect(
      find.descendant(
        of: find.byType(PixelButton),
        matching: find.byType(Opacity),
      ),
      findsNothing,
    );
  });
}
