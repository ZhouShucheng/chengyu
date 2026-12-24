import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../network/system_proxy.dart';
import 'playback_types.dart';

/// 本机回环在线音频流式网关（仅绑定 `127.0.0.1` 随机端口，随播放控制器释放关闭）。
///
/// 作用：
/// 1. 让 ExoPlayer / AVPlayer 的在线音频与 HLS 分片请求统一走 Dart `SystemHttpClients`
///    （遵循 Android 系统代理 / VPN 决定，并携带完整请求头），消除预检与播放器网络栈差异；
/// 2. 直接捕获上游真实的连接、超时、HTTP 状态码、空响应、格式与受保护内容错误，避免被
///    `just_audio` Android 原生端压缩成泛化的 `(0) Source error`。
/// 3. 纯流式转发，不落盘、不写缓存或下载历史。
class RemoteAudioLoopbackProxy {
  RemoteAudioLoopbackProxy._(
    this._server,
    this.source,
    this._upstreamUri,
    this._token,
    this._clients,
    this.connectTimeout,
    this.readTimeout,
  ) {
    _subscription = _server.listen(
      (request) => unawaited(_handleRequest(request)),
      onError: (_) {},
      cancelOnError: false,
    );
  }

  static const int _maxPlaylistBytes = 2 * 1024 * 1024;

  /// 上游单次请求的最大区间。YouTube 对超过 ~8 MB 的整段请求会限速到十几 KB/s，
  /// 4 MB 以内实测满速；首段更小以便尽快起播。
  static const int _upstreamChunkBytes = 4 * 1024 * 1024;
  static const int _upstreamFirstChunkBytes = 512 * 1024;
  static const int _chunkRetryLimit = 2;
  static const int _maxRedirects = 5;

  final HttpServer _server;
  final RemoteAudioSource source;
  final Uri _upstreamUri;
  final String _token;
  final SystemHttpClients _clients;
  final Duration connectTimeout;
  final Duration readTimeout;

  StreamSubscription<HttpRequest>? _subscription;
  MediaPlaybackFailure? _lastFailure;
  bool _closed = false;

  /// 最近一次上游媒体请求产生的精确失败分类。
  MediaPlaybackFailure? get lastFailure => _lastFailure;

  /// 交给本地系统播放器的回环地址；HLS 固定以 `.m3u8` 结尾，直链保留安全音频扩展名。
  Uri get localUri {
    final base = 'http://127.0.0.1:${_server.port}/$_token';
    if (_isHlsUrl(_upstreamUri)) {
      return Uri.parse('$base/index.m3u8');
    }
    final ext = _safeProgressiveExtension(_upstreamUri.path);
    return Uri.parse('$base/stream$ext');
  }

  static Future<RemoteAudioLoopbackProxy> start({
    required RemoteAudioSource source,
    SystemProxyResolver? proxyResolver,
    Duration connectTimeout = const Duration(seconds: 15),
    Duration readTimeout = const Duration(seconds: 20),
  }) async {
    final Uri upstreamUri;
    try {
      upstreamUri = Uri.parse(source.url);
    } catch (_) {
      throw const MediaPlaybackFailure(
        code: 'INVALID_URL',
        message: 'Invalid audio URL',
        kind: MediaPlaybackFailureKind.format,
      );
    }
    final scheme = upstreamUri.scheme.toLowerCase();
    if ((scheme != 'https' && scheme != 'http') || upstreamUri.host.isEmpty) {
      throw const MediaPlaybackFailure(
        code: 'INVALID_URL',
        message: 'Unsupported audio URL scheme',
        kind: MediaPlaybackFailureKind.format,
      );
    }
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final clients = SystemHttpClients(
      resolver: proxyResolver ?? const PlatformSystemProxyResolver(),
      connectionTimeout: connectTimeout,
      // 媒体字节流与 Range 请求禁止自动解压，保持字节区间与 Content-Length 一致。
      autoUncompress: false,
    );
    return RemoteAudioLoopbackProxy._(
      server,
      source,
      upstreamUri,
      _generateToken(),
      clients,
      connectTimeout,
      readTimeout,
    );
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final sub = _subscription;
    _subscription = null;
    try {
      await sub?.cancel();
    } catch (_) {}
    _clients.close();
    try {
      await _server.close(force: true);
    } catch (_) {}
  }

  void _recordFailure(MediaPlaybackFailure failure) {
    if (_closed) return;
    _lastFailure = failure;
  }

  Future<void> _handleRequest(HttpRequest request) async {
    if (_closed) {
      await _closeQuietly(request.response, HttpStatus.serviceUnavailable);
      return;
    }
    if (request.method != 'GET' && request.method != 'HEAD') {
      await _closeQuietly(request.response, HttpStatus.methodNotAllowed);
      return;
    }
    final prefix = '/$_token/';
    final path = request.uri.path;
    if (!path.startsWith(prefix)) {
      await _closeQuietly(request.response, HttpStatus.notFound);
      return;
    }
    final route = path.substring(prefix.length);
    try {
      if (route == 'index.m3u8') {
        await _serveHlsPlaylist(request, _upstreamUri);
        return;
      }
      if (route == 'sub.m3u8') {
        final target = _decodeTargetUri(request.uri.queryParameters['u']);
        if (target == null || !_isAllowedTarget(target)) {
          await _closeQuietly(request.response, HttpStatus.forbidden);
          return;
        }
        await _serveHlsPlaylist(request, target);
        return;
      }
      if (route == 'seg') {
        final target = _decodeTargetUri(request.uri.queryParameters['u']);
        if (target == null || !_isAllowedTarget(target)) {
          await _closeQuietly(request.response, HttpStatus.forbidden);
          return;
        }
        await _serveBinaryStream(request, target);
        return;
      }
      if (route.startsWith('stream')) {
        await _serveBinaryStream(request, _upstreamUri);
        return;
      }
      await _closeQuietly(request.response, HttpStatus.notFound);
    } catch (_) {
      await _closeQuietly(request.response, HttpStatus.badGateway);
    }
  }

  Future<void> _serveHlsPlaylist(HttpRequest request, Uri playlistUri) async {
    final HttpClientResponse upstream;
    try {
      upstream = await _openUpstream(method: 'GET', targetUri: playlistUri);
    } on MediaPlaybackFailure catch (failure) {
      _recordFailure(failure);
      await _closeQuietly(request.response, _httpStatusForFailure(failure));
      return;
    }

    if (upstream.statusCode < 200 || upstream.statusCode >= 300) {
      final status = upstream.statusCode;
      await _drainQuietly(upstream);
      _recordFailure(
        MediaPlaybackFailure(
          code: 'HTTP_$status',
          message: 'HTTP $status',
          kind: MediaPlaybackFailureKind.http,
        ),
      );
      await _closeQuietly(request.response, status);
      return;
    }

    final Uint8List rawBytes;
    try {
      rawBytes = await _readBoundedBytes(upstream, _maxPlaylistBytes);
    } on MediaPlaybackFailure catch (failure) {
      _recordFailure(failure);
      await _closeQuietly(request.response, _httpStatusForFailure(failure));
      return;
    }

    List<int> decodedBytes = rawBytes;
    final encoding =
        (upstream.headers.value(HttpHeaders.contentEncodingHeader) ?? '')
            .trim()
            .toLowerCase();
    if (encoding == 'gzip' && rawBytes.isNotEmpty) {
      try {
        decodedBytes = gzip.decode(rawBytes);
      } catch (_) {
        // 已是明文时保持原字节
      }
    }
    final manifest = utf8.decode(decodedBytes, allowMalformed: true);
    if (!manifest.trimLeft().startsWith('#EXTM3U')) {
      _recordFailure(
        const MediaPlaybackFailure(
          code: 'HLS_INVALID',
          message: 'Invalid HLS playlist',
          kind: MediaPlaybackFailureKind.format,
        ),
      );
      await _closeQuietly(request.response, HttpStatus.badGateway);
      return;
    }
    if (_hlsHasProtectedKey(manifest)) {
      _recordFailure(
        const MediaPlaybackFailure(
          code: 'DRM',
          message: 'Protected HLS stream',
          kind: MediaPlaybackFailureKind.protectedContent,
        ),
      );
      await _closeQuietly(request.response, HttpStatus.forbidden);
      return;
    }

    final rewritten = _rewriteHlsManifest(manifest, playlistUri);
    final payload = utf8.encode(rewritten);
    final response = request.response;
    response.statusCode = HttpStatus.ok;
    response.headers.set(
      HttpHeaders.contentTypeHeader,
      'application/vnd.apple.mpegurl; charset=utf-8',
    );
    response.headers.set(HttpHeaders.contentLengthHeader, payload.length);
    if (request.method != 'HEAD') {
      response.add(payload);
    }
    try {
      await response.close();
    } catch (_) {}
  }

  Future<void> _serveBinaryStream(HttpRequest request, Uri targetUri) async {
    final playerRange = _parseRangeHeader(
      request.headers.value(HttpHeaders.rangeHeader),
    );
    final ifRange = request.headers.value(HttpHeaders.ifRangeHeader);
    final start = playerRange?.start ?? 0;
    final playerEnd = playerRange?.end;

    final HttpClientResponse first;
    try {
      first = await _openUpstream(
        method: request.method,
        targetUri: targetUri,
        range: _chunkRangeHeader(start, _upstreamFirstChunkBytes, playerEnd),
        ifRange: ifRange,
      );
    } on MediaPlaybackFailure catch (failure) {
      _recordFailure(failure);
      await _closeQuietly(request.response, _httpStatusForFailure(failure));
      return;
    }

    final status = first.statusCode;
    if (status != HttpStatus.ok && status != HttpStatus.partialContent) {
      await _drainQuietly(first);
      _recordFailure(
        MediaPlaybackFailure(
          code: 'HTTP_$status',
          message: 'HTTP $status',
          kind: MediaPlaybackFailureKind.http,
        ),
      );
      await _closeQuietly(request.response, status);
      return;
    }

    final contentType =
        (first.headers.value(HttpHeaders.contentTypeHeader) ?? '')
            .trim()
            .toLowerCase();
    if (_isErrorPayloadContentType(contentType)) {
      await _drainQuietly(first);
      _recordFailure(
        MediaPlaybackFailure(
          code: 'UNSUPPORTED_CONTENT_TYPE',
          message: 'Unexpected content-type: $contentType',
          kind: MediaPlaybackFailureKind.format,
        ),
      );
      await _closeQuietly(request.response, HttpStatus.badGateway);
      return;
    }

    // 上游真的按分段返回时才能逐段续取；否则保持整段直通。
    final totalBytes =
        _totalFromContentRange(
          first.headers.value(HttpHeaders.contentRangeHeader),
        ) ??
        (status == HttpStatus.ok && first.contentLength > 0
            ? first.contentLength
            : null);
    final chunked =
        status == HttpStatus.partialContent &&
        totalBytes != null &&
        totalBytes > 0;
    if (chunked && start >= totalBytes) {
      await _drainQuietly(first);
      final response = request.response
        ..statusCode = HttpStatus.requestedRangeNotSatisfiable
        ..headers.set(HttpHeaders.contentRangeHeader, 'bytes */$totalBytes');
      try {
        await response.close();
      } catch (_) {}
      return;
    }

    if (request.method == 'HEAD') {
      await _drainQuietly(first);
      final response = request.response;
      response.statusCode = status;
      _copyMediaResponseHeaders(first.headers, response.headers);
      if (chunked && playerRange != null) {
        final lastByte = _lastByteFor(playerEnd, totalBytes);
        response.statusCode = HttpStatus.partialContent;
        response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-$lastByte/$totalBytes',
        );
        response.headers.set(
          HttpHeaders.contentLengthHeader,
          lastByte - start + 1,
        );
      }
      try {
        await response.close();
      } catch (_) {}
      return;
    }

    // 第一段必须先拿到非空字节再回写本地响应头，才能把空响应 / 超时分类出来。
    List<int>? firstChunk;
    final firstIterator = StreamIterator<List<int>>(first);
    try {
      while (await firstIterator.moveNext().timeout(readTimeout)) {
        final chunk = firstIterator.current;
        if (chunk.isEmpty) continue;
        firstChunk = chunk;
        break;
      }
    } on MediaPlaybackFailure {
      rethrow;
    } on TimeoutException catch (error) {
      await _cancelIteratorQuietly(firstIterator);
      _recordFailure(
        MediaPlaybackFailure(
          code: 'TIMEOUT',
          message: error.toString(),
          kind: MediaPlaybackFailureKind.timeout,
        ),
      );
      await _closeQuietly(request.response, HttpStatus.gatewayTimeout);
      return;
    } on SocketException catch (error) {
      await _cancelIteratorQuietly(firstIterator);
      _recordFailure(
        MediaPlaybackFailure(
          code: 'NETWORK',
          message: error.toString(),
          kind: MediaPlaybackFailureKind.network,
        ),
      );
      await _closeQuietly(request.response, HttpStatus.badGateway);
      return;
    } on HandshakeException catch (error) {
      await _cancelIteratorQuietly(firstIterator);
      _recordFailure(
        MediaPlaybackFailure(
          code: 'TLS',
          message: error.toString(),
          kind: MediaPlaybackFailureKind.network,
        ),
      );
      await _closeQuietly(request.response, HttpStatus.badGateway);
      return;
    } on HttpException catch (error) {
      await _cancelIteratorQuietly(firstIterator);
      _recordFailure(
        MediaPlaybackFailure(
          code: 'NETWORK',
          message: error.toString(),
          kind: MediaPlaybackFailureKind.network,
        ),
      );
      await _closeQuietly(request.response, HttpStatus.badGateway);
      return;
    }

    if (firstChunk == null) {
      await _cancelIteratorQuietly(firstIterator);
      _recordFailure(
        const MediaPlaybackFailure(
          code: 'EMPTY_BODY',
          message: 'Empty audio stream response',
          kind: MediaPlaybackFailureKind.http,
        ),
      );
      await _closeQuietly(request.response, HttpStatus.badGateway);
      return;
    }

    final response = request.response;
    response.bufferOutput = false;
    // 分段模式下本地响应按播放器自己的 Range 决定 200 / 206。
    response.statusCode = !chunked
        ? status
        : playerRange != null
        ? HttpStatus.partialContent
        : HttpStatus.ok;
    _copyMediaResponseHeaders(first.headers, response.headers);
    if (chunked) {
      final total = totalBytes;
      final lastByte = _lastByteFor(playerEnd, total);
      if (playerRange != null) {
        response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-$lastByte/$total',
        );
        response.headers.set(
          HttpHeaders.contentLengthHeader,
          lastByte - start + 1,
        );
      } else {
        response.headers.set(HttpHeaders.contentLengthHeader, total);
      }
      response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    }

    try {
      response.add(firstChunk);
    } catch (_) {
      await _cancelIteratorQuietly(firstIterator);
      return;
    }
    var sent = firstChunk.length;

    // 依次把当前段剩余部分写下去；每段结束后再从下一偏移开一段新的带上界请求。
    var current = firstIterator;
    var retriesLeft = _chunkRetryLimit;
    var failed = false;
    while (true) {
      MediaPlaybackFailure? failure;
      try {
        while (await current.moveNext().timeout(readTimeout)) {
          final chunk = current.current;
          if (chunk.isEmpty) continue;
          sent += chunk.length;
          try {
            response.add(chunk);
          } catch (_) {
            await _cancelIteratorQuietly(current);
            return;
          }
        }
      } on TimeoutException catch (error) {
        failure = MediaPlaybackFailure(
          code: 'TIMEOUT',
          message: error.toString(),
          kind: MediaPlaybackFailureKind.timeout,
        );
      } on SocketException catch (error) {
        failure = MediaPlaybackFailure(
          code: 'NETWORK',
          message: error.toString(),
          kind: MediaPlaybackFailureKind.network,
        );
      } on HttpException catch (error) {
        failure = MediaPlaybackFailure(
          code: 'NETWORK',
          message: error.toString(),
          kind: MediaPlaybackFailureKind.network,
        );
      } on HandshakeException catch (error) {
        failure = MediaPlaybackFailure(
          code: 'TLS',
          message: error.toString(),
          kind: MediaPlaybackFailureKind.network,
        );
      }

      if (failure != null) {
        await _cancelIteratorQuietly(current);
        if (retriesLeft <= 0) {
          _recordFailure(failure);
          failed = true;
          break;
        }
        retriesLeft -= 1;
      }

      if (!chunked) break;
      final total = totalBytes;
      final nextOffset = start + sent;
      if (!failed && nextOffset >= total) break;
      if (!failed && playerEnd != null && nextOffset > playerEnd) break;
      if (failed) {
        failed = false;
      }

      final remaining = total - nextOffset;
      final nextLength = remaining < _upstreamChunkBytes
          ? remaining
          : _upstreamChunkBytes;
      final HttpClientResponse next;
      try {
        next = await _openUpstream(
          method: 'GET',
          targetUri: targetUri,
          range: _chunkRangeHeader(nextOffset, nextLength, playerEnd),
          ifRange: ifRange,
        );
      } on MediaPlaybackFailure catch (error) {
        _recordFailure(error);
        break;
      }
      if (next.statusCode != HttpStatus.partialContent &&
          next.statusCode != HttpStatus.ok) {
        await _drainQuietly(next);
        _recordFailure(
          MediaPlaybackFailure(
            code: 'HTTP_${next.statusCode}',
            message: 'HTTP ${next.statusCode}',
            kind: MediaPlaybackFailureKind.http,
          ),
        );
        break;
      }
      if (next.statusCode == HttpStatus.ok) break;
      current = StreamIterator<List<int>>(next);
    }

    try {
      await response.close();
    } catch (_) {}
  }

  Future<HttpClientResponse> _openUpstream({
    required String method,
    required Uri targetUri,
    String? range,
    String? ifRange,
  }) async {
    var currentUri = targetUri;
    for (var hop = 0; hop <= _maxRedirects; hop += 1) {
      if (_closed) {
        throw const MediaPlaybackFailure(
          code: 'CLOSED',
          message: 'Audio proxy closed',
          kind: MediaPlaybackFailureKind.network,
        );
      }
      final HttpClient client;
      try {
        client = await _clients.clientFor(currentUri);
      } catch (error) {
        throw MediaPlaybackFailure(
          code: 'NETWORK',
          message: error.toString(),
          kind: MediaPlaybackFailureKind.network,
        );
      }
      try {
        final req = await client
            .openUrl(method, currentUri)
            .timeout(connectTimeout);
        req.followRedirects = false;
        _applyUpstreamHeaders(
          req.headers,
          targetUri: currentUri,
          range: range,
          ifRange: ifRange,
        );
        final res = await req.close().timeout(connectTimeout);
        if (_isRedirectStatus(res.statusCode)) {
          final location = res.headers.value(HttpHeaders.locationHeader);
          await _drainQuietly(res);
          if (location == null ||
              location.trim().isEmpty ||
              hop == _maxRedirects) {
            throw MediaPlaybackFailure(
              code: 'HTTP_${res.statusCode}',
              message: 'Redirect failed (${res.statusCode})',
              kind: MediaPlaybackFailureKind.http,
            );
          }
          final nextUri = currentUri.resolve(location.trim());
          if (!_isAllowedTarget(nextUri)) {
            throw const MediaPlaybackFailure(
              code: 'REDIRECT_BLOCKED',
              message: 'Blocked redirect target',
              kind: MediaPlaybackFailureKind.http,
            );
          }
          currentUri = nextUri;
          continue;
        }
        return res;
      } on MediaPlaybackFailure {
        rethrow;
      } on TimeoutException catch (error) {
        throw MediaPlaybackFailure(
          code: 'TIMEOUT',
          message: error.toString(),
          kind: MediaPlaybackFailureKind.timeout,
        );
      } on HandshakeException catch (error) {
        throw MediaPlaybackFailure(
          code: 'TLS',
          message: error.toString(),
          kind: MediaPlaybackFailureKind.network,
        );
      } on TlsException catch (error) {
        throw MediaPlaybackFailure(
          code: 'TLS',
          message: error.toString(),
          kind: MediaPlaybackFailureKind.network,
        );
      } on SocketException catch (error) {
        throw MediaPlaybackFailure(
          code: 'NETWORK',
          message: error.toString(),
          kind: MediaPlaybackFailureKind.network,
        );
      } on HttpException catch (error) {
        throw MediaPlaybackFailure(
          code: 'NETWORK',
          message: error.toString(),
          kind: MediaPlaybackFailureKind.network,
        );
      } catch (error) {
        throw MediaPlaybackFailure(
          code: 'NETWORK',
          message: error.toString(),
          kind: MediaPlaybackFailureKind.network,
        );
      }
    }
    throw const MediaPlaybackFailure(
      code: 'TOO_MANY_REDIRECTS',
      message: 'Too many redirects',
      kind: MediaPlaybackFailureKind.http,
    );
  }

  /// 只处理单区间 `bytes=N-` / `bytes=N-M`；多区间或不合法时按无 Range 处理。
  ({int start, int? end})? _parseRangeHeader(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) return null;
    final match = RegExp(
      r'^bytes=(\d+)-(\d*)$',
      caseSensitive: false,
    ).firstMatch(value);
    if (match == null) return null;
    final start = int.tryParse(match.group(1) ?? '');
    if (start == null || start < 0) return null;
    final endText = match.group(2) ?? '';
    if (endText.isEmpty) return (start: start, end: null);
    final end = int.tryParse(endText);
    if (end == null || end < start) return null;
    return (start: start, end: end);
  }

  String _chunkRangeHeader(int start, int length, int? playerEnd) {
    var last = start + length - 1;
    if (playerEnd != null && playerEnd < last) last = playerEnd;
    return 'bytes=$start-$last';
  }

  int? _totalFromContentRange(String? raw) {
    final match = RegExp(
      r'bytes[ =]+\d+-\d+/(\d+)',
      caseSensitive: false,
    ).firstMatch(raw ?? '');
    return match == null ? null : int.tryParse(match.group(1) ?? '');
  }

  int _lastByteFor(int? playerEnd, int total) {
    if (playerEnd == null || playerEnd >= total) return total - 1;
    return playerEnd;
  }

  void _applyUpstreamHeaders(
    HttpHeaders out, {
    required Uri targetUri,
    String? range,
    String? ifRange,
  }) {
    final sameAuthority = _sharesRegistrableHost(
      _upstreamUri.host,
      targetUri.host,
    );
    source.headers.forEach((name, value) {
      final lower = name.trim().toLowerCase();
      if (lower.isEmpty || lower == 'host' || lower == 'range') return;
      if (!sameAuthority &&
          (lower == 'cookie' ||
              lower == 'authorization' ||
              lower == 'proxy-authorization')) {
        return;
      }
      out.set(name, value);
    });
    out.set(HttpHeaders.acceptEncodingHeader, 'identity');
    if (range != null && range.trim().isNotEmpty) {
      out.set(HttpHeaders.rangeHeader, range.trim());
    }
    if (ifRange != null && ifRange.trim().isNotEmpty) {
      out.set(HttpHeaders.ifRangeHeader, ifRange.trim());
    }
  }

  Future<Uint8List> _readBoundedBytes(
    HttpClientResponse response,
    int maxBytes,
  ) async {
    final builder = BytesBuilder(copy: false);
    final iterator = StreamIterator<List<int>>(response);
    try {
      while (await iterator.moveNext().timeout(readTimeout)) {
        final chunk = iterator.current;
        if (chunk.isEmpty) continue;
        builder.add(chunk);
        if (builder.length > maxBytes) {
          await _cancelIteratorQuietly(iterator);
          throw const MediaPlaybackFailure(
            code: 'PLAYLIST_TOO_LARGE',
            message: 'Playlist too large',
            kind: MediaPlaybackFailureKind.format,
          );
        }
      }
    } on MediaPlaybackFailure {
      rethrow;
    } on TimeoutException catch (error) {
      await _cancelIteratorQuietly(iterator);
      throw MediaPlaybackFailure(
        code: 'TIMEOUT',
        message: error.toString(),
        kind: MediaPlaybackFailureKind.timeout,
      );
    } on SocketException catch (error) {
      await _cancelIteratorQuietly(iterator);
      throw MediaPlaybackFailure(
        code: 'NETWORK',
        message: error.toString(),
        kind: MediaPlaybackFailureKind.network,
      );
    } on HttpException catch (error) {
      await _cancelIteratorQuietly(iterator);
      throw MediaPlaybackFailure(
        code: 'NETWORK',
        message: error.toString(),
        kind: MediaPlaybackFailureKind.network,
      );
    }
    return builder.takeBytes();
  }

  String _rewriteHlsManifest(String manifest, Uri playlistUri) {
    final lines = manifest.split(RegExp(r'\r?\n'));
    final output = <String>[];
    var expectVariantUri = false;
    for (final rawLine in lines) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) {
        output.add(rawLine);
        continue;
      }
      if (trimmed.startsWith('#')) {
        if (trimmed.startsWith('#EXT-X-STREAM-INF:')) {
          expectVariantUri = true;
          output.add(rawLine);
          continue;
        }
        if (trimmed.contains('URI="')) {
          final isPlaylistTag =
              trimmed.startsWith('#EXT-X-MEDIA:') ||
              trimmed.startsWith('#EXT-X-I-FRAME-STREAM-INF:');
          output.add(
            rawLine.replaceAllMapped(RegExp(r'URI="([^"]+)"'), (match) {
              final inner = match.group(1) ?? '';
              final proxied = _proxyHlsTarget(
                playlistUri,
                inner,
                playlist: isPlaylistTag,
              );
              return proxied == null ? match.group(0)! : 'URI="$proxied"';
            }),
          );
          continue;
        }
        output.add(rawLine);
        continue;
      }
      final proxied = _proxyHlsTarget(
        playlistUri,
        trimmed,
        playlist: expectVariantUri || _looksLikePlaylistPath(trimmed),
      );
      expectVariantUri = false;
      output.add(proxied ?? rawLine);
    }
    return output.join('\n');
  }

  String? _proxyHlsTarget(
    Uri base,
    String rawTarget, {
    required bool playlist,
  }) {
    final value = rawTarget.trim();
    if (value.isEmpty) return null;
    final Uri resolved;
    try {
      resolved = base.resolve(value);
    } catch (_) {
      return null;
    }
    if (!_isAllowedTarget(resolved) ||
        !_sharesRegistrableHost(_upstreamUri.host, resolved.host)) {
      return null;
    }
    final encoded = base64Url.encode(utf8.encode(resolved.toString()));
    final route = playlist ? 'sub.m3u8' : 'seg';
    return 'http://127.0.0.1:${_server.port}/$_token/$route?u=$encoded';
  }

  bool _isAllowedTarget(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'https' && scheme != 'http') return false;
    // 上游入口为 https 时禁止降级到明文 http。
    if (_upstreamUri.scheme.toLowerCase() == 'https' && scheme != 'https') {
      return false;
    }
    final host = uri.host.toLowerCase();
    if (host.isEmpty) return false;
    final isSelfHost =
        host == '127.0.0.1' || host == 'localhost' || host == '::1';
    if (isSelfHost && uri.port == _server.port) return false;
    // 只有上游本身就是本机调试/测试地址时才允许指向其它本机端口。
    if (isSelfHost && !_isLoopbackHost(_upstreamUri.host.toLowerCase())) {
      return false;
    }
    return true;
  }

  static bool _isLoopbackHost(String host) =>
      host == '127.0.0.1' || host == 'localhost' || host == '::1';

  static Uri? _decodeTargetUri(String? encoded) {
    if (encoded == null || encoded.trim().isEmpty) return null;
    try {
      final normalized = base64Url.normalize(encoded.trim());
      final text = utf8.decode(base64Url.decode(normalized));
      return Uri.tryParse(text);
    } catch (_) {
      return null;
    }
  }
}

void _copyMediaResponseHeaders(HttpHeaders from, HttpHeaders to) {
  const passthrough = <String>[
    HttpHeaders.contentTypeHeader,
    HttpHeaders.contentLengthHeader,
    HttpHeaders.contentRangeHeader,
    HttpHeaders.acceptRangesHeader,
    HttpHeaders.etagHeader,
    HttpHeaders.lastModifiedHeader,
  ];
  for (final header in passthrough) {
    final value = from.value(header);
    if (value != null && value.trim().isNotEmpty) {
      to.set(header, value);
    }
  }
}

bool _isRedirectStatus(int status) =>
    status == HttpStatus.movedPermanently ||
    status == HttpStatus.found ||
    status == HttpStatus.seeOther ||
    status == HttpStatus.temporaryRedirect ||
    status == HttpStatus.permanentRedirect;

bool _isHlsUrl(Uri uri) {
  final path = uri.path.toLowerCase();
  final fragment = uri.fragment.toLowerCase();
  return path.endsWith('.m3u8') ||
      fragment.endsWith('.m3u8') ||
      path.contains('hls_playlist') ||
      path.contains('hls_variant');
}

bool _looksLikePlaylistPath(String raw) {
  final uri = Uri.tryParse(raw);
  if (uri == null) return raw.toLowerCase().endsWith('.m3u8');
  final path = uri.path.toLowerCase();
  return path.endsWith('.m3u8') ||
      path.contains('hls_playlist') ||
      path.contains('hls_variant');
}

String _safeProgressiveExtension(String path) {
  final lower = path.toLowerCase();
  const allowed = <String>[
    '.mp3',
    '.m4a',
    '.aac',
    '.flac',
    '.ogg',
    '.opus',
    '.wav',
    '.webm',
    '.mp4',
    '.m4s',
  ];
  for (final ext in allowed) {
    if (lower.endsWith(ext)) return ext;
  }
  return '';
}

bool _isErrorPayloadContentType(String contentType) {
  if (contentType.isEmpty) return false;
  return contentType.startsWith('text/html') ||
      contentType.startsWith('application/json') ||
      contentType.startsWith('application/vnd.yt-ump') ||
      contentType.startsWith('application/xml') ||
      contentType.startsWith('text/xml');
}

bool _hlsHasProtectedKey(String manifest) {
  for (final raw in manifest.split(RegExp(r'\r?\n'))) {
    final line = raw.trim();
    if (!line.startsWith('#EXT-X-KEY:') &&
        !line.startsWith('#EXT-X-SESSION-KEY:')) {
      continue;
    }
    final match = RegExp(
      r'METHOD=([A-Z0-9-]+)',
      caseSensitive: false,
    ).firstMatch(line);
    final method = (match?.group(1) ?? '').trim().toUpperCase();
    if (method.isNotEmpty && method != 'NONE' && method != 'AES-128') {
      return true;
    }
  }
  return false;
}

bool _sharesRegistrableHost(String a, String b) {
  final left = a.toLowerCase().trim();
  final right = b.toLowerCase().trim();
  if (left == right) return true;
  final leftParts = left.split('.');
  final rightParts = right.split('.');
  if (leftParts.length < 2 || rightParts.length < 2) return false;
  final leftRoot =
      '${leftParts[leftParts.length - 2]}.${leftParts[leftParts.length - 1]}';
  final rightRoot =
      '${rightParts[rightParts.length - 2]}.${rightParts[rightParts.length - 1]}';
  return leftRoot == rightRoot;
}

int _httpStatusForFailure(MediaPlaybackFailure failure) =>
    switch (failure.kind) {
      MediaPlaybackFailureKind.timeout => HttpStatus.gatewayTimeout,
      MediaPlaybackFailureKind.protectedContent => HttpStatus.forbidden,
      MediaPlaybackFailureKind.http => HttpStatus.forbidden,
      MediaPlaybackFailureKind.format => HttpStatus.badGateway,
      MediaPlaybackFailureKind.network => HttpStatus.badGateway,
      MediaPlaybackFailureKind.unknown => HttpStatus.badGateway,
    };

String _generateToken() {
  Random random;
  try {
    random = Random.secure();
  } catch (_) {
    random = Random();
  }
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  final buffer = StringBuffer();
  for (final byte in bytes) {
    buffer.write(byte.toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}

Future<void> _drainQuietly(HttpClientResponse response) async {
  try {
    await response.drain<void>();
  } catch (_) {}
}

Future<void> _cancelIteratorQuietly(StreamIterator<List<int>> iterator) async {
  try {
    await iterator.cancel();
  } catch (_) {}
}

Future<void> _closeQuietly(HttpResponse response, int statusCode) async {
  try {
    response.statusCode = statusCode;
  } catch (_) {}
  try {
    await response.close();
  } catch (_) {}
}
