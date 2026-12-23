import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../../capabilities/music_cache/music_cache_storage.dart';
import '../../../capabilities/music_feed/music_feed_http.dart';
import '../../../capabilities/music_feed/music_feed_registry.dart';
import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../settings/media_settings.dart';
import 'music_database.dart';
import 'music_lyrics.dart';
import 'music_track.dart';

/// 在线缓存控制器：维护缓存索引、后台下载、LRU 淘汰、目录切换与离线封面 /
/// 歌词；只缓存成功播放过的在线曲目，本地 / 已下载曲目不参与。
class MusicOnlineCacheController extends ChangeNotifier {
  MusicOnlineCacheController({
    required MediaSettingsStore settings,
    MusicCacheStorage? storage,
    this.database,
    MusicFeedTransport? transport,
    DateTime Function()? now,
  }) : _settings = settings,
       _storage = storage ?? createMusicCacheStorage(),
       _transport = transport,
       _ownsTransport = transport == null,
       _now = now ?? DateTime.now {
    final current = settings.settings;
    _folder =
        normalizeMusicCacheFolder(current.cacheFolder) ??
        defaultMusicCacheFolder;
    _limit = current.onlineCacheLimit.clamp(0, 9999);
    _settings.addListener(_onSettingsChanged);
  }

  final MediaSettingsStore _settings;
  final MusicCacheStorage _storage;
  final MusicDatabase? database;
  MusicFeedTransport? _transport;
  final bool _ownsTransport;
  final DateTime Function() _now;

  String _folder = defaultMusicCacheFolder;
  String? _root;
  int _limit = 100;
  bool _loaded = false;
  bool _disposed = false;
  Future<void>? _initFuture;
  final List<MusicCacheEntry> _entries = [];
  final Map<String, MusicCacheEntry> _byKey = {};
  final Map<String, MusicFeedLyrics> _lyricsByKey = {};
  _ActiveCacheDownload? _active;
  bool _changingFolder = false;
  Future<void>? _coverRepairRun;

  /// 封面原图可能超过 JSON 接口默认的 2 MB 上限。
  static const int _maxCoverBytes = 10 * 1024 * 1024;

  /// 歌词抓取回调（由推荐控制器注入）：按音源 + 曲目 id 获取公开歌词。
  Future<MusicFeedLyrics?> Function(String sourceId, String trackId)?
  lyricsFetcher;

  /// 当前是否正在播放缓存目录里的歌曲；修改目录前由调用方注入检查。
  bool Function()? isPlayingCachedTrack;

  MusicCacheStorage get storage => _storage;

  bool get supported => database != null && _storage.supported;

  bool get loaded => _loaded;

  String get folder => _folder;

  String get displayPath => _storage.displayPath(_folder);

  int get limit => _limit;

  List<MusicCacheEntry> get entries => List.unmodifiable(_entries);

  int get totalBytes => _entries.fold(0, (sum, entry) => sum + entry.sizeBytes);

  bool get caching => _active != null;

  String? get activeProgressKey => _active?.track.progressKey;

  MusicCacheEntry? entryFor(MusicTrack track) => _byKey[track.progressKey];

  bool isCached(MusicTrack track) => _byKey.containsKey(track.progressKey);

  Future<void> init() => _initFuture ??= _initialize();

  Future<void> _initialize() async {
    if (_disposed) return;
    final db = database;
    if (db == null || !_storage.supported) {
      _loaded = true;
      notifyListeners();
      return;
    }
    try {
      await db.ready();
      final loaded = await db.loadCacheEntries();
      _entries
        ..clear()
        ..addAll(loaded);
      _rebuildIndex();
      await _refreshRoot();
      await pruneMissing();
    } catch (_) {
      // 数据库不可用时按空缓存处理
    }
    _loaded = true;
    if (!_disposed) notifyListeners();
  }

  Future<void> _refreshRoot() async {
    _root = await _storage.rootPath(_folder);
  }

  void _rebuildIndex() {
    _byKey
      ..clear()
      ..addEntries(_entries.map((entry) => MapEntry(entry.progressKey, entry)));
    _sortEntries();
  }

  void _sortEntries() {
    _entries.sort((a, b) => b.sortTime.compareTo(a.sortTime));
  }

  void _onSettingsChanged() {
    if (_disposed) return;
    final settings = _settings.settings;
    final nextLimit = settings.onlineCacheLimit.clamp(0, 9999);
    if (nextLimit != _limit) {
      _limit = nextLimit;
      unawaited(enforceLimit());
    }
    final nextFolder =
        normalizeMusicCacheFolder(settings.cacheFolder) ??
        defaultMusicCacheFolder;
    if (!_changingFolder && nextFolder != _folder) {
      _folder = nextFolder;
      unawaited(
        _refreshRoot().then((_) {
          if (!_disposed) notifyListeners();
        }),
      );
    }
  }

  String? _pathFor(String fileName) {
    final root = _root;
    if (root == null || root.isEmpty) return null;
    return '$root/$fileName';
  }

  /// 缓存优先：存在且可读时返回本地音频路径；明确缺失时清理索引。
  /// 同时校验封面文件，缺失 / 空文件时清掉索引封面并触发补抓，避免播放页
  /// 拿到失效的 `cachefile:` 路径。
  Future<String?> cachedAudioPathFor(MusicTrack track) async {
    final entry = _byKey[track.progressKey];
    if (entry == null) return null;
    if (_root == null) await _refreshRoot();
    final path = _pathFor(entry.audioFile);
    if (path == null) return null;
    final exists = await _storage.fileExists(path);
    if (exists == false) {
      await _removeEntry(entry);
      return null;
    }
    if (exists != true) return null;
    final coverFile = entry.coverFile;
    if (coverFile != null) {
      final coverPath = _pathFor(coverFile);
      final coverExists = coverPath == null
          ? false
          : await _storage.fileExists(coverPath);
      final coverEmpty =
          coverExists == true &&
          (coverPath != null && (await _storage.fileSize(coverPath) ?? 1) <= 0);
      if (coverExists == false || coverEmpty) {
        final updated = entry.copyWith(coverFile: null);
        final index = _entries.indexWhere(
          (item) => item.cacheId == entry.cacheId,
        );
        if (index >= 0) {
          _entries[index] = updated;
          _rebuildIndex();
        }
        try {
          await database?.ready();
          await database?.updateCacheFiles(
            entry.cacheId,
            coverFile: null,
            lyricsFile: updated.lyricsFile,
          );
        } catch (_) {
          // 索引更新失败不影响音频播放
        }
        notifyListeners();
        unawaited(refreshMissingCovers());
      }
    }
    return path;
  }

  /// 缓存播放失败时清理损坏或缺失的缓存条目，下一次播放回退在线解析。
  Future<void> handleCachedPlaybackFailed(MusicTrack track) async {
    final entry = _byKey[track.progressKey];
    if (entry == null) return;
    await _removeEntry(entry);
  }

  /// 用本地缓存封面替换远程封面（缓存页 / 最近播放 / 播放器共用）；
  /// 封面文件缺失或曲目仍带失效 `cachefile:` 时回退远程封面，并补上音源的
  /// 公开静态请求头。
  MusicTrack decorateTrack(MusicTrack track) {
    final entry = _byKey[track.progressKey];
    if (entry == null) {
      return _withPublicCoverHeaders(_fallbackCoverTrack(track, null));
    }
    final coverFile = entry.coverFile;
    if (coverFile != null) {
      final path = _pathFor(coverFile);
      if (path != null) {
        return track.copyWith(cover: '$cachedCoverPrefix$path');
      }
    }
    return _withPublicCoverHeaders(_fallbackCoverTrack(track, entry.track));
  }

  MusicTrack _fallbackCoverTrack(MusicTrack track, MusicTrack? storedTrack) {
    final current = track.cover?.trim() ?? '';
    if (!current.startsWith(cachedCoverPrefix)) return track;
    final stored = storedTrack?.cover?.trim() ?? '';
    if (stored.isNotEmpty && !stored.startsWith(cachedCoverPrefix)) {
      return track.copyWith(cover: stored);
    }
    return track.copyWith(cover: '');
  }

  Map<String, String> _coverHeadersFor(MusicTrack track) {
    if (track.coverHeaders.isNotEmpty) return track.coverHeaders;
    final sourceId = track.remote?.sourceId;
    if (sourceId == null || sourceId.isEmpty) return const {};
    return MusicFeedRegistry.descriptor(sourceId).coverHeaders;
  }

  MusicTrack _withPublicCoverHeaders(MusicTrack track) {
    if (track.coverHeaders.isNotEmpty) return track;
    final headers = _coverHeadersFor(track);
    if (headers.isEmpty) return track;
    return track.copyWith(coverHeaders: headers);
  }

  MusicFeedLyrics? cachedLyricsFor(RemoteMusicInfo remote) =>
      _lyricsByKey['${remote.sourceId}:${remote.id}'];

  /// 标记缓存曲目刚被播放：更新 LRU 时间并置顶。
  Future<void> markPlayed(MusicTrack track) async {
    final entry = _byKey[track.progressKey];
    if (entry == null) return;
    final now = _now();
    final updated = entry.copyWith(lastPlayedAt: now);
    _replaceEntry(updated);
    notifyListeners();
    try {
      await database?.ready();
      await database?.updateCacheLastPlayed(entry.cacheId, now);
    } catch (_) {
      // 索引更新失败不影响播放
    }
    if (entry.coverFile == null) unawaited(refreshMissingCovers());
  }

  /// 开始后台缓存当前在线曲目；同一时间只保留一个未完成任务。
  void startCaching(
    MusicTrack track, {
    void Function(String message)? onFailure,
  }) {
    if (_disposed || !supported || _limit <= 0) return;
    final remote = track.remote;
    if (remote == null || remote.streamUrl.trim().isEmpty) return;
    if (_isHlsUrl(remote.streamUrl)) return;
    if (_byKey.containsKey(track.progressKey)) return;
    final active = _active;
    if (active != null) {
      if (active.track.progressKey == track.progressKey) return;
      active.cancel();
    }
    final token = MusicCacheCancelToken();
    final task = _ActiveCacheDownload(track: track, token: token);
    _active = task;
    unawaited(_runCache(task, remote, onFailure));
  }

  void cancelActiveDownload() {
    final active = _active;
    if (active == null) return;
    _active = null;
    active.cancel();
  }

  Future<void> _runCache(
    _ActiveCacheDownload task,
    RemoteMusicInfo remote,
    void Function(String message)? onFailure,
  ) async {
    final token = task.token;
    final track = task.track;
    void fail(String message) {
      if (_disposed || token.isCancelled) return;
      onFailure?.call(message);
    }

    try {
      if (token.isCancelled) return;
      final root = await _storage.prepareFolder(_folder);
      if (token.isCancelled) return;
      if (root == null) {
        fail('缓存目录不可写，请在设置中检查缓存目录');
        return;
      }
      _root = root;
      final cacheId = _cacheIdFor(track.progressKey);
      final tempPath = '$root/.cycache-$cacheId.tmp';
      final result = await _storage.downloadFile(
        url: remote.streamUrl,
        headers: remote.headers,
        targetPath: tempPath,
        cancelToken: token,
      );
      if (result.cancelled || token.isCancelled) {
        await _storage.deleteFile(tempPath);
        return;
      }
      if (!result.ok) {
        await _storage.deleteFile(tempPath);
        fail('缓存失败，请稍后重试');
        return;
      }
      final audioExt = _audioExtension(result.contentType, remote.streamUrl);
      final base = await _chooseBaseName(root, track, cacheId, audioExt);
      if (base == null) {
        await _storage.deleteFile(tempPath);
        fail('缓存失败，请稍后重试');
        return;
      }
      final audioFile = '$base$audioExt';
      final finalAudioPath = '$root/$audioFile';
      final moved = await _storage.moveFile(tempPath, finalAudioPath);
      if (!moved) {
        await _storage.deleteFile(tempPath);
        fail('缓存失败，请稍后重试');
        return;
      }

      // 音频完整下载后立即写入缓存索引，封面 / 歌词失败或取消都不影响离线播放。
      final size = result.bytes > 0
          ? result.bytes
          : await _storage.fileSize(finalAudioPath) ?? 0;
      final storedTrack = _stripForStorage(track);
      final entry = MusicCacheEntry(
        cacheId: cacheId,
        progressKey: storedTrack.progressKey,
        sourceId: remote.sourceId,
        trackId: remote.id,
        track: storedTrack,
        audioFile: audioFile,
        sizeBytes: size,
        preview: remote.preview,
        cachedAt: _now(),
      );
      await database?.ready();
      await database?.upsertCacheEntry(entry);
      _entries.add(entry);
      _rebuildIndex();
      notifyListeners();
      await enforceLimit();

      if (token.isCancelled) return;

      String? coverFile;
      String? lyricsFile;
      MusicFeedLyrics? cachedLyrics;
      try {
        coverFile = await _cacheCover(root, base, track, token);
      } catch (_) {
        coverFile = null;
      }
      if (!token.isCancelled) {
        try {
          final fetched = await _fetchLyrics(remote);
          if (fetched != null &&
              fetched.lines.isNotEmpty &&
              !token.isCancelled) {
            final lrc = serializeMusicLyricsLrc(fetched);
            final name = '$base.lrc';
            if (await _storage.writeText('$root/$name', lrc)) {
              lyricsFile = name;
              cachedLyrics = fetched;
            }
          }
        } catch (_) {
          lyricsFile = null;
        }
      }
      if (token.isCancelled || _disposed) return;

      final index = _entries.indexWhere((item) => item.cacheId == cacheId);
      if (index < 0) {
        // 下载元数据期间条目已被删除 / 淘汰：清理刚写入的附属文件。
        if (coverFile != null) await _storage.deleteFile('$root/$coverFile');
        if (lyricsFile != null) await _storage.deleteFile('$root/$lyricsFile');
        return;
      }
      final updated = _entries[index].copyWith(
        coverFile: coverFile,
        lyricsFile: lyricsFile,
      );
      _entries[index] = updated;
      _rebuildIndex();
      if (cachedLyrics != null) {
        _lyricsByKey['${remote.sourceId}:${remote.id}'] = cachedLyrics;
      }
      try {
        await database?.ready();
        await database?.updateCacheFiles(
          cacheId,
          coverFile: coverFile,
          lyricsFile: lyricsFile,
        );
      } catch (_) {
        // 附属信息更新失败不影响音频缓存
      }
      if (!_disposed) notifyListeners();
    } catch (_) {
      fail('缓存失败，请稍后重试');
    } finally {
      if (identical(_active, task)) _active = null;
    }
  }

  Future<String?> _chooseBaseName(
    String root,
    MusicTrack track,
    String cacheId,
    String audioExt,
  ) async {
    final raw = '${track.displayArtist} - ${track.displayTitle}';
    final sanitized = _sanitizeFileName(raw);
    final suffix = cacheId.substring(0, math.min(8, cacheId.length));
    final usedFiles = <String>{
      for (final entry in _entries) ...[
        entry.audioFile,
        if (entry.coverFile != null) entry.coverFile!,
        if (entry.lyricsFile != null) entry.lyricsFile!,
      ],
    };
    Future<bool> free(String base) async {
      final names = ['$base$audioExt', '$base.lrc'];
      for (final name in names) {
        if (usedFiles.contains(name)) return false;
      }
      final audioExists = await _storage.fileExists('$root/$base$audioExt');
      if (audioExists != false) return false;
      final lyricsExists = await _storage.fileExists('$root/$base.lrc');
      if (lyricsExists != false) return false;
      return true;
    }

    if (await free(sanitized)) return sanitized;
    final withSuffix = '$sanitized-$suffix';
    if (await free(withSuffix)) return withSuffix;
    for (var i = 1; i < 100; i += 1) {
      final candidate = '$withSuffix-$i';
      if (await free(candidate)) return candidate;
    }
    return null;
  }

  Future<String?> _cacheCover(
    String root,
    String base,
    MusicTrack track,
    MusicCacheCancelToken token,
  ) async {
    final coverUrl = track.cover?.trim() ?? '';
    if (coverUrl.isEmpty ||
        coverUrl.startsWith(cachedCoverPrefix) ||
        coverUrl.startsWith('embedded:')) {
      return null;
    }
    final uri = Uri.tryParse(coverUrl);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return null;
    }
    try {
      final transport = _transport ??= createMusicFeedTransport();
      final response = await transport.send(
        MusicFeedHttpRequest(
          method: 'GET',
          url: coverUrl,
          headers: _coverHeadersFor(track),
          timeout: const Duration(seconds: 20),
          maxBodyBytes: _maxCoverBytes,
        ),
      );
      if (token.isCancelled) return null;
      if (response.status != 200) return null;
      final bytes = response.bodyBytes;
      if (bytes == null || bytes.isEmpty) return null;
      final ext = _coverExtension(
        response.headers['content-type'] ?? '',
        coverUrl,
      );
      final name = '$base.cover$ext';
      final ok = await _storage.writeBytes('$root/$name', bytes);
      return ok ? name : null;
    } catch (_) {
      return null;
    }
  }

  /// 为已缓存但缺少封面的条目后台补抓封面；失败静默，下次打开再重试。
  Future<void> refreshMissingCovers() {
    if (_disposed || !supported) return Future.value();
    final existing = _coverRepairRun;
    if (existing != null) return existing;
    late final Future<void> future;
    future = _repairMissingCovers().whenComplete(() {
      if (identical(_coverRepairRun, future)) _coverRepairRun = null;
    });
    _coverRepairRun = future;
    return future;
  }

  Future<void> _repairMissingCovers() async {
    if (_disposed) return;
    if (_root == null) await _refreshRoot();
    final root = _root;
    if (root == null) return;
    for (final snapshot in List<MusicCacheEntry>.of(_entries)) {
      if (_disposed) return;
      if (snapshot.coverFile != null) continue;
      if (_active?.track.progressKey == snapshot.progressKey) continue;
      final base = _baseNameForAudioFile(snapshot.audioFile);
      if (base == null) continue;
      final name = await _cacheCover(
        root,
        base,
        snapshot.track,
        MusicCacheCancelToken(),
      );
      if (name == null || _disposed) continue;
      final index = _entries.indexWhere(
        (item) => item.cacheId == snapshot.cacheId,
      );
      if (index < 0) {
        await _storage.deleteFile('$root/$name');
        continue;
      }
      final updated = _entries[index].copyWith(coverFile: name);
      _entries[index] = updated;
      _rebuildIndex();
      try {
        await database?.ready();
        await database?.updateCacheFiles(
          snapshot.cacheId,
          coverFile: name,
          lyricsFile: updated.lyricsFile,
        );
      } catch (_) {
        // 补抓索引更新失败时文件仍在，下次打开可继续修复
      }
      if (!_disposed) notifyListeners();
    }
  }

  String? _baseNameForAudioFile(String audioFile) {
    if (audioFile.isEmpty) return null;
    final dot = audioFile.lastIndexOf('.');
    if (dot <= 0) return audioFile;
    return audioFile.substring(0, dot);
  }

  Future<MusicFeedLyrics?> _fetchLyrics(RemoteMusicInfo remote) async {
    final fetcher = lyricsFetcher;
    if (fetcher == null) return null;
    try {
      return await fetcher(remote.sourceId, remote.id);
    } catch (_) {
      return null;
    }
  }

  Future<void> _deleteEntryFiles(
    String root, {
    required String audioFile,
    String? coverFile,
    String? lyricsFile,
  }) async {
    await _storage.deleteFile('$root/$audioFile');
    if (coverFile != null) await _storage.deleteFile('$root/$coverFile');
    if (lyricsFile != null) await _storage.deleteFile('$root/$lyricsFile');
  }

  MusicTrack _stripForStorage(MusicTrack track) {
    final remote = track.remote;
    if (remote == null) return track;
    return track.copyWith(
      coverHeaders: const {},
      remote: RemoteMusicInfo(
        id: remote.id,
        sourceId: remote.sourceId,
        streamUrl: '',
        album: remote.album,
        preview: remote.preview,
        collected: remote.collected,
      ),
    );
  }

  String _cacheIdFor(String progressKey) =>
      sha256.convert(utf8.encode(progressKey)).toString().substring(0, 16);

  static String _sanitizeFileName(String raw) {
    var value = raw
        .trim()
        .replaceAll(RegExp(r'[\x00-\x1f\\/:*?"<>|]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
    if (value.length > 80) {
      value = value.substring(0, 80).trim();
    }
    value = value.replaceAll(RegExp(r'[. ]+$'), '');
    return value.isEmpty ? '未命名' : value;
  }

  /// HLS 清单不是单个音频文件，不按单文件在线缓存处理。
  static bool _isHlsUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    final path = uri.path.toLowerCase();
    return path.endsWith('.m3u8') ||
        path.contains('hls_playlist') ||
        path.contains('hls_variant');
  }

  static String _audioExtension(String contentType, String url) {
    final mime = contentType.toLowerCase().split(';').first.trim();
    final byMime = switch (mime) {
      'audio/mpeg' || 'audio/mp3' => '.mp3',
      'audio/mp4' || 'audio/x-m4a' || 'audio/m4a' => '.m4a',
      'audio/aac' || 'audio/aacp' => '.aac',
      'audio/flac' || 'audio/x-flac' => '.flac',
      'audio/ogg' => '.ogg',
      'audio/opus' => '.opus',
      'audio/wav' || 'audio/x-wav' || 'audio/wave' => '.wav',
      _ => null,
    };
    if (byMime != null) return byMime;
    final path = (Uri.tryParse(url)?.path ?? '').toLowerCase();
    for (final ext in const [
      '.mp3',
      '.m4a',
      '.flac',
      '.ogg',
      '.opus',
      '.wav',
      '.aac',
    ]) {
      if (path.endsWith(ext)) return ext;
    }
    return '.mp3';
  }

  static String _coverExtension(String contentType, String url) {
    final mime = contentType.toLowerCase().split(';').first.trim();
    final byMime = switch (mime) {
      'image/jpeg' || 'image/jpg' => '.jpg',
      'image/png' => '.png',
      'image/webp' => '.webp',
      'image/gif' => '.gif',
      _ => null,
    };
    if (byMime != null) return byMime;
    final path = (Uri.tryParse(url)?.path ?? '').toLowerCase();
    for (final ext in const ['.jpg', '.jpeg', '.png', '.webp', '.gif']) {
      if (path.endsWith(ext)) return ext == '.jpeg' ? '.jpg' : ext;
    }
    return '.jpg';
  }

  void _replaceEntry(MusicCacheEntry entry) {
    final index = _entries.indexWhere((item) => item.cacheId == entry.cacheId);
    if (index >= 0) {
      _entries[index] = entry;
    } else {
      _entries.add(entry);
    }
    _rebuildIndex();
  }

  Future<void> enforceLimit() async {
    if (_disposed) return;
    while (_entries.length > _limit) {
      final evicted = _entries.removeLast();
      _byKey.remove(evicted.progressKey);
      _lyricsByKey.remove('${evicted.sourceId}:${evicted.trackId}');
      await _deleteEntry(evicted);
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> _removeEntry(MusicCacheEntry entry) async {
    _entries.removeWhere((item) => item.cacheId == entry.cacheId);
    _byKey.remove(entry.progressKey);
    _lyricsByKey.remove('${entry.sourceId}:${entry.trackId}');
    notifyListeners();
    await _deleteEntry(entry);
  }

  Future<void> _deleteEntry(MusicCacheEntry entry) async {
    final root = _root ?? await _storage.rootPath(_folder);
    if (root != null) {
      await _deleteEntryFiles(
        root,
        audioFile: entry.audioFile,
        coverFile: entry.coverFile,
        lyricsFile: entry.lyricsFile,
      );
    }
    try {
      await database?.ready();
      await database?.deleteCacheEntries([entry.cacheId]);
    } catch (_) {
      // 删除索引失败时保留数据库行，下次打开仍可重试
    }
  }

  Future<void> deleteEntry(String cacheId) async {
    final index = _entries.indexWhere((item) => item.cacheId == cacheId);
    if (index < 0) return;
    final entry = _entries[index];
    await _removeEntry(entry);
  }

  Future<void> deleteTrack(MusicTrack track) async {
    final entry = _byKey[track.progressKey];
    if (entry == null) return;
    await _removeEntry(entry);
  }

  Future<void> clearAll() async {
    cancelActiveDownload();
    final entries = List<MusicCacheEntry>.of(_entries);
    _entries.clear();
    _byKey.clear();
    _lyricsByKey.clear();
    notifyListeners();
    final root = _root ?? await _storage.rootPath(_folder);
    for (final entry in entries) {
      if (root != null) {
        await _deleteEntryFiles(
          root,
          audioFile: entry.audioFile,
          coverFile: entry.coverFile,
          lyricsFile: entry.lyricsFile,
        );
      }
    }
    try {
      await database?.ready();
      await database?.clearCacheEntries();
    } catch (_) {
      // 忽略
    }
  }

  /// 打开缓存页 / 播放前清理外部删除的文件索引。
  Future<void> pruneMissing() async {
    if (_entries.isEmpty) return;
    if (_root == null) await _refreshRoot();
    final root = _root;
    if (root == null) return;
    final removed = <MusicCacheEntry>[];
    final changedEntries = <MusicCacheEntry>[];
    for (final entry in _entries) {
      final audioPath = '$root/${entry.audioFile}';
      final exists = await _storage.fileExists(audioPath);
      if (exists == false) {
        removed.add(entry);
        continue;
      }
      var next = entry;
      final coverFile = entry.coverFile;
      if (coverFile != null) {
        final coverExists = await _storage.fileExists('$root/$coverFile');
        if (coverExists == false) next = next.copyWith(coverFile: null);
      }
      final lyricsFile = entry.lyricsFile;
      if (lyricsFile != null) {
        final lyricsExists = await _storage.fileExists('$root/$lyricsFile');
        if (lyricsExists == false) next = next.copyWith(lyricsFile: null);
      }
      if (next != entry) changedEntries.add(next);
    }
    if (removed.isNotEmpty) {
      final removedIds = removed.map((entry) => entry.cacheId).toSet();
      for (final entry in removed) {
        await _deleteEntryFiles(
          root,
          audioFile: entry.audioFile,
          coverFile: entry.coverFile,
          lyricsFile: entry.lyricsFile,
        );
      }
      _entries.removeWhere((entry) => removedIds.contains(entry.cacheId));
      try {
        await database?.ready();
        await database?.deleteCacheEntries(removedIds);
      } catch (_) {
        // 忽略
      }
    }
    for (final entry in changedEntries) {
      final index = _entries.indexWhere(
        (item) => item.cacheId == entry.cacheId,
      );
      if (index < 0) continue;
      _entries[index] = entry;
      try {
        await database?.updateCacheFiles(
          entry.cacheId,
          coverFile: entry.coverFile,
          lyricsFile: entry.lyricsFile,
        );
      } catch (_) {
        // 忽略
      }
    }
    if (removed.isNotEmpty || changedEntries.isNotEmpty) {
      _rebuildIndex();
    }
    await _loadLyrics();
    if (!_disposed && (removed.isNotEmpty || changedEntries.isNotEmpty)) {
      notifyListeners();
    }
    if (!_disposed) unawaited(refreshMissingCovers());
  }

  Future<void> _loadLyrics() async {
    final root = _root;
    if (root == null) return;
    for (final entry in _entries) {
      final key = '${entry.sourceId}:${entry.trackId}';
      if (_lyricsByKey.containsKey(key)) continue;
      final lyricsFile = entry.lyricsFile;
      if (lyricsFile == null) continue;
      final raw = await _storage.readText('$root/$lyricsFile');
      if (raw == null) continue;
      final lyrics = parseMusicLyricsLrc(raw);
      if (lyrics != null) _lyricsByKey[key] = lyrics;
    }
  }

  /// 修改缓存目录：播放缓存歌曲时拒绝；移动现有文件失败时回滚。
  /// 返回 null 表示成功，否则返回错误提示。
  Future<String?> changeDirectory(String rawFolder) async {
    if (!supported) return '当前平台不支持在线缓存';
    final next = normalizeMusicCacheFolder(rawFolder);
    if (next == null) return '请输入 Download 下的相对目录，不能使用绝对路径或 ..';
    if (next == _folder) return null;
    if (isPlayingCachedTrack?.call() ?? false) {
      return '请先停止播放后再修改缓存目录';
    }
    cancelActiveDownload();
    final newRoot = await _storage.prepareFolder(next);
    if (newRoot == null) return '无法写入该目录，请检查目录或权限';
    final oldRoot = _root ?? await _storage.rootPath(_folder);
    final moved = <({String from, String to})>[];
    if (oldRoot != null && oldRoot != newRoot) {
      for (final entry in _entries) {
        final files = <String>[
          entry.audioFile,
          if (entry.coverFile != null) entry.coverFile!,
          if (entry.lyricsFile != null) entry.lyricsFile!,
        ];
        for (final file in files) {
          final from = '$oldRoot/$file';
          final to = '$newRoot/$file';
          final exists = await _storage.fileExists(from);
          if (exists == false) continue;
          if (exists == null) {
            await _rollbackMoves(moved);
            return '无法访问原缓存目录，请检查目录或权限';
          }
          final ok = await _storage.moveFile(from, to);
          if (!ok) {
            await _rollbackMoves(moved);
            return '移动缓存文件失败，请检查目录或权限';
          }
          moved.add((from: from, to: to));
        }
      }
    }
    _changingFolder = true;
    try {
      _folder = next;
      _root = newRoot;
      await _settings.setCacheFolder(next);
    } finally {
      _changingFolder = false;
    }
    await pruneMissing();
    notifyListeners();
    return null;
  }

  Future<void> _rollbackMoves(List<({String from, String to})> moved) async {
    for (final move in moved.reversed) {
      await _storage.moveFile(move.to, move.from);
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _settings.removeListener(_onSettingsChanged);
    cancelActiveDownload();
    if (_ownsTransport) {
      unawaited(_transport?.close());
    }
    super.dispose();
  }
}

class _ActiveCacheDownload {
  _ActiveCacheDownload({required this.track, required this.token});

  final MusicTrack track;
  final MusicCacheCancelToken token;

  void cancel() => token.cancel();
}
