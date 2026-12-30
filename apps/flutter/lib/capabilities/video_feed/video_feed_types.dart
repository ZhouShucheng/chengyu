import '../files/app_files.dart';
import '../video_remote/video_remote_types.dart';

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

/// 在线来源的一档清晰度。
class VideoFeedQuality {
  const VideoFeedQuality({
    required this.id,
    required this.label,
    required this.shortSide,
    this.codec = '',
    this.bitrate = 0,
    this.sizeBytes = 0,
    this.selected = false,
  });

  /// 来源内部的稳定 id（红果用 `720p`）。
  final String id;
  final String label;
  final int shortSide;
  final String codec;
  final int bitrate;
  final int sizeBytes;
  final bool selected;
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
    this.episodeId,
  });

  /// 从 1 开始的集号，展示用。
  final int index;
  final String title;
  final Duration? duration;

  /// 本地片源位置；在线来源由 [VideoFeedSource.resolvePlayback] 延迟解析。
  final DownloadLocation? location;

  /// 在线来源的分集 id。
  final String? episodeId;
}

/// 一部剧（推荐流里的一屏）。
class VideoFeedItem {
  const VideoFeedItem({
    required this.id,
    required this.title,
    required this.source,
    this.sourceId = 'local',
    this.location,
    this.folder,
    this.duration,
    this.width,
    this.height,
    this.sizeBytes,
    this.coverUri,
    this.description,
    this.totalEpisodes,
    this.episodes = const <VideoFeedEpisode>[],
  });

  final String id;
  final String title;

  /// 来源标签（本地视频 / 已下载 / 红果短剧…）。
  final String source;

  /// 来源 id；本地为 `local`，在线为平台 id。
  final String sourceId;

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

  /// 在线来源可能只给总集数，分集列表在打开时再取。
  final int? totalEpisodes;
  final List<VideoFeedEpisode> episodes;

  int get episodeCount =>
      episodes.isNotEmpty ? episodes.length : (totalEpisodes ?? 1);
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

/// 解析出来的播放地址：本地文件，或在线来源准备完成的本地缓存。
class VideoFeedPlayback {
  const VideoFeedPlayback({
    this.location,
    this.remoteStream,
    this.url = '',
    this.headers = const <String, String>{},
    this.expiresAt,
    this.qualities = const <VideoFeedQuality>[],
    this.episodes,
    this.totalEpisodes,
  });

  final DownloadLocation? location;

  /// 在线来源已打开的本机渐进流；由播放会话负责关闭。
  final RemoteVideoStream? remoteStream;
  final String url;
  final Map<String, String> headers;
  final DateTime? expiresAt;

  /// 在线来源当前分集可用的清晰度；本地为空。
  final List<VideoFeedQuality> qualities;

  /// 在线来源首次解析时带回来的分集表，用于选集与总集数。
  final List<VideoFeedEpisode>? episodes;
  final int? totalEpisodes;
}
