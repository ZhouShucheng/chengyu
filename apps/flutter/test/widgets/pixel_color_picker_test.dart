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

  testWidgets('外部改色会同步到取色器', (tester) async {
    final value = ValueNotifier<Color>(const Color(0xFF4D6BFE));
    addTearDown(value.dispose);
    await pump(tester, PixelColorPicker(value: value));

    value.value = const Color(0xFFD97757);
    await tester.pump();

    expect(find.text('#D97757'), findsOneWidget);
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

  testWidgets('取色浮层贴着按钮弹出，实时回传颜色且当前页仍可见', (tester) async {
    Color? changed;
    final anchor = GlobalKey();
    await pump(
      tester,
      Column(
        children: [
          const Text('页面标题'),
          KeyedSubtree(
            key: anchor,
            child: Builder(
              builder: (context) => PixelButton(
                label: '打开',
                onTap: () async {
                  await showPixelColorPopover(
                    context: context,
                    anchorKey: anchor,
                    title: '强调色',
                    initial: const Color(0xFF4D6BFE),
                    onChanged: (color) => changed = color,
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );

    final anchorRect = tester.getRect(find.byKey(anchor));
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    expect(find.text('强调色'), findsOneWidget);
    expect(find.text('页面标题'), findsOneWidget);

    final popoverRect = tester.getRect(
      find.byKey(const ValueKey('color-popover')),
    );
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(popoverRect.width, lessThan(screen.width));
    expect(popoverRect.height, lessThan(screen.height));
    expect(popoverRect.left, lessThanOrEqualTo(anchorRect.right));
    expect(popoverRect.right, greaterThanOrEqualTo(anchorRect.left));
    expect(
      popoverRect.top >= anchorRect.bottom ||
          popoverRect.bottom <= anchorRect.top,
      isTrue,
    );

    await tester.enterText(find.byType(TextField), '#D97757');
    await tester.pump();
    expect(changed?.toARGB32(), 0xFFD97757);

    await tester.tap(find.byKey(const ValueKey('color-popover-close')));
    await tester.pumpAndSettle();
    expect(find.text('强调色'), findsNothing);
  });
}
