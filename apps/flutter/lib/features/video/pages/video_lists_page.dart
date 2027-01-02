import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/playback/playback.dart';
import '../../../capabilities/player_system/player_system.dart';
import '../../../capabilities/share/share.dart';
import '../../../capabilities/video_feed/video_feed.dart';
import '../../../capabilities/video_library/video_library.dart';
import '../../../ui/ui.dart';
import '../player/video_route.dart';
import '../session/video_models.dart';
import '../session/video_progress_store.dart';
import '../session/video_stores.dart';
import '../widgets/video_thumb.dart';

enum VideoCollectionKind { favorites, recent }

/// 收藏 / 最近播放列表：点任意一条从那部剧开始播，右侧是移除动作。
class VideoCollectionPage extends StatelessWidget {
  const VideoCollectionPage({
    super.key,
    required this.kind,
    required this.collection,
    required this.library,
    required this.playback,
    required this.progressStore,
    this.playerSystem,
    this.share,
    this.onVideoPlaybackStarted,
    this.remoteSource,
  });

  final VideoCollectionKind kind;
  final VideoCollectionStore collection;
  final VideoLibrary library;
  final PlaybackEngine playback;
  final VideoProgressStore progressStore;
  final PlayerSystem? playerSystem;
  final MediaShare? share;
  final VoidCallback? onVideoPlaybackStarted;
  final VideoFeedSource? remoteSource;

  bool get _favorites => kind == VideoCollectionKind.favorites;

  String get _title => _favorites ? '收藏' : '最近播放';

  String get _emptyMessage => _favorites ? '还没有收藏视频。点播放器右侧的心形收藏。' : '还没有播放记录。';

  Future<void> _play(
    BuildContext context,
    List<VideoCollectionEntry> entries,
    int index,
  ) async {
    await openVideoSeriesPlayer(
      context,
      series: [for (final entry in entries) entry.toSeries()],
      initialIndex: index,
      initialEpisode: entries[index].episodeIndex,
      engine: playback,
      progressStore: progressStore,
      system: playerSystem,
      share: share,
      onPlaybackStarted: onVideoPlaybackStarted,
      remoteSource: remoteSource,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: collection,
      builder: (context, _) {
        final entries = _favorites ? collection.favorites : collection.recent;
        return PixelPage(
          child: PixelPageList(
            controller: null,
            children: [
              PixelPageHeader(
                title: _title,
                showBack: true,
                actions: [
                  if (!_favorites && entries.isNotEmpty)
                    PixelHeaderAction(
                      icon: context.tokens.icons.delete,
                      label: '清空',
                      onTap: () async {
                        await collection.clearRecent();
                        if (context.mounted) {
                          showPixelToast(context, '已清空最近播放');
                        }
                      },
                    ),
                ],
              ),
              SizedBox(height: context.tokens.metrics.lg),
              if (entries.isEmpty)
                PixelEmptyState(
                  icon: _favorites
                      ? context.tokens.icons.favorite
                      : context.tokens.icons.history,
                  message: _emptyMessage,
                )
              else
                for (var index = 0; index < entries.length; index += 1)
                  PixelListReveal(
                    key: ValueKey('video-list-reveal-${entries[index].id}'),
                    index: index,
                    child: Padding(
                      padding: EdgeInsets.only(
                        bottom: context.tokens.metrics.sm,
                      ),
                      child: _CollectionRow(
                        entry: entries[index],
                        library: library,
                        favorite: _favorites,
                        onTap: () => _play(context, entries, index),
                        onAction: () async {
                          if (_favorites) {
                            await collection.toggleFavorite(
                              entries[index].toSeries(),
                            );
                            if (context.mounted) {
                              showPixelToast(context, '已取消收藏');
                            }
                          } else {
                            await collection.removeRecent(entries[index].id);
                          }
                        },
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _CollectionRow extends StatelessWidget {
  const _CollectionRow({
    required this.entry,
    required this.library,
    required this.favorite,
    required this.onTap,
    required this.onAction,
  });

  final VideoCollectionEntry entry;
  final VideoLibrary library;
  final bool favorite;
  final VoidCallback onTap;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final subtitle = <String>[
      entry.sourceLabel,
      if (entry.folder != null && entry.folder!.trim().isNotEmpty)
        entry.folder!.trim(),
      if (entry.episodeIndex > 0) '第 ${entry.episodeIndex + 1} 集',
      if (entry.position > Duration.zero) formatVideoClock(entry.position),
    ].join(' · ');
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: PixelPanel(
        padding: EdgeInsets.all(t.metrics.sm),
        child: Row(
          children: [
            VideoThumb(
              library: library,
              title: entry.title,
              uri: entry.location?.isContentUri ?? false
                  ? entry.location!.value
                  : null,
              networkUrl: entry.coverUrl,
              size: t.metrics.historyThumb,
            ),
            SizedBox(width: t.metrics.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.title,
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
              icon: favorite ? t.icons.favoriteFilled : t.icons.close,
              label: favorite ? '取消收藏' : '移除',
              flat: true,
              onTap: onAction,
            ),
          ],
        ),
      ),
    );
  }
}
