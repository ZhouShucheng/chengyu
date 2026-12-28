import 'package:chengyu_app/capabilities/music_library/music_library_types.dart';
import 'package:chengyu_app/features/music/session/local_music_index.dart';
import 'package:flutter_test/flutter_test.dart';

LocalMusicItem _item(
  String id, {
  required String title,
  String? artist,
  String folder = 'Music',
  Duration duration = const Duration(minutes: 3),
  DateTime? modifiedAt,
}) => LocalMusicItem(
  id: id,
  uri: 'content://media/$id',
  title: title,
  artist: artist,
  folder: folder,
  duration: duration,
  modifiedAt: modifiedAt,
);

void main() {
  group('本地音乐分组', () {
    test('字母桶：数字 / 拉丁 / 中文拼音首字母 / 其它', () {
      final index = LocalMusicSortIndex();
      expect(index.bucket('七里香'), 'Q');
      expect(index.bucket('周杰伦'), 'Z');
      expect(index.bucket('《七里香》'), 'Q');
      expect(index.bucket('  「稻香」'), 'D');
      expect(index.bucket('2002年的第一场雪'), localMusicDigitBucket);
      expect(index.bucket('Yellow'), 'Y');
      expect(index.bucket('あいうえお'), localMusicOtherBucket);
      expect(index.bucket('———'), localMusicOtherBucket);
    });

    test('拼音与首字母缓存结果一致', () {
      final index = LocalMusicSortIndex();
      expect(index.pinyin('周杰伦'), 'zhoujielun');
      expect(index.initials('周杰伦'), 'zjl');
      expect(index.pinyin('周杰伦'), index.pinyin('周杰伦'));
    });

    test('桶顺序：数字 → A–Z → 其它', () {
      expect(localMusicBucketRank(localMusicDigitBucket), 0);
      expect(localMusicBucketRank('A'), 1);
      expect(localMusicBucketRank('Z'), 26);
      expect(localMusicBucketRank(localMusicOtherBucket), 100);
    });
  });

  group('本地音乐排序', () {
    test('按名称：中文按拼音排、数字在最前、其它最后', () {
      final items = [
        _item('a', title: '稻香'),
        _item('b', title: '2002年的第一场雪'),
        _item('c', title: '安静'),
        _item('d', title: '———'),
        _item('e', title: 'Yellow'),
      ];
      final sorted = visibleLocalMusicItems(items, sort: LocalMusicSort.name);
      expect(sorted.map((item) => item.displayTitle).toList(), [
        '2002年的第一场雪',
        '安静',
        '稻香',
        'Yellow',
        '———',
      ]);
    });

    test('按作者：先按作者拼音分组，再按标题', () {
      final items = [
        _item('a', title: '稻香', artist: '周杰伦'),
        _item('b', title: '倔强', artist: '五月天'),
        _item('c', title: '安静', artist: '周杰伦'),
        _item('d', title: '未知', artist: null),
      ];
      final sorted = visibleLocalMusicItems(items, sort: LocalMusicSort.artist);
      expect(sorted.map((item) => item.displayTitle).toList(), [
        '未知',
        '倔强',
        '安静',
        '稻香',
      ]);
      expect(localMusicBucketFor(sorted.first, LocalMusicSort.artist), 'W');
      final zhou = sorted.firstWhere((item) => item.displayTitle == '稻香');
      expect(localMusicBucketFor(zhou, LocalMusicSort.artist), 'Z');
    });

    test('按时长 / 最近修改保持原逻辑', () {
      final items = [
        _item('a', title: '短', duration: const Duration(seconds: 30)),
        _item('b', title: '长', duration: const Duration(minutes: 6)),
      ];
      final byDuration = visibleLocalMusicItems(
        items,
        sort: LocalMusicSort.duration,
      );
      expect(byDuration.map((item) => item.displayTitle).toList(), ['长', '短']);
      final byModified = visibleLocalMusicItems([
        _item('c', title: '旧', modifiedAt: DateTime(2024)),
        _item('d', title: '新', modifiedAt: DateTime(2025)),
      ], sort: LocalMusicSort.modified);
      expect(byModified.map((item) => item.displayTitle).toList(), ['新', '旧']);
    });
  });

  group('本地音乐搜索', () {
    final items = [
      _item('a', title: '七里香', artist: '周杰伦'),
      _item('b', title: 'Yellow', artist: 'Coldplay', folder: 'Music/Rock'),
    ];

    test('保留标题 / 作者 / 文件夹包含', () {
      expect(
        visibleLocalMusicItems(
          items,
          sort: LocalMusicSort.name,
          query: '七里',
        ).single.displayTitle,
        '七里香',
      );
      expect(
        visibleLocalMusicItems(
          items,
          sort: LocalMusicSort.name,
          query: 'jay',
        ).length,
        0,
      );
      expect(
        visibleLocalMusicItems(
          items,
          sort: LocalMusicSort.name,
          query: 'rock',
        ).length,
        1,
      );
    });

    test('支持拼音（含前缀）与首字母缩写', () {
      List<String> search(String query) => visibleLocalMusicItems(
        items,
        sort: LocalMusicSort.name,
        query: query,
      ).map((item) => item.displayTitle).toList();

      expect(search('zhoujielun'), ['七里香']);
      expect(search('zjl'), ['七里香']);
      expect(search('qilixiang'), ['七里香']);
      expect(search('qlx'), ['七里香']);
      // 像拼音输入法一样，打一半也能命中。
      expect(search('zhoujie'), ['七里香']);
      expect(search('zhou'), ['七里香']);
      // 与关键词无关的字母不命中。
      expect(search('qqq'), isEmpty);
    });
  });

  test('分组：连续相同桶合并，顺序与排序一致', () {
    final items = [
      _item('a', title: '安静'),
      _item('b', title: '八度空间'),
      _item('c', title: '2002年的第一场雪'),
    ];
    final sorted = visibleLocalMusicItems(items, sort: LocalMusicSort.name);
    final sections = groupLocalMusicItems(sorted, sort: LocalMusicSort.name);
    expect(sections.map((section) => section.bucket).toList(), [
      localMusicDigitBucket,
      'A',
      'B',
    ]);
    expect(sections.first.items.length, 1);
    expect(sections.last.items.single.displayTitle, '八度空间');
  });
}
