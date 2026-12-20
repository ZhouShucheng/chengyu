import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../../../capabilities/music_library/music_library.dart';

/// 本地音乐内嵌封面在 `MusicTrack.cover` 里的前缀；
/// 后面跟音频的 `content://` 地址。
const String localArtworkPrefix = 'embedded:';

/// 本地内嵌封面缓存：按音频 URI 按需读取并缓存少量压缩后的图片字节。
class MusicArtworkCache {
  MusicArtworkCache._();

  static const int _maxEntries = 120;
  static final LinkedHashMap<String, Uint8List?> _cache =
      LinkedHashMap<String, Uint8List?>();
  static final Map<String, Future<Uint8List?>> _pending = {};
  static MusicLibrary? _library;

  /// 测试可注入固定加载器。
  @visibleForTesting
  static Future<Uint8List?> Function(String uri)? loaderOverride;

  static MusicLibrary get _defaultLibrary => _library ??= createMusicLibrary();

  /// 是否已经知道该曲目的封面结果（包括没有封面）。
  static bool contains(String uri) => _cache.containsKey(uri);

  /// 同步读取已缓存的封面字节；没有封面或尚未加载时返回 null。
  static Uint8List? peek(String uri) => _cache[uri];

  static Future<Uint8List?> load(String uri) {
    if (_cache.containsKey(uri)) return Future.value(_cache[uri]);
    final pending = _pending[uri];
    if (pending != null) return pending;
    final future = () async {
      Uint8List? bytes;
      try {
        final override = loaderOverride;
        bytes = override != null
            ? await override(uri)
            : await _defaultLibrary.loadArtwork(uri);
      } catch (_) {
        bytes = null;
      }
      _pending.remove(uri);
      _cache.remove(uri);
      _cache[uri] = bytes;
      while (_cache.length > _maxEntries) {
        _cache.remove(_cache.keys.first);
      }
      return bytes;
    }();
    _pending[uri] = future;
    return future;
  }

  @visibleForTesting
  static void resetForTest() {
    _cache.clear();
    _pending.clear();
    loaderOverride = null;
  }
}
