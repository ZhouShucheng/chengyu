import 'dart:convert';

/// 旧 Vue Web 在 localStorage 里使用的键；新 Flutter Web 首次启动时只读迁移。
const String legacyBookmarksKey = 'json-toolbox:bookmarks';
const String legacyBookmarkSortKey = 'json-toolbox:bookmark-sort-mode';
const String legacyBookmarkTrashKey = 'json-toolbox:bookmark-trash';
const String legacyJsonDraftKey = 'json-toolbox:draft';
const String legacyThemeKey = 'json-toolbox:theme';

/// 旧 Web localStorage 快照 → 新虚拟应用目录里的文件名 → 文本内容。
///
/// 迁移只做结构转换，不删除旧键；目标文件已存在时由调用方跳过。
Map<String, String> buildLegacyWebMigrationFiles(Map<String, String?> legacy) {
  final result = <String, String>{};
  final bookmarks = _migrateBookmarks(legacy);
  if (bookmarks != null) result['bookmarks.json'] = bookmarks;
  final trash = _migrateBookmarkTrash(legacy);
  if (trash != null) result['bookmarks-trash.json'] = trash;
  final draft = legacy[legacyJsonDraftKey];
  if (draft != null && draft.isNotEmpty) {
    result['json-draft.json'] = jsonEncode({'version': 1, 'text': draft});
  }
  final theme = _migrateThemeMode(legacy[legacyThemeKey]);
  if (theme != null) result['themes.json'] = theme;
  return result;
}

String? _migrateBookmarks(Map<String, String?> legacy) {
  final raw = legacy[legacyBookmarksKey];
  if (raw == null || raw.trim().isEmpty) return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    final rootRaw = decoded['root'] is Map ? decoded['root'] : decoded;
    final root = convertLegacyBookmarkNode(rootRaw);
    if (root == null) return null;
    final sortRaw = legacy[legacyBookmarkSortKey];
    final sort = const {'newest', 'oldest', 'title'}.contains(sortRaw)
        ? sortRaw
        : 'newest';
    return jsonEncode({'version': 1, 'sort': sort, 'root': root});
  } catch (_) {
    return null;
  }
}

String? _migrateBookmarkTrash(Map<String, String?> legacy) {
  final raw = legacy[legacyBookmarkTrashKey];
  if (raw == null || raw.trim().isEmpty) return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    final rawEntries = decoded['entries'];
    if (rawEntries is! List) return null;
    final entries = <Map<String, dynamic>>[];
    for (final item in rawEntries.whereType<Map>()) {
      final node = convertLegacyBookmarkNode(item['item']);
      if (node == null) continue;
      final deletedRaw = item['deletedAt'];
      final deletedAt = deletedRaw is num
          ? DateTime.fromMillisecondsSinceEpoch(deletedRaw.toInt())
                .toIso8601String()
          : '$deletedRaw';
      entries.add({
        'id': '${item['id'] ?? node['id'] ?? ''}',
        'parentId': '${item['parentId'] ?? 'root'}',
        'deletedAt': deletedAt,
        'node': node,
      });
    }
    return jsonEncode({'version': 1, 'entries': entries});
  } catch (_) {
    return null;
  }
}

String? _migrateThemeMode(String? old) {
  final mode = switch (old) {
    'light' => 'day',
    'dark' => 'night',
    'system' => 'system',
    _ => null,
  };
  if (mode == null) return null;
  return jsonEncode({
    'version': 11,
    'mode': mode,
    'selected': null,
    'dayTheme': 'light',
    'nightTheme': 'dark',
    'quickButton': true,
  });
}

/// 旧书签节点用 `addDate` / `lastModified`，Flutter 版用 `createdAt` / `updatedAt`。
Map<String, dynamic>? convertLegacyBookmarkNode(Object? raw) {
  if (raw is! Map) return null;
  final map = <String, dynamic>{...raw.cast<String, dynamic>()};
  final created = map['createdAt'] ?? map['addDate'] ?? 0;
  final updated =
      map['updatedAt'] ?? map['lastModified'] ?? map['addDate'] ?? created;
  map['createdAt'] = created is num ? created.toInt() : 0;
  map['updatedAt'] = updated is num ? updated.toInt() : 0;
  map.remove('addDate');
  map.remove('lastModified');
  final rawChildren = map['children'];
  if (rawChildren is List) {
    final children = <Map<String, dynamic>>[];
    for (final child in rawChildren) {
      final converted = convertLegacyBookmarkNode(child);
      if (converted != null) children.add(converted);
    }
    map['children'] = children;
  }
  final rawOrders = map['orders'];
  if (rawOrders is Map) {
    map['orders'] = {
      for (final entry in rawOrders.entries)
        if (entry.value is List)
          '${entry.key}': [
            for (final id in entry.value as List)
              if (id is String) id,
          ],
    };
  }
  return map;
}
