import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/features/themes/motion_preset_controller.dart';
import 'package:chengyu_app/features/themes/motion_preset_page.dart';
import 'package:chengyu_app/features/themes/motion_program_editor_page.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_ios_files.dart';

void main() {
  testWidgets('全局触发器选择器可新建自定义程序并保存到预设', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final files = FakeIosFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    await store.createCopy(
      name: '我的方案',
      themeMotion: defaultTheme.tokens.motion,
    );
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: MaterialApp(home: MotionPresetPage(store: store)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is PixelIconButton && widget.label == '编辑',
      ),
    );
    await tester.pumpAndSettle();

    final select = find.byKey(
      const ValueKey('motion-preset-select-route.enter'),
    );
    await tester.ensureVisible(select);
    await tester.pumpAndSettle();
    await tester.tap(select);
    await tester.pumpAndSettle();
    final create = find.byKey(const ValueKey('motion-global-new-route.enter'));
    await tester.ensureVisible(create);
    await tester.pumpAndSettle();
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(find.byType(MotionProgramEditorPage), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('motion-program-editor-name')),
      '我的进入动画',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('motion-program-save')));
    await tester.pumpAndSettle();
    expect(find.byType(MotionPresetPage), findsOneWidget);
    expect(find.textContaining('我的进入动画'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('motion-preset-save')));
    await tester.pumpAndSettle();
    final saved = store.presets.single;
    final binding =
        saved.profile.bindings[bindingKey(
          trigger: MotionTriggerKind.routeEnter,
          scope: const MotionTargetScope.global(),
        )];
    expect(binding, isNotNull);
    final program = saved.profile.programs[binding!.programId]!;
    expect(program.name, '我的进入动画');
    expect(program.id, startsWith('custom-'));
    expect(program.durationMs, isNotNull);
  });
}
