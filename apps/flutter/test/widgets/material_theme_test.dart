import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/ui/ui.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  const light = DeepseekLightTheme();
  const dark = DeepseekDarkTheme();
  const pixelDark = PixelDarkTheme();

  group('Material 主题映射', () {
    test('浅色主题得到 Brightness.light 与浅色 ColorScheme', () {
      final data = buildMaterialTheme(light);
      expect(data.brightness, Brightness.light);
      expect(data.colorScheme.brightness, Brightness.light);
      expect(data.scaffoldBackgroundColor, light.tokens.colors.page);
      expect(data.colorScheme.primary, light.tokens.colors.accent);
      expect(data.colorScheme.onPrimary, light.tokens.colors.onAccent);
      expect(data.textSelectionTheme.cursorColor, light.tokens.colors.accent);
    });

    test('深色主题得到 Brightness.dark 与深色 ColorScheme', () {
      final data = buildMaterialTheme(dark);
      expect(data.brightness, Brightness.dark);
      expect(data.colorScheme.brightness, Brightness.dark);
      expect(data.scaffoldBackgroundColor, dark.tokens.colors.page);
      expect(data.colorScheme.surface, dark.tokens.colors.panel);
      expect(data.colorScheme.onSurface, dark.tokens.colors.text);
    });

    test('强调色前景在所有内置主题上可读', () {
      for (final theme in builtInThemes) {
        final colors = theme.tokens.colors;
        final ratio = _contrast(colors.onAccent, colors.accent);
        expect(
          ratio,
          greaterThanOrEqualTo(3.0),
          reason: '${theme.name} 的 onAccent 对比度不足',
        );
      }
    });
  });

  group('系统栏', () {
    test('浅色主题用深色状态栏图标与主题底色导航栏', () {
      final style = systemUiOverlayStyleFor(light);
      expect(style.statusBarColor, Colors.transparent);
      expect(style.statusBarIconBrightness, Brightness.dark);
      expect(style.statusBarBrightness, Brightness.light);
      expect(style.systemNavigationBarColor, light.tokens.colors.page);
      expect(style.systemNavigationBarIconBrightness, Brightness.dark);
    });

    test('夜间主题用浅色状态栏图标', () {
      final style = systemUiOverlayStyleFor(pixelDark);
      expect(style.statusBarIconBrightness, Brightness.light);
      expect(style.statusBarBrightness, Brightness.dark);
      expect(style.systemNavigationBarIconBrightness, Brightness.light);
    });
  });

  testWidgets('输入框键盘明暗跟随主题', (tester) async {
    Future<void> pump(AppTheme theme) async {
      await tester.pumpWidget(
        AppThemeScope(
          theme: theme,
          child: MaterialApp(
            home: Scaffold(
              body: PixelTextField(controller: TextEditingController()),
            ),
          ),
        ),
      );
    }

    await pump(dark);
    expect(
      tester.widget<TextField>(find.byType(TextField)).keyboardAppearance,
      Brightness.dark,
    );

    await pump(light);
    expect(
      tester.widget<TextField>(find.byType(TextField)).keyboardAppearance,
      Brightness.light,
    );
  });
}
