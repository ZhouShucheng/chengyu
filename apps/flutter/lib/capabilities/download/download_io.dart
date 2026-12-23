import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import '../network/system_proxy.dart';
import 'download_types.dart';

/// 原生平台下载：分块 + 断点续传，只做字节复制。
class IoDownloader implements Downloader {
  const IoDownloader({
    this.connectionTimeout = const Duration(seconds: 8),
    this.probeTimeout = const Duration(seconds: 10),
    this.chunkTimeout = const Duration(seconds: 30),
    this.hedgeDelay = const Duration(milliseconds: 300),
    this.proxyResolver,
  });

  /// 测试注入的系统代理决定；为空时读取 Android 系统代理设置。
  final SystemProxyResolver? proxyResolver;

  /// 连接 / TLS 握手超时；超时后其它候选地址已经并发探测。
  final Duration connectionTimeout;

  /// 单个候选地址探测（Range: bytes=0-0）拿到响应头的超时。
  final Duration probeTimeout;

  /// 单个分块请求拿到响应头的超时。
  final Duration chunkTimeout;

  /// 主地址迟迟没有响应时，间隔多久开始探测下一个候选地址。
  final Duration hedgeDelay;

  @override
  Future<DownloadResult> download(
    DownloadRequest request, {
    DownloadProgress? onProgress,
    CancelToken? cancel,
  }) async {
    final pending = <String>[];
    for (final url in [request.url, ...request.backupUrls]) {
      if (url.isNotEmpty && !pending.contains(url)) pending.add(url);
    }
    if (pending.isEmpty) {
      throw const DownloadFailure('DOWNLOAD_FAILED', '没有可用下载地址');
    }

    Object? lastError;
    while (pending.isNotEmpty) {
      cancel?.throwIfCanceled();
      _ProbedUrl probed;
      try {
        probed = await _probeFastest(pending, request.headers, cancel);
      } on CanceledException catch (error) {
        throw DownloadCanceled(paused: error.paused);
      } on DownloadCanceled {
        rethrow;
      } catch (error) {
        lastError = error;
        break;
      }
      pending.remove(probed.url);
      try {
        cancel?.throwIfCanceled();
        return await _downloadFrom(
          probed,
          request,
          onProgress: onProgress,
          cancel: cancel,
        );
      } on DownloadCanceled {
        // 暂停 / 取消必须原样传出，不能被当成网络失败去清理断点或切换备用地址
        rethrow;
      } on CanceledException catch (error) {
        throw DownloadCanceled(paused: error.paused);
      } on DownloadFailure catch (error) {
        lastError = error;
      } catch (error) {
        // 网络 / TLS / 连接中断等异常也要尝试下一个备用地址，
        // 不能让主 CDN 节点不可达直接中断整个下载。
        lastError = DownloadFailure('DOWNLOAD_FAILED', '下载失败：$error');
      } finally {
        probed.client.close(force: true);
      }
      if (pending.isNotEmpty) {
        try {
          await cleanup(request.targetPath);
        } catch (_) {
          // 清理失败不阻止尝试备用地址
        }
      }
    }
    throw lastError is DownloadFailure
        ? lastError
        : DownloadFailure('DOWNLOAD_FAILED', '下载失败：$lastError');
  }

  /// 并发 / 错峰探测候选地址，选最先成功的那个，避免一个卡死的 CDN 节点
  /// 让整个下载等满连接超时。主地址在 [hedgeDelay] 内成功时不会碰备用地址。
  Future<_ProbedUrl> _probeFastest(
    List<String> urls,
    Map<String, String> headers,
    CancelToken? cancel,
  ) {
    cancel?.throwIfCanceled();
    final completer = Completer<_ProbedUrl>();
    final clients = <HttpClient>[];
    Timer? hedgeTimer;
    var next = 0;
    var pending = 0;
    var settled = false;
    Object? lastError;
    StackTrace? lastStack;

    void settleError(Object error, StackTrace stack) {
      if (settled) return;
      settled = true;
      hedgeTimer?.cancel();
      for (final client in clients) {
        client.close(force: true);
      }
      completer.completeError(error, stack);
    }

    late void Function(int index) start;
    late void Function(Object error, StackTrace stack) fail;

    start = (int index) {
      if (settled || index >= urls.length) return;
      next = index + 1;
      pending += 1;
      final url = urls[index];
      createSystemHttpClient(
        Uri.parse(url),
        resolver: proxyResolver ?? const PlatformSystemProxyResolver(),
        connectionTimeout: connectionTimeout,
      ).then<void>(
        (client) {
          if (settled) {
            client.close(force: true);
            return;
          }
          clients.add(client);
          _probe(client, url, headers).then<void>(
            (probe) {
              if (settled) {
                client.close(force: true);
                return;
              }
              if (probe.total == null || probe.total! <= 0) {
                client.close(force: true);
                fail(
                  const DownloadFailure('DOWNLOAD_FAILED', '服务器没有返回文件大小'),
                  StackTrace.current,
                );
                return;
              }
              settled = true;
              hedgeTimer?.cancel();
              for (final other in clients) {
                if (!identical(other, client)) other.close(force: true);
              }
              completer.complete(
                _ProbedUrl(url: url, probe: probe, client: client),
              );
            },
            onError: (Object error, StackTrace stack) {
              client.close(force: true);
              fail(error, stack);
            },
          );
        },
        onError: (Object error, StackTrace stack) {
          fail(error, stack);
        },
      );
      hedgeTimer?.cancel();
      if (next < urls.length && !settled) {
        hedgeTimer = Timer(hedgeDelay, () {
          if (!settled) start(next);
        });
      }
    };

    fail = (Object error, StackTrace stack) {
      if (settled) return;
      pending -= 1;
      lastError = error;
      lastStack = stack;
      if (next < urls.length) {
        // 已经明确失败就不用等待 hedgeDelay，立即尝试下一个候选地址。
        hedgeTimer?.cancel();
        start(next);
      } else if (pending == 0) {
        settleError(
          lastError ?? const DownloadFailure('DOWNLOAD_FAILED', '下载失败'),
          lastStack ?? stack,
        );
      }
    };

    if (cancel != null) {
      unawaited(
        cancel.whenStopped.then((_) {
          if (settled) return;
          settled = true;
          hedgeTimer?.cancel();
          for (final client in clients) {
            client.close(force: true);
          }
          completer.completeError(CanceledException(paused: cancel.isPaused));
        }),
      );
    }

    start(0);
    return completer.future;
  }

  Future<_Probe> _probe(
    HttpClient client,
    String url,
    Map<String, String> headers,
  ) async {
    final request = await client.getUrl(Uri.parse(url));
    headers.forEach(request.headers.set);
    request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-0');
    final response = await request.close().timeout(
      probeTimeout,
      onTimeout: () {
        request.abort();
        throw TimeoutException('下载探测超时', probeTimeout);
      },
    );
    if (response.statusCode != HttpStatus.ok &&
        response.statusCode != HttpStatus.partialContent) {
      final failure = _httpFailure(response.statusCode);
      await _discardResponse(response);
      throw failure;
    }
    final typeFailure = _contentTypeFailure(response);
    if (typeFailure != null) {
      await _discardResponse(response);
      throw typeFailure;
    }

    final range = response.headers.value(HttpHeaders.contentRangeHeader);
    final total = _totalFromContentRange(range) ?? response.contentLength;
    final supportsRanges =
        response.statusCode == HttpStatus.partialContent ||
        (response.headers.value(HttpHeaders.acceptRangesHeader) ?? '')
            .toLowerCase()
            .contains('bytes');

    // 丢弃探测响应体（最多 1 字节；有些 CDN 会忽略 Range）
    await _discardResponse(response);
    return _Probe(total: total, supportsRanges: supportsRanges);
  }

  Future<DownloadResult> _downloadFrom(
    _ProbedUrl probed,
    DownloadRequest request, {
    DownloadProgress? onProgress,
    CancelToken? cancel,
  }) async {
    final target = File(request.targetPath);
    await target.parent.create(recursive: true);

    final client = probed.client;
    final url = probed.url;
    final probe = probed.probe;
    final total = probe.total!;

    final parts = probe.supportsRanges && request.connections > 1
        ? math.min(
            request.connections,
            math.max(1, (total / request.chunkMinBytes).ceil()),
          )
        : 1;

    if (parts > 1) {
      try {
        await _downloadChunks(
          client,
          url,
          request,
          total,
          parts,
          onProgress: onProgress,
          cancel: cancel,
        );
      } on RangeUnavailable {
        try {
          await Directory('${request.targetPath}.parts')
              .delete(recursive: true);
        } catch (_) {
          // 清理失败不阻止单流回退
        }
        await _downloadSingle(
          client,
          url,
          request,
          total,
          supportsRanges: false,
          onProgress: onProgress,
          cancel: cancel,
        );
      }
    } else {
      await _downloadSingle(
        client,
        url,
        request,
        total,
        supportsRanges: probe.supportsRanges,
        onProgress: onProgress,
        cancel: cancel,
      );
    }

    // expectedSize 可能来自平台估算（例如 B 站 DASH 按时长 × 码率推算），
    // 实际大小以探测响应头 / 下载完整性校验为准，不能要求两者严格相等。
    final actual = await target.length();
    return DownloadResult(path: target.path, bytes: actual);
  }

  Future<void> _downloadChunks(
    HttpClient client,
    String url,
    DownloadRequest request,
    int total,
    int parts, {
    DownloadProgress? onProgress,
    CancelToken? cancel,
  }) async {
    final dir = Directory('${request.targetPath}.parts');
    final meta = File('${dir.path}/meta.json');
    final partSize = (total / parts).ceil();

    if (await dir.exists()) {
      final previous = await _readMeta(meta);
      if (previous == null ||
          previous['total'] != total ||
          previous['parts'] != parts) {
        await dir.delete(recursive: true);
      }
    }
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    await meta.writeAsString(jsonEncode({'total': total, 'parts': parts}));

    final received = List<int>.filled(parts, 0);
    for (var i = 0; i < parts; i += 1) {
      final file = File('${dir.path}/part-$i.bin');
      final start = i * partSize;
      final end = math.min(total - 1, start + partSize - 1);
      final expected = end - start + 1;
      if (await file.exists() && await file.length() == expected) {
        received[i] = expected;
        continue;
      }
      // 上次暂停时写了一半的分块：保留 .tmp，恢复时从它的末尾继续。
      final tmp = File('${file.path}.tmp');
      if (await tmp.exists()) {
        final length = await tmp.length();
        received[i] = length <= expected ? length : 0;
        if (length > expected) await tmp.delete();
      }
    }
    _report(onProgress, received, total);

    Future<void> run(int index) async {
      final start = index * partSize;
      final end = math.min(total - 1, start + partSize - 1);
      final expected = end - start + 1;
      final file = File('${dir.path}/part-$index.bin');
      final tmp = File('${file.path}.tmp');

      Object? lastError;
      for (var attempt = 0; attempt <= 2; attempt += 1) {
        try {
          cancel?.throwIfCanceled();
          if (await file.exists() && await file.length() == expected) {
            received[index] = expected;
            _report(onProgress, received, total);
            return;
          }
          var offset = 0;
          if (await tmp.exists()) offset = await tmp.length();
          if (offset > expected) {
            await tmp.delete();
            offset = 0;
          }
          if (offset == expected) {
            await tmp.rename(file.path);
            received[index] = expected;
            _report(onProgress, received, total);
            return;
          }
          received[index] = offset;

          final request2 = await client.getUrl(Uri.parse(url));
          request.headers.forEach(request2.headers.set);
          request2.headers.set(
            HttpHeaders.rangeHeader,
            'bytes=${start + offset}-$end',
          );
          final response = await request2.close().timeout(
            chunkTimeout,
            onTimeout: () {
              request2.abort();
              throw TimeoutException('分块请求超时', chunkTimeout);
            },
          );
          if (response.statusCode == HttpStatus.ok) {
            await _discardResponse(response);
            throw RangeUnavailable();
          }
          if (response.statusCode != HttpStatus.partialContent) {
            final failure = _httpFailure(response.statusCode);
            await _discardResponse(response);
            throw failure;
          }
          final typeFailure = _contentTypeFailure(response);
          if (typeFailure != null) {
            await _discardResponse(response);
            throw typeFailure;
          }
          final contentRange = response.headers.value(
            HttpHeaders.contentRangeHeader,
          );
          final parsedRange = _parseContentRange(contentRange);
          if (parsedRange == null ||
              parsedRange.start != start + offset ||
              parsedRange.total != total) {
            await _discardResponse(response);
            throw const DownloadFailure('DOWNLOAD_FAILED', '服务器返回的分块范围与请求不符');
          }

          final sink = tmp.openWrite(
            mode: offset > 0 ? FileMode.append : FileMode.write,
          );
          var written = offset;
          try {
            await _pumpResponse(
              response: response,
              request: request2,
              timeout: chunkTimeout,
              cancel: cancel,
              onChunk: (chunk) {
                if (written + chunk.length > expected) {
                  throw const DownloadFailure(
                    'DOWNLOAD_FAILED',
                    '分块响应长度超出请求范围',
                  );
                }
                sink.add(chunk);
                written += chunk.length;
                received[index] = written;
                _report(onProgress, received, total);
              },
            );
          } finally {
            await sink.close();
          }
          if (written != expected) {
            throw DownloadFailure(
              'DOWNLOAD_FAILED',
              '分块不完整：期望 $expected 字节，实际 $written 字节',
            );
          }
          await tmp.rename(file.path);
          return;
        } catch (error) {
          lastError = error;
          if (error is CanceledException) {
            throw DownloadCanceled(paused: error.paused);
          }
          if (error is RangeUnavailable) rethrow;
          if (attempt < 2) {
            await Future<void>.delayed(
              Duration(milliseconds: 300 * (attempt + 1)),
            );
          }
        }
      }
      throw lastError is DownloadFailure
          ? lastError
          : DownloadFailure('DOWNLOAD_FAILED', '分块下载失败：$lastError');
    }

    await Future.wait(List<Future<void>>.generate(parts, run));

    final output = File('${request.targetPath}.tmp');
    final sink = output.openWrite();
    for (var i = 0; i < parts; i += 1) {
      await sink.addStream(File('${dir.path}/part-$i.bin').openRead());
    }
    await sink.close();
    await output.rename(request.targetPath);
    await dir.delete(recursive: true);
  }

  Future<void> _downloadSingle(
    HttpClient client,
    String url,
    DownloadRequest request,
    int total, {
    required bool supportsRanges,
    DownloadProgress? onProgress,
    CancelToken? cancel,
  }) async {
    final part = File('${request.targetPath}.part');
    var start = await part.exists() ? await part.length() : 0;
    if (start >= total) start = 0;
    if (start > 0 && !supportsRanges) start = 0;
    if (start > 0) onProgress?.call(start, total);

    for (var attempt = 0; attempt < 2; attempt += 1) {
      cancel?.throwIfCanceled();
      if (attempt > 0) start = 0;
      final httpRequest = await client.getUrl(Uri.parse(url));
      request.headers.forEach(httpRequest.headers.set);
      if (start > 0) {
        httpRequest.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-');
      }
      final response = await httpRequest.close().timeout(
        chunkTimeout,
        onTimeout: () {
          httpRequest.abort();
          throw TimeoutException('下载请求超时', chunkTimeout);
        },
      );
      if (response.statusCode != HttpStatus.ok &&
          response.statusCode != HttpStatus.partialContent) {
        final failure = _httpFailure(response.statusCode);
        await _discardResponse(response);
        throw failure;
      }
      final typeFailure = _contentTypeFailure(response);
      if (typeFailure != null) {
        await _discardResponse(response);
        throw typeFailure;
      }

      var actualStart = 0;
      if (response.statusCode == HttpStatus.partialContent) {
        final parsed = _parseContentRange(
          response.headers.value(HttpHeaders.contentRangeHeader),
        );
        if (parsed == null || parsed.total != total || parsed.start != start) {
          await _discardResponse(response);
          if (start > 0 && attempt == 0) continue;
          throw const DownloadFailure('DOWNLOAD_FAILED', '服务器返回的分段范围与请求不符');
        }
        actualStart = parsed.start;
      }
      final append = actualStart > 0;
      start = actualStart;

      final sink = part.openWrite(
        mode: append ? FileMode.append : FileMode.write,
      );
      var written = start;
      try {
        await _pumpResponse(
          response: response,
          request: httpRequest,
          timeout: chunkTimeout,
          cancel: cancel,
          onChunk: (chunk) {
            if (written + chunk.length > total) {
              throw const DownloadFailure('DOWNLOAD_FAILED', '下载内容超过文件大小');
            }
            sink.add(chunk);
            written += chunk.length;
            onProgress?.call(written, total);
          },
        );
      } finally {
        await sink.close();
      }

      if (written != total) {
        throw DownloadFailure(
          'DOWNLOAD_FAILED',
          '下载不完整：期望 $total 字节，实际 $written 字节',
        );
      }
      await part.rename(request.targetPath);
      return;
    }
    throw const DownloadFailure('DOWNLOAD_FAILED', '下载失败');
  }

  @override
  Future<void> cleanup(String targetPath) async {
    final part = File('$targetPath.part');
    if (await part.exists()) await part.delete();
    final dir = Directory('$targetPath.parts');
    if (await dir.exists()) await dir.delete(recursive: true);
    final tmp = File('$targetPath.tmp');
    if (await tmp.exists()) await tmp.delete();
  }
}

DownloadFailure _httpFailure(int status) {
  if (status == 401 || status == 403 || status == 404 || status == 410) {
    return const DownloadFailure('URL_EXPIRED', '下载链接已过期，请重新解析');
  }
  if (status == 429) {
    return const DownloadFailure('RATE_LIMITED', '平台暂时限流，请稍后重试');
  }
  return DownloadFailure('DOWNLOAD_FAILED', '下载失败：服务返回 $status');
}

DownloadFailure? _contentTypeFailure(HttpClientResponse response) {
  final type = response.headers.contentType?.mimeType.toLowerCase() ?? '';
  if (type == 'text/html' ||
      type == 'application/xhtml+xml' ||
      type == 'application/json' ||
      type == 'application/xml' ||
      type == 'text/css' ||
      type == 'application/javascript') {
    return const DownloadFailure('URL_EXPIRED', '下载地址返回的不是媒体文件，请重新解析');
  }
  return null;
}

Future<void> _discardResponse(HttpClientResponse response) async {
  try {
    await response.listen(null).cancel();
  } catch (_) {
    // 丢弃失败不影响主流程
  }
}

({int start, int end, int total})? _parseContentRange(String? value) {
  if (value == null) return null;
  final match = RegExp(
    r'^bytes\s+(\d+)-(\d+)/(\d+)$',
    caseSensitive: false,
  ).firstMatch(value.trim());
  if (match == null) return null;
  final start = int.tryParse(match.group(1)!);
  final end = int.tryParse(match.group(2)!);
  final total = int.tryParse(match.group(3)!);
  if (start == null || end == null || total == null) return null;
  if (start < 0 || end < start || total <= end) return null;
  return (start: start, end: end, total: total);
}

Future<void> _pumpResponse({
  required HttpClientResponse response,
  required HttpClientRequest request,
  required Duration timeout,
  required CancelToken? cancel,
  required void Function(List<int> chunk) onChunk,
}) async {
  cancel?.throwIfCanceled();
  var finished = false;
  final stopped = cancel?.whenStopped.then((_) {
    if (finished) return;
    try {
      request.abort();
    } catch (_) {
      // 请求已结束
    }
  });
  unawaited(stopped ?? Future<void>.value());
  try {
    final stream = response.timeout(
      timeout,
      onTimeout: (sink) {
        try {
          request.abort();
        } catch (_) {
          // 请求已结束
        }
        sink.addError(TimeoutException('下载超时', timeout));
        sink.close();
      },
    );
    await for (final chunk in stream) {
      cancel?.throwIfCanceled();
      onChunk(chunk);
    }
  } catch (error, stack) {
    try {
      request.abort();
    } catch (_) {
      // 请求已结束
    }
    final token = cancel;
    if (token != null) {
      try {
        token.throwIfCanceled();
      } catch (canceled) {
        Error.throwWithStackTrace(canceled, stack);
      }
    }
    Error.throwWithStackTrace(error, stack);
  } finally {
    finished = true;
  }
  cancel?.throwIfCanceled();
}

class RangeUnavailable implements Exception {
  const RangeUnavailable();
}

class _ProbedUrl {
  const _ProbedUrl({
    required this.url,
    required this.probe,
    required this.client,
  });

  final String url;
  final _Probe probe;
  final HttpClient client;
}

class _Probe {
  const _Probe({required this.total, required this.supportsRanges});

  final int? total;
  final bool supportsRanges;
}

int? _totalFromContentRange(String? value) {
  if (value == null) return null;
  final slash = value.lastIndexOf('/');
  if (slash < 0) return null;
  return int.tryParse(value.substring(slash + 1).trim());
}

Future<Map<String, dynamic>?> _readMeta(File file) async {
  try {
    if (!await file.exists()) return null;
    final decoded = jsonDecode(await file.readAsString());
    return decoded is Map<String, dynamic> ? decoded : null;
  } catch (_) {
    return null;
  }
}

void _report(DownloadProgress? callback, List<int> received, int total) {
  if (callback == null) return;
  var sum = 0;
  for (final value in received) {
    sum += value;
  }
  callback(sum, total);
}

Downloader createDownloader() => const IoDownloader();
