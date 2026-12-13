import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/app/app_shell.dart';
import 'package:toolbox_app/capabilities/files/app_files.dart';
import 'package:toolbox_app/features/themes/theme_controller.dart';
import 'package:toolbox_app/features/themes/theme_picker_dialog.dart';
import 'package:toolbox_app/features/themes/theme_settings_page.dart';
import 'package:toolbox_app/ui/ui.dart';

/// 新增的浅色 / 深色主题视觉基线（仿 DeepSeek 配色）。
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final pixel = FontLoader(const PixelDarkTheme().tokens.type.family)
      ..addFont(
        rootBundle.load('assets/fonts/fusion-pixel-12px-proportional-sc.ttf'),
      );
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    // 浅色 / 深色使用系统无衬线字体；golden 环境加载一份本机 CJK 字体代替。
    final sansFile = File('/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc');
    final sans = FontLoader('sans-serif');
    if (sansFile.existsSync()) {
      sans.addFont(
        sansFile.readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
      );
    }
    await Future.wait([pixel.load(), icons.load(), sans.load()]);
  });

  Future<void> render(WidgetTester tester, AppTheme theme, String name) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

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
          home: const AppShell(initialIndex: 0),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(AppShell),
      matchesGoldenFile('goldens/$name.png'),
    );
  }

  testWidgets('浅色主题', (tester) async {
    await render(
      tester,
      const PaletteTheme(deepseekLightPalette),
      'theme_light',
    );
  });

  testWidgets('深色主题', (tester) async {
    await render(tester, const PaletteTheme(deepseekDarkPalette), 'theme_dark');
  });

  testWidgets('切换主题弹窗（浅色）', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = ThemeController(files: _MemoryFiles());
    await controller.init();
    const theme = PaletteTheme(deepseekLightPalette);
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
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: PixelButton(
                  label: '切换主题',
                  onTap: () => showThemePicker(context, controller),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('切换主题'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/theme_picker.png'),
    );
    controller.dispose();
  });

  testWidgets('主题设置页（浅色）', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final controller = ThemeController(files: _MemoryFiles());
    await controller.init();
    const theme = PaletteTheme(deepseekLightPalette);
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
          home: ThemeSettingsPage(theme: controller, files: _MemoryFiles()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(ThemeSettingsPage),
      matchesGoldenFile('goldens/theme_settings.png'),
    );
    controller.dispose();
  });
}

class _MemoryFiles implements AppFiles {
  final Map<String, String> files = {};

  @override
  Future<String> supportDir() async => '/tmp/themes';

  @override
  Future<String> downloadsDir() async => '/tmp/themes/downloads';

  @override
  Future<String?> readText(String path) async => files[path];

  @override
  Future<void> writeText(String path, String content) async {
    files[path] = content;
  }

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {}

  @override
  Future<List<int>?> pickFile() async => null;

  @override
  Future<String> saveToDownloads(String sourcePath, String fileName) async =>
      sourcePath;

  @override
  Future<void> deleteFile(String path) async {}

  @override
  Future<int?> fileSize(String path) async => null;

  @override
  Future<List<String>> listSubdirs(String path) async => const [];

  @override
  Future<void> deleteDir(String path) async {}

  @override
  Future<void> createZip(String zipPath, Map<String, String> entries) async {}
}
