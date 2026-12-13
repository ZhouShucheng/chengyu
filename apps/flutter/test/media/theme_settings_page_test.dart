import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/capabilities/files/app_files.dart';
import 'package:toolbox_app/features/themes/theme_controller.dart';
import 'package:toolbox_app/features/themes/theme_settings_page.dart';
import 'package:toolbox_app/ui/ui.dart';

void main() {
  Future<ThemeController> build(WidgetTester tester) async {
    final controller = ThemeController(files: _MemoryFiles());
    await controller.init();
    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: MaterialApp(
          theme: ThemeData(
            useMaterial3: true,
            fontFamily: defaultTheme.tokens.type.family,
            scaffoldBackgroundColor: defaultTheme.tokens.colors.page,
            splashFactory: NoSplash.splashFactory,
          ),
          home: ThemeSettingsPage(theme: controller, files: _MemoryFiles()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  Finder inList(String name) =>
      find.descendant(of: find.byType(PixelListRow), matching: find.text(name));

  testWidgets('主题设置页默认展示内置主题', (tester) async {
    final controller = await build(tester);

    expect(find.text('主题设置'), findsOneWidget);
    expect(find.text('内置'), findsOneWidget);
    expect(find.text('自定义'), findsOneWidget);
    expect(find.text('日间'), findsWidgets);
    expect(find.text('夜间'), findsWidgets);
    expect(inList('浅色'), findsOneWidget);
    expect(inList('深色'), findsOneWidget);
    expect(inList('像素（深）'), findsOneWidget);
    expect(inList('像素（浅）'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('日间 / 夜间 / 自定义筛选', (tester) async {
    final controller = await build(tester);

    await tester.tap(find.text('日间').first);
    await tester.pumpAndSettle();
    expect(inList('浅色'), findsOneWidget);
    expect(inList('像素（浅）'), findsOneWidget);
    expect(inList('深色'), findsNothing);

    await tester.tap(find.text('夜间').first);
    await tester.pumpAndSettle();
    expect(inList('深色'), findsOneWidget);
    expect(inList('像素（深）'), findsOneWidget);
    expect(inList('浅色'), findsNothing);

    await tester.tap(find.text('自定义').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('还没有自定义主题'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('点击主题行切换当前主题', (tester) async {
    final controller = await build(tester);
    expect(controller.currentId, 'light');

    await tester.tap(inList('深色'));
    await tester.pumpAndSettle();
    expect(controller.currentId, 'dark');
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
