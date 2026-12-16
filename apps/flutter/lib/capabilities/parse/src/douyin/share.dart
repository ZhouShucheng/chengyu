import 'dart:convert';

import '../models.dart';
import '../shared/audio.dart';
import '../shared/json_utils.dart';
import 'url.dart';

typedef DouyinItem = Map<String, dynamic>;

String _sliceJsonObject(String source, int start) {
  var depth = 0;
  var inString = false;
  var escaped = false;

  for (var index = start; index < source.length; index += 1) {
    final char = source[index];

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
      continue;
    }
    if (char == '{') {
      depth += 1;
    } else if (char == '}') {
      depth -= 1;
      if (depth == 0) return source.substring(start, index + 1);
    }
  }

  return '';
}

Map<String, dynamic>? extractRouterData(String html) {
  final marker = html.indexOf('_ROUTER_DATA');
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

DouyinItem? readShareItem(String html, String expectedKind) {
  final data = extractRouterData(html);
  final loaderData = asMap(data?['loaderData']);
  if (loaderData == null) return null;

  final preferred =
      '${expectedKind == 'unknown' ? 'video' : expectedKind}_(id)/page';
  final keys = [preferred, ...loaderData.keys.where((key) => key != preferred)];

  for (final key in keys) {
    if (!key.endsWith('_(id)/page')) continue;
    final page = asMap(loaderData[key]);
    final videoInfoRes = asMap(page?['videoInfoRes']);
    final items = asList(videoInfoRes?['item_list']);
    final item = items.isNotEmpty ? asMap(items[0]) : null;
    if (item != null) return item;
  }

  return null;
}

String? _firstString(Object? value) {
  final list = asList(value);
  if (list.isEmpty) return null;
  return asStringOrNull(list[0]);
}

ResolvedMedia toResolvedMedia(
  DouyinItem item,
  String fallbackId, [
  int? maxHeight,
]) {
  final author = asStringOrNull(asMap(item['author'])?['nickname'])?.trim();
  final desc = (asStringOrNull(item['desc']) ?? '').trim();
  final title = desc.isNotEmpty
      ? desc
      : (author != null && author.isNotEmpty
            ? '$author的抖音作品'
            : '抖音作品 $fallbackId');
  final fallbackName = 'douyin_$fallbackId';
  final baseName = safeBaseName(title, fallbackName);

  final images = asList(item['images'])
      .map(asMap)
      .whereType<Map<String, dynamic>>()
      .where((image) => asList(image['url_list']).isNotEmpty)
      .take(40)
      .toList();
  final video = asMap(item['video']);
  final playAddr = asMap(video?['play_addr']);
  final uri = asStringOrNull(playAddr?['uri']);
  final videoCover = _firstString(asMap(video?['cover'])?['url_list']);
  final imageCover = images.isNotEmpty
      ? _firstString(images[0]['url_list'])
      : null;
  final cover = videoCover ?? imageCover;
  final createTime = asIntOrNull(item['create_time']);
  final publishedAt = createTime != null && createTime > 0
      ? createTime * 1000
      : null;

  final items = <MediaSource>[];

  if (images.isNotEmpty) {
    for (var index = 0; index < images.length; index += 1) {
      final image = images[index];
      final url = _firstString(image['url_list']);
      if (url == null || url.isEmpty) continue;
      final width = asIntOrNull(image['width']);
      final height = asIntOrNull(image['height']);
      items.add(
        MediaSource(
          index: index,
          kind: MediaKind.image,
          label: width != null && width != 0 && height != null && height != 0
              ? '$width×$height'
              : '图片 ${index + 1}',
          fileNameBase: '${baseName}_${index + 1}',
          source: url,
        ),
      );
    }

    return ResolvedMedia(
      platform: 'douyin',
      kind: 'images',
      title: title,
      desc: desc,
      author: author,
      cover: cover,
      publishedAt: publishedAt,
      items: items,
    );
  }

  if (uri == null || uri.isEmpty) {
    return ResolvedMedia(
      platform: 'douyin',
      kind: 'video',
      title: title,
      desc: desc,
      author: author,
      cover: cover,
      publishedAt: publishedAt,
      items: items,
    );
  }

  items.add(
    MediaSource(
      index: 0,
      kind: MediaKind.video,
      label: '待下载',
      fileNameBase: baseName,
      source: uri,
      maxHeight: maxHeight,
    ),
  );
  items.add(
    MediaSource(
      index: 1,
      kind: MediaKind.audio,
      label: extractedAudioLabel,
      fileNameBase: '${baseName}_音频',
      source: uri,
      extractFromBase: baseName,
      maxHeight: maxHeight,
    ),
  );

  return ResolvedMedia(
    platform: 'douyin',
    kind: 'video',
    title: title,
    desc: desc,
    author: author,
    cover: cover,
    durationMs: asIntOrNull(video?['duration']),
    publishedAt: publishedAt,
    items: items,
  );
}
