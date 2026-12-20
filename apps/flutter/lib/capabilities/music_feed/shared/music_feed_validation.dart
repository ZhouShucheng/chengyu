import 'dart:convert';

import '../music_feed_types.dart';

/// 校验推荐服务地址：只允许 HTTPS；本机联调允许 localhost / 127.0.0.1。
String? validateMusicFeedBaseUrl(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return '请填写服务地址';
  final uri = Uri.tryParse(value);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) return '服务地址格式不正确';
  if (uri.userInfo.isNotEmpty) return '服务地址不能包含账号信息';
  if (uri.hasQuery || uri.hasFragment) return '服务地址不能带查询参数或片段';
  if (uri.scheme == 'https') return null;
  if (uri.scheme == 'http' && _isLoopback(uri.host)) return null;
  return '服务地址必须使用 HTTPS（本机联调可用 localhost）';
}

/// 校验媒体 / 封面地址：拒绝 file、javascript 等非网络地址。
String? validateMusicFeedMediaUrl(String raw, {required String label}) {
  final value = raw.trim();
  if (value.isEmpty) return '$label不能为空';
  final uri = Uri.tryParse(value);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) return '$label格式不正确';
  if (uri.scheme == 'https') return null;
  if (uri.scheme == 'http' && _isLoopback(uri.host)) return null;
  return '$label必须使用 HTTPS';
}

bool _isLoopback(String host) {
  final lower = host.toLowerCase();
  return lower == 'localhost' || lower == '127.0.0.1' || lower == '::1';
}

String? musicFeedString(Object? raw) {
  if (raw is! String) return null;
  final value = raw.trim();
  return value.isEmpty ? null : value;
}

DateTime? parseMusicFeedDate(Object? raw) {
  if (raw is! String || raw.trim().isEmpty) return null;
  return DateTime.tryParse(raw.trim());
}

Map<String, String> parseMusicFeedHeaders(Object? raw) {
  if (raw == null) return const {};
  if (raw is! Map) {
    throw const MusicFeedException('BAD_RESPONSE', '播放请求头格式不正确');
  }
  if (raw.length > 32) {
    throw const MusicFeedException('BAD_RESPONSE', '播放请求头数量过多');
  }
  final headers = <String, String>{};
  for (final entry in raw.entries) {
    final name = entry.key;
    final value = entry.value;
    if (name is! String ||
        name.trim().isEmpty ||
        value is! String ||
        name.contains('\n') ||
        name.contains('\r') ||
        value.contains('\n') ||
        value.contains('\r')) {
      throw const MusicFeedException('BAD_RESPONSE', '播放请求头格式不正确');
    }
    headers[name.trim()] = value;
  }
  return headers;
}

String feedHttpFailureMessage(
  int status, {
  String authMessage = '鉴权失败，请检查访问 Token',
  String notFoundMessage = '接口地址不存在，请检查服务地址',
  String serverMessage = '推荐服务暂时不可用，请稍后重试',
  String fallbackPrefix = '请求失败',
}) => switch (status) {
  401 || 403 => authMessage,
  404 => notFoundMessage,
  408 => '推荐服务响应超时，请稍后重试',
  429 => '请求过于频繁，请稍后重试',
  >= 500 => serverMessage,
  _ => '$fallbackPrefix（$status）',
};

Map<String, dynamic> decodeMusicFeedObject(
  String body, {
  String invalidJsonMessage = '推荐服务响应不是合法 JSON',
  String invalidShapeMessage = '推荐服务响应格式不正确',
}) {
  Object? decoded;
  try {
    decoded = jsonDecode(body);
  } catch (_) {
    throw MusicFeedException('BAD_RESPONSE', invalidJsonMessage);
  }
  if (decoded is! Map) {
    throw MusicFeedException('BAD_RESPONSE', invalidShapeMessage);
  }
  return decoded.cast<String, dynamic>();
}
