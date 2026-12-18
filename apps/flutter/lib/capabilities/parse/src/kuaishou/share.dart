import 'dart:convert';

import '../models.dart';
import '../shared/audio.dart';
import '../shared/codec.dart';
import '../shared/json_utils.dart';
import '../shared/quality.dart';
import 'url.dart';

typedef KuaishouPhotoNode = Map<String, dynamic>;

class VideoChoice {
  const VideoChoice({
    required this.url,
    required this.label,
    this.availableMaxHeight,
    this.availableMinHeight,
    this.width,
    this.height,
    this.codec,
    this.size,
  });

  final String url;
  final String label;
  final int? availableMaxHeight;
  final int? availableMinHeight;
  final int? width;
  final int? height;
  final String? codec;
  final int? size;

  Object? operator [](String key) {
    return switch (key) {
      'url' => url,
      'label' => label,
      'availableMaxHeight' => availableMaxHeight,
      'availableMinHeight' => availableMinHeight,
      _ => null,
    };
  }
}

Map<String, dynamic>? extractInitState(String html) {
  final marker = html.indexOf('window.INIT_STATE');
  if (marker < 0) return null;

  final brace = html.indexOf('{', marker);
  if (brace < 0) return null;

  final json = _sliceJsonObject(html, brace);
  if (json.isEmpty) return null;

  try {
    return asMap(jsonDecode(json));
  } catch (_) {
    return null;
  }
}

String _sliceJsonObject(String source, int start) {
  var depth = 0;
  var inString = false;
  var escaped = false;

  for (var index = start; index < source.length; index += 1) {
    final char = source.codeUnitAt(index);

    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (char == 0x5C) {
        escaped = true;
      } else if (char == 0x22) {
        inString = false;
      }
      continue;
    }

    if (char == 0x22) {
      inString = true;
      continue;
    }
    if (char == 0x7B) {
      depth += 1;
    } else if (char == 0x7D) {
      depth -= 1;
      if (depth == 0) return source.substring(start, index + 1);
    }
  }

  return '';
}

bool _isPhotoNode(Map<String, dynamic> node) {
  return node['photoId'] is String &&
      (node['photoType'] is String || node['caption'] is String);
}

Map<String, dynamic>? findPhotoNode(Object? value, [int depth = 0]) {
  if (value == null || depth > 12) return null;

  if (value is Map) {
    final node = asMap(value);
    if (node == null) return null;
    if (_isPhotoNode(node)) return node;
    for (final child in node.values) {
      final found = findPhotoNode(child, depth + 1);
      if (found != null) return found;
    }
    return null;
  }

  if (value is List) {
    for (final child in value) {
      final found = findPhotoNode(child, depth + 1);
      if (found != null) return found;
    }
  }

  return null;
}

Map<String, dynamic>? readPhoto(String html) {
  final state = extractInitState(html);
  if (state == null) return null;
  return findPhotoNode(state);
}

String? _allowedMediaUrl(String? value) {
  if (value == null || value.isEmpty) return null;
  final url = parseAbsoluteUrl(value);
  if (url == null) return null;
  return isKuaishouMediaHost(url.host) ? url.toString() : null;
}

String? _firstAllowedMediaUrl(List<String?> values) {
  for (final value in values) {
    final url = _allowedMediaUrl(value);
    if (url != null) return url;
  }
  return null;
}

String? _dimensionLabel(int? width, int? height) {
  if (width == null || width == 0 || height == null || height == 0) {
    return null;
  }
  return '$width×$height';
}

int? _publishedAtFrom(int? timestamp) {
  if (timestamp == null || timestamp <= 0) return null;
  return timestamp > 1000000000000 ? timestamp : timestamp * 1000;
}

List<String?> _urlEntries(Object? value) {
  final urls = <String?>[];
  for (final entry in asList(value)) {
    final url = asMap(entry)?['url'];
    urls.add(url is String ? url : null);
  }
  return urls;
}

/// 实况单图即使没有动图轨，也常带 soundtrack / ext_params.single.music
String? liveAudioUrl(KuaishouPhotoNode photo) {
  final direct = _firstAllowedMediaUrl(
    _urlEntries(asMap(photo['soundTrack'])?['audioUrls']),
  );
  if (direct != null) return direct;

  final single = asMap(asMap(photo['ext_params'])?['single']);
  final music = asStringOrNull(single?['music']);
  if (music == null || music.isEmpty) return null;
  if (RegExp(r'^https?://', caseSensitive: false).hasMatch(music)) {
    return _firstAllowedMediaUrl([music]);
  }

  for (final entry in asList(single?['musicCdnList'])) {
    final cdn = asStringOrNull(asMap(entry)?['cdn']);
    if (cdn == null || cdn.isEmpty) continue;
    final candidate = 'https://$cdn${music.startsWith('/') ? '' : '/'}$music';
    final parsed = parseAbsoluteUrl(candidate);
    if (parsed == null || !isKuaishouMediaHost(parsed.host)) continue;
    return candidate;
  }
  return null;
}

String? _pickCover(KuaishouPhotoNode photo) {
  final entries = <Object?>[
    ...asList(photo['coverUrls']),
    ...asList(photo['webpCoverUrls']),
  ];
  for (final entry in entries) {
    final url = asStringOrNull(asMap(entry)?['url']);
    if (url == null || url.isEmpty) continue;
    final preferred = preferredImageUrl(url);
    if (preferred != null) return preferred;
  }
  return null;
}

class _KuaishouRepresentation {
  const _KuaishouRepresentation({
    required this.url,
    required this.order,
    this.width,
    this.height,
    this.fileSize,
    this.videoCodec,
    this.qualityType,
  });

  final String url;
  final int order;
  final int? width;
  final int? height;
  final int? fileSize;
  final String? videoCodec;
  final String? qualityType;
}

VideoChoice? _fallbackVideoChoice(KuaishouPhotoNode photo) {
  final mainMvUrls = <String?>[];
  for (final item in asList(photo['mainMvUrls'])) {
    final url = asMap(item)?['url'];
    mainMvUrls.add(url is String ? url : null);
  }
  final fallback = _firstAllowedMediaUrl([
    asStringOrNull(photo['photoUrl']),
    ...mainMvUrls,
  ]);
  if (fallback == null) return null;
  return VideoChoice(
    url: fallback,
    label:
        _dimensionLabel(
          asIntOrNull(photo['width']),
          asIntOrNull(photo['height']),
        ) ??
        '视频',
    width: asIntOrNull(photo['width']),
    height: asIntOrNull(photo['height']),
  );
}

/// 列出 manifest 中的全部视频档位（含不同编码），按清晰度 / 编码优先级排序。
List<VideoChoice> collectVideoChoices(KuaishouPhotoNode photo) {
  final representations = <_KuaishouRepresentation>[];
  final seenUrls = <String>{};

  final manifest = asMap(photo['manifest']);
  for (final setValue in asList(manifest?['adaptationSet'])) {
    final set = asMap(setValue);
    if (set == null) continue;
    for (final representationValue in asList(set['representation'])) {
      final representation = asMap(representationValue);
      if (representation == null || asBool(representation['hidden'])) {
        continue;
      }
      final backupUrls = <String?>[];
      for (final item in asList(representation['backupUrl'])) {
        if (item is String) backupUrls.add(item);
      }
      final url = _firstAllowedMediaUrl([
        asStringOrNull(representation['url']),
        ...backupUrls,
      ]);
      if (url == null || !seenUrls.add(url)) continue;
      representations.add(
        _KuaishouRepresentation(
          url: url,
          order: representations.length,
          width: asIntOrNull(representation['width']),
          height: asIntOrNull(representation['height']),
          fileSize: asIntOrNull(representation['fileSize']),
          videoCodec: asStringOrNull(representation['videoCodec']),
          qualityType: asStringOrNull(representation['qualityType']),
        ),
      );
    }
  }

  if (representations.isEmpty) {
    final fallback = _fallbackVideoChoice(photo);
    return fallback == null ? const [] : [fallback];
  }

  final range = qualityRange([
    for (final item in representations)
      (width: item.width, height: item.height),
  ]);
  final sorted = [...representations]
    ..sort((left, right) {
      final bySide =
          shortSide(width: right.width, height: right.height) -
          shortSide(width: left.width, height: left.height);
      if (bySide != 0) return bySide;
      final byCodec = codecRank(left.videoCodec) - codecRank(right.videoCodec);
      if (byCodec != 0) return byCodec;
      final bySize = (right.fileSize ?? 0) - (left.fileSize ?? 0);
      if (bySize != 0) return bySize;
      return left.order - right.order;
    });

  return [
    for (final item in sorted)
      VideoChoice(
        url: item.url,
        label: (item.qualityType?.trim().isNotEmpty ?? false)
            ? item.qualityType!.trim()
            : (_dimensionLabel(item.width, item.height) ?? '视频'),
        availableMaxHeight: range?.max,
        availableMinHeight: range?.min,
        width: item.width,
        height: item.height,
        codec: item.videoCodec,
        size: item.fileSize,
      ),
  ];
}

VideoChoice? pickVideo(KuaishouPhotoNode photo, [int? maxHeight]) {
  final choices = collectVideoChoices(photo);
  if (choices.isEmpty) return null;
  if (maxHeight == null || maxHeight <= 0) return choices.first;
  final capped = <VideoChoice>[];
  for (final choice in choices) {
    final side = choice.width != null && choice.height != null
        ? shortSide(width: choice.width, height: choice.height)
        : 0;
    if (side > 0 && side <= maxHeight) capped.add(choice);
  }
  if (capped.isNotEmpty) return capped.first;
  final known = choices
      .where(
        (choice) =>
            choice.width != null &&
            choice.height != null &&
            shortSide(width: choice.width, height: choice.height) > 0,
      )
      .toList();
  if (known.isEmpty) return choices.first;
  final minSide = known
      .map((choice) => shortSide(width: choice.width, height: choice.height))
      .reduce((a, b) => a < b ? a : b);
  for (final choice in known) {
    if (shortSide(width: choice.width, height: choice.height) == minSide) {
      return choice;
    }
  }
  return choices.first;
}

String? _atlasImageUrl(String path, Map<String, dynamic>? atlas) {
  if (RegExp(r'^https?://', caseSensitive: false).hasMatch(path)) {
    return preferredImageUrl(path);
  }

  final hosts = <String>[];
  for (final item in asList(atlas?['cdnList'])) {
    final cdn = asStringOrNull(asMap(item)?['cdn']);
    if (cdn != null && cdn.isNotEmpty) hosts.add(cdn);
  }
  for (final item in asList(atlas?['cdn'])) {
    if (item is String && item.isNotEmpty) hosts.add(item);
  }

  for (final host in hosts) {
    final source = 'https://$host${path.startsWith('/') ? '' : '/'}$path';
    final parsed = parseAbsoluteUrl(source);
    if (parsed == null || !isKuaishouMediaHost(parsed.host)) continue;
    final url = preferredImageUrl(source);
    if (url != null) return url;
  }

  return null;
}

ResolvedMedia toResolvedMedia(
  KuaishouPhotoNode photo,
  String fallbackId, [
  int? maxHeight,
]) {
  final caption = (asStringOrNull(photo['caption']) ?? '').trim();
  final rawAuthor = asStringOrNull(photo['userName'])?.trim();
  final author = rawAuthor != null && rawAuthor.isNotEmpty ? rawAuthor : null;
  final title = caption.isNotEmpty
      ? caption
      : (author != null ? '$author的快手作品' : '快手作品 $fallbackId');
  final publishedAt = _publishedAtFrom(asIntOrNull(photo['timestamp']));
  final baseName = safeBaseName(title, 'kuaishou_$fallbackId');
  final cover = _pickCover(photo);
  final atlas = asMap(asMap(photo['ext_params'])?['atlas']);

  final seen = <String>{};
  final imagePaths = <String>[];
  for (final raw in asList(atlas?['list'])) {
    if (raw is! String || raw.trim().isEmpty) continue;
    if (!seen.add(raw)) continue;
    imagePaths.add(raw);
    if (imagePaths.length >= 40) break;
  }

  if (imagePaths.isNotEmpty) {
    final items = <MediaSource>[];
    for (var index = 0; index < imagePaths.length; index += 1) {
      final path = imagePaths[index];
      final source = _atlasImageUrl(path, atlas);
      if (source == null) continue;
      final sizes = asList(atlas?['size']);
      final size = index < sizes.length ? asMap(sizes[index]) : null;
      items.add(
        MediaSource(
          index: index,
          kind: MediaKind.image,
          label:
              _dimensionLabel(
                asIntOrNull(size?['w']),
                asIntOrNull(size?['h']),
              ) ??
              '图片 ${index + 1}',
          fileNameBase: '${baseName}_${index + 1}',
          source: source,
        ),
      );
    }

    return ResolvedMedia(
      platform: 'kuaishou',
      kind: 'images',
      title: title,
      desc: caption.isNotEmpty ? caption : null,
      author: author,
      cover: cover,
      publishedAt: publishedAt,
      items: items,
    );
  }

  if (photo['photoType'] == 'SINGLE_PICTURE') {
    final source = cover;
    if (source != null && source.isNotEmpty) {
      return ResolvedMedia(
        platform: 'kuaishou',
        kind: 'images',
        title: title,
        desc: caption.isNotEmpty ? caption : null,
        author: author,
        cover: cover,
        publishedAt: publishedAt,
        items: [
          MediaSource(
            index: 0,
            kind: MediaKind.image,
            label:
                _dimensionLabel(
                  asIntOrNull(photo['width']),
                  asIntOrNull(photo['height']),
                ) ??
                '图片 1',
            fileNameBase: baseName,
            source: source,
          ),
        ],
      );
    }
  }

  final videos = collectVideoChoices(photo);
  if (videos.isEmpty) {
    return ResolvedMedia(
      platform: 'kuaishou',
      kind: 'video',
      title: title,
      desc: caption.isNotEmpty ? caption : null,
      author: author,
      cover: cover,
      publishedAt: publishedAt,
      items: [],
    );
  }

  final directAudio = _firstAllowedMediaUrl(
    _urlEntries(asMap(photo['soundTrack'])?['audioUrls']),
  );

  int? durationMs;
  final rawDuration = photo['duration'];
  if (rawDuration is num && rawDuration > 0) {
    durationMs = rawDuration.toInt();
  } else {
    final rawExtraDuration = asMap(photo['ext_params'])?['video'];
    if (rawExtraDuration is num && rawExtraDuration > 0) {
      durationMs = rawExtraDuration.toInt();
    }
  }

  final first = videos.first;
  var maxAvailable = 0;
  for (final item in videos) {
    if (item.width == null || item.height == null) continue;
    final side = shortSide(width: item.width, height: item.height);
    if (side > maxAvailable) maxAvailable = side;
  }
  final qualityFallback =
      maxHeight != null &&
      maxHeight != 0 &&
      maxAvailable > 0 &&
      maxHeight > maxAvailable;

  final items = <MediaSource>[];
  for (var index = 0; index < videos.length; index += 1) {
    final video = videos[index];
    items.add(
      MediaSource(
        index: index,
        kind: MediaKind.video,
        label: video.label,
        fileNameBase: baseName,
        source: video.url,
        width: video.width,
        height: video.height,
        codec: video.codec,
        size: video.size,
      ),
    );
  }
  items.add(
    MediaSource(
      index: videos.length,
      kind: MediaKind.audio,
      label: directAudio != null ? directAudioLabel : extractedAudioLabel,
      fileNameBase: '${baseName}_音频',
      source: directAudio ?? first.url,
      audioDirect: directAudio != null,
      extractFromBase: baseName,
      extractVideoSource: first.url,
    ),
  );

  return ResolvedMedia(
    platform: 'kuaishou',
    kind: 'video',
    title: title,
    desc: caption.isNotEmpty ? caption : null,
    author: author,
    cover: cover,
    durationMs: durationMs,
    publishedAt: publishedAt,
    qualityFallback: qualityFallback,
    items: items,
  );
}
