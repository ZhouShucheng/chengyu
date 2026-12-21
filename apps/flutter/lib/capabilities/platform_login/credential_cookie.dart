import 'platform_login_types.dart';

const int _maxCredentialLength = 8192;
final RegExp _cookieName = RegExp(r'^[A-Za-z0-9_.\-]+$');
final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');
final RegExp _whitespace = RegExp(r'\s');

/// 规范化手动导入的 Cookie 登录信息。
///
/// 支持完整 Cookie 头、带 `Cookie:` 前缀、`sessionid=...` 或单独的
/// `sessionid` 值；统一输出 `name=value; name=value` 形式，不包含尾部分号。
/// 缺少 [requiredCookie] 或包含非法字符时抛出 [PlatformLoginException]。
String normalizeCookieCredential(
  String raw, {
  String requiredCookie = 'sessionid',
}) {
  var text = raw.trim();
  if (text.isEmpty) {
    throw const PlatformLoginException('INVALID_CREDENTIAL', '请粘贴登录信息');
  }
  if (text.length > _maxCredentialLength * 2) {
    throw const PlatformLoginException('INVALID_CREDENTIAL', '登录信息过长，请重新复制');
  }
  text = text
      .replaceFirst(RegExp(r'^cookie\s*:', caseSensitive: false), '')
      .trim();
  if (text.isEmpty) {
    throw const PlatformLoginException('INVALID_CREDENTIAL', '请粘贴登录信息');
  }
  text = text
      .replaceAll('\r\n', ';')
      .replaceAll('\n', ';')
      .replaceAll('\r', ';')
      .trim();
  if (_controlChars.hasMatch(text)) {
    throw const PlatformLoginException('INVALID_CREDENTIAL', '登录信息格式不正确，请重新复制');
  }
  if (!text.contains('=') && !text.contains(';')) {
    if (_whitespace.hasMatch(text)) {
      throw const PlatformLoginException(
        'INVALID_CREDENTIAL',
        '登录信息格式不正确，请重新复制',
      );
    }
    final credential = '$requiredCookie=$text';
    if (credential.length > _maxCredentialLength) {
      throw const PlatformLoginException('INVALID_CREDENTIAL', '登录信息过长，请重新复制');
    }
    return credential;
  }
  final pairs = <String, String>{};
  for (final rawPart in text.split(';')) {
    final part = rawPart.trim();
    if (part.isEmpty) continue;
    final eq = part.indexOf('=');
    if (eq <= 0) {
      throw const PlatformLoginException(
        'INVALID_CREDENTIAL',
        '登录信息格式不正确，请重新复制',
      );
    }
    final name = part.substring(0, eq).trim();
    var value = part.substring(eq + 1).trim();
    if (!_cookieName.hasMatch(name)) {
      throw const PlatformLoginException(
        'INVALID_CREDENTIAL',
        '登录信息格式不正确，请重新复制',
      );
    }
    if (value.length >= 2 &&
        ((value.startsWith('"') && value.endsWith('"')) ||
            (value.startsWith("'") && value.endsWith("'")))) {
      value = value.substring(1, value.length - 1).trim();
    }
    if (value.isEmpty ||
        _controlChars.hasMatch(value) ||
        _whitespace.hasMatch(value)) {
      throw const PlatformLoginException(
        'INVALID_CREDENTIAL',
        '登录信息格式不正确，请重新复制',
      );
    }
    pairs[name] = value;
  }
  String? requiredValue;
  for (final entry in pairs.entries) {
    if (entry.key.toLowerCase() == requiredCookie.toLowerCase()) {
      requiredValue = entry.value;
      break;
    }
  }
  if (requiredValue == null || requiredValue.isEmpty) {
    throw PlatformLoginException(
      'INVALID_CREDENTIAL',
      '登录信息中缺少 $requiredCookie，请重新复制完整 Cookie',
    );
  }
  final normalized = pairs.entries
      .map((entry) => '${entry.key}=${entry.value}')
      .join('; ');
  if (normalized.length > _maxCredentialLength) {
    throw const PlatformLoginException('INVALID_CREDENTIAL', '登录信息过长，请重新复制');
  }
  return normalized;
}

/// 与 [normalizeCookieCredential] 相同，但无效时返回 null。
String? tryNormalizeCookieCredential(
  String raw, {
  String requiredCookie = 'sessionid',
}) {
  try {
    return normalizeCookieCredential(raw, requiredCookie: requiredCookie);
  } on PlatformLoginException {
    return null;
  }
}
