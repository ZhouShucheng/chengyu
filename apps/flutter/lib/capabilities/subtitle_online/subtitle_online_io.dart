import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../network/system_proxy.dart';
import 'subtitle_online_types.dart';

const int _maxResponseBytes = 4 * 1024 * 1024;

class IoSubtitleHttpTransport implements SubtitleHttpTransport {
  IoSubtitleHttpTransport({SystemProxyResolver? proxyResolver})
    : _clients = SystemHttpClients(
        resolver: proxyResolver ?? const PlatformSystemProxyResolver(),
        connectionTimeout: const Duration(seconds: 10),
        autoUncompress: true,
      );

  final SystemHttpClients _clients;

  @override
  Future<SubtitleHttpResponse> send(SubtitleHttpRequest request) async {
    final uri = Uri.tryParse(request.url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const SubtitleHttpException('在线字幕只支持 HTTPS 地址');
    }
    final client = await _clients.clientFor(uri);
    final httpRequest = await client
        .openUrl(request.method, uri)
        .timeout(const Duration(seconds: 10));
    httpRequest.followRedirects = false;
    request.headers.forEach(httpRequest.headers.set);
    final body = request.body;
    if (body != null) {
      final bytes = utf8.encode(body);
      httpRequest.contentLength = bytes.length;
      httpRequest.add(bytes);
    }
    try {
      final response = await httpRequest.close().timeout(request.timeout);
      if (response.isRedirect) {
        await response.drain<void>();
        throw const SubtitleHttpException('在线字幕服务返回了重定向');
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(request.timeout)) {
        builder.add(chunk);
        if (builder.length > _maxResponseBytes) {
          throw const SubtitleHttpException('在线字幕响应过大');
        }
      }
      final headers = <String, String>{};
      response.headers.forEach((name, values) {
        headers[name.toLowerCase()] = values.join(', ');
      });
      return SubtitleHttpResponse(
        status: response.statusCode,
        headers: headers,
        bytes: builder.takeBytes(),
      );
    } on TimeoutException {
      throw const SubtitleHttpException('在线字幕请求超时');
    } finally {
      httpRequest.abort();
    }
  }

  @override
  Future<void> close() async => _clients.close();
}

SubtitleHttpTransport createSubtitleHttpTransport() =>
    IoSubtitleHttpTransport();
