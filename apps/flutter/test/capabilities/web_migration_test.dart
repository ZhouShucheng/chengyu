import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/web/legacy_web_migration.dart';
import 'package:chengyu_app/core/bookmarks/bookmarks.dart';

void main() {
  test('旧 Web 书签、回收站、草稿与主题模式迁移为新文件格式', () {
    final legacy = <String, String?>{
      legacyBookmarksKey: jsonEncode({
        'version': 1,
        'root': {
          'type': 'folder',
          'id': 'root',
          'title': '全部书签',
          'addDate': 10,
          'children': [
            {
              'type': 'folder',
              'id': 'f1',
              'title': '开发',
              'addDate': 20,
              'lastModified': 30,
              'orders': {
                'newest': ['b1'],
              },
              'children': [
                {
                  'type': 'bookmark',
                  'id': 'b1',
                  'title': '示例',
                  'url': 'https://example.com/',
                  'addDate': 40,
                },
              ],
            },
          ],
        },
      }),
      legacyBookmarkSortKey: 'title',
      legacyBookmarkTrashKey: jsonEncode({
        'version': 1,
        'retentionDays': 30,
        'entries': [
          {
            'id': 'b2',
            'parentId': 'f1',
            'path': ['全部书签', '开发'],
            'deletedAt': 1700000000000,
            'expiresAt': 1702592000000,
            'item': {
              'type': 'bookmark',
              'id': 'b2',
              'title': '已删',
              'url': 'https://example.com/deleted',
              'addDate': 50,
            },
          },
        ],
      }),
      legacyJsonDraftKey: '{"name":"成屿"}',
      legacyThemeKey: 'dark',
    };

    final files = buildLegacyWebMigrationFiles(legacy);
    expect(
      files.keys,
      containsAll([
        'bookmarks.json',
        'bookmarks-trash.json',
        'json-draft.json',
        'themes.json',
      ]),
    );

    final bookmarks = jsonDecode(files['bookmarks.json']!) as Map;
    expect(bookmarks['version'], 1);
    expect(bookmarks['sort'], 'title');
    final root = parseStoredBookmarks(bookmarks['root']);
    expect(root, isNotNull);
    expect(root!.createdAt, 10);
    final folder = root.children.single as BookmarkFolder;
    expect(folder.title, '开发');
    expect(folder.createdAt, 20);
    expect(folder.updatedAt, 30);
    expect(folder.orders['newest'], ['b1']);
    final link = folder.children.single as BookmarkLink;
    expect(link.url, 'https://example.com/');
    expect(link.createdAt, 40);
    expect(link.updatedAt, 40);
    final rawFolder = (bookmarks['root'] as Map)['children'][0] as Map;
    expect(rawFolder.containsKey('addDate'), isFalse);
    expect(rawFolder.containsKey('lastModified'), isFalse);

    final trash = jsonDecode(files['bookmarks-trash.json']!) as Map;
    final entry = (trash['entries'] as List).single as Map;
    expect(entry['id'], 'b2');
    expect(entry['parentId'], 'f1');
    expect(DateTime.tryParse('${entry['deletedAt']}'), isNotNull);
    expect((entry['node'] as Map)['title'], '已删');
    expect((entry['node'] as Map).containsKey('addDate'), isFalse);

    final draft = jsonDecode(files['json-draft.json']!) as Map;
    expect(draft['text'], '{"name":"成屿"}');

    final theme = jsonDecode(files['themes.json']!) as Map;
    expect(theme['mode'], 'night');
  });

  test('损坏的旧数据被忽略且没有旧数据时不生成迁移文件', () {
    final empty = buildLegacyWebMigrationFiles(const {});
    expect(empty, isEmpty);

    final broken = buildLegacyWebMigrationFiles(const {
      legacyBookmarksKey: '{bad json',
      legacyBookmarkTrashKey: '{"version":1,"entries":"bad"}',
      legacyThemeKey: 'unknown',
    });
    expect(broken, isEmpty);
  });
}
