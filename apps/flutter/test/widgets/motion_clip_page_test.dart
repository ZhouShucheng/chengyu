import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/features/themes/motion_preset_controller.dart';
import 'package:chengyu_app/features/themes/motion_preset_page.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  Finder headerAction(String label) => find.byWidgetPredicate(
    (widget) => widget is PixelIconButton && widget.label == label,
  );

  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        220,
        scrollable: find.byType(Scrollable).last,
        maxScrolls: 80,
      );
      await tester.pumpAndSettle();
    }
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        220,
        scrollable: find.byType(Scrollable).last,
        maxScrolls: 80,
      );
    } else {
      await tester.ensureVisible(finder);
    }
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> dismissTargetPopover(
    WidgetTester tester,
    String targetKey,
  ) async {
    expect(
      find.byKey(ValueKey('motion-target-popover-$targetKey')),
      findsOneWidget,
    );
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(
      find.byKey(ValueKey('motion-target-popover-$targetKey')),
      findsNothing,
    );
  }

  Future<void> enterField(WidgetTester tester, String key, String text) async {
    final field = find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(TextField),
    );
    if (field.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        find.byKey(ValueKey(key)),
        220,
        scrollable: find.byType(Scrollable).last,
        maxScrolls: 80,
      );
    }
    await tester.ensureVisible(field);
    await tester.enterText(field, text);
    await tester.pump();
  }

  Future<MotionPresetStore> pumpPresetPage(
    WidgetTester tester, {
    MotionPresetStore? store,
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final actual = store ?? MotionPresetStore(files: _MemoryFiles());
    if (store == null) await actual.init();
    await tester.pumpWidget(
      AppThemeScope(
        theme: const DeepseekLightTheme(),
        child: MaterialApp(home: MotionPresetPage(store: actual)),
      ),
    );
    await tester.pumpAndSettle();
    return actual;
  }

  testWidgets('当前主题只读查看统一应用位置与默认打开动画', (tester) async {
    final store = await pumpPresetPage(tester, size: const Size(390, 1400));
    await tester.tap(headerAction('特殊位置动画'));
    await tester.pumpAndSettle();

    expect(find.text('应用位置'), findsOneWidget);
    expect(find.text('我的拼装'), findsOneWidget);
    expect(find.text('操作动画'), findsNothing);
    expect(find.text('控件专属'), findsNothing);
    expect(find.text('当前预设只读，选择自定义预设并进入编辑后可调整。'), findsOneWidget);
    for (final target in motionApplicationTargets) {
      expect(
        find.byKey(ValueKey('motion-target-row-${target.key}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('motion-target-select-${target.key}')),
        findsNothing,
      );
    }
    String current(String key) => tester
        .widget<PixelListRow>(find.byKey(ValueKey('motion-target-row-$key')))
        .subtitle!;
    expect(current('homeCardOpen'), '打开页面 · 当前：弹起缩放');
    expect(current('homeCardOpen.parse'), '打开页面 · 当前：跟随默认（弹起缩放）');
    expect(current('homeCardOpen.music'), '打开页面 · 当前：跟随默认（弹起缩放）');
    expect(current('drawerToggle'), '打开 / 关闭 · 当前：三线收拢成 X');
    expect(current('parseLoading'), '解析中 · 当前：呼吸');
    expect(current('recommendSourceTap'), '点击反馈 · 当前：飘雪');
    expect(current('parse.submit'), '按钮按下 · 当前：跟随默认');
    expect(current('any.button'), '按钮按下 · 当前：跟随默认');
    expect(headerAction('新建拼装'), findsNothing);
    expect(
      find.byKey(const ValueKey('motion-target-new-homeCardOpen')),
      findsNothing,
    );
    expect(find.text('复制并调整'), findsNothing);

    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-target-row-homeCardOpen.parse')),
    );
    expect(find.textContaining('弹起缩放 · 卡片打开'), findsWidgets);
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-target-row-drawerToggle')),
    );
    expect(find.textContaining('三线收拢成 X · 侧边栏开关'), findsWidgets);
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-target-row-parseLoading')),
    );
    expect(find.textContaining('呼吸 · 解析中卡片'), findsWidgets);
    expect(find.textContaining('循环'), findsWidgets);
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-target-row-recommendSourceTap')),
    );
    expect(find.textContaining('飘雪 · 点击反馈'), findsWidgets);
    expect(tester.takeException(), isNull);
    expect(store.presets, isEmpty);
    store.dispose();
  });

  testWidgets('自定义预设里统一设置默认卡片、单张卡片、侧边栏与按钮并保存', (tester) async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    await store.createCopy(
      name: '我的方案',
      themeMotion: const DeepseekLightTheme().tokens.motion,
    );
    await pumpPresetPage(tester, store: store);
    await tester.tap(headerAction('特殊位置动画'));
    await tester.pumpAndSettle();

    expect(headerAction('新建拼装'), findsOneWidget);
    String current(String key) => tester
        .widget<PixelListRow>(find.byKey(ValueKey('motion-target-row-$key')))
        .subtitle!;

    // 默认卡片打开：上滑淡入。
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-target-select-homeCardOpen')),
    );
    await tapVisible(
      tester,
      find.byKey(
        const ValueKey('motion-target-homeCardOpen-builtin-enter-slide'),
      ),
    );
    expect(current('homeCardOpen'), '打开页面 · 当前：上滑淡入');
    expect(current('homeCardOpen.parse'), '打开页面 · 当前：跟随默认（上滑淡入）');
    await dismissTargetPopover(tester, 'homeCardOpen');

    // 单独给解析卡片换成弹起缩放，其他卡片继续跟随默认。
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-target-select-homeCardOpen.parse')),
    );
    await tapVisible(
      tester,
      find.byKey(
        const ValueKey('motion-target-homeCardOpen.parse-builtin-enter-pop'),
      ),
    );
    expect(current('homeCardOpen.parse'), '打开页面 · 当前：弹起缩放');
    expect(current('homeCardOpen.music'), '打开页面 · 当前：跟随默认（上滑淡入）');
    await dismissTargetPopover(tester, 'homeCardOpen.parse');

    // 三横线侧边栏：错峰折叠。
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-target-select-drawerToggle')),
    );
    await tapVisible(
      tester,
      find.byKey(
        const ValueKey('motion-target-drawerToggle-builtin-drawer-stagger'),
      ),
    );
    expect(current('drawerToggle'), '打开 / 关闭 · 当前：三线错峰折叠');
    await dismissTargetPopover(tester, 'drawerToggle');

    // 解析按钮：压扁。
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-target-select-parse.submit')),
    );
    await tapVisible(
      tester,
      find.byKey(
        const ValueKey('motion-target-parse.submit-builtin-control-squish'),
      ),
    );
    expect(current('parse.submit'), '按钮按下 · 当前：压扁');
    expect(current('any.button'), '按钮按下 · 当前：跟随默认');
    await dismissTargetPopover(tester, 'parse.submit');

    await tester.tap(headerAction('返回'));
    await tester.pumpAndSettle();
    expect(find.text('保存'), findsOneWidget);
    expect(find.text('取消'), findsOneWidget);
    expect(store.activePreset!.assignments, isEmpty);

    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(store.activePreset!.assignments, {
      'homeCardOpen': 'builtin-enter-slide',
      'homeCardOpen.parse': 'builtin-enter-pop',
      'drawerToggle': 'builtin-drawer-stagger',
    });
    expect(store.activePreset!.bindings, {
      'parse.submit': 'builtin-control-squish',
    });

    final reloaded = MotionPresetStore(files: files);
    await reloaded.init();
    expect(reloaded.activePreset!.assignments, {
      'homeCardOpen': 'builtin-enter-slide',
      'homeCardOpen.parse': 'builtin-enter-pop',
      'drawerToggle': 'builtin-drawer-stagger',
    });
    expect(reloaded.activePreset!.bindings, {
      'parse.submit': 'builtin-control-squish',
    });
    reloaded.dispose();
    store.dispose();
  });

  testWidgets('解析中卡片可在特殊位置选择内置循环动画并保存', (tester) async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    await store.createCopy(
      name: '解析中卡片方案',
      themeMotion: const DeepseekLightTheme().tokens.motion,
    );
    await pumpPresetPage(tester, store: store);
    await tester.tap(headerAction('特殊位置动画'));
    await tester.pumpAndSettle();

    String current() => tester
        .widget<PixelListRow>(
          find.byKey(const ValueKey('motion-target-row-parseLoading')),
        )
        .subtitle!;
    expect(current(), '解析中 · 当前：呼吸');

    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-target-select-parseLoading')),
    );
    expect(
      find.byKey(
        const ValueKey('motion-target-parseLoading-builtin-loading-breathe'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey('motion-target-parseLoading-builtin-loading-shimmer'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey('motion-target-parseLoading-builtin-loading-border'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey('motion-target-parseLoading-builtin-loading-scan'),
      ),
      findsOneWidget,
    );
    await tapVisible(
      tester,
      find.byKey(
        const ValueKey('motion-target-parseLoading-builtin-loading-shimmer'),
      ),
    );
    expect(current(), '解析中 · 当前：流光扫过');
    expect(find.textContaining('流光扫过 · 解析中卡片'), findsWidgets);
    await tapVisible(
      tester,
      find.byKey(
        const ValueKey('motion-target-parseLoading-builtin-loading-scan'),
      ),
    );
    expect(current(), '解析中 · 当前：扫描线');
    expect(find.textContaining('扫描线 · 解析中卡片'), findsWidgets);
    await dismissTargetPopover(tester, 'parseLoading');

    await tester.tap(headerAction('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(store.activePreset!.assignments, {
      'parseLoading': 'builtin-loading-scan',
    });
    store.dispose();
  });

  testWidgets('解析中卡片可从特殊位置新建拼装并组合循环效果', (tester) async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    await store.createCopy(
      name: '循环拼装',
      themeMotion: const DeepseekLightTheme().tokens.motion,
    );
    await pumpPresetPage(tester, store: store);
    await tester.tap(headerAction('特殊位置动画'));
    await tester.pumpAndSettle();

    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-target-new-parseLoading')),
    );
    expect(
      tester
          .widget<PixelButton>(
            find.byKey(const ValueKey('motion-clip-effect-breathe')),
          )
          .primary,
      isTrue,
    );
    expect(
      tester
          .widget<PixelButton>(
            find.byKey(const ValueKey('motion-clip-effect-borderPulse')),
          )
          .primary,
      isTrue,
    );
    expect(
      find.byKey(const ValueKey('motion-clip-effect-shimmer')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('motion-clip-effect-scan')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('motion-clip-effect-slideFade')),
      findsNothing,
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-effect-shimmer')),
    );
    await tapVisible(tester, find.byKey(const ValueKey('motion-clip-save')));
    expect(
      tester
          .widget<PixelListRow>(
            find.byKey(const ValueKey('motion-target-row-parseLoading')),
          )
          .subtitle,
      '解析中 · 当前：自定义动画 1',
    );

    await tester.tap(headerAction('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    final preset = store.activePreset;
    expect(preset, isNotNull);
    expect(preset!.clips.single.scope, MotionClipScope.parsingCard);
    expect(preset.clips.single.layers.map((layer) => layer.effect), [
      MotionEffectKind.breathe,
      MotionEffectKind.shimmer,
      MotionEffectKind.borderPulse,
    ]);
    expect(preset.assignments['parseLoading'], preset.clips.single.id);
    store.dispose();
  });

  testWidgets('新建拼装从当前卡片动画复制并调整档位 / 强度 / 时长 / 曲线与卡片动作 / 页面效果', (tester) async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    await store.createCopy(
      name: '复制方案',
      themeMotion: const DeepseekLightTheme().tokens.motion,
    );
    await pumpPresetPage(tester, store: store);
    await tester.tap(headerAction('特殊位置动画'));
    await tester.pumpAndSettle();

    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-target-new-homeCardOpen')),
    );
    expect(find.text('新建拼装'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.byKey(const ValueKey('motion-clip-editor-name')),
              matching: find.byType(TextField),
            ),
          )
          .controller!
          .text,
      '自定义动画 1',
    );
    // 卡片打开成品包含卡片动作 + 页面进入效果；复制的内置“弹起缩放”默认选中按压与缩放淡入。
    expect(
      tester
          .widget<PixelButton>(
            find.byKey(const ValueKey('motion-clip-card-effect-press')),
          )
          .primary,
      isTrue,
    );
    expect(
      tester
          .widget<PixelButton>(
            find.byKey(const ValueKey('motion-clip-effect-scaleFade')),
          )
          .primary,
      isTrue,
    );
    // 每组只选一个时再次点击不能取消选中。
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-card-effect-press')),
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-effect-scaleFade')),
    );
    expect(
      tester
          .widget<PixelButton>(
            find.byKey(const ValueKey('motion-clip-card-effect-press')),
          )
          .primary,
      isTrue,
    );
    expect(
      tester
          .widget<PixelButton>(
            find.byKey(const ValueKey('motion-clip-effect-scaleFade')),
          )
          .primary,
      isTrue,
    );

    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-card-effect-squish')),
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-effect-slideFade')),
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-tier-strong')),
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-strength-high')),
    );
    await enterField(tester, 'motion-clip-editor-duration', '320');
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-curve-easeOutBack')),
    );
    await tapVisible(tester, find.byKey(const ValueKey('motion-clip-save')));

    expect(
      tester
          .widget<PixelListRow>(
            find.byKey(const ValueKey('motion-target-row-homeCardOpen')),
          )
          .subtitle,
      '打开页面 · 当前：自定义动画 1',
    );
    await scrollTo(
      tester,
      find.byKey(const ValueKey('motion-clip-row-custom-clip-1')),
    );
    expect(
      find.byKey(const ValueKey('motion-clip-row-custom-clip-1')),
      findsOneWidget,
    );
    expect(find.textContaining('自定义动画 1 · 卡片打开'), findsWidgets);

    await tester.tap(headerAction('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    final preset = store.activePreset!;
    expect(preset.assignments['homeCardOpen'], 'custom-clip-1');
    final clip = preset.clips.single;
    expect(clip.id, 'custom-clip-1');
    expect(clip.scope, MotionClipScope.cardOpen);
    expect(clip.tier, MotionTier.strong);
    expect(clip.strength, 1.25);
    expect(clip.durationMs, 320);
    expect(clip.curveKey, 'easeOutBack');
    expect(clip.cardLayers.map((layer) => layer.effect), [
      MotionEffectKind.press,
      MotionEffectKind.squish,
    ]);
    expect(clip.layers.map((layer) => layer.effect).toSet(), {
      MotionEffectKind.scaleFade,
      MotionEffectKind.slideFade,
    });
    store.dispose();
  });

  testWidgets('从白名单效果拼装按钮按下动画并绑定到解析按钮', (tester) async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    await store.createCopy(
      name: '拼装方案',
      themeMotion: const DeepseekLightTheme().tokens.motion,
    );
    await pumpPresetPage(tester, store: store);
    await tester.tap(headerAction('特殊位置动画'));
    await tester.pumpAndSettle();

    await tester.tap(headerAction('新建拼装'));
    await tester.pumpAndSettle();
    expect(find.text('新建拼装'), findsOneWidget);
    expect(find.text('组件动画'), findsOneWidget);
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-scope-control')),
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('motion-clip-editor-preview')),
        matching: find.text('示例按钮'),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('motion-clip-editor-summary')),
          )
          .data,
      contains('按钮按下'),
    );
    // 切到按钮按下后默认选中按压，再追加压扁与下沉。
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-effect-squish')),
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-effect-sink')),
    );

    await enterField(tester, 'motion-clip-editor-name', '按压');
    await tapVisible(tester, find.byKey(const ValueKey('motion-clip-save')));
    expect(find.text('「按压」是内置动画名称'), findsOneWidget);
    await enterField(tester, 'motion-clip-editor-name', '三重按压');
    await enterField(tester, 'motion-clip-editor-duration', 'abc');
    await tapVisible(tester, find.byKey(const ValueKey('motion-clip-save')));
    expect(find.text('时长请输入 0–6000 毫秒'), findsOneWidget);
    await enterField(tester, 'motion-clip-editor-duration', '260');
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-tier-strong')),
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-strength-high')),
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-curve-linear')),
    );
    await tapVisible(tester, find.byKey(const ValueKey('motion-clip-save')));

    await scrollTo(
      tester,
      find.byKey(const ValueKey('motion-clip-row-custom-clip-1')),
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('motion-clip-row-custom-clip-1')),
        matching: find.text('三重按压'),
      ),
      findsOneWidget,
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-target-select-parse.submit')),
    );
    expect(
      find.byKey(const ValueKey('motion-target-popover-parse.submit')),
      findsOneWidget,
    );
    expect(find.byType(Dialog), findsNothing);
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-target-parse.submit-custom-clip-1')),
    );
    expect(
      find.byKey(const ValueKey('motion-target-popover-parse.submit')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<PixelListRow>(
            find.byKey(const ValueKey('motion-target-row-parse.submit')),
          )
          .subtitle,
      '按钮按下 · 当前：三重按压',
    );
    await dismissTargetPopover(tester, 'parse.submit');

    await tester.tap(headerAction('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    final preset = store.activePreset!;
    expect(preset.bindings, {'parse.submit': 'custom-clip-1'});
    final clip = preset.clips.single;
    expect(clip.name, '三重按压');
    expect(clip.scope, MotionClipScope.control);
    expect(clip.layers.map((layer) => layer.effect), [
      MotionEffectKind.press,
      MotionEffectKind.squish,
      MotionEffectKind.sink,
    ]);
    expect(clip.tier, MotionTier.strong);
    expect(clip.strength, 1.25);
    expect(clip.durationMs, 260);
    expect(clip.curveKey, 'linear');
    store.dispose();
  });

  testWidgets('新建拼装编辑页顶部预览当前草稿并可重播', (tester) async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    await store.createCopy(
      name: '预览方案',
      themeMotion: const DeepseekLightTheme().tokens.motion,
    );
    await pumpPresetPage(tester, store: store);
    await tester.tap(headerAction('特殊位置动画'));
    await tester.pumpAndSettle();

    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-target-new-homeCardOpen')),
    );
    expect(find.text('新建拼装'), findsOneWidget);
    expect(headerAction('预览'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('motion-clip-editor-preview')),
      findsOneWidget,
    );
    String summary() => tester
        .widget<Text>(find.byKey(const ValueKey('motion-clip-editor-summary')))
        .data!;
    expect(
      summary(),
      allOf(contains('自定义动画 1'), contains('卡片打开'), contains('淡入缩放')),
    );
    expect(summary(), contains('卡片 按压'));

    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-card-effect-squish')),
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-effect-slideFade')),
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-tier-strong')),
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-strength-high')),
    );
    await enterField(tester, 'motion-clip-editor-duration', '320');
    await tester.pump();
    expect(summary(), contains('卡片 按压 + 压扁'));
    expect(summary(), contains('淡入位移 + 淡入缩放'));
    expect(summary(), contains('强硬'));
    expect(summary(), contains('1.25×'));
    expect(summary(), contains('320 ms'));

    await tester.tap(headerAction('预览'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    store.dispose();
  });

  testWidgets('应用位置选择贴近按钮弹出，连续选项不关闭并即时预览，点外部才关闭', (tester) async {
    final store = MotionPresetStore(files: _MemoryFiles());
    await store.init();
    await store.createCopy(
      name: '浮层方案',
      themeMotion: const DeepseekLightTheme().tokens.motion,
    );
    await pumpPresetPage(tester, store: store);
    await tester.tap(headerAction('特殊位置动画'));
    await tester.pumpAndSettle();

    final selectButton = find.byKey(
      const ValueKey('motion-target-select-homeCardOpen'),
    );
    await tapVisible(tester, selectButton);

    final popoverFinder = find.byKey(
      const ValueKey('motion-target-popover-homeCardOpen'),
    );
    expect(popoverFinder, findsOneWidget);
    expect(selectButton, findsOneWidget);
    final anchorRect = tester.getRect(selectButton);
    final popoverRect = tester.getRect(popoverFinder);
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(popoverRect.width, lessThan(screen.width));
    expect(popoverRect.left, lessThanOrEqualTo(anchorRect.right));
    expect(popoverRect.right, greaterThanOrEqualTo(anchorRect.left));
    expect(
      popoverRect.top >= anchorRect.bottom ||
          popoverRect.bottom <= anchorRect.top,
      isTrue,
    );

    String current() => tester
        .widget<PixelListRow>(
          find.byKey(const ValueKey('motion-target-row-homeCardOpen')),
        )
        .subtitle!;

    await tapVisible(
      tester,
      find.byKey(
        const ValueKey('motion-target-homeCardOpen-builtin-enter-slide'),
      ),
    );
    expect(popoverFinder, findsOneWidget);
    expect(current(), '打开页面 · 当前：上滑淡入');
    expect(find.textContaining('上滑淡入 · 卡片打开'), findsWidgets);

    await tapVisible(
      tester,
      find.byKey(
        const ValueKey('motion-target-homeCardOpen-builtin-enter-pop'),
      ),
    );
    expect(popoverFinder, findsOneWidget);
    expect(current(), '打开页面 · 当前：弹起缩放');
    expect(find.textContaining('弹起缩放 · 卡片打开'), findsWidgets);
    expect(
      tester
          .widget<PixelButton>(
            find.byKey(
              const ValueKey('motion-target-homeCardOpen-builtin-enter-pop'),
            ),
          )
          .primary,
      isTrue,
    );
    expect(
      tester
          .widget<PixelButton>(
            find.byKey(
              const ValueKey('motion-target-homeCardOpen-builtin-enter-slide'),
            ),
          )
          .primary,
      isFalse,
    );

    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(popoverFinder, findsNothing);

    await tester.tap(headerAction('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(store.activePreset!.assignments, {
      'homeCardOpen': 'builtin-enter-pop',
    });
    store.dispose();
  });

  testWidgets('编辑旧卡片成品补齐按压并保持组合至少选一个', (tester) async {
    final store = MotionPresetStore(files: _MemoryFiles());
    await store.init();
    const legacy = MotionClip(
      id: 'custom-clip-1',
      name: '旧卡片打开',
      scope: MotionClipScope.cardOpen,
      layers: [MotionClipLayer(effect: MotionEffectKind.scaleFade)],
      durationMs: 180,
      curveKey: 'easeOutCubic',
    );
    final created = await store.createCopy(
      name: '旧方案',
      themeMotion: const DeepseekLightTheme().tokens.motion,
    );
    await store.savePreset(
      created!.copyWith(
        clips: const [legacy],
        assignments: const {'homeCardOpen': 'custom-clip-1'},
      ),
    );
    await pumpPresetPage(tester, store: store);
    await tester.tap(headerAction('特殊位置动画'));
    await tester.pumpAndSettle();

    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-target-edit-homeCardOpen')),
    );
    expect(
      tester
          .widget<PixelButton>(
            find.byKey(const ValueKey('motion-clip-card-effect-press')),
          )
          .primary,
      isTrue,
    );

    // 单一卡片动作不能取消；两个卡片动作可互相增减，剩一个后又不能取消。
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-card-effect-press')),
    );
    expect(
      tester
          .widget<PixelButton>(
            find.byKey(const ValueKey('motion-clip-card-effect-press')),
          )
          .primary,
      isTrue,
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-card-effect-squish')),
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-card-effect-press')),
    );
    expect(
      tester
          .widget<PixelButton>(
            find.byKey(const ValueKey('motion-clip-card-effect-press')),
          )
          .primary,
      isFalse,
    );
    expect(
      tester
          .widget<PixelButton>(
            find.byKey(const ValueKey('motion-clip-card-effect-squish')),
          )
          .primary,
      isTrue,
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-card-effect-squish')),
    );
    expect(
      tester
          .widget<PixelButton>(
            find.byKey(const ValueKey('motion-clip-card-effect-squish')),
          )
          .primary,
      isTrue,
    );

    // 页面进入效果同样保持多选且至少保留一个。
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-effect-scaleFade')),
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-effect-slideFade')),
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-effect-scaleFade')),
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-effect-slideFade')),
    );
    expect(
      tester
          .widget<PixelButton>(
            find.byKey(const ValueKey('motion-clip-effect-slideFade')),
          )
          .primary,
      isTrue,
    );

    await tapVisible(tester, find.byKey(const ValueKey('motion-clip-save')));
    await tester.tap(headerAction('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    final saved = store.activePreset!.clips.single;
    expect(saved.cardLayers.map((layer) => layer.effect), [
      MotionEffectKind.squish,
    ]);
    expect(saved.layers.map((layer) => layer.effect), [
      MotionEffectKind.slideFade,
    ]);
    store.dispose();
  });

  testWidgets('推荐源点击位置可选内置烟花 / 飘雪 / 回弹组合与无动效并保存', (tester) async {
    final store = MotionPresetStore(files: _MemoryFiles());
    await store.init();
    await store.createCopy(
      name: '推荐源方案',
      themeMotion: const DeepseekLightTheme().tokens.motion,
    );
    await pumpPresetPage(tester, store: store);
    await tester.tap(headerAction('特殊位置动画'));
    await tester.pumpAndSettle();

    String current() => tester
        .widget<PixelListRow>(
          find.byKey(const ValueKey('motion-target-row-recommendSourceTap')),
        )
        .subtitle!;
    expect(current(), '点击反馈 · 当前：飘雪');

    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-target-select-recommendSourceTap')),
    );
    expect(
      find.byKey(
        const ValueKey(
          'motion-target-recommendSourceTap-builtin-tap-fireworks',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey('motion-target-recommendSourceTap-builtin-tap-snow'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey('motion-target-recommendSourceTap-builtin-tap-snow-pop'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey(
          'motion-target-recommendSourceTap-builtin-tap-fireworks-pop',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey('motion-target-recommendSourceTap-builtin-tap-none'),
      ),
      findsOneWidget,
    );

    await tapVisible(
      tester,
      find.byKey(
        const ValueKey(
          'motion-target-recommendSourceTap-builtin-tap-fireworks-pop',
        ),
      ),
    );
    expect(current(), '点击反馈 · 当前：烟花回弹');
    expect(find.textContaining('烟花回弹 · 点击反馈 · 烟花 + 回弹'), findsWidgets);
    expect(
      find.byKey(
        const ValueKey(
          'motion-target-recommendSourceTap-builtin-tap-fireworks-pop',
        ),
      ),
      findsOneWidget,
    );

    await tapVisible(
      tester,
      find.byKey(
        const ValueKey('motion-target-recommendSourceTap-builtin-tap-none'),
      ),
    );
    expect(current(), '点击反馈 · 当前：无动效');
    expect(find.textContaining('无动效 · 点击反馈 · 无动画'), findsWidgets);
    await dismissTargetPopover(tester, 'recommendSourceTap');

    await tester.tap(headerAction('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(store.activePreset!.assignments, {
      'recommendSourceTap': 'builtin-tap-none',
    });
    store.dispose();
  });

  testWidgets('推荐源点击可从特殊位置新建拼装并叠加飘雪与回弹', (tester) async {
    final store = MotionPresetStore(files: _MemoryFiles());
    await store.init();
    await store.createCopy(
      name: '推荐源拼装',
      themeMotion: const DeepseekLightTheme().tokens.motion,
    );
    await pumpPresetPage(tester, store: store);
    await tester.tap(headerAction('特殊位置动画'));
    await tester.pumpAndSettle();

    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-target-new-recommendSourceTap')),
    );
    expect(find.text('新建拼装'), findsOneWidget);
    final summary = tester
        .widget<Text>(find.byKey(const ValueKey('motion-clip-editor-summary')))
        .data!;
    expect(summary, contains('点击反馈'));
    expect(summary, contains('飘雪'));
    expect(
      find.byKey(const ValueKey('motion-clip-effect-snow')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('motion-clip-effect-fireworks')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('motion-clip-effect-pop')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('motion-clip-effect-slideFade')),
      findsNothing,
    );
    expect(find.text('点击效果'), findsOneWidget);

    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-effect-pop')),
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('motion-clip-editor-summary')),
          )
          .data!,
      contains('飘雪 + 回弹'),
    );
    await tapVisible(tester, find.byKey(const ValueKey('motion-clip-save')));
    expect(
      tester
          .widget<PixelListRow>(
            find.byKey(const ValueKey('motion-target-row-recommendSourceTap')),
          )
          .subtitle,
      '点击反馈 · 当前：自定义动画 1',
    );
    expect(find.textContaining('飘雪 + 回弹'), findsWidgets);

    await tester.tap(headerAction('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    final preset = store.activePreset!;
    expect(preset.assignments['recommendSourceTap'], preset.clips.single.id);
    expect(preset.clips.single.scope, MotionClipScope.tapFeedback);
    expect(preset.clips.single.layers.map((layer) => layer.effect), [
      MotionEffectKind.snow,
      MotionEffectKind.pop,
    ]);
    expect(preset.clips.single.durationMs, 900);
    store.dispose();
  });

  testWidgets('删除自定义成品后移除应用位置引用并回落默认', (tester) async {
    final store = MotionPresetStore(files: _MemoryFiles());
    await store.init();
    const clip = MotionClip(
      id: 'custom-clip-1',
      name: '临时打开',
      scope: MotionClipScope.cardOpen,
      layers: [MotionClipLayer(effect: MotionEffectKind.scaleFade)],
      cardLayers: [MotionClipLayer(effect: MotionEffectKind.press)],
      durationMs: 180,
      curveKey: 'easeOutCubic',
    );
    final created = await store.createCopy(
      name: '可删除方案',
      themeMotion: const DeepseekLightTheme().tokens.motion,
    );
    await store.savePreset(
      created!.copyWith(
        clips: const [clip],
        assignments: const {
          'homeCardOpen': 'custom-clip-1',
          'homeCardOpen.music': 'custom-clip-1',
          'drawerToggle': 'builtin-drawer-stagger',
        },
      ),
    );
    await pumpPresetPage(tester, store: store);
    await tester.tap(headerAction('特殊位置动画'));
    await tester.pumpAndSettle();

    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-row-delete-custom-clip-1')),
    );
    expect(find.text('删除拼装'), findsOneWidget);
    await tapVisible(
      tester,
      find.descendant(of: find.byType(Dialog), matching: find.text('删除')),
    );
    expect(
      find.byKey(const ValueKey('motion-clip-row-custom-clip-1')),
      findsNothing,
    );
    String current(String key) => tester
        .widget<PixelListRow>(find.byKey(ValueKey('motion-target-row-$key')))
        .subtitle!;
    expect(current('homeCardOpen'), '打开页面 · 当前：弹起缩放');
    expect(current('homeCardOpen.music'), '打开页面 · 当前：跟随默认（弹起缩放）');
    expect(current('drawerToggle'), '打开 / 关闭 · 当前：三线错峰折叠');

    await tester.tap(headerAction('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(store.activePreset!.clips, isEmpty);
    expect(store.activePreset!.assignments, {
      'drawerToggle': 'builtin-drawer-stagger',
    });
    store.dispose();
  });
}

class _MemoryFiles implements AppFiles, BinaryAppFiles {
  final Map<String, String> files = {};

  @override
  Future<String> supportDir() async => '/tmp/clip-page';

  @override
  Future<String> downloadsDir() async => '/tmp/clip-page/downloads';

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
  Future<void> deleteFile(String path) async {
    files.remove(path);
  }

  @override
  Future<List<int>?> readBytes(String path) async => null;

  @override
  Future<List<String>> listFiles(String path) async {
    final prefix = '$path/';
    final names = <String>{};
    for (final key in files.keys) {
      if (!key.startsWith(prefix)) continue;
      final rest = key.substring(prefix.length);
      if (rest.contains('/')) continue;
      names.add(rest);
    }
    return names.toList()..sort();
  }

  @override
  Future<int?> fileSize(String path) async => null;

  @override
  Future<List<String>> listSubdirs(String path) async => const [];

  @override
  Future<void> deleteDir(String path) async {}

  @override
  Future<void> createZip(String zipPath, Map<String, String> entries) async {}
}
