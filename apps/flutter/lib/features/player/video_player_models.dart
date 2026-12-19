import '../../capabilities/files/app_files.dart';

/// 画面比例模式。
enum VideoFitMode { contain, cover, original, ratio16x9, ratio4x3 }

extension VideoFitModeLabel on VideoFitMode {
  String get label => switch (this) {
    VideoFitMode.contain => '适应屏幕',
    VideoFitMode.cover => '填充裁剪',
    VideoFitMode.original => '原始比例',
    VideoFitMode.ratio16x9 => '16:9',
    VideoFitMode.ratio4x3 => '4:3',
  };
}

/// 屏幕方向策略。
enum VideoOrientationMode { auto, portrait, landscape }

extension VideoOrientationModeLabel on VideoOrientationMode {
  String get label => switch (this) {
    VideoOrientationMode.auto => '自动',
    VideoOrientationMode.portrait => '竖屏',
    VideoOrientationMode.landscape => '横屏',
  };
}

/// 文件信息（来自系统媒体库；下载历史可能缺失部分字段）。
class VideoMediaInfo {
  const VideoMediaInfo({
    this.duration,
    this.width,
    this.height,
    this.sizeBytes,
    this.modifiedAt,
    this.folder,
  });

  final Duration? duration;
  final int? width;
  final int? height;
  final int? sizeBytes;
  final DateTime? modifiedAt;
  final String? folder;

  double? get aspectRatio {
    final w = width ?? 0;
    final h = height ?? 0;
    if (w <= 0 || h <= 0) return null;
    return w / h;
  }
}

/// 公共播放器接收的一条视频；不依赖下载历史或视频库模型。
class VideoPlayerItem {
  const VideoPlayerItem({
    required this.title,
    required this.location,
    this.info,
  });

  final String title;
  final DownloadLocation location;
  final VideoMediaInfo? info;

  /// 播放进度 key：同一路径 / URI 在下载历史和视频库之间共享位置。
  String get progressKey => '${location.kind.name}:${location.value}';
}
