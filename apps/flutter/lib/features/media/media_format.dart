import '../../capabilities/probe/probe_types.dart';
import '../../core/media/plan.dart';

String platformLabel(String platform) => switch (platform) {
  'douyin' => '抖音',
  'kuaishou' => '快手',
  'bilibili' => 'B 站',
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

/// 默认勾选：视频 / 图片；需要合流的 DASH 计划连同直给音频一起勾选，
/// 否则只下载视频流会得到没有声音的文件。抽轨音频与封面仍需用户主动选择。
Set<int> defaultSelection(MediaPlan plan) {
  final result = <int>{};
  for (final asset in plan.assets) {
    if (asset.downloadUrl == null || asset.needsExtract) continue;
    if (asset.role == MediaAssetRole.video ||
        asset.role == MediaAssetRole.image) {
      result.add(asset.index);
    }
  }
  if (plan.requiresMerge) {
    for (final asset in plan.assets) {
      if (asset.role == MediaAssetRole.audio &&
          asset.downloadUrl != null &&
          !asset.needsExtract) {
        result.add(asset.index);
      }
    }
  }
  return result;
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

/// 超过 2 个下载项时打包成一个 ZIP。
bool shouldZip(int itemCount) => itemCount > 2;

/// ZIP 文件名的主体：图文用服务端给的 `archiveBase`，其余用标题。
String zipFileBase(MediaPlan plan) =>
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
