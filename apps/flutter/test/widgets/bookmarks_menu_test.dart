import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/capabilities/files/app_files.dart';
import 'package:toolbox_app/core/bookmarks/bookmarks.dart';
import 'package:toolbox_app/features/bookmarks/bookmark_store.dart';
import 'package:toolbox_app/features/bookmarks/bookmarks_page.dart';
import 'package:toolbox_app/ui/ui.dart';

void main() {
  const menuKey = ValueKey('pixel-popover-menu');

  Finder moreButton() => find.byWidgetPredicate(
    (widget) => widget is PixelIconButton && widget.label == '更多',
  );

  Finder rowMenuButton(String nodeId) => find.descendant(
    of: find.byKey(ValueKey(nodeId)),
    matching: find.byWidgetPredicate(
      (widget) => widget is PixelIconButton && widget.label == '更多操作',
    ),
  );

  Future<BookmarkStore> pumpBookmarksPage(
    WidgetTester tester, {
    int bookmarkCount = 0,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = BookmarkStore(
      sink: _MemoryBookmarkSink(),
      trashSink: _MemoryTrashSink(),
    );
    await store.init();
    for (var i = 0; i < bookmarkCount; i += 1) {
      store.addBookmark('root', '书签 $i', 'https://example.com/$i');
    }
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: const DeepseekLightTheme(),
          child: MaterialApp(
            home: Scaffold(
              body: BookmarksPage(store: store, files: _FakeFiles()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  void expectAnchored(Rect menu, Rect anchor, {bool flipped = false}) {
    final screen = const Size(390, 844);
    expect(menu.width, lessThan(screen.width));
    expect(menu.left, lessThanOrEqualTo(anchor.right));
    expect(menu.right, greaterThanOrEqualTo(anchor.left));
    if (flipped) {
      expect(menu.bottom, lessThanOrEqualTo(anchor.top));
      expect(anchor.top - menu.bottom, lessThanOrEqualTo(24));
    } else {
      expect(menu.top, greaterThanOrEqualTo(anchor.bottom));
      expect(menu.top - anchor.bottom, lessThanOrEqualTo(24));
    }
  }

  testWidgets('顶部更多菜单贴着按钮弹出，点外部关闭并可进入回收站', (tester) async {
    final store = await pumpBookmarksPage(tester);

    await tester.tap(moreButton());
    await tester.pumpAndSettle();
    final menu = find.byKey(menuKey);
    expect(menu, findsOneWidget);
    expect(find.text('导入 HTML 书签'), findsOneWidget);
    expect(find.text('导出 HTML 书签'), findsOneWidget);
    expect(find.text('回收站'), findsOneWidget);

    final menuRect = tester.getRect(menu);
    expectAnchored(menuRect, tester.getRect(moreButton()));
    expect(menuRect.bottom, lessThan(844 / 2));

    await tester.tapAt(const Offset(4, 400));
    await tester.pumpAndSettle();
    expect(find.byKey(menuKey), findsNothing);

    await tester.tap(moreButton());
    await tester.pumpAndSettle();
    await tester.tap(find.text('回收站'));
    await tester.pumpAndSettle();
    expect(find.text('回收站是空的。'), findsOneWidget);
    store.dispose();
  });

  testWidgets('导入来源菜单同样贴着顶部更多按钮弹出', (tester) async {
    final store = await pumpBookmarksPage(tester);
    await tester.tap(moreButton());
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入 HTML 书签'));
    await tester.pumpAndSettle();

    final menu = find.byKey(menuKey);
    expect(menu, findsOneWidget);
    expect(find.text('粘贴 HTML'), findsOneWidget);
    expect(find.text('选择 HTML 文件（可多选）'), findsOneWidget);
    expectAnchored(tester.getRect(menu), tester.getRect(moreButton()));
    expect(tester.getRect(menu).bottom, lessThan(844 / 2));

    await tester.tapAt(const Offset(4, 400));
    await tester.pumpAndSettle();
    expect(find.byKey(menuKey), findsNothing);
    store.dispose();
  });

  testWidgets('单条书签更多操作贴着行尾按钮弹出，动作仍正常执行', (tester) async {
    final store = await pumpBookmarksPage(tester, bookmarkCount: 2);
    final node = store.childrenOf('root').first;
    final button = rowMenuButton(node.id);
    await tester.tap(button);
    await tester.pumpAndSettle();

    final menu = find.byKey(menuKey);
    expect(menu, findsOneWidget);
    expect(find.text('复制链接'), findsOneWidget);
    expect(find.text('重命名'), findsOneWidget);
    expect(find.text('移动到…'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);
    expectAnchored(tester.getRect(menu), tester.getRect(button));

    await tester.tap(find.descendant(of: menu, matching: find.text('重命名')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '已改名');
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(store.childrenOf('root').any((item) => item.title == '已改名'), isTrue);

    await tester.tap(rowMenuButton(node.id));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(4, 400));
    await tester.pumpAndSettle();
    expect(find.byKey(menuKey), findsNothing);
    store.dispose();
  });

  testWidgets('靠近底部的书签菜单自动向上翻转', (tester) async {
    final store = await pumpBookmarksPage(tester, bookmarkCount: 10);
    final last = store.childrenOf('root').last;
    await tester.drag(find.byType(ReorderableListView), const Offset(0, -1200));
    await tester.pumpAndSettle();
    final button = rowMenuButton(last.id);
    expect(button, findsOneWidget);

    await tester.tap(button);
    await tester.pumpAndSettle();
    final menu = find.byKey(menuKey);
    expect(menu, findsOneWidget);
    final anchorRect = tester.getRect(button);
    final menuRect = tester.getRect(menu);
    expectAnchored(menuRect, anchorRect, flipped: true);
    store.dispose();
  });
}

class _MemoryBookmarkSink implements BookmarkSink {
  BookmarkFolder? root;
  BookmarkSortMode sort = BookmarkSortMode.newest;

  @override
  Future<({BookmarkFolder root, BookmarkSortMode sort})?> load() async {
    final root = this.root;
    return root == null ? null : (root: root, sort: sort);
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

class _FakeFiles implements AppFiles {
  @override
  Future<String> supportDir() async => '/tmp/bookmarks-menu';

  @override
  Future<String> downloadsDir() async => '/tmp/bookmarks-menu/downloads';

  @override
  Future<String?> readText(String path) async => null;

  @override
  Future<void> writeText(String path, String content) async {}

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
