import 'dart:async';
import 'dart:convert';

import '../../../music_feed/music_feed_http.dart';
import '../../platform_login_types.dart';

/// 汽水音乐（抖音通行证）扫码登录实现：只请求公开的通行证登录接口与账号资料
/// 接口；sessionid 只由控制器保存到本机保险库，不写日志、不回显。
class SodaLoginProvider implements PlatformLoginProvider {
  SodaLoginProvider({PlatformLoginTransport? transport})
    : _transport = transport ?? createMusicFeedTransport(),
      _ownsTransport = transport == null;

  static const String providerId = 'soda';

  static const _pcBase = 'https://api.qishui.com';
  static const _webUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/120 Safari/537.36';
  static const _pcUserAgent = 'LunaPC/3.0.0(290101097)';
  static const _passportAid = '386088';
  static const _passportIid = '27960026095955';
  static const _passportVersion = '2.4.13';

  final PlatformLoginTransport _transport;
  final bool _ownsTransport;
  final Map<String, String> _qrCookies = {};

  @override
  String get id => providerId;

  @override
  String get name => '汽水音乐';

  @override
  Future<PlatformQrLogin> createQrLogin() async {
    final uri = Uri.parse('$_pcBase/passport/web/get_qrcode/').replace(
      queryParameters: const {
        'passport_jssdk_version': _passportVersion,
        'passport_jssdk_type': 'normal',
        'is_from_ttaccountsdk': '1',
        'aid': _passportAid,
        'next': _pcBase,
        'need_logo': 'false',
        'need_short_url': 'false',
        'is_new_login': '1',
      },
    );
    final response = await _requestJson(
      'GET',
      uri.toString(),
      headers: const {
        'User-Agent': _webUserAgent,
        'Accept': 'application/json',
      },
    );
    final data = _map(response.json['data']) ?? response.json;
    final token = _string(data['token']);
    final qrcode = _string(data['qrcode']);
    if (token == null || qrcode == null) {
      throw const PlatformLoginException('BAD_RESPONSE', '二维码获取失败，请稍后重试');
    }
    final expireSeconds = _int(data['expire_time']);
    final expireAt = expireSeconds != null && expireSeconds > 0
        ? DateTime.fromMillisecondsSinceEpoch(expireSeconds * 1000)
        : DateTime.now().add(const Duration(minutes: 5));
    final cookie = _cookieHeader(response.setCookies);
    if (cookie.isNotEmpty) _qrCookies[token] = cookie;
    final copy = _parseCopywriting(data['copywriting']);
    return PlatformQrLogin(
      token: token,
      imageDataUrl: qrcode,
      expireAt: expireAt,
      indexUrl: _string(data['qrcode_index_url']) ?? '',
      title: copy.title,
      description: copy.description,
    );
  }

  @override
  Future<PlatformQrStatus> pollQrLogin(PlatformQrLogin login) async {
    final token = login.token.trim();
    if (token.isEmpty) {
      throw const PlatformLoginException('BAD_RESPONSE', '二维码信息无效，请刷新重试');
    }
    final uri = Uri.parse('$_pcBase/passport/web/check_qrconnect/').replace(
      queryParameters: const {
        'passport_jssdk_version': _passportVersion,
        'passport_jssdk_type': 'normal',
        'is_from_ttaccountsdk': '1',
        'aid': _passportAid,
        'iid': _passportIid,
      },
    );
    final body = Uri(
      queryParameters: {
        'need_logo': 'false',
        'need_short_url': 'false',
        'is_frontier': 'true',
        'token': token,
        'is_new_login': '1',
        'next': _pcBase,
      },
    ).query;
    final cookie = _qrCookies[token] ?? '';
    final response = await _requestJson(
      'POST',
      uri.toString(),
      headers: {
        'User-Agent': _webUserAgent,
        'Content-Type': 'application/x-www-form-urlencoded',
        if (cookie.isNotEmpty) 'Cookie': cookie,
      },
      body: body,
    );
    final data = _map(response.json['data']) ?? const <String, dynamic>{};
    final status = (_string(data['status']) ?? '').toLowerCase();
    final errorCode = _int(data['error_code']) ?? 0;
    final sessionId = _sessionIdFromCookies(response.setCookies);
    if (status == 'confirmed' || status == 'confirm') {
      _qrCookies.remove(token);
      if (sessionId == null) {
        throw const PlatformLoginException('BAD_RESPONSE', '登录确认失败，请刷新二维码重试');
      }
      return PlatformQrStatus.confirmed(sessionId);
    }
    if (status == 'expired' || status == 'timeout') {
      _qrCookies.remove(token);
      return const PlatformQrStatus.expired();
    }
    if (status == 'canceled' || status == 'cancelled' || status == 'refused') {
      _qrCookies.remove(token);
      return const PlatformQrStatus.cancelled();
    }
    if (status == 'scanned' || status == 'scan') {
      return const PlatformQrStatus.scanned();
    }
    if (status == 'new' || status.isEmpty) {
      return const PlatformQrStatus.waiting();
    }
    if (errorCode != 0) {
      return const PlatformQrStatus.failed('扫码登录失败，请刷新二维码重试');
    }
    return const PlatformQrStatus.waiting();
  }

  @override
  Future<PlatformAccountProfile> fetchProfile(String sessionId) async {
    final session = sessionId.trim();
    if (session.isEmpty || RegExp(r'[;\s\x00-\x1F\x7F]').hasMatch(session)) {
      throw const PlatformLoginException('INVALID_SESSION', '登录状态无效，请重新扫码');
    }
    final uri = Uri.parse('$_pcBase/luna/pc/me')
        .replace(queryParameters: const {'aid': _passportAid});
    final response = await _requestJson(
      'GET',
      uri.toString(),
      headers: {
        'User-Agent': _pcUserAgent,
        'Accept': 'application/json',
        'Cookie': 'sessionid=$session;',
      },
    );
    final statusCode = _int(response.json['status_code']);
    if (statusCode != null && statusCode != 0) {
      if (statusCode == 1000016) {
        throw const PlatformLoginException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
      }
      throw const PlatformLoginException('UPSTREAM', '账号资料获取失败，请稍后重试');
    }
    final info =
        _map(response.json['my_info']) ??
        _map(response.json['user']) ??
        response.json;
    return PlatformAccountProfile(
      id: _string(info['id']) ?? '',
      nickname: _string(info['nickname']) ?? _string(info['name']) ?? '',
      isVip:
          info['is_vip'] == true ||
          info['is_vip'] == 1 ||
          info['is_vip'] == '1',
      vipStage: _string(info['vip_stage']) ?? '',
    );
  }

  @override
  void cancelQrLogin(PlatformQrLogin login) {
    _qrCookies.remove(login.token);
  }

  @override
  Future<void> close() async {
    _qrCookies.clear();
    if (_ownsTransport) await _transport.close();
  }

  Future<({Map<String, dynamic> json, List<String> setCookies})> _requestJson(
    String method,
    String url, {
    required Map<String, String> headers,
    String? body,
  }) async {
    final response = await _transport.send(
      PlatformLoginHttpRequest(
        method: method,
        url: url,
        headers: headers,
        body: body,
      ),
    );
    if (response.status < 200 || response.status >= 300) {
      if (response.status == 401 || response.status == 403) {
        throw const PlatformLoginException('AUTH_EXPIRED', '登录状态已失效，请重新扫码');
      }
      if (response.status >= 500) {
        throw const PlatformLoginException('UPSTREAM', '汽水音乐暂时不可用，请稍后重试');
      }
      throw PlatformLoginException(
        'HTTP_${response.status}',
        '汽水音乐请求失败（${response.status}）',
      );
    }
    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      throw const PlatformLoginException('BAD_RESPONSE', '汽水音乐返回数据格式不正确');
    }
    if (decoded is! Map) {
      throw const PlatformLoginException('BAD_RESPONSE', '汽水音乐返回数据格式不正确');
    }
    return (
      json: decoded.cast<String, dynamic>(),
      setCookies: response.setCookies,
    );
  }
}

({String title, String description}) _parseCopywriting(Object? raw) {
  const defaultTitle = '扫码登录';
  const defaultDescription = '请使用抖音 App 扫码验证';
  if (raw is! String || raw.trim().isEmpty) {
    return (title: defaultTitle, description: defaultDescription);
  }
  final text = raw.trim();
  try {
    final decoded = jsonDecode(text);
    if (decoded is Map) {
      final map = decoded.cast<String, dynamic>();
      final title = _string(map['title']) ?? _string(map['page_title']);
      final desc = _stripTags(_string(map['desc']) ?? '');
      return (
        title: title ?? defaultTitle,
        description: desc.isEmpty ? defaultDescription : desc,
      );
    }
  } catch (_) {
    // 非 JSON 文案按普通说明展示
  }
  final desc = _stripTags(text);
  return (
    title: defaultTitle,
    description: desc.isEmpty ? defaultDescription : desc,
  );
}

String _stripTags(String value) =>
    value.replaceAll(RegExp(r'\[/?[^\]]+\]'), '').trim();

String _cookieHeader(List<String> setCookies) {
  final parts = <String>[];
  for (final raw in setCookies) {
    final first = raw.split(';').first.trim();
    if (first.isEmpty) continue;
    final eq = first.indexOf('=');
    if (eq <= 0) continue;
    parts.add(first);
  }
  return parts.join('; ');
}

String? _sessionIdFromCookies(List<String> setCookies) {
  final pattern = RegExp(
    r'(?:^|[;,]\s*)sessionid=([^;,\s]+)',
    caseSensitive: false,
  );
  for (final raw in setCookies) {
    final match = pattern.firstMatch(raw);
    final value = match?.group(1)?.trim();
    if (value != null && value.isNotEmpty) return value;
  }
  return null;
}

Map<String, dynamic>? _map(Object? raw) {
  if (raw is! Map) return null;
  return raw.cast<String, dynamic>();
}

String? _string(Object? raw) {
  if (raw is! String) return null;
  final value = raw.trim();
  return value.isEmpty ? null : value;
}

int? _int(Object? raw) {
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw.trim());
  return null;
}
