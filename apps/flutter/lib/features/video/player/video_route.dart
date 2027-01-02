import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/playback/playback.dart';
import '../../../capabilities/player_system/player_system.dart';
import '../../../capabilities/share/share.dart';
import '../../../capabilities/video_feed/video_feed.dart';
import '../../../core/media/cancel.dart';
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
  int initialEpisode = 0,
  PlayerSystem? system,
  MediaShare? share,
  VoidCallback? onPlaybackStarted,
  VideoFeedSource? remoteSource,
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
  final ownsBookmarks = scope?.bookmarks == null;
  final bookmarks =
      scope?.bookmarks ?? VideoBookmarksStore(sink: MemoryVideoBookmarksSink());
  final shareService = share ?? scope?.share ?? createMediaShare();
  await prefs.load();
  await collection.load();
  await bookmarks.load();

  final session = VideoFeedSession(
    engine: engine,
    progress: progressStore,
    collection: collection,
    prefs: prefs,
    bookmarks: bookmarks,
    resolvePlayback:
        (
          seriesId,
          episodeIndex, {
          String? qualityId,
          void Function(double progress)? onProgress,
          CancelToken? cancel,
        }) async {
          final target = series.firstWhere(
            (item) => item.id == seriesId,
            orElse: () => selected,
          );
          if (target.isRemote) {
            final source = remoteSource;
            if (source == null) {
              throw const VideoFeedException('NO_SOURCE', '没有可用的在线视频来源。');
            }
            return source.resolvePlayback(
              seriesId,
              episodeIndex,
              qualityId: qualityId,
              onProgress: onProgress,
              cancel: cancel,
            );
          }
          if (target.episodes.isEmpty) {
            throw const VideoFeedException('NO_PLAYABLE', '这个视频没有可播放的文件。');
          }
          final index = episodeIndex.clamp(0, target.episodes.length - 1);
          final location = target.episodes[index].location;
          if (location == null) {
            throw const VideoFeedException('NO_PLAYABLE', '这个视频没有可播放的文件。');
          }
          return VideoFeedPlayback(location: location);
        },
    onPlaybackStarted: onPlaybackStarted,
  );
  await session.playQueue([selected], initialEpisode: initialEpisode);
  if (!context.mounted) {
    session.dispose();
    if (ownsPrefs) prefs.dispose();
    if (ownsCollection) collection.dispose();
    if (ownsBookmarks) bookmarks.dispose();
    return;
  }
  final route = pixelRoute<void>(
    context,
    (_) => PixelMediaStage(
      child: VideoSeriesPlayer(
        session: session,
        prefs: prefs,
        system: system,
        share: shareService,
        files: scope?.files,
      ),
    ),
    useRouteChrome: false,
  );
  await Navigator.of(context).push(route);
  // 退场动画开始时立刻暂停声音，但保留解码器纹理直到退场动画结束再释放，
  // 避免第一帧就销毁 Texture 造成整屏变黑与主线程释放卡顿。
  final pauseFuture = session.pause().catchError((Object _) {});
  if (route is TransitionRoute<void>) {
    await route.completed;
  }
  await pauseFuture;
  session.dispose();
  if (ownsPrefs) prefs.dispose();
  if (ownsCollection) collection.dispose();
  if (ownsBookmarks) bookmarks.dispose();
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
          files: scope?.files,
        ),
      ),
      useRouteChrome: false,
    ),
  );
}
