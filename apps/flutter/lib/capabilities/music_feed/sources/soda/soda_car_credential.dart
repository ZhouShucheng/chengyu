import 'dart:convert';

/// 汽水音乐车机 OAuth 凭据：只在本机保险库中保存，不打印、不回显。
///
/// 车机推荐流、账号库读取与互动操作共用同一份 ticket-guard 凭据。
class SodaCarCredential {
  const SodaCarCredential({
    required this.deviceId,
    required this.ticket,
    required this.guardKey,
    required this.guardCert,
    required this.guardTsSign,
    required this.accessCode,
    required this.openId,
    required this.userId,
    required this.expiresAt,
  });

  final String deviceId;
  final String ticket;
  final String guardKey;
  final String guardCert;
  final String guardTsSign;
  final String accessCode;
  final String openId;
  final String userId;
  final int expiresAt;

  SodaCarCredential copyWith({
    String? ticket,
    String? guardCert,
    String? guardTsSign,
    String? accessCode,
    String? openId,
    String? userId,
    int? expiresAt,
  }) => SodaCarCredential(
    deviceId: deviceId,
    ticket: ticket ?? this.ticket,
    guardKey: guardKey,
    guardCert: guardCert ?? this.guardCert,
    guardTsSign: guardTsSign ?? this.guardTsSign,
    accessCode: accessCode ?? this.accessCode,
    openId: openId ?? this.openId,
    userId: userId ?? this.userId,
    expiresAt: expiresAt ?? this.expiresAt,
  );

  Map<String, dynamic> toJson() => {
    'version': 1,
    'deviceId': deviceId,
    'ticket': ticket,
    'guardKey': guardKey,
    'guardCert': guardCert,
    'guardTsSign': guardTsSign,
    'accessCode': accessCode,
    'openId': openId,
    'userId': userId,
    'expiresAt': expiresAt,
  };

  String toJsonString() => jsonEncode(toJson());

  static SodaCarCredential? tryParse(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final map = decoded.cast<String, dynamic>();
      final deviceId = _string(map['deviceId']);
      final ticket = _string(map['ticket']);
      final guardKey = _string(map['guardKey']);
      final guardCert = _string(map['guardCert']);
      final guardTsSign = _string(map['guardTsSign']);
      final accessCode = _string(map['accessCode']);
      if (deviceId == null ||
          ticket == null ||
          guardKey == null ||
          guardCert == null ||
          guardTsSign == null ||
          accessCode == null) {
        return null;
      }
      return SodaCarCredential(
        deviceId: deviceId,
        ticket: ticket,
        guardKey: guardKey,
        guardCert: guardCert,
        guardTsSign: guardTsSign,
        accessCode: accessCode,
        openId: _string(map['openId']) ?? '',
        userId: _string(map['userId']) ?? '',
        expiresAt: _int(map['expiresAt']) ?? 0,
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

int? _int(Object? raw) {
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw.trim());
  return null;
}
