import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/features/themes/motion_targets_page.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  testWidgets('位置卡可切换叠加模式并选择动画程序；恢复默认清除绑定', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final motion = defaultTheme.tokens.motion;
    final profile = snapshotMotionProfile(motion);
    final changes = <MotionProfile>[];
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(
            home: MotionTargetsPage(
              initialProfile: profile,
              editable: true,
              onChanged: changes.add,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    const key = 'route.enter|anchor:homeCard|';
    expect(profile.bindings[key]?.mode, MotionBindingMode.replace);

    await tester.tap(
      find.byKey(const ValueKey('motion-target-select-homeCardOpen')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('motion-target-popover-homeCardOpen')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const ValueKey('motion-target-mode-add-homeCardOpen')),
    );
    await tester.pumpAndSettle();
    expect(changes.last.bindings[key]?.mode, MotionBindingMode.add);
    expect(changes.last.bindings[key]?.programId, 'builtin.card.open.pop');

    final slideOption = find.byKey(
      const ValueKey('motion-target-homeCardOpen-builtin.card.open.slide'),
    );
    await tester.ensureVisible(slideOption);
    await tester.pumpAndSettle();
    await tester.tap(slideOption);
    await tester.pumpAndSettle();
    expect(changes.last.bindings[key]?.mode, MotionBindingMode.add);
    expect(changes.last.bindings[key]?.programId, 'builtin.card.open.slide');

    // 恢复默认：删除本位置绑定，运行时回落到内置默认。
    final reset = find.byKey(const ValueKey('motion-target-none-homeCardOpen'));
    await tester.ensureVisible(reset);
    await tester.pumpAndSettle();
    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(changes.last.bindings.containsKey(key), isFalse);
  });
}
