import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';
import '../player/music_navigation.dart';
import '../session/music_session.dart';
import '../session/music_track.dart';
import '../widgets/music_track_tile.dart';

/// 本地歌单详情：查看、播放、移除歌曲或删除整个歌单。
class MusicPlaylistPage extends StatelessWidget {
  const MusicPlaylistPage({
    super.key,
    required this.session,
    required this.playlistId,
  });

  final MusicPlaybackSession session;
  final String playlistId;

  Future<void> _showActions(BuildContext context, MusicTrack track) async {
    final t = context.tokens;
    final picked = await showPixelActionSheet<String>(
      context: context,
      title: track.displayTitle,
      actions: [
        PixelSheetAction(icon: t.icons.playlist, label: '下一首播放', value: 'next'),
        PixelSheetAction(
          icon: t.icons.delete,
          label: '从歌单移除',
          value: 'remove',
          danger: true,
        ),
      ],
    );
    if (picked == 'next') {
      unawaited(session.playNext(track));
    } else if (picked == 'remove') {
      await session.taste.removeFromPlaylist(playlistId, track.progressKey);
    }
  }

  Future<void> _deletePlaylist(BuildContext context) async {
    final confirmed = await showPixelDialog<bool>(
      context: context,
      title: '删除歌单',
      subtitle: '只删除歌单，不会删除本地音乐文件。',
      actions: const [
        PixelDialogAction<bool>(label: '取消'),
        PixelDialogAction<bool>(label: '删除', value: true, danger: true),
      ],
    );
    if (confirmed != true) return;
    await session.taste.deletePlaylist(playlistId);
    if (context.mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: ListenableBuilder(
        listenable: Listenable.merge([session, session.taste]),
        builder: (context, _) {
          final playlist = session.taste.playlistById(playlistId);
          if (playlist == null) {
            return PixelPageList(
              children: [
                const PixelPageHeader(title: '歌单', showBack: true),
                SizedBox(height: t.metrics.lg),
                Padding(
                  padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
                  child: PixelEmptyState(
                    icon: t.icons.playlist,
                    message: '歌单已删除。',
                  ),
                ),
              ],
            );
          }
          final tracks = playlist.tracks;
          return PixelPageList(
            children: [
              PixelPageHeader(
                title: playlist.name,
                showBack: true,
                trailing: PixelButton(
                  key: const ValueKey('music-playlist-delete'),
                  label: '删除',
                  onTap: () => unawaited(_deletePlaylist(context)),
                ),
              ),
              SizedBox(height: t.metrics.lg),
              if (tracks.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
                  child: PixelEmptyState(
                    icon: t.icons.playlist,
                    motionTarget: MotionAnchorIds.musicEmptyTarget,
                    message: '歌单里还没有歌曲。',
                  ),
                )
              else ...[
                Text('共 ${tracks.length} 首歌曲', style: t.type.caption),
                SizedBox(height: t.metrics.sm),
                for (var index = 0; index < tracks.length; index += 1)
                  PixelListReveal(
                    key: ValueKey(
                      'music-playlist-track-${tracks[index].progressKey}',
                    ),
                    index: index,
                    child: Padding(
                      padding: EdgeInsets.only(
                        bottom: index == tracks.length - 1 ? 0 : t.metrics.xs,
                      ),
                      child: MusicTrackTile(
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
                        moreKey: ValueKey('music-playlist-more-$index'),
                      ),
                    ),
                  ),
              ],
              SizedBox(height: t.metrics.xl),
            ],
          );
        },
      ),
    );
  }
}
