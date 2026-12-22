import 'dart:convert';

/// 网易云音乐登录凭据：只保存在本机保险库 `platform_login:netease`，不打印、
/// 不回显。扫码登录后的 Cookie 只用于账号资料 / 账号库读写与账号权益内播放
/// 解析；不用于音频解密或绕过平台权限。
class NeteaseCredential {
  const NeteaseCredential({
    required this.musicU,
    required this.csrf,
    this.uid = '',
    this.nickname = '',
    this.avatarUrl = '',
    this.isVip = false,
    this.vipStage = '',
  });

  final String musicU;
  final String csrf;
  final String uid;
  final String nickname;
  final String avatarUrl;
  final bool isVip;
  final String vipStage;

  bool get isValid => musicU.trim().isNotEmpty && csrf.trim().isNotEmpty;

  bool get hasUid => uid.trim().isNotEmpty;

  /// 账号资料 / 账号库读写请求使用的 Cookie；只包含登录态与 CSRF。
  String get cookieHeader {
    final parts = <String>['MUSIC_U=${musicU.trim()}'];
    final token = csrf.trim();
    if (token.isNotEmpty) parts.add('__csrf=$token');
    return parts.join('; ');
  }

  /// 播放解析请求使用的 Cookie：账号 Cookie 加静态客户端参数。
  String get playbackCookieHeader => '$cookieHeader; os=pc; appver=8.9.70';

  NeteaseCredential copyWith({
    String? musicU,
    String? csrf,
    String? uid,
    String? nickname,
    String? avatarUrl,
    bool? isVip,
    String? vipStage,
  }) => NeteaseCredential(
    musicU: musicU ?? this.musicU,
    csrf: csrf ?? this.csrf,
    uid: uid ?? this.uid,
    nickname: nickname ?? this.nickname,
    avatarUrl: avatarUrl ?? this.avatarUrl,
    isVip: isVip ?? this.isVip,
    vipStage: vipStage ?? this.vipStage,
  );

  Map<String, dynamic> toJson() => {
    'version': 1,
    'musicU': musicU,
    'csrf': csrf,
    'uid': uid,
    'nickname': nickname,
    'avatarUrl': avatarUrl,
    'isVip': isVip,
    'vipStage': vipStage,
  };

  String toJsonString() => jsonEncode(toJson());

  static NeteaseCredential? tryParse(String raw) {
    if (raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final map = decoded.cast<String, dynamic>();
      final musicU = _string(map['musicU']);
      final csrf = _string(map['csrf']);
      if (musicU == null || csrf == null) return null;
      return NeteaseCredential(
        musicU: musicU,
        csrf: csrf,
        uid: _string(map['uid']) ?? '',
        nickname: _string(map['nickname']) ?? '',
        avatarUrl: _string(map['avatarUrl']) ?? '',
        isVip: map['isVip'] == true,
        vipStage: _string(map['vipStage']) ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}

String? _string(Object? raw) {
  if (raw is! String) return null;
  final value = raw.trim();
  return value.isEmpty ? null : value;
}
