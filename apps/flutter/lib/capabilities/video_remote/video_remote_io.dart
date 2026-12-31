import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../core/media/cancel.dart';
import '../network/system_proxy.dart';
import 'mp4_cenc.dart';
import 'video_remote_cache_io.dart';
import 'video_remote_types.dart';

/// 内存暂存未凑满整块的片段，待覆盖完整 512 KB 块后原子落盘。
class _PendingChunk {
  _PendingChunk(this.expectedLength);

  final int expectedLength;
  final List<({int start, int end, Uint8List data})> _parts = [];

  void add(int start, Uint8List data) {
    if (data.isEmpty) return;
    final end = start + data.length;
    _parts.add((start: start, end: end, data: data));
    _parts.sort((a, b) => a.start.compareTo(b.start));
  }

  /// 若已无空洞覆盖 `[0, expectedLength)`，拼出完整块返回。
  Uint8List? tryAssemble() {
    if (expectedLength <= 0 || _parts.isEmpty) return null;
    var covered = 0;
    for (final part in _parts) {
      if (part.start > covered) return null;
      if (part.end > covered) covered = part.end;
      if (covered >= expectedLength) break;
    }
    if (covered < expectedLength) return null;
    final out = Uint8List(expectedLength);
    var cursor = 0;
    for (final part in _parts) {
      if (part.end <= cursor) continue;
      final copyStart = math.max(cursor, part.start);
      final copyEnd = math.min(expectedLength, part.end);
      if (copyEnd <= copyStart) continue;
      out.setRange(copyStart, copyEnd, part.data, copyStart - part.start);
      cursor = copyEnd;
      if (cursor >= expectedLength) break;
    }
    return out;
  }
}

/// HTTP Range 随机读取器：先读磁盘密文块缓存，缺失区间再按需拉取 CDN 并回写缓存。
class _HttpRangeReader implements Mp4RangeReader {
  _HttpRangeReader(
    this._resolver, {
    required String url,
    String? backupUrl,
    this._diskCache,
    this.cacheKey = '',
    this.audio = false,
    this.meta,
  }) : _urls = [
         Uri.parse(url),
         if (backupUrl != null && backupUrl.trim().isNotEmpty)
           Uri.parse(backupUrl.trim()),
       ];

  final List<Uri> _urls;
  final SystemProxyResolver _resolver;
  final RemoteVideoDiskCache? _diskCache;
  final String cacheKey;
  final bool audio;
  final RemoteVideoCacheMeta? meta;
  final Map<String, HttpClient> _clients = {};
  final Map<int, _PendingChunk> _pendingChunks = {};
  int _active = 0;
  bool _closed = false;
  int? _length;

  bool get _cacheActive =>
      _diskCache != null && _diskCache.enabled && cacheKey.isNotEmpty;

  @override
  int get length => _length ?? 0;

  Future<void> open({CancelToken? cancel}) async {
    cancel?.throwIfCanceled();
    if (_cacheActive) {
      final cachedLength = await _diskCache!.knownTotalSize(
        cacheKey,
        audio: audio,
      );
      if (cachedLength != null && cachedLength > 0) {
        final headChunk = await _diskCache.readChunk(cacheKey, 0, audio: audio);
        if (headChunk != null && headChunk.isNotEmpty) {
          _length = cachedLength;
          return;
        }
      }
    }
    final probe = await _probe(cancel);
    _length = probe;
    if (_length! <= 0) {
      throw const RemoteVideoFailure('EMPTY', '视频内容为空，稍后重试。');
    }
    if (_cacheActive) {
      unawaited(
        _diskCache!.touchEntry(
          cacheKey,
          totalSize: probe,
          audio: audio,
          meta: meta,
        ),
      );
    }
  }

  Future<int> _probe(CancelToken? cancel) async {
    RemoteVideoFailure? lastFailure;
    for (var attempt = 0; attempt < _urls.length; attempt++) {
      cancel?.throwIfCanceled();
      final index = (_active + attempt) % _urls.length;
      final uri = _urls[index];
      try {
        final client = await _client(uri);
        final request = await client
            .getUrl(uri)
            .timeout(const Duration(seconds: 20));
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-0');
        request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
        final response = await request.close().timeout(
          const Duration(seconds: 20),
        );
        final status = response.statusCode;
        final contentRange = response.headers.value(
          HttpHeaders.contentRangeHeader,
        );
        final total = _parseTotalLength(contentRange) ?? response.contentLength;
        await response.drain<void>().catchError((_) {});
        cancel?.throwIfCanceled();
        if ((status == 206 || status == 200) && total > 0) {
          _active = index;
          return total;
        }
        lastFailure = RemoteVideoFailure(
          'HTTP_$status',
          '视频加载失败（HTTP $status）。',
        );
      } on RemoteVideoFailure catch (error) {
        lastFailure = error;
      } on TimeoutException {
        lastFailure = const RemoteVideoFailure('TIMEOUT', '视频加载超时，检查网络后重试。');
      } on SocketException {
        lastFailure = const RemoteVideoFailure('NETWORK', '视频加载失败，检查网络后重试。');
      } on HttpException {
        lastFailure = const RemoteVideoFailure('NETWORK', '视频加载失败，稍后重试。');
      }
    }
    throw lastFailure ?? const RemoteVideoFailure('NETWORK', '视频加载失败，检查网络后重试。');
  }

  int? _parseTotalLength(String? contentRange) {
    if (contentRange == null) return null;
    final match = RegExp(r'/(\d+)$').firstMatch(contentRange.trim());
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  Future<HttpClient> _client(Uri uri) async {
    final origin = '${uri.scheme}://${uri.host}:${uri.port}';
    final existing = _clients[origin];
    if (existing != null) return existing;
    final client = await createSystemHttpClient(
      uri,
      resolver: _resolver,
      connectionTimeout: const Duration(seconds: 15),
      autoUncompress: false,
    );
    _clients[origin] = client;
    return client;
  }

  @override
  Future<Uint8List> read(int offset, int length, {CancelToken? cancel}) async {
    if (length <= 0) return Uint8List(0);
    final total = _length;
    if (_closed) {
      throw const RemoteVideoFailure('CANCELLED', '播放已取消。');
    }
    if (total == null) {
      throw const RemoteVideoFailure('NETWORK', '视频尚未就绪。');
    }
    final start = offset.clamp(0, total);
    final end = math.min(total, start + length);
    if (end <= start) return Uint8List(0);
    if (!_cacheActive) {
      return _readNetwork(start, end - start, cancel);
    }

    final cache = _diskCache!;
    final chunkSize = cache.chunkSize;
    final firstChunk = start ~/ chunkSize;
    final lastChunk = (end - 1) ~/ chunkSize;
    final output = Uint8List(end - start);
    int? missStart;
    int? missEnd;

    Future<void> flushMiss() async {
      final mStart = missStart;
      final mEnd = missEnd;
      missStart = null;
      missEnd = null;
      if (mStart == null || mEnd == null || mEnd <= mStart) return;
      final fetched = await _readNetwork(mStart, mEnd - mStart, cancel);
      output.setRange(mStart - start, mEnd - start, fetched);
      _recordForCache(mStart, fetched, total);
    }

    for (var chunk = firstChunk; chunk <= lastChunk; chunk++) {
      final chunkStart = chunk * chunkSize;
      final chunkEnd = math.min(total, chunkStart + chunkSize);
      final copyStart = math.max(start, chunkStart);
      final copyEnd = math.min(end, chunkEnd);
      final cached = await cache.readChunk(cacheKey, chunk, audio: audio);
      if (cached != null && cached.length == chunkEnd - chunkStart) {
        await flushMiss();
        output.setRange(
          copyStart - start,
          copyEnd - start,
          cached,
          copyStart - chunkStart,
        );
      } else {
        missStart ??= copyStart;
        missEnd = copyEnd;
      }
    }
    await flushMiss();
    return output;
  }

  Future<Uint8List> _readNetwork(
    int start,
    int length,
    CancelToken? cancel,
  ) async {
    RemoteVideoFailure? lastFailure;
    for (var attempt = 0; attempt < _urls.length; attempt++) {
      final index = (_active + attempt) % _urls.length;
      final uri = _urls[index];
      try {
        final data = await _readFrom(uri, start, length, cancel);
        _active = index;
        return data;
      } on RemoteVideoFailure catch (error) {
        if (error.code == 'CANCELLED') rethrow;
        lastFailure = error;
      } catch (_) {
        lastFailure = const RemoteVideoFailure('NETWORK', '视频加载失败，检查网络后重试。');
      }
    }
    throw lastFailure ?? const RemoteVideoFailure('NETWORK', '视频加载失败，检查网络后重试。');
  }

  void _recordForCache(int rangeOffset, Uint8List data, int total) {
    final cache = _diskCache;
    if (cache == null || !cache.enabled || data.isEmpty || total <= 0) return;
    final chunkSize = cache.chunkSize;
    final rangeEnd = rangeOffset + data.length;
    final firstChunk = rangeOffset ~/ chunkSize;
    final lastChunk = (rangeEnd - 1) ~/ chunkSize;
    for (var chunk = firstChunk; chunk <= lastChunk; chunk++) {
      final chunkStart = chunk * chunkSize;
      final expected = cache.expectedChunkLength(total, chunk);
      if (expected <= 0) continue;
      final chunkEnd = chunkStart + expected;
      final partStart = math.max(rangeOffset, chunkStart);
      final partEnd = math.min(rangeEnd, chunkEnd);
      if (partEnd <= partStart) continue;
      final slice = Uint8List.fromList(
        Uint8List.sublistView(
          data,
          partStart - rangeOffset,
          partEnd - rangeOffset,
        ),
      );
      if (partStart == chunkStart && partEnd == chunkEnd) {
        _pendingChunks.remove(chunk);
        unawaited(
          cache.writeChunk(
            cacheKey,
            chunk,
            slice,
            totalSize: total,
            audio: audio,
            meta: meta,
          ),
        );
      } else {
        final pending = _pendingChunks.putIfAbsent(
          chunk,
          () => _PendingChunk(expected),
        );
        pending.add(partStart - chunkStart, slice);
        final assembled = pending.tryAssemble();
        if (assembled != null) {
          _pendingChunks.remove(chunk);
          unawaited(
            cache.writeChunk(
              cacheKey,
              chunk,
              assembled,
              totalSize: total,
              audio: audio,
              meta: meta,
            ),
          );
        } else if (_pendingChunks.length > 4) {
          // 限制内存暂存块数（最多 4 块），避免随机跳读堆积。
          _pendingChunks.remove(_pendingChunks.keys.first);
        }
      }
    }
  }

  Future<Uint8List> _readFrom(
    Uri uri,
    int offset,
    int length,
    CancelToken? cancel,
  ) async {
    cancel?.throwIfCanceled();
    if (_closed) {
      throw const RemoteVideoFailure('CANCELLED', '播放已取消。');
    }
    final client = await _client(uri);
    final request = await client
        .getUrl(uri)
        .timeout(const Duration(seconds: 20));
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    request.headers.set(
      HttpHeaders.rangeHeader,
      'bytes=$offset-${offset + length - 1}',
    );
    final response = await request.close().timeout(const Duration(seconds: 20));
    final status = response.statusCode;
    if (status != 206 && status != 200) {
      await response.drain<void>().catchError((_) {});
      throw RemoteVideoFailure('HTTP_$status', '视频加载失败（HTTP $status）。');
    }
    final contentRange = response.headers.value(HttpHeaders.contentRangeHeader);
    final total = _parseTotalLength(contentRange);
    if (total != null && _length == null) _length = total;
    final output = Uint8List(length);
    var written = 0;
    var skipped = 0;
    try {
      await for (final chunk in response.timeout(const Duration(seconds: 30))) {
        cancel?.throwIfCanceled();
        if (_closed) {
          throw const RemoteVideoFailure('CANCELLED', '播放已取消。');
        }
        var start = 0;
        if (status == 200 && skipped < offset) {
          final skip = math.min(chunk.length, offset - skipped);
          skipped += skip;
          start = skip;
        }
        if (start >= chunk.length) continue;
        final take = math.min(length - written, chunk.length - start);
        if (take > 0) {
          output.setRange(written, written + take, chunk, start);
          written += take;
        }
        if (written >= length) break;
      }
    } on CanceledException {
      throw const RemoteVideoFailure('CANCELLED', '播放已取消。');
    } on TimeoutException {
      throw const RemoteVideoFailure('TIMEOUT', '视频加载超时，检查网络后重试。');
    } on SocketException {
      throw const RemoteVideoFailure('NETWORK', '视频加载失败，检查网络后重试。');
    } on HttpException {
      throw const RemoteVideoFailure('NETWORK', '视频加载失败，稍后重试。');
    }
    if (written < length) {
      throw const RemoteVideoFailure('INCOMPLETE', '视频数据不完整，稍后重试。');
    }
    return output;
  }

  void close() {
    _closed = true;
    _pendingChunks.clear();
    for (final client in _clients.values) {
      client.close(force: true);
    }
    _clients.clear();
  }
}

class _MediaSource {
  const _MediaSource({
    required this.id,
    required this.reader,
    required this.media,
    required this.contentType,
  });

  final int id;
  final _HttpRangeReader reader;
  final Mp4CencMedia media;
  final String contentType;
}

class _SampleCache {
  static const int maxBytes = 24 * 1024 * 1024;

  final Map<(int, int), Uint8List> _entries = {};
  int _bytes = 0;

  int get cachedBytes => _bytes;

  Uint8List? get(int mediaId, int offset) {
    final key = (mediaId, offset);
    final value = _entries.remove(key);
    if (value == null) return null;
    _entries[key] = value;
    return value;
  }

  void put(int mediaId, int offset, Uint8List bytes) {
    final key = (mediaId, offset);
    final old = _entries.remove(key);
    if (old != null) _bytes -= old.length;
    if (bytes.length > maxBytes) return;
    _entries[key] = bytes;
    _bytes += bytes.length;
    while (_bytes > maxBytes && _entries.isNotEmpty) {
      final firstKey = _entries.keys.first;
      final removed = _entries.remove(firstKey);
      if (removed != null) _bytes -= removed.length;
    }
  }

  void remove(int mediaId, int offset) {
    final key = (mediaId, offset);
    final old = _entries.remove(key);
    if (old != null) _bytes -= old.length;
  }

  void clear() {
    _entries.clear();
    _bytes = 0;
  }
}

class IoRemoteVideoStream implements RemoteVideoStream {
  IoRemoteVideoStream._(
    this._server,
    this._format,
    this._video,
    this._audio,
    this._mpd,
    this._key,
    this._onClosed, {
    required String token,
  }) {
    _videoPath = _format == RemoteVideoFormat.dash
        ? '/v/$token/video'
        : '/v/$token/video.mp4';
    _audioPath = _format == RemoteVideoFormat.dash && _audio != null
        ? '/v/$token/audio'
        : null;
    _manifestPath = _format == RemoteVideoFormat.dash
        ? '/v/$token/manifest.mpd'
        : null;
  }

  static const int targetAheadUs = 20 * 1000000;
  static const int lowWaterUs = 5 * 1000000;
  static const int pausedInitialUs = 4 * 1000000;
  static const int batchBytes = remoteVideoCacheChunkBytes;
  static const int seekJumpUs = 10 * 1000000;

  final HttpServer _server;
  final RemoteVideoFormat _format;
  final _MediaSource _video;
  final _MediaSource? _audio;
  final String? _mpd;
  final Uint8List? _key;
  final void Function(IoRemoteVideoStream) _onClosed;

  late final String _videoPath;
  String? _audioPath;
  String? _manifestPath;

  final CancelToken _closedToken = CancelToken();
  final _SampleCache _cache = _SampleCache();
  final List<Completer<void>> _waiters = [];
  bool _closed = false;
  int _positionUs = 0;
  bool _playing = true;
  int _positionEpoch = 0;
  bool _hasPosition = false;

  @override
  RemoteVideoFormat get format => _format;

  @override
  Uri get uri {
    final path = _format == RemoteVideoFormat.dash
        ? _manifestPath!
        : _videoPath;
    return Uri.parse('http://127.0.0.1:${_server.port}$path');
  }

  /// 测试与诊断用：当前已解密的临时缓冲字节数。
  int get cachedBytes => _cache.cachedBytes;

  void start() {
    unawaited(_loopServer());
  }

  Future<void> _loopServer() async {
    try {
      await for (final request in _server) {
        unawaited(_handle(request));
      }
    } catch (_) {
      // 服务器关闭时停止监听。
    }
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      final path = request.uri.path;
      final mpd = _mpd;
      if (path == _manifestPath && mpd != null) {
        if (request.method != 'GET' && request.method != 'HEAD') {
          request.response.statusCode = HttpStatus.methodNotAllowed;
          await request.response.close();
          return;
        }
        final bytes = utf8.encode(mpd);
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.set(
          HttpHeaders.contentTypeHeader,
          'application/dash+xml; charset=utf-8',
        );
        request.response.headers.set(
          HttpHeaders.cacheControlHeader,
          'no-store',
        );
        request.response.contentLength = bytes.length;
        if (request.method == 'GET') request.response.add(bytes);
        await request.response.close();
        return;
      }
      _MediaSource? source;
      if (path == _videoPath) {
        source = _video;
      } else if (_audioPath != null && path == _audioPath) {
        source = _audio;
      }
      if (source == null) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }
      await _serveMedia(request, source);
    } catch (_) {
      try {
        await request.response.close();
      } catch (_) {}
    }
  }

  Future<void> _serveMedia(HttpRequest request, _MediaSource source) async {
    if (request.method != 'GET' && request.method != 'HEAD') {
      request.response.statusCode = HttpStatus.methodNotAllowed;
      await request.response.close();
      return;
    }
    final total = source.media.totalSize;
    final range = _parseRange(
      request.headers.value(HttpHeaders.rangeHeader),
      total,
    );
    if (range == null) {
      request.response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
      request.response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes */$total',
      );
      await request.response.close();
      return;
    }
    final (start, end) = range;
    final response = request.response;
    response.statusCode = request.headers.value(HttpHeaders.rangeHeader) == null
        ? HttpStatus.ok
        : HttpStatus.partialContent;
    response.bufferOutput = false;
    response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    response.headers.set(HttpHeaders.contentTypeHeader, source.contentType);
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    if (response.statusCode == HttpStatus.partialContent) {
      response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $start-$end/$total',
      );
    }
    response.contentLength = end - start + 1;
    if (request.method == 'HEAD') {
      await response.close();
      return;
    }
    try {
      await _serveRange(response, source, start, end);
      await response.close();
    } catch (_) {
      try {
        await response.close();
      } catch (_) {}
    }
  }

  (int, int)? _parseRange(String? header, int total) {
    if (total <= 0) return null;
    if (header == null || header.trim().isEmpty) return (0, total - 1);
    final value = header.trim();
    if (!value.startsWith('bytes=')) return null;
    final spec = value.substring(6).split(',').first.trim();
    final dash = spec.indexOf('-');
    if (dash < 0) return null;
    final left = spec.substring(0, dash).trim();
    final right = spec.substring(dash + 1).trim();
    int start;
    int end;
    if (left.isEmpty) {
      final suffix = int.tryParse(right);
      if (suffix == null || suffix <= 0) return null;
      start = math.max(0, total - suffix);
      end = total - 1;
    } else {
      final parsedStart = int.tryParse(left);
      if (parsedStart == null) return null;
      start = parsedStart;
      if (right.isEmpty) {
        end = total - 1;
      } else {
        final parsedEnd = int.tryParse(right);
        if (parsedEnd == null) return null;
        end = math.min(parsedEnd, total - 1);
      }
    }
    if (start < 0 || start > end || start >= total) return null;
    return (start, end);
  }

  Future<void> _serveRange(
    HttpResponse response,
    _MediaSource source,
    int start,
    int end,
  ) async {
    final gate = _ConnectionGate(this);
    var cursor = start;
    while (cursor <= end && !_closed) {
      if (_closedToken.isStopped) {
        throw const RemoteVideoFailure('CANCELLED', '播放已取消。');
      }
      if (gate.stale) throw const _StaleRangeConnection();
      final span = await source.media.nextSpan(
        cursor,
        end + 1,
        cancel: _closedToken,
        maxBatchBytes: batchBytes,
      );
      if (span.end <= cursor) break;
      final spanEnd = math.min(span.end, end + 1);
      if (span.patched != null) {
        final bytes = span.patched!;
        response.add(bytes);
        await response.flush();
        cursor = spanEnd;
        continue;
      }
      final samples = span.samples;
      if (samples != null && samples.isNotEmpty) {
        await gate.waitBefore(samples.first.timeUs, _closedToken);
        final rawStart = span.rawStart!;
        final rawEnd = span.rawEnd!;
        final missing = <CencSample>[];
        for (final sample in samples) {
          if (_cache.get(source.id, sample.offset) == null) {
            missing.add(sample);
          }
        }
        Uint8List? raw;
        if (missing.isNotEmpty) {
          raw = await source.reader.read(
            rawStart,
            rawEnd - rawStart,
            cancel: _closedToken,
          );
        }
        final out = BytesBuilder(copy: false);
        for (final sample in samples) {
          if (sample.end <= cursor || sample.offset >= spanEnd) continue;
          var plain = _cache.get(source.id, sample.offset);
          if (plain == null) {
            final encoded = Uint8List.sublistView(
              raw!,
              sample.offset - rawStart,
              sample.end - rawStart,
            );
            if (_key == null ||
                !source.media.isEncrypted ||
                sample.iv.isEmpty) {
              plain = Uint8List.fromList(encoded);
            } else {
              plain = decryptCencSample(_key, sample, encoded);
            }
            _cache.put(source.id, sample.offset, plain);
          }
          final from = math.max(cursor, sample.offset);
          final to = math.min(spanEnd, sample.end);
          if (to > from) {
            out.add(
              Uint8List.sublistView(
                plain,
                from - sample.offset,
                to - sample.offset,
              ),
            );
          }
        }
        final bytes = out.takeBytes();
        if (bytes.isNotEmpty) {
          response.add(bytes);
          await response.flush();
        }
        gate.onServed(samples.last.timeUs);
        cursor = spanEnd;
        continue;
      }
      final rawEnd = spanEnd;
      final data = await source.reader.read(
        cursor,
        rawEnd - cursor,
        cancel: _closedToken,
      );
      response.add(data);
      await response.flush();
      cursor = rawEnd;
    }
  }

  Future<void> _prefetchSource(
    _MediaSource source,
    Duration duration,
    CancelToken? cancel,
  ) async {
    if (_closed) {
      throw const RemoteVideoFailure('CANCELLED', '播放已取消。');
    }
    final samples = await source.media.samplesUpTo(duration, cancel: cancel);
    var index = 0;
    while (index < samples.length) {
      cancel?.throwIfCanceled();
      if (_closed) {
        throw const RemoteVideoFailure('CANCELLED', '播放已取消。');
      }
      final first = samples[index];
      final group = <CencSample>[first];
      var rawEnd = first.end;
      var size = first.size;
      index++;
      while (index < samples.length) {
        final next = samples[index];
        if (next.offset != rawEnd) break;
        if (size + next.size > batchBytes) break;
        if (next.timeUs - first.timeUs > 2000000) break;
        group.add(next);
        rawEnd = next.end;
        size += next.size;
        index++;
      }
      final missing = [
        for (final sample in group)
          if (_cache.get(source.id, sample.offset) == null) sample,
      ];
      if (missing.isEmpty) continue;
      final raw = await source.reader.read(
        first.offset,
        rawEnd - first.offset,
        cancel: cancel,
      );
      for (final sample in missing) {
        final encoded = Uint8List.sublistView(
          raw,
          sample.offset - first.offset,
          sample.end - first.offset,
        );
        final plain =
            _key == null || !source.media.isEncrypted || sample.iv.isEmpty
            ? Uint8List.fromList(encoded)
            : decryptCencSample(_key, sample, encoded);
        _cache.put(source.id, sample.offset, plain);
      }
    }
  }

  @override
  Future<void> prefetch(Duration duration, {CancelToken? cancel}) async {
    if (_closed) return;
    if (duration <= Duration.zero) return;
    await _prefetchSource(_video, duration, cancel);
    final audio = _audio;
    if (audio != null) {
      await _prefetchSource(audio, duration, cancel);
    }
  }

  @override
  void updatePlaybackState(
    Duration position, {
    required bool playing,
    bool seek = false,
  }) {
    final nextUs = position.inMicroseconds < 0 ? 0 : position.inMicroseconds;
    if (seek || (_hasPosition && (nextUs - _positionUs).abs() > seekJumpUs)) {
      // 播放器跳转后，旧的长连接应从下一批起停止，等待新 Range 请求。
      _positionEpoch++;
    }
    _hasPosition = true;
    _positionUs = nextUs;
    _playing = playing;
    _notifyWaiters();
  }

  Future<void> _waitState(CancelToken? cancel) async {
    if (cancel != null) cancel.throwIfCanceled();
    if (_closed) {
      throw const RemoteVideoFailure('CANCELLED', '播放已取消。');
    }
    final completer = Completer<void>();
    _waiters.add(completer);
    try {
      if (cancel == null) {
        await completer.future;
      } else {
        await Future.any([completer.future, cancel.whenStopped]);
      }
    } finally {
      _waiters.remove(completer);
    }
    if (cancel != null) cancel.throwIfCanceled();
    if (_closed) {
      throw const RemoteVideoFailure('CANCELLED', '播放已取消。');
    }
  }

  void _notifyWaiters() {
    if (_waiters.isEmpty) return;
    final copy = List<Completer<void>>.of(_waiters);
    _waiters.clear();
    for (final waiter in copy) {
      if (!waiter.isCompleted) waiter.complete();
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _closedToken.cancel();
    _notifyWaiters();
    try {
      await _server.close(force: true);
    } catch (_) {}
    _video.reader.close();
    _audio?.reader.close();
    _cache.clear();
    final key = _key;
    if (key != null) {
      for (var i = 0; i < key.length; i++) {
        key[i] = 0;
      }
    }
    _onClosed(this);
  }

  bool get _isClosed => _closed;

  int get _currentPositionUs => _positionUs;

  bool get _isPlaying => _playing;
}

class _StaleRangeConnection implements Exception {
  const _StaleRangeConnection();
}

class _ConnectionGate {
  _ConnectionGate(this._stream) : _epoch = _stream._positionEpoch;

  final IoRemoteVideoStream _stream;
  final int _epoch;
  bool _highWater = false;
  int? _servedEndUs;

  bool get stale => _stream._positionEpoch != _epoch;

  Future<void> waitBefore(int sampleStartUs, CancelToken cancel) async {
    while (true) {
      cancel.throwIfCanceled();
      if (_stream._isClosed) {
        throw const RemoteVideoFailure('CANCELLED', '播放已取消。');
      }
      if (stale) throw const _StaleRangeConnection();
      final posUs = _stream._currentPositionUs;
      final playing = _stream._isPlaying;
      final pausedAtStart =
          !playing &&
          posUs == 0 &&
          (_servedEndUs ?? 0) >= IoRemoteVideoStream.pausedInitialUs;
      if (!playing && (posUs > 0 || pausedAtStart)) {
        await _stream._waitState(cancel);
        continue;
      }
      final ahead = sampleStartUs - posUs;
      if (_highWater) {
        if (ahead <= IoRemoteVideoStream.lowWaterUs) {
          _highWater = false;
          return;
        }
        await _stream._waitState(cancel);
        continue;
      }
      if (ahead > IoRemoteVideoStream.targetAheadUs) {
        _highWater = true;
        await _stream._waitState(cancel);
        continue;
      }
      return;
    }
  }

  void onServed(int endUs) {
    _servedEndUs = endUs;
  }
}

class IoRemoteVideoStreamer implements RemoteVideoStreamer {
  IoRemoteVideoStreamer({
    SystemProxyResolver? proxyResolver,
    RemoteVideoDiskCache? diskCache,
    bool? supported,
  }) : _resolver = proxyResolver ?? const PlatformSystemProxyResolver(),
       _diskCache = diskCache ?? RemoteVideoDiskCache.shared,
       _supportedOverride = supported;

  final SystemProxyResolver _resolver;
  final RemoteVideoDiskCache _diskCache;
  final bool? _supportedOverride;
  final Set<IoRemoteVideoStream> _streams = {};
  bool _disposed = false;
  int _nextMediaId = 1;

  @override
  bool get supported => _supportedOverride ?? Platform.isAndroid;

  @override
  Future<RemoteVideoStream> open(RemoteVideoRequest request) async {
    if (!supported) {
      throw const RemoteVideoFailure(
        'UNSUPPORTED_PLATFORM',
        '当前平台暂不支持在线视频流式播放。',
      );
    }
    if (_disposed) {
      throw const RemoteVideoFailure('CANCELLED', '播放来源已关闭。');
    }
    if (request.cancel?.isCanceled ?? false) {
      throw const RemoteVideoFailure('CANCELLED', '播放已取消。');
    }
    _HttpRangeReader? primaryReader;
    _HttpRangeReader? audioReader;
    IoRemoteVideoStream? stream;
    try {
      final keyHex = request.keyHex?.trim() ?? '';
      Uint8List? key;
      if (keyHex.isNotEmpty) {
        if (!RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(keyHex)) {
          throw const RemoteVideoFailure('BAD_KEY', '这部短剧的密钥格式不正确。');
        }
        key = Uint8List(16);
        for (var i = 0; i < 16; i++) {
          key[i] = int.parse(keyHex.substring(i * 2, i * 2 + 2), radix: 16);
        }
      }
      final videoSource = await _probeSource(
        request.url,
        backupUrl: request.backupUrl,
        cancel: request.cancel,
        contentType: 'video/mp4',
        cacheKey: request.cacheKey,
        audio: false,
        meta: request.meta,
      );
      primaryReader = videoSource.reader;
      if (videoSource.media.isEncrypted && key == null) {
        throw const RemoteVideoFailure('PROTECTED_CONTENT', '这一集有版权保护，暂时无法播放。');
      }
      _MediaSource? audioSource;
      final audioUrl = request.audioUrl?.trim() ?? '';
      if (audioUrl.isNotEmpty) {
        audioSource = await _probeSource(
          audioUrl,
          cancel: request.cancel,
          contentType: 'audio/mp4',
          cacheKey: request.cacheKey,
          audio: true,
          meta: request.meta,
        );
        audioReader = audioSource.reader;
        if (audioSource.media.isEncrypted && key == null) {
          throw const RemoteVideoFailure(
            'PROTECTED_CONTENT',
            '这一集有版权保护，暂时无法播放。',
          );
        }
        if (audioSource.media is! FragmentedCencMedia) {
          throw const RemoteVideoFailure('MP4_UNSUPPORTED', '长片音轨格式暂不支持。');
        }
      }
      final videoMedia = videoSource.media;
      final isDash = videoMedia is FragmentedCencMedia;
      final token = _randomToken();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      String? mpd;
      if (isDash) {
        final videoFragmented = videoMedia;
        final audioFragmented = audioSource?.media as FragmentedCencMedia?;
        mpd = _buildMpd(
          request: request,
          video: videoFragmented,
          audio: audioFragmented,
        );
      }
      stream = IoRemoteVideoStream._(
        server,
        isDash ? RemoteVideoFormat.dash : RemoteVideoFormat.progressive,
        videoSource,
        audioSource,
        mpd,
        key,
        _streams.remove,
        token: token,
      );
      _streams.add(stream);
      stream.start();
      // 元数据探测完成后清理一次探测器的长度标记即可；流本身仍在用 reader。
      return stream;
    } on CanceledException {
      primaryReader?.close();
      audioReader?.close();
      throw const RemoteVideoFailure('CANCELLED', '播放已取消。');
    } on RemoteVideoFailure {
      primaryReader?.close();
      audioReader?.close();
      if (stream != null) {
        await stream.close();
      }
      rethrow;
    } on FormatException catch (error) {
      primaryReader?.close();
      audioReader?.close();
      if (stream != null) await stream.close();
      throw RemoteVideoFailure('MP4_UNSUPPORTED', '视频格式暂不支持：${error.message}');
    } catch (error) {
      primaryReader?.close();
      audioReader?.close();
      if (stream != null) await stream.close();
      throw const RemoteVideoFailure('STREAM_FAILED', '在线视频流打开失败，稍后重试。');
    }
  }

  Future<_MediaSource> _probeSource(
    String rawUrl, {
    String? backupUrl,
    CancelToken? cancel,
    required String contentType,
    String cacheKey = '',
    bool audio = false,
    RemoteVideoCacheMeta? meta,
  }) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      throw const RemoteVideoFailure('BAD_URL', '视频地址无效。');
    }
    if (backupUrl != null && backupUrl.trim().isNotEmpty) {
      final backupUri = Uri.tryParse(backupUrl.trim());
      if (backupUri == null ||
          (backupUri.scheme != 'https' && backupUri.scheme != 'http')) {
        backupUrl = null;
      }
    }
    final reader = _HttpRangeReader(
      _resolver,
      url: rawUrl,
      backupUrl: backupUrl,
      diskCache: _diskCache,
      cacheKey: cacheKey,
      audio: audio,
      meta: meta,
    );
    await reader.open(cancel: cancel);
    final total = reader.length;
    Uint8List? moovBytes;
    var moovOffset = 0;
    Mp4InitInfo? init;
    Uint8List? sidxBytes;
    var sidxOffset = 0;
    var sidxSize = 0;
    var pos = 0;
    var boxes = 0;
    while (pos + 8 <= total && boxes < 64) {
      cancel?.throwIfCanceled();
      final headerLen = math.min(16, total - pos);
      final header = await reader.read(pos, headerLen, cancel: cancel);
      if (header.length < 8) break;
      var size = _readU32(header, 0);
      final type = String.fromCharCodes(header, 4, 8);
      var headerSize = 8;
      if (size == 1) {
        if (header.length < 16) {
          throw const FormatException('MP4 扩展头不完整');
        }
        size = _readU64(header, 8);
        headerSize = 16;
      } else if (size == 0) {
        size = total - pos;
      }
      if (size < headerSize || pos + size > total) {
        throw const FormatException('MP4 盒子大小无效');
      }
      if (type == 'moov') {
        moovBytes = await reader.read(pos, size, cancel: cancel);
        moovOffset = pos;
        init = parseMp4Init(moovBytes, moovOffset: moovOffset);
        if (!init.fragmented) {
          // 普通单文件 MP4 只需要 moov；后续 mdat 按需 Range 拉取。
          break;
        }
      } else if (type == 'sidx' && init?.fragmented == true) {
        sidxBytes = await reader.read(pos, size, cancel: cancel);
        sidxOffset = pos;
        sidxSize = size;
        break;
      } else if (type == 'moof' && init?.fragmented == true) {
        throw const FormatException('分片缺少 sidx');
      }
      pos += size;
      boxes++;
    }
    if (moovBytes == null || init == null) {
      reader.close();
      throw const RemoteVideoFailure('MP4_UNSUPPORTED', '视频文件缺少索引信息。');
    }
    final id = _nextMediaId++;
    if (init.fragmented) {
      if (sidxBytes == null) {
        reader.close();
        throw const RemoteVideoFailure('MP4_UNSUPPORTED', '分片视频缺少索引。');
      }
      final sidx = parseSidx(sidxBytes, offset: sidxOffset, size: sidxSize);
      final media = await FragmentedCencMedia.build(
        reader: reader,
        totalSize: total,
        moovOffset: moovOffset,
        moovBytes: moovBytes,
        sidx: sidx,
        hasKey: false,
      );
      return _MediaSource(
        id: id,
        reader: reader,
        media: media,
        contentType: contentType,
      );
    }
    try {
      final media = await ProgressiveCencMedia.build(
        reader: reader,
        totalSize: total,
        moovOffset: moovOffset,
        moovBytes: moovBytes,
        hasKey: true,
      );
      return _MediaSource(
        id: id,
        reader: reader,
        media: media,
        contentType: contentType,
      );
    } catch (error) {
      reader.close();
      rethrow;
    }
  }

  String _randomToken() {
    final random = math.Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  String _buildMpd({
    required RemoteVideoRequest request,
    required FragmentedCencMedia video,
    required FragmentedCencMedia? audio,
  }) {
    final durationUs =
        request.duration?.inMicroseconds ??
        video.fragments.fold<int>(0, (sum, f) => sum + f.durationUs);
    final durationSeconds = durationUs <= 0 ? 0.0 : durationUs / 1000000;
    final durationText = 'PT${durationSeconds.toStringAsFixed(3)}S';
    final videoTrack = video.init.videoTrack;
    final width = request.width > 0
        ? request.width
        : (videoTrack?.width ?? 1080);
    final height = request.height > 0
        ? request.height
        : (videoTrack?.height ?? 1920);
    final videoCodec = (videoTrack?.codec.trim().isNotEmpty ?? false)
        ? videoTrack!.codec
        : 'hvc1.1.6.L120.90';
    final videoBandwidth = request.bitrate > 0 ? request.bitrate : 1200000;
    final audioTrack = audio?.init.audioTrack;
    final audioCodec = (audioTrack?.codec.trim().isNotEmpty ?? false)
        ? audioTrack!.codec
        : 'mp4a.40.2';
    final buffer = StringBuffer()
      ..write('<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" ')
      ..write('profiles="urn:mpeg:dash:profile:isoff-on-demand:2011" ')
      ..write('type="static" mediaPresentationDuration="$durationText" ')
      ..write('minBufferTime="PT2.000S">')
      ..write('<Period>')
      ..write(
        '<AdaptationSet id="1" contentType="video" mimeType="video/mp4" '
        'segmentAlignment="true" startWithSAP="1">'
        '<Representation id="video" mimeType="video/mp4" '
        'codecs="$videoCodec" bandwidth="$videoBandwidth" '
        'width="$width" height="$height">'
        '<BaseURL>video</BaseURL>'
        '<SegmentBase indexRange="${video.sidx.offset}-${video.sidx.offset + video.sidx.size - 1}" '
        'timescale="${video.sidx.timescale}">'
        '<Initialization range="0-${video.initEnd - 1}"/>'
        '</SegmentBase>'
        '</Representation>'
        '</AdaptationSet>',
      );
    if (audio != null) {
      buffer.write(
        '<AdaptationSet id="2" contentType="audio" mimeType="audio/mp4" '
        'segmentAlignment="true" startWithSAP="1">'
        '<Representation id="audio" mimeType="audio/mp4" '
        'codecs="$audioCodec" bandwidth="128000">'
        '<BaseURL>audio</BaseURL>'
        '<SegmentBase indexRange="${audio.sidx.offset}-${audio.sidx.offset + audio.sidx.size - 1}" '
        'timescale="${audio.sidx.timescale}">'
        '<Initialization range="0-${audio.initEnd - 1}"/>'
        '</SegmentBase>'
        '</Representation>'
        '</AdaptationSet>',
      );
    }
    buffer.write('</Period></MPD>');
    return buffer.toString();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final stream in List<IoRemoteVideoStream>.of(_streams)) {
      unawaited(stream.close());
    }
    _streams.clear();
  }

  @override
  Future<void> clear() async {
    await _diskCache.clear();
  }
}

int _readU32(Uint8List data, int offset) =>
    (data[offset] << 24) |
    (data[offset + 1] << 16) |
    (data[offset + 2] << 8) |
    data[offset + 3];

int _readU64(Uint8List data, int offset) =>
    _readU32(data, offset) * 0x100000000 + _readU32(data, offset + 4);

RemoteVideoStreamer createRemoteVideoStreamer() => IoRemoteVideoStreamer();
