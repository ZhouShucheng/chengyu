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
import 'video_series_player.dart';

/// 从下载历史 / 本地视频库 / 搜索 / 收藏打开默认竖屏播放器。
///
/// 只播选中的这一部剧；同一部剧内上下滑切换分集，不再把入口列表当成
/// 竖滑推荐队列。偏好、收藏与分享优先取 [VideoScope]。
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
  final selected = series[initialIndex.clamp(0, series.length - 1)];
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

  final session = VideoFeedSession(
    engine: engine,
    progress: progressStore,
    collection: collection,
    prefs: prefs,
    resolvePlayback: (seriesId, episodeIndex) async {
      if (seriesId != selected.id) {
        throw const VideoFeedException('SERIES_NOT_FOUND', '这个视频已经不在了。');
      }
      final index = episodeIndex.clamp(0, selected.episodes.length - 1);
      return VideoFeedPlayback(location: selected.episodes[index].location);
    },
    onPlaybackStarted: onPlaybackStarted,
  );
  await session.playQueue([selected]);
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
        child: VideoSeriesPlayer(
          session: session,
          prefs: prefs,
          system: system,
          share: shareService,
        ),
      ),
    ),
  );
  session.dispose();
  if (ownsPrefs) prefs.dispose();
  if (ownsCollection) collection.dispose();
}

/// 从推荐流进入整部剧：共用同一个播放会话（仍然只有一个解码器），
/// 退出整剧页时回到推荐流并保留最新集 / 位置与播放状态。
Future<void> openVideoSeriesFromFeed(
  BuildContext context, {
  required VideoFeedSession session,
  PlayerSystem? system,
  MediaShare? share,
}) async {
  if (session.currentSeries == null) return;
  final scope = VideoScope.maybeOf(context);
  final shareService = share ?? scope?.share ?? createMediaShare();
  await Navigator.of(context).push(
    pixelRoute<void>(
      context,
      (_) => PixelMediaStage(
        child: VideoSeriesPlayer(
          session: session,
          prefs: session.prefs,
          system: system,
          share: shareService,
          keepPortraitOnExit: true,
        ),
      ),
    ),
  );
}
