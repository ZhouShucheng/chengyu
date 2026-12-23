import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../music_feed_types.dart';
import 'youtube_endpoints.dart';

/// YouTube InnerTube 客户端：统一处理不同客户端配置、Cookie 认证、
/// SAPISIDHASH 请求头、HTTP / 业务错误与公开配置刷新。
class YoutubeClient {
  YoutubeClient({
    required this.transport,
    this.timeout = const Duration(seconds: 15),
    DateTime Function()? now,
    this.apiKey = youtubePublicApiKey,
    this.clientVersion = youtubeWebClientVersion,
  }) : _now = now ?? DateTime.now;

  final MusicFeedTransport transport;
  final Duration timeout;
  final DateTime Function() _now;
  String apiKey;
  String clientVersion;
  String? visitorData;

  Future<Map<String, dynamic>> postJson(
    String path,
    Map<String, dynamic> body, {
    String? cookie,
    bool auth = false,
    YoutubeClientProfile profile = youtubeWebProfile,
    String? visitorData,
    String? referer,
  }) async {
    final isWeb = profile.clientName == 'WEB';
    final version = isWeb ? clientVersion : profile.clientVersion;
    final effectiveVisitor = visitorData ?? this.visitorData;
    final headers = youtubeClientHeaders(
      profile,
      visitorData: effectiveVisitor,
      withOrigin: true,
      clientVersion: version,
    );
    headers['Content-Type'] = 'application/json; charset=UTF-8';
    if (referer != null && referer.trim().isNotEmpty) {
      headers['Referer'] = referer;
    }
    final trimmedCookie = cookie?.trim() ?? '';
    if (trimmedCookie.isNotEmpty) headers['Cookie'] = trimmedCookie;
    if (auth) {
      headers.addAll(youtubeAuthHeaders(cookie: trimmedCookie, now: _now()));
    }
    final context = youtubeClientContext(
      profile,
      visitorData: effectiveVisitor,
      clientVersion: version,
    );
    final payload = jsonEncode({'context': context, ...body});
    final response = await transport.send(
      MusicFeedHttpRequest(
        method: 'POST',
        url: youtubeApiUrl(path, apiKey: apiKey),
        headers: headers,
        body: payload,
        timeout: timeout,
      ),
    );
    return _handleResponse(response);
  }

  /// 请求 YouTube 首页 HTML，刷新公开 API Key / 网页客户端版本 / 访客标识。
  Future<void> refreshConfig() async {
    final response = await transport.send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: youtubeOrigin,
        headers: {
          'Accept': 'text/html,application/xhtml+xml',
          'User-Agent': youtubeUserAgent,
          'Accept-Language': 'zh-CN,zh;q=0.9',
        },
        timeout: timeout,
      ),
    );
    if (response.status < 200 || response.status >= 300) return;
    final html = response.body;
    final key = RegExp(r'"INNERTUBE_API_KEY":"([^"]+)"')
        .firstMatch(html)
        ?.group(1);
    final version = RegExp(r'"INNERTUBE_CLIENT_VERSION":"([^"]+)"')
        .firstMatch(html)
        ?.group(1);
    final visitor = RegExp(r'"VISITOR_DATA":"([^"]+)"')
        .firstMatch(html)
        ?.group(1);
    if (key != null && key.trim().isNotEmpty) apiKey = key.trim();
    if (version != null && version.trim().isNotEmpty) {
      clientVersion = version.trim();
    }
    if (visitor != null && visitor.trim().isNotEmpty) {
      visitorData = visitor.trim();
    }
  }

  Map<String, dynamic> _handleResponse(MusicFeedHttpResponse response) {
    if (response.status == 401 || response.status == 403) {
      throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新粘贴 Cookie');
    }
    if (response.status == 429) {
      throw const MusicFeedException('RATE_LIMITED', '请求过于频繁，请稍后重试');
    }
    if (response.status == 400) {
      final root = _decodeJsonOrNull(response.body);
      final detail = _errorMessage(root);
      throw MusicFeedException(
        'CONFIG_EXPIRED',
        detail.isNotEmpty ? detail : 'YouTube 接口参数已更新，请稍后重试',
      );
    }
    if (response.status >= 500) {
      throw const MusicFeedException('UPSTREAM', 'YouTube 暂时不可用，请稍后重试');
    }
    if (response.status < 200 || response.status >= 300) {
      throw MusicFeedException(
        'HTTP_${response.status}',
        'YouTube 请求失败（${response.status}）',
      );
    }
    final root = _decodeJsonOrNull(response.body);
    if (root == null) {
      throw const MusicFeedException('BAD_RESPONSE', 'YouTube 返回数据格式不正确');
    }
    final error = youtubeMap(root['error']);
    if (error != null) {
      final code = youtubeInt(error['code']);
      final message = youtubeString(error['message']) ?? '';
      final status = youtubeString(error['status']) ?? '';
      if (code == 401 || code == 403) {
        throw const MusicFeedException('AUTH_EXPIRED', '登录状态已失效，请重新粘贴 Cookie');
      }
      if (code == 400 || status == 'INVALID_ARGUMENT') {
        throw MusicFeedException(
          'CONFIG_EXPIRED',
          message.isNotEmpty ? message : 'YouTube 接口参数已更新，请稍后重试',
        );
      }
      throw MusicFeedException(
        'UPSTREAM',
        message.isNotEmpty ? message : 'YouTube 暂时不可用，请稍后重试',
      );
    }
    return root;
  }

  Map<String, dynamic>? _decodeJsonOrNull(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) return null;
      return decoded.cast<String, dynamic>();
    } catch (_) {
      return null;
    }
  }

  String _errorMessage(Map<String, dynamic>? root) {
    final error = youtubeMap(root?['error']);
    return youtubeString(error?['message']) ?? '';
  }
}

Map<String, dynamic> youtubeClientContext(
  YoutubeClientProfile profile, {
  String? visitorData,
  String? clientVersion,
}) => {
  'client': {
    'clientName': profile.clientName,
    'clientVersion': clientVersion ?? profile.clientVersion,
    'hl': 'zh-CN',
    'gl': 'US',
    'userAgent': profile.userAgent,
    ...profile.extra,
    if (visitorData != null && visitorData.trim().isNotEmpty)
      'visitorData': visitorData.trim(),
  },
};

Map<String, dynamic> youtubeWebContext({
  String? visitorData,
  String? clientVersion,
}) => youtubeClientContext(
  youtubeWebProfile,
  visitorData: visitorData,
  clientVersion: clientVersion,
);

Map<String, dynamic> youtubeVrContext({String? visitorData}) =>
    youtubeClientContext(youtubeAndroidVrProfile, visitorData: visitorData);

/// 生成 YouTube 网页账号接口使用的 `SAPISIDHASH` 认证头。
Map<String, String> youtubeAuthHeaders({
  required String cookie,
  required DateTime now,
}) {
  final sapisid = _cookieValue(cookie, 'SAPISID') ?? '';
  if (sapisid.isEmpty) return const {};
  final timestamp = (now.millisecondsSinceEpoch ~/ 1000).toString();
  final digest = sha1
      .convert(utf8.encode('$timestamp $sapisid $youtubeOrigin'))
      .toString();
  return {
    'Authorization': 'SAPISIDHASH ${timestamp}_$digest',
    'X-Origin': youtubeOrigin,
    'X-Goog-AuthUser': '0',
  };
}

String? _cookieValue(String cookieHeader, String name) {
  for (final part in cookieHeader.split(';')) {
    final pair = part.trim();
    final index = pair.indexOf('=');
    if (index <= 0) continue;
    if (pair.substring(0, index).trim() != name) continue;
    final value = pair.substring(index + 1).trim();
    return value.isEmpty ? null : value;
  }
  return null;
}

Map<String, dynamic>? youtubeMap(Object? raw) {
  if (raw is! Map) return null;
  return raw.cast<String, dynamic>();
}

List<dynamic>? youtubeList(Object? raw) => raw is List ? raw : null;

String? youtubeString(Object? raw) {
  if (raw is! String) return null;
  final value = raw.trim();
  return value.isEmpty ? null : value;
}

int? youtubeInt(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw.trim());
  return null;
}

String? youtubeIdString(Object? raw) {
  if (raw is String) {
    final value = raw.trim();
    return value.isEmpty ? null : value;
  }
  if (raw is num) return raw.toInt().toString();
  return null;
}
