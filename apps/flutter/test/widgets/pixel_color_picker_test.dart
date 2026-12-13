import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/ui/ui.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) {
    return tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: MaterialApp(home: Scaffold(body: child)),
      ),
    );
  }

  testWidgets('取色器输入十六进制会更新颜色', (tester) async {
    final value = ValueNotifier<Color>(const Color(0xFF4D6BFE));
    addTearDown(value.dispose);
    await pump(tester, PixelColorPicker(value: value));

    await tester.enterText(find.byType(TextField), '#D97757');
    await tester.pump();

    expect(value.value.toARGB32(), 0xFFD97757);
  });

  testWidgets('拖动饱和度 / 明度面板会改变颜色', (tester) async {
    final value = ValueNotifier<Color>(const Color(0xFF4D6BFE));
    addTearDown(value.dispose);
    await pump(tester, PixelColorPicker(value: value));

    final rect = tester.getRect(find.byKey(const ValueKey('accent-sv')));
    await tester.dragFrom(
      rect.center,
      Offset(-rect.width / 2, -rect.height / 2),
    );
    await tester.pump();

    expect(value.value.toARGB32(), isNot(0xFF4D6BFE));
  });

  testWidgets('取色器对话框确定后带回颜色', (tester) async {
    Color? result;
    await pump(
      tester,
      Builder(
        builder: (context) => PixelButton(
          label: '打开',
          onTap: () async {
            result = await showPixelColorPicker(
              context,
              initial: const Color(0xFF4D6BFE),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.text('选择主题色'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '#D97757');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(result?.toARGB32(), 0xFFD97757);
    expect(find.text('选择主题色'), findsNothing);
  });
}
