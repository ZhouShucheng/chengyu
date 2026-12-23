import 'dart:convert';

/// YouTube 音乐登录凭据：只保存在本机保险库 `platform_login:youtube`，
/// 不打印、不回显；与解析页的平台 Cookie 互不影响。
///
/// 登录使用浏览器 Cookie 中的 `SAPISID` 计算 `SAPISIDHASH` 请求头；只保存
/// 认证需要的最小 Cookie 集。
class YoutubeCredential {
  const YoutubeCredential({
    required this.cookies,
    this.channelId = '',
    this.nickname = '',
    this.avatarUrl = '',
  });

  final Map<String, String> cookies;
  final String channelId;
  final String nickname;
  final String avatarUrl;

  String? get sapisid {
    final value = cookies['SAPISID']?.trim() ?? '';
    return value.isEmpty ? null : value;
  }

  bool get isValid => sapisid != null;

  String get cookieHeader {
    final parts = <String>[];
    for (final entry in cookies.entries) {
      final value = entry.value.trim();
      if (value.isEmpty) continue;
      parts.add('${entry.key}=$value');
    }
    return parts.join('; ');
  }

  YoutubeCredential copyWith({
    Map<String, String>? cookies,
    String? channelId,
    String? nickname,
    String? avatarUrl,
  }) => YoutubeCredential(
    cookies: cookies ?? this.cookies,
    channelId: channelId ?? this.channelId,
    nickname: nickname ?? this.nickname,
    avatarUrl: avatarUrl ?? this.avatarUrl,
  );

  Map<String, dynamic> toJson() => {
    'version': 1,
    'cookies': cookies,
    'channelId': channelId,
    'nickname': nickname,
    'avatarUrl': avatarUrl,
  };

  String toJsonString() => jsonEncode(toJson());

  static YoutubeCredential? tryParse(String raw) {
    if (raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final map = decoded.cast<String, dynamic>();
      final rawCookies = map['cookies'];
      if (rawCookies is! Map) return null;
      final cookies = <String, String>{};
      for (final entry in rawCookies.entries) {
        final name = entry.key.toString().trim();
        final value = entry.value;
        if (name.isEmpty || value is! String || value.trim().isEmpty) continue;
        if (!youtubeAllowedCredentialCookie(name)) continue;
        cookies[name] = value.trim();
      }
      if ((cookies['SAPISID'] ?? '').trim().isEmpty) return null;
      return YoutubeCredential(
        cookies: Map.unmodifiable(cookies),
        channelId: _string(map['channelId']) ?? '',
        nickname: _string(map['nickname']) ?? '',
        avatarUrl: _string(map['avatarUrl']) ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}

/// 从浏览器复制的 Cookie 头中解析出 YouTube 认证所需的最小 Cookie 集。
///
/// 必须包含 `SAPISID`；其它认证相关 Cookie 存在时保留，值中的百分号编码原样
/// 保留，避免解码后出现非法字符导致登录态被拒绝。
YoutubeCredential? parseYoutubeCookieHeader(String input) {
  var raw = input.trim();
  if (raw.isEmpty) return null;
  if (raw.toLowerCase().startsWith('cookie:')) {
    raw = raw.substring(7).trim();
  }
  raw = raw.replaceAll(RegExp(r'[\r\n]+'), ';').trim();
  final cookies = <String, String>{};
  for (final part in raw.split(';')) {
    final pair = part.trim();
    final index = pair.indexOf('=');
    if (index <= 0) continue;
    final name = pair.substring(0, index).trim();
    final value = pair.substring(index + 1).trim();
    if (name.isEmpty || value.isEmpty) continue;
    if (_cookieAttributeNames.contains(name.toLowerCase())) continue;
    if (!youtubeAllowedCredentialCookie(name)) continue;
    cookies[name] = value;
  }
  final sapisid = cookies['SAPISID']?.trim() ?? '';
  if (sapisid.isEmpty) return null;
  return YoutubeCredential(cookies: Map.unmodifiable(cookies));
}

/// 登录凭据保留的 Cookie 名称（大小写敏感，与浏览器一致）。
const Set<String> youtubeCredentialCookieNames = {
  'SAPISID',
  'SID',
  'HSID',
  'SSID',
  'APISID',
  '__Secure-1PSID',
  '__Secure-3PSID',
  '__Secure-1PSIDTS',
  '__Secure-3PSIDTS',
  '__Secure-1PAPISID',
  '__Secure-3PAPISID',
  'OSID',
  '__Secure-OSID',
  'LOGIN_INFO',
  'SIDCC',
  '__Secure-1PSIDCC',
  '__Secure-3PSIDCC',
  'VISITOR_INFO1_LIVE',
  'VISITOR_PRIVACY_METADATA',
  'PREF',
  'CONSENT',
  'SOCS',
  'YSC',
};

bool youtubeAllowedCredentialCookie(String name) =>
    youtubeCredentialCookieNames.contains(name);

const Set<String> _cookieAttributeNames = {
  'path',
  'domain',
  'expires',
  'max-age',
  'samesite',
  'priority',
  'httponly',
  'secure',
  'partitioned',
};

String? _string(Object? raw) {
  if (raw is! String) return null;
  final value = raw.trim();
  return value.isEmpty ? null : value;
}
