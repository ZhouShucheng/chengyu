import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'music_feed_types.dart';

/// 设备端网络实现：只用于推荐 / 播放地址的 JSON 请求，不代理媒体字节。
class IoMusicFeedTransport implements MusicFeedTransport {
  IoMusicFeedTransport();

  HttpClient? _client;
  bool _closed = false;

  static const _maxBodyBytes = 2 * 1024 * 1024;

  HttpClient get _http {
    final existing = _client;
    if (existing != null) return existing;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12)
      ..autoUncompress = true;
    _client = client;
    return client;
  }

  @override
  Future<MusicFeedHttpResponse> send(MusicFeedHttpRequest request) async {
    if (_closed) {
      throw const MusicFeedException('NETWORK', '网络连接已关闭');
    }
    final client = _http;
    final uri = Uri.parse(request.url);
    try {
      final httpRequest = await client
          .openUrl(request.method, uri)
          .timeout(request.timeout);
      httpRequest.followRedirects = request.followRedirects;
      httpRequest.maxRedirects = request.maxRedirects;
      request.headers.forEach(httpRequest.headers.set);
      final body = request.body;
      if (body != null && body.isNotEmpty) {
        httpRequest.write(body);
      }
      final response = await httpRequest.close().timeout(request.timeout);
      final headers = <String, String>{};
      final setCookies = <String>[];
      response.headers.forEach((name, values) {
        final lower = name.toLowerCase();
        headers[lower] = values.join(', ');
        if (lower == 'set-cookie') setCookies.addAll(values);
      });
      final limit = request.maxBodyBytes ?? _maxBodyBytes;
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(request.timeout)) {
        builder.add(chunk);
        if (builder.length > limit) {
          throw const MusicFeedException('BAD_RESPONSE', '服务响应内容过大');
        }
      }
      final bytes = builder.takeBytes();
      return MusicFeedHttpResponse(
        status: response.statusCode,
        body: utf8.decode(bytes, allowMalformed: true),
        headers: headers,
        bodyBytes: bytes,
        setCookies: List.unmodifiable(setCookies),
      );
    } on MusicFeedException {
      rethrow;
    } on TimeoutException {
      throw const MusicFeedException('TIMEOUT', '请求超时，请检查网络或服务地址');
    } on SocketException {
      throw const MusicFeedException('NETWORK', '网络连接失败，请检查网络或服务地址');
    } on HandshakeException {
      throw const MusicFeedException('NETWORK', '无法建立安全连接，请检查服务地址');
    } on HttpException {
      throw const MusicFeedException('NETWORK', '网络请求失败，请稍后重试');
    } catch (_) {
      throw const MusicFeedException('NETWORK', '网络请求失败，请稍后重试');
    }
  }

  @override
  Future<void> close() async {
    _closed = true;
    _client?.close(force: true);
    _client = null;
  }
}

MusicFeedTransport createMusicFeedTransport() => IoMusicFeedTransport();
