import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/core/bookmarks/bookmarks.dart';
import 'package:chengyu_app/features/bookmarks/bookmark_store.dart';
import 'package:chengyu_app/features/bookmarks/bookmarks_page.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  testWidgets('书签加入按 itemAdded 入场，删除按 itemRemoved 退场', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = BookmarkStore(
      sink: _MemoryBookmarkSink(),
      trashSink: _MemoryTrashSink(),
    );
    await store.init();

    await tester.pumpWidget(
      AppThemeScope(
        theme: DeepseekLightTheme(),
        child: MaterialApp(
          home: Scaffold(
            body: BookmarksPage(store: store, files: _MemoryFiles()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('还没有书签'), findsOneWidget);

    store.addBookmark('root', '新书签', 'https://example.com');
    await tester.pump();
    Finder itemAddedReplay() => find.byWidgetPredicate(
      (widget) =>
          widget is MotionReplay && widget.trigger == MotionTriggerKind.itemAdd,
      skipOffstage: false,
    );
    expect(itemAddedReplay(), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is MotionReplay &&
            widget.trigger == MotionTriggerKind.reorderSettle,
        skipOffstage: false,
      ),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    expect(itemAddedReplay(), findsNothing);
    expect(find.text('新书签'), findsOneWidget);

    await tester.tap(
      find.byWidgetPredicate(
        (widget) => widget is PixelIconButton && widget.label == '更多操作',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('删除「新书签」？'), findsOneWidget);
    await tester.tap(find.widgetWithText(PixelButton, '删除'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byType(PixelMotionExit, skipOffstage: false), findsOneWidget);
    expect(find.text('新书签', skipOffstage: false), findsOneWidget);
    expect(store.trash, hasLength(1));

    await tester.pumpAndSettle();
    expect(find.byType(PixelMotionExit), findsNothing);
    expect(find.text('新书签'), findsNothing);
    expect(find.textContaining('还没有书签'), findsOneWidget);

    // 回收站永久删除同样走 itemRemoved 退场动画。
    await tester.pumpWidget(
      AppThemeScope(
        theme: DeepseekLightTheme(),
        child: MaterialApp(home: BookmarkTrashPage(store: store)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('新书签'), findsOneWidget);
    await tester.tap(find.widgetWithText(PixelButton, '删除'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.byType(PixelMotionExit, skipOffstage: false), findsOneWidget);
    await tester.pumpAndSettle();
    expect(store.trash, isEmpty);
    expect(find.text('新书签'), findsNothing);
    expect(find.textContaining('回收站是空的'), findsOneWidget);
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

class _MemoryFiles implements AppFiles {
  @override
  Future<String> supportDir() async => '/tmp/bookmarks-motion';

  @override
  Future<String> downloadsDir() async => '/tmp/bookmarks-motion/downloads';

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
