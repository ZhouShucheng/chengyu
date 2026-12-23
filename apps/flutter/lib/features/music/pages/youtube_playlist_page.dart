import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../ui/ui.dart';
import '../player/music_navigation.dart';
import '../session/music_session.dart';
import '../session/music_track.dart';
import '../session/youtube_account_library_controller.dart';
import '../widgets/music_track_tile.dart';
import '../widgets/youtube_account_dialogs.dart';

/// YouTube 歌单详情：查看歌单曲目、播放、移除曲目。
class YoutubePlaylistPage extends StatefulWidget {
  const YoutubePlaylistPage({
    super.key,
    required this.library,
    required this.playlistId,
    required this.session,
  });

  final YoutubeAccountLibraryController library;
  final String playlistId;
  final MusicPlaybackSession session;

  @override
  State<YoutubePlaylistPage> createState() => _YoutubePlaylistPageState();
}

class _YoutubePlaylistPageState extends State<YoutubePlaylistPage> {
  bool _loadScheduled = false;

  @override
  void initState() {
    super.initState();
    widget.library.addListener(_onLibraryChanged);
    _scheduleLoad();
  }

  @override
  void didUpdateWidget(covariant YoutubePlaylistPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.library != widget.library ||
        oldWidget.playlistId != widget.playlistId) {
      oldWidget.library.removeListener(_onLibraryChanged);
      widget.library.addListener(_onLibraryChanged);
      _scheduleLoad();
    }
  }

  @override
  void dispose() {
    widget.library.removeListener(_onLibraryChanged);
    super.dispose();
  }

  void _scheduleLoad() {
    if (_loadScheduled) return;
    _loadScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadScheduled = false;
      if (!mounted) return;
      _loadPage();
    });
  }

  void _loadPage() {
    final library = widget.library;
    if (!library.isLoggedIn) return;
    final playlist = library.playlistById(widget.playlistId);
    if (playlist == null) {
      if (library.status == YoutubeLibraryStatus.idle) {
        unawaited(library.ensureLoaded());
      }
      return;
    }
    unawaited(library.ensurePlaylistTracks(playlist));
  }

  void _onLibraryChanged() {
    if (!mounted) return;
    final library = widget.library;
    if (!library.isLoggedIn) return;
    final playlist = library.playlistById(widget.playlistId);
    if (playlist == null) {
      if (library.status == YoutubeLibraryStatus.idle) _scheduleLoad();
      return;
    }
    if (library.playlistTracksState(playlist.id).status ==
        YoutubeTrackListStatus.idle) {
      _scheduleLoad();
    }
  }

  Future<void> _showTrackActions(MusicTrack track) async {
    final playlist = widget.library.playlistById(widget.playlistId);
    if (playlist == null) return;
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
    if (!mounted || picked == null) return;
    if (picked == 'next') {
      unawaited(widget.session.playNext(track));
      return;
    }
    try {
      await widget.library.removeFromPlaylist(playlist, track);
      if (mounted) showPixelToast(context, '已从歌单移除');
    } on MusicFeedException catch (failure) {
      if (mounted) showPixelToast(context, failure.message);
    } catch (_) {
      if (mounted) showPixelToast(context, '操作失败，请稍后重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: ListenableBuilder(
        listenable: Listenable.merge([widget.library, widget.session]),
        builder: (context, _) {
          final library = widget.library;
          final playlist = library.playlistById(widget.playlistId);
          if (playlist == null) {
            return PixelPageList(
              children: [
                const PixelPageHeader(title: '歌单', showBack: true),
                SizedBox(height: t.metrics.lg),
                if (!library.isLoggedIn)
                  PixelEmptyState(
                    key: const ValueKey('youtube-playlist-login'),
                    icon: t.icons.person,
                    message: '登录 YouTube 后查看歌单。',
                    action: PixelButton(
                      label: '登录 YouTube',
                      primary: true,
                      onTap: () => unawaited(
                        ensureYoutubeAccountLogin(context, library),
                      ),
                    ),
                  )
                else if (library.status == YoutubeLibraryStatus.loading ||
                    library.status == YoutubeLibraryStatus.idle)
                  PixelEmptyState(
                    key: const ValueKey('youtube-playlist-loading'),
                    icon: t.icons.playlist,
                    message: '正在加载歌单…',
                  )
                else if (library.status == YoutubeLibraryStatus.error)
                  PixelEmptyState(
                    key: const ValueKey('youtube-playlist-library-error'),
                    icon: t.icons.refresh,
                    message: library.error ?? 'YouTube 账号数据加载失败，请稍后重试',
                    action: PixelButton(
                      key: const ValueKey('youtube-playlist-library-retry'),
                      label: '重试',
                      onTap: () => unawaited(library.refresh()),
                    ),
                  )
                else
                  PixelEmptyState(
                    key: const ValueKey('youtube-playlist-missing'),
                    icon: t.icons.playlist,
                    message: '歌单不存在或已删除。',
                  ),
              ],
            );
          }
          final state = library.playlistTracksState(playlist.id);
          final tracks = state.tracks;
          final loading =
              state.status == YoutubeTrackListStatus.loading && tracks.isEmpty;
          final error = state.status == YoutubeTrackListStatus.error
              ? (state.error ?? '歌单歌曲加载失败，请稍后重试')
              : null;
          final totalCount = playlist.trackCount;
          final countLabel = totalCount != null
              ? '共 $totalCount 首歌曲'
              : tracks.isEmpty && state.status != YoutubeTrackListStatus.ready
              ? null
              : state.hasMore
              ? '已加载 ${tracks.length} 首歌曲'
              : '共 ${tracks.length} 首歌曲';
          return PixelPageList(
            children: [
              PixelPageHeader(
                title: playlist.title,
                showBack: true,
                trailing: PixelIconButton(
                  key: const ValueKey('youtube-playlist-refresh'),
                  icon: t.icons.refresh,
                  label: '刷新',
                  flat: true,
                  onTap: () => unawaited(
                    library.loadPlaylistTracks(playlist, refresh: true),
                  ),
                ),
              ),
              if (countLabel != null) ...[
                SizedBox(height: t.metrics.sm),
                Text(countLabel, style: t.type.caption),
              ],
              SizedBox(height: t.metrics.sm),
              if (loading)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
                  child: PixelEmptyState(
                    key: const ValueKey('youtube-playlist-loading'),
                    icon: t.icons.music,
                    message: '正在加载歌曲…',
                  ),
                )
              else if (error != null && tracks.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: t.metrics.lg),
                  child: PixelEmptyState(
                    key: const ValueKey('youtube-playlist-error'),
                    icon: t.icons.refresh,
                    message: error,
                    action: PixelButton(
                      key: const ValueKey('youtube-playlist-retry'),
                      label: '重试',
                      onTap: () => unawaited(
                        library.loadPlaylistTracks(playlist, refresh: true),
                      ),
                    ),
                  ),
                )
              else if (tracks.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
                  child: PixelEmptyState(
                    key: const ValueKey('youtube-playlist-empty'),
                    icon: t.icons.playlist,
                    message: '歌单里还没有歌曲。',
                  ),
                )
              else ...[
                for (var index = 0; index < tracks.length; index += 1) ...[
                  if (index > 0) SizedBox(height: t.metrics.xs),
                  MusicTrackTile(
                    key: ValueKey(
                      'youtube-playlist-track-${tracks[index].progressKey}',
                    ),
                    track: tracks[index],
                    subtitle: tracks[index].artistAlbumLine,
                    highlighted:
                        widget.session.currentTrack?.progressKey ==
                        tracks[index].progressKey,
                    onTap: () => unawaited(
                      playMusicQueue(
                        context,
                        widget.session,
                        tracks,
                        startIndex: index,
                        youtubeLibrary: library,
                      ),
                    ),
                    onMore: () => unawaited(_showTrackActions(tracks[index])),
                    moreKey: ValueKey('youtube-playlist-more-$index'),
                  ),
                ],
                if (state.hasMore) ...[
                  SizedBox(height: t.metrics.sm),
                  PixelButton(
                    key: const ValueKey('youtube-playlist-load-more'),
                    label: '加载更多',
                    onTap: () =>
                        unawaited(library.loadMorePlaylistTracks(playlist)),
                  ),
                ],
              ],
              SizedBox(height: t.metrics.xl),
            ],
          );
        },
      ),
    );
  }
}
