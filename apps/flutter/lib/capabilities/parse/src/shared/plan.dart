import '../models.dart';
import 'filename.dart';
import 'naming.dart';

Map<String, String> _bilibiliHeaders(MediaHost host) => {
  'referer': 'https://www.bilibili.com/',
  'user-agent': host.bilibiliUserAgent,
};

Map<String, String> _kuaishouHeaders(MediaHost host) => {
  'referer': 'https://www.kuaishou.com/',
  'user-agent': host.userAgent,
};

Map<String, String> _weiboHeaders(MediaHost host) => {
  'referer': 'https://weibo.com/',
  'user-agent': host.userAgent,
};

bool _isHttp(String? value) =>
    value != null &&
    RegExp(r'^https?://', caseSensitive: false).hasMatch(value);

Map<String, String>? _headersFor(String platform, MediaHost host) {
  if (platform == 'bilibili') return _bilibiliHeaders(host);
  if (platform == 'kuaishou') return _kuaishouHeaders(host);
  if (platform == 'weibo') return _weiboHeaders(host);
  // 抖音最终 CDN 拒绝任何 Referer，必须保持空。
  return null;
}

({int? width, int? height}) _dimensionsOf(String label) {
  final match = RegExp(r'^(\d+)×(\d+)$').firstMatch(label);
  if (match == null) return (width: null, height: null);
  return (
    width: int.parse(match.group(1)!),
    height: int.parse(match.group(2)!),
  );
}

String _formatOf(ResolvedMedia resolved) {
  if (resolved.kind == 'images') return 'image';
  if (resolved.kind == 'live') return 'live';
  if (resolved.items.any(
    (item) => item.kind == MediaKind.video && item.audioSource != null,
  )) {
    return 'dash';
  }
  return 'progressive';
}

String? _urlOf(MediaSource media) {
  if (media.kind == MediaKind.audio &&
      media.extractFromBase != null &&
      !media.audioDirect) {
    return null;
  }
  final direct = media.direct;
  if (direct?.fetchUrl != null) return direct!.fetchUrl;
  if (direct?.openUrl != null) return direct!.openUrl;
  return _isHttp(media.source) ? media.source : null;
}

int? _extractIndex(ResolvedMedia resolved, MediaSource media) {
  if (media.extractFromBase == null || media.audioDirect) return null;
  for (final item in resolved.items) {
    if (item.kind == MediaKind.video &&
        item.fileNameBase == media.extractFromBase) {
      return item.index;
    }
  }
  return null;
}

Map<String, dynamic> _assetOf(
  ResolvedMedia resolved,
  MediaSource media,
  String fileName,
  int? size,
  String format,
  MediaHost host,
) {
  final base = <String, dynamic>{
    'index': media.index,
    'role': media.kind.name,
    'label': media.label,
    'fileName': fileName,
    'url': _urlOf(media),
  };

  final direct = media.direct;
  if (direct?.reason != null) base['unavailableReason'] = direct!.reason;
  if (size != null && size != 0) base['size'] = size;
  if (direct?.fetchUrl != null) base['fetchUrl'] = direct!.fetchUrl;

  final headers = _headersFor(resolved.platform, host);
  if (headers != null) base['headers'] = headers;

  final backups = (media.fallbackSources ?? []).where(_isHttp).toList();
  if (backups.isNotEmpty) base['backupUrls'] = backups;

  final segments = (media.segmentSources ?? []).where(_isHttp).toList();
  if (segments.isNotEmpty) base['segmentUrls'] = segments;

  final dims = _dimensionsOf(media.label);
  final width = media.width ?? dims.width;
  final height = media.height ?? dims.height;
  if (media.kind == MediaKind.image || media.kind == MediaKind.video) {
    if (width != null) base['width'] = width;
    if (height != null) base['height'] = height;
  }
  if (media.kind == MediaKind.video) {
    base['hasAudio'] = format != 'dash' && media.audioSource == null;
  }
  final codec =
      media.codec ??
      (media.kind == MediaKind.audio &&
              media.label.toUpperCase().contains('AAC')
          ? 'aac'
          : null);
  if (codec != null) base['codec'] = codec;
  if (media.bitrate != null && media.bitrate! > 0) {
    base['bitrate'] = media.bitrate;
  }

  if (media.kind == MediaKind.audio &&
      media.extractFromBase != null &&
      !media.audioDirect) {
    final from = _extractIndex(resolved, media);
    if (from != null) base['extractFromIndex'] = from;
    base.remove('unavailableReason');
  }

  return base;
}

/// 把内部解析结果转换成客户端共用的 MediaPlan（JSON map）。
Map<String, dynamic> toMediaPlan(
  ResolvedMedia resolved,
  FileNameTemplates templates,
  MediaHost host, {
  DateTime? now,
}) {
  final named = nameMediaAssets(resolved, templates, now: now);
  final format = _formatOf(resolved);

  final assets = resolved.items.map((media) {
    final fileName = named.names[media.index] ?? '${media.fileNameBase}.bin';
    return _assetOf(
      resolved,
      media,
      fileName,
      media.direct?.size ?? media.size,
      format,
      host,
    );
  }).toList();

  final resolvedLive = resolved.live;
  final plan = <String, dynamic>{
    'planVersion': 1,
    'platform': resolved.platform,
    'kind': resolved.kind,
    'title': resolved.title,
    'format': format,
    'requiresMerge': format == 'dash',
    'authRequired': false,
    'archiveBase': named.archiveBase,
    'notices': resolved.directNotices ?? const <String>[],
    'assets': assets,
  };

  final desc = resolved.desc;
  if (desc != null && desc.isNotEmpty) plan['desc'] = desc;
  final author = resolved.author;
  if (author != null && author.isNotEmpty) plan['author'] = author;
  final cover = resolved.cover;
  if (cover != null && cover.isNotEmpty) plan['cover'] = cover;
  if (named.coverFileName != null) plan['coverFileName'] = named.coverFileName;
  if (resolved.durationMs != null && resolved.durationMs != 0) {
    plan['durationMs'] = resolved.durationMs;
  }
  if (resolved.publishedAt != null && resolved.publishedAt != 0) {
    plan['publishedAt'] = resolved.publishedAt;
  }
  if (resolved.qualityFallback) plan['qualityFallback'] = true;
  if (resolvedLive != null) plan['live'] = resolvedLive.toJson();

  return plan;
}
