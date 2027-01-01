import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/app/app_shell.dart';
import 'package:chengyu_app/features/bookmarks/bookmarks_page.dart';
import 'package:chengyu_app/core/home/home_edit_method.dart';
import 'package:chengyu_app/core/home/home_tile.dart';
import 'package:chengyu_app/features/home/home_hub.dart';
import 'package:chengyu_app/features/home/home_layout_store.dart';
import 'package:chengyu_app/features/home/home_module.dart';
import 'package:chengyu_app/features/home/home_overview_page.dart';
import 'package:chengyu_app/ui/ui.dart';

const _defaults = [
  HomeTile(id: 'parse', size: HomeTileSize.wide),
  HomeTile(id: 'music'),
  HomeTile(id: 'ledger', shape: HomeTileShape.cut),
  HomeTile(id: 'notes', size: HomeTileSize.wide),
];

void main() {
  List<HomeModule> buildModules() => [
    HomeModule(
      id: 'notes',
      title: '笔记',
      icon: (tokens) => tokens.icons.notes,
      builder: (context, scope) => const Center(child: Text('page-notes')),
    ),
    HomeModule(
      id: 'home',
      title: '首页',
      icon: (tokens) => tokens.icons.home,
      builder: (context, scope) => HomeOverviewPage(
        modules: scope.modules,
        store: scope.store,
        onOpenModule: scope.openModule,
      ),
    ),
    HomeModule(
      id: 'parse',
      title: '解析',
      icon: (tokens) => tokens.icons.link,
      builder: (context, scope) => const Center(child: Text('page-parse')),
    ),
    HomeModule(
      id: 'music',
      title: '音乐',
      icon: (tokens) => tokens.icons.music,
      builder: (context, scope) => const Center(child: Text('page-music')),
    ),
    HomeModule(
      id: 'ledger',
      title: '记账',
      icon: (tokens) => tokens.icons.ledger,
      builder: (context, scope) => const Center(child: Text('page-ledger')),
    ),
  ];

  Future<({HomeLayoutStore store, List<HomeModule> modules})> pumpHub(
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = HomeLayoutStore(
      sink: _MemoryLayoutSink(),
      defaults: _defaults,
    );
    await store.init();
    final modules = buildModules();
    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: AppUiScope(
          slots: AppUiSlots.empty,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              body: SafeArea(
                child: HomeHub(modules: modules, layoutStore: store),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (store: store, modules: modules);
  }

  double currentPage(WidgetTester tester) =>
      tester.widget<PageView>(find.byType(PageView)).controller!.page!;

  testWidgets('顶部模块栏按顺序展示，点击与左右滑动切换页面', (tester) async {
    final data = await pumpHub(tester);
    final tabs = tester.widget<PixelTopTabs>(find.byType(PixelTopTabs));
    expect(tabs.labels, ['笔记', '首页', '解析', '音乐', '记账']);
    expect(tabs.selected, 1);
    expect(currentPage(tester), 1);
    final revealEvents = tester
        .widgetList<MotionReplay>(find.byType(MotionReplay))
        .where(
          (widget) =>
              widget.trigger == MotionTriggerKind.routeEnter &&
              widget.target?.anchorId == MotionAnchorIds.homeCard,
        );
    expect(revealEvents, isNotEmpty);

    await tester.tap(find.byKey(const ValueKey('top-tab-2')));
    await tester.pumpAndSettle();
    expect(currentPage(tester), 2);
    expect(find.text('page-parse'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('top-tab-1')));
    await tester.pumpAndSettle();
    expect(currentPage(tester), 1);

    await tester.drag(find.byType(PageView), const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(currentPage(tester), 2);

    await tester.drag(find.byType(PageView), const Offset(320, 0));
    await tester.pumpAndSettle();
    expect(currentPage(tester), 1);
    data.store.dispose();
  });

  testWidgets('首页磁贴点击进入模块，铅笔进入编辑并调整尺寸形状 / 重置', (tester) async {
    final data = await pumpHub(tester);
    await tester.tap(find.byKey(const ValueKey('home-tile-music')));
    await tester.pumpAndSettle();
    expect(currentPage(tester), 3);
    expect(find.text('page-music'), findsOneWidget);
    final reveal = tester.widget<MotionReplay>(
      find
          .ancestor(
            of: find.text('page-music'),
            matching: find.byType(MotionReplay),
          )
          .first,
    );
    expect(reveal.trigger, MotionTriggerKind.routeEnter);
    expect(reveal.target?.anchorId, MotionAnchorIds.homeCard);
    expect(reveal.signal, isNot(-1));

    await tester.tap(find.byKey(const ValueKey('top-tab-1')));
    await tester.pumpAndSettle();
    expect(currentPage(tester), 1);

    // 默认只开启显示图标：长按不进入编辑，铅笔为透明底。
    final editToggle = find.byKey(const ValueKey('home-edit-toggle'));
    expect(tester.widget<PixelIconButton>(editToggle).transparent, isTrue);
    await tester.longPress(find.byKey(const ValueKey('home-tile-parse')));
    await tester.pumpAndSettle();
    expect(data.store.editing, isFalse);
    await tester.tap(find.byKey(const ValueKey('top-tab-1')));
    await tester.pumpAndSettle();

    await tester.tap(editToggle);
    await tester.pumpAndSettle();
    expect(data.store.editing, isTrue);
    expect(editToggle, findsOneWidget);
    expect(find.byKey(const ValueKey('home-reset-layout')), findsOneWidget);
    expect(find.text('尺寸'), findsOneWidget);
    expect(find.text('形状'), findsOneWidget);

    // 尺寸与形状选项按多列排列，不再一项占满一行。
    final size11 = tester.getCenter(find.text('1×1'));
    final size41 = tester.getCenter(find.text('4×1'));
    final size12 = tester.getCenter(find.text('1×2'));
    expect(size11.dy, closeTo(size41.dy, 1.0));
    expect(size12.dy, greaterThan(size11.dy));
    final shapeRounded = tester.getCenter(find.text('圆角'));
    final shapeCircle = tester.getCenter(find.text('圆形'));
    expect(shapeRounded.dy, closeTo(shapeCircle.dy, 1.0));

    await tester.tap(find.text('圆形'));
    await tester.pumpAndSettle();
    expect(
      data.store.tiles.firstWhere((tile) => tile.id == 'parse').shape,
      HomeTileShape.circle,
    );

    await tester.tap(find.text('3×3'));
    await tester.pumpAndSettle();
    expect(
      data.store.tiles.firstWhere((tile) => tile.id == 'parse').size,
      HomeTileSize.threeByThree,
    );

    // 编辑态禁用左右滑动。
    final pageView = tester.widget<PageView>(find.byType(PageView));
    expect(pageView.physics, isA<NeverScrollableScrollPhysics>());
    await tester.drag(find.byType(PageView), const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(currentPage(tester), 1);

    await tester.tap(find.byKey(const ValueKey('home-reset-layout')));
    await tester.pumpAndSettle();
    final resetParse = data.store.tiles.firstWhere(
      (tile) => tile.id == 'parse',
    );
    expect(resetParse.size, HomeTileSize.wide);
    expect(resetParse.shape, HomeTileShape.rounded);

    await tester.tap(find.byKey(const ValueKey('home-edit-toggle')));
    await tester.pumpAndSettle();
    expect(data.store.editing, isFalse);
    expect(find.text('尺寸'), findsNothing);
    data.store.dispose();
  });

  testWidgets('编辑态拖拽磁贴可调整顺序', (tester) async {
    final data = await pumpHub(tester);
    await tester.tap(find.byKey(const ValueKey('home-edit-toggle')));
    await tester.pumpAndSettle();
    final start = tester.getCenter(
      find.byKey(const ValueKey('home-tile-parse')),
    );
    final end = tester.getCenter(
      find.byKey(const ValueKey('home-tile-ledger')),
    );
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 650));
    await gesture.moveTo(end);
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(data.store.tiles.map((tile) => tile.id), [
      'music',
      'ledger',
      'parse',
      'notes',
    ]);
    data.store.dispose();
  });

  testWidgets('开启长按编辑后长按磁贴进入编辑并选中该磁贴', (tester) async {
    final data = await pumpHub(tester);
    data.store.toggleEditMethod(HomeEditMethod.longPress);
    await tester.pumpAndSettle();
    await tester.longPress(find.byKey(const ValueKey('home-tile-ledger')));
    await tester.pumpAndSettle();
    expect(data.store.editing, isTrue);
    expect(data.store.selectedId, 'ledger');
    final toggle = tester.widget<PixelIconButton>(
      find.byKey(const ValueKey('home-edit-toggle')),
    );
    expect(toggle.icon.data, defaultTheme.tokens.icons.check.data);

    await tester.tap(find.byKey(const ValueKey('home-edit-toggle')));
    await tester.pumpAndSettle();
    expect(data.store.editing, isFalse);
    data.store.dispose();
  });

  testWidgets('下拉编辑默认关闭，开启后隐藏铅笔并可下拉进入编辑', (tester) async {
    final data = await pumpHub(tester);
    final homeList = find.descendant(
      of: find.byType(HomeOverviewPage),
      matching: find.byType(ListView),
    );
    final scrollable = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(HomeOverviewPage),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        ),
      ),
    );
    expect(scrollable.position.maxScrollExtent, 0);

    // 默认只显示图标：下拉不触发编辑。
    await tester.drag(homeList, const Offset(0, 120));
    await tester.pumpAndSettle();
    expect(data.store.editing, isFalse);

    data.store.toggleEditMethod(HomeEditMethod.pull);
    data.store.toggleEditMethod(HomeEditMethod.icon);
    await tester.pumpAndSettle();
    expect(data.store.editMethods, {HomeEditMethod.pull});
    expect(find.byKey(const ValueKey('home-edit-toggle')), findsNothing);

    // 未超过阈值不触发。
    await tester.drag(homeList, const Offset(0, 20));
    await tester.pumpAndSettle();
    expect(data.store.editing, isFalse);

    await tester.drag(homeList, const Offset(0, 80));
    await tester.pumpAndSettle();
    expect(data.store.editing, isTrue);
    expect(find.byKey(const ValueKey('home-edit-toggle')), findsOneWidget);
    final toggle = tester.widget<PixelIconButton>(
      find.byKey(const ValueKey('home-edit-toggle')),
    );
    expect(toggle.icon.data, defaultTheme.tokens.icons.check.data);

    await tester.tap(find.byKey(const ValueKey('home-edit-toggle')));
    await tester.pumpAndSettle();
    expect(data.store.editing, isFalse);
    expect(find.byKey(const ValueKey('home-edit-toggle')), findsNothing);
    data.store.dispose();
  });

  testWidgets('首页书签胶囊磁贴打开书签页', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: const AppShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tile = find.byKey(const ValueKey('home-tile-bookmarks'));
    expect(tile, findsOneWidget);
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();

    expect(find.byType(BookmarksPage), findsOneWidget);
    expect(find.text('书签'), findsWidgets);
  });

  testWidgets('底部改为 首页 / 视频 / 音乐 / 工具 / 设置，解析嵌入首页模块，占位页可切换', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: AppUiScope(
          slots: AppUiSlots([
            AppSlotContribution(
              slot: AppSlot.drawerBody,
              builder: (context) => const Text('侧栏注入项'),
            ),
          ]),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: const AppShell(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tabBar = tester.widget<PixelTabBar>(find.byType(PixelTabBar));
    expect(tabBar.items.map((item) => item.label), [
      '首页',
      '视频',
      '音乐',
      '工具',
      '设置',
    ]);
    expect(tabBar.index, 0);
    expect(find.byKey(const ValueKey('home-tile-parse')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('top-tab-2')));
    await tester.pumpAndSettle();
    expect(find.text('分享链接'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('top-tab-3')));
    await tester.pumpAndSettle();
    expect(find.text('记账即将推出'), findsOneWidget);

    // 侧边栏内置听歌模式 + 插槽；菜单按钮叠在侧边栏上方原位变成关闭 X。
    expect(tester.widget<PixelDrawer>(find.byType(PixelDrawer)).open, isFalse);
    expect(
      tester
          .widget<PixelMenuButton>(find.byKey(const ValueKey('open-menu')))
          .progress,
      0,
    );
    await tester.tap(find.byKey(const ValueKey('open-menu')));
    await tester.pumpAndSettle();
    expect(tester.widget<PixelDrawer>(find.byType(PixelDrawer)).open, isTrue);
    expect(
      tester
          .widget<PixelMenuButton>(find.byKey(const ValueKey('open-menu')))
          .progress,
      1,
    );
    expect(
      find.descendant(
        of: find.byType(PixelDrawer),
        matching: find.text('侧栏注入项'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(PixelDrawer),
        matching: find.text('听歌模式'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('drawer-mode-classic')), findsOneWidget);
    expect(find.byKey(const ValueKey('drawer-mode-soda')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('open-menu')));
    await tester.pumpAndSettle();
    expect(tester.widget<PixelDrawer>(find.byType(PixelDrawer)).open, isFalse);
    expect(
      tester
          .widget<PixelMenuButton>(find.byKey(const ValueKey('open-menu')))
          .progress,
      0,
    );
  });
}

class _MemoryLayoutSink implements HomeLayoutSink {
  @override
  Future<HomeLayoutData> load() async => const HomeLayoutData(tiles: []);

  @override
  Future<void> save(HomeLayoutData data) async {}
}
