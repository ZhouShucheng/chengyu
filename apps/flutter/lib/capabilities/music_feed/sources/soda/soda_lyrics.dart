import '../../music_feed_types.dart';

/// 解析汽水 `seo_track` / `track_v2` 里的歌词字段。
///
/// 歌词正文是 KRC 逐字格式（`[行起始ms,行时长ms]<逐字偏移,逐字时长,标记>字…`），
/// 第一版只保留行级时间轴与去掉逐字标签后的正文；没有正文或全部为空时返回 null。
MusicFeedLyrics? parseSodaLyrics(Map<String, dynamic> json) {
  final top = _map(json['lyric']);
  final seo = _map(json['seo_track']);
  final lyric = top ?? _map(seo?['lyric']);
  if (lyric == null) return null;
  final content = _string(lyric['content']);
  if (content == null || content.trim().isEmpty) return null;
  return parseSodaKrc(content, type: _string(lyric['type']) ?? '');
}

/// 解析 KRC（兼容普通 `[mm:ss.xx]` LRC 行）为行级歌词。
MusicFeedLyrics? parseSodaKrc(String content, {String type = 'krc'}) {
  final lines = <MusicFeedLyricLine>[];
  final lrcPattern = RegExp(
    r'^\[(\d{1,2}):(\d{2})(?:[.:](\d{1,3}))?\]\s*(.*)$',
  );
  final krcPattern = RegExp(r'^\[(\d+)(?:,(\d+))?\]\s*(.*)$');
  for (final rawLine in content.split('\n')) {
    final raw = rawLine.trim();
    if (raw.isEmpty) continue;
    var start = Duration.zero;
    Duration? duration;
    String? text;
    final krc = krcPattern.firstMatch(raw);
    if (krc != null) {
      final startMs = int.tryParse(krc.group(1)!);
      if (startMs == null || startMs < 0) continue;
      final durationMs = int.tryParse(krc.group(2) ?? '');
      start = Duration(milliseconds: startMs);
      if (durationMs != null && durationMs > 0) {
        duration = Duration(milliseconds: durationMs);
      }
      text = krc.group(3) ?? '';
    } else {
      final lrc = lrcPattern.firstMatch(raw);
      if (lrc == null) continue;
      final minutes = int.tryParse(lrc.group(1)!);
      final seconds = int.tryParse(lrc.group(2)!);
      if (minutes == null || seconds == null || seconds >= 60) continue;
      final fraction = lrc.group(3) ?? '';
      var millis = 0;
      if (fraction.isNotEmpty) {
        final padded = fraction.padRight(3, '0').substring(0, 3);
        millis = int.tryParse(padded) ?? 0;
      }
      start = Duration(
        minutes: minutes,
        seconds: seconds,
        milliseconds: millis,
      );
      text = lrc.group(4) ?? '';
    }
    final clean = _stripWordTags(text).trim();
    if (clean.isEmpty) continue;
    lines.add(
      MusicFeedLyricLine(start: start, duration: duration, text: clean),
    );
  }
  if (lines.isEmpty) return null;
  lines.sort((a, b) => a.start.compareTo(b.start));
  return MusicFeedLyrics(
    lines: List.unmodifiable(lines),
    type: type.trim().isEmpty ? 'krc' : type.trim(),
  );
}

String _stripWordTags(String value) => value.replaceAll(RegExp(r'<[^>]*>'), '');

Map<String, dynamic>? _map(Object? raw) {
  if (raw is! Map) return null;
  return raw.cast<String, dynamic>();
}

String? _string(Object? raw) {
  if (raw is! String) return null;
  final value = raw.trim();
  return value.isEmpty ? null : value;
}
