import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';
import '../../media/media_format.dart';
import '../player/music_navigation.dart';
import '../session/music_database.dart';
import '../session/music_online_cache_controller.dart';
import '../session/music_session.dart';
import '../session/music_track.dart';
import '../widgets/music_track_tile.dart';

/// 在线缓存：展示已完整缓存的在线歌曲，点按以当前缓存列表为队列离线播放。
class OnlineCachePage extends StatefulWidget {
  const OnlineCachePage({
    super.key,
    required this.session,
    required this.cache,
  });

  final MusicPlaybackSession session;
  final MusicOnlineCacheController cache;

  @override
  State<OnlineCachePage> createState() => _OnlineCachePageState();
}

class _OnlineCachePageState extends State<OnlineCachePage> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.cache.init().then((_) => widget.cache.pruneMissing()));
  }

  List<MusicTrack> _tracks(List<MusicCacheEntry> entries) => [
    for (final entry in entries) widget.cache.decorateTrack(entry.track),
  ];

  Future<void> _play(List<MusicTrack> tracks, int index) async {
    await playMusicQueue(context, widget.session, tracks, startIndex: index);
  }

  Future<void> _showActions(MusicCacheEntry entry) async {
    final t = context.tokens;
    final picked = await showPixelActionSheet<String>(
      context: context,
      title: entry.track.displayTitle,
      actions: [
        PixelSheetAction(
          icon: t.icons.delete,
          label: '删除缓存',
          value: 'delete',
          danger: true,
        ),
      ],
    );
    if (!mounted || picked != 'delete') return;
    await widget.cache.deleteEntry(entry.cacheId);
  }

  Future<void> _confirmClear() async {
    final confirmed = await showPixelDialog<bool>(
      context: context,
      title: '清空在线缓存',
      subtitle: '清空后无法恢复，最近播放不受影响。',
      actions: const [
        PixelDialogAction<bool>(label: '取消'),
        PixelDialogAction<bool>(label: '清空', value: true, danger: true),
      ],
    );
    if (confirmed == true) await widget.cache.clearAll();
  }

  String _subtitle(MusicCacheEntry entry, MusicTrack track) {
    final parts = <String>[
      track.displayArtist,
      if (track.displaySource.isNotEmpty) track.displaySource,
      if (entry.preview) '试听',
      formatBytes(entry.sizeBytes),
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: ListenableBuilder(
        listenable: widget.cache,
        builder: (context, _) {
          final entries = widget.cache.entries;
          final tracks = _tracks(entries);
          return PixelPageList(
            children: [
              PixelPageHeader(
                title: '在线缓存',
                showBack: true,
                trailing: entries.isEmpty
                    ? null
                    : PixelButton(
                        key: const ValueKey('online-cache-clear'),
                        label: '清空',
                        onTap: () => unawaited(_confirmClear()),
                      ),
              ),
              SizedBox(height: t.metrics.lg),
              if (entries.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
                  child: PixelEmptyState(
                    icon: t.icons.download,
                    motionTarget: MotionAnchorIds.musicEmptyTarget,
                    message: '还没有缓存歌曲。',
                  ),
                )
              else ...[
                Text(
                  '共 ${entries.length} 首 · ${formatBytes(widget.cache.totalBytes)}',
                  style: t.type.caption,
                ),
                SizedBox(height: t.metrics.sm),
                for (var index = 0; index < entries.length; index += 1)
                  PixelListReveal(
                    key: ValueKey(
                      'online-cache-reveal-${tracks[index].progressKey}-$index',
                    ),
                    index: index,
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: index > 0 ? t.metrics.xs : 0,
                      ),
                      child: MusicTrackTile(
                        key: ValueKey('online-cache-row-$index'),
                        track: tracks[index],
                        subtitle: _subtitle(entries[index], tracks[index]),
                        highlighted:
                            widget.session.currentTrack?.progressKey ==
                            tracks[index].progressKey,
                        onTap: () => unawaited(_play(tracks, index)),
                        onMore: () => unawaited(_showActions(entries[index])),
                        moreKey: ValueKey('online-cache-more-$index'),
                      ),
                    ),
                  ),
                SizedBox(height: t.metrics.xl),
              ],
            ],
          );
        },
      ),
    );
  }
}
