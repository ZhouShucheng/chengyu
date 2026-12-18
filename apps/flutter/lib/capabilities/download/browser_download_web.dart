import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:web/web.dart';

import '../web/web_dom.dart';
import '../web/web_http.dart';
import 'browser_download_types.dart';
import 'download_types.dart';

export 'browser_download_types.dart';

const int _maxDirectFetchBytes = 64 * 1024 * 1024;
const Set<String> _douyinPlayHosts = {
  'aweme.snssdk.com',
  'api.amemv.com',
  'api3-normal-c-lf.amemv.com',
  'api-hl.amemv.com',
};

class WebBrowserDownloader implements BrowserDownloader {
  const WebBrowserDownloader();

  @override
  bool get supported => true;

  @override
  Future<BrowserSaveOutcome> saveOrOpen({
    required String fileName,
    String? fetchUrl,
    String? openUrl,
    int? size,
    DownloadProgress? onProgress,
    CancelToken? cancel,
  }) async {
    if (cancel?.isCanceled ?? false) throw const CanceledException();
    final safeName = _safeFileName(fileName) ?? 'download.bin';
    var effectiveFetch = _nonEmpty(fetchUrl);
    var effectiveOpen = _nonEmpty(openUrl);
    var total = size;

    // 抖音 play 地址 302 没有 CORS；云端拿不到最终 CDN 时让同源 Worker 代跟一次。
    if (effectiveFetch == null &&
        effectiveOpen != null &&
        _isDouyinPlayUrl(effectiveOpen)) {
      final edge = await _resolveEdgeRedirect(effectiveOpen);
      if (edge != null) {
        effectiveFetch = edge.url;
        total ??= edge.size;
      }
    }

    if (effectiveFetch != null &&
        (total == null || total <= _maxDirectFetchBytes)) {
      try {
        final blob = await _fetchBlob(effectiveFetch, cancel: cancel);
        if (blob.size > _maxDirectFetchBytes) {
          if (effectiveOpen != null) {
            openExternalUrl(effectiveOpen);
            return BrowserSaveOutcome.opened;
          }
          throw const DownloadFailure(
            'TOO_LARGE',
            '文件超过大小上限，已停止下载',
            retryable: false,
          );
        }
        saveBlobAsFile(blob, safeName);
        onProgress?.call(blob.size, blob.size);
        return BrowserSaveOutcome.saved;
      } on CanceledException {
        rethrow;
      } on DownloadFailure {
        rethrow;
      } catch (_) {
        if (effectiveOpen != null) {
          openExternalUrl(effectiveOpen);
          return BrowserSaveOutcome.opened;
        }
        throw const DownloadFailure('DOWNLOAD_FAILED', '保存失败，请稍后重试');
      }
    }

    final target = effectiveOpen ?? effectiveFetch;
    if (target == null) {
      throw const DownloadFailure(
        'DOWNLOAD_FAILED',
        '没有可用的下载地址',
        retryable: false,
      );
    }
    openExternalUrl(target);
    return BrowserSaveOutcome.opened;
  }

  @override
  Future<void> saveZip({
    required String fileName,
    required List<BrowserZipItem> items,
    void Function(int done, int total)? onProgress,
    CancelToken? cancel,
  }) async {
    if (items.isEmpty) return;
    final archive = Archive();
    final used = <String>{};
    var done = 0;
    for (final item in items) {
      if (cancel?.isCanceled ?? false) throw const CanceledException();
      final url = _nonEmpty(item.fetchUrl);
      if (url == null) {
        throw const DownloadFailure(
          'DOWNLOAD_FAILED',
          '有图片没有可用的跨域地址',
          retryable: false,
        );
      }
      final blob = await _fetchBlob(url, cancel: cancel);
      final buffer = await blob.arrayBuffer().toDart;
      final bytes = buffer.toDart.asUint8List();
      final name = _uniqueName(
        _safeFileName(item.fileName) ?? '图片_${done + 1}.jpg',
        used,
      );
      final file = ArchiveFile.noCompress(
        name,
        bytes.length,
        Uint8List.fromList(bytes),
      );
      archive.addFile(file);
      done += 1;
      onProgress?.call(done, items.length);
    }
    final encoded = ZipEncoder().encode(archive);
    if (encoded == null) {
      throw const DownloadFailure('DOWNLOAD_FAILED', '打包失败，请稍后重试');
    }
    saveBytesAsFile(
      encoded,
      _safeFileName(fileName) ?? '图片.zip',
      type: 'application/zip',
    );
  }

  @override
  Future<void> openUrl(String url) async {
    openExternalUrl(url);
  }

  Future<Blob> _fetchBlob(String url, {CancelToken? cancel}) async {
    final controller = AbortController();
    if (cancel != null) {
      if (cancel.isCanceled) throw const CanceledException();
      unawaited(
        cancel.whenCanceled.then((_) {
          try {
            controller.abort();
          } catch (_) {
            // 已结束时忽略
          }
        }),
      );
    }
    try {
      final response = await webFetch(
        url: url,
        method: 'GET',
        referrerPolicy: 'no-referrer',
        credentials: 'omit',
        signal: controller.signal,
        timeout: const Duration(seconds: 120),
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError('平台返回 ${response.status}');
      }
      final length = int.tryParse(response.headers.get('content-length') ?? '');
      if (length != null && length > _maxDirectFetchBytes) {
        throw const DownloadFailure(
          'TOO_LARGE',
          '文件较大，已改为新标签打开',
          retryable: false,
        );
      }
      return await response.blob().toDart;
    } on TimeoutException {
      throw const DownloadFailure('DOWNLOAD_FAILED', '下载超时，请稍后重试');
    } catch (error) {
      if (cancel?.isCanceled ?? false) throw const CanceledException();
      rethrow;
    }
  }

  Future<({String url, int? size})?> _resolveEdgeRedirect(String url) async {
    try {
      final result = await webFetchJson(
        url: '/api/edge-redirect?url=${Uri.encodeQueryComponent(url)}',
        method: 'GET',
        timeout: const Duration(seconds: 12),
      );
      if (result.status < 200 || result.status >= 300) return null;
      final decoded = jsonDecode(result.body);
      if (decoded is! Map || decoded['ok'] != true) return null;
      final target = decoded['url'];
      if (target is! String || target.isEmpty) return null;
      final size = decoded['size'];
      return (url: target, size: size is num ? size.toInt() : null);
    } catch (_) {
      return null;
    }
  }

  bool _isDouyinPlayUrl(String url) {
    final host = Uri.tryParse(url)?.host.toLowerCase();
    return host != null && _douyinPlayHosts.contains(host);
  }

  String? _nonEmpty(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  String? _safeFileName(String fileName) {
    final raw = fileName.replaceAll('\\', '/').split('/').last.trim();
    if (raw.isEmpty || raw == '.' || raw == '..') return null;
    final cleaned = raw.replaceAll(RegExp(r'[\x00-\x1f\x7f]'), '');
    return cleaned.isEmpty ? null : cleaned;
  }

  String _uniqueName(String name, Set<String> used) {
    if (used.add(name)) return name;
    final dot = name.lastIndexOf('.');
    final base = dot > 0 ? name.substring(0, dot) : name;
    final ext = dot > 0 ? name.substring(dot) : '';
    var counter = 2;
    while (true) {
      final candidate = '${base}_$counter$ext';
      if (used.add(candidate)) return candidate;
      counter += 1;
    }
  }
}

BrowserDownloader createBrowserDownloader() => const WebBrowserDownloader();
