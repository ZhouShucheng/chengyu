import 'dart:convert';

import '../models.dart';
import '../shared/audio.dart';
import '../shared/cover.dart';
import '../shared/json_utils.dart';
import '../shared/quality.dart';
import 'url.dart';

String? _jsonObjectAt(String text, int start) {
  var depth = 0;
  var inString = false;
  var escaped = false;
  for (var index = start; index < text.length; index += 1) {
    final char = text[index];
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (char == '\\') {
        escaped = true;
      } else if (char == '"') {
        inString = false;
      }
      continue;
    }
    if (char == '"') {
      inString = true;
    } else if (char == '{') {
      depth += 1;
    } else if (char == '}') {
      depth -= 1;
      if (depth == 0) return text.substring(start, index + 1);
    }
  }
  return null;
}

Map<String, dynamic>? extractJsonData(String html) {
  for (final marker in const ['global.jsonData', 'window.jsonData']) {
    var from = 0;
    while (from < html.length) {
      final index = html.indexOf(marker, from);
      if (index < 0) break;
      from = index + marker.length;
      var cursor = from;
      while (cursor < html.length && _isSpace(html[cursor])) {
        cursor += 1;
      }
      if (cursor >= html.length || html[cursor] != '=') continue;
      cursor += 1;
      while (cursor < html.length && _isSpace(html[cursor])) {
        cursor += 1;
      }
      if (cursor >= html.length || html[cursor] != '{') continue;
      final raw = _jsonObjectAt(html, cursor);
      if (raw == null) continue;
      try {
        final parsed = jsonDecode(raw);
        final map = asMap(parsed);
        if (map != null) return map;
      } catch (_) {
        // 继续找下一个 marker
      }
    }
  }
  return null;
}

bool _isSpace(String char) =>
    char == ' ' || char == '\n' || char == '\r' || char == '\t';

Map<String, dynamic>? readBaiduData(String html) {
  final payload = extractJsonData(html);
  return payload == null ? null : asMap(payload['data']);
}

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

String? _allowedMediaUrl(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final parsed = parseAbsoluteUrl(normalizeMediaUrl(raw));
  if (parsed == null || !isBaiduMediaHost(parsed.host)) return null;
  return parsed.toString();
}

({int width, int height})? _parseVideoDims(Object? raw) {
  final text = _text(raw);
  final match =
      RegExp(r'^(\d+)\$\$(\d+)$').firstMatch(text) ??
      RegExp(r'^(\d+)[^\d]+(\d+)$').firstMatch(text);
  if (match == null) return null;
  final width = int.tryParse(match.group(1)!) ?? 0;
  final height = int.tryParse(match.group(2)!) ?? 0;
  if (width <= 0 || height <= 0) return null;
  return (width: width, height: height);
}

class _VideoChoice {
  const _VideoChoice({
    required this.source,
    required this.label,
    this.width,
    this.height,
    this.size,
  });

  final String source;
  final String label;
  final int? width;
  final int? height;
  final int? size;
}

ResolvedMedia _resolveVideo(
  Map<String, dynamic> data,
  String fallbackId,
  int? maxHeight,
) {
  final videoInfo = asMap(data['videoInfo']);
  if (videoInfo == null) {
    throw const ParseAppError('NO_MEDIA', '没有找到可下载的视频', 422);
  }

  final pageWidth =
      _number(data['videoWidth'])?.round() ??
      _number(videoInfo['width'])?.round();
  final pageHeight =
      _number(data['videoHeight'])?.round() ??
      _number(videoInfo['height'])?.round();
  final vertical =
      data['isVertical'] == true ||
      data['isVertical'] == '1' ||
      (pageWidth != null && pageHeight != null && pageHeight > pageWidth);

  ({int width, int height})? orient(int? width, int? height) {
    if (width == null || height == null || width <= 0 || height <= 0) {
      return null;
    }
    if (vertical && width > height) return (width: height, height: width);
    return (width: width, height: height);
  }

  final choices = <_VideoChoice>[];
  final seen = <String>{};
  for (final raw in asList(videoInfo['clarityArr'])) {
    final entry = asMap(raw);
    if (entry == null) continue;
    final source = _allowedMediaUrl(_text(entry['url']));
    if (source == null || seen.contains(source)) continue;
    seen.add(source);
    final parsedDims = _parseVideoDims(entry['vodVideoHW']);
    final dims = orient(
      parsedDims?.width ?? pageWidth,
      parsedDims?.height ?? pageHeight,
    );
    final sizeMb = _number(entry['videoSize']);
    final size = sizeMb != null && sizeMb > 0
        ? (sizeMb * 1024 * 1024).round()
        : null;
    choices.add(
      _VideoChoice(
        source: source,
        label:
            _dimensionLabel(dims?.width, dims?.height) ??
            (_text(entry['name']).isNotEmpty ? _text(entry['name']) : '视频'),
        width: dims?.width,
        height: dims?.height,
        size: size,
      ),
    );
  }

  final playSource = _allowedMediaUrl(_text(videoInfo['play_url']));
  if (playSource != null && !seen.contains(playSource)) {
    final dims =
        orient(
          _number(videoInfo['width'])?.round(),
          _number(videoInfo['height'])?.round(),
        ) ??
        orient(pageWidth, pageHeight);
    choices.add(
      _VideoChoice(
        source: playSource,
        label: _dimensionLabel(dims?.width, dims?.height) ?? '视频',
        width: dims?.width,
        height: dims?.height,
      ),
    );
    seen.add(playSource);
  }

  if (choices.isEmpty) {
    throw const ParseAppError('NO_MEDIA', '没有找到可下载的视频', 422);
  }

  final range = qualityRange([
    for (final choice in choices) (width: choice.width, height: choice.height),
  ]);
  if (maxHeight != null &&
      maxHeight > 0 &&
      range != null &&
      range.min > maxHeight) {
    throw const ParseAppError(
      'QUALITY_NOT_AVAILABLE',
      '没有这个低档位的画质，请选择更高档画质或默认',
      422,
    );
  }
  final pool = filterByMaxHeight(
    choices,
    maxHeight,
    (choice) => (width: choice.width, height: choice.height),
  );
  pool.sort((left, right) {
    final bySide =
        shortSide(width: right.width, height: right.height) -
        shortSide(width: left.width, height: left.height);
    if (bySide != 0) return bySide;
    return (right.size ?? 0) - (left.size ?? 0);
  });
  final chosen = pool.first;

  final titleText = _text(data['title']);
  final videoTitle = _text(videoInfo['title']);
  final title = titleText.isNotEmpty
      ? titleText
      : (videoTitle.isNotEmpty ? videoTitle : '百度视频 $fallbackId');
  final authorRec = asMap(data['author']);
  final authorText = _text(authorRec?['name']);
  final author = authorText.isEmpty ? null : authorText;
  final publishedAt = _timestampMs(
    _number(authorRec?['publish_time']) ?? _number(data['publish_time']),
  );
  final durationMs = _secondsMs(_number(videoInfo['duration']));
  final coverUrl = _allowedMediaUrl(_text(videoInfo['posterImage']));
  final cover = coverUrl != null && coverUrl.isNotEmpty ? coverUrl : null;
  final baseName = safeBaseName(title, 'baidu_$fallbackId');
  final qualityFallback =
      maxHeight != null &&
      maxHeight > 0 &&
      range != null &&
      maxHeight > range.max;
  final chosenSize = chosen.size;

  final resolved = ResolvedMedia(
    platform: 'baidu',
    kind: 'video',
    title: title,
    author: author,
    cover: cover,
    durationMs: durationMs,
    publishedAt: publishedAt,
    qualityFallback: qualityFallback,
    items: [
      MediaSource(
        index: 0,
        kind: MediaKind.video,
        label: chosen.label,
        fileNameBase: baseName,
        source: chosen.source,
        size: chosenSize != null && chosenSize > 0 ? chosenSize : null,
      ),
      MediaSource(
        index: 1,
        kind: MediaKind.audio,
        label: extractedAudioLabel,
        fileNameBase: '${baseName}_音频',
        source: chosen.source,
        extractFromBase: baseName,
        extractVideoSource: chosen.source,
      ),
    ],
  );
  resolved.coverCandidates = buildCoverCandidates(
    resolved,
    '${baseName}_封面',
    isBaiduMediaHost,
    options: CoverCandidateOptions(origins: cover != null ? [cover] : []),
  );
  return resolved;
}

({int width, int height})? _parseImageDims(Map<String, dynamic> record) {
  final original = asMap(record['original']);
  final width = _number(original?['width'])?.round();
  final height = _number(original?['height'])?.round();
  if (width != null && height != null && width > 0 && height > 0) {
    return (width: width, height: height);
  }
  final rate = _number(record['w_h_rate']);
  if (rate != null && rate > 0) {
    return (width: 1080, height: (1080 / rate).round());
  }
  return null;
}

ResolvedMedia _resolveDynamicImages(
  Map<String, dynamic> data,
  String fallbackId,
  bool direct,
) {
  final dt = asMap(asMap(data['content'])?['dt']);
  if (dt == null) {
    throw const ParseAppError('NO_MEDIA', '没有找到可下载的图片', 422);
  }

  final titleParts = <String>[
    for (final entry in asList(dt['title']))
      if (_text(asMap(entry)?['content']).isNotEmpty)
        _text(asMap(entry)?['content']),
  ];
  final endCard = asMap(data['playEndCard']);
  final joinedTitle = titleParts.join().trim();
  final title = joinedTitle.isNotEmpty
      ? joinedTitle
      : (_text(endCard?['title']).isNotEmpty
            ? _text(endCard?['title'])
            : (_text(data['meta_title']).isNotEmpty
                  ? _text(data['meta_title'])
                  : '百度动态 $fallbackId'));
  final authorRec = asMap(data['author']);
  final authorText = _text(authorRec?['name']);
  final author = authorText.isEmpty ? null : authorText;
  final publishedAt = _timestampMs(_number(authorRec?['publish_time']));
  final baseName = safeBaseName(title, 'baidu_$fallbackId');

  final seen = <String>{};
  final items = <MediaSource>[];
  for (final raw in asList(dt['image_items'])) {
    if (items.length >= 40) break;
    final entry = asMap(raw);
    if (entry == null) continue;
    final corsUrl = _allowedMediaUrl(_text(entry['image_url']));
    final fullUrl =
        cleanOriginalImageUrl(_text(entry['hd_image_url'])) ??
        cleanOriginalImageUrl(_text(asMap(entry['original'])?['url'])) ??
        corsUrl;
    final source = direct ? (corsUrl ?? fullUrl) : (fullUrl ?? corsUrl);
    if (source == null || seen.contains(source)) continue;
    seen.add(source);
    final backups = corsUrl != null && corsUrl != source
        ? <String>[corsUrl]
        : null;
    final dims = _parseImageDims(entry);
    final original = asMap(entry['original']);
    final size = _number(original?['size'])?.round();
    final label =
        _dimensionLabel(dims?.width, dims?.height) ?? '图片 ${items.length + 1}';
    items.add(
      MediaSource(
        index: items.length,
        kind: MediaKind.image,
        label: label,
        fileNameBase: '${baseName}_${items.length + 1}',
        source: source,
        fallbackSources: backups,
        size: size != null && size > 0 ? size : null,
      ),
    );
  }

  if (items.isEmpty) {
    throw const ParseAppError('NO_MEDIA', '没有找到可下载的图片', 422);
  }

  return ResolvedMedia(
    platform: 'baidu',
    kind: 'images',
    title: title,
    desc: joinedTitle.isNotEmpty ? joinedTitle : null,
    author: author,
    cover: items.first.source,
    publishedAt: publishedAt,
    items: items,
  );
}

List<Object?> _imageList(Object? value) {
  if (value is List) return value;
  final map = asMap(value);
  if (map == null) return const [];
  final keys = map.keys.toList();
  keys.sort((left, right) {
    final a = int.tryParse(left);
    final b = int.tryParse(right);
    if (a != null && b != null) return a.compareTo(b);
    if (a != null) return -1;
    if (b != null) return 1;
    return left.compareTo(right);
  });
  return [for (final key in keys) map[key]];
}

ResolvedMedia _resolveNewsImages(
  Map<String, dynamic> data,
  String fallbackId,
  bool direct,
) {
  final pageInfo = asMap(data['pageInfo']);
  if (pageInfo == null) {
    throw const ParseAppError('NO_MEDIA', '没有找到可下载的图片', 422);
  }
  final content = asMap(pageInfo['content']);
  final head = asMap(pageInfo['head']);
  final common = asMap(pageInfo['common']);
  final favorite = asMap(common?['favorite']);
  final attention = asMap(head?['attention']);

  final titleText = _text(common?['title']);
  final favoriteTitle = _text(favorite?['title']);
  final title = titleText.isNotEmpty
      ? titleText
      : (favoriteTitle.isNotEmpty ? favoriteTitle : '百度图文 $fallbackId');
  final authorName = _text(attention?['name']);
  final resourceName = _text(head?['resourcename']);
  final favoriteSource = _text(favorite?['source']);
  final authorText = authorName.isNotEmpty
      ? authorName
      : (resourceName.isNotEmpty ? resourceName : favoriteSource);
  final author = authorText.isEmpty ? null : authorText;
  final publishedAt = _timestampMs(
    _number(head?['updatetime']) ??
        _number(common?['publish_time']) ??
        _number(head?['publishtime']),
  );
  final baseName = safeBaseName(title, 'baidu_$fallbackId');

  final seen = <String>{};
  final items = <MediaSource>[];
  for (final raw in _imageList(content?['imglist'])) {
    if (items.length >= 40) break;
    final entry = asMap(raw);
    if (entry == null) continue;
    final original = asMap(entry['original']);
    final corsUrl = _allowedMediaUrl(_text(entry['url']));
    final originalUrl = cleanOriginalImageUrl(_text(original?['url']));
    final source = direct ? (corsUrl ?? originalUrl) : (originalUrl ?? corsUrl);
    if (source == null || seen.contains(source)) continue;
    seen.add(source);
    final backups = corsUrl != null && corsUrl != source
        ? <String>[corsUrl]
        : null;

    final origWidth = _number(original?['width'])?.round();
    final origHeight = _number(original?['height'])?.round();
    final imgWidth = _number(entry['width'])?.round();
    final imgHeight = _number(entry['height'])?.round();
    ({int width, int height})? dims;
    if (origWidth != null &&
        origWidth > 0 &&
        origHeight != null &&
        origHeight > 0) {
      dims = (width: origWidth, height: origHeight);
    } else if (origWidth != null &&
        origWidth > 0 &&
        imgWidth != null &&
        imgWidth > 0 &&
        imgHeight != null &&
        imgHeight > 0) {
      dims = (
        width: origWidth,
        height: (origWidth * imgHeight / imgWidth).round(),
      );
    } else if (imgWidth != null &&
        imgWidth > 0 &&
        imgHeight != null &&
        imgHeight > 0) {
      dims = (width: imgWidth, height: imgHeight);
    }
    final size =
        _number(original?['size'])?.round() ?? _number(entry['size'])?.round();
    final label =
        _dimensionLabel(dims?.width, dims?.height) ?? '图片 ${items.length + 1}';
    items.add(
      MediaSource(
        index: items.length,
        kind: MediaKind.image,
        label: label,
        fileNameBase: '${baseName}_${items.length + 1}',
        source: source,
        fallbackSources: backups,
        size: size != null && size > 0 ? size : null,
      ),
    );
  }

  if (items.isEmpty) {
    throw const ParseAppError('NO_MEDIA', '没有找到可下载的图片', 422);
  }

  return ResolvedMedia(
    platform: 'baidu',
    kind: 'images',
    title: title,
    author: author,
    cover: items.first.source,
    publishedAt: publishedAt,
    items: items,
  );
}

ResolvedMedia toResolvedMedia(
  Map<String, dynamic> data, {
  String fallbackId = 'baidu',
  int? maxHeight,
  bool direct = false,
}) {
  if (asMap(data['pageInfo']) != null) {
    return _resolveNewsImages(data, fallbackId, direct);
  }
  if (asMap(asMap(data['content'])?['dt']) != null) {
    return _resolveDynamicImages(data, fallbackId, direct);
  }
  if (asMap(data['videoInfo']) != null) {
    return _resolveVideo(data, fallbackId, maxHeight);
  }
  throw const ParseAppError('NO_MEDIA', '没有找到可下载的视频或图片', 422);
}
