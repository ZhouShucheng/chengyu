import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../capabilities/music_feed/sources/netease/netease_models.dart';
import '../../../ui/ui.dart';
import '../pages/netease_playlist_page.dart';
import '../player/music_navigation.dart';
import '../session/music_session.dart';
import '../session/music_track.dart';
import '../session/netease_account_library_controller.dart';
import 'music_track_tile.dart';
import 'netease_account_dialogs.dart';

/// 音乐首页「网易云音乐」tab：专门展示与管理官方账号收藏和歌单。
class NeteaseAccountTab extends StatefulWidget {
  const NeteaseAccountTab({
    super.key,
    required this.library,
    required this.session,
  });

  final NeteaseAccountLibraryController library;
  final MusicPlaybackSession session;

  @override
  State<NeteaseAccountTab> createState() => _NeteaseAccountTabState();
}

class _NeteaseAccountTabState extends State<NeteaseAccountTab> {
  int _subTab = 0;
  bool _loadScheduled = false;

  @override
  void initState() {
    super.initState();
    widget.library.addListener(_onLibraryChanged);
    _scheduleInitialLoad();
  }

  @override
  void didUpdateWidget(covariant NeteaseAccountTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.library != widget.library) {
      oldWidget.library.removeListener(_onLibraryChanged);
      widget.library.addListener(_onLibraryChanged);
      _scheduleInitialLoad();
    }
  }

  @override
  void dispose() {
    widget.library.removeListener(_onLibraryChanged);
    super.dispose();
  }

  void _scheduleInitialLoad() {
    if (_loadScheduled) return;
    _loadScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadScheduled = false;
      if (!mounted) return;
      _loadCurrentSubTab();
    });
  }

  void _loadCurrentSubTab() {
    final library = widget.library;
    if (!library.isLoggedIn) return;
    if (library.status == NeteaseLibraryStatus.idle) {
      unawaited(library.ensureLoaded());
    }
    if (_subTab == 0) {
      unawaited(library.ensureFavoritesLoaded());
    }
  }

  void _onLibraryChanged() {
    if (!mounted) return;
    final library = widget.library;
    if (!library.isLoggedIn) return;
    if (library.status == NeteaseLibraryStatus.idle) {
      _scheduleInitialLoad();
      return;
    }
    if (_subTab == 0 &&
        library.status == NeteaseLibraryStatus.ready &&
        library.favoritesState.status == NeteaseTrackListStatus.idle) {
      _scheduleInitialLoad();
    }
  }

  void _selectSubTab(int index) {
    if (_subTab != index) setState(() => _subTab = index);
    if (index == 0) unawaited(widget.library.ensureFavoritesLoaded());
  }

  void _openPlaylist(NeteaseAccountPlaylist playlist) {
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => NeteasePlaylistPage(
          library: widget.library,
          playlistId: playlist.id,
          session: widget.session,
        ),
      ),
    );
  }

  Future<void> _showFavoriteActions(MusicTrack track) async {
    final t = context.tokens;
    final picked = await showPixelActionSheet<String>(
      context: context,
      title: track.displayTitle,
      actions: [
        PixelSheetAction(icon: t.icons.playlist, label: '下一首播放', value: 'next'),
        PixelSheetAction(
          icon: t.icons.favorite,
          label: '取消收藏',
          value: 'unfavorite',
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
      await widget.library.toggleFavorite(track);
      if (mounted) showPixelToast(context, '已取消收藏');
    } on MusicFeedException catch (failure) {
      if (mounted) showPixelToast(context, failure.message);
    } catch (_) {
      if (mounted) showPixelToast(context, '操作失败，请稍后重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: widget.library,
      builder: (context, _) {
        final library = widget.library;
        if (!library.isLoggedIn) {
          return PixelEmptyState(
            key: const ValueKey('netease-account-login'),
            icon: t.icons.person,
            message: '登录网易云音乐后查看收藏和歌单。',
            action: PixelButton(
              key: const ValueKey('netease-account-login-button'),
              label: '登录网易云音乐',
              primary: true,
              onTap: () =>
                  unawaited(ensureNeteaseAccountLogin(context, library)),
            ),
          );
        }
        if (library.status == NeteaseLibraryStatus.idle ||
            (library.status == NeteaseLibraryStatus.loading &&
                library.playlists.isEmpty &&
                library.collectedPlaylists.isEmpty)) {
          return PixelEmptyState(
            key: const ValueKey('netease-account-loading'),
            icon: t.icons.music,
            message: '正在加载网易云音乐账号…',
          );
        }
        if (library.status == NeteaseLibraryStatus.error &&
            library.playlists.isEmpty &&
            library.collectedPlaylists.isEmpty) {
          return PixelEmptyState(
            key: const ValueKey('netease-account-error'),
            icon: t.icons.refresh,
            message: library.error ?? '网易云音乐账号数据加载失败，请稍后重试',
            action: PixelButton(
              key: const ValueKey('netease-account-retry'),
              label: '重试',
              onTap: () => unawaited(library.refresh(includeFavorites: true)),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: PixelSegmented(
                    options: [
                      (icon: t.icons.favorite, label: '收藏'),
                      (icon: t.icons.playlist, label: '歌单'),
                    ],
                    selected: _subTab,
                    onChanged: _selectSubTab,
                  ),
                ),
                SizedBox(width: t.metrics.xs),
                PixelIconButton(
                  key: const ValueKey('netease-account-refresh'),
                  icon: t.icons.refresh,
                  label: '刷新账号数据',
                  flat: true,
                  onTap: () =>
                      unawaited(library.refresh(includeFavorites: true)),
                ),
              ],
            ),
            SizedBox(height: t.metrics.md),
            if (_subTab == 0)
              _buildFavorites(context, library)
            else
              _buildPlaylists(context, library),
          ],
        );
      },
    );
  }

  Widget _buildFavorites(
    BuildContext context,
    NeteaseAccountLibraryController library,
  ) {
    final t = context.tokens;
    final state = library.favoritesState;
    final tracks = state.tracks;
    if (state.status == NeteaseTrackListStatus.loading && tracks.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
        child: PixelEmptyState(
          key: const ValueKey('netease-favorites-loading'),
          icon: t.icons.favorite,
          message: '正在加载收藏歌曲…',
        ),
      );
    }
    if (state.status == NeteaseTrackListStatus.error && tracks.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.lg),
        child: PixelEmptyState(
          key: const ValueKey('netease-favorites-error'),
          icon: t.icons.refresh,
          message: state.error ?? '收藏歌曲加载失败，请稍后重试',
          action: PixelButton(
            key: const ValueKey('netease-favorites-retry'),
            label: '重试',
            onTap: () => unawaited(library.loadFavorites(refresh: true)),
          ),
        ),
      );
    }
    if (tracks.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
        child: PixelEmptyState(
          key: const ValueKey('netease-favorites-empty'),
          icon: t.icons.favorite,
          message: '还没有收藏歌曲。',
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('我喜欢的音乐', style: t.type.label),
        SizedBox(height: t.metrics.xs),
        for (var index = 0; index < tracks.length; index += 1) ...[
          if (index > 0) SizedBox(height: t.metrics.xs),
          MusicTrackTile(
            key: ValueKey(
              'netease-favorite-${tracks[index].remote?.id ?? index}',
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
            onMore: () => unawaited(_showFavoriteActions(tracks[index])),
            moreKey: ValueKey('netease-favorite-more-$index'),
          ),
        ],
        if (state.hasMore) ...[
          SizedBox(height: t.metrics.sm),
          PixelButton(
            key: const ValueKey('netease-favorites-load-more'),
            label: '加载更多',
            onTap: () => unawaited(library.loadMoreFavorites()),
          ),
        ],
      ],
    );
  }

  Widget _buildPlaylists(
    BuildContext context,
    NeteaseAccountLibraryController library,
  ) {
    final t = context.tokens;
    final liked = library.likedPlaylist;
    final own = library.editablePlaylists;
    final collected = library.collectedPlaylists;
    if (liked == null && own.isEmpty && collected.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
        child: PixelEmptyState(
          key: const ValueKey('netease-playlists-empty'),
          icon: t.icons.playlist,
          message: '还没有歌单。',
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (liked != null) ...[
          _NeteasePlaylistRow(
            key: const ValueKey('netease-liked-playlist'),
            playlist: liked,
            icon: t.icons.favorite,
            onTap: () => _selectSubTab(0),
          ),
          SizedBox(height: t.metrics.sm),
        ],
        if (own.isNotEmpty) ...[
          Text('我创建的歌单', style: t.type.label),
          SizedBox(height: t.metrics.xs),
          for (final playlist in own) ...[
            _NeteasePlaylistRow(
              key: ValueKey('netease-playlist-${playlist.id}'),
              playlist: playlist,
              onTap: () => _openPlaylist(playlist),
            ),
            SizedBox(height: t.metrics.xs),
          ],
        ] else ...[
          Text('还没有自建歌单，可点上方 + 新建。', style: t.type.caption),
          SizedBox(height: t.metrics.sm),
        ],
        if (collected.isNotEmpty) ...[
          SizedBox(height: t.metrics.sm),
          Text('收藏的歌单', style: t.type.label),
          SizedBox(height: t.metrics.xs),
          for (final playlist in collected) ...[
            _NeteasePlaylistRow(
              key: ValueKey('netease-collected-playlist-${playlist.id}'),
              playlist: playlist,
              subtitle: _playlistMetaSubtitle(playlist, '收藏'),
              onTap: () => _openPlaylist(playlist),
            ),
            SizedBox(height: t.metrics.xs),
          ],
        ],
      ],
    );
  }
}

String _playlistMetaSubtitle(NeteaseAccountPlaylist playlist, String suffix) {
  final count = playlist.trackCount;
  return count == null ? suffix : '$count 首 · $suffix';
}

class _NeteasePlaylistRow extends StatelessWidget {
  const _NeteasePlaylistRow({
    super.key,
    required this.playlist,
    required this.onTap,
    this.icon,
    this.subtitle,
  });

  final NeteaseAccountPlaylist playlist;
  final VoidCallback onTap;
  final ThemeIcon? icon;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = t.music;
    final url = playlist.coverUrl?.trim() ?? '';
    final count = playlist.trackCount;
    final subtitleText =
        subtitle ??
        (playlist.isLiked
            ? '我喜欢的音乐'
            : count == null
            ? null
            : '$count 首');
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.sm),
        child: Row(
          children: [
            if (url.isNotEmpty)
              PixelThumb(
                url: url,
                size: t.metrics.historyThumb,
                cacheWidth:
                    (t.metrics.historyThumb *
                            MediaQuery.devicePixelRatioOf(context))
                        .round(),
                placeholder: t.icons.playlist,
                broken: t.icons.playlist,
              )
            else
              Container(
                width: t.metrics.historyThumb,
                height: t.metrics.historyThumb,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: m.surfaceAlt,
                  borderRadius: t.metrics.thumbRadius,
                  border: Border.all(
                    color: m.outline,
                    width: t.metrics.border / 2,
                  ),
                ),
                child: PixelIcon(
                  icon ?? t.icons.playlist,
                  size: t.metrics.icon,
                  color: m.muted,
                ),
              ),
            SizedBox(width: t.metrics.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    playlist.title,
                    style: t.type.label.copyWith(color: m.foreground),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitleText != null) ...[
                    SizedBox(height: t.metrics.xs / 2),
                    Text(
                      subtitleText,
                      style: t.type.caption.copyWith(color: m.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(width: t.metrics.sm),
            PixelIcon(
              t.icons.chevronRight,
              size: t.metrics.iconSmall + t.metrics.xs,
              color: m.muted,
            ),
          ],
        ),
      ),
    );
  }
}
