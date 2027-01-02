import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/ui/ui.dart';

Widget _host({
  required bool reduceMotion,
  required Widget child,
  AppTheme? theme,
}) {
  return MotionScope(
    reduceMotion: reduceMotion,
    child: AppThemeScope(
      theme: theme ?? defaultTheme,
      child: AppUiScope(
        slots: AppUiSlots.empty,
        child: MaterialApp(home: Scaffold(body: child)),
      ),
    ),
  );
}

void main() {
  testWidgets('列表首屏按索引错峰出现，滚动区外的项直接显示', (tester) async {
    await tester.pumpWidget(
      _host(
        reduceMotion: false,
        child: Column(
          children: const [
            PixelListReveal(
              index: 0,
              child: SizedBox(key: ValueKey('row-0'), height: 40),
            ),
            PixelListReveal(
              index: 1,
              child: SizedBox(key: ValueKey('row-1'), height: 40),
            ),
            PixelListReveal(
              index: 9,
              maxStagger: 8,
              child: SizedBox(key: ValueKey('row-9'), height: 40),
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    Size size(int index) =>
        tester.getSize(find.byType(PixelListReveal).at(index));
    expect(size(0).height, closeTo(0, 0.5));
    expect(size(1).height, closeTo(0, 0.5));
    expect(size(2).height, closeTo(40, 0.5));

    await tester.pump(const Duration(milliseconds: 60));
    expect(size(0).height, greaterThan(0));
    expect(size(1).height, greaterThan(0));
    expect(size(0).height, greaterThan(size(1).height));

    await tester.pumpAndSettle();
    expect(size(0).height, closeTo(40, 0.5));
    expect(size(1).height, closeTo(40, 0.5));
    expect(size(2).height, closeTo(40, 0.5));
  });

  testWidgets('减少动画时列表项直接显示', (tester) async {
    await tester.pumpWidget(
      _host(
        reduceMotion: true,
        child: const PixelListReveal(
          index: 3,
          child: SizedBox(key: ValueKey('row'), height: 40),
        ),
      ),
    );
    await tester.pump();
    expect(
      tester.getSize(find.byKey(const ValueKey('row'))).height,
      closeTo(40, 0.5),
    );
  });

  testWidgets('删除退场对不改变高度的方案也收拢空位', (tester) async {
    final baseJson = Map<String, Object?>.from(
      (defaultTheme as PaletteTheme).palette.toJson(),
    );
    baseJson['motionProfile'] = {
      'programs': [
        {
          'id': 'theme.fadeRemove',
          'name': '淡出',
          'duration': 120,
          'curve': 'linear',
          'layers': [
            {'effect': 'fade'},
          ],
        },
      ],
      'bindings': [
        {
          'trigger': 'item.remove',
          'scope': 'global',
          'program': 'theme.fadeRemove',
        },
      ],
    };
    final theme = PaletteTheme(ThemePalette.fromJson(baseJson)!);
    var done = false;
    await tester.pumpWidget(
      _host(
        reduceMotion: false,
        theme: theme,
        child: Center(
          child: PixelMotionExit(
            key: const ValueKey('exit'),
            onDone: () => done = true,
            child: const SizedBox(width: 100, height: 40),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      tester.getSize(find.byKey(const ValueKey('exit'))).height,
      closeTo(40, 0.5),
    );

    await tester.pump(const Duration(milliseconds: 60));
    final mid = tester.getSize(find.byKey(const ValueKey('exit'))).height;
    expect(mid, greaterThan(0));
    expect(mid, lessThan(40));

    await tester.pumpAndSettle();
    expect(done, isTrue);
  });
}
