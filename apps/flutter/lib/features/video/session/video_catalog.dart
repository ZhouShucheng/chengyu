import '../../../capabilities/files/app_files.dart';
import '../../../capabilities/video_feed/video_feed.dart';
import '../../../capabilities/video_library/video_library.dart';
import '../../media/playable.dart';
import '../../media/task.dart';
import 'video_models.dart';

/// 本地视频目录：把系统媒体库与下载历史里的视频成品合并成统一的「剧」。
///
/// 本地视频没有剧集概念，每个文件就是一部单集剧（标题取文件名）。
class VideoCatalog {
  VideoCatalog({required this.library, required this.tasks});

  final VideoLibrary library;
  final MediaTaskStore tasks;
  List<VideoSeries>? _cache;

  /// 目录变化后重新读一次（媒体库刷新、下载完成）。
  void invalidate() => _cache = null;

  Future<List<VideoSeries>> load({bool refresh = false}) async {
    if (!refresh && _cache != null) return _cache!;
    final result = <VideoSeries>[];
    final seen = <String>{};

    if (library.supported) {
      try {
        final permitted = await _hasPermission();
        if (permitted) {
          final items = await library.listVideos();
          for (final item in items) {
            final series = _seriesFromLibrary(item);
            if (seen.add(series.id)) result.add(series);
          }
        }
      } catch (_) {
        // 媒体库不可用时只用下载成品
      }
    }

    try {
      await tasks.loadAllHistory();
    } catch (_) {
      // 历史读不全时只用已加载的部分
    }
    for (final entry in tasks.entries) {
      for (final item in entry.playables) {
        if (item.kind != MediaPlayableKind.video) continue;
        final series = _seriesFromPlayable(entry, item);
        if (seen.add(series.id)) result.add(series);
      }
    }
    _cache = List.unmodifiable(result);
    return _cache!;
  }

  Future<bool> _hasPermission() async {
    try {
      final status = await library.permissionStatus();
      return status == VideoLibraryPermission.granted;
    } catch (_) {
      return false;
    }
  }

  VideoSeries _seriesFromLibrary(LocalVideoItem item) {
    final location = DownloadLocation.contentUri(item.uri);
    return VideoSeries(
      id: seriesIdFor(location),
      title: item.title,
      sourceLabel: '本地视频',
      folder: item.folder,
      duration: item.duration,
      width: item.width,
      height: item.height,
      sizeBytes: item.sizeBytes,
      episodes: [
        VideoEpisodeInfo(
          index: 0,
          title: item.title,
          location: location,
          duration: item.duration,
        ),
      ],
    );
  }

  VideoSeries _seriesFromPlayable(MediaHistoryEntry entry, MediaPlayable item) {
    final title = item.name.trim().isEmpty ? entry.title : item.name;
    final duration = entry.durationMs == null
        ? null
        : Duration(milliseconds: entry.durationMs!);
    return VideoSeries(
      id: seriesIdFor(item.location),
      title: title,
      sourceLabel: '已下载',
      duration: duration ?? Duration.zero,
      episodes: [
        VideoEpisodeInfo(
          index: 0,
          title: title,
          location: item.location,
          duration: duration,
        ),
      ],
    );
  }

  static String seriesIdFor(DownloadLocation location) =>
      'local:${location.kind.name}:${location.value}';

  /// 供推荐源使用的条目。
  Future<List<VideoFeedItem>> feedItems() async {
    final series = await load();
    return [
      for (final item in series)
        VideoFeedItem(
          id: item.id,
          title: item.title,
          source: item.sourceLabel,
          location: item.location,
          folder: item.folder,
          duration: item.duration,
          width: item.width,
          height: item.height,
          sizeBytes: item.sizeBytes,
          coverUri: item.location?.isContentUri ?? false
              ? item.location!.value
              : null,
          episodes: [
            for (final episode in item.episodes)
              VideoFeedEpisode(
                index: episode.index,
                title: episode.title,
                duration: episode.duration,
                location: episode.location,
              ),
          ],
        ),
    ];
  }

  /// 按关键词过滤（标题 / 文件夹），供搜索页使用。
  Future<List<VideoSeries>> search(String keyword) async {
    final text = keyword.trim().toLowerCase();
    final series = await load();
    if (text.isEmpty) return series;
    return [
      for (final item in series)
        if (item.title.toLowerCase().contains(text) ||
            (item.folder ?? '').toLowerCase().contains(text))
          item,
    ];
  }

  Future<VideoSeries?> byId(String id, {bool refresh = false}) async {
    final series = await load(refresh: refresh);
    for (final item in series) {
      if (item.id == id) return item;
    }
    return null;
  }

  static VideoSeries fromEntry(VideoCollectionEntry entry) => entry.toSeries();
}
