import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/features/themes/appearance_panel.dart';
import 'package:chengyu_app/features/themes/theme_ai_prompt.dart';
import 'package:chengyu_app/features/themes/theme_controller.dart';
import 'package:chengyu_app/features/themes/theme_settings_page.dart';
import 'package:chengyu_app/ui/ui.dart';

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

  Finder inList(String name) => find.descendant(
    of: find.byType(Dialog),
    matching: find.descendant(
      of: find.byType(PixelListRow),
      matching: find.text(name),
    ),
  );

  Future<void> tapKey(WidgetTester tester, String key) async {
    final finder = find.byKey(ValueKey(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder dialogText(String label) =>
      find.descendant(of: find.byType(Dialog), matching: find.text(label));

  Future<void> requestBack(WidgetTester tester) async {
    await tester.state<NavigatorState>(find.byType(Navigator)).maybePop();
    await tester.pumpAndSettle();
  }

  Future<ThemeController> pumpPushedPage(WidgetTester tester) async {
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
          home: Builder(
            builder: (context) => Center(
              child: TextButton(
                key: const ValueKey('open-theme-settings'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        ThemeSettingsPage(theme: controller, files: files),
                  ),
                ),
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('open-theme-settings')));
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('主题设置页显示跟随系统模式的日间 / 夜间与当前主题及操作', (tester) async {
    final controller = await pumpPage(tester);

    expect(find.text('主题设置'), findsOneWidget);
    expect(find.text('跟随系统模式'), findsNothing);
    expect(find.text('日间主题'), findsOneWidget);
    expect(find.text('夜间主题'), findsOneWidget);
    expect(find.text('当前主题'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('theme-day-theme-row')),
        matching: find.text('浅色'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('theme-night-theme-row')),
        matching: find.text('深色'),
      ),
      findsOneWidget,
    );
    expect(find.text('新建'), findsOneWidget);
    expect(find.text('导入'), findsOneWidget);
    expect(find.text('导出'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);
    // 筛选标签在切换弹窗里，不在设置页。
    expect(find.text('内置'), findsNothing);
    controller.dispose();
  });

  testWidgets('日间 / 夜间主题可选择并更新当前默认解析', (tester) async {
    final controller = await pumpPage(tester);

    await tester.tap(find.byKey(const ValueKey('theme-day-theme-row')));
    await tester.pumpAndSettle();
    expect(find.text('选择日间主题'), findsOneWidget);
    expect(find.text('跟随默认'), findsNothing);
    await tester.tap(inList('像素（浅）'));
    await tester.pumpAndSettle();
    expect(controller.dayThemeId, 'pixel-light');
    expect(controller.themeFor(Brightness.light).id, 'pixel-light');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('theme-day-theme-row')),
        matching: find.text('像素（浅）'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('theme-night-theme-row')));
    await tester.pumpAndSettle();
    expect(find.text('选择夜间主题'), findsOneWidget);
    expect(find.text('跟随默认'), findsNothing);
    await tester.tap(inList('浅色'));
    await tester.pumpAndSettle();
    expect(controller.nightThemeId, 'light');
    expect(controller.themeFor(Brightness.dark).id, 'light');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('theme-night-theme-row')),
        matching: find.text('浅色'),
      ),
      findsOneWidget,
    );
    controller.dispose();
  });

  testWidgets('内置主题不能删除，不弹删除确认', (tester) async {
    final controller = await pumpPage(tester);
    expect(controller.currentId, 'light');

    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('内置主题不能删除'), findsOneWidget);
    expect(find.text('删除主题'), findsNothing);
    final actions = tester.getRect(
      find.byKey(const ValueKey('theme-actions-row')),
    );
    final toast = tester.getRect(find.byType(PixelToast));
    expect(toast.top, greaterThanOrEqualTo(actions.bottom));
    expect(toast.center.dx, closeTo(actions.center.dx, 1.0));
    expect(controller.themes.any((theme) => theme.id == 'light'), isTrue);
    controller.dispose();
  });

  testWidgets('删除自定义主题需要二次确认，确认后才移除', (tester) async {
    final controller = await pumpPage(tester);
    final installed = await controller.installJson(jsonEncode(_paletteJson));
    expect(installed.success, isTrue);
    await tester.pumpAndSettle();
    expect(controller.currentId, 'test-theme');

    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('删除主题'), findsOneWidget);
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('取消')),
    );
    await tester.pumpAndSettle();
    expect(find.text('删除主题'), findsNothing);
    expect(controller.themes.any((theme) => theme.id == 'test-theme'), isTrue);

    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('删除主题'), findsOneWidget);
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('删除')),
    );
    await tester.pumpAndSettle();
    expect(controller.themes.any((theme) => theme.id == 'test-theme'), isFalse);
    expect(controller.currentId, 'light');
    expect(find.textContaining('已删除「测试主题」'), findsOneWidget);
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
  testWidgets('主题默认只读展示主题内置配色，不提供编辑控件', (tester) async {
    final controller = await pumpPage(tester);

    expect(find.text('主题色'), findsOneWidget);
    expect(find.text('作用于「浅色」'), findsOneWidget);
    expect(find.text('内置预设 · 只读'), findsOneWidget);
    expect(find.text('#4D6BFE'), findsOneWidget);
    expect(find.text('#1B1C1E'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('theme-color-accent-enabled')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('theme-color-text-enabled')),
      findsNothing,
    );
    expect(find.widgetWithText(PixelButton, '选择'), findsNothing);
    expect(find.byKey(const ValueKey('theme-color-preset-edit')), findsNothing);
    expect(find.text('预览'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('自定义草稿可选用强调色快捷项与字体色高对比并保存', (tester) async {
    final controller = await pumpPage(tester);

    await tapKey(tester, 'theme-color-preset-create');
    await tester.enterText(find.byType(TextField), '快捷配色');
    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();
    expect(find.text('正在编辑「快捷配色」'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('theme-color-accent-enabled')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('theme-color-text-enabled')),
      findsOneWidget,
    );

    await tapKey(tester, 'theme-color-accent-select');
    final accentPopover = find.byKey(const ValueKey('color-popover'));
    expect(
      find.descendant(of: accentPopover, matching: find.text('珊瑚')),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(of: accentPopover, matching: find.text('珊瑚')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('color-popover-close')));
    await tester.pumpAndSettle();
    expect(find.text('#D97757'), findsWidgets);

    await tapKey(tester, 'theme-color-text-select');
    final textPopover = find.byKey(const ValueKey('color-popover'));
    expect(
      find.descendant(of: textPopover, matching: find.text('高对比')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: textPopover, matching: find.text('柔和')),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(of: textPopover, matching: find.text('高对比')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('color-popover-close')));
    await tester.pumpAndSettle();

    await tapKey(tester, 'theme-color-preset-save');
    expect(controller.customColorPresets.single.name, '快捷配色');
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFFD97757);
    expect(controller.current.tokens.colors.text.toARGB32(), 0xFF000000);
    controller.dispose();
  });

  testWidgets('自定义草稿字体色低对比度时在浮层里自动调整到可读', (tester) async {
    final controller = await pumpPage(tester);
    final preset = controller.newColorPresetDraft(
      name: '白字配色',
      overrides: const ThemeOverrides(
        text: ThemeColorState(enabled: true, color: Color(0xFFFFFFFF)),
      ),
    );
    expect(
      await controller.saveColorPreset(preset, bindThemeId: 'light'),
      isTrue,
    );
    await tester.pumpAndSettle();

    await tapKey(tester, 'theme-color-preset-edit');
    await tapKey(tester, 'theme-color-text-select');
    expect(find.text('与背景对比度偏低'), findsOneWidget);

    await tester.ensureVisible(find.text('自动调整到可读'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自动调整到可读'));
    await tester.pumpAndSettle();
    expect(find.text('与背景对比度偏低'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('color-popover-close')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'theme-color-preset-save');
    expect(
      controller.effectiveColorOverridesFor('light').text.color?.toARGB32(),
      isNot(0xFFFFFFFF),
    );
    expect(controller.current.tokens.colors.text.toARGB32(), isNot(0xFFFFFFFF));
    controller.dispose();
  });

  testWidgets('自定义草稿的分级颜色只改对应级别', (tester) async {
    final controller = await pumpPage(tester);

    await tapKey(tester, 'theme-color-preset-create');
    await tester.enterText(find.byType(TextField), '分级配色');
    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();

    await tapKey(tester, 'theme-color-role-heading-select');
    await tester.enterText(find.byType(TextField), '#B71C1C');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('color-popover-close')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'theme-color-preset-save');

    final tokens = controller.themeFor(Brightness.light).tokens;
    expect(tokens.type.heading.color?.toARGB32(), 0xFFB71C1C);
    expect(tokens.type.body.color?.toARGB32(), 0xFF1B1C1E);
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

  testWidgets('切换主题后显示各自绑定的主题色预设状态', (tester) async {
    final controller = await pumpPage(tester);
    final draft = controller.newColorPresetDraft(
      name: '浅色配色',
      overrides: const ThemeOverrides(
        accent: ThemeColorState(enabled: true, color: Color(0xFFD97757)),
      ),
    );
    expect(
      await controller.saveColorPreset(draft, bindThemeId: 'light'),
      isTrue,
    );
    await tester.pumpAndSettle();
    expect(find.text('#D97757'), findsOneWidget);
    expect(find.text('作用于「浅色」'), findsOneWidget);

    await controller.select('dark');
    await tester.pumpAndSettle();
    expect(find.text('作用于「深色」'), findsOneWidget);
    expect(controller.selectedColorPresetIdFor('light'), draft.id);
    expect(controller.selectedColorPresetIdFor('dark'), 'theme');
    expect(controller.selectedColorPresetFor('dark'), isNull);
    expect(find.text('#5B7BFF'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('主题色预设：主题默认与三套组合内置按主题绑定并切换恢复', (tester) async {
    final controller = await pumpPage(tester);
    expect(
      find.byKey(const ValueKey('theme-color-preset-theme')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('theme-color-preset-builtin-color-warm')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('theme-color-preset-builtin-color-teal')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('theme-color-preset-builtin-color-violet')),
      findsOneWidget,
    );
    expect(find.text('暖霞'), findsOneWidget);
    expect(find.text('青岚'), findsOneWidget);
    expect(find.text('暮紫'), findsOneWidget);
    expect(find.text('晴空'), findsNothing);

    await tapKey(tester, 'theme-color-preset-builtin-color-teal');
    expect(controller.selectedColorPresetIdFor('light'), 'builtin-color-teal');
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFF0EA5A5);
    expect(controller.current.tokens.colors.text.toARGB32(), 0xFF0B3B36);
    expect(find.text('内置预设 · 只读'), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-color-preset-edit')), findsNothing);
    expect(find.text('预览'), findsOneWidget);

    await controller.select('dark');
    await tester.pumpAndSettle();
    expect(controller.selectedColorPresetIdFor('dark'), 'theme');
    expect(controller.followsThemeColorPreset('dark'), isTrue);
    expect(find.text('作用于「深色」'), findsOneWidget);
    expect(find.text('内置预设 · 只读'), findsOneWidget);
    expect(find.text('#5B7BFF'), findsOneWidget);

    await tapKey(tester, 'theme-color-preset-builtin-color-violet');
    expect(controller.selectedColorPresetIdFor('dark'), 'builtin-color-violet');
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFF8B5CF6);
    expect(controller.current.tokens.colors.text.toARGB32(), 0xFFE6D9FF);

    await controller.select('light');
    await tester.pumpAndSettle();
    expect(controller.selectedColorPresetIdFor('light'), 'builtin-color-teal');
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFF0EA5A5);
    expect(controller.current.tokens.colors.text.toARGB32(), 0xFF0B3B36);

    await tapKey(tester, 'theme-color-preset-theme');
    expect(controller.followsThemeColorPreset('light'), isTrue);
    expect(controller.selectedColorPresetIdFor('dark'), 'builtin-color-violet');
    expect(controller.current.tokens.colors.text.toARGB32(), 0xFF1B1C1E);
    expect(find.text('内置预设 · 只读'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('主题色预设：新建草稿取消与退出页面确认保存', (tester) async {
    final controller = await pumpPushedPage(tester);

    Future<void> createDraft(String name) async {
      await tapKey(tester, 'theme-color-preset-create');
      await tester.enterText(find.byType(TextField), name);
      await tester.tap(find.text('创建'));
      await tester.pumpAndSettle();
      expect(find.text('正在编辑「$name」'), findsOneWidget);
    }

    // 新建草稿点取消：继续编辑 / 不保存。
    await createDraft('取消草稿');
    await tapKey(tester, 'theme-color-preset-cancel');
    expect(find.text('保存预设？'), findsOneWidget);
    expect(find.text('新建的预设尚未保存。'), findsOneWidget);
    await tester.tap(dialogText('继续编辑'));
    await tester.pumpAndSettle();
    expect(find.text('正在编辑「取消草稿」'), findsOneWidget);
    await tapKey(tester, 'theme-color-preset-cancel');
    await tester.tap(dialogText('不保存'));
    await tester.pumpAndSettle();
    expect(controller.customColorPresets, isEmpty);
    expect(controller.followsThemeColorPreset('light'), isTrue);
    expect(find.text('正在编辑「取消草稿」'), findsNothing);

    // 新建草稿点取消：选择保存后落盘并退出编辑。
    await createDraft('取消保存');
    await tapKey(tester, 'theme-color-preset-cancel');
    await tester.tap(dialogText('保存'));
    await tester.pumpAndSettle();
    expect(controller.customColorPresets.single.name, '取消保存');
    expect(find.text('正在编辑「取消保存」'), findsNothing);
    expect(
      controller.selectedColorPresetIdFor('light'),
      controller.customColorPresets.single.id,
    );

    // 新建草稿直接退出页面：继续编辑留在当前页，保存后返回上一页。
    await createDraft('退出保存');
    await requestBack(tester);
    expect(find.text('保存预设？'), findsOneWidget);
    expect(find.text('新建的预设尚未保存。'), findsOneWidget);
    await tester.tap(dialogText('继续编辑'));
    await tester.pumpAndSettle();
    expect(find.text('正在编辑「退出保存」'), findsOneWidget);

    await requestBack(tester);
    await tester.tap(dialogText('保存'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('open-theme-settings')), findsOneWidget);
    expect(controller.customColorPresets, hasLength(2));
    expect(
      controller.customColorPresets.map((preset) => preset.name),
      containsAll(['取消保存', '退出保存']),
    );

    // 再次进入页面：新建草稿退出时选择不保存，不新增预设。
    await tester.tap(find.byKey(const ValueKey('open-theme-settings')));
    await tester.pumpAndSettle();
    await createDraft('退出不保存');
    await requestBack(tester);
    await tester.tap(dialogText('不保存'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('open-theme-settings')), findsOneWidget);
    expect(controller.customColorPresets, hasLength(2));
    controller.dispose();
  });

  testWidgets('主题色预设：编辑已有预设未修改直接取消，修改后取消确认保存', (tester) async {
    final controller = await pumpPage(tester);

    await tapKey(tester, 'theme-color-preset-create');
    await tester.enterText(find.byType(TextField), '编辑测试');
    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'theme-color-preset-save');
    expect(controller.customColorPresets.single.name, '编辑测试');

    // 未修改：取消直接退出，不弹确认。
    await tapKey(tester, 'theme-color-preset-edit');
    expect(find.text('正在编辑「编辑测试」'), findsOneWidget);
    await tapKey(tester, 'theme-color-preset-cancel');
    expect(find.text('保存预设？'), findsNothing);
    expect(find.text('正在编辑「编辑测试」'), findsNothing);

    // 修改后取消：继续编辑保留草稿；取消时选择保存。
    await tapKey(tester, 'theme-color-preset-edit');
    await tapKey(tester, 'theme-color-preset-rename');
    await tester.enterText(find.byType(TextField), '编辑改名');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'theme-color-preset-cancel');
    expect(find.text('保存预设？'), findsOneWidget);
    expect(find.text('修改尚未保存。'), findsOneWidget);
    await tester.tap(dialogText('继续编辑'));
    await tester.pumpAndSettle();
    expect(find.text('正在编辑「编辑改名」'), findsOneWidget);
    expect(controller.customColorPresets.single.name, '编辑测试');

    await tapKey(tester, 'theme-color-preset-cancel');
    await tester.tap(dialogText('保存'));
    await tester.pumpAndSettle();
    expect(find.text('正在编辑「编辑改名」'), findsNothing);
    expect(controller.customColorPresets.single.name, '编辑改名');
    controller.dispose();
  });

  testWidgets('主题色预设：编辑已有预设修改后退出页面确认保存', (tester) async {
    final controller = await pumpPushedPage(tester);

    await tapKey(tester, 'theme-color-preset-create');
    await tester.enterText(find.byType(TextField), '页面编辑');
    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();
    await tapKey(tester, 'theme-color-preset-save');

    await tapKey(tester, 'theme-color-preset-edit');
    await tapKey(tester, 'theme-color-preset-rename');
    await tester.enterText(find.byType(TextField), '页面改名');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    await requestBack(tester);
    expect(find.text('保存预设？'), findsOneWidget);
    expect(find.text('修改尚未保存。'), findsOneWidget);
    await tester.tap(dialogText('继续编辑'));
    await tester.pumpAndSettle();
    expect(find.text('正在编辑「页面改名」'), findsOneWidget);

    await requestBack(tester);
    await tester.tap(dialogText('保存'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('open-theme-settings')), findsOneWidget);
    expect(controller.customColorPresets.single.name, '页面改名');
    controller.dispose();
  });

  testWidgets('主题色预设：新建自定义草稿、保存、编辑取消、重命名与删除', (tester) async {
    final controller = await pumpPage(tester);

    await tapKey(tester, 'theme-color-preset-create');
    expect(find.text('新建主题色预设'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '主题默认');
    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();
    expect(find.text('「主题默认」是内置预设名称'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '青岚');
    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();
    expect(find.text('「青岚」是内置预设名称'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '我的配色');
    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();

    expect(find.text('正在编辑「我的配色」'), findsOneWidget);
    expect(controller.customColorPresets, isEmpty);
    expect(controller.followsThemeColorPreset('light'), isTrue);
    expect(
      find.byKey(const ValueKey('theme-color-accent-enabled')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('theme-color-text-enabled')),
      findsOneWidget,
    );

    await tapKey(tester, 'theme-color-accent-select');
    final popover = find.byKey(const ValueKey('color-popover'));
    await tester.tap(find.descendant(of: popover, matching: find.text('珊瑚')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('color-popover-close')));
    await tester.pumpAndSettle();

    // 草稿只改预览，不落盘也不影响当前主题。
    expect(controller.customColorPresets, isEmpty);
    expect(controller.followsThemeColorPreset('light'), isTrue);
    expect(
      controller.current.tokens.colors.accent.toARGB32(),
      isNot(0xFFD97757),
    );

    await tapKey(tester, 'theme-color-preset-save');
    expect(controller.customColorPresets.single.name, '我的配色');
    expect(
      controller.selectedColorPresetIdFor('light'),
      controller.customColorPresets.single.id,
    );
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFFD97757);
    expect(controller.current.tokens.colors.text.toARGB32(), 0xFF1B1C1E);
    expect(
      find.byKey(const ValueKey('theme-color-preset-edit')),
      findsOneWidget,
    );

    // 编辑后取消：确认保存；继续编辑保留草稿，不保存才丢弃，已保存预设不变。
    await tapKey(tester, 'theme-color-preset-edit');
    expect(find.text('正在编辑「我的配色」'), findsOneWidget);
    await tapKey(tester, 'theme-color-accent-enabled');
    await tapKey(tester, 'theme-color-preset-cancel');
    expect(find.text('保存预设？'), findsOneWidget);
    expect(find.text('修改尚未保存。'), findsOneWidget);
    await tester.tap(dialogText('继续编辑'));
    await tester.pumpAndSettle();
    expect(find.text('正在编辑「我的配色」'), findsOneWidget);
    await tapKey(tester, 'theme-color-preset-cancel');
    await tester.tap(dialogText('不保存'));
    await tester.pumpAndSettle();
    expect(find.text('正在编辑「我的配色」'), findsNothing);
    expect(controller.customColorPresets.single.name, '我的配色');
    expect(
      controller.effectiveColorOverridesFor('light').accent.enabled,
      isTrue,
    );
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFFD97757);

    // 编辑改名并保存。
    await tapKey(tester, 'theme-color-preset-edit');
    await tapKey(tester, 'theme-color-preset-rename');
    await tester.enterText(find.byType(TextField), '改名配色');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('正在编辑「改名配色」'), findsOneWidget);
    await tapKey(tester, 'theme-color-preset-save');
    expect(controller.customColorPresets.single.name, '改名配色');
    expect(
      controller.selectedColorPresetIdFor('light'),
      controller.customColorPresets.single.id,
    );

    // 删除自定义预设后回落主题默认并恢复主题原色。
    await tapKey(tester, 'theme-color-preset-edit');
    await tapKey(tester, 'theme-color-preset-delete');
    expect(find.text('删除主题色预设'), findsOneWidget);
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('删除')),
    );
    await tester.pumpAndSettle();
    expect(controller.customColorPresets, isEmpty);
    expect(controller.followsThemeColorPreset('light'), isTrue);
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFF4D6BFE);
    expect(find.byKey(const ValueKey('theme-color-preset-edit')), findsNothing);
    controller.dispose();
  });
}

const _paletteJson = {
  'version': 1,
  'format': 'chengyu-theme',
  'id': 'test-theme',
  'name': '测试主题',
  'mode': '夜间',
  'colors': {
    'page': '#000000',
    'pageDot': '#111111',
    'panel': '#161616',
    'panelDot': '#1C1C1C',
    'sunk': '#0A0A0A',
    'sunkDot': '#121212',
    'frame': '#777777',
    'shade': '#222222',
    'accent': '#00FFAA',
    'accentDark': '#00DD99',
    'success': '#00FF00',
    'danger': '#FF5555',
    'text': '#EEEEEE',
    'muted': '#999999',
    'label': '#CCCCCC',
    'field': '#202020',
    'fieldDot': '#262626',
    'focus': '#00FFFF',
  },
};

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
