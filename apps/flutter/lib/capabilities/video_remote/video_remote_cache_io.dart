import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import 'video_remote_types.dart';

const String _indexFileName = 'index.json';
const String _cacheSubdir = 'video-remote-cache';
const int _indexVersion = 1;
const Duration _entryTtl = Duration(days: 7);

class _CacheEntryRecord {
  _CacheEntryRecord({
    required this.key,
    required this.hash,
    this.seriesId = '',
    this.episodeIndex = 0,
    this.episodeId = '',
    this.title = '',
    this.coverUrl,
    this.qualityId = '',
    this.qualityLabel = '',
    this.sourceId = 'hongguo',
    this.sourceLabel = '红果短剧',
    this.durationMs = 0,
    this.totalSize = 0,
    this.audioTotalSize = 0,
    this.lastAccessMs = 0,
    this.updatedMs = 0,
    Map<String, int>? chunks,
    Map<String, int>? audioChunks,
  }) : chunks = chunks ?? <String, int>{},
       audioChunks = audioChunks ?? <String, int>{};

  final String key;
  final String hash;
  String seriesId;
  int episodeIndex;
  String episodeId;
  String title;
  String? coverUrl;
  String qualityId;
  String qualityLabel;
  String sourceId;
  String sourceLabel;
  int durationMs;
  int totalSize;
  int audioTotalSize;
  int lastAccessMs;
  int updatedMs;

  /// 已缓存的视频密文块：`<chunkIndex>` → 字节长度。
  final Map<String, int> chunks;

  /// 已缓存的独立音轨密文块（长片 DASH）。
  final Map<String, int> audioChunks;

  int get videoBytes => chunks.values.fold<int>(0, (a, b) => a + b);
  int get audioBytes => audioChunks.values.fold<int>(0, (a, b) => a + b);
  int get totalCachedBytes => videoBytes + audioBytes;
  int get combinedTotalSize => totalSize + audioTotalSize;

  RemoteVideoCacheEntry toEntry() => RemoteVideoCacheEntry(
    key: key,
    hash: hash,
    seriesId: seriesId,
    episodeIndex: episodeIndex,
    episodeId: episodeId,
    title: title,
    coverUrl: coverUrl,
    qualityId: qualityId,
    qualityLabel: qualityLabel,
    sourceId: sourceId,
    sourceLabel: sourceLabel,
    durationMs: durationMs,
    totalSize: combinedTotalSize,
    cachedBytes: totalCachedBytes,
    lastAccessMs: lastAccessMs,
    updatedMs: updatedMs,
  );

  void applyMeta(RemoteVideoCacheMeta? meta) {
    if (meta == null) return;
    if (meta.seriesId.isNotEmpty) seriesId = meta.seriesId;
    if (meta.episodeId.isNotEmpty) episodeId = meta.episodeId;
    if (meta.title.isNotEmpty) title = meta.title;
    if (meta.coverUrl != null && meta.coverUrl!.trim().isNotEmpty) {
      coverUrl = meta.coverUrl!.trim();
    }
    if (meta.qualityId.isNotEmpty) qualityId = meta.qualityId;
    if (meta.qualityLabel.isNotEmpty) qualityLabel = meta.qualityLabel;
    if (meta.sourceId.isNotEmpty) sourceId = meta.sourceId;
    if (meta.sourceLabel.isNotEmpty) sourceLabel = meta.sourceLabel;
    if (meta.durationMs > 0) durationMs = meta.durationMs;
    if (meta.episodeIndex >= 0) episodeIndex = meta.episodeIndex;
  }

  Map<String, Object?> toJson() => {
    'key': key,
    'hash': hash,
    'seriesId': seriesId,
    'episodeIndex': episodeIndex,
    'episodeId': episodeId,
    'title': title,
    if (coverUrl != null && coverUrl!.isNotEmpty) 'coverUrl': coverUrl,
    'qualityId': qualityId,
    'qualityLabel': qualityLabel,
    'sourceId': sourceId,
    'sourceLabel': sourceLabel,
    'durationMs': durationMs,
    'totalSize': totalSize,
    if (audioTotalSize > 0) 'audioTotalSize': audioTotalSize,
    'lastAccessMs': lastAccessMs,
    'updatedMs': updatedMs,
    'chunks': chunks,
    if (audioChunks.isNotEmpty) 'audioChunks': audioChunks,
  };

  static _CacheEntryRecord? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final key = '${raw['key'] ?? ''}'.trim();
    final hash = '${raw['hash'] ?? ''}'.trim();
    if (key.isEmpty || hash.isEmpty) return null;
    int intVal(Object? v) => v is num ? v.toInt() : 0;
    Map<String, int> parseChunks(Object? v) {
      final result = <String, int>{};
      if (v is Map) {
        v.forEach((k, val) {
          final size = intVal(val);
          if (k is String && size > 0 && int.tryParse(k) != null) {
            result[k] = size;
          }
        });
      }
      return result;
    }

    final coverRaw = raw['coverUrl'];
    return _CacheEntryRecord(
      key: key,
      hash: hash,
      seriesId: '${raw['seriesId'] ?? ''}',
      episodeIndex: math.max(0, intVal(raw['episodeIndex'])),
      episodeId: '${raw['episodeId'] ?? ''}',
      title: '${raw['title'] ?? ''}',
      coverUrl: coverRaw is String && coverRaw.trim().isNotEmpty
          ? coverRaw.trim()
          : null,
      qualityId: '${raw['qualityId'] ?? ''}',
      qualityLabel: '${raw['qualityLabel'] ?? ''}',
      sourceId: '${raw['sourceId'] ?? 'hongguo'}',
      sourceLabel: '${raw['sourceLabel'] ?? '红果短剧'}',
      durationMs: math.max(0, intVal(raw['durationMs'])),
      totalSize: math.max(0, intVal(raw['totalSize'])),
      audioTotalSize: math.max(0, intVal(raw['audioTotalSize'])),
      lastAccessMs: math.max(0, intVal(raw['lastAccessMs'])),
      updatedMs: math.max(0, intVal(raw['updatedMs'])),
      chunks: parseChunks(raw['chunks']),
      audioChunks: parseChunks(raw['audioChunks']),
    );
  }
}

/// 在线视频密文稀疏块磁盘缓存（纯 Dart，默认 3 GB / 7 天 LRU）。
///
/// - 存放位置：App 私有缓存目录 `<cacheDir>/video-remote-cache/`，不进公共 `Download/`。
/// - 只存 CDN 原始密文字节与剧集展示元数据，不存播放直链 URL、Cookie 或内容密钥。
/// - 按 512 KB 固定块 `<hash>/<idx>.blk` 保存；音轨使用 `a_<idx>.blk`。
/// - 所有 I/O 包 `try/catch`，任何磁盘异常都会静默降级为纯在线拉取，不影响播放。
class RemoteVideoDiskCache extends RemoteVideoCacheController {
  RemoteVideoDiskCache({
    this._directoryProvider,
    int maxBytes = defaultRemoteVideoCacheLimitMb * 1024 * 1024,
    this.chunkSize = remoteVideoCacheChunkBytes,
    this.ttl = _entryTtl,
    bool? supported,
    DateTime Function()? clock,
  }) : _maxBytes = maxBytes < 0 ? 0 : maxBytes,
       _supportedOverride = supported,
       _clock = clock ?? DateTime.now;

  static final RemoteVideoDiskCache shared = RemoteVideoDiskCache();

  final Future<Directory> Function()? _directoryProvider;
  final int chunkSize;
  final Duration ttl;
  final bool? _supportedOverride;
  final DateTime Function() _clock;

  final Map<String, _CacheEntryRecord> _records = {};
  Directory? _root;
  Future<void>? _loading;
  Timer? _persistTimer;
  bool _loaded = false;
  bool _dirty = false;
  bool _disposed = false;
  int _maxBytes;

  @override
  bool get supported => _supportedOverride ?? Platform.isAndroid;

  @override
  bool get loaded => _loaded;

  @override
  int get maxBytes => _maxBytes;

  bool get enabled => supported && _maxBytes > 0;

  @override
  List<RemoteVideoCacheEntry> get entries {
    final list = [
      for (final record in _records.values)
        if (record.totalCachedBytes > 0) record.toEntry(),
    ]..sort((a, b) => b.lastAccessMs.compareTo(a.lastAccessMs));
    return List<RemoteVideoCacheEntry>.unmodifiable(list);
  }

  @override
  int get totalBytes => _records.values.fold<int>(
    0,
    (sum, entry) => sum + entry.totalCachedBytes,
  );

  static String hashKey(String key) =>
      sha256.convert(utf8.encode(key)).toString();

  int expectedChunkLength(int totalSize, int chunkIndex) {
    if (totalSize <= 0 || chunkIndex < 0) return 0;
    final start = chunkIndex * chunkSize;
    if (start >= totalSize) return 0;
    return math.min(chunkSize, totalSize - start);
  }

  Future<Directory?> _ensureRoot() async {
    if (!supported) return null;
    final existing = _root;
    if (existing != null) return existing;
    try {
      final base = _directoryProvider != null
          ? await _directoryProvider()
          : Directory(
              '${(await getApplicationCacheDirectory()).path}/$_cacheSubdir',
            );
      await base.create(recursive: true);
      _root = base;
      return base;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> load() {
    if (_loaded) return Future<void>.value();
    final pending = _loading;
    if (pending != null) return pending;
    final future = _loadInternal();
    _loading = future;
    return future;
  }

  Future<void> _loadInternal() async {
    try {
      final root = await _ensureRoot();
      if (root == null) {
        _loaded = true;
        _notify();
        return;
      }
      final indexFile = File('${root.path}/$_indexFileName');
      if (await indexFile.exists()) {
        final raw = jsonDecode(await indexFile.readAsString());
        if (raw is Map && raw['entries'] is List) {
          for (final item in raw['entries'] as List) {
            final record = _CacheEntryRecord.fromJson(item);
            if (record != null) {
              _records[record.key] = record;
            }
          }
        }
      }
      await _pruneExpiredAndOverflow(persistImmediately: false);
    } catch (_) {
      // 索引损坏时忽略并从空缓存开始，不影响在线播放。
    } finally {
      _loaded = true;
      _loading = null;
      _notify();
    }
  }

  @override
  Future<void> refresh() async {
    if (!supported) return;
    await load();
    await _pruneExpiredAndOverflow(persistImmediately: true);
    _notify();
  }

  @override
  Future<void> setMaxBytes(int bytes) async {
    final next = bytes < 0 ? 0 : bytes;
    if (_maxBytes == next) return;
    _maxBytes = next;
    await load();
    await _pruneExpiredAndOverflow(persistImmediately: true);
    _notify();
  }

  Future<int?> knownTotalSize(String key, {required bool audio}) async {
    if (!supported || key.trim().isEmpty) return null;
    await load();
    final record = _records[key];
    if (record == null) return null;
    final total = audio ? record.audioTotalSize : record.totalSize;
    if (total <= 0) return null;
    final now = _clock().millisecondsSinceEpoch;
    if (record.updatedMs > 0 && now - record.updatedMs > ttl.inMilliseconds) {
      return null;
    }
    return total;
  }

  Future<void> touchEntry(
    String key, {
    required int totalSize,
    required bool audio,
    RemoteVideoCacheMeta? meta,
  }) async {
    if (!enabled || key.trim().isEmpty || totalSize <= 0) return;
    await load();
    final now = _clock().millisecondsSinceEpoch;
    final record = _records.putIfAbsent(
      key,
      () => _CacheEntryRecord(
        key: key,
        hash: hashKey(key),
        lastAccessMs: now,
        updatedMs: now,
      ),
    );
    var changed = false;
    if (audio) {
      if (record.audioTotalSize != totalSize) {
        if (record.audioTotalSize > 0 && record.audioChunks.isNotEmpty) {
          await _deleteTrackChunks(record, audio: true);
        }
        record.audioTotalSize = totalSize;
        changed = true;
      }
    } else {
      if (record.totalSize != totalSize) {
        if (record.totalSize > 0 && record.chunks.isNotEmpty) {
          await _deleteTrackChunks(record, audio: false);
        }
        record.totalSize = totalSize;
        changed = true;
      }
    }
    record.applyMeta(meta);
    record.lastAccessMs = now;
    if (changed || record.updatedMs == 0) record.updatedMs = now;
    _schedulePersist();
  }

  String _chunkFileName(int chunkIndex, {required bool audio}) =>
      audio ? 'a_$chunkIndex.blk' : '$chunkIndex.blk';

  File _chunkFile(
    Directory root,
    _CacheEntryRecord record,
    int chunkIndex, {
    required bool audio,
  }) => File(
    '${root.path}/${record.hash}/${_chunkFileName(chunkIndex, audio: audio)}',
  );

  /// 读取单个完整密文块；缺失或长度不匹配时返回 null 并清理脏索引。
  Future<Uint8List?> readChunk(
    String key,
    int chunkIndex, {
    required bool audio,
  }) async {
    if (!enabled || key.trim().isEmpty || chunkIndex < 0) return null;
    await load();
    final root = await _ensureRoot();
    if (root == null) return null;
    final record = _records[key];
    if (record == null) return null;
    final now = _clock().millisecondsSinceEpoch;
    if (record.updatedMs > 0 && now - record.updatedMs > ttl.inMilliseconds) {
      unawaited(remove(key));
      return null;
    }
    final map = audio ? record.audioChunks : record.chunks;
    final chunkKey = '$chunkIndex';
    final expected = map[chunkKey];
    if (expected == null || expected <= 0) return null;
    try {
      final file = _chunkFile(root, record, chunkIndex, audio: audio);
      if (!await file.exists()) {
        map.remove(chunkKey);
        _schedulePersist();
        return null;
      }
      final bytes = await file.readAsBytes();
      if (bytes.length != expected) {
        map.remove(chunkKey);
        try {
          await file.delete();
        } catch (_) {}
        _schedulePersist();
        return null;
      }
      record.lastAccessMs = now;
      _schedulePersist();
      return bytes;
    } catch (_) {
      return null;
    }
  }

  /// 原子写入一个完整密文块（或文件末尾最后一块）。
  Future<void> writeChunk(
    String key,
    int chunkIndex,
    Uint8List bytes, {
    required int totalSize,
    required bool audio,
    RemoteVideoCacheMeta? meta,
  }) async {
    if (!enabled ||
        key.trim().isEmpty ||
        chunkIndex < 0 ||
        totalSize <= 0 ||
        bytes.isEmpty) {
      return;
    }
    final expected = expectedChunkLength(totalSize, chunkIndex);
    if (expected <= 0 || bytes.length != expected) return;
    await load();
    if (!enabled) return;
    final root = await _ensureRoot();
    if (root == null) return;
    final now = _clock().millisecondsSinceEpoch;
    final record = _records.putIfAbsent(
      key,
      () => _CacheEntryRecord(
        key: key,
        hash: hashKey(key),
        lastAccessMs: now,
        updatedMs: now,
      ),
    );
    if (audio) {
      if (record.audioTotalSize != totalSize) {
        if (record.audioTotalSize > 0 && record.audioChunks.isNotEmpty) {
          await _deleteTrackChunks(record, audio: true);
        }
        record.audioTotalSize = totalSize;
      }
    } else {
      if (record.totalSize != totalSize) {
        if (record.totalSize > 0 && record.chunks.isNotEmpty) {
          await _deleteTrackChunks(record, audio: false);
        }
        record.totalSize = totalSize;
      }
    }
    record.applyMeta(meta);
    record.lastAccessMs = now;
    record.updatedMs = now;
    try {
      final dir = Directory('${root.path}/${record.hash}');
      await dir.create(recursive: true);
      final target = _chunkFile(root, record, chunkIndex, audio: audio);
      final tmp = File('${target.path}.tmp');
      await tmp.writeAsBytes(bytes, flush: false);
      await tmp.rename(target.path);
      final map = audio ? record.audioChunks : record.chunks;
      map['$chunkIndex'] = bytes.length;
      _schedulePersist();
      if (totalBytes > _maxBytes) {
        await _pruneExpiredAndOverflow(persistImmediately: true);
      }
      _notify();
    } catch (_) {
      // 磁盘满或写入异常时静默跳过，不中断播放。
    }
  }

  /// 将任意区间内完整覆盖到的 512 KB 块写入磁盘缓存。
  Future<void> cacheCoveredChunks(
    String key,
    int rangeOffset,
    Uint8List data, {
    required int totalSize,
    required bool audio,
    RemoteVideoCacheMeta? meta,
  }) async {
    if (!enabled || data.isEmpty || totalSize <= 0) return;
    final rangeEnd = rangeOffset + data.length;
    final firstChunk = rangeOffset ~/ chunkSize;
    final lastChunk = (rangeEnd - 1) ~/ chunkSize;
    for (var chunk = firstChunk; chunk <= lastChunk; chunk++) {
      final chunkStart = chunk * chunkSize;
      final expected = expectedChunkLength(totalSize, chunk);
      final chunkEnd = chunkStart + expected;
      if (chunkStart < rangeOffset || chunkEnd > rangeEnd) continue;
      final slice = Uint8List.sublistView(
        data,
        chunkStart - rangeOffset,
        chunkEnd - rangeOffset,
      );
      await writeChunk(
        key,
        chunk,
        slice,
        totalSize: totalSize,
        audio: audio,
        meta: meta,
      );
    }
  }

  Future<void> _deleteTrackChunks(
    _CacheEntryRecord record, {
    required bool audio,
  }) async {
    final root = _root;
    final map = audio ? record.audioChunks : record.chunks;
    if (root != null) {
      for (final chunkKey in List<String>.of(map.keys)) {
        final idx = int.tryParse(chunkKey);
        if (idx == null) continue;
        try {
          final file = _chunkFile(root, record, idx, audio: audio);
          if (await file.exists()) await file.delete();
        } catch (_) {}
      }
    }
    map.clear();
  }

  Future<void> _deleteRecordDir(_CacheEntryRecord record) async {
    final root = _root;
    if (root == null) return;
    try {
      final dir = Directory('${root.path}/${record.hash}');
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  Future<void> _pruneExpiredAndOverflow({
    required bool persistImmediately,
  }) async {
    var changed = false;
    final now = _clock().millisecondsSinceEpoch;
    final expiredKeys = <String>[
      for (final entry in _records.entries)
        if (entry.value.updatedMs > 0 &&
            now - entry.value.updatedMs > ttl.inMilliseconds)
          entry.key,
    ];
    for (final key in expiredKeys) {
      final record = _records.remove(key);
      if (record != null) {
        await _deleteRecordDir(record);
        changed = true;
      }
    }
    if (_maxBytes == 0 && _records.isNotEmpty) {
      final all = List<_CacheEntryRecord>.of(_records.values);
      _records.clear();
      for (final record in all) {
        await _deleteRecordDir(record);
      }
      changed = true;
    } else if (_maxBytes > 0) {
      var bytes = totalBytes;
      if (bytes > _maxBytes) {
        final ordered = List<_CacheEntryRecord>.of(_records.values)
          ..sort((a, b) => a.lastAccessMs.compareTo(b.lastAccessMs));
        for (final record in ordered) {
          if (bytes <= _maxBytes) break;
          bytes -= record.totalCachedBytes;
          _records.remove(record.key);
          await _deleteRecordDir(record);
          changed = true;
        }
      }
    }
    if (changed) {
      if (persistImmediately) {
        await flushIndex();
      } else {
        _schedulePersist();
      }
    }
  }

  @override
  Future<void> remove(String key) async {
    await load();
    final record = _records.remove(key);
    if (record == null) return;
    await _deleteRecordDir(record);
    await flushIndex();
    _notify();
  }

  @override
  Future<void> clear() async {
    await load();
    _persistTimer?.cancel();
    _persistTimer = null;
    _dirty = false;
    _records.clear();
    final root = await _ensureRoot();
    if (root != null) {
      try {
        if (await root.exists()) {
          await for (final entity in root.list()) {
            try {
              await entity.delete(recursive: true);
            } catch (_) {}
          }
        }
      } catch (_) {}
    }
    await flushIndex();
    _notify();
  }

  void _schedulePersist() {
    _dirty = true;
    if (_persistTimer != null) return;
    _persistTimer = Timer(const Duration(milliseconds: 500), () {
      _persistTimer = null;
      unawaited(flushIndex());
    });
  }

  Future<void> flushIndex() async {
    if (!supported) return;
    _persistTimer?.cancel();
    _persistTimer = null;
    _dirty = false;
    final root = await _ensureRoot();
    if (root == null) return;
    try {
      final payload = jsonEncode({
        'version': _indexVersion,
        'entries': [
          for (final record in _records.values)
            if (record.totalCachedBytes > 0) record.toJson(),
        ],
      });
      final target = File('${root.path}/$_indexFileName');
      final tmp = File('${target.path}.tmp');
      await tmp.writeAsString(payload, flush: true);
      await tmp.rename(target.path);
    } catch (_) {
      // 忽略索引写盘失败。
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _persistTimer?.cancel();
    _persistTimer = null;
    if (_dirty) {
      unawaited(flushIndex());
    }
    super.dispose();
  }
}

RemoteVideoCacheController createRemoteVideoCacheController() =>
    RemoteVideoDiskCache.shared;
