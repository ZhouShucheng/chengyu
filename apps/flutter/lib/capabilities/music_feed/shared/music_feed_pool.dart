import '../music_feed_types.dart';

/// 内置平台音源的通用候选池：缓存歌曲列表，按轮转游标分页并过滤已看过的 id。
///
/// 新平台（QQ / 网易云等）只需要把自己的热歌 / 推荐歌单歌曲放进候选池，
/// 分页、去重、换一批时的轮转与排除逻辑都复用这里。
class MusicFeedPool {
  MusicFeedPool({
    DateTime Function()? now,
    this.ttl = const Duration(minutes: 10),
  }) : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final Duration ttl;

  List<MusicFeedItem> _items = const [];
  DateTime? _cachedAt;
  int _rotation = 0;

  bool get isFresh {
    final cachedAt = _cachedAt;
    if (cachedAt == null) return false;
    return _now().difference(cachedAt) < ttl;
  }

  bool get isEmpty => _items.isEmpty;

  void replace(List<MusicFeedItem> items) {
    _items = List<MusicFeedItem>.unmodifiable(items);
    _cachedAt = _now();
    if (_items.isNotEmpty) _rotation = _rotation % _items.length;
  }

  void clear() {
    _items = const [];
    _cachedAt = null;
    _rotation = 0;
  }

  MusicFeedPage page({
    String? cursor,
    int limit = 20,
    Iterable<String> excludeIds = const [],
  }) {
    if (_items.isEmpty) {
      return const MusicFeedPage(items: [], nextCursor: null, hasMore: false);
    }
    final safeLimit = limit.clamp(1, 50);
    final excluded = excludeIds.toSet();
    final parsed = _Cursor.tryParse(cursor);
    int rotation;
    int offset;
    if (parsed != null) {
      rotation = parsed.rotation % _items.length;
      offset = parsed.offset.clamp(0, _items.length);
    } else {
      rotation = _rotation % _items.length;
      _rotation = (rotation + safeLimit) % _items.length;
      offset = 0;
    }
    final result = <MusicFeedItem>[];
    var index = offset;
    while (index < _items.length && result.length < safeLimit) {
      final item = _items[(rotation + index) % _items.length];
      index += 1;
      if (excluded.contains(item.id)) continue;
      result.add(item);
    }
    // 只有完整扫描完当前轮次才算没有更多，避免被过滤项误判提前结束。
    final hasMore = index < _items.length;
    return MusicFeedPage(
      items: List.unmodifiable(result),
      nextCursor: hasMore ? _Cursor(rotation, index).encode() : null,
      hasMore: hasMore,
    );
  }
}

class _Cursor {
  const _Cursor(this.rotation, this.offset);

  final int rotation;
  final int offset;

  String encode() => '$rotation:$offset';

  static _Cursor? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final parts = raw.split(':');
    if (parts.length != 2) return null;
    final rotation = int.tryParse(parts[0]);
    final offset = int.tryParse(parts[1]);
    if (rotation == null || offset == null || rotation < 0 || offset < 0) {
      return null;
    }
    return _Cursor(rotation, offset);
  }
}
