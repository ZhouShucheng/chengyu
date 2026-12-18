import '../models.dart';
import '../shared/audio.dart';
import '../shared/cover.dart';
import '../shared/json_utils.dart';
import '../shared/quality.dart';
import 'url.dart';

num? _number(Object? value) {
  if (value is num) return value;
  if (value is String) return num.tryParse(value.trim());
  return null;
}

String _text(Object? value) => value is String ? value.trim() : '';

int? _timestampMs(num? value) {
  if (value == null || value <= 0) return null;
  final raw = value.toDouble();
  return raw < 1000000000000 ? (raw * 1000).round() : raw.round();
}

int? _secondsMs(num? value) {
  if (value == null || value <= 0) return null;
  return (value * 1000).round();
}

String? _dimensionLabel(num? width, num? height) {
  if (width == null || height == null || width <= 0 || height <= 0) {
    return null;
  }
  return '${width.round()}×${height.round()}';
}

const Map<String, int> _months = {
  'jan': 0,
  'feb': 1,
  'mar': 2,
  'apr': 3,
  'may': 4,
  'jun': 5,
  'jul': 6,
  'aug': 7,
  'sep': 8,
  'oct': 9,
  'nov': 10,
  'dec': 11,
};

final RegExp _weiboDateRe = RegExp(
  r'^[A-Za-z]{3}\s+([A-Za-z]{3})\s+(\d{1,2})\s+(\d{2}):(\d{2}):(\d{2})\s+([+-])(\d{2})(\d{2})\s+(\d{4})$',
);

/// 微博 created_at 形如 `Wed Dec 16 14:58:04 +0800 2026`。
int? _parseWeiboDate(Object? value) {
  if (value is num) return _timestampMs(value);
  if (value is! String) return null;
  final text = value.trim();
  if (text.isEmpty) return null;
  if (RegExp(r'^\d+$').hasMatch(text)) {
    return _timestampMs(num.tryParse(text));
  }
  final match = _weiboDateRe.firstMatch(text);
  if (match == null) return null;
  final month = _months[match.group(1)!.toLowerCase()];
  if (month == null) return null;
  final day = int.parse(match.group(2)!);
  final hour = int.parse(match.group(3)!);
  final minute = int.parse(match.group(4)!);
  final second = int.parse(match.group(5)!);
  final sign = match.group(6) == '-' ? -1 : 1;
  final offsetMinutes =
      sign * (int.parse(match.group(7)!) * 60 + int.parse(match.group(8)!));
  final year = int.parse(match.group(9)!);
  final ms =
      DateTime.utc(
        year,
        month + 1,
        day,
        hour,
        minute,
        second,
      ).millisecondsSinceEpoch -
      offsetMinutes * 60000;
  return ms > 0 ? ms : null;
}

String _decodeEntities(String input) {
  return input.replaceAllMapped(
    RegExp(r'&(#x?[0-9a-f]+|[a-z]+);', caseSensitive: false),
    (match) {
      final code = match.group(1)!.toLowerCase();
      if (code == 'amp') return '&';
      if (code == 'lt') return '<';
      if (code == 'gt') return '>';
      if (code == 'quot') return '"';
      if (code == 'apos' || code == '#39') return "'";
      if (code == 'nbsp') return ' ';
      if (code.startsWith('#x')) {
        final parsed = int.tryParse(code.substring(2), radix: 16);
        return parsed == null || parsed < 0 || parsed > 0x10ffff
            ? match.group(0)!
            : String.fromCharCode(parsed);
      }
      if (code.startsWith('#')) {
        final parsed = int.tryParse(code.substring(1));
        return parsed == null || parsed < 0 || parsed > 0x10ffff
            ? match.group(0)!
            : String.fromCharCode(parsed);
      }
      return match.group(0)!;
    },
  );
}

String cleanWeiboText(String? raw) {
  if (raw == null || raw.isEmpty) return '';
  var text = raw.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
  text = text.replaceAll(RegExp(r'<[^>]*>'), '');
  text = _decodeEntities(text);
  return text
      .replaceAll(RegExp(r'[\u200b-\u200d\ufeff]'), '')
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r'\n\s*\n+'), '\n')
      .trim();
}

String _titleFromText(String text, String fallback) {
  final firstLine = text
      .split('\n')
      .map((line) => line.trim())
      .firstWhere((line) => line.isNotEmpty, orElse: () => '');
  if (firstLine.isEmpty) return fallback;
  return firstLine.length > 60 ? '${firstLine.substring(0, 60)}…' : firstLine;
}

({int? width, int? height}) _parseVideoDims(
  String source,
  String? labelHint,
  String? orientation,
) {
  try {
    final template = Uri.parse(source).queryParameters['template'];
    final match = template == null
        ? null
        : RegExp(r'^(\d+)x(\d+)', caseSensitive: false).firstMatch(template);
    if (match != null) {
      final width = int.parse(match.group(1)!);
      final height = int.parse(match.group(2)!);
      if (width > 0 && height > 0) {
        return (width: width, height: height);
      }
    }
  } catch (_) {
    // 忽略无法解析的地址，继续按标签兜底
  }
  final sideMatch = labelHint == null
      ? null
      : RegExp(r'(\d{3,4})\s*P', caseSensitive: false).firstMatch(labelHint);
  final side = sideMatch == null ? 0 : int.tryParse(sideMatch.group(1)!) ?? 0;
  if (side > 0) {
    if ((orientation ?? '').toLowerCase() == 'vertical') {
      return (width: side, height: (side * 16 / 9).round());
    }
    return (width: (side * 16 / 9).round(), height: side);
  }
  return (width: null, height: null);
}

class _VideoChoice {
  const _VideoChoice({
    required this.source,
    required this.label,
    this.width,
    this.height,
  });

  final String source;
  final String label;
  final int? width;
  final int? height;
}

List<_VideoChoice> _collectVideoChoices(
  Object? urls,
  String? streamUrl,
  String? orientation,
) {
  final choices = <_VideoChoice>[];
  final seen = <String>{};
  final seenResolutions = <String>{};
  void add(String? raw, [String? hint]) {
    final source = toWeiboMediaUrl(raw);
    if (source == null || seen.contains(source)) return;
    seen.add(source);
    final dims = _parseVideoDims(source, hint, orientation);
    final resolution = _dimensionLabel(dims.width, dims.height);
    if (resolution != null && !seenResolutions.add(resolution)) return;
    choices.add(
      _VideoChoice(
        source: source,
        label: resolution ?? (hint != null && hint.isNotEmpty ? hint : '视频'),
        width: dims.width,
        height: dims.height,
      ),
    );
  }

  final record = asMap(urls);
  if (record != null) {
    for (final entry in record.entries) {
      final value = entry.value;
      final url = _text(value).isNotEmpty
          ? _text(value)
          : _text(asMap(value)?['url']);
      if (url.isNotEmpty) add(url, entry.key);
    }
  }
  add(streamUrl, '视频');
  return choices;
}

ResolvedMedia _buildResolvedVideo({
  required String title,
  String? desc,
  String? author,
  String? coverRaw,
  int? publishedAt,
  int? durationMs,
  Object? urls,
  String? streamUrl,
  String? orientation,
  required String fallbackId,
  int? maxHeight,
}) {
  final choices = _collectVideoChoices(urls, streamUrl, orientation);
  if (choices.isEmpty) {
    throw const ParseAppError('NO_MEDIA', '没有找到可下载的视频', 422);
  }

  final range = qualityRange([
    for (final choice in choices) (width: choice.width, height: choice.height),
  ]);
  choices.sort((left, right) {
    final bySide =
        shortSide(width: right.width, height: right.height) -
        shortSide(width: left.width, height: left.height);
    if (bySide != 0) return bySide;
    return right.source.compareTo(left.source);
  });
  final chosen = choices.first;

  final resolvedTitle = title.isNotEmpty ? title : '微博视频 $fallbackId';
  final baseName = safeBaseName(resolvedTitle, 'weibo_$fallbackId');
  final qualityFallback =
      maxHeight != null &&
      maxHeight > 0 &&
      range != null &&
      maxHeight > range.max;
  final cover = toWeiboMediaUrl(coverRaw);
  final items = <MediaSource>[];
  for (var index = 0; index < choices.length; index += 1) {
    final choice = choices[index];
    items.add(
      MediaSource(
        index: index,
        kind: MediaKind.video,
        label: choice.label,
        fileNameBase: baseName,
        source: choice.source,
        width: choice.width,
        height: choice.height,
      ),
    );
  }
  items.add(
    MediaSource(
      index: choices.length,
      kind: MediaKind.audio,
      label: extractedAudioLabel,
      fileNameBase: '${baseName}_音频',
      source: chosen.source,
      extractFromBase: baseName,
      extractVideoSource: chosen.source,
    ),
  );

  final resolved = ResolvedMedia(
    platform: 'weibo',
    kind: 'video',
    title: resolvedTitle,
    desc: desc,
    author: author,
    cover: cover,
    durationMs: durationMs,
    publishedAt: publishedAt,
    qualityFallback: qualityFallback,
    items: items,
  );
  resolved.coverCandidates = buildCoverCandidates(
    resolved,
    '${baseName}_封面',
    isWeiboMediaHost,
    options: CoverCandidateOptions(origins: cover != null ? [cover] : const []),
  );
  return resolved;
}

bool _pageInfoIsVideo(Map<String, dynamic>? pageInfo) {
  if (pageInfo == null) return false;
  final type = _text(pageInfo['type']).toLowerCase();
  final objectType = _text(pageInfo['object_type']);
  return type == 'video' ||
      objectType == '11' ||
      asMap(pageInfo['urls']) != null ||
      asMap(pageInfo['media_info']) != null;
}

bool _hasWeiboMedia(Map<String, dynamic> data) {
  if (asList(data['pics']).any((entry) => asMap(entry) != null)) return true;
  return _pageInfoIsVideo(asMap(data['page_info']));
}

ResolvedMedia _statusVideo(
  Map<String, dynamic> data,
  Map<String, dynamic> pageInfo, {
  int? maxHeight,
  String fallbackId = 'weibo',
}) {
  final mediaInfo = asMap(pageInfo['media_info']);
  final streamUrlText = _text(mediaInfo?['stream_url']).isNotEmpty
      ? _text(mediaInfo?['stream_url'])
      : (_text(mediaInfo?['stream_url_hd']).isNotEmpty
            ? _text(mediaInfo?['stream_url_hd'])
            : _text(pageInfo['stream_url']));
  final duration =
      _number(mediaInfo?['duration']) ?? _number(pageInfo['duration']);
  final pageTitle = _text(pageInfo['page_title']).isNotEmpty
      ? _text(pageInfo['page_title'])
      : _text(pageInfo['title']);
  final text = cleanWeiboText(asStringOrNull(data['text']));
  final title = pageTitle.isNotEmpty
      ? pageTitle
      : _titleFromText(text, '微博视频 $fallbackId');
  final authorText = _text(asMap(data['user'])?['screen_name']);
  final coverRaw = _text(asMap(pageInfo['page_pic'])?['url']).isNotEmpty
      ? _text(asMap(pageInfo['page_pic'])?['url'])
      : (_text(data['bmiddle_pic']).isNotEmpty
            ? _text(data['bmiddle_pic'])
            : _text(data['thumbnail_pic']));
  return _buildResolvedVideo(
    title: title,
    author: authorText.isEmpty ? null : authorText,
    coverRaw: coverRaw.isEmpty ? null : coverRaw,
    publishedAt: _parseWeiboDate(data['created_at']),
    durationMs: _secondsMs(duration),
    urls: pageInfo['urls'],
    streamUrl: streamUrlText.isEmpty ? null : streamUrlText,
    orientation: _text(pageInfo['video_orientation']).isEmpty
        ? null
        : _text(pageInfo['video_orientation']),
    fallbackId: fallbackId,
    maxHeight: maxHeight,
  );
}

({int? width, int? height}) _imageDims(
  Map<String, dynamic> entry,
  Map<String, dynamic>? full,
) {
  final geo = asMap(full?['geo']) ?? asMap(entry['geo']);
  var width = _number(geo?['width'])?.round();
  var height = _number(geo?['height'])?.round();
  if (width == null || height == null || width <= 0 || height <= 0) {
    final original = asMap(entry['original']);
    width = width ?? _number(original?['width'])?.round();
    height = height ?? _number(original?['height'])?.round();
  }
  if (width != null && height != null && width > 0 && height > 0) {
    return (width: width, height: height);
  }
  return (width: null, height: null);
}

ResolvedMedia _statusImages(
  Map<String, dynamic> data,
  List<Object?> pics,
  String fallbackId,
) {
  final text = cleanWeiboText(asStringOrNull(data['text']));
  final title = _titleFromText(text, '微博图文 $fallbackId');
  final baseName = safeBaseName(title, 'weibo_$fallbackId');
  final authorText = _text(asMap(data['user'])?['screen_name']);
  final seen = <String>{};
  final items = <MediaSource>[];

  for (final raw in pics) {
    if (items.length >= 40) break;
    final entry = asMap(raw);
    if (entry == null) continue;
    final full =
        asMap(entry['large']) ??
        asMap(entry['largest']) ??
        asMap(entry['mw2000']) ??
        asMap(entry['original']);
    final fullUrl = _text(full?['url']).isNotEmpty
        ? _text(full?['url'])
        : (_text(entry['bmiddle_pic']).isNotEmpty
              ? _text(entry['bmiddle_pic'])
              : (_text(entry['thumbnail_pic']).isNotEmpty
                    ? _text(entry['thumbnail_pic'])
                    : _text(entry['url'])));
    final source = toWeiboMediaUrl(fullUrl);
    if (source == null || seen.contains(source)) continue;
    seen.add(source);

    final thumb = toWeiboMediaUrl(_text(entry['url']));
    final backups = thumb != null && thumb != source ? <String>[thumb] : null;
    final dims = _imageDims(entry, full);
    final original = asMap(entry['original']);
    final sizeValue =
        _number(original?['size'])?.round() ?? _number(full?['size'])?.round();
    final size = sizeValue != null && sizeValue > 0 ? sizeValue : null;
    items.add(
      MediaSource(
        index: items.length,
        kind: MediaKind.image,
        label:
            _dimensionLabel(dims.width, dims.height) ??
            '图片 ${items.length + 1}',
        fileNameBase: '${baseName}_${items.length + 1}',
        source: source,
        fallbackSources: backups,
        size: size,
      ),
    );
  }

  if (items.isEmpty) {
    throw const ParseAppError('NO_MEDIA', '没有找到可下载的图片', 422);
  }

  return ResolvedMedia(
    platform: 'weibo',
    kind: 'images',
    title: title,
    desc: text.isEmpty ? null : text,
    author: authorText.isEmpty ? null : authorText,
    cover: items.first.source,
    publishedAt: _parseWeiboDate(data['created_at']),
    items: items,
  );
}

ResolvedMedia resolveWeiboStatus(
  Map<String, dynamic> data, {
  String fallbackId = 'weibo',
  int? maxHeight,
}) {
  var holder = data;
  for (var depth = 0; depth < 4 && !_hasWeiboMedia(holder); depth += 1) {
    final retweeted = asMap(holder['retweeted_status']);
    if (retweeted == null) break;
    holder = retweeted;
  }

  final pageInfo = asMap(holder['page_info']);
  if (pageInfo != null && _pageInfoIsVideo(pageInfo)) {
    return _statusVideo(
      holder,
      pageInfo,
      maxHeight: maxHeight,
      fallbackId: fallbackId,
    );
  }
  final pics = asList(holder['pics']);
  if (pics.isNotEmpty) return _statusImages(holder, pics, fallbackId);
  throw const ParseAppError('NO_MEDIA', '没有找到可下载的视频或图片', 422);
}

ResolvedMedia resolveWeiboVideoInfo(
  Map<String, dynamic> info, {
  String fallbackId = 'weibo',
  int? maxHeight,
}) {
  final text = cleanWeiboText(asStringOrNull(info['text']));
  final titleText = _text(info['title']);
  final title = titleText.isNotEmpty
      ? titleText
      : _titleFromText(text, '微博视频 $fallbackId');
  final authorText = _text(info['author']).isNotEmpty
      ? _text(info['author'])
      : (_text(info['nickname']).isNotEmpty
            ? _text(info['nickname'])
            : _text(asMap(info['user'])?['screen_name']));
  final coverRaw = _text(info['cover_image']);
  final realDate = _number(info['real_date']);
  return _buildResolvedVideo(
    title: title,
    author: authorText.isEmpty ? null : authorText,
    coverRaw: coverRaw.isEmpty ? null : coverRaw,
    publishedAt: _timestampMs(realDate),
    durationMs: _secondsMs(_number(info['duration_time'])),
    urls: info['urls'],
    streamUrl: _text(info['stream_url']).isEmpty
        ? null
        : _text(info['stream_url']),
    orientation: _text(info['video_orientation']).isEmpty
        ? null
        : _text(info['video_orientation']),
    fallbackId: fallbackId,
    maxHeight: maxHeight,
  );
}
