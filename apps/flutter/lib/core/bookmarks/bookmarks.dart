/// 书签树纯函数：模型、HTML 导入导出、搜索、排序与合并。
///
/// 语义对齐 `packages/core/src/bookmarks.ts`；不读写文件、不发请求。
library;

enum BookmarkSortMode { newest, oldest, title }

const bookmarkSortModes = [
  BookmarkSortMode.newest,
  BookmarkSortMode.oldest,
  BookmarkSortMode.title,
];

abstract class BookmarkNode {
  BookmarkNode({
    required this.id,
    required this.title,
    this.createdAt = 0,
    this.updatedAt = 0,
  });

  final String id;
  String title;
  int createdAt;
  int updatedAt;

  bool get isFolder => this is BookmarkFolder;

  Map<String, dynamic> toJson();
}

class BookmarkLink extends BookmarkNode {
  BookmarkLink({
    required super.id,
    required super.title,
    required this.url,
    super.createdAt,
    super.updatedAt,
  });

  String url;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'bookmark',
    'id': id,
    'title': title,
    'url': url,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };
}

class BookmarkFolder extends BookmarkNode {
  BookmarkFolder({
    required super.id,
    required super.title,
    super.createdAt,
    super.updatedAt,
    this.personalToolbar = false,
    List<BookmarkNode>? children,
    Map<String, List<String>>? orders,
  }) : children = children ?? [],
       orders = orders ?? {};

  bool personalToolbar;
  final List<BookmarkNode> children;

  /// 每种排序模式记住的完整顺序。
  final Map<String, List<String>> orders;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'folder',
    'id': id,
    'title': title,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    if (personalToolbar) 'personalToolbar': true,
    'children': children.map((child) => child.toJson()).toList(),
    if (orders.isNotEmpty)
      'orders': {for (final entry in orders.entries) entry.key: entry.value},
  };
}

int _seq = 0;

String createBookmarkId() {
  _seq += 1;
  return 'bookmark-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-$_seq';
}

BookmarkFolder createRootFolder() => BookmarkFolder(id: 'root', title: '全部书签');

BookmarkFolder createFolder(String title) => BookmarkFolder(
  id: createBookmarkId(),
  title: title.trim().isEmpty ? '未命名文件夹' : title.trim(),
  createdAt: DateTime.now().millisecondsSinceEpoch,
  updatedAt: DateTime.now().millisecondsSinceEpoch,
);

BookmarkLink createBookmarkNode(String title, String url) {
  final normalized = normalizeBookmarkUrl(url) ?? url.trim();
  final now = DateTime.now().millisecondsSinceEpoch;
  return BookmarkLink(
    id: createBookmarkId(),
    title: title.trim().isEmpty ? normalized : title.trim(),
    url: normalized,
    createdAt: now,
    updatedAt: now,
  );
}

/// 规范化 URL；拒绝 `javascript:` / `data:` / `vbscript:`。
String? normalizeBookmarkUrl(String input) {
  final value = input.trim();
  if (value.isEmpty) return null;
  if (RegExp(
    r'^\s*(javascript|data|vbscript):',
    caseSensitive: false,
  ).hasMatch(value)) {
    return null;
  }
  final hasScheme = RegExp(
    r'^[a-z][a-z0-9+.-]*:',
    caseSensitive: false,
  ).hasMatch(value);
  final candidate = hasScheme ? value : 'https://$value';
  final uri = Uri.tryParse(candidate);
  if (uri == null || uri.host.isEmpty && !hasScheme) return null;
  if (!isSafeBookmarkUrl(candidate)) return null;
  return uri.toString();
}

bool isSafeBookmarkUrl(String url) {
  return RegExp(
    r'^(https?|ftp|file|mailto):',
    caseSensitive: false,
  ).hasMatch(url.trim());
}

// ---------------------------------------------------------------------------
// 导入 / 导出

class ParseBookmarksResult {
  const ParseBookmarksResult.ok({
    required this.root,
    required this.bookmarkCount,
    required this.folderCount,
  }) : error = null;

  const ParseBookmarksResult.error(this.error)
    : root = null,
      bookmarkCount = 0,
      folderCount = 0;

  final BookmarkFolder? root;
  final int bookmarkCount;
  final int folderCount;
  final String? error;

  bool get ok => error == null;
}

final RegExp _tagPattern = RegExp(
  r'''<(?:"[^"]*"|'[^']*'|[^'">])*>''',
  caseSensitive: false,
);
final RegExp _tagName = RegExp(r'^<\s*(/?)\s*([a-zA-Z][\w:-]*)');

String _decodeEntities(String value) {
  const named = {
    'amp': '&',
    'lt': '<',
    'gt': '>',
    'quot': '"',
    'apos': "'",
    'nbsp': ' ',
  };
  return value.replaceAllMapped(
    RegExp(r'&(#x?[0-9a-f]+|[a-z][a-z0-9]*);', caseSensitive: false),
    (match) {
      final entity = match.group(1)!;
      final lower = entity.toLowerCase();
      if (lower.startsWith('#x')) {
        final code = int.tryParse(lower.substring(2), radix: 16);
        return code != null && code <= 0x10ffff
            ? String.fromCharCode(code)
            : match.group(0)!;
      }
      if (lower.startsWith('#')) {
        final code = int.tryParse(lower.substring(1));
        return code != null && code <= 0x10ffff
            ? String.fromCharCode(code)
            : match.group(0)!;
      }
      return named[lower] ?? match.group(0)!;
    },
  );
}

Map<String, String> _parseAttributes(String source) {
  final result = <String, String>{};
  final pattern = RegExp(
    r'''([a-zA-Z_:][-a-zA-Z0-9_:.]*)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+)))?''',
  );
  for (final match in pattern.allMatches(source)) {
    final value = match.group(2) ?? match.group(3) ?? match.group(4) ?? '';
    result[match.group(1)!.toLowerCase()] = _decodeEntities(value);
  }
  return result;
}

int? _parseTimestamp(String? value) {
  if (value == null || value.isEmpty) return null;
  final parsed = int.tryParse(value);
  if (parsed == null) return null;
  // Netscape 导出的 ADD_DATE 是秒；有些浏览器直接给毫秒。
  return parsed > 100000000000 ? parsed : parsed * 1000;
}

String _cleanText(String fragment) {
  return _decodeEntities(fragment.replaceAll(RegExp(r'<[^>]*>'), ''))
      .replaceAll(RegExp(r'[\r\n\t]+'), ' ')
      .trim();
}

({String text, int end}) _readElementText(
  String source,
  int start,
  String tagName,
) {
  final closing = RegExp('</$tagName\\s*>', caseSensitive: false);
  final rest = source.substring(start);
  final match = closing.firstMatch(rest);
  if (match == null) {
    final next = source.indexOf('<', start);
    final end = next < 0 ? source.length : next;
    return (text: _cleanText(source.substring(start, end)), end: end);
  }
  return (
    text: _cleanText(rest.substring(0, match.start)),
    end: start + match.end,
  );
}

/// 解析 Chrome / Edge / Firefox / Safari 导出的 Netscape 书签 HTML。
ParseBookmarksResult parseBookmarksHtml(String html) {
  final root = createRootFolder();
  final stack = <BookmarkFolder>[root];
  final source = html.replaceAll(RegExp(r'<!--[\s\S]*?-->'), '');
  BookmarkFolder? pendingFolder;
  var bookmarkCount = 0;
  var folderCount = 0;

  final matches = _tagPattern.allMatches(source).toList(growable: false);
  var index = 0;
  while (index < matches.length) {
    final match = matches[index];
    final tag = match.group(0)!;
    final nameMatch = _tagName.firstMatch(tag);
    if (nameMatch == null) {
      index += 1;
      continue;
    }
    final closing = nameMatch.group(1) == '/';
    final name = nameMatch.group(2)!.toLowerCase();
    final attributeSource = tag.substring(
      nameMatch.end,
      tag.endsWith('/>') ? tag.length - 2 : tag.length - 1,
    );
    final attributes = _parseAttributes(attributeSource);

    if (name == 'dl') {
      if (closing) {
        if (stack.length > 1) stack.removeLast();
        pendingFolder = null;
      } else if (pendingFolder != null) {
        stack.add(pendingFolder);
        pendingFolder = null;
      }
      index += 1;
      continue;
    }

    if (closing) {
      index += 1;
      continue;
    }

    if (name == 'h3') {
      final read = _readElementText(source, match.end, 'h3');
      final folder = BookmarkFolder(
        id: createBookmarkId(),
        title: read.text.isEmpty ? '未命名文件夹' : read.text,
        createdAt: _parseTimestamp(attributes['add_date']) ?? 0,
        updatedAt: _parseTimestamp(attributes['last_modified']) ?? 0,
        personalToolbar:
            attributes['personal_toolbar_folder']?.toLowerCase() == 'true',
      );
      stack.last.children.add(folder);
      folderCount += 1;
      pendingFolder = folder;
      index = _indexAfter(matches, read.end);
      continue;
    }

    if (name == 'a') {
      final read = _readElementText(source, match.end, 'a');
      final url = normalizeBookmarkUrl(attributes['href'] ?? '');
      if (url != null) {
        stack.last.children.add(
          BookmarkLink(
            id: createBookmarkId(),
            title: read.text.isEmpty ? url : read.text,
            url: url,
            createdAt: _parseTimestamp(attributes['add_date']) ?? 0,
            updatedAt: _parseTimestamp(attributes['last_modified']) ?? 0,
          ),
        );
        bookmarkCount += 1;
      }
      pendingFolder = null;
      index = _indexAfter(matches, read.end);
      continue;
    }

    index += 1;
  }

  if (bookmarkCount == 0 && folderCount == 0) {
    return const ParseBookmarksResult.error('没有找到书签，请确认文件是浏览器导出的 HTML 书签。');
  }
  return ParseBookmarksResult.ok(
    root: root,
    bookmarkCount: bookmarkCount,
    folderCount: folderCount,
  );
}

int _indexAfter(List<RegExpMatch> matches, int end) {
  for (var i = 0; i < matches.length; i += 1) {
    if (matches[i].start >= end) return i;
  }
  return matches.length;
}

String _escapeHtml(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _intAttribute(String name, int value) =>
    value <= 0 ? '' : ' $name="${value ~/ 1000}"';

String serializeBookmarks(BookmarkFolder root, [BookmarkSortMode? mode]) {
  final buffer = StringBuffer()
    ..writeln('<!DOCTYPE NETSCAPE-Bookmark-file-1>')
    ..writeln('<!-- This is an automatically generated file. -->')
    ..writeln(
      '<META HTTP-EQUIV="Content-Type" CONTENT="text/html; charset=UTF-8">',
    )
    ..writeln('<TITLE>Bookmarks</TITLE>')
    ..writeln('<H1>Bookmarks</H1>')
    ..writeln('<DL><p>');
  _writeChildren(buffer, root, mode ?? BookmarkSortMode.newest, 1);
  buffer.writeln('</DL><p>');
  return buffer.toString();
}

void _writeChildren(
  StringBuffer buffer,
  BookmarkFolder folder,
  BookmarkSortMode mode,
  int depth,
) {
  final indent = '    ' * depth;
  for (final item in orderedChildren(folder, mode)) {
    if (item is BookmarkFolder) {
      buffer.writeln(
        '$indent<DT><H3${_intAttribute('ADD_DATE', item.createdAt)}'
        '${_intAttribute('LAST_MODIFIED', item.updatedAt)}>'
        '${_escapeHtml(item.title)}</H3>',
      );
      buffer.writeln('$indent<DL><p>');
      _writeChildren(buffer, item, mode, depth + 1);
      buffer.writeln('$indent</DL><p>');
      continue;
    }
    if (item is BookmarkLink) {
      buffer.writeln(
        '$indent<DT><A HREF="${_escapeHtml(item.url)}"'
        '${_intAttribute('ADD_DATE', item.createdAt)}>'
        '${_escapeHtml(item.title)}</A>',
      );
    }
  }
}

// ---------------------------------------------------------------------------
// 查询

BookmarkFolder? findFolder(BookmarkFolder folder, String id) {
  if (folder.id == id) return folder;
  for (final child in folder.children) {
    if (child is BookmarkFolder) {
      final found = findFolder(child, id);
      if (found != null) return found;
    }
  }
  return null;
}

BookmarkNode? findNode(BookmarkFolder folder, String id) {
  for (final child in folder.children) {
    if (child.id == id) return child;
    if (child is BookmarkFolder) {
      final found = findNode(child, id);
      if (found != null) return found;
    }
  }
  return null;
}

BookmarkFolder? findParent(BookmarkFolder folder, String id) {
  for (final child in folder.children) {
    if (child.id == id) return folder;
    if (child is BookmarkFolder) {
      final found = findParent(child, id);
      if (found != null) return found;
    }
  }
  return null;
}

List<BookmarkFolder> folderPath(BookmarkFolder root, String id) {
  final path = <BookmarkFolder>[];
  bool walk(BookmarkFolder folder) {
    path.add(folder);
    if (folder.id == id) return true;
    for (final child in folder.children) {
      if (child is BookmarkFolder && walk(child)) return true;
    }
    path.removeLast();
    return false;
  }

  return walk(root) ? path : [root];
}

List<BookmarkLink> collectBookmarkLinks(BookmarkFolder folder) {
  final result = <BookmarkLink>[];
  void walk(BookmarkFolder current) {
    for (final child in current.children) {
      if (child is BookmarkLink) result.add(child);
      if (child is BookmarkFolder) walk(child);
    }
  }

  walk(folder);
  return result;
}

int countFolders(BookmarkFolder folder) {
  var count = 0;
  void walk(BookmarkFolder current) {
    for (final child in current.children) {
      if (child is BookmarkFolder) {
        count += 1;
        walk(child);
      }
    }
  }

  walk(folder);
  return count;
}

String bookmarkKey(BookmarkLink link) => '${link.url}\u0000${link.title}';

class BookmarkFolderOption {
  const BookmarkFolderOption({required this.id, required this.label});

  final String id;
  final String label;
}

/// 给「移动到…」用的文件夹列表，label 是完整路径。
List<BookmarkFolderOption> listBookmarkFolderOptions(BookmarkFolder root) {
  final options = <BookmarkFolderOption>[];
  final path = <String>[];

  void walk(BookmarkFolder folder) {
    path.add(folder.title);
    options.add(BookmarkFolderOption(id: folder.id, label: path.join(' / ')));
    for (final child in folder.children) {
      if (child is BookmarkFolder) walk(child);
    }
    path.removeLast();
  }

  walk(root);
  return options;
}

class BookmarkSearchResult {
  const BookmarkSearchResult({
    required this.node,
    required this.parentId,
    required this.path,
    required this.isFolder,
  });

  final BookmarkNode node;
  final String parentId;
  final List<String> path;
  final bool isFolder;
}

List<BookmarkSearchResult> searchBookmarks(BookmarkFolder root, String query) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return const [];
  final results = <BookmarkSearchResult>[];
  final path = <String>[];

  void walk(BookmarkFolder folder) {
    for (final child in folder.children) {
      final titleHit = child.title.toLowerCase().contains(needle);
      final urlHit =
          child is BookmarkLink && child.url.toLowerCase().contains(needle);
      if (titleHit || urlHit) {
        results.add(
          BookmarkSearchResult(
            node: child,
            parentId: folder.id,
            path: List.unmodifiable(path.isEmpty ? const ['全部书签'] : path),
            isFolder: child is BookmarkFolder,
          ),
        );
      }
      if (child is BookmarkFolder) {
        path.add(child.title);
        walk(child);
        path.removeLast();
      }
    }
  }

  path.add('全部书签');
  walk(root);
  // 文件夹结果排在书签前。
  results.sort((a, b) {
    if (a.isFolder != b.isFolder) return a.isFolder ? -1 : 1;
    return compareBookmarkTitles(a.node.title, b.node.title);
  });
  return results;
}

// ---------------------------------------------------------------------------
// 修改

bool removeBookmarkNode(BookmarkFolder root, String id) {
  final parent = findParent(root, id);
  if (parent == null) return false;
  final before = parent.children.length;
  parent.children.removeWhere((child) => child.id == id);
  normalizeFolderOrder(parent);
  return parent.children.length != before;
}

bool renameBookmarkNode(BookmarkFolder root, String id, String title) {
  final node = findNode(root, id);
  final trimmed = title.trim();
  if (node == null || trimmed.isEmpty) return false;
  node.title = trimmed;
  node.updatedAt = DateTime.now().millisecondsSinceEpoch;
  return true;
}

/// 目标不能是自身或自身子文件夹。
bool moveBookmarkNode(BookmarkFolder root, String id, String targetFolderId) {
  final node = findNode(root, id);
  final target = findFolder(root, targetFolderId);
  if (node == null || target == null || node.id == target.id) return false;
  if (node is BookmarkFolder && findFolder(node, target.id) != null) {
    return false;
  }
  final parent = findParent(root, id);
  if (parent == null || parent.id == target.id) return false;
  parent.children.removeWhere((child) => child.id == id);
  insertBookmarkGrouped(target, node);
  normalizeFolderOrder(parent);
  normalizeFolderOrder(target);
  return true;
}

void insertBookmarkGrouped(BookmarkFolder parent, BookmarkNode node) {
  if (node is BookmarkFolder) {
    final index = parent.children.indexWhere((child) => child is BookmarkLink);
    if (index < 0) {
      parent.children.add(node);
    } else {
      parent.children.insert(index, node);
    }
    return;
  }
  parent.children.add(node);
}

class BatchRemoveResult {
  const BatchRemoveResult({
    required this.removed,
    required this.removedBookmarks,
    required this.removedFolders,
  });

  final int removed;
  final int removedBookmarks;
  final int removedFolders;
}

BatchRemoveResult removeBookmarkNodes(BookmarkFolder root, Set<String> ids) {
  var bookmarks = 0;
  var folders = 0;
  var removed = 0;
  void walk(BookmarkFolder folder) {
    folder.children.removeWhere((child) {
      if (!ids.contains(child.id)) return false;
      removed += 1;
      if (child is BookmarkFolder) {
        folders += 1;
      } else {
        bookmarks += 1;
      }
      return true;
    });
    for (final child in folder.children) {
      if (child is BookmarkFolder) walk(child);
    }
    normalizeFolderOrder(folder);
  }

  walk(root);
  return BatchRemoveResult(
    removed: removed,
    removedBookmarks: bookmarks,
    removedFolders: folders,
  );
}

// ---------------------------------------------------------------------------
// 合并导入

class ImportAnalysis {
  const ImportAnalysis({
    required this.totalBookmarkCount,
    required this.newBookmarkCount,
    required this.duplicateCount,
  });

  final int totalBookmarkCount;
  final int newBookmarkCount;
  final int duplicateCount;
}

ImportAnalysis analyzeBookmarkImport(
  BookmarkFolder incoming,
  BookmarkFolder existing,
) {
  final existingKeys = collectBookmarkLinks(existing).map(bookmarkKey).toSet();
  final seen = <String>{};
  var total = 0;
  var duplicates = 0;
  void walk(BookmarkFolder folder) {
    for (final child in folder.children) {
      if (child is BookmarkFolder) {
        walk(child);
        continue;
      }
      total += 1;
      final key = bookmarkKey(child as BookmarkLink);
      if (existingKeys.contains(key) || seen.contains(key)) {
        duplicates += 1;
      } else {
        seen.add(key);
      }
    }
  }

  walk(incoming);
  return ImportAnalysis(
    totalBookmarkCount: total,
    newBookmarkCount: total - duplicates,
    duplicateCount: duplicates,
  );
}

/// 合并导入：同名文件夹递归合并，重复书签跳过。
({int added, int duplicates}) mergeBookmarkImport(
  BookmarkFolder target,
  BookmarkFolder incoming,
) {
  final existing = collectBookmarkLinks(target).map(bookmarkKey).toSet();
  final seen = <String>{};
  var added = 0;
  var duplicates = 0;

  void merge(BookmarkFolder destination, BookmarkFolder source) {
    for (final child in source.children) {
      if (child is BookmarkFolder) {
        final match = destination.children
            .whereType<BookmarkFolder>()
            .where((folder) => folder.title == child.title)
            .firstOrNull;
        if (match != null) {
          merge(match, child);
        } else {
          final copy = BookmarkFolder(
            id: createBookmarkId(),
            title: child.title,
            createdAt: child.createdAt,
            updatedAt: child.updatedAt,
            personalToolbar: child.personalToolbar,
          );
          insertBookmarkGrouped(destination, copy);
          merge(copy, child);
        }
        continue;
      }
      final link = child as BookmarkLink;
      final key = bookmarkKey(link);
      if (existing.contains(key) || seen.contains(key)) {
        duplicates += 1;
        continue;
      }
      seen.add(key);
      destination.children.add(_cloneLink(link));
      added += 1;
    }
  }

  merge(target, incoming);
  normalizeFolderOrder(target);
  return (added: added, duplicates: duplicates);
}

BookmarkLink _cloneLink(BookmarkLink link) => BookmarkLink(
  id: createBookmarkId(),
  title: link.title,
  url: link.url,
  createdAt: link.createdAt,
  updatedAt: link.updatedAt,
);

// ---------------------------------------------------------------------------
// 排序

List<BookmarkNode> orderedChildren(
  BookmarkFolder folder,
  BookmarkSortMode mode,
) {
  final items = [...folder.children];
  final stored = folder.orders[mode.name];
  final explicit = <String>{};
  if (stored != null && stored.isNotEmpty) {
    explicit.addAll(stored);
    final rank = {for (var i = 0; i < stored.length; i += 1) stored[i]: i};
    items.sort((a, b) {
      final ra = rank[a.id];
      final rb = rank[b.id];
      if (ra != null && rb != null) return ra.compareTo(rb);
      if (ra != null) return -1;
      if (rb != null) return 1;
      return _compareNodes(a, b, mode);
    });
  } else {
    items.sort((a, b) => _compareNodes(a, b, mode));
  }
  return items;
}

int _compareNodes(BookmarkNode a, BookmarkNode b, BookmarkSortMode mode) {
  final aFolder = a is BookmarkFolder;
  final bFolder = b is BookmarkFolder;
  if (aFolder != bFolder) return aFolder ? -1 : 1;
  switch (mode) {
    case BookmarkSortMode.newest:
      final byDate = b.createdAt.compareTo(a.createdAt);
      return byDate != 0 ? byDate : compareBookmarkTitles(a.title, b.title);
    case BookmarkSortMode.oldest:
      final byDate = a.createdAt.compareTo(b.createdAt);
      return byDate != 0 ? byDate : compareBookmarkTitles(a.title, b.title);
    case BookmarkSortMode.title:
      return compareBookmarkTitles(a.title, b.title);
  }
}

/// 自然排序：数字按大小，中文按码点。
int compareBookmarkTitles(String a, String b) {
  final left = a.toLowerCase().runes.toList(growable: false);
  final right = b.toLowerCase().runes.toList(growable: false);
  var i = 0;
  var j = 0;
  while (i < left.length && j < right.length) {
    final l = left[i];
    final r = right[j];
    final lDigit = l >= 0x30 && l <= 0x39;
    final rDigit = r >= 0x30 && r <= 0x39;
    if (lDigit && rDigit) {
      var ni = i;
      var nj = j;
      while (ni < left.length && left[ni] >= 0x30 && left[ni] <= 0x39) {
        ni += 1;
      }
      while (nj < right.length && right[nj] >= 0x30 && right[nj] <= 0x39) {
        nj += 1;
      }
      final ln = int.parse(String.fromCharCodes(left.sublist(i, ni)));
      final rn = int.parse(String.fromCharCodes(right.sublist(j, nj)));
      if (ln != rn) return ln.compareTo(rn);
      i = ni;
      j = nj;
      continue;
    }
    if (l != r) return l.compareTo(r);
    i += 1;
    j += 1;
  }
  return left.length.compareTo(right.length);
}

void normalizeFolderOrder(BookmarkFolder folder) {
  final ids = folder.children.map((child) => child.id).toSet();
  for (final entry in folder.orders.entries.toList()) {
    final filtered = entry.value.where(ids.contains).toList(growable: false);
    if (filtered.isEmpty) {
      folder.orders.remove(entry.key);
    } else {
      folder.orders[entry.key] = filtered;
    }
  }
  for (final child in folder.children) {
    if (child is BookmarkFolder) normalizeFolderOrder(child);
  }
}

/// 拖拽排序：把当前排序模式下看到的顺序写回文件夹。
void setFolderOrder(
  BookmarkFolder folder,
  BookmarkSortMode mode,
  List<String> orderedIds,
) {
  final ids = folder.children.map((child) => child.id).toSet();
  final kept = <String>[];
  for (final id in orderedIds) {
    if (ids.contains(id) && !kept.contains(id)) kept.add(id);
  }
  for (final child in folder.children) {
    if (!kept.contains(child.id)) kept.add(child.id);
  }
  folder.orders[mode.name] = kept;
}

// ---------------------------------------------------------------------------
// 持久化

/// 从快照恢复单个节点（回收站用）。
BookmarkNode? bookmarkNodeFromJson(Object? raw) {
  if (raw is! Map) return null;
  try {
    if (raw['type'] == 'folder') return _readFolder(raw);
    final url = normalizeBookmarkUrl('${raw['url'] ?? ''}');
    if (url == null) return null;
    return BookmarkLink(
      id: '${raw['id'] ?? createBookmarkId()}',
      title: '${raw['title'] ?? url}',
      url: url,
      createdAt: (raw['createdAt'] as num?)?.toInt() ?? 0,
      updatedAt: (raw['updatedAt'] as num?)?.toInt() ?? 0,
    );
  } catch (_) {
    return null;
  }
}

BookmarkFolder? parseStoredBookmarks(Object? raw) {
  if (raw is! Map) return null;
  try {
    var root = _readFolder(raw);
    if (root.id != 'root') {
      root = BookmarkFolder(
        id: 'root',
        title: '全部书签',
        createdAt: root.createdAt,
        updatedAt: root.updatedAt,
        children: root.children,
        orders: root.orders,
      );
    }
    return root;
  } catch (_) {
    return null;
  }
}

BookmarkFolder _readFolder(Map<dynamic, dynamic> json) {
  final children = <BookmarkNode>[];
  final rawChildren = json['children'];
  if (rawChildren is List) {
    for (final item in rawChildren.whereType<Map>()) {
      if (item['type'] == 'folder') {
        children.add(_readFolder(item));
      } else {
        final url = normalizeBookmarkUrl('${item['url'] ?? ''}');
        if (url == null) continue;
        children.add(
          BookmarkLink(
            id: '${item['id'] ?? createBookmarkId()}',
            title: '${item['title'] ?? url}',
            url: url,
            createdAt: (item['createdAt'] as num?)?.toInt() ?? 0,
            updatedAt: (item['updatedAt'] as num?)?.toInt() ?? 0,
          ),
        );
      }
    }
  }
  final orders = <String, List<String>>{};
  final rawOrders = json['orders'];
  if (rawOrders is Map) {
    for (final entry in rawOrders.entries) {
      final value = entry.value;
      if (value is List) {
        orders['${entry.key}'] = value.whereType<String>().toList();
      }
    }
  }
  return BookmarkFolder(
    id: '${json['id'] ?? createBookmarkId()}',
    title: '${json['title'] ?? '未命名文件夹'}',
    createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
    personalToolbar: json['personalToolbar'] == true,
    children: children,
    orders: orders,
  );
}
