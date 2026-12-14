/// 账号资料展示与输入格式化：大陆手机号规范化、邮箱 / 电话遮罩。
library;

final _mainlandMobile = RegExp(r'^1[3-9]\d{9}$');
final _phoneNoise = RegExp(r'[\s\-()]');

/// 去掉空格、横线、括号，并剥掉可选的 +86 / 86 前缀。
String normalizeMainlandPhone(String value) {
  var digits = value.trim().replaceAll(_phoneNoise, '');
  if (digits.startsWith('+86')) {
    digits = digits.substring(3);
  } else if (digits.startsWith('86') && digits.length == 13) {
    digits = digits.substring(2);
  }
  return digits;
}

bool isMainlandMobile(String value) =>
    _mainlandMobile.hasMatch(normalizeMainlandPhone(value));

/// 11 位手机号保留前 3 后 2，中间用等量 `*` 替换。
String maskPhone(String value) {
  final digits = normalizeMainlandPhone(value);
  if (digits.isEmpty) return '';
  if (digits.length >= 5) {
    return '${digits.substring(0, 3)}'
        '${'*' * (digits.length - 5)}'
        '${digits.substring(digits.length - 2)}';
  }
  return '*' * digits.length;
}

/// 邮箱本地部分保留首尾；长地址保留前 4 后 4，短地址保留首尾各 1。
String maskEmail(String value) {
  final at = value.indexOf('@');
  if (at <= 0) return value;
  final local = value.substring(0, at);
  final domain = value.substring(at);
  if (local.length <= 8) {
    if (local.length < 3) return '${'*' * local.length}$domain';
    return '${local[0]}'
        '${'*' * (local.length - 2)}'
        '${local[local.length - 1]}$domain';
  }
  return '${local.substring(0, 4)}'
      '${'*' * (local.length - 8)}'
      '${local.substring(local.length - 4)}$domain';
}
