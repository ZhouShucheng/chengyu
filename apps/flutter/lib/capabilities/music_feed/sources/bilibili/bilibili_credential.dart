import 'dart:convert';

/// B 站音乐登录凭据：只保存在本机保险库 `platform_login:bilibili`，
/// 不打印、不回显；与解析页原有的 B 站 Cookie 互不影响。
///
/// 写收藏夹需要 `SESSDATA` 与 `bili_jct`（CSRF）；`DedeUserID` 缺失时可由
/// 账号资料接口补齐。
class BilibiliCredential {
  const BilibiliCredential({
    required this.sessData,
    required this.biliJct,
    this.dedeUserId = '',
    this.dedeUserIdCkMd5 = '',
    this.sid = '',
    this.mid = '',
    this.nickname = '',
    this.avatarUrl = '',
    this.isVip = false,
    this.vipStage = '',
  });

  final String sessData;
  final String biliJct;
  final String dedeUserId;
  final String dedeUserIdCkMd5;
  final String sid;

  /// 账号 UID；用于读取收藏夹列表。
  final String mid;
  final String nickname;
  final String avatarUrl;
  final bool isVip;
  final String vipStage;

  bool get isValid => sessData.trim().isNotEmpty;

  /// 写操作（收藏 / 加歌单 / 新建收藏夹）需要 CSRF。
  bool get isComplete => isValid && biliJct.trim().isNotEmpty;

  String get cookieHeader {
    final parts = <String>[
      'SESSDATA=${sessData.trim()}',
      if (biliJct.trim().isNotEmpty) 'bili_jct=${biliJct.trim()}',
      if (dedeUserId.trim().isNotEmpty) 'DedeUserID=${dedeUserId.trim()}',
      if (dedeUserIdCkMd5.trim().isNotEmpty)
        'DedeUserID__ckMd5=${dedeUserIdCkMd5.trim()}',
      if (sid.trim().isNotEmpty) 'sid=${sid.trim()}',
    ];
    return parts.join('; ');
  }

  BilibiliCredential copyWith({
    String? sessData,
    String? biliJct,
    String? dedeUserId,
    String? dedeUserIdCkMd5,
    String? sid,
    String? mid,
    String? nickname,
    String? avatarUrl,
    bool? isVip,
    String? vipStage,
  }) => BilibiliCredential(
    sessData: sessData ?? this.sessData,
    biliJct: biliJct ?? this.biliJct,
    dedeUserId: dedeUserId ?? this.dedeUserId,
    dedeUserIdCkMd5: dedeUserIdCkMd5 ?? this.dedeUserIdCkMd5,
    sid: sid ?? this.sid,
    mid: mid ?? this.mid,
    nickname: nickname ?? this.nickname,
    avatarUrl: avatarUrl ?? this.avatarUrl,
    isVip: isVip ?? this.isVip,
    vipStage: vipStage ?? this.vipStage,
  );

  Map<String, dynamic> toJson() => {
    'version': 1,
    'sessData': sessData,
    'biliJct': biliJct,
    'dedeUserId': dedeUserId,
    'dedeUserIdCkMd5': dedeUserIdCkMd5,
    'sid': sid,
    'mid': mid,
    'nickname': nickname,
    'avatarUrl': avatarUrl,
    'isVip': isVip,
    'vipStage': vipStage,
  };

  String toJsonString() => jsonEncode(toJson());

  static BilibiliCredential? tryParse(String raw) {
    if (raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final map = decoded.cast<String, dynamic>();
      final sessData = _string(map['sessData']);
      final biliJct = _string(map['biliJct']);
      if (sessData == null || biliJct == null) return null;
      return BilibiliCredential(
        sessData: sessData,
        biliJct: biliJct,
        dedeUserId: _string(map['dedeUserId']) ?? '',
        dedeUserIdCkMd5: _string(map['dedeUserIdCkMd5']) ?? '',
        sid: _string(map['sid']) ?? '',
        mid: _string(map['mid']) ?? '',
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
