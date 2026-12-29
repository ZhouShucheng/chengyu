import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/app/app_shell.dart';
import 'package:chengyu_app/core/bookmarks/bookmarks.dart';
import 'package:chengyu_app/features/bookmarks/bookmark_store.dart';
import 'package:chengyu_app/features/bookmarks/bookmarks_page.dart';
import 'package:chengyu_app/features/home/home_layout_store.dart';
import 'package:chengyu_app/features/home/home_overview_page.dart';
import 'package:chengyu_app/features/themes/theme_controller.dart';
import 'package:chengyu_app/features/tools/tools_page.dart';
import 'package:chengyu_app/ui/ui.dart';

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

  testWidgets('首页内容不足时不会因快捷按钮产生滚动空白', (tester) async {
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
    expect(find.byType(PixelFloatingButton), findsOneWidget);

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
    // 首页磁贴变多后允许滚动；这里只关心快捷按钮不会额外撑出滚动空白。
    final before = homeScroll.maxScrollExtent;

    await theme.setQuickButtonVisible(false);
    await tester.pumpAndSettle();
    expect(find.byType(PixelFloatingButton), findsNothing);
    final after = tester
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
        .position
        .maxScrollExtent;
    expect(after, before);
    await tester.pumpWidget(const SizedBox());
    theme.dispose();
  });

  testWidgets('标签页恢复普通底部边距，不再为快捷按钮预留空间', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<ListView>(find.byType(ListView)).padding,
      defaultTheme.tokens.metrics.pagePadding.copyWith(
        top: defaultTheme.tokens.metrics.xs,
      ),
    );

    await tester.pumpWidget(
      AppThemeScope(
        theme: defaultTheme,
        child: const MaterialApp(home: Scaffold(body: ToolsPage())),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<ListView>(find.byType(ListView)).padding,
      defaultTheme.tokens.metrics.pagePadding,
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
            body: BookmarksPage(store: bookmarks, files: FakeIosFiles()),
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
        defaultTheme.tokens.metrics.lg,
      ),
    );
    store.dispose();
    bookmarks.dispose();
  });
}

class _MemoryLayoutSink implements HomeLayoutSink {
  @override
  Future<HomeLayoutData> load() async => const HomeLayoutData(tiles: []);

  @override
  Future<void> save(HomeLayoutData data) async {}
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
