import 'dart:convert';

import '../../music_feed_types.dart';
import '../../shared/music_feed_lrc.dart';

/// 解析 QQ 音乐 LRC 歌词为行级时间轴。
MusicFeedLyrics? parseQqLrc(String raw) => parseMusicFeedLrc(raw);

/// QQ 主歌词接口可能返回 Base64 编码的 LRC；解码失败时按原文处理。
String decodeQqLyricPayload(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  if (trimmed.contains('[')) return trimmed;
  try {
    final decoded = utf8.decode(base64Decode(trimmed));
    if (decoded.contains('[')) return decoded;
  } catch (_) {
    // 保留原文
  }
  return trimmed;
}
