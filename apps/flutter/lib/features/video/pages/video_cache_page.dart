import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/playback/playback.dart';
import '../../../capabilities/player_system/player_system.dart';
import '../../../capabilities/share/share.dart';
import '../../../capabilities/video_feed/video_feed.dart';
import '../../../capabilities/video_library/video_library.dart';
import '../../../capabilities/video_remote/video_remote.dart';
import '../../../ui/ui.dart';
import '../player/video_route.dart';
import '../session/video_models.dart';
import '../session/video_progress_store.dart';
import '../session/video_scope.dart';
import '../widgets/video_thumb.dart';

/// 在线视频缓存列表页：查看已缓存分集、占用大小与比例，支持点击播放、单条删除与清空。
class VideoCachePage extends StatefulWidget {
  const VideoCachePage({
    super.key,
    required this.cache,
    required this.library,
    required this.playback,
    required this.progressStore,
    this.playerSystem,
    this.share,
    this.onVideoPlaybackStarted,
    this.remoteSource,
  });

  final RemoteVideoCacheController cache;
  final VideoLibrary library;
  final PlaybackEngine playback;
  final VideoProgressStore progressStore;
  final PlayerSystem? playerSystem;
  final MediaShare? share;
  final VoidCallback? onVideoPlaybackStarted;
  final VideoFeedSource? remoteSource;

  @override
  State<VideoCachePage> createState() => _VideoCachePageState();
}

class _VideoCachePageState extends State<VideoCachePage> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.cache.refresh());
  }

  Future<void> _play(RemoteVideoCacheEntry entry) async {
    final source = widget.remoteSource;
    if (source == null) {
      showPixelToast(context, '当前平台暂不支持在线视频播放');
      return;
    }
    final seriesId = entry.seriesId.trim();
    if (seriesId.isEmpty) {
      showPixelToast(context, '缓存记录缺少剧集信息');
      return;
    }
    final series = VideoSeries(
      id: seriesId,
      title: entry.title.trim().isEmpty ? '已缓存视频' : entry.title.trim(),
      sourceId: entry.sourceId,
      sourceLabel: entry.sourceLabel,
      coverUrl: entry.coverUrl,
      duration: entry.durationMs > 0
          ? Duration(milliseconds: entry.durationMs)
          : Duration.zero,
      episodes: [
        VideoEpisodeInfo(
          index: entry.episodeIndex,
          title: '第 ${entry.episodeIndex + 1} 集',
          episodeId: entry.episodeId.isEmpty ? null : entry.episodeId,
          duration: entry.durationMs > 0
              ? Duration(milliseconds: entry.durationMs)
              : Duration.zero,
        ),
      ],
    );
    await openVideoSeriesPlayer(
      context,
      series: [series],
      initialIndex: 0,
      initialEpisode: entry.episodeIndex,
      engine: widget.playback,
      progressStore: widget.progressStore,
      system: widget.playerSystem,
      share: widget.share,
      onPlaybackStarted: widget.onVideoPlaybackStarted,
      remoteSource: source,
    );
  }

  Future<void> _remove(RemoteVideoCacheEntry entry) async {
    await widget.cache.remove(entry.key);
    if (!mounted) return;
    showPixelToast(context, '已删除缓存');
  }

  Future<void> _confirmClear() async {
    final confirmed = await showPixelDialog<bool>(
      context: context,
      title: '清空视频缓存',
      subtitle: '清空后已缓存的视频片段将被删除，播放记录与收藏不受影响。',
      actions: const [
        PixelDialogAction<bool>(label: '取消'),
        PixelDialogAction<bool>(label: '清空', value: true, danger: true),
      ],
    );
    if (confirmed != true) return;
    await widget.cache.clear();
    if (!mounted) return;
    showPixelToast(context, '已清空视频缓存');
  }

  String _subtitle(RemoteVideoCacheEntry entry) {
    final percent = (entry.ratio * 100).round();
    final parts = <String>[
      if (entry.sourceLabel.isNotEmpty) entry.sourceLabel,
      '第 ${entry.episodeIndex + 1} 集',
      if (entry.qualityLabel.isNotEmpty) entry.qualityLabel,
      if (entry.totalSize > 0)
        '已缓存 ${formatRemoteVideoCacheBytes(entry.cachedBytes)} / $percent%'
      else
        '已缓存 ${formatRemoteVideoCacheBytes(entry.cachedBytes)}',
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final limitMb = VideoScope.maybeOf(context)?.prefs.videoCacheLimitMb;
    return PixelPage(
      child: ListenableBuilder(
        listenable: widget.cache,
        builder: (context, _) {
          final entries = widget.cache.entries;
          final totalLabel = formatRemoteVideoCacheBytes(
            widget.cache.totalBytes,
          );
          final capLabel = formatRemoteVideoCacheLimitMb(
            limitMb ?? (widget.cache.maxBytes ~/ (1024 * 1024)),
          );
          return PixelPageList(
            controller: null,
            children: [
              PixelPageHeader(
                title: '视频缓存',
                showBack: true,
                actions: [
                  if (entries.isNotEmpty)
                    PixelHeaderAction(
                      icon: t.icons.delete,
                      label: '清空',
                      onTap: () => unawaited(_confirmClear()),
                    ),
                ],
              ),
              SizedBox(height: t.metrics.md),
              PixelPanel(
                padding: EdgeInsets.all(t.metrics.md),
                child: Row(
                  children: [
                    PixelIcon(
                      t.icons.download,
                      size: t.metrics.icon,
                      color: t.colors.icon,
                    ),
                    SizedBox(width: t.metrics.sm),
                    Expanded(
                      child: Text(
                        '已用 $totalLabel · 上限 $capLabel',
                        key: const ValueKey('video-cache-summary'),
                        style: t.type.caption.copyWith(color: t.colors.label),
                      ),
                    ),
                    Text(
                      '${entries.length} 集',
                      style: t.type.caption.copyWith(color: t.colors.muted),
                    ),
                  ],
                ),
              ),
              SizedBox(height: t.metrics.md),
              if (entries.isEmpty)
                PixelEmptyState(
                  icon: t.icons.movie,
                  message: '还没有视频缓存。观看过的在线视频会自动缓存在这里。',
                )
              else
                for (var index = 0; index < entries.length; index += 1)
                  PixelListReveal(
                    key: ValueKey('video-cache-reveal-${entries[index].key}'),
                    index: index,
                    child: Padding(
                      padding: EdgeInsets.only(bottom: t.metrics.sm),
                      child: _CacheRow(
                        entry: entries[index],
                        subtitle: _subtitle(entries[index]),
                        library: widget.library,
                        onTap: () => unawaited(_play(entries[index])),
                        onDelete: () => unawaited(_remove(entries[index])),
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _CacheRow extends StatelessWidget {
  const _CacheRow({
    required this.entry,
    required this.subtitle,
    required this.library,
    required this.onTap,
    required this.onDelete,
  });

  final RemoteVideoCacheEntry entry;
  final String subtitle;
  final VideoLibrary library;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final title = entry.title.trim().isEmpty ? '已缓存视频' : entry.title.trim();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: PixelPanel(
        padding: EdgeInsets.all(t.metrics.sm),
        child: Row(
          children: [
            VideoThumb(
              library: library,
              title: title,
              networkUrl: entry.coverUrl,
              size: t.metrics.historyThumb,
            ),
            SizedBox(width: t.metrics.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: t.type.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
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
            SizedBox(width: t.metrics.sm),
            PixelIconButton(
              key: ValueKey('video-cache-delete-${entry.hash}'),
              icon: t.icons.delete,
              label: '删除缓存',
              flat: true,
              onTap: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}
