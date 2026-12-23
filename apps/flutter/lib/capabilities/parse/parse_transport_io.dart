import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../network/system_proxy.dart';
import 'parse_types.dart';

/// 设备端网络实现：`dart:io HttpClient`。只取文本（解析响应都是 JSON / HTML）。
class IoParseTransport implements ParseTransport {
  IoParseTransport({
    this.defaultTimeoutMs = 25000,
    SystemProxyResolver? proxyResolver,
  }) : _clients = SystemHttpClients(
         resolver: proxyResolver ?? const PlatformSystemProxyResolver(),
         connectionTimeout: const Duration(seconds: 15),
         autoUncompress: true,
       );

  final int defaultTimeoutMs;
  final SystemHttpClients _clients;
  bool _closed = false;

  static const _maxBodyBytes = 8 * 1024 * 1024;

  @override
  Future<ParseHttpResponse> send(ParseHttpRequest request) async {
    if (_closed) throw const TransportClosedError();
    final uri = Uri.parse(request.url);
    final client = await _clients.clientFor(uri);
    final httpRequest = await client
        .openUrl(request.method, uri)
        .timeout(const Duration(seconds: 20));
    httpRequest.followRedirects = request.redirect == ParseRedirect.follow;
    request.headers.forEach(httpRequest.headers.set);
    final body = request.body;
    if (body != null) httpRequest.write(body);

    final timeout = Duration(
      milliseconds: request.timeoutMs ?? defaultTimeoutMs,
    );
    try {
      final response = await httpRequest.close().timeout(
        timeout,
        onTimeout: () {
          httpRequest.abort();
          throw TimeoutException('请求超时', timeout);
        },
      );
      final bytes = await _readBody(response).timeout(
        timeout,
        onTimeout: () => throw TimeoutException('响应体超时', timeout),
      );
      final headers = <String, String>{};
      response.headers.forEach((name, values) {
        final key = name.toLowerCase();
        if (key == 'set-cookie') return;
        if (values.isNotEmpty) headers[key] = values.join(', ');
      });
      return ParseHttpResponse(
        status: response.statusCode,
        url: _finalUrl(uri, response),
        headers: headers,
        setCookie: response.headers[HttpHeaders.setCookieHeader] ?? const [],
        body: utf8.decode(bytes, allowMalformed: true),
      );
    } finally {
      // 手动重定向 / 异常路径下也要把连接还回池
    }
  }

  Future<Uint8List> _readBody(HttpClientResponse response) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      builder.add(chunk);
      if (builder.length > _maxBodyBytes) {
        throw const TransportPayloadTooLarge();
      }
    }
    return builder.takeBytes();
  }

  @override
  Future<void> close() async {
    _closed = true;
    _clients.close();
  }
}

String _finalUrl(Uri start, HttpClientResponse response) {
  var current = start;
  for (final redirect in response.redirects) {
    final target = redirect.location;
    current = target.hasScheme ? target : current.resolveUri(target);
  }
  return current.toString();
}

class TransportClosedError implements Exception {
  const TransportClosedError();

  @override
  String toString() => '网络连接已关闭';
}

class TransportPayloadTooLarge implements Exception {
  const TransportPayloadTooLarge();

  @override
  String toString() => '响应体超过大小上限';
}
