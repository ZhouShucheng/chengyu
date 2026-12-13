import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/core/theme/app_theme.dart';
import 'package:toolbox_app/core/theme/themes/registry.dart';
import 'package:toolbox_app/core/widgets/app_slots.dart';
import 'package:toolbox_app/core/widgets/pixel_controls.dart';
import 'package:toolbox_app/core/widgets/pixel_dialog.dart';
import 'package:toolbox_app/core/widgets/pixel_layout.dart';

void main() {
  group('令牌化护栏', () {
    final roots = [Directory('lib/features'), Directory('lib/core/widgets')];
    final files = roots
        .expand((root) => root.listSync(recursive: true))
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .toList(growable: false);

    test('页面与组件没有写死颜色', () {
      final offenders = <String>[];
      for (final file in files) {
        final source = file.readAsStringSync();
        if (source.contains('Color(0x')) {
          offenders.add('${file.path}: Color(0x');
        }
        for (final match in RegExp(r'Colors\.(\w+)').allMatches(source)) {
          if (match.group(1) != 'transparent') {
            offenders.add('${file.path}: ${match.group(0)}');
          }
        }
      }
      expect(
        offenders,
        isEmpty,
        reason: '颜色必须来自 ThemeTokens，见 docs/theming.md',
      );
    });

    test('页面与组件没有写死字号与 TextStyle', () {
      final offenders = <String>[];
      for (final file in files) {
        final source = file.readAsStringSync();
        if (RegExp(r'fontSize:\s*\d').hasMatch(source)) {
          offenders.add('${file.path}: fontSize');
        }
        if (source.contains('TextStyle(')) {
          offenders.add('${file.path}: TextStyle');
        }
      }
      expect(offenders, isEmpty, reason: '排版必须来自 ThemeTokens.type');
    });

    test('页面与组件没有写死间距数字', () {
      final offenders = <String>[];
      final pattern = RegExp(
        r'EdgeInsets\.(?:all|only|fromLTRB|symmetric)\(\s*(?:\w+:\s*)?\d',
      );
      for (final file in files) {
        final source = file.readAsStringSync();
        for (final match in pattern.allMatches(source)) {
          // 允许 0 / 0.0 这种「无间距」写法。
          if (RegExp(r'[^0-9.]0(?!\d)').hasMatch(match.group(0)!)) continue;
          offenders.add('${file.path}: ${match.group(0)}');
        }
      }
      expect(offenders, isEmpty, reason: '间距必须来自 ThemeTokens.metrics');
    });

    test('组件没有写死动效时长', () {
      final offenders = <String>[];
      final dir = Directory('lib/core/widgets');
      for (final file in dir.listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        final source = file.readAsStringSync();
        if (RegExp(r'Duration\((milliseconds|seconds):').hasMatch(source)) {
          offenders.add(file.path);
        }
      }
      expect(offenders, isEmpty, reason: '动效必须来自 ThemeTokens.motion');
    });

    test('页面不自己拼 Scaffold，统一走 PixelPage', () {
      final offenders = <String>[];
      final dir = Directory('lib/features');
      for (final file in dir.listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        final source = file.readAsStringSync();
        if (source.contains('Scaffold(')) offenders.add(file.path);
      }
      expect(offenders, isEmpty, reason: '页面骨架统一由 PixelPage 提供');
    });
  });

  group('组件与插槽', () {
    Future<void> pump(WidgetTester tester, Widget child, {AppUiSlots? slots}) {
      return tester.pumpWidget(
        AppThemeScope(
          theme: defaultTheme,
          child: AppUiScope(
            slots: slots ?? AppUiSlots.empty,
            child: MaterialApp(home: Scaffold(body: child)),
          ),
        ),
      );
    }

    testWidgets('标题栏渲染内置动作与插件插槽', (tester) async {
      final slots = AppUiSlots([
        AppSlotContribution(
          slot: AppSlot.pageHeaderActions,
          builder: (_) =>
              const PixelIconButton(icon: Icons.extension, label: '插件动作'),
        ),
      ]);
      await pump(
        tester,
        PixelPageHeader(
          title: '解析',
          display: true,
          actions: const [PixelHeaderAction(icon: Icons.history, label: '历史')],
          slot: AppSlot.pageHeaderActions,
        ),
        slots: slots,
      );

      expect(find.byIcon(Icons.history), findsOneWidget);
      expect(find.byIcon(Icons.extension), findsOneWidget);
    });

    testWidgets('空状态可以追加插件动作', (tester) async {
      final slots = AppUiSlots([
        AppSlotContribution(
          slot: AppSlot.emptyStateActions,
          builder: (_) => const Text('导入示例'),
        ),
      ]);
      await pump(
        tester,
        const PixelEmptyState(
          message: '还没有内容。',
          slot: AppSlot.emptyStateActions,
        ),
        slots: slots,
      );

      expect(find.text('还没有内容。'), findsOneWidget);
      expect(find.text('导入示例'), findsOneWidget);
    });

    testWidgets('文字输入对话框把输入值带回页面', (tester) async {
      String? result;
      await pump(
        tester,
        Builder(
          builder: (context) => PixelButton(
            label: '打开',
            onTap: () async {
              result = await showPixelTextInputDialog(
                context: context,
                title: '重命名',
                label: '名称',
                hint: '输入新名称',
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();
      expect(find.text('重命名'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '新名称');
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();

      expect(result, '新名称');
      expect(find.text('重命名'), findsNothing);
    });

    testWidgets('底部动作表返回选中的动作', (tester) async {
      String? picked;
      await pump(
        tester,
        Builder(
          builder: (context) => PixelButton(
            label: '更多',
            onTap: () async {
              picked = await showPixelActionSheet<String>(
                context: context,
                actions: const [
                  PixelSheetAction(
                    icon: Icons.delete_outline,
                    label: '删除',
                    value: 'delete',
                  ),
                ],
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('更多'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();

      expect(picked, 'delete');
    });

    testWidgets('半选复选框显示减号', (tester) async {
      await pump(
        tester,
        PixelCheckbox(
          checked: false,
          partial: true,
          label: '图片 3 张',
          onChanged: (_) {},
        ),
      );

      expect(find.byIcon(Icons.remove), findsOneWidget);
      expect(find.text('图片 3 张'), findsOneWidget);
    });

    testWidgets('进度条按 token 渲染且不越界', (tester) async {
      await pump(tester, const PixelProgressBar(value: 2));
      expect(tester.takeException(), isNull);
      await pump(tester, const PixelProgressBar(value: -1));
      expect(tester.takeException(), isNull);
    });
  });
}
