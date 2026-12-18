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

  Finder dialogText(String label) =>
      find.descendant(of: find.byType(Dialog), matching: find.text(label));

  Future<MotionPresetStore> pumpPage(
    WidgetTester tester, {
    Size size = const Size(390, 3000),
    MotionPresetStore? store,
    TextScaler textScaler = TextScaler.noScaling,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final actual = store ?? MotionPresetStore(files: _MemoryFiles());
    if (store == null) await actual.init();
    await tester.pumpWidget(
      AppThemeScope(
        theme: const DeepseekLightTheme(),
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: child!,
          ),
          home: MotionPresetPage(store: actual),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return actual;
  }

  Finder backButton() => find.byWidgetPredicate(
    (widget) => widget is PixelIconButton && widget.label == '返回',
  );

  Future<void> pumpPushedPage(
    WidgetTester tester,
    MotionPresetStore store,
  ) async {
    tester.view.physicalSize = const Size(390, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppThemeScope(
        theme: const DeepseekLightTheme(),
        child: MaterialApp(
          home: Builder(
            builder: (context) => Center(
              child: TextButton(
                key: const ValueKey('open-motion-preset'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => MotionPresetPage(store: store),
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
    await tester.tap(find.byKey(const ValueKey('open-motion-preset')));
    await tester.pumpAndSettle();
  }

  testWidgets('主题默认只读，自定义创建先进入草稿，保存后才生效', (tester) async {
    final store = await pumpPage(tester);
    final tokens = const DeepseekLightTheme().tokens;
    expect(find.text('自定义动画'), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-preset-theme')), findsOneWidget);
    expect(find.text('主题默认'), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-preset-create')), findsOneWidget);
    expect(find.text('重命名'), findsNothing);
    expect(find.text('保存'), findsNothing);
    expect(headerAction('自定义动画'), findsOneWidget);
    expect(headerAction('编辑'), findsNothing);

    await tester.tap(headerAction('自定义动画'));
    await tester.pumpAndSettle();
    expect(find.text('新建动画预设'), findsOneWidget);
    expect(find.text('复制当前预设的全部事件动画效果'), findsOneWidget);
    await tester.tap(dialogText('取消'));
    await tester.pumpAndSettle();

    PixelIcon? chipCheck(Key chip) {
      final finder = find.descendant(
        of: find.byKey(chip),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is PixelIcon &&
              widget.icon.data == tokens.icons.check.data,
        ),
      );
      return finder.evaluate().isEmpty
          ? null
          : tester.widget<PixelIcon>(finder);
    }

    expect(chipCheck(const ValueKey('motion-preset-theme')), isNotNull);
    for (final event in MotionEvent.values) {
      expect(
        find.byKey(ValueKey('motion-preset-row-${event.key}')),
        findsOneWidget,
      );
    }
    expect(find.text('档位'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('motion-preset-row-pageExit')));
    await tester.pump();
    expect(find.textContaining('pageExit · fade'), findsOneWidget);
    expect(find.text('档位'), findsNothing);
    await tester.pump(const Duration(seconds: 2));

    // 新建只生成未保存草稿，保存前不会出现在 store，也不会改动全局预设。
    await tester.tap(find.byKey(const ValueKey('motion-preset-create')));
    await tester.pumpAndSettle();
    expect(find.text('新建动画预设'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Claude 经典');
    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();
    expect(store.presets, isEmpty);
    expect(store.followsTheme, isTrue);
    expect(find.text('Claude 经典'), findsOneWidget);
    expect(find.text('重命名'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);
    expect(find.text('保存'), findsOneWidget);
    expect(find.text('取消'), findsOneWidget);
    expect(headerAction('自定义动画'), findsNothing);
    expect(headerAction('编辑'), findsNothing);
    expect(chipCheck(const ValueKey('motion-preset-theme')), isNull);
    expect(chipCheck(const ValueKey('motion-preset-custom-1')), isNotNull);

    // 编辑期间预设胶囊被锁住，点击不会离开草稿。
    await tester.tap(find.byKey(const ValueKey('motion-preset-theme')));
    await tester.pump();
    expect(find.text('保存'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('motion-preset-row-pageEnter')));
    await tester.pump();
    expect(find.text('档位'), findsOneWidget);
    expect(find.text('动画效果'), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-fade')), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-effect-split')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('motion-effect-fade')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('pageEnter · fade · soft'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('motion-tier-strong')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('pageEnter · fade · strong'), findsOneWidget);

    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '迷雾蓝');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('迷雾蓝'), findsOneWidget);
    expect(store.presets, isEmpty);

    // 取消新建草稿：先确认；继续编辑保留草稿，不保存才丢弃并回到当前主题。
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('保存预设？'), findsOneWidget);
    expect(find.text('新建的预设尚未保存。'), findsOneWidget);
    await tester.tap(dialogText('继续编辑'));
    await tester.pumpAndSettle();
    expect(find.text('保存预设？'), findsNothing);
    expect(find.text('保存'), findsOneWidget);
    expect(find.text('迷雾蓝'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(dialogText('不保存'));
    await tester.pumpAndSettle();
    expect(find.text('保存'), findsNothing);
    expect(find.text('迷雾蓝'), findsNothing);
    expect(store.presets, isEmpty);
    expect(store.followsTheme, isTrue);
    expect(chipCheck(const ValueKey('motion-preset-theme')), isNotNull);
    expect(find.textContaining('pageEnter · fade · strong'), findsNothing);

    // 再新建并保存：保存后才加入 store、选中并退出编辑。
    await tester.tap(find.byKey(const ValueKey('motion-preset-create')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Claude 经典');
    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(store.presets, hasLength(1));
    expect(store.selectedCustomPreset?.name, 'Claude 经典');
    expect(find.text('保存'), findsNothing);
    expect(find.text('档位'), findsNothing);
    expect(headerAction('自定义动画'), findsOneWidget);
    expect(headerAction('编辑'), findsOneWidget);
    expect(
      store.presets.first
          .recipeFor(MotionEvent.pageEnter, tokens.motion)
          .effect,
      MotionEffectKind.fade,
    );

    // 非编辑状态再次编辑：重命名和事件修改都是草稿，保存后生效。
    await tester.tap(headerAction('编辑'));
    await tester.pumpAndSettle();
    expect(find.text('保存'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('motion-preset-row-pageEnter')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('motion-effect-fade')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '迷雾蓝');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(store.presets.first.name, 'Claude 经典');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(store.presets.first.name, '迷雾蓝');
    expect(
      store.presets.first
          .recipeFor(MotionEvent.pageEnter, tokens.motion)
          .effect,
      MotionEffectKind.fade,
    );
    expect(find.text('档位'), findsNothing);

    // 删除：确认后立即删除并回到当前主题。
    await tester.tap(headerAction('编辑'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PixelButton, '删除').first);
    await tester.pumpAndSettle();
    expect(find.text('删除动画预设'), findsOneWidget);
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('删除')),
    );
    await tester.pumpAndSettle();
    expect(store.presets, isEmpty);
    expect(store.followsTheme, isTrue);
    expect(find.text('保存'), findsNothing);
    expect(find.text('迷雾蓝'), findsNothing);
    store.dispose();
  });

  testWidgets('新建草稿取消或退出页面可保存预设', (tester) async {
    final store = MotionPresetStore(files: _MemoryFiles());
    await store.init();
    await pumpPushedPage(tester, store);
    expect(find.text('自定义动画'), findsOneWidget);

    // 退出页面：继续编辑留在当前页；再次退出选择保存，保存成功后才返回。
    await tester.tap(headerAction('自定义动画'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '退出保存');
    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();
    expect(store.presets, isEmpty);

    await tester.tap(backButton());
    await tester.pumpAndSettle();
    expect(find.text('保存预设？'), findsOneWidget);
    expect(find.text('新建的预设尚未保存。'), findsOneWidget);
    await tester.tap(dialogText('继续编辑'));
    await tester.pumpAndSettle();
    expect(find.text('自定义动画'), findsOneWidget);
    expect(find.text('保存'), findsOneWidget);

    await tester.tap(backButton());
    await tester.pumpAndSettle();
    await tester.tap(dialogText('保存'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('open-motion-preset')), findsOneWidget);
    expect(store.presets.single.name, '退出保存');
    store.dispose();
  });

  testWidgets('新建草稿取消选择不保存，退出页面选择不保存也不落盘', (tester) async {
    final store = MotionPresetStore(files: _MemoryFiles());
    await store.init();
    await pumpPushedPage(tester, store);

    await tester.tap(headerAction('自定义动画'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '放弃退出');
    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();
    await tester.tap(backButton());
    await tester.pumpAndSettle();
    await tester.tap(dialogText('不保存'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('open-motion-preset')), findsOneWidget);
    expect(store.presets, isEmpty);
    store.dispose();
  });

  testWidgets('编辑已有预设未修改直接取消，修改后取消确认保存', (tester) async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    final preset = store.newDraft(
      name: '已有预设',
      themeMotion: const DeepseekLightTheme().tokens.motion,
    );
    await store.savePreset(preset);
    await pumpPage(tester, store: store);

    // 未修改：直接取消，不弹确认。
    await tester.tap(headerAction('编辑'));
    await tester.pumpAndSettle();
    expect(find.text('保存'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('保存预设？'), findsNothing);
    expect(find.text('保存'), findsNothing);
    expect(store.presets.single.name, '已有预设');

    // 修改后取消：继续编辑保留修改；再次取消可选择保存。
    await tester.tap(headerAction('编辑'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '改名预设');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(store.presets.single.name, '已有预设');

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('保存预设？'), findsOneWidget);
    expect(find.text('修改尚未保存。'), findsOneWidget);
    await tester.tap(dialogText('继续编辑'));
    await tester.pumpAndSettle();
    expect(find.text('保存'), findsOneWidget);
    expect(store.presets.single.name, '已有预设');

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(dialogText('保存'));
    await tester.pumpAndSettle();
    expect(find.text('保存'), findsNothing);
    expect(store.presets.single.name, '改名预设');
    store.dispose();
  });

  testWidgets('编辑已有预设修改后不保存退出，恢复原预设', (tester) async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    final preset = store.newDraft(
      name: '原预设',
      themeMotion: const DeepseekLightTheme().tokens.motion,
    );
    await store.savePreset(preset);
    await pumpPage(tester, store: store);

    await tester.tap(headerAction('编辑'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '临时改名');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(dialogText('不保存'));
    await tester.pumpAndSettle();
    expect(find.text('保存'), findsNothing);
    expect(store.presets.single.name, '原预设');
    store.dispose();
  });

  testWidgets('预设超过两行时最后一项变成更多，隐藏预设可从更多中选择', (tester) async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    final base = const DeepseekLightTheme().tokens.motion;
    for (var index = 1; index <= 8; index += 1) {
      final draft = store.newDraft(name: '预设名称$index', themeMotion: base);
      await store.savePreset(draft);
    }
    await pumpPage(
      tester,
      size: const Size(390, 844),
      store: store,
      textScaler: const TextScaler.linear(1.2),
    );
    final moreFinder = find.byKey(const ValueKey('motion-preset-more'));
    expect(moreFinder, findsOneWidget);
    expect(find.byKey(const ValueKey('motion-preset-create')), findsNothing);
    expect(headerAction('自定义动画'), findsOneWidget);

    // 「更多」必须在第二行，不能被挤到第三行。
    final chipTops = tester
        .widgetList<GestureDetector>(
          find.byWidgetPredicate(
            (widget) =>
                widget is GestureDetector &&
                widget.key is ValueKey<String> &&
                (widget.key! as ValueKey<String>).value.startsWith(
                  'motion-preset-',
                ),
          ),
        )
        .map(
          (widget) =>
              tester.getTopLeft(find.byKey(widget.key!)).dy.roundToDouble(),
        )
        .toSet();
    expect(chipTops.length, 2);
    expect(
      tester.getTopLeft(moreFinder).dy.roundToDouble(),
      chipTops.reduce((a, b) => a > b ? a : b),
    );

    await tester.tap(moreFinder);
    await tester.pumpAndSettle();
    expect(find.text('更多动画预设'), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-more-create')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(PixelListRow),
      ),
      findsNothing,
    );
    final moreChips = find.byWidgetPredicate(
      (widget) =>
          widget is GestureDetector &&
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith(
            'motion-more-preset-',
          ),
    );
    expect(moreChips, findsWidgets);
    final moreRows = tester
        .widgetList<GestureDetector>(moreChips)
        .map(
          (widget) =>
              tester.getTopLeft(find.byKey(widget.key!)).dy.roundToDouble(),
        )
        .toSet();
    expect(moreRows.length, lessThan(moreChips.evaluate().length));

    Finder? hidden;
    String? hiddenId;
    for (var index = 1; index <= 8; index += 1) {
      final finder = find.byKey(ValueKey('motion-more-preset-custom-$index'));
      if (finder.evaluate().isNotEmpty) {
        hidden = finder;
        hiddenId = 'custom-$index';
        break;
      }
    }
    expect(hidden, isNotNull);
    await tester.tap(hidden!);
    await tester.pumpAndSettle();
    expect(store.selectedId, hiddenId);
    expect(find.text('更多动画预设'), findsNothing);

    // 编辑状态下「更多」仍然可用。
    await tester.tap(headerAction('编辑'));
    await tester.pumpAndSettle();
    expect(find.text('保存'), findsOneWidget);
    await tester.tap(moreFinder);
    await tester.pumpAndSettle();
    expect(find.text('更多动画预设'), findsOneWidget);
    expect(find.byKey(const ValueKey('motion-more-create')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('motion-more-create')));
    await tester.pumpAndSettle();
    expect(find.text('新建动画预设'), findsOneWidget);
    expect(find.text('复制当前预设的全部事件动画效果'), findsOneWidget);
    await tester.tap(dialogText('取消'));
    await tester.pumpAndSettle();
    store.dispose();
  });

  testWidgets('创建与重命名会拒绝同名和内置名称', (tester) async {
    final store = await pumpPage(tester);

    await tester.tap(headerAction('自定义动画'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '重名');
    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(store.presets.single.name, '重名');

    await tester.tap(headerAction('自定义动画'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '重名');
    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();
    expect(find.text('已有同名预设'), findsOneWidget);
    expect(find.text('复制当前预设的全部事件动画效果'), findsOneWidget);
    expect(store.presets, hasLength(1));
    await tester.tap(dialogText('取消'));
    await tester.pumpAndSettle();

    await tester.tap(headerAction('编辑'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '主题默认');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('「主题默认」是内置预设名称'), findsOneWidget);
    expect(find.text('重命名动画预设'), findsOneWidget);
    await tester.tap(dialogText('取消'));
    await tester.pumpAndSettle();
    expect(find.text('保存'), findsOneWidget);
    expect(store.presets.single.name, '重名');
    store.dispose();
  });

  testWidgets('编辑中可切换其他预设，未保存修改先确认', (tester) async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    final base = const DeepseekLightTheme().tokens.motion;
    final a = store.newDraft(name: '预设 A', themeMotion: base);
    await store.savePreset(a);
    final b = store.newDraft(name: '预设 B', themeMotion: base);
    await store.savePreset(b);
    await store.select(a.id);
    await pumpPage(tester, store: store);

    await tester.tap(headerAction('编辑'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('motion-preset-row-pageEnter')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('motion-effect-fade')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));

    await tester.tap(
      find.byKey(const ValueKey('motion-preset-builtin-lively')),
    );
    await tester.pump();
    expect(store.selectedId, a.id);
    expect(find.text('保存'), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('motion-preset-${b.id}')));
    await tester.pumpAndSettle();
    expect(find.text('放弃未保存的修改？'), findsOneWidget);
    await tester.tap(find.text('继续编辑'));
    await tester.pumpAndSettle();
    expect(store.selectedId, a.id);
    expect(find.text('保存'), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('motion-preset-${b.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('放弃'));
    await tester.pumpAndSettle();
    expect(store.selectedId, b.id);
    expect(find.text('保存'), findsOneWidget);
    expect(find.text('档位'), findsNothing);

    // 编辑中主题默认仍不可切走。
    await tester.tap(find.byKey(const ValueKey('motion-preset-theme')));
    await tester.pump();
    expect(store.selectedId, b.id);
    expect(find.text('保存'), findsOneWidget);

    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(store.selectedId, b.id);
    expect(find.text('保存'), findsNothing);
    store.dispose();
  });

  testWidgets('通用内置预设只读可选，编辑自定义预设时内置预设不可切走', (tester) async {
    final store = await pumpPage(tester);
    expect(
      find.byKey(const ValueKey('motion-preset-builtin-brief')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('motion-preset-builtin-lively')),
      findsOneWidget,
    );
    expect(find.text('轻简'), findsOneWidget);
    expect(find.text('灵动'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('motion-preset-builtin-lively')),
    );
    await tester.pumpAndSettle();
    expect(store.selectedId, 'builtin-lively');
    expect(store.activePreset?.name, '灵动');
    expect(headerAction('自定义动画'), findsOneWidget);
    expect(headerAction('编辑'), findsNothing);
    expect(
      find.textContaining('pageEnter · slideFade · strong'),
      findsOneWidget,
    );
    expect(find.text('档位'), findsNothing);

    // 新建自定义预设进入编辑后，内置预设胶囊禁用，不能切去编辑它。
    await tester.tap(headerAction('自定义动画'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '自定义 1');
    await tester.tap(find.text('创建'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('motion-preset-builtin-brief')));
    await tester.pump();
    expect(store.selectedId, 'builtin-lively');
    expect(find.text('保存'), findsOneWidget);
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

class _MemoryFiles implements AppFiles, BinaryAppFiles {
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
