import 'dart:convert';

import '../../music_feed_types.dart';
import 'bilibili_endpoints.dart';

/// B 站公开接口客户端：统一处理请求头、Cookie、HTTP / 业务错误与 JSON。
class BilibiliClient {
  BilibiliClient({
    required this.transport,
    this.timeout = const Duration(seconds: 15),
  });

  final MusicFeedTransport transport;
  final Duration timeout;

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, String>? query,
    String? cookie,
    String? referer,
    bool withOrigin = false,
    bool allowBusinessError = false,
  }) async {
    final headers = bilibiliApiHeaders(withOrigin: withOrigin);
    if (referer != null && referer.trim().isNotEmpty) {
      headers['Referer'] = referer;
    }
    final trimmedCookie = cookie?.trim() ?? '';
    if (trimmedCookie.isNotEmpty) headers['Cookie'] = trimmedCookie;
    final response = await transport.send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: bilibiliApiUrl(path, query),
        headers: headers,
        timeout: timeout,
      ),
    );
    return _handleResponse(response, allowBusinessError: allowBusinessError);
  }

  Future<Map<String, dynamic>> postForm(
    String path,
    Map<String, String> form, {
    required String cookie,
    String? referer,
    bool withOrigin = true,
    bool allowBusinessError = false,
  }) async {
    final headers = bilibiliApiHeaders(withOrigin: withOrigin);
    headers['Content-Type'] = 'application/x-www-form-urlencoded';
    if (referer != null && referer.trim().isNotEmpty) {
      headers['Referer'] = referer;
    }
    final trimmedCookie = cookie.trim();
    if (trimmedCookie.isNotEmpty) headers['Cookie'] = trimmedCookie;
    final body = form.entries
        .map(
          (entry) =>
              '${Uri.encodeQueryComponent(entry.key)}='
              '${Uri.encodeQueryComponent(entry.value)}',
        )
        .join('&');
    final response = await transport.send(
      MusicFeedHttpRequest(
        method: 'POST',
        url: bilibiliApiUrl(path),
        headers: headers,
        body: body,
        timeout: timeout,
      ),
    );
    return _handleResponse(response, allowBusinessError: allowBusinessError);
  }

  Map<String, dynamic> _handleResponse(
    MusicFeedHttpResponse response, {
    bool allowBusinessError = false,
  }) {
    _throwForHttp(response);
    final root = _decodeJson(response.body);
    final code = bilibiliInt(root['code']);
    if (code != null && code != 0 && !allowBusinessError) {
      throw bilibiliBusinessError(
        code,
        bilibiliString(root['message']) ?? bilibiliString(root['msg']),
      );
    }
    return root;
  }

  void _throwForHttp(MusicFeedHttpResponse response) {
    if (response.status >= 200 && response.status < 300) return;
    if (response.status == 412) {
      throw const MusicFeedException('RISK_CONTROL', 'B 站暂时拦截了本次请求，请稍后重试');
    }
    if (response.status == 401 || response.status == 403) {
      throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
    }
    if (response.status == 429) {
      throw const MusicFeedException('RATE_LIMITED', '请求过于频繁，请稍后重试');
    }
    if (response.status >= 500) {
      throw const MusicFeedException('UPSTREAM', 'B 站暂时不可用，请稍后重试');
    }
    throw MusicFeedException(
      'HTTP_${response.status}',
      'B 站请求失败（${response.status}）',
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
      throw const MusicFeedException('BAD_RESPONSE', 'B 站返回数据格式不正确');
    }
  }
}

MusicFeedException bilibiliBusinessError(int code, String? message) {
  final detail = message?.trim() ?? '';
  if (code == -101) {
    return const MusicFeedException('AUTH_REQUIRED', '请先登录 B 站账号');
  }
  if (code == -111) {
    return const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
  }
  if (code == -403 || code == -10403) {
    return MusicFeedException(
      'UNSUPPORTED',
      detail.isNotEmpty ? detail : '该视频暂无权限播放',
    );
  }
  if (code == -404 || code == 62002 || code == 62004 || code == 62012) {
    return const MusicFeedException('UNSUPPORTED', '视频不存在或已失效');
  }
  if (code == 87007 || code == 87008) {
    return const MusicFeedException('UNSUPPORTED', '该视频需要充电专属或大会员，暂不支持播放');
  }
  if (code == 12002 || code == 12061) {
    return const MusicFeedException('UNSUPPORTED', '该视频暂不支持播放');
  }
  return MusicFeedException(
    'UPSTREAM',
    detail.isNotEmpty ? detail : 'B 站暂时不可用，请稍后重试',
  );
}

Map<String, dynamic>? bilibiliMap(Object? raw) {
  if (raw is! Map) return null;
  return raw.cast<String, dynamic>();
}

List<dynamic>? bilibiliList(Object? raw) => raw is List ? raw : null;

String? bilibiliString(Object? raw) {
  if (raw is! String) return null;
  final value = raw.trim();
  return value.isEmpty ? null : value;
}

int? bilibiliInt(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw.trim());
  return null;
}

String? bilibiliIdString(Object? raw) {
  if (raw is String) {
    final value = raw.trim();
    return value.isEmpty ? null : value;
  }
  if (raw is num) return raw.toInt().toString();
  return null;
}

bool? bilibiliBool(Object? raw) {
  if (raw is bool) return raw;
  if (raw is num) return raw != 0;
  if (raw is String) {
    final value = raw.trim().toLowerCase();
    if (value == 'true' || value == '1') return true;
    if (value == 'false' || value == '0') return false;
  }
  return null;
}
