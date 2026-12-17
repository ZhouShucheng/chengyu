import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/capabilities/files/app_files.dart';
import 'package:toolbox_app/features/themes/theme_controller.dart';
import 'package:toolbox_app/features/themes/theme_settings_page.dart';
import 'package:toolbox_app/ui/ui.dart';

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

  Future<ThemeController> render(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.select('pixel');
    final draft = controller.newColorPresetDraft(
      name: '像素配色',
      overrides: const ThemeOverrides(
        accent: ThemeColorState(enabled: true, color: Color(0xFFD97757)),
        text: ThemeColorState(enabled: true, color: Color(0xFFD7E9FF)),
        roles: {
          TextColorRole.heading: Color(0xFFFFB74D),
          TextColorRole.icon: Color(0xFF64B5F6),
          TextColorRole.micro: Color(0xFFCE93D8),
        },
      ),
    );
    await controller.saveColorPreset(draft, bindThemeId: 'pixel');

    await tester.pumpWidget(
      ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final theme = controller.themeFor(Brightness.dark);
          return AppThemeScope(
            theme: theme,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildMaterialTheme(theme),
              home: ThemeSettingsPage(theme: controller, files: files),
            ),
          );
        },
      ),
    );
    await tester.pumpAndSettle();
    final edit = find.byKey(const ValueKey('theme-color-preset-edit'));
    await tester.ensureVisible(edit);
    await tester.pumpAndSettle();
    await tester.tap(edit);
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('主题设置页：主题色面板', (tester) async {
    final controller = await render(tester);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/theme_colors_pixel.png'),
    );
    controller.dispose();
  });
}

class _MemoryFiles implements AppFiles, BinaryAppFiles {
  final Map<String, String> files = {};
  final Map<String, List<int>> byteFiles = {};

  @override
  Future<String> supportDir() async => '/tmp/theme-accent';

  @override
  Future<String> downloadsDir() async => '/tmp/theme-accent/downloads';

  @override
  Future<String?> readText(String path) async => files[path];

  @override
  Future<void> writeText(String path, String content) async {
    files[path] = content;
  }

  @override
  Future<void> writeBytes(String path, List<int> content) async {
    byteFiles[path] = content;
  }

  @override
  Future<List<int>?> readBytes(String path) async => byteFiles[path];

  @override
  Future<List<String>> listFiles(String path) async {
    final prefix = '$path/';
    final names = <String>{};
    for (final key in byteFiles.keys) {
      if (!key.startsWith(prefix)) continue;
      final rest = key.substring(prefix.length);
      if (rest.contains('/')) continue;
      names.add(rest);
    }
    return names.toList()..sort();
  }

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
