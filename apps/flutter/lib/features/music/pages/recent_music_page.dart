import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';
import '../player/music_navigation.dart';
import '../session/music_online_cache_controller.dart';
import '../session/music_session.dart';
import '../session/music_track.dart';
import '../widgets/music_track_tile.dart';

/// 最近播放：按播放时间倒序展示最近成功播放过的曲目，可清空记录。
class RecentMusicPage extends StatelessWidget {
  const RecentMusicPage({super.key, required this.session, this.onlineCache});

  final MusicPlaybackSession session;
  final MusicOnlineCacheController? onlineCache;

  Future<void> _showActions(BuildContext context, MusicTrack track) async {
    final t = context.tokens;
    final picked = await showPixelActionSheet<String>(
      context: context,
      title: track.displayTitle,
      actions: [
        PixelSheetAction(icon: t.icons.playlist, label: '下一首播放', value: 'next'),
      ],
    );
    if (picked == 'next') unawaited(session.playNext(track));
  }

  Future<void> _confirmClear(BuildContext context) async {
    final confirmed = await showPixelDialog<bool>(
      context: context,
      title: '清空最近播放',
      subtitle: '清空后不会影响已下载或本地音乐文件。',
      actions: const [
        PixelDialogAction<bool>(label: '取消'),
        PixelDialogAction<bool>(label: '清空', value: true, danger: true),
      ],
    );
    if (confirmed == true) await session.clearRecent();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final tracks = [
            for (final track in session.recentTracks)
              onlineCache?.decorateTrack(track) ?? track,
          ];
          return PixelPageList(
            children: [
              PixelPageHeader(
                title: '最近播放',
                showBack: true,
                trailing: tracks.isEmpty
                    ? null
                    : PixelButton(
                        key: const ValueKey('recent-music-clear'),
                        label: '清空',
                        onTap: () => unawaited(_confirmClear(context)),
                      ),
              ),
              SizedBox(height: t.metrics.lg),
              if (tracks.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
                  child: PixelEmptyState(
                    icon: t.icons.history,
                    motionTarget: MotionAnchorIds.musicEmptyTarget,
                    message: '还没有播放记录。',
                  ),
                )
              else
                for (var index = 0; index < tracks.length; index += 1)
                  PixelListReveal(
                    key: ValueKey(
                      'recent-music-reveal-${tracks[index].progressKey}-$index',
                    ),
                    index: index,
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: index > 0 ? t.metrics.xs : 0,
                      ),
                      child: MusicTrackTile(
                        key: ValueKey('recent-music-row-$index'),
                        track: tracks[index],
                        subtitle: tracks[index].secondaryLine,
                        highlighted:
                            session.currentTrack?.progressKey ==
                            tracks[index].progressKey,
                        onTap: () => unawaited(
                          playMusicQueue(
                            context,
                            session,
                            tracks,
                            startIndex: index,
                          ),
                        ),
                        onMore: () =>
                            unawaited(_showActions(context, tracks[index])),
                        moreKey: ValueKey('recent-music-more-$index'),
                      ),
                    ),
                  ),
              SizedBox(height: t.metrics.xl),
            ],
          );
        },
      ),
    );
  }
}
