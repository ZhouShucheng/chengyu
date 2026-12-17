import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/app/app_shell.dart';
import 'package:toolbox_app/core/bookmarks/bookmarks.dart';
import 'package:toolbox_app/core/home/home_tile.dart';
import 'package:toolbox_app/features/bookmarks/bookmark_store.dart';
import 'package:toolbox_app/features/bookmarks/bookmarks_page.dart';
import 'package:toolbox_app/features/home/home_hub.dart';
import 'package:toolbox_app/features/home/home_layout_store.dart';
import 'package:toolbox_app/features/home/home_overview_page.dart';
import 'package:toolbox_app/features/themes/theme_controller.dart';
import 'package:toolbox_app/features/tools/tools_page.dart';
import 'package:toolbox_app/ui/ui.dart';

import '../support/fake_ios_files.dart';

void main() {
  test('内置主题与兜底主题的页面底部不再保留 120dp 空白', () {
    for (final theme in [...builtInThemes, defaultTheme]) {
      expect(
        theme.tokens.metrics.pagePadding.bottom,
        24,
        reason: '${theme.id} 的 pagePadding.bottom',
      );
    }
  });

  testWidgets('内容略高于视口时 PixelPageList 只保留正常底部内边距', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = ScrollController();
    addTearDown(controller.dispose);

    Future<void> pumpList(double height) async {
      await tester.pumpWidget(
        AppThemeScope(
          theme: const DeepseekLightTheme(),
          child: MaterialApp(
            home: Scaffold(
              body: PixelPageList(
                controller: controller,
                children: [SizedBox(height: height)],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    // 800 + 24(top) + 24(bottom) = 848 > 844，只多出 4dp。
    await pumpList(800);
    expect(controller.position.maxScrollExtent, closeTo(4, 1));

    // 700 + 48 = 748 < 844，内容不产生可滚动空白。
    await pumpList(700);
    expect(controller.position.maxScrollExtent, 0);
  });

  testWidgets('标签页按快捷主题按钮可见性追加底部避让，二级页不受影响', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final files = FakeIosFiles();
    final theme = ThemeController(files: files);
    await theme.init();
    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: MaterialApp(
          home: ListenableBuilder(
            listenable: theme,
            builder: (context, _) => AppShell(theme: theme),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final clearance =
        defaultTheme.tokens.metrics.quickButton +
        defaultTheme.tokens.metrics.lg;
    expect(tester.widget<HomeHub>(find.byType(HomeHub)).bottomInset, clearance);
    expect(
      tester
          .widget<BookmarksPage>(
            find.byType(BookmarksPage, skipOffstage: false),
          )
          .bottomInset,
      clearance,
    );
    expect(
      tester
          .widget<ToolsPage>(find.byType(ToolsPage, skipOffstage: false))
          .bottomInset,
      clearance,
    );

    // 当前屏幕尺寸下首页内容不足以铺满，底部避让不能反过来制造滚动空白。
    final homeScroll = tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byType(HomeOverviewPage),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  widget.axisDirection == AxisDirection.down,
            ),
          ),
        )
        .position;
    expect(homeScroll.maxScrollExtent, 0);

    await theme.setQuickButtonVisible(false);
    await tester.pumpAndSettle();
    expect(tester.widget<HomeHub>(find.byType(HomeHub)).bottomInset, 0);
    await tester.pumpWidget(const SizedBox());
    theme.dispose();
  });

  testWidgets('首页、书签与工具页把底部避让加到实际滚动列表', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const extra = 56.0;
    final store = HomeLayoutStore(
      sink: _MemoryLayoutSink(),
      defaults: const [],
    );
    await store.init();

    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: MaterialApp(
          home: Scaffold(
            body: HomeOverviewPage(
              modules: const [],
              store: store,
              onOpenModule: (_, {tileId}) {},
              bottomInset: extra,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<ListView>(find.byType(ListView)).padding,
      EdgeInsets.fromLTRB(
        defaultTheme.tokens.metrics.pagePadding.left,
        defaultTheme.tokens.metrics.pagePadding.top,
        defaultTheme.tokens.metrics.pagePadding.right,
        extra,
      ),
    );

    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: const MaterialApp(
          home: Scaffold(body: ToolsPage(bottomInset: extra)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<ListView>(find.byType(ListView)).padding,
      EdgeInsets.fromLTRB(
        defaultTheme.tokens.metrics.pagePadding.left,
        defaultTheme.tokens.metrics.pagePadding.top,
        defaultTheme.tokens.metrics.pagePadding.right,
        extra,
      ),
    );

    final bookmarks = BookmarkStore(
      sink: _MemoryBookmarkSink(),
      trashSink: _MemoryTrashSink(),
    );
    await bookmarks.init();
    bookmarks.addBookmark('root', '示例', 'https://example.com');
    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: MaterialApp(
          home: Scaffold(
            body: BookmarksPage(
              store: bookmarks,
              files: FakeIosFiles(),
              bottomInset: extra,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final list = tester.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    expect(
      list.padding,
      EdgeInsets.fromLTRB(
        defaultTheme.tokens.metrics.lg,
        defaultTheme.tokens.metrics.sm,
        defaultTheme.tokens.metrics.lg,
        extra,
      ),
    );
    store.dispose();
    bookmarks.dispose();
  });
}

class _MemoryLayoutSink implements HomeLayoutSink {
  @override
  Future<List<HomeTile>> load() async => const [];

  @override
  Future<void> save(List<HomeTile> tiles) async {}
}

class _MemoryBookmarkSink implements BookmarkSink {
  BookmarkFolder? root;
  BookmarkSortMode sort = BookmarkSortMode.newest;

  @override
  Future<({BookmarkFolder root, BookmarkSortMode sort})?> load() async {
    final current = root;
    return current == null ? null : (root: current, sort: sort);
  }

  @override
  Future<void> save(BookmarkFolder root, BookmarkSortMode sort) async {
    this.root = root;
    this.sort = sort;
  }
}

class _MemoryTrashSink implements BookmarkTrashSink {
  @override
  Future<List<BookmarkTrashEntry>> load() async => const [];

  @override
  Future<void> save(List<BookmarkTrashEntry> entries) async {}
}
