import 'package:material_ui/material_ui.dart';

import '../../../capabilities/playback/playback.dart';
import '../../../capabilities/player_system/player_system.dart';
import '../../../capabilities/share/share.dart';
import '../../../capabilities/video_feed/video_feed.dart';
import '../../../ui/ui.dart';
import '../session/video_feed_session.dart';
import '../session/video_models.dart';
import '../session/video_prefs_controller.dart';
import '../session/video_progress_store.dart';
import '../session/video_scope.dart';
import '../session/video_stores.dart';
import 'video_feed_player.dart';

/// 从任意入口（下载历史 / 本地视频库 / 搜索 / 收藏）打开竖滑播放器。
///
/// 队列就是传进来的剧列表；偏好、收藏与分享能力优先取 [VideoScope]，
/// 独立渲染（测试 / 没有 scope 的页面）时退到内存实现。
Future<void> openVideoSeriesPlayer(
  BuildContext context, {
  required List<VideoSeries> series,
  required PlaybackEngine engine,
  required VideoProgressStore progressStore,
  int initialIndex = 0,
  PlayerSystem? system,
  MediaShare? share,
  VoidCallback? onPlaybackStarted,
}) async {
  if (series.isEmpty) return;
  final scope = VideoScope.maybeOf(context);
  final ownsPrefs = scope == null;
  final ownsCollection = scope == null;
  final prefs =
      scope?.prefs ?? VideoPrefsController(sink: MemoryVideoPrefsSink());
  final collection =
      scope?.collection ??
      VideoCollectionStore(sink: MemoryVideoCollectionSink());
  final shareService = share ?? scope?.share ?? createMediaShare();
  await prefs.load();
  await collection.load();

  final byId = <String, VideoSeries>{for (final item in series) item.id: item};
  final session = VideoFeedSession(
    engine: engine,
    progress: progressStore,
    collection: collection,
    prefs: prefs,
    resolvePlayback: (seriesId, episodeIndex) async {
      final item = byId[seriesId];
      if (item == null) {
        throw const VideoFeedException('SERIES_NOT_FOUND', '这个视频已经不在了。');
      }
      final index = episodeIndex.clamp(0, item.episodes.length - 1);
      return VideoFeedPlayback(location: item.episodes[index].location);
    },
    onPlaybackStarted: onPlaybackStarted,
  );
  await session.playQueue(series, startIndex: initialIndex);
  if (!context.mounted) {
    session.dispose();
    if (ownsPrefs) prefs.dispose();
    if (ownsCollection) collection.dispose();
    return;
  }
  await Navigator.of(context).push(
    pixelRoute<void>(
      context,
      (_) => PixelMediaStage(
        child: VideoFeedPlayer(
          session: session,
          prefs: prefs,
          system: system,
          share: shareService,
          embedded: false,
        ),
      ),
    ),
  );
  session.dispose();
  if (ownsPrefs) prefs.dispose();
  if (ownsCollection) collection.dispose();
}
