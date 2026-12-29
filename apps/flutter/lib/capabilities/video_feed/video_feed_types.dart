import '../files/app_files.dart';

/// 视频推荐源的数据契约。
///
/// 与 `capabilities/music_feed` 同构：来源层只负责「列出剧、给出分集、解析播放」，
/// 播放器、队列与界面不认识具体平台。本轮只有本地来源，在线来源（红果短剧）
/// 先留占位，接入时补 `url` / `headers` 与网络层，不改播放器。
class VideoFeedException implements Exception {
  const VideoFeedException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => message;
}

/// 推荐查询：游标 + 去重与加权用的 id 列表。
class VideoFeedQuery {
  const VideoFeedQuery({
    this.cursor,
    this.limit = 9,
    this.excludeIds = const <String>[],
    this.favoriteIds = const <String>[],
    this.recentIds = const <String>[],
    this.genre,
  });

  /// 来源自定义游标；本地源不用。
  final String? cursor;
  final int limit;

  /// 已经出现过的剧，避免重复。
  final List<String> excludeIds;

  /// 收藏 / 最近播放的剧，用来给本地来源加权。
  final List<String> favoriteIds;
  final List<String> recentIds;

  /// 平台体裁分类（真人剧 / 漫剧 / AI 短剧）；本地源忽略。
  final String? genre;
}

/// 一集。
class VideoFeedEpisode {
  const VideoFeedEpisode({
    required this.index,
    required this.title,
    this.duration,
    this.location,
  });

  /// 从 1 开始的集号，展示用。
  final int index;
  final String title;
  final Duration? duration;

  /// 本地片源位置；在线来源由 [VideoFeedSource.resolvePlayback] 延迟解析。
  final DownloadLocation? location;
}

/// 一部剧（推荐流里的一屏）。
class VideoFeedItem {
  const VideoFeedItem({
    required this.id,
    required this.title,
    required this.source,
    this.location,
    this.folder,
    this.duration,
    this.width,
    this.height,
    this.sizeBytes,
    this.coverUri,
    this.description,
    this.episodes = const <VideoFeedEpisode>[],
  });

  final String id;
  final String title;

  /// 来源标签（本地视频 / 已下载 / 红果短剧…）。
  final String source;

  /// 单集片源的本地位置；多集剧由 `episodes` 提供。
  final DownloadLocation? location;
  final String? folder;
  final Duration? duration;
  final int? width;
  final int? height;
  final int? sizeBytes;

  /// 本地缩略图可以用系统媒体库的 content URI 换取；在线来源用封面地址。
  final String? coverUri;
  final String? description;
  final List<VideoFeedEpisode> episodes;

  int get episodeCount => episodes.isEmpty ? 1 : episodes.length;
}

class VideoFeedPage {
  const VideoFeedPage({
    required this.items,
    required this.nextCursor,
    required this.hasMore,
  });

  final List<VideoFeedItem> items;
  final String? nextCursor;
  final bool hasMore;
}

/// 解析出来的播放地址：本轮只可能是本地位置。
class VideoFeedPlayback {
  const VideoFeedPlayback({
    this.location,
    this.url = '',
    this.headers = const <String, String>{},
    this.expiresAt,
  });

  final DownloadLocation? location;
  final String url;
  final Map<String, String> headers;
  final DateTime? expiresAt;
}
