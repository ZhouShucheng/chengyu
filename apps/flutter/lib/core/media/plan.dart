/// `POST /api/plan` 的 Dart 模型，字段与 `packages/contract/schema/media-plan.schema.json`
/// 一一对应；不引入代码生成，保持手写、可读。
library;

enum MediaPlanKind { video, images, live }

enum MediaAssetRole { video, audio, image }

class MediaPlanFormat {
  const MediaPlanFormat._();

  static const progressive = 'progressive';
  static const dash = 'dash';
  static const image = 'image';
  static const live = 'live';
}

class MediaPlan {
  const MediaPlan({
    required this.platform,
    required this.kind,
    required this.title,
    required this.format,
    required this.requiresMerge,
    required this.authRequired,
    required this.notices,
    required this.assets,
    this.desc,
    this.author,
    this.cover,
    this.coverFileName,
    this.durationMs,
    this.publishedAt,
    this.expiresAt,
    this.archiveBase,
    this.qualityFallback = false,
    this.live,
  });

  final String platform;
  final MediaPlanKind kind;
  final String title;
  final String format;
  final bool requiresMerge;
  final bool authRequired;
  final List<String> notices;
  final List<MediaAsset> assets;
  final String? desc;
  final String? author;
  final String? cover;
  final String? coverFileName;
  final int? durationMs;
  final int? publishedAt;
  final int? expiresAt;
  final String? archiveBase;
  final bool qualityFallback;
  final Map<String, dynamic>? live;

  factory MediaPlan.fromJson(Map<String, dynamic> json) {
    final version = json['planVersion'];
    if (version != 1) {
      throw const FormatException('不支持的 MediaPlan 版本');
    }
    return MediaPlan(
      platform: _string(json, 'platform'),
      kind: switch (_string(json, 'kind')) {
        'video' => MediaPlanKind.video,
        'images' => MediaPlanKind.images,
        'live' => MediaPlanKind.live,
        final other => throw FormatException('未知的 kind: $other'),
      },
      title: _string(json, 'title'),
      format: _string(json, 'format'),
      requiresMerge: json['requiresMerge'] == true,
      authRequired: json['authRequired'] == true,
      notices: _stringList(json['notices']),
      assets: _list(json['assets'])
          .map((item) => MediaAsset.fromJson(_map(item)))
          .toList(growable: false),
      desc: json['desc'] as String?,
      author: json['author'] as String?,
      cover: json['cover'] as String?,
      coverFileName: json['coverFileName'] as String?,
      durationMs: _int(json['durationMs']),
      publishedAt: _int(json['publishedAt']),
      expiresAt: _int(json['expiresAt']),
      archiveBase: json['archiveBase'] as String?,
      qualityFallback: json['qualityFallback'] == true,
      live: json['live'] is Map
          ? (json['live'] as Map).cast<String, dynamic>()
          : null,
    );
  }

  /// 需要合并 / 抽轨的资源：下载器据此决定是否进入 ffmpeg 阶段。
  bool get needsMerger =>
      requiresMerge || assets.any((asset) => asset.needsExtract);

  /// 落盘用的 JSON（任务持久化）；字段与 [MediaPlan.fromJson] 对称。
  Map<String, dynamic> toJson() => {
    'planVersion': 1,
    'platform': platform,
    'kind': kind.name,
    'title': title,
    'format': format,
    'requiresMerge': requiresMerge,
    'authRequired': authRequired,
    'notices': notices,
    'assets': assets.map((asset) => asset.toJson()).toList(),
    if (desc != null) 'desc': desc,
    if (author != null) 'author': author,
    if (cover != null) 'cover': cover,
    if (coverFileName != null) 'coverFileName': coverFileName,
    if (durationMs != null) 'durationMs': durationMs,
    if (publishedAt != null) 'publishedAt': publishedAt,
    if (expiresAt != null) 'expiresAt': expiresAt,
    if (archiveBase != null) 'archiveBase': archiveBase,
    if (qualityFallback) 'qualityFallback': true,
    if (live != null) 'live': live,
  };
}

class MediaAsset {
  const MediaAsset({
    required this.index,
    required this.role,
    required this.label,
    required this.fileName,
    this.url,
    this.fetchUrl,
    this.backupUrls = const [],
    this.segmentUrls = const [],
    this.size,
    this.width,
    this.height,
    this.codec,
    this.bitrate,
    this.headers = const {},
    this.hasAudio = false,
    this.extractFromIndex,
    this.unavailableReason,
  });

  final int index;
  final MediaAssetRole role;
  final String label;
  final String fileName;
  final String? url;
  final String? fetchUrl;
  final List<String> backupUrls;
  final List<String> segmentUrls;
  final int? size;
  final int? width;
  final int? height;
  final String? codec;

  /// 视频 / 音频码率（bps）。
  final int? bitrate;
  final Map<String, String> headers;
  final bool hasAudio;
  final int? extractFromIndex;
  final String? unavailableReason;

  /// 抽轨音频：没有直链，需要从同一任务里的视频无损抽取。
  bool get needsExtract => extractFromIndex != null && url == null;

  /// 下载时优先用 `fetchUrl`（有 CORS / 直连），其次 `url`。
  String? get downloadUrl => fetchUrl ?? url;

  bool get available => downloadUrl != null;

  Map<String, dynamic> toJson() => {
    'index': index,
    'role': role.name,
    'label': label,
    'fileName': fileName,
    if (url != null) 'url': url,
    if (fetchUrl != null) 'fetchUrl': fetchUrl,
    if (backupUrls.isNotEmpty) 'backupUrls': backupUrls,
    if (segmentUrls.isNotEmpty) 'segmentUrls': segmentUrls,
    if (size != null) 'size': size,
    if (width != null) 'width': width,
    if (height != null) 'height': height,
    if (codec != null) 'codec': codec,
    if (bitrate != null) 'bitrate': bitrate,
    if (headers.isNotEmpty) 'headers': headers,
    if (hasAudio) 'hasAudio': true,
    if (extractFromIndex != null) 'extractFromIndex': extractFromIndex,
    if (unavailableReason != null) 'unavailableReason': unavailableReason,
  };

  factory MediaAsset.fromJson(Map<String, dynamic> json) {
    return MediaAsset(
      index: _int(json['index']) ?? 0,
      role: switch (_string(json, 'role')) {
        'video' => MediaAssetRole.video,
        'audio' => MediaAssetRole.audio,
        'image' => MediaAssetRole.image,
        final other => throw FormatException('未知的 role: $other'),
      },
      label: _string(json, 'label'),
      fileName: _string(json, 'fileName'),
      url: json['url'] as String?,
      fetchUrl: json['fetchUrl'] as String?,
      backupUrls: _stringList(json['backupUrls']),
      segmentUrls: _stringList(json['segmentUrls']),
      size: _int(json['size']),
      width: _int(json['width']),
      height: _int(json['height']),
      codec: json['codec'] as String?,
      bitrate: _int(json['bitrate']),
      headers: _stringMap(json['headers']),
      hasAudio: json['hasAudio'] == true,
      extractFromIndex: _int(json['extractFromIndex']),
      unavailableReason: json['unavailableReason'] as String?,
    );
  }
}

String _string(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) {
    throw FormatException('缺少字段 $key');
  }
  return value;
}

int? _int(Object? value) => value is num ? value.toInt() : null;

List<Object?> _list(Object? value) => value is List ? value : const [];

Map<String, dynamic> _map(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return value.cast<String, dynamic>();
  throw const FormatException('期望对象');
}

List<String> _stringList(Object? value) {
  if (value is! List) return const [];
  return value.whereType<String>().toList(growable: false);
}

Map<String, String> _stringMap(Object? value) {
  if (value is! Map) return const {};
  return {
    for (final entry in value.entries)
      if (entry.key is String && entry.value is String)
        entry.key as String: entry.value as String,
  };
}
