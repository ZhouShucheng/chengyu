import 'dart:convert';

import '../../../music_feed/music_feed_http.dart';
import '../../credential_cookie.dart';
import '../../platform_login_types.dart';

/// 汽水音乐手动导入登录态实现：解析用户粘贴的 Cookie（至少包含
/// `sessionid`），用账号资料接口校验并读取昵称 / 账号 ID / 会员标记；
/// 凭据只由控制器保存到本机保险库，不写日志、不回显。
class SodaLoginProvider implements PlatformLoginProvider {
  SodaLoginProvider({PlatformLoginTransport? transport})
    : _transport = transport ?? createMusicFeedTransport(),
      _ownsTransport = transport == null;

  static const String providerId = 'soda';

  static const _pcBase = 'https://api.qishui.com';
  static const _pcUserAgent = 'LunaPC/3.0.0(290101097)';
  static const _passportAid = '386088';

  final PlatformLoginTransport _transport;
  final bool _ownsTransport;

  @override
  String get id => providerId;

  @override
  String get name => '汽水音乐';

  @override
  String get importHint => '粘贴登录 Cookie（包含 sessionid=...）';

  @override
  Future<PlatformImportedCredential> importCredential(String raw) async {
    final credential = normalizeCookieCredential(raw);
    final profile = await fetchProfile(credential);
    return PlatformImportedCredential(credential: credential, profile: profile);
  }

  @override
  Future<PlatformAccountProfile> fetchProfile(String credential) async {
    final cookie = normalizeCookieCredential(credential);
    final uri = Uri.parse('$_pcBase/luna/pc/me')
        .replace(queryParameters: const {'aid': _passportAid});
    final response = await _requestJson(
      'GET',
      uri.toString(),
      headers: {
        'User-Agent': _pcUserAgent,
        'Accept': 'application/json',
        'Cookie': cookie.endsWith(';') ? cookie : '$cookie;',
      },
    );
    final statusCode = _int(response['status_code']);
    if (statusCode != null && statusCode != 0) {
      if (statusCode == 1000016) {
        throw const PlatformLoginException('AUTH_EXPIRED', '登录状态已失效，请重新导入');
      }
      throw const PlatformLoginException('UPSTREAM', '账号资料获取失败，请稍后重试');
    }
    final info =
        _map(response['my_info']) ?? _map(response['user']) ?? response;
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
  Future<void> close() async {
    if (_ownsTransport) await _transport.close();
  }

  Future<Map<String, dynamic>> _requestJson(
    String method,
    String url, {
    required Map<String, String> headers,
  }) async {
    PlatformLoginHttpResponse response;
    try {
      response = await _transport.send(
        PlatformLoginHttpRequest(method: method, url: url, headers: headers),
      );
    } catch (_) {
      throw const PlatformLoginException('NETWORK', '网络异常，请检查网络后重试');
    }
    if (response.status < 200 || response.status >= 300) {
      if (response.status == 401 || response.status == 403) {
        throw const PlatformLoginException('AUTH_EXPIRED', '登录状态已失效，请重新导入');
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
    return decoded.cast<String, dynamic>();
  }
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
