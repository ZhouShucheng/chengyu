import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/app/app_shell.dart';
import 'package:toolbox_app/capabilities/files/app_files.dart';
import 'package:toolbox_app/core/bookmarks/bookmarks.dart';
import 'package:toolbox_app/features/bookmarks/bookmark_store.dart';
import 'package:toolbox_app/features/bookmarks/bookmarks_page.dart';
import 'package:toolbox_app/ui/ui.dart';

const _firstHtml = '''<!DOCTYPE NETSCAPE-Bookmark-file-1>
<DL><p>
  <DT><A HREF="https://a.example">书签 A</A>
  <DT><A HREF="https://b.example">书签 B</A>
</DL><p>''';

const _secondHtml = '''<!DOCTYPE NETSCAPE-Bookmark-file-1>
<DL><p>
  <DT><A HREF="https://a.example">书签 A</A>
  <DT><A HREF="https://c.example">书签 C</A>
</DL><p>''';

void main() {
  Finder moreButton() => find.byWidgetPredicate(
    (widget) => widget is PixelIconButton && widget.label == '更多',
  );

  Future<void> pumpBookmarksPage(
    WidgetTester tester,
    BookmarkStore store,
    AppFiles files,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: const DeepseekLightTheme(),
          child: MaterialApp(
            home: Scaffold(
              body: BookmarksPage(store: store, files: files),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpShell(WidgetTester tester, _FakeFiles files) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: defaultTheme,
          child: AppUiScope(
            slots: AppUiSlots(const []),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: AppShell(files: files),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('书签文件导入可多选并汇总新增、重复与失败文件', (tester) async {
    final store = BookmarkStore(
      sink: _MemoryBookmarkSink(),
      trashSink: _MemoryTrashSink(),
    );
    await store.init();
    final files = _FakeFiles()
      ..picked = [
        PickedFile(name: 'a.html', bytes: utf8.encode(_firstHtml)),
        PickedFile(name: 'b.html', bytes: utf8.encode(_secondHtml)),
        PickedFile(
          name: 'broken.html',
          bytes: utf8.encode('<html><body>不是书签</body></html>'),
        ),
      ];
    await pumpBookmarksPage(tester, store, files);

    await tester.tap(moreButton());
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入 HTML 书签'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择 HTML 文件（可多选）'));
    await tester.pumpAndSettle();

    expect(files.pickCalls, 1);
    expect(find.text('导入结果'), findsOneWidget);
    expect(find.textContaining('共 3 个文件，新增 3 条，跳过重复 1 条。'), findsOneWidget);
    expect(find.text('未导入的文件：'), findsOneWidget);
    expect(find.text('broken.html'), findsOneWidget);

    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(find.text('书签 A'), findsOneWidget);
    expect(find.text('书签 B'), findsOneWidget);
    expect(find.text('书签 C'), findsOneWidget);
    expect(collectBookmarkLinks(store.root), hasLength(3));
    store.dispose();
  });

  testWidgets('单文件导入成功保留原有页内提示', (tester) async {
    final store = BookmarkStore(
      sink: _MemoryBookmarkSink(),
      trashSink: _MemoryTrashSink(),
    );
    await store.init();
    final files = _FakeFiles()
      ..picked = [
        PickedFile(name: 'single.html', bytes: utf8.encode(_firstHtml)),
      ];
    await pumpBookmarksPage(tester, store, files);

    await tester.tap(moreButton());
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入 HTML 书签'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择 HTML 文件（可多选）'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('导入结果'), findsNothing);
    expect(find.text('导入 2 条，跳过重复 0 条（共 2 条书签 / 0 个文件夹）'), findsOneWidget);
    store.dispose();
  });

  testWidgets('多文件都无法识别时弹导入失败并列出文件名', (tester) async {
    final store = BookmarkStore(
      sink: _MemoryBookmarkSink(),
      trashSink: _MemoryTrashSink(),
    );
    await store.init();
    final files = _FakeFiles()
      ..picked = [
        PickedFile(
          name: 'first.html',
          bytes: utf8.encode('<html><body>普通网页</body></html>'),
        ),
        PickedFile(name: 'second.html', error: '文件超过 16 MB'),
      ];
    await pumpBookmarksPage(tester, store, files);

    await tester.tap(moreButton());
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入 HTML 书签'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择 HTML 文件（可多选）'));
    await tester.pumpAndSettle();

    expect(find.text('导入失败'), findsOneWidget);
    expect(find.text('没有找到书签，请确认是浏览器导出的 HTML'), findsOneWidget);
    expect(find.text('first.html'), findsOneWidget);
    expect(find.text('second.html'), findsOneWidget);
    store.dispose();
  });

  testWidgets('书签文件导入取消选择不弹结果，超限提示可读错误', (tester) async {
    final store = BookmarkStore(
      sink: _MemoryBookmarkSink(),
      trashSink: _MemoryTrashSink(),
    );
    await store.init();
    final files = _FakeFiles();
    await pumpBookmarksPage(tester, store, files);

    await tester.tap(moreButton());
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入 HTML 书签'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择 HTML 文件（可多选）'));
    await tester.pumpAndSettle();
    expect(files.pickCalls, 1);
    expect(find.text('导入结果'), findsNothing);
    expect(find.text('导入失败'), findsNothing);

    files.throwOnPick = true;
    await tester.tap(moreButton());
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入 HTML 书签'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择 HTML 文件（可多选）'));
    await tester.pumpAndSettle();
    expect(find.text('一次最多选择 20 个文件'), findsOneWidget);
    store.dispose();
  });

  testWidgets('分享书签 HTML 到工具箱后冷启动自动导入并切到书签页', (tester) async {
    final files = _FakeFiles()
      ..shared = [PickedFile(name: '浏览器.html', bytes: utf8.encode(_firstHtml))];
    await pumpShell(tester, files);

    expect(find.text('导入结果'), findsOneWidget);
    expect(find.textContaining('共 1 个文件，新增 2 条，跳过重复 0 条。'), findsOneWidget);
    expect(find.text('浏览器.html'), findsNothing);

    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(tester.widget<PixelTabBar>(find.byType(PixelTabBar)).index, 1);
    expect(find.text('书签 A'), findsOneWidget);
    expect(find.text('书签 B'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 350));
  });

  testWidgets('已在运行时再次分享 HTML 会在回到前台后导入', (tester) async {
    final files = _FakeFiles();
    await pumpShell(tester, files);
    expect(find.text('导入结果'), findsNothing);

    files.shared = [
      PickedFile(name: '再次分享.html', bytes: utf8.encode(_secondHtml)),
    ];
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.text('导入结果'), findsOneWidget);
    expect(find.textContaining('共 1 个文件，新增 2 条，跳过重复 0 条。'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(tester.widget<PixelTabBar>(find.byType(PixelTabBar)).index, 1);
    expect(find.text('书签 A'), findsOneWidget);
    expect(find.text('书签 C'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 350));
  });

  testWidgets('分享内容无法识别时弹导入失败', (tester) async {
    final files = _FakeFiles()
      ..shared = [
        PickedFile(
          name: '不是书签.html',
          bytes: utf8.encode('<html><body>普通网页</body></html>'),
        ),
      ];
    await pumpShell(tester, files);

    expect(find.text('导入失败'), findsOneWidget);
    expect(find.text('没有找到书签，请确认是浏览器导出的 HTML'), findsOneWidget);
    expect(find.text('不是书签.html'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(tester.widget<PixelTabBar>(find.byType(PixelTabBar)).index, 1);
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

class _FakeFiles implements AppFiles, MultiFilePicker, SharedFileSource {
  final Map<String, String> texts = {};
  List<PickedFile> picked = [];
  List<PickedFile> shared = [];
  bool throwOnPick = false;
  int pickCalls = 0;

  @override
  Future<String> supportDir() async => '/tmp/bookmarks-import';

  @override
  Future<String> downloadsDir() async => '/tmp/bookmarks-import/downloads';

  @override
  Future<String?> readText(String path) async => texts[path];

  @override
  Future<void> writeText(String path, String content) async {
    texts[path] = content;
  }

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {}

  @override
  Future<List<int>?> pickFile() async => null;

  @override
  Future<List<PickedFile>> pickFiles() async {
    pickCalls += 1;
    if (throwOnPick) {
      throw const PickedFilesException('一次最多选择 20 个文件');
    }
    final result = picked;
    picked = [];
    return result;
  }

  @override
  Future<List<PickedFile>> takeSharedFiles() async {
    final result = shared;
    shared = [];
    return result;
  }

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
