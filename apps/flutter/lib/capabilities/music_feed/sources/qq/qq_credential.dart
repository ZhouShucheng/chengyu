import 'dart:convert';

/// QQ 音乐登录凭据：只保存在本机保险库 `platform_login:qq`，不打印、不回显。
///
/// 推荐播放、账号库读取与写操作共用同一份登录态；播放地址解析只请求平台
/// 普通音频流或公开试听片段，不调用加密格式接口。
class QqCredential {
  const QqCredential({
    required this.uin,
    required this.musicKey,
    this.loginType = 2,
    this.nickname = '',
    this.avatarUrl = '',
    this.isVip = false,
    this.vipStage = '',
  });

  final String uin;
  final String musicKey;

  /// 2 = QQ，1 = 微信。
  final int loginType;
  final String nickname;
  final String avatarUrl;
  final bool isVip;
  final String vipStage;

  bool get isValid => uin.trim().isNotEmpty && musicKey.trim().isNotEmpty;

  /// 请求 QQ 接口时使用的 Cookie；仅发送给 QQ 音乐 / QQ 登录域名。
  String get cookieHeader {
    final parts = <String>[
      'uin=$uin',
      'qqmusic_uin=$uin',
      'qqmusic_key=$musicKey',
      'qm_keyst=$musicKey',
      'tmeLoginType=$loginType',
    ];
    if (loginType == 1) parts.add('wxuin=$uin');
    return parts.join('; ');
  }

  QqCredential copyWith({
    String? uin,
    String? musicKey,
    int? loginType,
    String? nickname,
    String? avatarUrl,
    bool? isVip,
    String? vipStage,
  }) => QqCredential(
    uin: uin ?? this.uin,
    musicKey: musicKey ?? this.musicKey,
    loginType: loginType ?? this.loginType,
    nickname: nickname ?? this.nickname,
    avatarUrl: avatarUrl ?? this.avatarUrl,
    isVip: isVip ?? this.isVip,
    vipStage: vipStage ?? this.vipStage,
  );

  Map<String, dynamic> toJson() => {
    'version': 1,
    'uin': uin,
    'musicKey': musicKey,
    'loginType': loginType,
    'nickname': nickname,
    'avatarUrl': avatarUrl,
    'isVip': isVip,
    'vipStage': vipStage,
  };

  String toJsonString() => jsonEncode(toJson());

  static QqCredential? tryParse(String raw) {
    if (raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final map = decoded.cast<String, dynamic>();
      final uin = _cleanUin(map['uin']);
      final musicKey = _string(map['musicKey']);
      if (uin == null || musicKey == null) return null;
      final loginType = _int(map['loginType']) ?? 2;
      return QqCredential(
        uin: uin,
        musicKey: musicKey,
        loginType: loginType == 1 ? 1 : 2,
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

String? _cleanUin(Object? raw) {
  final value = _string(raw);
  if (value == null) return null;
  final cleaned = value.replaceFirst(RegExp(r'^[o0]+'), '');
  return cleaned.isEmpty ? null : cleaned;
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
