import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/capabilities/files/app_files.dart';
import 'package:toolbox_app/features/themes/motion_preset_controller.dart';
import 'package:toolbox_app/features/themes/motion_preset_page.dart';
import 'package:toolbox_app/ui/ui.dart';

void main() {
  Future<MotionPresetStore> pumpPage(
    WidgetTester tester, {
    Size size = const Size(390, 3000),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    await tester.pumpWidget(
      AppThemeScope(
        theme: const DeepseekLightTheme(),
        child: MaterialApp(home: MotionPresetPage(store: store)),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('当前主题只读，自定义复制全部事件后可编辑、重命名与删除', (tester) async {
    final store = await pumpPage(tester);
    final tokens = const DeepseekLightTheme().tokens;
    expect(find.text('自定义动画'), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-preset-theme')), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-preset-create')), findsOneWidget);
    expect(find.text('重命名'), findsNothing);
    expect(find.text('删除'), findsNothing);

    PixelIcon chipIcon(Key chip, ThemeIcon icon) => tester.widget<PixelIcon>(
      find.descendant(
        of: find.byKey(chip),
        matching: find.byWidgetPredicate(
          (widget) => widget is PixelIcon && widget.icon.data == icon.data,
        ),
      ),
    );
    expect(
      chipIcon(
        const ValueKey('motion-preset-theme'),
        tokens.icons.check,
      ).icon.data,
      tokens.icons.check.data,
    );

    for (final event in MotionEvent.values) {
      expect(
        find.byKey(ValueKey('motion-preset-row-${event.key}')),
        findsOneWidget,
      );
    }
    expect(find.text('档位'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('motion-preset-row-pageExit')));
    await tester.pump();
    expect(find.textContaining('pageExit · slideFade'), findsOneWidget);
    expect(find.text('档位'), findsNothing);
    await tester.pump(const Duration(seconds: 2));

    await tester.tap(find.byKey(const ValueKey('motion-preset-create')));
    await tester.pumpAndSettle();
    expect(find.text('自定义动画'), findsWidgets);
    await tester.enterText(find.byType(TextField), 'Claude 经典');
    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();
    expect(store.presets, hasLength(1));
    expect(store.selectedCustomPreset?.name, 'Claude 经典');
    expect(find.text('Claude 经典'), findsOneWidget);
    expect(find.text('重命名'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('motion-preset-theme')),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is PixelIcon &&
              widget.icon.data == tokens.icons.check.data,
        ),
      ),
      findsNothing,
    );

    await tester.tap(find.byKey(const ValueKey('motion-preset-row-pageEnter')));
    await tester.pump();
    expect(find.text('档位'), findsOneWidget);
    expect(find.text('动画效果'), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-fade')), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-split')), findsNothing);

    final presetId = store.selectedId;
    await tester.tap(find.byKey(const ValueKey('motion-effect-fade')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(
      store
          .presetById(presetId)!
          .recipeFor(MotionEvent.pageEnter, tokens.motion)
          .effect,
      MotionEffectKind.fade,
    );
    expect(find.textContaining('pageEnter · fade · default'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('motion-tier-strong')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(
      store
          .presetById(presetId)!
          .recipeFor(MotionEvent.pageEnter, tokens.motion)
          .tier,
      MotionTier.strong,
    );

    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '迷雾蓝');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(store.presets.first.name, '迷雾蓝');
    expect(find.text('迷雾蓝'), findsOneWidget);

    await tester.tap(find.widgetWithText(PixelButton, '删除').first);
    await tester.pumpAndSettle();
    expect(find.text('删除动画预设'), findsOneWidget);
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('删除')),
    );
    await tester.pumpAndSettle();
    expect(store.presets, isEmpty);
    expect(store.followsTheme, isTrue);
    expect(find.text('重命名'), findsNothing);
    expect(find.text('迷雾蓝'), findsNothing);
    store.dispose();
  });

  testWidgets('全局预设覆盖实际配方，关闭动画时优先级更高', (tester) async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    final base = const DeepseekLightTheme().tokens.motion;
    final created = await store.createCopy(name: '测试', themeMotion: base);
    await store.updateEvent(
      id: created!.id,
      event: MotionEvent.pageEnter,
      effect: MotionEffectKind.fade,
      tier: MotionTier.strong,
      themeMotion: base,
    );

    Future<void> check({
      required bool reduce,
      required Duration expected,
    }) async {
      late MotionRecipe seen;
      late Duration duration;
      await tester.pumpWidget(
        MotionScope(
          reduceMotion: reduce,
          preset: store.activePreset,
          child: AppThemeScope(
            theme: const DeepseekLightTheme(),
            child: MaterialApp(
              home: Builder(
                builder: (context) {
                  seen = motionRecipeFor(context, MotionEvent.pageEnter);
                  duration = motionDurationFor(context, seen);
                  return Text(seen.effect.key);
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(seen.effect, MotionEffectKind.fade);
      expect(seen.tier, MotionTier.strong);
      expect(find.text('fade'), findsOneWidget);
      expect(duration, expected);
    }

    final expected = store.activePreset!
        .recipeFor(MotionEvent.pageEnter, base)
        .duration;
    await check(reduce: false, expected: expected);
    await check(reduce: true, expected: Duration.zero);
    store.dispose();
  });

  testWidgets('自定义预设选择背景效果时主题没有 backgroundMotion 也能显示', (tester) async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    final base = const DeepseekLightTheme().tokens.motion;
    final created = await store.createCopy(name: '雨天', themeMotion: base);
    await store.updateEvent(
      id: created!.id,
      event: MotionEvent.backgroundAmbient,
      effect: MotionEffectKind.rain,
      tier: MotionTier.standard,
      themeMotion: base,
    );
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        preset: store.activePreset,
        child: AppThemeScope(
          theme: const DeepseekLightTheme(),
          child: const MaterialApp(
            home: Scaffold(
              body: Stack(
                fit: StackFit.expand,
                children: [CheckerBackground()],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(PixelRain), findsOneWidget);
    store.dispose();
  });
}

class _MemoryFiles implements AppFiles {
  final Map<String, String> files = {};

  @override
  Future<String> supportDir() async => '/tmp/preset-page';

  @override
  Future<String> downloadsDir() async => '/tmp/preset-page/downloads';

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
