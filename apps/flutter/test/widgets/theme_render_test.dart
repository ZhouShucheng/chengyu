import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/app/app_shell.dart';
import 'package:chengyu_app/ui/ui.dart';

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

  testWidgets('内置主题都能渲染首页编辑、解析模块、占位页与侧边栏', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final theme in builtInThemes) {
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
            home: const AppShell(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '${theme.id} 首页渲染失败');

      await tester.tap(find.byKey(const ValueKey('open-menu')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '${theme.id} 侧边栏渲染失败');
      await tester.tap(find.byKey(const ValueKey('open-menu')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('top-tab-2')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '${theme.id} 解析模块渲染失败');

      await tester.tap(find.byKey(const ValueKey('top-tab-0')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '${theme.id} 占位页渲染失败');

      await tester.tap(find.byKey(const ValueKey('top-tab-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('home-edit-toggle')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '${theme.id} 首页编辑态渲染失败');
    }
  });
}
