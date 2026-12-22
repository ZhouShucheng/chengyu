import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../capabilities/music_feed/sources/netease/netease_models.dart';
import '../../../ui/ui.dart';
import '../player/music_navigation.dart';
import '../session/music_session.dart';
import '../session/music_track.dart';
import '../session/netease_account_library_controller.dart';
import '../widgets/music_track_tile.dart';
import '../widgets/netease_account_dialogs.dart';

/// 网易云音乐歌单详情：查看官方歌单歌曲、播放、移除自建歌单歌曲。
class NeteasePlaylistPage extends StatefulWidget {
  const NeteasePlaylistPage({
    super.key,
    required this.library,
    required this.playlistId,
    required this.session,
  });

  final NeteaseAccountLibraryController library;
  final String playlistId;
  final MusicPlaybackSession session;

  @override
  State<NeteasePlaylistPage> createState() => _NeteasePlaylistPageState();
}

class _NeteasePlaylistPageState extends State<NeteasePlaylistPage> {
  bool _loadScheduled = false;

  @override
  void initState() {
    super.initState();
    widget.library.addListener(_onLibraryChanged);
    _scheduleLoad();
  }

  @override
  void didUpdateWidget(covariant NeteasePlaylistPage oldWidget) {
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
      if (library.status == NeteaseLibraryStatus.idle) {
        unawaited(library.ensureLoaded());
      }
      return;
    }
    if (playlist.isLiked) {
      unawaited(library.ensureFavoritesLoaded());
    } else {
      unawaited(library.ensurePlaylistTracks(playlist));
    }
  }

  void _onLibraryChanged() {
    if (!mounted) return;
    final library = widget.library;
    if (!library.isLoggedIn) return;
    final playlist = library.playlistById(widget.playlistId);
    if (playlist == null) {
      if (library.status == NeteaseLibraryStatus.idle) _scheduleLoad();
      return;
    }
    if (playlist.isLiked) {
      if (library.favoritesState.status == NeteaseTrackListStatus.idle) {
        _scheduleLoad();
      }
    } else if (library.playlistTracksState(playlist.id).status ==
        NeteaseTrackListStatus.idle) {
      _scheduleLoad();
    }
  }

  Future<void> _showTrackActions(
    BuildContext context,
    NeteaseAccountPlaylist playlist,
    MusicTrack track,
  ) async {
    final t = context.tokens;
    final actions = <PixelSheetAction<String>>[
      PixelSheetAction(icon: t.icons.playlist, label: '下一首播放', value: 'next'),
      if (playlist.isLiked)
        PixelSheetAction(
          icon: t.icons.favorite,
          label: '取消收藏',
          value: 'unfavorite',
          danger: true,
        )
      else if (playlist.isEditable)
        PixelSheetAction(
          icon: t.icons.delete,
          label: '从歌单移除',
          value: 'remove',
          danger: true,
        ),
    ];
    if (actions.length == 1) {
      unawaited(widget.session.playNext(track));
      return;
    }
    final picked = await showPixelActionSheet<String>(
      context: context,
      title: track.displayTitle,
      actions: actions,
    );
    if (!context.mounted || picked == null) return;
    if (picked == 'next') {
      unawaited(widget.session.playNext(track));
      return;
    }
    try {
      if (picked == 'unfavorite') {
        await widget.library.toggleFavorite(track);
        if (context.mounted) showPixelToast(context, '已取消收藏');
      } else if (picked == 'remove') {
        await widget.library.removeFromPlaylist(playlist, track);
        if (context.mounted) showPixelToast(context, '已从歌单移除');
      }
    } on MusicFeedException catch (failure) {
      if (context.mounted) showPixelToast(context, failure.message);
    } catch (_) {
      if (context.mounted) showPixelToast(context, '操作失败，请稍后重试');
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
                    key: const ValueKey('netease-playlist-login'),
                    icon: t.icons.person,
                    message: '登录网易云音乐后查看歌单。',
                    action: PixelButton(
                      label: '登录网易云音乐',
                      primary: true,
                      onTap: () => unawaited(
                        ensureNeteaseAccountLogin(context, library),
                      ),
                    ),
                  )
                else if (library.status == NeteaseLibraryStatus.loading ||
                    library.status == NeteaseLibraryStatus.idle)
                  PixelEmptyState(
                    key: const ValueKey('netease-playlist-loading'),
                    icon: t.icons.playlist,
                    message: '正在加载歌单…',
                  )
                else if (library.status == NeteaseLibraryStatus.error)
                  PixelEmptyState(
                    key: const ValueKey('netease-playlist-library-error'),
                    icon: t.icons.refresh,
                    message: library.error ?? '网易云音乐账号数据加载失败，请稍后重试',
                    action: PixelButton(
                      key: const ValueKey('netease-playlist-library-retry'),
                      label: '重试',
                      onTap: () => unawaited(library.refresh()),
                    ),
                  )
                else
                  PixelEmptyState(
                    key: const ValueKey('netease-playlist-missing'),
                    icon: t.icons.playlist,
                    message: '歌单不存在或已删除。',
                  ),
              ],
            );
          }
          final isLiked = playlist.isLiked;
          final state = isLiked
              ? library.favoritesState
              : library.playlistTracksState(playlist.id);
          final tracks = state.tracks;
          final loading =
              state.status == NeteaseTrackListStatus.loading && tracks.isEmpty;
          final error = state.status == NeteaseTrackListStatus.error
              ? (state.error ?? '歌单歌曲加载失败，请稍后重试')
              : null;
          final totalCount = playlist.trackCount;
          final countLabel = totalCount != null
              ? (isLiked ? '共 $totalCount 首喜欢歌曲' : '共 $totalCount 首歌曲')
              : tracks.isEmpty && state.status != NeteaseTrackListStatus.ready
              ? null
              : state.hasMore
              ? (isLiked
                    ? '已加载 ${tracks.length} 首喜欢歌曲'
                    : '已加载 ${tracks.length} 首歌曲')
              : (isLiked
                    ? '共 ${tracks.length} 首喜欢歌曲'
                    : '共 ${tracks.length} 首歌曲');
          return PixelPageList(
            children: [
              PixelPageHeader(
                title: playlist.title,
                showBack: true,
                trailing: PixelIconButton(
                  key: const ValueKey('netease-playlist-refresh'),
                  icon: t.icons.refresh,
                  label: '刷新',
                  flat: true,
                  onTap: () => unawaited(
                    isLiked
                        ? library.loadFavorites(refresh: true)
                        : library.loadPlaylistTracks(playlist, refresh: true),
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
                    key: const ValueKey('netease-playlist-loading'),
                    icon: t.icons.music,
                    message: '正在加载歌曲…',
                  ),
                )
              else if (error != null && tracks.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: t.metrics.lg),
                  child: PixelEmptyState(
                    key: const ValueKey('netease-playlist-error'),
                    icon: t.icons.refresh,
                    message: error,
                    action: PixelButton(
                      key: const ValueKey('netease-playlist-retry'),
                      label: '重试',
                      onTap: () => unawaited(
                        isLiked
                            ? library.loadFavorites(refresh: true)
                            : library.loadPlaylistTracks(
                                playlist,
                                refresh: true,
                              ),
                      ),
                    ),
                  ),
                )
              else if (tracks.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
                  child: PixelEmptyState(
                    key: const ValueKey('netease-playlist-empty'),
                    icon: t.icons.playlist,
                    message: '歌单里还没有歌曲。',
                  ),
                )
              else ...[
                for (var index = 0; index < tracks.length; index += 1) ...[
                  if (index > 0) SizedBox(height: t.metrics.xs),
                  MusicTrackTile(
                    key: ValueKey(
                      'netease-playlist-track-${tracks[index].progressKey}',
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
                        neteaseLibrary: library,
                      ),
                    ),
                    onMore: () => unawaited(
                      _showTrackActions(context, playlist, tracks[index]),
                    ),
                    moreKey: ValueKey('netease-playlist-more-$index'),
                  ),
                ],
                if (state.hasMore) ...[
                  SizedBox(height: t.metrics.sm),
                  PixelButton(
                    key: const ValueKey('netease-playlist-load-more'),
                    label: '加载更多',
                    onTap: () => unawaited(
                      isLiked
                          ? library.loadMoreFavorites()
                          : library.loadMorePlaylistTracks(playlist),
                    ),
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
