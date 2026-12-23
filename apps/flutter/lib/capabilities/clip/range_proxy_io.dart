import 'dart:async';
import 'dart:io';
import 'dart:math';

import '../../core/media/cancel.dart';
import '../network/system_proxy.dart';
import 'clip_types.dart';

/// 设备本地回环 Range 代理：只监听 127.0.0.1，使用一次性路径令牌，
/// 把 ffmpeg / AVFoundation 的 Range 请求按需转发到计划里已有的媒体地址。
///
/// 它不接收外部连接，也不允许任意 URL；没有日志输出，避免泄露签名直链。
class IoClipRangeProxy implements ClipRangeProxy {
  const IoClipRangeProxy({this.blockSize = 256 * 1024, this.proxyResolver});

  /// 单次向上游请求的最大字节数，避免 ffmpeg 的开放式 Range 把剩余文件一次拉完。
  final int blockSize;

  /// 测试注入的系统代理决定；为空时读取 Android 系统代理设置。
  final SystemProxyResolver? proxyResolver;

  @override
  bool get supported => true;

  @override
  Future<ClipProxySession> open({
    required ClipSource source,
    required CancelToken cancel,
    required void Function(int bytes) onBytes,
  }) async {
    cancel.throwIfCanceled();
    final urls = <Uri>[];
    for (final raw in [source.url, ...source.backupUrls]) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      final uri = Uri.tryParse(trimmed);
      if (uri == null ||
          (!uri.isScheme('http') && !uri.isScheme('https')) ||
          uri.host.isEmpty) {
        continue;
      }
      if (!urls.any((item) => item.toString() == uri.toString())) {
        urls.add(uri);
      }
    }
    if (urls.isEmpty) {
      throw const ClipProxyUnsupported('媒体地址不支持分段读取');
    }

    final clients = SystemHttpClients(
      resolver: proxyResolver ?? const PlatformSystemProxyResolver(),
      connectionTimeout: const Duration(seconds: 10),
    );
    _Probe? probe;
    Object? lastError;
    try {
      for (final uri in urls) {
        cancel.throwIfCanceled();
        try {
          final client = await clients.clientFor(uri);
          final result = await _withCancel(
            _probe(client, uri, source.headers),
            cancel,
          );
          if (result.supported) {
            probe = result;
            break;
          }
          lastError = const ClipProxyUnsupported('服务器不支持分段读取');
        } on CanceledException {
          rethrow;
        } catch (error) {
          lastError = error;
        }
      }
    } on CanceledException {
      clients.close();
      rethrow;
    }
    if (probe == null) {
      clients.close();
      if (lastError is ClipProxyUnsupported) throw lastError;
      throw ClipProxyFailure('RANGE_FAILED', '无法连接媒体地址：$lastError');
    }

    HttpServer? server;
    try {
      final bound = await _withCancel(
        HttpServer.bind(InternetAddress.loopbackIPv4, 0),
        cancel,
      );
      server = bound;
      final random = Random.secure();
      final token = List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      final safeExt = _safeExtension(source.fileName, probe.uri);
      final path = '/clip/$token/input.$safeExt';
      final client = await clients.clientFor(probe.uri);
      final session = _IoProxySession(
        client: client,
        closeClients: clients.close,
        server: bound,
        path: path,
        upstream: probe.uri,
        headers: Map.of(source.headers),
        total: probe.total,
        contentType: probe.contentType,
        blockSize: blockSize,
        cancel: cancel,
        onBytes: onBytes,
      );
      await session.start();
      return ClipProxySession(
        url: Uri.parse('http://127.0.0.1:${bound.port}$path'),
        totalBytes: probe.total,
        close: session.close,
      );
    } on CanceledException {
      clients.close();
      await server?.close(force: true);
      rethrow;
    } catch (error) {
      clients.close();
      await server?.close(force: true);
      if (error is ClipProxyFailure || error is ClipProxyUnsupported) rethrow;
      throw ClipProxyFailure('RANGE_FAILED', '分段读取准备失败：$error');
    }
  }

  static String _safeExtension(String fileName, Uri uri) {
    String fromPath(String value) {
      final dot = value.lastIndexOf('.');
      if (dot < 0 || dot == value.length - 1) return '';
      final ext = value.substring(dot + 1).toLowerCase();
      return RegExp(r'^[a-z0-9]{1,8}$').hasMatch(ext) ? ext : '';
    }

    final fromName = fromPath(fileName.trim());
    if (fromName.isNotEmpty) return fromName;
    final fromUri = fromPath(
      uri.pathSegments.isEmpty ? '' : uri.pathSegments.last,
    );
    if (fromUri.isNotEmpty) return fromUri;
    return 'mp4';
  }

  static Future<_Probe> _probe(
    HttpClient client,
    Uri uri,
    Map<String, String> headers,
  ) async {
    final request = await client
        .getUrl(uri)
        .timeout(const Duration(seconds: 10));
    headers.forEach(request.headers.set);
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-0');
    final response = await request.close().timeout(const Duration(seconds: 10));
    try {
      if (response.statusCode == HttpStatus.partialContent) {
        final total = _totalFromContentRange(
          response.headers.value(HttpHeaders.contentRangeHeader),
        );
        if (total == null || total <= 0) {
          throw const ClipProxyUnsupported('服务器没有返回文件大小');
        }
        return _Probe(
          uri: uri,
          total: total,
          contentType: response.headers.value(HttpHeaders.contentTypeHeader),
          supported: true,
        );
      }
      if (response.statusCode == HttpStatus.ok) {
        return _Probe(
          uri: uri,
          total: response.contentLength > 0 ? response.contentLength : 0,
          contentType: response.headers.value(HttpHeaders.contentTypeHeader),
          supported: false,
        );
      }
      throw ClipProxyFailure(
        'HTTP_${response.statusCode}',
        '服务器返回 ${response.statusCode}',
      );
    } finally {
      await _discard(response);
    }
  }

  static Future<void> _discard(HttpClientResponse response) async {
    try {
      final subscription = response.listen(null, onError: (_) {});
      await subscription.cancel();
    } catch (_) {
      // 忽略关闭探测响应时的异常
    }
  }

  static int? _totalFromContentRange(String? value) {
    if (value == null) return null;
    final match = RegExp(
      r'^bytes\s+\d+-\d+/(\d+|\*)$',
      caseSensitive: false,
    ).firstMatch(value.trim());
    if (match == null) return null;
    return int.tryParse(match.group(1) ?? '');
  }

  static Future<T> _withCancel<T>(Future<T> future, CancelToken cancel) {
    final completer = Completer<T>();
    cancel.whenStopped.then((_) {
      if (!completer.isCompleted) {
        completer.completeError(CanceledException(paused: cancel.isPaused));
      }
    });
    future.then(
      (value) {
        if (!completer.isCompleted) completer.complete(value);
      },
      onError: (Object error, StackTrace stack) {
        if (!completer.isCompleted) completer.completeError(error, stack);
      },
    );
    return completer.future;
  }
}

class _Probe {
  const _Probe({
    required this.uri,
    required this.total,
    required this.supported,
    this.contentType,
  });

  final Uri uri;
  final int total;
  final bool supported;
  final String? contentType;
}

class _IoProxySession {
  _IoProxySession({
    required this.client,
    required this.closeClients,
    required this.server,
    required this.path,
    required this.upstream,
    required this.headers,
    required this.total,
    required this.contentType,
    required this.blockSize,
    required this.cancel,
    required this.onBytes,
  });

  final HttpClient client;
  final void Function() closeClients;
  final HttpServer server;
  final String path;
  final Uri upstream;
  final Map<String, String> headers;
  final int total;
  final String? contentType;
  final int blockSize;
  final CancelToken cancel;
  final void Function(int bytes) onBytes;

  StreamSubscription<HttpRequest>? _subscription;
  bool _closed = false;
  int _forwarded = 0;

  Future<void> start() async {
    _subscription = server.listen((request) {
      unawaited(_handle(request));
    }, onError: (_) {});
    cancel.whenStopped.then((_) {
      unawaited(close());
    });
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) {
      await subscription.cancel().catchError((_) {});
    }
    await server.close(force: true).catchError((_) {});
    closeClients();
  }

  Future<void> _handle(HttpRequest request) async {
    if (_closed) {
      await _plainError(request, HttpStatus.serviceUnavailable, '已关闭');
      return;
    }
    if (request.uri.path != path) {
      await _plainError(request, HttpStatus.notFound, '未找到');
      return;
    }
    if (request.method != 'GET' && request.method != 'HEAD') {
      await _plainError(request, HttpStatus.methodNotAllowed, '方法不支持');
      return;
    }
    final parsed = _parseRange(
      request.headers.value(HttpHeaders.rangeHeader),
      total,
    );
    if (parsed == null) {
      request.response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
      request.response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes */$total',
      );
      await request.response.close();
      return;
    }
    final range = parsed;
    try {
      final response = request.response;
      response.statusCode = range.partial
          ? HttpStatus.partialContent
          : HttpStatus.ok;
      response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      final mime = contentType;
      if (mime != null && mime.isNotEmpty) {
        response.headers.set(HttpHeaders.contentTypeHeader, mime);
      }
      response.contentLength = range.end - range.start + 1;
      if (range.partial) {
        response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes ${range.start}-${range.end}/$total',
        );
      }
      if (request.method == 'HEAD') {
        await response.close();
        return;
      }
      response.bufferOutput = false;
      await _pumpRange(response, range.start, range.end);
      await response.close();
    } catch (_) {
      if (!_closed && !cancel.isStopped) {
        try {
          await _plainError(request, HttpStatus.badGateway, '媒体读取失败');
        } catch (_) {
          // 响应头可能已经发出，直接关闭连接
        }
      }
    }
  }

  Future<void> _pumpRange(HttpResponse response, int start, int end) async {
    var position = start;
    while (position <= end && !_closed && !cancel.isStopped) {
      final chunkEnd = min(end, position + blockSize - 1);
      final expected = chunkEnd - position + 1;
      final upstreamResponse = await _openRange(position, chunkEnd);
      var received = 0;
      var completed = false;
      try {
        await for (final chunk in upstreamResponse) {
          if (_closed || cancel.isStopped) break;
          if (chunk.length > expected - received) {
            throw StateError('媒体服务器返回的数据超出请求范围');
          }
          received += chunk.length;
          _forwarded += chunk.length;
          onBytes(_forwarded);
          response.add(chunk);
          await response.flush();
        }
        completed = received == expected;
      } finally {
        // 完整读完时把连接还给 HttpClient 复用；提前断开时才销毁上游连接。
        if (!completed) {
          try {
            final socket = await upstreamResponse.detachSocket();
            socket.destroy();
          } catch (_) {
            // 响应已正常结束或被取消
          }
        }
      }
      if (!completed) {
        if (_closed || cancel.isStopped) return;
        throw StateError('媒体数据未接收完整');
      }
      position = chunkEnd + 1;
    }
  }

  Future<HttpClientResponse> _openRange(int start, int end) async {
    final request = await client.getUrl(upstream);
    headers.forEach(request.headers.set);
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    request.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-$end');
    request.followRedirects = true;
    request.maxRedirects = 5;
    final response = await request.close().timeout(const Duration(seconds: 15));
    if (response.statusCode != HttpStatus.partialContent) {
      try {
        await response.listen(null).cancel();
      } catch (_) {}
      throw StateError('媒体服务器不再支持分段读取');
    }
    final contentRange = response.headers.value(HttpHeaders.contentRangeHeader);
    final match = RegExp(
      r'^bytes\s+(\d+)-(\d+)/(\d+|\*)$',
      caseSensitive: false,
    ).firstMatch(contentRange?.trim() ?? '');
    final returnedStart = int.tryParse(match?.group(1) ?? '');
    final returnedEnd = int.tryParse(match?.group(2) ?? '');
    if (match == null || returnedStart != start || returnedEnd != end) {
      try {
        await response.listen(null).cancel();
      } catch (_) {}
      throw StateError('媒体服务器返回的分段范围不匹配');
    }
    return response;
  }

  Future<void> _plainError(
    HttpRequest request,
    int status,
    String message,
  ) async {
    try {
      request.response.statusCode = status;
      request.response.headers.contentType = ContentType.text;
      request.response.write(message);
      await request.response.close();
    } catch (_) {
      // 请求已断开
    }
  }
}

class _Range {
  const _Range({required this.start, required this.end, required this.partial});

  final int start;
  final int end;
  final bool partial;
}

_Range? _parseRange(String? value, int total) {
  if (total <= 0) return null;
  if (value == null || value.trim().isEmpty) {
    return _Range(start: 0, end: total - 1, partial: false);
  }
  final match = RegExp(
    r'^bytes=(\d+)-(\d*)$',
    caseSensitive: false,
  ).firstMatch(value.trim());
  if (match == null) return null;
  final start = int.tryParse(match.group(1) ?? '');
  if (start == null || start < 0 || start >= total) return null;
  final rawEnd = match.group(2) ?? '';
  final end = rawEnd.isEmpty
      ? total - 1
      : min(int.tryParse(rawEnd) ?? -1, total - 1);
  if (end < start) return null;
  return _Range(start: start, end: end, partial: true);
}

ClipRangeProxy createClipRangeProxy() => const IoClipRangeProxy();
