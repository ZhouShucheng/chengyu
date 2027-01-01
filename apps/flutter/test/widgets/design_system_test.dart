import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  group('令牌化护栏', () {
    Iterable<File> dartFiles(String path) =>
        Directory(path)
            .listSync(recursive: true)
            .whereType<File>()
            .where((file) => file.path.endsWith('.dart'));

    // theme 目录负责定义 token，允许出现具体颜色与字号；其余 UI 代码只读 token。
    final files = [
      ...dartFiles('lib/features'),
      ...dartFiles('lib/ui/motion'),
      ...dartFiles('lib/ui/primitives'),
      ...dartFiles('lib/ui/components'),
      ...dartFiles('lib/ui/slots'),
    ];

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
      for (final file in [
        // recipe/ 只把主题 JSON 的毫秒数转成 Duration；motion_spring 的
        // 时长来自 SpringSimulation 的落位计算，不是写死的视觉节奏。
        ...dartFiles('lib/ui/motion').where(
          (file) =>
              !file.path.contains('/recipe/') &&
              !file.path.endsWith('/motion_spring.dart'),
        ),
        ...dartFiles('lib/ui/primitives'),
        ...dartFiles('lib/ui/components'),
      ]) {
        final source = file.readAsStringSync();
        if (RegExp(r'Duration\((milliseconds|seconds):').hasMatch(source)) {
          offenders.add(file.path);
        }
      }
      expect(offenders, isEmpty, reason: '动效必须来自 ThemeTokens.motion');
    });

    test('页面与组件没有直接写死 Icons 常量', () {
      final offenders = <String>[];
      for (final file in files) {
        for (final line in file.readAsLinesSync()) {
          final text = line.trim();
          if (text.startsWith('//')) continue;
          if (RegExp(r'\bIcons\.').hasMatch(text)) {
            offenders.add('${file.path}: $text');
          }
        }
      }
      expect(
        offenders,
        isEmpty,
        reason: '图标必须来自 ThemeTokens.icons，见 docs/theme-rules.md',
      );
    });

    test('页面不自己拼 Scaffold，统一走 PixelPage', () {
      final offenders = <String>[];
      for (final file in dartFiles('lib/features')) {
        final source = file.readAsStringSync();
        if (source.contains('Scaffold(')) offenders.add(file.path);
      }
      expect(offenders, isEmpty, reason: '页面骨架统一由 PixelPage 提供');
    });

    test('UI 分层只允许单向依赖', () {
      const rules = <String, List<String>>{
        'lib/ui/theme': [
          'primitives/',
          'components/',
          'slots/',
          'features/',
          'app/',
        ],
        'lib/ui/motion': [
          'primitives/',
          'components/',
          'slots/',
          'features/',
          'app/',
        ],
        'lib/ui/primitives': ['components/', 'slots/', 'features/', 'app/'],
        'lib/ui/components': ['features/', 'app/'],
        'lib/ui/slots': [
          'primitives/',
          'components/',
          'theme/',
          'features/',
          'app/',
        ],
      };
      final offenders = <String>[];
      rules.forEach((dir, forbidden) {
        for (final file in dartFiles(dir)) {
          for (final line in file.readAsLinesSync()) {
            if (!line.startsWith("import '")) continue;
            for (final bad in forbidden) {
              if (line.contains(bad)) {
                offenders.add('${file.path}: $line');
              }
            }
          }
        }
      });
      expect(
        offenders,
        isEmpty,
        reason: '依赖方向必须是 theme ← primitives ← components；插槽只依赖框架',
      );
    });

    test('功能层只通过 ui/ui.dart 使用设计系统', () {
      final offenders = <String>[];
      for (final file in dartFiles('lib/features')) {
        for (final line in file.readAsLinesSync()) {
          if (!line.startsWith("import '")) continue;
          if (!line.contains('/ui/')) continue;
          if (line.endsWith("ui/ui.dart';")) continue;
          offenders.add('${file.path}: $line');
        }
      }
      expect(offenders, isEmpty, reason: '功能层统一从 ui/ui.dart 取组件与 token');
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

    Future<void> pumpTheme(WidgetTester tester, AppTheme theme, Widget child) {
      return tester.pumpWidget(
        AppThemeScope(
          theme: theme,
          child: MaterialApp(home: Scaffold(body: child)),
        ),
      );
    }

    testWidgets('标题栏渲染内置动作与插件插槽', (tester) async {
      final slots = AppUiSlots([
        AppSlotContribution(
          slot: AppSlot.pageHeaderActions,
          builder: (context) => PixelIconButton(
            icon: context.tokens.icons.extension,
            label: '插件动作',
          ),
        ),
      ]);
      await pump(
        tester,
        PixelPageHeader(
          title: '解析',
          display: true,
          actions: [
            PixelHeaderAction(
              icon: defaultTheme.tokens.icons.history,
              label: '历史',
            ),
          ],
          slot: AppSlot.pageHeaderActions,
        ),
        slots: slots,
      );

      expect(find.byIcon(Icons.history), findsOneWidget);
      expect(find.byIcon(Icons.extension_outlined), findsOneWidget);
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
                actions: [
                  PixelSheetAction(
                    icon: defaultTheme.tokens.icons.delete,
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

    testWidgets('分组动作表默认第一组，切换 tab 后返回对应动作并显示右侧状态', (tester) async {
      String? picked;
      await pump(
        tester,
        Builder(
          builder: (context) => PixelButton(
            label: '打开',
            onTap: () async {
              picked = await showPixelTabbedActionSheet<String>(
                context: context,
                title: '来源',
                tabs: [
                  PixelSheetTab(
                    icon: defaultTheme.tokens.icons.playlist,
                    label: '推荐源',
                    actions: [
                      PixelSheetAction(
                        icon: defaultTheme.tokens.icons.music,
                        label: '在线源',
                        value: 'online',
                      ),
                    ],
                  ),
                  PixelSheetTab(
                    icon: defaultTheme.tokens.icons.person,
                    label: '登录可选',
                    actions: [
                      PixelSheetAction(
                        icon: defaultTheme.tokens.icons.person,
                        label: '汽水音乐',
                        trailing: '未登录',
                        value: 'account',
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('打开'));
      await tester.pumpAndSettle();
      // 默认停在第一组：只显示来源动作，不显示账号动作。
      expect(find.text('在线源').hitTestable(), findsOneWidget);
      expect(find.text('汽水音乐').hitTestable(), findsNothing);
      final tallSize = tester.getSize(
        find.ancestor(
          of: find.text('在线源'),
          matching: find.byType(IndexedStack),
        ),
      );

      await tester.tap(find.text('登录可选'));
      await tester.pumpAndSettle();
      expect(find.text('在线源').hitTestable(), findsNothing);
      expect(find.text('未登录').hitTestable(), findsOneWidget);
      // 切到较矮的一组后面板高度不变，按最高一组固定。
      final shortSize = tester.getSize(
        find.ancestor(
          of: find.text('未登录'),
          matching: find.byType(IndexedStack),
        ),
      );
      expect(shortSize.height, tallSize.height);

      await tester.tap(find.text('汽水音乐').hitTestable());
      await tester.pumpAndSettle();
      expect(picked, 'account');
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

    testWidgets('面板状态色只改描边与括角', (tester) async {
      await pump(
        tester,
        const PixelPanel(tone: PixelPanelTone.accent, child: Text('内容')),
      );

      final container = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(PixelPanel),
              matching: find.byType(Container),
            )
            .first,
      );
      final decoration = container.decoration! as BoxDecoration;
      final border = decoration.border! as Border;
      expect(border.top.color, defaultTheme.tokens.colors.accent);
    });

    testWidgets('分段控件选中项带强调色描边', (tester) async {
      await pump(
        tester,
        PixelSegmented(
          options: [
            (icon: defaultTheme.tokens.icons.lightMode, label: '日间'),
            (icon: defaultTheme.tokens.icons.darkMode, label: '夜间'),
          ],
          selected: 1,
          onChanged: (_) {},
        ),
      );

      final selected = tester.widget<Container>(
        find.byKey(const ValueKey('segment-1')),
      );
      final decoration = selected.foregroundDecoration! as BoxDecoration;
      final border = decoration.border! as Border;
      expect(border.top.color, defaultTheme.tokens.colors.accent);

      final unselected = tester.widget<Container>(
        find.byKey(const ValueKey('segment-0')),
      );
      expect(unselected.foregroundDecoration, isNull);
    });

    testWidgets('主面板小节标题可以用强调色图标', (tester) async {
      await pump(
        tester,
        PixelSectionTitle(
          icon: defaultTheme.tokens.icons.palette,
          text: '主题色',
          accent: true,
        ),
      );

      final icon = tester.widget<PixelIcon>(find.byType(PixelIcon));
      expect(icon.color, defaultTheme.tokens.colors.accent);
    });

    testWidgets('分段控件端头圆角贴合外框', (tester) async {
      final theme = DeepseekLightTheme();
      final t = theme.tokens;
      final outer = t.metrics.borderRadius!.topLeft.x - t.metrics.border;
      final inner = t.metrics.segmentRadius!.topRight.x;

      Future<void> render(int selected) => pumpTheme(
        tester,
        theme,
        PixelSegmented(
          options: [
            (icon: t.icons.lightMode, label: '日间'),
            (icon: t.icons.brightnessAuto, label: '系统'),
            (icon: t.icons.darkMode, label: '夜间'),
          ],
          selected: selected,
          onChanged: (_) {},
        ),
      );

      await render(0);
      final first = tester.widget<Container>(
        find.byKey(const ValueKey('segment-0')),
      );
      final firstBg = first.decoration! as BoxDecoration;
      final firstFg = first.foregroundDecoration! as BoxDecoration;
      final firstBgRadius = firstBg.borderRadius! as BorderRadius;
      final firstFgRadius = firstFg.borderRadius! as BorderRadius;
      expect(firstBgRadius.topLeft.x, closeTo(outer, 0.001));
      expect(firstBgRadius.topRight.x, closeTo(inner, 0.001));
      expect(firstFgRadius.topLeft.x, closeTo(outer, 0.001));

      await render(2);
      final last = tester.widget<Container>(
        find.byKey(const ValueKey('segment-2')),
      );
      final lastBg = last.decoration! as BoxDecoration;
      final lastFg = last.foregroundDecoration! as BoxDecoration;
      final lastBgRadius = lastBg.borderRadius! as BorderRadius;
      final lastFgRadius = lastFg.borderRadius! as BorderRadius;
      expect(lastBgRadius.topRight.x, closeTo(outer, 0.001));
      expect(lastBgRadius.topLeft.x, closeTo(inner, 0.001));
      expect(lastFgRadius.topRight.x, closeTo(outer, 0.001));
    });

    testWidgets('自定义主题下拉框激活时用强调色', (tester) async {
      await pump(tester, PixelSelect(value: '深色', accent: true, onTap: () {}));
      final activeIcon = tester.widget<PixelIcon>(find.byType(PixelIcon));
      expect(activeIcon.color, defaultTheme.tokens.colors.accent);

      await pump(tester, PixelSelect(value: '未启用', onTap: () {}));
      final idleIcon = tester.widget<PixelIcon>(find.byType(PixelIcon));
      expect(idleIcon.color, defaultTheme.tokens.colors.icon);
    });
  });
}
