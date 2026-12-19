import '../../capabilities/probe/probe_types.dart';
import '../../core/media/plan.dart';

String platformLabel(String platform) => switch (platform) {
  'douyin' => '抖音',
  'kuaishou' => '快手',
  'bilibili' => 'B 站',
  'baidu' => '百度',
  'weibo' => '微博',
  _ => platform.isEmpty ? '未知平台' : platform,
};

String kindLabel(String kind) => switch (kind) {
  'video' => '视频',
  'images' => '图文',
  'live' => '实况',
  _ => kind,
};

String roleLabel(MediaAssetRole role) => switch (role) {
  MediaAssetRole.video => '视频',
  MediaAssetRole.audio => '音频',
  MediaAssetRole.image => '图片',
};

String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${_trimUnit(bytes / 1024)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${_trimUnit(bytes / 1024 / 1024)} MB';
  }
  return '${_trimUnit(bytes / 1024 / 1024 / 1024)} GB';
}

/// `600.0` → `600`，`4.8` 保持一位小数。
String _trimUnit(double value) {
  final fixed = value.toStringAsFixed(1);
  return fixed.endsWith('.0') ? fixed.substring(0, fixed.length - 2) : fixed;
}

String formatTime(DateTime time) {
  final local = time.toLocal();
  String pad(int value) => value.toString().padLeft(2, '0');
  return '${pad(local.month)}-${pad(local.day)} ${pad(local.hour)}:${pad(local.minute)}';
}

String formatDuration(int? ms) {
  if (ms == null || ms <= 0) return '';
  final total = (ms / 1000).round();
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  String pad(int value) => value.toString().padLeft(2, '0');
  return hours > 0
      ? '$hours:${pad(minutes)}:${pad(seconds)}'
      : '${pad(minutes)}:${pad(seconds)}';
}

/// 默认勾选：视频按画质上限选默认档位、图片全部勾选；音频是独立下载项，
/// 默认不勾选（音频格式选择器仍默认指向最佳格式）；实况保持原有逐项选择
/// （视频 / 图片，不默认勾选音频）。
Set<int> defaultSelection(MediaPlan plan, {int? maxHeight}) {
  final result = <int>{};
  if (plan.kind == MediaPlanKind.live) {
    for (final asset in plan.assets) {
      if (asset.downloadUrl == null || asset.needsExtract) continue;
      if (asset.role == MediaAssetRole.video ||
          asset.role == MediaAssetRole.image) {
        result.add(asset.index);
      }
    }
    return result;
  }
  if (plan.kind == MediaPlanKind.video) {
    final video = defaultVideoIndex(plan, maxHeight: maxHeight);
    if (video != null) result.add(video);
  }
  for (final asset in plan.assets) {
    if (asset.role == MediaAssetRole.image && asset.downloadUrl != null) {
      result.add(asset.index);
    }
  }
  return result;
}

List<MediaAsset> videoVariants(MediaPlan plan) => [
  for (final asset in plan.assets)
    if (asset.role == MediaAssetRole.video) asset,
];

List<MediaAsset> audioVariants(MediaPlan plan) => [
  for (final asset in plan.assets)
    if (asset.role == MediaAssetRole.audio) asset,
];

/// 结果卡可选的音频格式：抽轨音频只在设备支持提取时可选。
List<MediaAsset> selectableAudioVariants(
  MediaPlan plan, {
  required bool audioExtraction,
}) => [
  for (final asset in audioVariants(plan))
    if (asset.downloadUrl != null || (asset.needsExtract && audioExtraction))
      asset,
];

MediaAsset? selectedVideoAsset(MediaPlan plan, Set<int> selected) {
  for (final asset in videoVariants(plan)) {
    if (selected.contains(asset.index)) return asset;
  }
  return null;
}

MediaAsset? selectedAudioAsset(MediaPlan plan, Set<int> selected) {
  for (final asset in audioVariants(plan)) {
    if (selected.contains(asset.index)) return asset;
  }
  return null;
}

int assetShortSide(MediaAsset asset) {
  final width = asset.width ?? 0;
  final height = asset.height ?? 0;
  if (width > 0 && height > 0) {
    return width < height ? width : height;
  }
  final dims = RegExp(r'(\d+)\s*[×x]\s*(\d+)').firstMatch(asset.label);
  if (dims != null) {
    final w = int.tryParse(dims.group(1)!) ?? 0;
    final h = int.tryParse(dims.group(2)!) ?? 0;
    if (w > 0 && h > 0) return w < h ? w : h;
  }
  final p = RegExp(r'(\d{3,4})\s*[pP]').firstMatch(asset.label);
  if (p != null) return int.tryParse(p.group(1)!) ?? 0;
  return 0;
}

int _mediaCodecRank(String? codec) {
  final value = codec?.trim().toLowerCase() ?? '';
  if (value.isEmpty) return 5;
  if (value.startsWith('avc') || value.startsWith('h264')) return 0;
  if (value.startsWith('hev') ||
      value.startsWith('hvc') ||
      value.startsWith('h265')) {
    return 1;
  }
  if (value.startsWith('av01') || value.startsWith('av1')) return 2;
  if (value.startsWith('vp9') || value.startsWith('vp09')) return 3;
  if (value.startsWith('vp8')) return 4;
  return 5;
}

int _compareVideoQuality(MediaAsset left, MediaAsset right) {
  final leftSide = assetShortSide(left);
  final rightSide = assetShortSide(right);
  if (leftSide != rightSide) return rightSide.compareTo(leftSide);
  final byCodec = _mediaCodecRank(left.codec) - _mediaCodecRank(right.codec);
  if (byCodec != 0) return byCodec;
  final byBitrate = (right.bitrate ?? 0) - (left.bitrate ?? 0);
  if (byBitrate != 0) return byBitrate;
  final bySize = (right.size ?? 0) - (left.size ?? 0);
  if (bySize != 0) return bySize;
  return left.index - right.index;
}

/// 设置里的画质上限只决定默认选中项：优先不超过上限的最高档；
/// 全部高于上限时取最低可用档；卡片手动改选优先于这里的默认值。
int? defaultVideoIndex(MediaPlan plan, {int? maxHeight}) {
  final candidates = [
    for (final asset in videoVariants(plan))
      if (asset.downloadUrl != null || asset.needsExtract) asset,
  ];
  if (candidates.isEmpty) return null;
  final sorted = [...candidates]..sort(_compareVideoQuality);
  if (maxHeight == null || maxHeight <= 0) return sorted.first.index;
  final capped = sorted.where((asset) {
    final side = assetShortSide(asset);
    return side > 0 && side <= maxHeight;
  }).toList();
  if (capped.isNotEmpty) return capped.first.index;
  final known = sorted.where((asset) => assetShortSide(asset) > 0).toList();
  if (known.isEmpty) return sorted.first.index;
  return known.last.index;
}

int? defaultAudioIndex(MediaPlan plan, {required bool audioExtraction}) {
  final candidates = selectableAudioVariants(
    plan,
    audioExtraction: audioExtraction,
  );
  if (candidates.isEmpty) return null;
  final sorted = [...candidates]
    ..sort((left, right) {
      final leftDirect = !left.needsExtract && left.downloadUrl != null;
      final rightDirect = !right.needsExtract && right.downloadUrl != null;
      if (leftDirect != rightDirect) return leftDirect ? -1 : 1;
      final byBitrate = (right.bitrate ?? 0) - (left.bitrate ?? 0);
      if (byBitrate != 0) return byBitrate;
      final bySize = (right.size ?? 0) - (left.size ?? 0);
      if (bySize != 0) return bySize;
      return left.index - right.index;
    });
  return sorted.first.index;
}

String codecDisplayName(String? codec) {
  final value = codec?.trim().toLowerCase() ?? '';
  if (value.isEmpty) return '';
  if (value.startsWith('avc') || value.startsWith('h264')) return 'H.264';
  if (value.startsWith('hev') ||
      value.startsWith('hvc') ||
      value.startsWith('h265')) {
    return 'H.265';
  }
  if (value.startsWith('av01') || value.startsWith('av1')) return 'AV1';
  if (value.startsWith('vp9') || value.startsWith('vp09')) return 'VP9';
  if (value.startsWith('vp8')) return 'VP8';
  if (value.startsWith('mp4a') || value == 'aac') return 'AAC';
  if (value == 'flac') return 'FLAC';
  if (value == 'eac3' || value == 'ec-3') return 'E-AC-3';
  if (value == 'ac3' || value == 'ac-3') return 'AC-3';
  if (value == 'opus') return 'OPUS';
  return value.toUpperCase();
}

String bitrateLabel(int? bps) {
  if (bps == null || bps <= 0) return '';
  if (bps >= 1000000) return '${_trimUnit(bps / 1000000)} Mbps';
  if (bps >= 1000) return '${_trimUnit(bps / 1000)} kbps';
  return '$bps bps';
}

String containerLabel(String fileName) {
  final dot = fileName.lastIndexOf('.');
  if (dot < 0 || dot == fileName.length - 1) return '';
  final extension = fileName.substring(dot + 1).toUpperCase();
  return extension == 'M4A' ? 'M4A' : extension;
}

String videoVariantTitle(MediaAsset asset) =>
    asset.label.isEmpty ? '默认画质' : asset.label;

String videoVariantDetail(MediaAsset asset) {
  final parts = <String>[
    if (codecDisplayName(asset.codec).isNotEmpty) codecDisplayName(asset.codec),
    if (bitrateLabel(asset.bitrate).isNotEmpty) bitrateLabel(asset.bitrate),
    if (asset.size != null && asset.size! > 0) formatBytes(asset.size!),
  ];
  return parts.join(' · ');
}

String videoVariantSummary(MediaAsset asset) {
  final codec = codecDisplayName(asset.codec);
  final title = videoVariantTitle(asset);
  return codec.isEmpty ? title : '$title · $codec';
}

String audioVariantTitle(MediaAsset asset) {
  final codec = codecDisplayName(asset.codec);
  if (codec.isNotEmpty) return codec;
  if (asset.label.contains('FLAC')) return 'FLAC';
  if (asset.label.contains('AAC')) return 'AAC';
  return asset.label.isEmpty ? '音频' : asset.label;
}

String audioVariantDetail(MediaAsset asset) {
  final parts = <String>[
    if (bitrateLabel(asset.bitrate).isNotEmpty) bitrateLabel(asset.bitrate),
    if (containerLabel(asset.fileName).isNotEmpty)
      containerLabel(asset.fileName),
    if (asset.size != null && asset.size! > 0) formatBytes(asset.size!),
  ];
  return parts.join(' · ');
}

String audioVariantSummary(MediaAsset asset) {
  final codec = audioVariantTitle(asset);
  final rate = bitrateLabel(asset.bitrate);
  if (rate.isNotEmpty) return '$codec · $rate';
  final container = containerLabel(asset.fileName);
  if (container.isNotEmpty) return '$codec · $container';
  return codec;
}

/// 当前平台 / 计划里真正可以勾选的资源，用于「全选」按钮。
///
/// 抽轨音频只在设备支持 ffmpeg 时可勾选；视频 / 图文 / 实况都可能有音频项。
List<MediaAsset> selectableAssets(
  MediaPlan plan, {
  required bool audioExtraction,
}) {
  return [
    for (final asset in plan.assets)
      if (asset.downloadUrl != null || (asset.needsExtract && audioExtraction))
        asset,
  ];
}

/// 下载项说明：一行，例如 `视频 · 1080p · 4.8 MB`。
String assetSummary(MediaAsset asset, {String? note}) {
  final parts = <String>[];
  switch (asset.role) {
    case MediaAssetRole.video:
      if (asset.label.startsWith('实况')) {
        parts.add(asset.label);
      } else {
        parts.add('视频');
        if (asset.label.isNotEmpty && asset.label != '视频') {
          parts.add(asset.label);
        }
      }
    case MediaAssetRole.audio:
      parts.add(asset.label.isEmpty ? '音频' : asset.label);
    case MediaAssetRole.image:
      parts.add(asset.label.isEmpty ? '图片' : asset.label);
  }
  if (asset.role == MediaAssetRole.image &&
      asset.width != null &&
      asset.height != null &&
      !_isDimensionLabel(asset.label)) {
    parts.add('${asset.width}×${asset.height}');
  }
  final size = asset.size;
  if (size != null && size > 0) parts.add(formatBytes(size));
  if (note != null && note.isNotEmpty) parts.add(note);
  return parts.join(' · ');
}

/// 超过 2 个下载项时放进下载目录里的同名文件夹。
bool shouldSaveAsFolder(int itemCount) => itemCount > 2;

/// 同一批输出的文件名重复时追加 `_2`、`_3`，避免放进同名文件夹时互相覆盖。
List<String> uniqueOutputFileNames(Iterable<String> fileNames) {
  final used = <String>{};
  final result = <String>[];
  for (final fileName in fileNames) {
    var name = fileName;
    if (!used.add(name)) {
      final dot = fileName.lastIndexOf('.');
      final base = dot > 0 ? fileName.substring(0, dot) : fileName;
      final extension = dot > 0 ? fileName.substring(dot) : '';
      var counter = 2;
      while (true) {
        final candidate = '${base}_$counter$extension';
        if (used.add(candidate)) {
          name = candidate;
          break;
        }
        counter += 1;
      }
    }
    result.add(name);
  }
  return result;
}

/// 同名文件夹 / 打包目录的主体：图文用服务端给的 `archiveBase`，其余用标题。
String bundleFolderBase(MediaPlan plan) =>
    safeFileBase(plan.archiveBase ?? plan.title);

bool _isDimensionLabel(String label) => RegExp(r'^\d+×\d+$').hasMatch(label);

/// 图片请求头：优先复用服务端为图片资源给出的头，其次按平台补 Referer。
Map<String, String> imageHeadersFor(MediaPlan plan) {
  for (final asset in plan.assets) {
    if (asset.role == MediaAssetRole.image && asset.headers.isNotEmpty) {
      return asset.headers;
    }
  }
  return switch (plan.platform) {
    'bilibili' => const {'referer': 'https://www.bilibili.com/'},
    'kuaishou' => const {'referer': 'https://www.kuaishou.com/'},
    'weibo' => const {'referer': 'https://weibo.com/'},
    _ => const {},
  };
}

/// 把封面当成一个可选下载项。
MediaAsset? coverAssetFor(MediaPlan plan, {CoverInfo? info}) {
  final url = plan.cover;
  if (url == null || !url.startsWith('http')) return null;
  final extension = _imageExtension(url);
  // 封面通常就是图文的第一张图：复用它的尺寸 / 大小，下载项才能显示完整说明。
  MediaAsset? matched;
  for (final asset in plan.assets) {
    if (asset.role != MediaAssetRole.image) continue;
    if (asset.url == url || asset.fetchUrl == url) {
      matched = asset;
      break;
    }
  }
  // 文件名由服务端按与视频 / 音频相同的模板生成；旧服务没有该字段时，
  // 用 archiveBase（图文）或标题兜底。
  final generated = plan.coverFileName?.trim();
  final fileName = generated != null && generated.isNotEmpty
      ? generated
      : '${safeFileBase(plan.archiveBase ?? plan.title)}_封面.$extension';
  return MediaAsset(
    index: -1,
    role: MediaAssetRole.image,
    label: '封面',
    fileName: fileName,
    url: url,
    headers: imageHeadersFor(plan),
    size: matched?.size ?? info?.bytes,
    width: matched?.width ?? info?.width,
    height: matched?.height ?? info?.height,
  );
}

String safeFileBase(String value) {
  final cleaned = value
      .replaceAll(RegExp(r'[\\/:*?"<>|\r\n\t]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (cleaned.isEmpty) return '未命名';
  return cleaned.length > 80 ? cleaned.substring(0, 80) : cleaned;
}

String _imageExtension(String url) {
  final path = Uri.tryParse(url)?.path ?? '';
  final dot = path.lastIndexOf('.');
  if (dot >= 0) {
    final extension = path.substring(dot + 1).toLowerCase();
    const allowed = {'jpg', 'jpeg', 'png', 'webp', 'gif'};
    if (allowed.contains(extension)) {
      return extension == 'jpeg' ? 'jpg' : extension;
    }
  }
  return 'jpg';
}
