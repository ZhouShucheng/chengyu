import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../capabilities/music_feed/sources/qq/qq_models.dart';
import '../../../ui/ui.dart';
import '../pages/qq_playlist_page.dart';
import '../player/music_navigation.dart';
import '../session/music_session.dart';
import '../session/music_track.dart';
import '../session/qq_account_library_controller.dart';
import 'music_track_tile.dart';
import 'qq_account_dialogs.dart';

/// 音乐首页「QQ 音乐」tab：专门展示与管理官方账号收藏和歌单。
class QqAccountTab extends StatefulWidget {
  const QqAccountTab({super.key, required this.library, required this.session});

  final QqAccountLibraryController library;
  final MusicPlaybackSession session;

  @override
  State<QqAccountTab> createState() => _QqAccountTabState();
}

class _QqAccountTabState extends State<QqAccountTab> {
  int _subTab = 0;
  bool _loadScheduled = false;

  @override
  void initState() {
    super.initState();
    widget.library.addListener(_onLibraryChanged);
    _scheduleInitialLoad();
  }

  @override
  void didUpdateWidget(covariant QqAccountTab oldWidget) {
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
    if (library.status == QqLibraryStatus.idle) {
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
    if (library.status == QqLibraryStatus.idle) {
      _scheduleInitialLoad();
      return;
    }
    if (_subTab == 0 &&
        library.status == QqLibraryStatus.ready &&
        library.favoritesState.status == QqTrackListStatus.idle) {
      _scheduleInitialLoad();
    }
  }

  void _selectSubTab(int index) {
    if (_subTab != index) setState(() => _subTab = index);
    if (index == 0) unawaited(widget.library.ensureFavoritesLoaded());
  }

  void _openPlaylist(QqAccountPlaylist playlist) {
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => QqPlaylistPage(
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
            key: const ValueKey('qq-account-login'),
            icon: t.icons.person,
            message: '登录 QQ 音乐后查看收藏和歌单。',
            action: PixelButton(
              key: const ValueKey('qq-account-login-button'),
              label: '登录 QQ 音乐',
              primary: true,
              onTap: () => unawaited(ensureQqAccountLogin(context, library)),
            ),
          );
        }
        if (library.status == QqLibraryStatus.idle ||
            (library.status == QqLibraryStatus.loading &&
                library.playlists.isEmpty &&
                library.collectedPlaylists.isEmpty)) {
          return PixelEmptyState(
            key: const ValueKey('qq-account-loading'),
            icon: t.icons.music,
            message: '正在加载 QQ 音乐账号…',
          );
        }
        if (library.status == QqLibraryStatus.error &&
            library.playlists.isEmpty &&
            library.collectedPlaylists.isEmpty) {
          return PixelEmptyState(
            key: const ValueKey('qq-account-error'),
            icon: t.icons.refresh,
            message: library.error ?? 'QQ 音乐账号数据加载失败，请稍后重试',
            action: PixelButton(
              key: const ValueKey('qq-account-retry'),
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
                  key: const ValueKey('qq-account-refresh'),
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
    QqAccountLibraryController library,
  ) {
    final t = context.tokens;
    final state = library.favoritesState;
    final tracks = state.tracks;
    if (state.status == QqTrackListStatus.loading && tracks.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
        child: PixelEmptyState(
          key: const ValueKey('qq-favorites-loading'),
          icon: t.icons.favorite,
          message: '正在加载收藏歌曲…',
        ),
      );
    }
    if (state.status == QqTrackListStatus.error && tracks.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.lg),
        child: PixelEmptyState(
          key: const ValueKey('qq-favorites-error'),
          icon: t.icons.refresh,
          message: state.error ?? '收藏歌曲加载失败，请稍后重试',
          action: PixelButton(
            key: const ValueKey('qq-favorites-retry'),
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
          key: const ValueKey('qq-favorites-empty'),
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
            key: ValueKey('qq-favorite-${tracks[index].remote?.id ?? index}'),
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
                qqLibrary: library,
              ),
            ),
            onMore: () => unawaited(_showFavoriteActions(tracks[index])),
            moreKey: ValueKey('qq-favorite-more-$index'),
          ),
        ],
        if (state.hasMore) ...[
          SizedBox(height: t.metrics.sm),
          PixelButton(
            key: const ValueKey('qq-favorites-load-more'),
            label: '加载更多',
            onTap: () => unawaited(library.loadMoreFavorites()),
          ),
        ],
      ],
    );
  }

  Widget _buildPlaylists(
    BuildContext context,
    QqAccountLibraryController library,
  ) {
    final t = context.tokens;
    final liked = library.likedPlaylist;
    final own = library.editablePlaylists;
    final collected = library.collectedPlaylists;
    if (liked == null && own.isEmpty && collected.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
        child: PixelEmptyState(
          key: const ValueKey('qq-playlists-empty'),
          icon: t.icons.playlist,
          message: '还没有歌单。',
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (liked != null) ...[
          _QqPlaylistRow(
            key: const ValueKey('qq-liked-playlist'),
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
            _QqPlaylistRow(
              key: ValueKey('qq-playlist-${playlist.id}'),
              playlist: playlist,
              onTap: () => _openPlaylist(playlist),
            ),
            SizedBox(height: t.metrics.xs),
          ],
        ] else ...[
          Text('还没有自建歌单，可在 QQ 音乐 App 中创建后刷新。', style: t.type.caption),
          SizedBox(height: t.metrics.sm),
        ],
        if (collected.isNotEmpty) ...[
          SizedBox(height: t.metrics.sm),
          Text('收藏的歌单', style: t.type.label),
          SizedBox(height: t.metrics.xs),
          for (final playlist in collected) ...[
            _QqPlaylistRow(
              key: ValueKey('qq-collected-playlist-${playlist.id}'),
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

String _playlistMetaSubtitle(QqAccountPlaylist playlist, String suffix) {
  final count = playlist.trackCount;
  return count == null ? suffix : '$count 首 · $suffix';
}

class _QqPlaylistRow extends StatelessWidget {
  const _QqPlaylistRow({
    super.key,
    required this.playlist,
    required this.onTap,
    this.icon,
    this.subtitle,
  });

  final QqAccountPlaylist playlist;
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
