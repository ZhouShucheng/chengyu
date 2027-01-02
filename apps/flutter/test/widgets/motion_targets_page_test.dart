import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/features/themes/motion_targets_page.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  testWidgets('位置卡只从所属事件白名单选成品，支持跟随默认且无程序库', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final selections = defaultMotionSelections();
    final changes = <Map<String, String>>[];
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            home: MotionTargetsPage(
              selections: selections,
              editable: true,
              onChanged: changes.add,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('我的动画'), findsNothing);
    expect(
      find.byKey(const ValueKey('motion-target-homeCardOpen-builtin.scale')),
      findsNothing,
    );

    await tester.tap(
      find.byKey(const ValueKey('motion-target-select-homeCardOpen')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('motion-target-popover-homeCardOpen')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('motion-target-mode-add-homeCardOpen')),
      findsNothing,
    );
    // homeCardOpen 属于 route.enter，只能看到 route.enter 白名单成品。
    expect(
      find.byKey(const ValueKey('motion-target-homeCardOpen-builtin.fade')),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey('motion-target-homeCardOpen-builtin.tap.fireworks'),
      ),
      findsNothing,
    );

    final fade = find.byKey(
      const ValueKey('motion-target-homeCardOpen-builtin.fade'),
    );
    await tester.ensureVisible(fade);
    await tester.pumpAndSettle();
    await tester.tap(fade);
    await tester.pumpAndSettle();
    expect(changes.last['homeCardOpen'], 'builtin.fade');
    expect(find.textContaining('淡入淡出'), findsWidgets);

    // 关闭浮层，切到可继承的单卡实例并恢复跟随默认。
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    final instanceSelect = find.byKey(
      const ValueKey('motion-target-select-homeCardOpen.parse'),
    );
    await tester.ensureVisible(instanceSelect);
    await tester.pumpAndSettle();
    await tester.tap(instanceSelect);
    await tester.pumpAndSettle();
    final follow = find.byKey(
      const ValueKey('motion-target-none-homeCardOpen.parse'),
    );
    expect(follow, findsOneWidget);
    await tester.ensureVisible(follow);
    await tester.pumpAndSettle();
    await tester.tap(follow);
    await tester.pumpAndSettle();
    expect(changes.last['homeCardOpen.parse'], motionInheritSelection);
  });

  testWidgets('位置与控件可预览并覆盖音乐空状态选择', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final selections = defaultMotionSelections();
    final changes = <Map<String, String>>[];
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            home: MotionTargetsPage(
              selections: selections,
              editable: true,
              onChanged: changes.add,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final row = find.byKey(const ValueKey('motion-target-row-emptyMusic'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    expect(find.text('音乐空状态'), findsOneWidget);
    expect(find.textContaining('当前：唱片声波'), findsOneWidget);
    await tester.tap(row);
    await tester.pump();
    await tester.pump();
    expect(find.text('空状态预览'), findsOneWidget);
    expect(find.byType(PixelMotionVisual), findsOneWidget);

    final select = find.byKey(
      const ValueKey('motion-target-select-emptyMusic'),
    );
    await tester.ensureVisible(select);
    await tester.pumpAndSettle();
    await tester.tap(select);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('motion-target-none-emptyMusic')),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey('motion-target-emptyMusic-builtin.empty.musicRecord'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('motion-target-emptyMusic-builtin.fade')),
      findsOneWidget,
    );
    final none = find.byKey(
      const ValueKey('motion-target-emptyMusic-builtin.none'),
    );
    await tester.ensureVisible(none);
    await tester.pumpAndSettle();
    await tester.tap(none);
    await tester.pumpAndSettle();
    expect(changes.last['emptyMusic'], builtinNoneProgramId);
  });
}
