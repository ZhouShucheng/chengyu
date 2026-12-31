/// 外挂字幕时间轴解析与校准（SRT / WebVTT / ASS 基础样式）。
///
/// 只用于用户主动挂载的外部字幕；内嵌字幕仍由原生播放器输出当前 cue。
class SubtitleTimelineCue {
  const SubtitleTimelineCue({
    required this.start,
    required this.end,
    required this.text,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.foregroundColor,
    this.backgroundColor,
  });

  final Duration start;
  final Duration end;
  final String text;
  final bool bold;
  final bool italic;
  final bool underline;
  final int? foregroundColor;
  final int? backgroundColor;

  @override
  bool operator ==(Object other) =>
      other is SubtitleTimelineCue &&
      other.start == start &&
      other.end == end &&
      other.text == text &&
      other.bold == bold &&
      other.italic == italic &&
      other.underline == underline &&
      other.foregroundColor == foregroundColor &&
      other.backgroundColor == backgroundColor;

  @override
  int get hashCode => Object.hash(
    start,
    end,
    text,
    bold,
    italic,
    underline,
    foregroundColor,
    backgroundColor,
  );
}

List<SubtitleTimelineCue> parseSubtitleTimeline(
  String content, {
  String? mimeType,
}) {
  final text = content
      .replaceFirst('\uFEFF', '')
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n');
  final type = (mimeType ?? '').toLowerCase();
  if (type.contains('ssa') ||
      type.contains('ass') ||
      text.contains('[Events]') ||
      text.contains('[Script Info]')) {
    return _parseAss(text);
  }
  if (text.trimLeft().startsWith('WEBVTT') || type.contains('vtt')) {
    return _parseVtt(text);
  }
  return _parseSrt(text);
}

List<SubtitleTimelineCue> activeSubtitleTimeline(
  List<SubtitleTimelineCue> cues,
  Duration position, {
  int delayMs = 0,
  double speed = 1,
}) {
  if (cues.isEmpty) return const [];
  final adjustedMs = ((position.inMilliseconds - delayMs) * speed).round();
  final result = <SubtitleTimelineCue>[];
  for (final cue in cues) {
    if (cue.start.inMilliseconds <= adjustedMs &&
        adjustedMs <= cue.end.inMilliseconds) {
      result.add(cue);
    }
  }
  return result;
}

Duration? _parseClock(String raw) {
  // SRT 使用 hh:mm:ss,mmm，WebVTT 允许省略小时（mm:ss.mmm）。
  final match = RegExp(r'(?:(\d{1,2}):)?(\d{1,2}):(\d{2})(?:[.,](\d{1,3}))?')
      .firstMatch(raw.trim());
  if (match == null) return null;
  final hours = match.group(1) == null ? 0 : int.parse(match.group(1)!);
  final minutes = int.parse(match.group(2)!);
  final seconds = int.parse(match.group(3)!);
  final fraction = match.group(4);
  final millis = fraction == null
      ? 0
      : int.parse(fraction.padRight(3, '0').substring(0, 3));
  return Duration(
    hours: hours,
    minutes: minutes,
    seconds: seconds,
    milliseconds: millis,
  );
}

Duration? _parseAssClock(String raw) {
  final match = RegExp(r'(\d{1,2}):(\d{2}):(\d{2})[.](\d{1,3})')
      .firstMatch(raw.trim());
  if (match == null) return null;
  final fraction = match.group(4)!;
  final millis = int.parse(fraction.padRight(3, '0').substring(0, 3));
  return Duration(
    hours: int.parse(match.group(1)!),
    minutes: int.parse(match.group(2)!),
    seconds: int.parse(match.group(3)!),
    milliseconds: millis,
  );
}

({Duration start, Duration end, String body})? _parseTiming(
  String timingLine,
  List<String> bodyLines,
) {
  if (!timingLine.contains('-->')) return null;
  final parts = timingLine.split('-->');
  if (parts.length != 2) return null;
  final start = _parseClock(parts[0]);
  final endToken = parts[1].trim().split(RegExp(r'\s+')).first;
  final end = _parseClock(endToken);
  if (start == null || end == null || end <= start) return null;
  final body = bodyLines.join('\n').trim();
  if (body.isEmpty) return null;
  return (start: start, end: end, body: body);
}

({String text, bool bold, bool italic, bool underline}) _stripMarkup(
  String raw, {
  bool ass = false,
}) {
  var bold = false;
  var italic = false;
  var underline = false;
  var text = raw;
  if (!ass) {
    bold = RegExp(r'<b>', caseSensitive: false).hasMatch(text);
    italic = RegExp(r'<i>', caseSensitive: false).hasMatch(text);
    underline = RegExp(r'<u>', caseSensitive: false).hasMatch(text);
    text = text.replaceAll(RegExp(r'<[^>]+>'), '');
  } else {
    for (final match in RegExp(r'\{([^}]*)\}').allMatches(raw)) {
      final tag = match.group(1) ?? '';
      if (RegExp(r'\\b1\b').hasMatch(tag) || tag.contains(r'\b1')) bold = true;
      if (tag.contains(r'\i1')) italic = true;
      if (tag.contains(r'\u1')) underline = true;
    }
    text = text.replaceAll(RegExp(r'\{[^}]*\}'), '');
    text = text
        .replaceAll(r'\N', '\n')
        .replaceAll(r'\n', '\n')
        .replaceAll(r'\h', ' ');
  }
  return (text: text.trim(), bold: bold, italic: italic, underline: underline);
}

List<SubtitleTimelineCue> _parseSrt(String content) {
  final cues = <SubtitleTimelineCue>[];
  final blocks = content.split(RegExp(r'\n\s*\n'));
  for (final block in blocks) {
    final lines = block
        .split('\n')
        .map((line) => line.trimRight())
        .where((line) => line.isNotEmpty)
        .toList();
    if (lines.isEmpty) continue;
    var timingIndex = lines.indexWhere((line) => line.contains('-->'));
    if (timingIndex < 0) continue;
    final timing = _parseTiming(
      lines[timingIndex],
      lines.sublist(timingIndex + 1),
    );
    if (timing == null) continue;
    final style = _stripMarkup(timing.body);
    if (style.text.isEmpty) continue;
    cues.add(
      SubtitleTimelineCue(
        start: timing.start,
        end: timing.end,
        text: style.text,
        bold: style.bold,
        italic: style.italic,
        underline: style.underline,
      ),
    );
  }
  cues.sort((a, b) => a.start.compareTo(b.start));
  return cues;
}

List<SubtitleTimelineCue> _parseVtt(String content) {
  final lines = content.split('\n');
  final cues = <SubtitleTimelineCue>[];
  var i = 0;
  while (i < lines.length) {
    final line = lines[i].trim();
    if (line.isEmpty ||
        line.startsWith('WEBVTT') ||
        line.startsWith('NOTE') ||
        line.startsWith('STYLE')) {
      i += 1;
      continue;
    }
    if (!line.contains('-->')) {
      i += 1;
      continue;
    }
    final body = <String>[];
    i += 1;
    while (i < lines.length && lines[i].trim().isNotEmpty) {
      body.add(lines[i].trimRight());
      i += 1;
    }
    final timing = _parseTiming(line, body);
    if (timing == null) continue;
    final style = _stripMarkup(timing.body);
    if (style.text.isEmpty) continue;
    cues.add(
      SubtitleTimelineCue(
        start: timing.start,
        end: timing.end,
        text: style.text,
        bold: style.bold,
        italic: style.italic,
        underline: style.underline,
      ),
    );
  }
  cues.sort((a, b) => a.start.compareTo(b.start));
  return cues;
}

List<SubtitleTimelineCue> _parseAss(String content) {
  final lines = content.split('\n');
  var inEvents = false;
  var columns = <String>[];
  final cues = <SubtitleTimelineCue>[];
  int? colorFromAss(String body) {
    final match = RegExp(r'\\1?c&H([0-9A-Fa-f]{6})&').firstMatch(body);
    if (match == null) return null;
    final bgr = int.tryParse(match.group(1)!, radix: 16);
    if (bgr == null) return null;
    final r = bgr & 0xFF;
    final g = (bgr >> 8) & 0xFF;
    final b = (bgr >> 16) & 0xFF;
    return 0xFF000000 | (r << 16) | (g << 8) | b;
  }

  for (final rawLine in lines) {
    final line = rawLine.trim();
    if (line.startsWith('[')) {
      inEvents = line.toLowerCase().startsWith('[events]');
      continue;
    }
    if (!inEvents) continue;
    if (line.toLowerCase().startsWith('format:')) {
      columns = line
          .substring(line.indexOf(':') + 1)
          .split(',')
          .map((item) => item.trim().toLowerCase())
          .toList();
      continue;
    }
    if (!line.toLowerCase().startsWith('dialogue:')) continue;
    final payload = line.substring(line.indexOf(':') + 1).trimLeft();
    final fields = payload.split(',');
    final startIndex = columns.isEmpty ? 1 : columns.indexOf('start');
    final endIndex = columns.isEmpty ? 2 : columns.indexOf('end');
    final textIndex = columns.isEmpty ? 9 : columns.indexOf('text');
    if (startIndex < 0 ||
        endIndex < 0 ||
        textIndex < 0 ||
        fields.length <= textIndex) {
      continue;
    }
    final start = _parseAssClock(fields[startIndex]);
    final end = _parseAssClock(fields[endIndex]);
    if (start == null || end == null || end <= start) continue;
    final rawBody = fields.sublist(textIndex).join(',');
    final style = _stripMarkup(rawBody, ass: true);
    if (style.text.isEmpty) continue;
    cues.add(
      SubtitleTimelineCue(
        start: start,
        end: end,
        text: style.text,
        bold: style.bold,
        italic: style.italic,
        underline: style.underline,
        foregroundColor: colorFromAss(rawBody),
      ),
    );
  }
  cues.sort((a, b) => a.start.compareTo(b.start));
  return cues;
}
