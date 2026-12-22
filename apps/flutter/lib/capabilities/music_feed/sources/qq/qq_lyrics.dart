import 'dart:convert';

import '../../music_feed_types.dart';

/// 解析 QQ 音乐 LRC 歌词为行级时间轴。
///
/// 支持一行多个时间标签、`[mm:ss.xx]` / `[mm:ss.xxx]` / `[mm:ss]` 以及
/// 忽略 `[ti:]` / `[ar:]` 等元数据标签；无时间轴的纯文本行不进入时间轴。
MusicFeedLyrics? parseQqLrc(String raw) {
  final text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  if (text.trim().isEmpty) return null;
  final timestamp = RegExp(r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]');
  final lines = <MusicFeedLyricLine>[];
  for (final rawLine in text.split('\n')) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    final matches = timestamp.allMatches(line).toList();
    if (matches.isEmpty) continue;
    final content = line.replaceAll(timestamp, '').trim();
    if (content.isEmpty) continue;
    for (final match in matches) {
      final minutes = int.tryParse(match.group(1) ?? '') ?? 0;
      final seconds = int.tryParse(match.group(2) ?? '') ?? 0;
      final fractionRaw = match.group(3) ?? '';
      var millis = 0;
      if (fractionRaw.isNotEmpty) {
        final normalized = fractionRaw.padRight(3, '0').substring(0, 3);
        millis = int.tryParse(normalized) ?? 0;
      }
      final start = Duration(
        minutes: minutes,
        seconds: seconds,
        milliseconds: millis,
      );
      lines.add(MusicFeedLyricLine(start: start, text: content));
    }
  }
  if (lines.isEmpty) return null;
  lines.sort((a, b) => a.start.compareTo(b.start));
  // 同一时间重复标签只保留一条。
  final deduped = <MusicFeedLyricLine>[];
  for (final line in lines) {
    if (deduped.isNotEmpty &&
        deduped.last.start == line.start &&
        deduped.last.text == line.text) {
      continue;
    }
    deduped.add(line);
  }
  for (var i = 0; i < deduped.length - 1; i += 1) {
    final current = deduped[i];
    final next = deduped[i + 1];
    if (next.start > current.start) {
      deduped[i] = MusicFeedLyricLine(
        start: current.start,
        duration: next.start - current.start,
        text: current.text,
      );
    }
  }
  return MusicFeedLyrics(lines: List.unmodifiable(deduped), type: 'lrc');
}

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
