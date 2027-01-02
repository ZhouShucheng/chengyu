import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';
import '../player/music_navigation.dart';
import '../session/local_music_index.dart';
import '../session/music_session.dart';
import '../session/music_sources.dart';
import '../session/music_track.dart';
import '../widgets/music_artwork.dart';
import '../widgets/music_track_tile.dart';

/// 本地音乐的分组详情页：艺术家（曲目列表）或专辑（封面 + 曲目列表）。
class LocalMusicGroupPage extends StatelessWidget {
  const LocalMusicGroupPage({
    super.key,
    required this.session,
    required this.group,
    required this.album,
  });

  final MusicPlaybackSession session;
  final LocalMusicGroup group;

  /// 专辑页显示封面头图；艺术家页不显示。
  final bool album;

  List<MusicTrack> get _tracks => [
    for (final item in group.items) localMusicTrack(item),
  ];

  Future<void> _play(BuildContext context, int index) async {
    await playMusicQueue(context, session, _tracks, startIndex: index);
  }

  Future<void> _showItemActions(BuildContext context, int index) async {
    final t = context.tokens;
    final picked = await showPixelActionSheet<String>(
      context: context,
      title: group.items[index].displayTitle,
      actions: [
        PixelSheetAction(icon: t.icons.playlist, label: '下一首播放', value: 'next'),
      ],
    );
    if (picked == 'next') unawaited(session.playNext(_tracks[index]));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final tracks = _tracks;
          return CustomScrollView(
            key: const ValueKey('local-music-group-scroll'),
            slivers: [
              SliverPadding(
                padding: t.metrics.pagePadding.copyWith(bottom: 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PixelPageHeader(
                        title: group.name,
                        subtitle: group.subtitle,
                        showBack: true,
                      ),
                      SizedBox(height: t.metrics.md),
                      if (album && tracks.isNotEmpty)
                        Center(
                          child: MusicArtwork(
                            track: tracks.first,
                            size: t.metrics.coverThumb * 2,
                            radius: t.metrics.thumbRadius,
                          ),
                        ),
                      if (album && tracks.isNotEmpty)
                        SizedBox(height: t.metrics.md),
                      PixelButton(
                        key: const ValueKey('local-music-group-play-all'),
                        label: '播放全部',
                        primary: true,
                        expanded: true,
                        onTap: tracks.isEmpty
                            ? null
                            : () => unawaited(_play(context, 0)),
                      ),
                      SizedBox(height: t.metrics.sm),
                    ],
                  ),
                ),
              ),
              SliverList.builder(
                itemCount: tracks.length,
                itemBuilder: (context, index) {
                  final track = tracks[index];
                  final highlighted =
                      session.currentTrack?.progressKey == track.progressKey;
                  return PixelListReveal(
                    key: ValueKey(
                      'local-music-group-reveal-${track.progressKey}-$index',
                    ),
                    index: index,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: t.metrics.pagePadding.left * 0.5,
                      ),
                      child: MusicTrackTile(
                        key: ValueKey(
                          'local-music-group-track-${track.title}-$index',
                        ),
                        track: track,
                        subtitle: localMusicSubtitle(group.items[index]),
                        highlighted: highlighted,
                        onTap: () => unawaited(_play(context, index)),
                        onMore: () =>
                            unawaited(_showItemActions(context, index)),
                        moreKey: ValueKey('local-music-group-more-$index'),
                      ),
                    ),
                  );
                },
              ),
              SliverPadding(
                padding: EdgeInsets.only(bottom: t.metrics.xl),
                sliver: const SliverToBoxAdapter(child: SizedBox.shrink()),
              ),
            ],
          );
        },
      ),
    );
  }
}
