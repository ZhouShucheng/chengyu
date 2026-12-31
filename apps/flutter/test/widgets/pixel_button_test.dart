import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/ui/ui.dart';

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

  testWidgets('Wrap 内按钮按内容收窄并排，expanded 才撑满整行', (tester) async {
    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      PixelButton(label: '保存', onTap: () {}),
                      PixelButton(label: '取消', onTap: () {}),
                    ],
                  ),
                  const SizedBox(height: 8),
                  PixelButton(label: '整行主按钮', expanded: true, onTap: () {}),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final saveRect = tester.getRect(find.widgetWithText(PixelButton, '保存'));
    final cancelRect = tester.getRect(find.widgetWithText(PixelButton, '取消'));
    final fullRect = tester.getRect(find.widgetWithText(PixelButton, '整行主按钮'));
    expect(saveRect.top, closeTo(cancelRect.top, 0.01));
    expect(saveRect.right, lessThan(cancelRect.left));
    expect(saveRect.width, lessThan(180));
    expect(fullRect.width, closeTo(360, 0.01));
  });
}
