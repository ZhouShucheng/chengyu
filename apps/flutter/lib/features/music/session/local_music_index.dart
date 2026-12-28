import 'package:pinyin/pinyin.dart';

import '../../../capabilities/music_library/music_library.dart';
import 'music_sources.dart';

/// 本地音乐的排序方式。
enum LocalMusicSort { name, artist, duration, modified }

extension LocalMusicSortLabel on LocalMusicSort {
  String get label => switch (this) {
    LocalMusicSort.name => '按名称',
    LocalMusicSort.artist => '按作者',
    LocalMusicSort.duration => '按时长',
    LocalMusicSort.modified => '按最近修改',
  };

  /// 只有按名称 / 按作者才有字母分组（时长、时间没有字母概念）。
  bool get grouped =>
      this == LocalMusicSort.name || this == LocalMusicSort.artist;
}

/// 数字开头的条目统一放这一组（索引条上显示 `0-9`）。
const String localMusicDigitBucket = '0-9';

/// 符号、日文、韩文、无作者等无法归入字母的条目。
const String localMusicOtherBucket = '#';

/// 索引条上的字母顺序：数字 → A–Z → 其它。
int localMusicBucketRank(String bucket) {
  if (bucket == localMusicDigitBucket) return 0;
  if (bucket.length == 1) {
    final code = bucket.codeUnitAt(0);
    if (code >= 0x41 && code <= 0x5A) return 1 + (code - 0x41);
  }
  return 100;
}

/// 一组连续的字母分区。
class LocalMusicSection {
  const LocalMusicSection({required this.bucket, required this.items});

  final String bucket;
  final List<LocalMusicItem> items;

  String get label => bucket;
}

/// 拼音 / 分组的会话内缓存：833 首的量级每首只算一次。
class LocalMusicSortIndex {
  final Map<String, String> _pinyin = {};
  final Map<String, String> _initials = {};
  final Map<String, String> _buckets = {};

  /// 去掉声调的完整拼音（拉丁字母原样保留，中文转拼音）。
  String pinyin(String text) =>
      _pinyin.putIfAbsent(text, () => _toPinyin(text));

  /// 每字首字母缩写，例如「周杰伦」→ `zjl`。
  String initials(String text) =>
      _initials.putIfAbsent(text, () => _toInitials(text));

  /// 条目落在索引条的哪一格。
  String bucket(String text) =>
      _buckets.putIfAbsent(text, () => _toBucket(text));
}

String _toPinyin(String text) {
  final value = text.trim();
  if (value.isEmpty) return '';
  final raw = PinyinHelper.getPinyin(
    value,
    separator: '',
    format: PinyinFormat.WITHOUT_TONE,
  ).toLowerCase();
  // 空格与标点会让「A 示例曲目」排在「安静」前面，排序键只留字母和数字。
  final compact = raw.replaceAll(RegExp(r'[^a-z0-9]'), '');
  return compact.isEmpty ? value.toLowerCase() : compact;
}

String _toInitials(String text) {
  final value = text.trim();
  if (value.isEmpty) return '';
  return PinyinHelper.getShortPinyin(value).toLowerCase();
}

bool _isAsciiLetter(int code) =>
    (code >= 0x41 && code <= 0x5A) || (code >= 0x61 && code <= 0x7A);

bool _isDigit(int code) => code >= 0x30 && code <= 0x39;

bool _isCjk(int code) =>
    (code >= 0x3400 && code <= 0x4DBF) ||
    (code >= 0x4E00 && code <= 0x9FFF) ||
    (code >= 0xF900 && code <= 0xFAFF) ||
    (code >= 0x20000 && code <= 0x2FA1F);

/// 跳过开头的空白与标点（《》、引号、括号、破折号），按第一个「像内容」的字
/// 决定分组，避免《七里香》整首歌掉进 `#`。
String? _firstContentChar(String text) {
  for (final rune in text.trim().runes) {
    if (_isAsciiLetter(rune) || _isDigit(rune) || _isCjk(rune)) {
      return String.fromCharCode(rune);
    }
  }
  return null;
}

String _toBucket(String text) {
  final char = _firstContentChar(text);
  if (char == null) return localMusicOtherBucket;
  final code = char.runes.first;
  if (_isDigit(code)) return localMusicDigitBucket;
  if (_isAsciiLetter(code)) return char.toUpperCase();
  if (_isCjk(code)) {
    final initials = PinyinHelper.getShortPinyin(char).toUpperCase();
    if (initials.isNotEmpty) {
      final first = initials.codeUnitAt(0);
      if (first >= 0x41 && first <= 0x5A) {
        return String.fromCharCode(first);
      }
    }
  }
  return localMusicOtherBucket;
}

/// 某个条目在当前排序方式下的分组（按名称看标题，按作者看作者）。
String localMusicBucketFor(
  LocalMusicItem item,
  LocalMusicSort sort, {
  LocalMusicSortIndex? index,
}) {
  final idx = index ?? LocalMusicSortIndex();
  final text = sort == LocalMusicSort.artist
      ? localMusicArtist(item)
      : item.displayTitle;
  return idx.bucket(text);
}

/// 过滤 + 排序：搜索保留原有「标题 / 作者 / 文件夹包含关键词」，
/// 另外支持完整拼音（`zhoujielun`）与首字母缩写（`zjl`）。
List<LocalMusicItem> visibleLocalMusicItems(
  List<LocalMusicItem> items, {
  required LocalMusicSort sort,
  String query = '',
  LocalMusicSortIndex? index,
}) {
  final idx = index ?? LocalMusicSortIndex();
  final keyword = query.trim().toLowerCase();
  final list = <LocalMusicItem>[
    for (final item in items)
      if (keyword.isEmpty || _matches(item, keyword, idx)) item,
  ];
  list.sort((a, b) => _compare(a, b, sort, idx));
  return list;
}

bool _matches(LocalMusicItem item, String keyword, LocalMusicSortIndex index) {
  final title = item.displayTitle;
  final artist = localMusicArtist(item);
  if (title.toLowerCase().contains(keyword) ||
      artist.toLowerCase().contains(keyword) ||
      item.folder.toLowerCase().contains(keyword)) {
    return true;
  }
  // 拼音只在关键词像拼音时参与，避免把普通文字查询放大成噪音。
  if (!RegExp(r'^[a-z0-9]+$').hasMatch(keyword)) return false;
  if (index.pinyin(title).contains(keyword) ||
      index.pinyin(artist).contains(keyword)) {
    return true;
  }
  // 首字母缩写至少两个字符才有意义（`z` 会命中几乎全部）。
  if (keyword.length >= 2) {
    if (index.initials(title).contains(keyword)) return true;
    if (index.initials(artist).contains(keyword)) return true;
  }
  return false;
}

int _compare(
  LocalMusicItem a,
  LocalMusicItem b,
  LocalMusicSort sort,
  LocalMusicSortIndex index,
) {
  switch (sort) {
    case LocalMusicSort.duration:
      final result = b.duration.compareTo(a.duration);
      if (result != 0) return result;
      break;
    case LocalMusicSort.modified:
      final result = (b.modifiedAt ?? DateTime(0)).compareTo(
        a.modifiedAt ?? DateTime(0),
      );
      if (result != 0) return result;
      break;
    case LocalMusicSort.name:
    case LocalMusicSort.artist:
      final bucketA = localMusicBucketFor(a, sort, index: index);
      final bucketB = localMusicBucketFor(b, sort, index: index);
      final rankA = localMusicBucketRank(bucketA);
      final rankB = localMusicBucketRank(bucketB);
      if (rankA != rankB) return rankA.compareTo(rankB);
      final textA = sort == LocalMusicSort.artist
          ? localMusicArtist(a)
          : a.displayTitle;
      final textB = sort == LocalMusicSort.artist
          ? localMusicArtist(b)
          : b.displayTitle;
      final result = index.pinyin(textA).compareTo(index.pinyin(textB));
      if (result != 0) return result;
      if (sort == LocalMusicSort.artist) {
        final byTitle = index
            .pinyin(a.displayTitle)
            .compareTo(index.pinyin(b.displayTitle));
        if (byTitle != 0) return byTitle;
      }
      break;
  }
  // 兜底：同一排序键时保持稳定，不因刷新抖动。
  return localMusicIdentity(a).compareTo(localMusicIdentity(b));
}

/// 本地音乐的分组卡片：艺术家视图与专辑视图共用。
class LocalMusicGroup {
  const LocalMusicGroup({
    required this.name,
    required this.subtitle,
    required this.items,
    required this.bucket,
    required this.coverItem,
  });

  /// 卡片标题（艺术家名 / 专辑名）。
  final String name;

  /// 副标题（艺术家视图为「N 首」，专辑视图为「艺术家 · N 首」）。
  final String subtitle;

  final List<LocalMusicItem> items;

  /// 索引条分组；缺标签的条目统一放 `#`。
  final String bucket;

  /// 卡片封面取组内第一条的内嵌封面。
  final LocalMusicItem coverItem;
}

const String unknownArtistName = '未知作者';
const String unknownAlbumName = '未知专辑';

String _normalizeKey(String value) => value.trim().toLowerCase();

bool _nameMatches(String name, String keyword, LocalMusicSortIndex index) {
  if (keyword.isEmpty) return true;
  final lower = name.toLowerCase();
  if (lower.contains(keyword)) return true;
  if (!RegExp(r'^[a-z0-9]+$').hasMatch(keyword)) return false;
  if (index.pinyin(name).contains(keyword)) return true;
  if (keyword.length >= 2 && index.initials(name).contains(keyword)) {
    return true;
  }
  return false;
}

/// 按艺术家分组并排序（缺名字的归「未知作者」，落 `#` 组）。
List<LocalMusicGroup> localMusicArtistGroups(
  List<LocalMusicItem> items, {
  LocalMusicSortIndex? index,
  String query = '',
}) {
  final idx = index ?? LocalMusicSortIndex();
  final keyword = query.trim().toLowerCase();
  final buckets = <String, List<LocalMusicItem>>{};
  final names = <String, String>{};
  for (final item in items) {
    final raw = item.displayArtist?.trim() ?? '';
    final key = raw.isEmpty ? '' : _normalizeKey(raw);
    buckets.putIfAbsent(key, () => <LocalMusicItem>[]).add(item);
    names.putIfAbsent(key, () => raw.isEmpty ? unknownArtistName : raw);
  }
  final groups = <LocalMusicGroup>[];
  for (final entry in buckets.entries) {
    final name = names[entry.key]!;
    if (!_nameMatches(name, keyword, idx)) continue;
    groups.add(
      LocalMusicGroup(
        name: name,
        subtitle: '${entry.value.length} 首',
        items: entry.value,
        bucket: entry.key.isEmpty ? localMusicOtherBucket : idx.bucket(name),
        coverItem: entry.value.first,
      ),
    );
  }
  _sortGroups(groups, idx);
  return groups;
}

/// 按「专辑名 + 艺术家」分组并排序（同名但不同艺术家分开）。
List<LocalMusicGroup> localMusicAlbumGroups(
  List<LocalMusicItem> items, {
  LocalMusicSortIndex? index,
  String query = '',
}) {
  final idx = index ?? LocalMusicSortIndex();
  final keyword = query.trim().toLowerCase();
  final buckets = <String, List<LocalMusicItem>>{};
  final names = <String, String>{};
  final artists = <String, String>{};
  for (final item in items) {
    final album = item.album?.trim() ?? '';
    final artist = item.displayArtist?.trim() ?? '';
    final key =
        '${album.isEmpty ? '' : _normalizeKey(album)}\u0000${artist.isEmpty ? '' : _normalizeKey(artist)}';
    buckets.putIfAbsent(key, () => <LocalMusicItem>[]).add(item);
    names.putIfAbsent(key, () => album.isEmpty ? unknownAlbumName : album);
    artists.putIfAbsent(key, () => artist.isEmpty ? unknownArtistName : artist);
  }
  final groups = <LocalMusicGroup>[];
  for (final entry in buckets.entries) {
    final name = names[entry.key]!;
    final artist = artists[entry.key]!;
    final albumKnown = !entry.key.startsWith('\u0000');
    if (!_nameMatches(name, keyword, idx) &&
        !_nameMatches(artist, keyword, idx)) {
      continue;
    }
    groups.add(
      LocalMusicGroup(
        name: name,
        subtitle: '$artist · ${entry.value.length} 首',
        items: entry.value,
        bucket: albumKnown ? idx.bucket(name) : localMusicOtherBucket,
        coverItem: entry.value.first,
      ),
    );
  }
  _sortGroups(groups, idx);
  return groups;
}

void _sortGroups(List<LocalMusicGroup> groups, LocalMusicSortIndex idx) {
  groups.sort((a, b) {
    final rank = localMusicBucketRank(a.bucket)
        .compareTo(localMusicBucketRank(b.bucket));
    if (rank != 0) return rank;
    final byName = idx.pinyin(a.name).compareTo(idx.pinyin(b.name));
    if (byName != 0) return byName;
    return a.subtitle.compareTo(b.subtitle);
  });
}

/// 把已排序的条目切成连续的字母分区。
List<LocalMusicSection> groupLocalMusicItems(
  List<LocalMusicItem> sorted, {
  required LocalMusicSort sort,
  LocalMusicSortIndex? index,
}) {
  final idx = index ?? LocalMusicSortIndex();
  final sections = <LocalMusicSection>[];
  for (final item in sorted) {
    final bucket = localMusicBucketFor(item, sort, index: idx);
    if (sections.isEmpty || sections.last.bucket != bucket) {
      sections.add(LocalMusicSection(bucket: bucket, items: [item]));
    } else {
      sections.last.items.add(item);
    }
  }
  return sections;
}
