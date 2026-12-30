import 'package:chengyu_app/features/video/session/video_models.dart';
import 'package:chengyu_app/features/video/session/video_stores.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('播放标记按时间排序并写回本地存储，重开后能恢复', () async {
    final sink = MemoryVideoBookmarksSink();
    final store = VideoBookmarksStore(sink: sink);
    await store.load();
    final later = await store.add('series#0', const Duration(seconds: 80));
    await store.add('series#0', const Duration(seconds: 10));
    await store.rename('series#0', later.id, '结尾彩蛋');
    expect(store.listFor('series#0').map((item) => item.position), const [
      Duration(seconds: 10),
      Duration(seconds: 80),
    ]);
    expect(store.listFor('series#0').last.label, '结尾彩蛋');
    await store.flush();
    store.dispose();

    final reopened = VideoBookmarksStore(sink: sink);
    await reopened.load();
    final restored = reopened.listFor('series#0');
    expect(restored, hasLength(2));
    expect(restored.first.label, '标记 0:10');
    expect(restored.last.label, '结尾彩蛋');
    expect(restored.last.position, const Duration(seconds: 80));
    reopened.dispose();
  });

  test('播放标记支持删除与空标签回退默认名称', () async {
    final sink = MemoryVideoBookmarksSink();
    final store = VideoBookmarksStore(sink: sink);
    await store.load();
    final bookmark = await store.add(
      'series#1',
      const Duration(seconds: 25),
      label: '   ',
    );
    expect(bookmark.label, '标记 0:25');
    await store.rename('series#1', bookmark.id, '   ');
    expect(store.listFor('series#1').single.label, '标记 0:25');
    await store.remove('series#1', bookmark.id);
    expect(store.listFor('series#1'), isEmpty);
    store.dispose();
  });

  test('非法播放标记在解析时被忽略', () {
    expect(VideoBookmark.tryParse(null), isNull);
    expect(VideoBookmark.tryParse({'id': '', 'positionMs': 10}), isNull);
    expect(VideoBookmark.tryParse({'id': 'a', 'positionMs': -1}), isNull);
    final parsed = VideoBookmark.tryParse({
      'id': 'a',
      'positionMs': 5000,
      'label': '',
      'createdAt': 1000,
    });
    expect(parsed, isNotNull);
    expect(parsed!.label, '标记 0:05');
    expect(parsed.position, const Duration(seconds: 5));
  });
}
