import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/capabilities/files/app_files.dart';
import 'package:toolbox_app/features/themes/appearance_panel.dart';
import 'package:toolbox_app/features/themes/theme_ai_prompt.dart';
import 'package:toolbox_app/features/themes/theme_controller.dart';
import 'package:toolbox_app/features/themes/theme_settings_page.dart';
import 'package:toolbox_app/ui/ui.dart';

void main() {
  Future<ThemeController> pumpPage(WidgetTester tester, {Widget? child}) async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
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
          home: child ?? ThemeSettingsPage(theme: controller, files: files),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  Finder inList(String name) =>
      find.descendant(of: find.byType(PixelListRow), matching: find.text(name));

  testWidgets('主题设置页只保留当前主题与操作', (tester) async {
    final controller = await pumpPage(tester);

    expect(find.text('主题设置'), findsOneWidget);
    expect(find.text('新建'), findsOneWidget);
    expect(find.text('导入'), findsOneWidget);
    expect(find.text('导出'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);
    // 筛选标签在切换弹窗里，不在设置页。
    expect(find.text('内置'), findsNothing);
    expect(inList('浅色'), findsNothing);
    controller.dispose();
  });

  testWidgets('切换主题弹窗按内置 / 日间 / 夜间筛选并选中', (tester) async {
    final controller = await pumpPage(tester);

    await tester.tap(find.byType(PixelSelect));
    await tester.pumpAndSettle();
    expect(find.text('切换主题'), findsOneWidget);
    expect(inList('浅色'), findsOneWidget);
    expect(inList('深色'), findsOneWidget);
    expect(inList('像素（深）'), findsOneWidget);
    expect(inList('像素（浅）'), findsOneWidget);

    await tester.tap(find.text('日间'));
    await tester.pumpAndSettle();
    expect(inList('浅色'), findsOneWidget);
    expect(inList('像素（浅）'), findsOneWidget);
    expect(inList('深色'), findsNothing);

    await tester.tap(find.text('夜间'));
    await tester.pumpAndSettle();
    expect(inList('深色'), findsOneWidget);
    expect(inList('浅色'), findsNothing);

    await tester.tap(inList('深色'));
    await tester.pumpAndSettle();
    expect(find.text('切换主题'), findsNothing);
    expect(controller.selectedId, 'dark');
    controller.dispose();
  });

  testWidgets('跟随默认会清除显式选择', (tester) async {
    final controller = await pumpPage(tester);
    await controller.select('pixel-light');
    await tester.pumpAndSettle();

    await tester.tap(find.byType(PixelSelect));
    await tester.pumpAndSettle();
    await tester.tap(find.text('跟随默认'));
    await tester.pumpAndSettle();

    expect(controller.selectedId, isNull);
    expect(controller.currentId, 'light');
    controller.dispose();
  });

  testWidgets('外观页：选择主题后默认模式取消高亮，仍可点击切回', (tester) async {
    final controller = await pumpPage(
      tester,
      child: AppearancePanel(
        theme: ThemeController(files: _MemoryFiles()),
        files: _MemoryFiles(),
      ),
    );
    // 上面创建的临时 controller 不是被面板使用的实例，重新建一份更可靠。
    controller.dispose();

    final files = _MemoryFiles();
    final theme = ThemeController(files: files);
    await theme.init();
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
          home: AppearancePanel(theme: theme, files: files),
        ),
      ),
    );
    await tester.pumpAndSettle();

    PixelSegmented modeSegmented() =>
        tester.widget<PixelSegmented>(find.byType(PixelSegmented).first);
    expect(modeSegmented().selected, AppThemeMode.system.index);

    // 点击「未启用」打开切换弹窗并选择深色。
    await tester.tap(find.byType(PixelSelect));
    await tester.pumpAndSettle();
    await tester.tap(inList('深色'));
    await tester.pumpAndSettle();

    expect(theme.selectedId, 'dark');
    expect(modeSegmented().selected, -1);

    // 点「日间」应清除显式选择并重新高亮。
    await tester.tap(find.text('日间'));
    await tester.pumpAndSettle();
    expect(theme.selectedId, isNull);
    expect(modeSegmented().selected, AppThemeMode.day.index);
    theme.dispose();
  });
  testWidgets('主题色默认关闭，开启后可在浮层里选预设并恢复默认', (tester) async {
    final controller = await pumpPage(tester);

    expect(find.text('主题色'), findsOneWidget);
    final toggle = find.text('强调色');
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    expect(find.text('预设'), findsNothing);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(controller.accentStateFor('light').enabled, isTrue);
    expect(find.text('预设'), findsNothing);

    await tester.tap(find.widgetWithText(PixelButton, '选择').first);
    await tester.pumpAndSettle();
    expect(find.text('预设'), findsOneWidget);
    expect(find.text('珊瑚'), findsOneWidget);

    await tester.tap(find.text('珊瑚'));
    await tester.pumpAndSettle();
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFFD97757);

    await tester.tap(find.text('恢复默认'));
    await tester.pumpAndSettle();
    expect(controller.accentStateFor('light').enabled, isFalse);
    expect(find.text('预设'), findsNothing);

    controller.dispose();
  });

  testWidgets('字体色默认关闭，开启后可在浮层里选高对比并恢复默认', (tester) async {
    final controller = await pumpPage(tester);

    expect(find.text('字体色'), findsOneWidget);
    final toggle = find.text('字体色');
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(controller.textStateFor('light').enabled, isTrue);
    expect(find.text('高对比'), findsNothing);

    await tester.tap(find.widgetWithText(PixelButton, '选择').first);
    await tester.pumpAndSettle();
    expect(find.text('高对比'), findsOneWidget);
    expect(find.text('柔和'), findsOneWidget);

    await tester.tap(find.text('高对比'));
    await tester.pumpAndSettle();
    expect(controller.current.tokens.colors.text.toARGB32(), 0xFF000000);

    await tester.tap(find.text('恢复默认'));
    await tester.pumpAndSettle();
    expect(controller.textStateFor('light').enabled, isFalse);

    controller.dispose();
  });

  testWidgets('字体色低对比度时在浮层里自动调整到可读', (tester) async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.select('light');
    await controller.setTextColor('light', const Color(0xFFFFFFFF));

    await tester.pumpWidget(
      ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final theme = controller.themeFor(Brightness.light);
          return AppThemeScope(
            theme: theme,
            child: MaterialApp(
              theme: buildMaterialTheme(theme),
              home: ThemeSettingsPage(theme: controller, files: files),
            ),
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(PixelButton, '选择').first);
    await tester.pumpAndSettle();
    expect(find.text('与背景对比度偏低'), findsOneWidget);

    await tester.ensureVisible(find.text('自动调整到可读'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自动调整到可读'));
    await tester.pumpAndSettle();

    expect(
      controller.textStateFor('light').color!.toARGB32(),
      isNot(0xFFFFFFFF),
    );
    expect(controller.current.tokens.colors.text.toARGB32(), isNot(0xFFFFFFFF));
    expect(find.text('与背景对比度偏低'), findsNothing);

    controller.dispose();
  });

  testWidgets('分级颜色只改对应级别', (tester) async {
    final controller = await pumpPage(tester);
    await tester.ensureVisible(find.text('字体色'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('字体色'));
    await tester.pumpAndSettle();

    final label = find.text('区块标题').first;
    await tester.ensureVisible(label);
    await tester.pumpAndSettle();
    final row = find.ancestor(of: label, matching: find.byType(Row)).first;
    await tester.tap(
      find.descendant(
        of: row,
        matching: find.widgetWithText(PixelButton, '选择'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '#B71C1C');
    await tester.pump();

    final tokens = controller.themeFor(Brightness.light).tokens;
    expect(tokens.type.heading.color?.toARGB32(), 0xFFB71C1C);
    expect(tokens.type.body.color?.toARGB32(), 0xFF1B1C1E);

    await tester.tap(find.byKey(const ValueKey('color-popover-close')));
    await tester.pumpAndSettle();
    controller.dispose();
  });

  testWidgets('新建主题弹窗的问 AI 按钮复制主题提示词', (tester) async {
    String? copied;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    final controller = await pumpPage(tester);
    await tester.tap(find.text('新建'));
    await tester.pumpAndSettle();
    expect(find.text('新建主题'), findsOneWidget);
    expect(find.text('问 AI'), findsOneWidget);

    await tester.tap(find.text('问 AI'));
    await tester.pumpAndSettle();

    expect(copied, buildThemeAiPrompt());
    expect(find.text('新建主题'), findsNothing);
    expect(find.textContaining('已复制主题提示词'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('切换主题后显示各自的主题色状态', (tester) async {
    final controller = await pumpPage(tester);
    await controller.setAccentColor('light', const Color(0xFFD97757));
    await controller.setTextColor('light', const Color(0xFF1B1C1E));
    await controller.select('dark');
    await tester.pumpAndSettle();

    expect(find.text('作用于「深色」'), findsOneWidget);
    expect(find.text('预设'), findsNothing);
    expect(controller.accentStateFor('light').enabled, isTrue);
    expect(controller.accentStateFor('dark').enabled, isFalse);
    expect(controller.textStateFor('light').enabled, isTrue);
    expect(controller.textStateFor('dark').enabled, isFalse);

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
