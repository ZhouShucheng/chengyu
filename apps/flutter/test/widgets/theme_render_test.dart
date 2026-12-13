import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/app/app_shell.dart';
import 'package:toolbox_app/core/theme/app_theme.dart';
import 'package:toolbox_app/core/theme/themes/builtins.dart';
import 'package:toolbox_app/core/theme/themes/pixel_dark.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final pixel = FontLoader(const PixelDarkTheme().tokens.type.family)
      ..addFont(
        rootBundle.load('assets/fonts/fusion-pixel-12px-proportional-sc.ttf'),
      );
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await Future.wait([pixel.load(), icons.load()]);
  });

  testWidgets('内置主题都能渲染四个 tab', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final theme in builtInThemes) {
      for (var tab = 0; tab < 4; tab += 1) {
        await tester.pumpWidget(
          AppThemeScope(
            theme: theme,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(
                useMaterial3: true,
                fontFamily: theme.tokens.type.family,
                scaffoldBackgroundColor: theme.tokens.colors.page,
                splashFactory: NoSplash.splashFactory,
              ),
              home: AppShell(initialIndex: tab),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: '${theme.id} tab $tab 渲染失败',
        );
      }
    }
  });
}
