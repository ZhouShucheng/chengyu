import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/ui/ui.dart';

void main() {
  testWidgets('PixelHelp 点击后在原位展开提示，不打开弹窗', (tester) async {
    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: const MaterialApp(
          home: Scaffold(
            body: Center(child: PixelHelp(message: '平台没有对应档位时会自动降到可用档。')),
          ),
        ),
      ),
    );

    expect(find.text('平台没有对应档位时会自动降到可用档。'), findsNothing);
    await tester.tap(find.byType(PixelHelp));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('平台没有对应档位时会自动降到可用档。'), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });
}
