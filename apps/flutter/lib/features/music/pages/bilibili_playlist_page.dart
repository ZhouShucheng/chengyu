import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../ui/ui.dart';
import '../player/music_navigation.dart';
import '../session/bilibili_account_library_controller.dart';
import '../session/music_session.dart';
import '../session/music_track.dart';
import '../widgets/bilibili_account_dialogs.dart';
import '../widgets/music_track_tile.dart';

/// B 站收藏夹详情：查看收藏夹曲目、播放、移除曲目。
class BilibiliPlaylistPage extends StatefulWidget {
  const BilibiliPlaylistPage({
    super.key,
    required this.library,
    required this.folderId,
    required this.session,
  });

  final BilibiliAccountLibraryController library;
  final String folderId;
  final MusicPlaybackSession session;

  @override
  State<BilibiliPlaylistPage> createState() => _BilibiliPlaylistPageState();
}

class _BilibiliPlaylistPageState extends State<BilibiliPlaylistPage> {
  bool _loadScheduled = false;

  @override
  void initState() {
    super.initState();
    widget.library.addListener(_onLibraryChanged);
    _scheduleLoad();
  }

  @override
  void didUpdateWidget(covariant BilibiliPlaylistPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.library != widget.library ||
        oldWidget.folderId != widget.folderId) {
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
    final folder = library.playlistById(widget.folderId);
    if (folder == null) {
      if (library.status == BilibiliLibraryStatus.idle) {
        unawaited(library.ensureLoaded());
      }
      return;
    }
    unawaited(library.ensurePlaylistTracks(folder));
  }

  void _onLibraryChanged() {
    if (!mounted) return;
    final library = widget.library;
    if (!library.isLoggedIn) return;
    final folder = library.playlistById(widget.folderId);
    if (folder == null) {
      if (library.status == BilibiliLibraryStatus.idle) _scheduleLoad();
      return;
    }
    if (library.playlistTracksState(folder.id).status ==
        BilibiliTrackListStatus.idle) {
      _scheduleLoad();
    }
  }

  Future<void> _showTrackActions(MusicTrack track) async {
    final folder = widget.library.playlistById(widget.folderId);
    if (folder == null) return;
    final t = context.tokens;
    final picked = await showPixelActionSheet<String>(
      context: context,
      title: track.displayTitle,
      actions: [
        PixelSheetAction(icon: t.icons.playlist, label: '下一首播放', value: 'next'),
        PixelSheetAction(
          icon: t.icons.delete,
          label: '从收藏夹移除',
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
      await widget.library.removeFromPlaylist(folder, track);
      if (mounted) showPixelToast(context, '已从收藏夹移除');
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
          final folder = library.playlistById(widget.folderId);
          if (folder == null) {
            return PixelPageList(
              children: [
                const PixelPageHeader(title: '收藏夹', showBack: true),
                SizedBox(height: t.metrics.lg),
                if (!library.isLoggedIn)
                  PixelEmptyState(
                    key: const ValueKey('bilibili-playlist-login'),
                    icon: t.icons.person,
                    message: '登录 B 站后查看收藏夹。',
                    action: PixelButton(
                      label: '登录 B 站',
                      primary: true,
                      onTap: () => unawaited(
                        ensureBilibiliAccountLogin(context, library),
                      ),
                    ),
                  )
                else if (library.status == BilibiliLibraryStatus.loading ||
                    library.status == BilibiliLibraryStatus.idle)
                  PixelEmptyState(
                    key: const ValueKey('bilibili-playlist-loading'),
                    icon: t.icons.playlist,
                    message: '正在加载收藏夹…',
                  )
                else if (library.status == BilibiliLibraryStatus.error)
                  PixelEmptyState(
                    key: const ValueKey('bilibili-playlist-library-error'),
                    icon: t.icons.refresh,
                    message: library.error ?? 'B 站账号数据加载失败，请稍后重试',
                    action: PixelButton(
                      key: const ValueKey('bilibili-playlist-library-retry'),
                      label: '重试',
                      onTap: () => unawaited(library.refresh()),
                    ),
                  )
                else
                  PixelEmptyState(
                    key: const ValueKey('bilibili-playlist-missing'),
                    icon: t.icons.playlist,
                    message: '收藏夹不存在或已删除。',
                  ),
              ],
            );
          }
          final state = library.playlistTracksState(folder.id);
          final tracks = state.tracks;
          final loading =
              state.status == BilibiliTrackListStatus.loading && tracks.isEmpty;
          final error = state.status == BilibiliTrackListStatus.error
              ? (state.error ?? '收藏夹歌曲加载失败，请稍后重试')
              : null;
          final totalCount = folder.trackCount;
          final countLabel = totalCount != null
              ? '共 $totalCount 首歌曲'
              : tracks.isEmpty && state.status != BilibiliTrackListStatus.ready
              ? null
              : state.hasMore
              ? '已加载 ${tracks.length} 首歌曲'
              : '共 ${tracks.length} 首歌曲';
          return PixelPageList(
            children: [
              PixelPageHeader(
                title: folder.title,
                showBack: true,
                trailing: PixelIconButton(
                  key: const ValueKey('bilibili-playlist-refresh'),
                  icon: t.icons.refresh,
                  label: '刷新',
                  flat: true,
                  onTap: () => unawaited(
                    library.loadPlaylistTracks(folder, refresh: true),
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
                    key: const ValueKey('bilibili-playlist-loading'),
                    icon: t.icons.music,
                    message: '正在加载歌曲…',
                  ),
                )
              else if (error != null && tracks.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: t.metrics.lg),
                  child: PixelEmptyState(
                    key: const ValueKey('bilibili-playlist-error'),
                    icon: t.icons.refresh,
                    message: error,
                    action: PixelButton(
                      key: const ValueKey('bilibili-playlist-retry'),
                      label: '重试',
                      onTap: () => unawaited(
                        library.loadPlaylistTracks(folder, refresh: true),
                      ),
                    ),
                  ),
                )
              else if (tracks.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
                  child: PixelEmptyState(
                    key: const ValueKey('bilibili-playlist-empty'),
                    icon: t.icons.playlist,
                    message: '收藏夹里还没有歌曲。',
                  ),
                )
              else ...[
                for (var index = 0; index < tracks.length; index += 1) ...[
                  if (index > 0) SizedBox(height: t.metrics.xs),
                  MusicTrackTile(
                    key: ValueKey(
                      'bilibili-playlist-track-${tracks[index].progressKey}',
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
                        bilibiliLibrary: library,
                      ),
                    ),
                    onMore: () => unawaited(_showTrackActions(tracks[index])),
                    moreKey: ValueKey('bilibili-playlist-more-$index'),
                  ),
                ],
                if (state.hasMore) ...[
                  SizedBox(height: t.metrics.sm),
                  PixelButton(
                    key: const ValueKey('bilibili-playlist-load-more'),
                    label: '加载更多',
                    onTap: () =>
                        unawaited(library.loadMorePlaylistTracks(folder)),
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
