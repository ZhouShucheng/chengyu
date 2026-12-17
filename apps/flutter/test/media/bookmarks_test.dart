import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:toolbox_app/capabilities/files/app_files.dart';
import 'package:toolbox_app/core/bookmarks/bookmarks.dart';
import 'package:toolbox_app/features/bookmarks/bookmark_import.dart';
import 'package:toolbox_app/features/bookmarks/bookmark_store.dart';

const _html = '''<!DOCTYPE NETSCAPE-Bookmark-file-1>
<DL><p>
  <DT><H3 ADD_DATE="1700000000">开发</H3>
  <DL><p>
    <DT><A HREF="https://flutter.dev" ADD_DATE="1700000001">Flutter</A>
    <DT><H3>工具</H3>
    <DL><p>
      <DT><A HREF="example.com/json">JSON 工具</A>
    </DL><p>
  </DL><p>
  <DT><A HREF="https://dart.dev">Dart</A>
</DL><p>''';

void main() {
  test('解析嵌套 HTML 书签并规范化 URL', () {
    final parsed = parseBookmarksHtml(_html);
    expect(parsed.ok, isTrue);
    expect(parsed.bookmarkCount, 3);
    expect(parsed.folderCount, 2);
    final root = parsed.root!;
    final dev = root.children.whereType<BookmarkFolder>().first;
    expect(dev.title, '开发');
    expect(
      dev.children.whereType<BookmarkLink>().first.url,
      'https://flutter.dev',
    );
    final tools = dev.children.whereType<BookmarkFolder>().first;
    expect(
      tools.children.whereType<BookmarkLink>().first.url,
      'https://example.com/json',
    );
  });

  test('拒绝没有书签的 HTML 与危险协议', () {
    final empty = parseBookmarksHtml('<html><body>hi</body></html>');
    expect(empty.ok, isFalse);
    final root = createRootFolder();
    final parent = createFolder('目录');
    root.children.add(parent);
    expect(addBookmarkTo(parent, 'x', 'javascript:alert(1)'), isNull);
  });

  test('导入合并同名文件夹并跳过重复书签', () {
    final store = _store();
    final first = store.importHtml(_html)!;
    expect(first.added, 3);
    final second = store.importHtml(_html)!;
    expect(second.added, 0);
    expect(second.duplicates, 3);
    final folders = store.root.children.whereType<BookmarkFolder>().toList();
    expect(folders, hasLength(1));
    expect(collectBookmarkLinks(store.root), hasLength(3));
  });

  test('批量文件汇总新增、跨文件去重与失败文件', () {
    final store = _store();
    final first = importBookmarkFiles(store, [
      PickedFile(name: 'a.html', bytes: utf8.encode(_html)),
      PickedFile(name: 'broken.html', bytes: utf8.encode('<html>没有书签</html>')),
      PickedFile(name: 'large.html', error: '文件超过 16 MB'),
    ]);
    expect(first.fileCount, 3);
    expect(first.added, 3);
    expect(first.duplicates, 0);
    expect(first.failedFiles, ['broken.html', 'large.html']);
    expect(first.singleOutcome, isNull);

    const overlap = '''<!DOCTYPE NETSCAPE-Bookmark-file-1>
<DL><p>
  <DT><H3>开发</H3>
  <DL><p>
    <DT><A HREF="https://flutter.dev">Flutter</A>
    <DT><A HREF="https://example.org/new">新书签</A>
  </DL><p>
</DL><p>''';
    final second = importBookmarkFiles(store, [
      PickedFile(name: 'b.html', bytes: utf8.encode(overlap)),
    ]);
    expect(second.fileCount, 1);
    expect(second.added, 1);
    expect(second.duplicates, 1);
    expect(second.failedFiles, isEmpty);
    expect(second.singleOutcome?.added, 1);
    expect(collectBookmarkLinks(store.root), hasLength(4));

    final again = importBookmarkFiles(store, [
      PickedFile(name: 'b.html', bytes: utf8.encode(overlap)),
    ]);
    expect(again.added, 0);
    expect(again.duplicates, 2);
  });

  test('导出再去重导入保持 URL 与标题', () {
    final store = _store();
    store.importHtml(_html);
    final html = store.exportHtml();
    final reparsed = parseBookmarksHtml(html);
    expect(reparsed.ok, isTrue);
    expect(reparsed.root!.children.whereType<BookmarkFolder>(), hasLength(1));
    expect(collectBookmarkLinks(reparsed.root!), hasLength(3));
  });

  test('移动文件夹不能进入自身子目录', () {
    final store = _store();
    store.importHtml(_html);
    final dev = store.root.children.whereType<BookmarkFolder>().first;
    final tools = dev.children.whereType<BookmarkFolder>().first;
    expect(store.move(dev.id, tools.id), isFalse);
    expect(store.move(dev.id, 'root'), isFalse); // 已经在根目录
    final dart = collectBookmarkLinks(store.root)
        .firstWhere((link) => link.title == 'Dart');
    expect(store.move(dart.id, tools.id), isTrue);
    expect(
      findFolder(
        store.root,
        tools.id,
      )!.children.whereType<BookmarkLink>().any((link) => link.title == 'Dart'),
      isTrue,
    );
  });

  test('搜索匹配标题与链接，文件夹排在前面', () {
    final store = _store();
    store.importHtml(_html);
    final results = searchBookmarks(store.root, '工具');
    expect(results.first.isFolder, isTrue);
    expect(results.any((item) => item.node is BookmarkLink), isTrue);
    expect(results.first.path, contains('全部书签'));
  });

  test('删除进回收站并可原位恢复', () {
    final store = _store();
    store.importHtml(_html);
    final link = collectBookmarkLinks(store.root).first;
    final parent = findParent(store.root, link.id)!;
    expect(store.remove(link.id), 1);
    expect(findNode(store.root, link.id), isNull);
    expect(store.trash, hasLength(1));
    store.restoreTrash(store.trash.single.id);
    expect(findNode(store.root, link.id), isNotNull);
    expect(findParent(store.root, link.id)?.id, parent.id);
  });

  test('过期回收站条目被清理', () async {
    final sink = _MemorySink();
    final trashSink = _MemoryTrashSink([
      BookmarkTrashEntry(
        id: 'old',
        parentId: 'root',
        deletedAt: DateTime.now().subtract(const Duration(days: 31)),
        node: {
          'type': 'bookmark',
          'id': 'old',
          'title': '旧',
          'url': 'https://a.com',
        },
      ),
    ]);
    final store = BookmarkStore(
      sink: sink,
      trashSink: trashSink,
      trashDays: 30,
    );
    await store.init();
    expect(store.trash, isEmpty);
    store.dispose();
  });

  test('显式排序记忆与自然标题排序', () async {
    final store = _store();
    final folder = store.addFolder('root', '排序')!;
    final b = store.addBookmark(folder.id, '第10项', 'https://b.com')!;
    final a = store.addBookmark(folder.id, '第2项', 'https://a.com')!;
    final c = store.addBookmark(folder.id, '第1项', 'https://c.com')!;
    store.setOrder(folder.id, [b.id, c.id, a.id]);
    expect(store.childrenOf(folder.id).map((item) => item.id), [
      b.id,
      c.id,
      a.id,
    ]);
    store.setSortMode(BookmarkSortMode.title);
    expect(store.childrenOf(folder.id).map((item) => item.title), [
      '第1项',
      '第2项',
      '第10项',
    ]);
    store.dispose();
  });

  test('书签 JSON 往返保留排序模式', () async {
    final files = _MemoryFiles();
    final first = BookmarkStore(
      sink: JsonBookmarkSink(files),
      trashSink: JsonBookmarkTrashSink(files),
    );
    await first.init();
    first.importHtml(_html);
    first.setSortMode(BookmarkSortMode.title);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    first.dispose();

    final second = BookmarkStore(
      sink: JsonBookmarkSink(files),
      trashSink: JsonBookmarkTrashSink(files),
    );
    await second.init();
    expect(second.sortMode, BookmarkSortMode.title);
    expect(collectBookmarkLinks(second.root), hasLength(3));
    second.dispose();
  });
}

BookmarkStore _store() =>
    BookmarkStore(sink: _MemorySink(), trashSink: _MemoryTrashSink([]));

BookmarkLink? addBookmarkTo(BookmarkFolder parent, String title, String url) {
  final normalized = normalizeBookmarkUrl(url);
  if (normalized == null) return null;
  final link = createBookmarkNode(title, normalized);
  parent.children.add(link);
  return link;
}

class _MemorySink implements BookmarkSink {
  BookmarkFolder? _root;
  BookmarkSortMode _sort = BookmarkSortMode.newest;

  @override
  Future<({BookmarkFolder root, BookmarkSortMode sort})?> load() async {
    final root = _root;
    return root == null ? null : (root: root, sort: _sort);
  }

  @override
  Future<void> save(BookmarkFolder root, BookmarkSortMode sort) async {
    _root = root;
    _sort = sort;
  }
}

class _MemoryTrashSink implements BookmarkTrashSink {
  _MemoryTrashSink(this.entries);

  List<BookmarkTrashEntry> entries;

  @override
  Future<List<BookmarkTrashEntry>> load() async => entries;

  @override
  Future<void> save(List<BookmarkTrashEntry> value) async =>
      entries = [...value];
}

class _MemoryFiles implements AppFiles {
  final Map<String, String> files = {};

  @override
  Future<String> supportDir() async => '/tmp/bookmarks';

  @override
  Future<String> downloadsDir() async => '/tmp/bookmarks/downloads';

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
