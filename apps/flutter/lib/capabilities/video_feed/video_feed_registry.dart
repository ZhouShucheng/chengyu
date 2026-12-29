import 'sources/hongguo/hongguo_video_source.dart';
import 'sources/local/local_video_source.dart';
import 'video_feed_source.dart';

/// 内置视频来源注册表：设置面板与控制器只通过这里发现 / 创建来源。
///
/// 新增平台时在 `sources/<platform>/` 实现 [VideoFeedSource] 并在这里登记，
/// 不改播放器与已有平台目录。
class VideoFeedRegistry {
  VideoFeedRegistry._();

  static const VideoFeedSourceInfo localSourceInfo =
      LocalVideoFeedSource.sourceInfo;

  static const List<VideoFeedSourceInfo> descriptors = [
    localSourceInfo,
    HongguoVideoFeedSource.sourceInfo,
  ];

  static VideoFeedSourceInfo descriptor(String id) {
    for (final descriptor in descriptors) {
      if (descriptor.id == id) return descriptor;
    }
    return localSourceInfo;
  }

  static VideoFeedSource create(
    String id, {
    required VideoFeedCatalogLoader catalog,
    VideoFeedStatsLoader? stats,
  }) {
    switch (id) {
      case 'hongguo':
        return const HongguoVideoFeedSource();
      case 'local':
      default:
        return LocalVideoFeedSource(catalog: catalog, stats: stats);
    }
  }
}
