import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  testWidgets('轻提示退场按 surface.close 程序与独立时长播放', (tester) async {
    final baseJson = Map<String, Object?>.from(
      (defaultTheme as PaletteTheme).palette.toJson(),
    );
    baseJson['motionProfile'] = {
      'programs': [
        {
          'id': 'theme.open',
          'name': '出现',
          'duration': 40,
          'curve': 'linear',
          'layers': [
            {'effect': 'fade'},
          ],
        },
        {
          'id': 'theme.close',
          'name': '退场',
          'duration': 160,
          'curve': 'linear',
          'layers': [
            {'effect': 'slideFade'},
          ],
        },
      ],
      'bindings': [
        {
          'trigger': 'surface.open',
          'scope': 'global',
          'match': {'surface': 'toast'},
          'program': 'theme.open',
        },
        {
          'trigger': 'surface.close',
          'scope': 'global',
          'match': {'surface': 'toast'},
          'program': 'theme.close',
        },
      ],
    };
    final theme = PaletteTheme(ThemePalette.fromJson(baseJson)!);
    late BuildContext hostContext;
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: false,
        child: AppThemeScope(
          theme: theme,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  hostContext = context;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        ),
      ),
    );
    showPixelToast(
      hostContext,
      '退场测试',
      animation: const PixelToastAnimation(
        holdDuration: Duration(milliseconds: 100),
      ),
    );
    await tester.pump();
    expect(find.byType(PixelToast), findsOneWidget);

    // 停留 100ms 后开始退场（160ms）；退场过程中保持可见。
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(PixelToast), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.byType(PixelToast), findsNothing);
  });
}
