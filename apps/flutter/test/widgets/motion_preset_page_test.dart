import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/features/themes/motion_preset_controller.dart';
import 'package:chengyu_app/features/themes/motion_preset_page.dart';
import 'package:chengyu_app/ui/ui.dart';

import '../support/fake_ios_files.dart';

void main() {
  testWidgets('全局触发器选择器只列白名单成品并保存到预设选择表', (tester) async {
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
    expect(
      find.byKey(const ValueKey('motion-global-popover-route.enter')),
      findsOneWidget,
    );
    // 只展示 route.enter 白名单里的成品，不能选其他事件的烟花，也不能再新建程序。
    expect(
      find.byKey(
        const ValueKey('motion-global-route.enter-builtin.enter.slideUp'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('motion-global-route.enter-builtin.fade')),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey('motion-global-route.enter-builtin.tap.fireworks'),
      ),
      findsNothing,
    );
    expect(find.text('新建成品'), findsNothing);

    final fade = find.byKey(
      const ValueKey('motion-global-route.enter-builtin.fade'),
    );
    await tester.ensureVisible(fade);
    await tester.pumpAndSettle();
    await tester.tap(fade);
    await tester.pumpAndSettle();
    expect(find.textContaining('淡入淡出'), findsWidgets);

    // 关闭浮层后保存预设。
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('motion-preset-save')));
    await tester.pumpAndSettle();
    final saved = store.presets.single;
    expect(saved.selections['route.enter'], 'builtin.fade');
    expect(saved.selections['recommendSourceTap'], 'builtin.tap.snow');
    expect(saved.selections['parseLoading'], 'builtin.loading.breathe');
  });

  testWidgets('空状态出现可在自定义动画中看到并切换视觉成品', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final files = FakeIosFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    await store.createCopy(
      name: '空状态方案',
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

    final row = find.byKey(const ValueKey('motion-preset-row-empty.reveal'));
    await tester.scrollUntilVisible(
      row,
      220,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(find.text('空状态出现'), findsOneWidget);
    final select = find.byKey(
      const ValueKey('motion-preset-select-empty.reveal'),
    );
    await tester.ensureVisible(select);
    await tester.pumpAndSettle();
    await tester.tap(select);
    await tester.pumpAndSettle();
    expect(find.text('唱片声波'), findsOneWidget);
    final musicRecord = find.byKey(
      const ValueKey('motion-global-empty.reveal-builtin.empty.musicRecord'),
    );
    await tester.ensureVisible(musicRecord);
    await tester.pumpAndSettle();
    await tester.tap(musicRecord);
    await tester.pumpAndSettle();
    expect(find.textContaining('唱片声波'), findsWidgets);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('motion-preset-save')));
    await tester.pumpAndSettle();
    expect(
      store.presets.single.selections['empty.reveal'],
      'builtin.empty.musicRecord',
    );
  });
}
