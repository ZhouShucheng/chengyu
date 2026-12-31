import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/playback/playback.dart';
import '../../../capabilities/player_system/player_system.dart';
import '../../../capabilities/share/share.dart';
import '../../../capabilities/video_feed/video_feed.dart';
import '../../../capabilities/video_library/video_library.dart';
import '../../../capabilities/video_remote/video_remote.dart';
import '../../../ui/ui.dart';
import '../../media/task.dart';
import '../../media/tasks_page.dart';
import '../../music/session/music_session.dart';
import '../../video_library/video_library_page.dart';
import '../session/video_catalog.dart';
import '../session/video_feed_session.dart';
import '../session/video_prefs_controller.dart';
import '../session/video_progress_store.dart';
import '../session/video_scope.dart';
import '../session/video_stores.dart';
import 'video_cache_page.dart';
import 'video_lists_page.dart';
import 'video_parse_page.dart';
import 'video_search_page.dart';

/// 视频 tab 的首页：搜索、最近播放、四张磁贴与下载管理。
///
/// 骨架与音乐首页一致，但数据全部来自本地视频：没有在线来源时「解析」页
/// 给出明确的空态，不伪造榜单或在线数据。
class VideoHomePage extends StatelessWidget {
  const VideoHomePage({
    super.key,
    required this.session,
    required this.prefs,
    required this.collection,
    required this.catalog,
    required this.library,
    required this.tasks,
    required this.playback,
    required this.progressStore,
    this.playerSystem,
    this.share,
    this.musicSession,
    this.onVideoPlaybackStarted,
    required this.onOpenFeed,
    this.onBack,
  });

  final VideoFeedSession session;
  final VideoPrefsController prefs;
  final VideoCollectionStore collection;
  final VideoCatalog catalog;
  final VideoLibrary library;
  final MediaTaskStore tasks;
  final PlaybackEngine playback;
  final VideoProgressStore progressStore;
  final PlayerSystem? playerSystem;
  final MediaShare? share;
  final MusicPlaybackSession? musicSession;
  final VoidCallback? onVideoPlaybackStarted;
  final VoidCallback onOpenFeed;

  /// 从推荐流进入首页时的返回回调；为空时按根页面样式显示。
  final VoidCallback? onBack;

  VideoFeedSource? _createRemoteSource() {
    if (!VideoFeedRegistry.descriptor('hongguo').available) return null;
    return VideoFeedRegistry.create('hongguo', catalog: () async => const []);
  }

  void _openLocal(BuildContext context) {
    if (!library.supported) {
      showPixelToast(context, '当前平台不支持本地视频库');
      return;
    }
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => PixelPage(
          child: LocalVideoLibraryPage(
            library: library,
            playback: playback,
            playerSystem: playerSystem ?? createPlayerSystem(),
            progressStore: progressStore,
            onVideoPlaybackStarted: onVideoPlaybackStarted,
            showBack: true,
          ),
        ),
      ),
    );
  }

  void _openDownloads(BuildContext context) {
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => TasksPage(
          store: tasks,
          playback: playback,
          playerSystem: playerSystem,
          progressStore: progressStore,
          musicSession: musicSession,
          onVideoPlaybackStarted: onVideoPlaybackStarted,
        ),
      ),
    );
  }

  void _openSearch(BuildContext context) {
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => VideoSearchPage(
          catalog: catalog,
          library: library,
          playback: playback,
          progressStore: progressStore,
          playerSystem: playerSystem,
          share: share,
          onVideoPlaybackStarted: onVideoPlaybackStarted,
          remoteSource: _createRemoteSource(),
          initialOnline: prefs.sourceId == 'hongguo',
          disposeRemoteSource: true,
        ),
      ),
    );
  }

  void _openFavorites(BuildContext context) {
    final remote = _createRemoteSource();
    unawaited(
      Navigator.of(context)
          .push(
            pixelRoute<void>(
              context,
              (_) => VideoCollectionPage(
                kind: VideoCollectionKind.favorites,
                collection: collection,
                library: library,
                playback: playback,
                progressStore: progressStore,
                playerSystem: playerSystem,
                share: share,
                onVideoPlaybackStarted: onVideoPlaybackStarted,
                remoteSource: remote,
              ),
            ),
          )
          .whenComplete(() => remote?.close()),
    );
  }

  void _openRecent(BuildContext context) {
    final remote = _createRemoteSource();
    unawaited(
      Navigator.of(context)
          .push(
            pixelRoute<void>(
              context,
              (_) => VideoCollectionPage(
                kind: VideoCollectionKind.recent,
                collection: collection,
                library: library,
                playback: playback,
                progressStore: progressStore,
                playerSystem: playerSystem,
                share: share,
                onVideoPlaybackStarted: onVideoPlaybackStarted,
                remoteSource: remote,
              ),
            ),
          )
          .whenComplete(() => remote?.close()),
    );
  }

  void _openParse(BuildContext context) {
    Navigator.of(context)
        .push(pixelRoute<void>(context, (_) => const VideoParsePage()));
  }

  void _openCache(BuildContext context, RemoteVideoCacheController cache) {
    final remote = _createRemoteSource();
    unawaited(
      Navigator.of(context)
          .push(
            pixelRoute<void>(
              context,
              (_) => VideoCachePage(
                cache: cache,
                library: library,
                playback: playback,
                progressStore: progressStore,
                playerSystem: playerSystem,
                share: share,
                onVideoPlaybackStarted: onVideoPlaybackStarted,
                remoteSource: remote,
              ),
            ),
          )
          .whenComplete(() => remote?.close()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final cache = VideoScope.maybeOf(context)?.cache;
    return ListenableBuilder(
      listenable: Listenable.merge([collection, ?cache]),
      builder: (context, _) {
        final recent = collection.recent;
        final recentLabel = recent.isEmpty
            ? '还没有播放记录'
            : recent.first.episodeIndex > 0
            ? '${recent.first.title} · 第 ${recent.first.episodeIndex + 1} 集'
            : recent.first.title;
        final cacheEntries = cache?.entries ?? const <RemoteVideoCacheEntry>[];
        final cacheBytes = cache?.totalBytes ?? 0;
        final cacheLabel = cacheEntries.isEmpty
            ? '暂无缓存 · 默认上限 ${formatRemoteVideoCacheLimitMb(prefs.videoCacheLimitMb)}'
            : '已用 ${formatRemoteVideoCacheBytes(cacheBytes)} · ${cacheEntries.length} 集';
        return ListView(
          padding: t.metrics.pagePadding,
          children: [
            PixelPageHeader(
              title: '视频',
              display: onBack == null,
              showBack: onBack != null,
              onBack: onBack,
              actions: [
                PixelHeaderAction(
                  icon: t.icons.play,
                  label: '开始刷剧',
                  onTap: onOpenFeed,
                ),
              ],
            ),
            SizedBox(height: t.metrics.lg),
            _SearchEntry(onTap: () => _openSearch(context)),
            SizedBox(height: t.metrics.md),
            _InfoCard(
              key: const ValueKey('video-recent-card'),
              icon: t.icons.history,
              title: '最近播放',
              subtitle: recentLabel,
              count: recent.length,
              onTap: () => _openRecent(context),
            ),
            if (cache != null && cache.supported) ...[
              SizedBox(height: t.metrics.md),
              _InfoCard(
                key: const ValueKey('video-cache-card'),
                icon: t.icons.download,
                title: '视频缓存',
                subtitle: cacheLabel,
                count: cacheEntries.length,
                onTap: () => _openCache(context, cache),
              ),
            ],
            SizedBox(height: t.metrics.md),
            Row(
              children: [
                Expanded(
                  child: _HomeTile(
                    key: const ValueKey('video-tile-local'),
                    icon: t.icons.folder,
                    label: '本地视频',
                    onTap: () => _openLocal(context),
                  ),
                ),
                SizedBox(width: t.metrics.md),
                Expanded(
                  child: _HomeTile(
                    key: const ValueKey('video-tile-favorites'),
                    icon: t.icons.favorite,
                    label: '收藏',
                    onTap: () => _openFavorites(context),
                  ),
                ),
              ],
            ),
            SizedBox(height: t.metrics.md),
            Row(
              children: [
                Expanded(
                  child: _HomeTile(
                    key: const ValueKey('video-tile-downloads'),
                    icon: t.icons.download,
                    label: '下载管理',
                    onTap: () => _openDownloads(context),
                  ),
                ),
                SizedBox(width: t.metrics.md),
                Expanded(
                  child: _HomeTile(
                    key: const ValueKey('video-tile-parse'),
                    icon: t.icons.link,
                    label: '解析',
                    onTap: () => _openParse(context),
                  ),
                ),
              ],
            ),
            SizedBox(height: t.metrics.lg),
            PixelPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      PixelIcon(
                        t.icons.info,
                        size: t.metrics.icon,
                        color: t.colors.icon,
                      ),
                      SizedBox(width: t.metrics.sm),
                      Expanded(
                        child: Text(
                          session.currentSeries == null
                              ? '上滑刷剧，或者点右上角「开始刷剧」。'
                              : '当前推荐：${session.currentSeries!.title}',
                          style: t.type.caption.copyWith(color: t.colors.label),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SearchEntry extends StatelessWidget {
  const _SearchEntry({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: PixelPanel(
        padding: EdgeInsets.symmetric(
          horizontal: t.metrics.md,
          vertical: t.metrics.sm,
        ),
        child: Row(
          children: [
            PixelIcon(
              t.icons.search,
              size: t.metrics.icon,
              color: t.colors.icon,
            ),
            SizedBox(width: t.metrics.sm),
            Expanded(
              child: Text(
                '搜索本地视频与已下载',
                style: t.type.body.copyWith(color: t.colors.label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.count,
    required this.onTap,
  });

  final ThemeIcon icon;
  final String title;
  final String subtitle;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: PixelPanel(
        child: Row(
          children: [
            PixelIconBox(icon: icon),
            SizedBox(width: t.metrics.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: t.type.heading),
                  SizedBox(height: t.metrics.xs),
                  Text(
                    subtitle,
                    style: t.type.caption.copyWith(color: t.colors.label),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (count > 0)
              PixelChip(label: '$count 部')
            else
              PixelIcon(
                t.icons.chevronRight,
                size: t.metrics.icon,
                color: t.colors.icon,
              ),
          ],
        ),
      ),
    );
  }
}

class _HomeTile extends StatelessWidget {
  const _HomeTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final ThemeIcon icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: PixelPanel(
        padding: EdgeInsets.all(t.metrics.sm),
        child: Row(
          children: [
            PixelIconBox(icon: icon),
            SizedBox(width: t.metrics.sm),
            Expanded(
              child: Text(
                label,
                style: t.type.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
