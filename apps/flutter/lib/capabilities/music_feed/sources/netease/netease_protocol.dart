import 'dart:convert';

import '../../music_feed_types.dart';
import 'netease_endpoints.dart';

/// 网易云音乐公开匿名接口客户端：统一处理请求头、HTTP / 业务错误与 JSON。
class NeteaseClient {
  NeteaseClient({
    required this.transport,
    this.timeout = const Duration(seconds: 15),
  });

  final MusicFeedTransport transport;
  final Duration timeout;

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, String>? query,
    bool playback = false,
    String? cookie,
  }) async {
    final headers = neteaseHeaders(playback: playback);
    final trimmedCookie = cookie?.trim() ?? '';
    if (trimmedCookie.isNotEmpty) {
      headers['Cookie'] = trimmedCookie;
    }
    final response = await transport.send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: neteaseUrl(path, query),
        headers: headers,
        timeout: timeout,
      ),
    );
    _throwForHttp(response);
    final root = _decodeJson(response.body);
    final code = neteaseInt(root['code']);
    if (code != null && code != 200) {
      if (code == 301 || code == 302) {
        throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
      }
      throw const MusicFeedException('UPSTREAM', '网易云音乐暂时不可用，请稍后重试');
    }
    return root;
  }

  void _throwForHttp(MusicFeedHttpResponse response) {
    if (response.status >= 200 && response.status < 300) return;
    if (response.status == 401 || response.status == 403) {
      throw const MusicFeedException('UPSTREAM', '网易云音乐暂时不可用，请稍后重试');
    }
    if (response.status == 429) {
      throw const MusicFeedException('RATE_LIMITED', '请求过于频繁，请稍后重试');
    }
    if (response.status >= 500) {
      throw const MusicFeedException('UPSTREAM', '网易云音乐暂时不可用，请稍后重试');
    }
    throw MusicFeedException(
      'HTTP_${response.status}',
      '网易云音乐请求失败（${response.status}）',
    );
  }

  Map<String, dynamic> _decodeJson(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) {
        throw const FormatException('invalid json');
      }
      return decoded.cast<String, dynamic>();
    } catch (_) {
      throw const MusicFeedException('BAD_RESPONSE', '网易云音乐返回数据格式不正确');
    }
  }
}

Map<String, dynamic>? neteaseMap(Object? raw) {
  if (raw is! Map) return null;
  return raw.cast<String, dynamic>();
}

List<dynamic>? neteaseList(Object? raw) => raw is List ? raw : null;

String? neteaseString(Object? raw) {
  if (raw is! String) return null;
  final value = raw.trim();
  return value.isEmpty ? null : value;
}

int? neteaseInt(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw.trim());
  return null;
}

String? neteaseIdString(Object? raw) {
  if (raw is String) {
    final value = raw.trim();
    return value.isEmpty ? null : value;
  }
  if (raw is num) return raw.toInt().toString();
  return null;
}
