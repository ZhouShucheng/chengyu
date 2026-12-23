import 'dart:async';
import 'dart:io';

import '../network/system_proxy.dart';
import 'probe_types.dart';

/// 设备侧封面探测：只读开头 64 KB，总大小取自 `Content-Range` 或
/// `Content-Length`，宽高从图片文件头解析。失败一律返回 null。
class IoCoverProbe implements CoverProbe {
  const IoCoverProbe();

  static const _prefixBytes = 64 * 1024;

  @override
  Future<CoverInfo?> probe(
    String url, {
    Map<String, String> headers = const {},
  }) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.hasScheme) return null;
    HttpClient? client;
    try {
      client = await createSystemHttpClient(
        uri,
        connectionTimeout: const Duration(seconds: 8),
      );
      final request = await client.getUrl(uri);
      headers.forEach(request.headers.set);
      request.headers.set(HttpHeaders.acceptHeader, 'image/*,*/*');
      request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-65535');
      final response = await request.close().timeout(
        const Duration(seconds: 12),
      );
      if (response.statusCode < 200 || response.statusCode >= 400) return null;
      final bytes = <int>[];
      await for (final chunk in response) {
        bytes.addAll(chunk);
        if (bytes.length >= _prefixBytes) break;
      }
      final dims = probeImageDimensions(bytes);
      final size = _totalBytes(response);
      if (size == null && dims == null) return null;
      return CoverInfo(bytes: size, width: dims?.width, height: dims?.height);
    } catch (_) {
      return null;
    } finally {
      client?.close(force: true);
    }
  }

  int? _totalBytes(HttpClientResponse response) {
    final range = response.headers.value(HttpHeaders.contentRangeHeader);
    if (range != null) {
      final slash = range.lastIndexOf('/');
      if (slash >= 0) {
        final total = int.tryParse(range.substring(slash + 1).trim());
        if (total != null) return total;
      }
    }
    if (response.statusCode == HttpStatus.ok) {
      return response.contentLength >= 0 ? response.contentLength : null;
    }
    return null;
  }
}

CoverProbe createCoverProbe() => const IoCoverProbe();
