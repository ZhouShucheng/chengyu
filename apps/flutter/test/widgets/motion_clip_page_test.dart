import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/capabilities/files/app_files.dart';
import 'package:toolbox_app/features/themes/motion_preset_controller.dart';
import 'package:toolbox_app/features/themes/motion_preset_page.dart';
import 'package:toolbox_app/ui/ui.dart';

void main() {
  Finder headerAction(String label) => find.byWidgetPredicate(
    (widget) => widget is PixelIconButton && widget.label == label,
  );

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

  Future<void> enterField(WidgetTester tester, String key, String text) async {
    final field = find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.byType(TextField),
    );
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

  testWidgets('当前主题只读查看两个操作的内置动画成品并试播', (tester) async {
    final store = await pumpPresetPage(tester);
    await tester.tap(headerAction('动画成品'));
    await tester.pumpAndSettle();

    expect(find.text('操作动画'), findsOneWidget);
    expect(find.text('控件专属'), findsOneWidget);
    expect(find.text('当前预设只读，选择自定义预设并进入编辑后可调整。'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('motion-clip-homeCardOpen-builtin-enter-pop')),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey('motion-clip-homeCardOpen-builtin-enter-slide'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey('motion-clip-drawerToggle-builtin-drawer-fold-x'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey('motion-clip-drawerToggle-builtin-drawer-stagger'),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('motion-operation-current-homeCardOpen')),
          )
          .data,
      '当前：弹起缩放',
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('motion-operation-current-drawerToggle')),
          )
          .data,
      '当前：三线收拢成 X',
    );
    expect(headerAction('新建动画'), findsNothing);
    expect(
      find.byKey(const ValueKey('motion-clip-copy-homeCardOpen')),
      findsNothing,
    );

    await tapVisible(
      tester,
      find.byKey(
        const ValueKey('motion-clip-homeCardOpen-builtin-enter-slide'),
      ),
    );
    expect(find.textContaining('上滑淡入 · 进入动画'), findsWidgets);
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('motion-operation-current-homeCardOpen')),
          )
          .data,
      '当前：弹起缩放',
    );

    await tapVisible(
      tester,
      find.byKey(
        const ValueKey('motion-clip-drawerToggle-builtin-drawer-stagger'),
      ),
    );
    expect(find.textContaining('三线错峰折叠 · 侧边栏开关'), findsWidgets);
    expect(find.textContaining('三线错峰折叠'), findsWidgets);
    expect(tester.takeException(), isNull);
    expect(store.presets, isEmpty);
    store.dispose();
  });

  testWidgets('自定义预设里给两个操作选择内置动画并保存持久化', (tester) async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    final created = await store.createCopy(
      name: '我的方案',
      themeMotion: const DeepseekLightTheme().tokens.motion,
    );
    await pumpPresetPage(tester, store: store);
    await tester.tap(headerAction('动画成品'));
    await tester.pumpAndSettle();

    // 选中自定义预设时打开动画成品会自动进入草稿编辑。
    expect(headerAction('新建动画'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('motion-clip-copy-homeCardOpen')),
      findsOneWidget,
    );

    await tapVisible(
      tester,
      find.byKey(
        const ValueKey('motion-clip-homeCardOpen-builtin-enter-slide'),
      ),
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('motion-operation-current-homeCardOpen')),
          )
          .data,
      '当前：上滑淡入',
    );
    await tapVisible(
      tester,
      find.byKey(
        const ValueKey('motion-clip-drawerToggle-builtin-drawer-stagger'),
      ),
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('motion-operation-current-drawerToggle')),
          )
          .data,
      '当前：三线错峰折叠',
    );

    await tester.tap(headerAction('返回'));
    await tester.pumpAndSettle();
    expect(find.text('保存'), findsOneWidget);
    expect(find.text('取消'), findsOneWidget);
    // 保存前 store 里还是旧配置。
    expect(store.activePreset!.assignments, isEmpty);

    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(store.activePreset!.id, created!.id);
    expect(store.activePreset!.assignments, {
      'homeCardOpen': 'builtin-enter-slide',
      'drawerToggle': 'builtin-drawer-stagger',
    });

    final reloaded = MotionPresetStore(files: files);
    await reloaded.init();
    expect(reloaded.activePreset!.assignments, {
      'homeCardOpen': 'builtin-enter-slide',
      'drawerToggle': 'builtin-drawer-stagger',
    });
    reloaded.dispose();
    store.dispose();
  });

  testWidgets('复制内置动画调整档位 / 强度 / 时长 / 曲线并组合多个效果', (tester) async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    await store.createCopy(
      name: '复制方案',
      themeMotion: const DeepseekLightTheme().tokens.motion,
    );
    await pumpPresetPage(tester, store: store);
    await tester.tap(headerAction('动画成品'));
    await tester.pumpAndSettle();

    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-copy-homeCardOpen')),
    );
    expect(find.text('复制并调整'), findsOneWidget);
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
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-effect-slideFade')),
    );
    await tapVisible(tester, find.byKey(const ValueKey('motion-clip-save')));

    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('motion-operation-current-homeCardOpen')),
          )
          .data,
      '当前：自定义动画 1',
    );
    await scrollTo(
      tester,
      find.byKey(const ValueKey('motion-clip-row-custom-clip-1')),
    );
    expect(
      find.byKey(const ValueKey('motion-clip-row-custom-clip-1')),
      findsOneWidget,
    );
    expect(find.textContaining('自定义动画 1 · 进入动画'), findsWidgets);

    await tester.tap(headerAction('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    final preset = store.activePreset!;
    expect(preset.assignments['homeCardOpen'], 'custom-clip-1');
    final clip = preset.clips.single;
    expect(clip.id, 'custom-clip-1');
    expect(clip.scope, MotionClipScope.enter);
    expect(clip.tier, MotionTier.strong);
    expect(clip.strength, 1.25);
    expect(clip.durationMs, 320);
    expect(clip.curveKey, 'easeOutBack');
    expect(clip.layers.map((layer) => layer.effect).toSet(), {
      MotionEffectKind.scaleFade,
      MotionEffectKind.slideFade,
    });
    store.dispose();
  });

  testWidgets('从白名单效果拼装控件动画、绑定到具体按钮并保存', (tester) async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    await store.createCopy(
      name: '拼装方案',
      themeMotion: const DeepseekLightTheme().tokens.motion,
    );
    await pumpPresetPage(tester, store: store);
    await tester.tap(headerAction('动画成品'));
    await tester.pumpAndSettle();

    await tester.tap(headerAction('新建动画'));
    await tester.pumpAndSettle();
    expect(find.text('新建动画'), findsOneWidget);
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-scope-control')),
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-effect-squish')),
    );
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-effect-sink')),
    );

    // 名称不能与内置动画重名，也不能为空。
    await enterField(tester, 'motion-clip-editor-name', '按压');
    await tapVisible(tester, find.byKey(const ValueKey('motion-clip-save')));
    expect(find.text('「按压」是内置动画名称'), findsOneWidget);
    await enterField(tester, 'motion-clip-editor-name', '三重按压');
    await enterField(tester, 'motion-clip-editor-duration', 'abc');
    await tapVisible(tester, find.byKey(const ValueKey('motion-clip-save')));
    expect(find.text('时长请输入 0–2000 毫秒'), findsOneWidget);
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
      find.byKey(const ValueKey('motion-binding-parse.submit')),
    );
    expect(find.byType(Dialog), findsOneWidget);
    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-bind-parse.submit-custom-clip-1')),
    );
    expect(find.byType(Dialog), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('motion-binding-row-parse.submit')),
        matching: find.textContaining('三重按压'),
      ),
      findsOneWidget,
    );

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

  testWidgets('删除自定义成品后移除操作与控件引用并回落默认', (tester) async {
    final store = MotionPresetStore(files: _MemoryFiles());
    await store.init();
    const clip = MotionClip(
      id: 'custom-clip-1',
      name: '临时按压',
      scope: MotionClipScope.control,
      layers: [MotionClipLayer(effect: MotionEffectKind.squish)],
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
        assignments: const {'homeCardOpen': 'builtin-enter-slide'},
        bindings: const {'parse.submit': 'custom-clip-1'},
      ),
    );
    await pumpPresetPage(tester, store: store);
    await tester.tap(headerAction('动画成品'));
    await tester.pumpAndSettle();

    await tapVisible(
      tester,
      find.byKey(const ValueKey('motion-clip-row-delete-custom-clip-1')),
    );
    expect(find.text('删除动画成品'), findsOneWidget);
    await tapVisible(
      tester,
      find.descendant(of: find.byType(Dialog), matching: find.text('删除')),
    );
    expect(
      find.byKey(const ValueKey('motion-clip-row-custom-clip-1')),
      findsNothing,
    );
    expect(find.text('还没有自定义成品，可以复制内置动画调整，或用右上角「新建动画」拼装。'), findsOneWidget);
    expect(
      tester
          .widget<Text>(
            find.byKey(const ValueKey('motion-operation-current-homeCardOpen')),
          )
          .data,
      '当前：上滑淡入',
    );

    await tester.tap(headerAction('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(store.activePreset!.clips, isEmpty);
    expect(store.activePreset!.bindings, isEmpty);
    expect(store.activePreset!.assignments, {
      'homeCardOpen': 'builtin-enter-slide',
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
