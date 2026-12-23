import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../capabilities/music_feed/sources/youtube/youtube_endpoints.dart';
import '../../../capabilities/music_feed/sources/youtube/youtube_models.dart';
import '../../../ui/ui.dart';
import '../pages/youtube_playlist_page.dart';
import '../player/music_navigation.dart';
import '../session/music_session.dart';
import '../session/music_track.dart';
import '../session/youtube_account_library_controller.dart';
import 'music_track_tile.dart';
import 'youtube_account_dialogs.dart';

/// 音乐首页「YouTube」tab：展示与管理 YouTube 账号喜欢视频与播放列表。
class YoutubeAccountTab extends StatefulWidget {
  const YoutubeAccountTab({
    super.key,
    required this.library,
    required this.session,
  });

  final YoutubeAccountLibraryController library;
  final MusicPlaybackSession session;

  @override
  State<YoutubeAccountTab> createState() => _YoutubeAccountTabState();
}

class _YoutubeAccountTabState extends State<YoutubeAccountTab> {
  int _subTab = 0;
  bool _loadScheduled = false;

  @override
  void initState() {
    super.initState();
    widget.library.addListener(_onLibraryChanged);
    _scheduleInitialLoad();
  }

  @override
  void didUpdateWidget(covariant YoutubeAccountTab oldWidget) {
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
    if (library.status == YoutubeLibraryStatus.idle) {
      unawaited(library.ensureLoaded());
    }
    if (_subTab == 0) {
      unawaited(library.ensureLikedLoaded());
    }
  }

  void _onLibraryChanged() {
    if (!mounted) return;
    final library = widget.library;
    if (!library.isLoggedIn) return;
    if (library.status == YoutubeLibraryStatus.idle) {
      _scheduleInitialLoad();
      return;
    }
    if (_subTab == 0 &&
        library.status == YoutubeLibraryStatus.ready &&
        library.likedState.status == YoutubeTrackListStatus.idle) {
      _scheduleInitialLoad();
    }
  }

  void _selectSubTab(int index) {
    if (_subTab != index) setState(() => _subTab = index);
    if (index == 0) unawaited(widget.library.ensureLikedLoaded());
  }

  void _openPlaylist(YoutubePlaylist playlist) {
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => YoutubePlaylistPage(
          library: widget.library,
          playlistId: playlist.id,
          session: widget.session,
        ),
      ),
    );
  }

  Future<void> _createPlaylist() async {
    final library = widget.library;
    final loggedIn = await ensureYoutubeAccountLogin(context, library);
    if (!loggedIn || !mounted) return;
    final name = await showPixelTextInputDialog(
      context: context,
      title: '新建歌单',
      hint: '歌单名称',
      confirmLabel: '创建',
      validator: (value) => value.trim().isEmpty ? '请输入歌单名称' : null,
    );
    if (!mounted || name == null) return;
    try {
      final playlist = await library.createPlaylist(name);
      if (!mounted) return;
      setState(() => _subTab = 1);
      showPixelToast(context, '已创建歌单：${playlist.title}');
    } on MusicFeedException catch (failure) {
      if (mounted) showPixelToast(context, failure.message);
    } catch (_) {
      if (mounted) showPixelToast(context, '新建歌单失败，请稍后重试');
    }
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
          label: '取消喜欢',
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
      if (mounted) showPixelToast(context, '已取消喜欢');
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
            key: const ValueKey('youtube-account-login'),
            icon: t.icons.person,
            message: '登录 YouTube 后查看喜欢视频和歌单。',
            action: PixelButton(
              key: const ValueKey('youtube-account-login-button'),
              label: '登录 YouTube',
              primary: true,
              onTap: () =>
                  unawaited(ensureYoutubeAccountLogin(context, library)),
            ),
          );
        }
        if (library.status == YoutubeLibraryStatus.idle ||
            (library.status == YoutubeLibraryStatus.loading &&
                library.playlists.isEmpty)) {
          return PixelEmptyState(
            key: const ValueKey('youtube-account-loading'),
            icon: t.icons.music,
            message: '正在加载 YouTube 账号…',
          );
        }
        if (library.status == YoutubeLibraryStatus.error &&
            library.playlists.isEmpty) {
          return PixelEmptyState(
            key: const ValueKey('youtube-account-error'),
            icon: t.icons.refresh,
            message: library.error ?? 'YouTube 账号数据加载失败，请稍后重试',
            action: PixelButton(
              key: const ValueKey('youtube-account-retry'),
              label: '重试',
              onTap: () => unawaited(library.refresh(includeLiked: true)),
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
                  key: const ValueKey('youtube-account-add'),
                  icon: t.icons.add,
                  label: '新建歌单',
                  flat: true,
                  onTap: () => unawaited(_createPlaylist()),
                ),
                PixelIconButton(
                  key: const ValueKey('youtube-account-refresh'),
                  icon: t.icons.refresh,
                  label: '刷新账号数据',
                  flat: true,
                  onTap: () => unawaited(library.refresh(includeLiked: true)),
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
    YoutubeAccountLibraryController library,
  ) {
    final t = context.tokens;
    final state = library.likedState;
    final tracks = state.tracks;
    if (state.status == YoutubeTrackListStatus.loading && tracks.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
        child: PixelEmptyState(
          key: const ValueKey('youtube-favorites-loading'),
          icon: t.icons.favorite,
          message: '正在加载喜欢视频…',
        ),
      );
    }
    if (state.status == YoutubeTrackListStatus.error && tracks.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.lg),
        child: PixelEmptyState(
          key: const ValueKey('youtube-favorites-error'),
          icon: t.icons.refresh,
          message: state.error ?? '喜欢视频加载失败，请稍后重试',
          action: PixelButton(
            key: const ValueKey('youtube-favorites-retry'),
            label: '重试',
            onTap: () => unawaited(library.loadLiked(refresh: true)),
          ),
        ),
      );
    }
    if (tracks.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
        child: PixelEmptyState(
          key: const ValueKey('youtube-favorites-empty'),
          icon: t.icons.favorite,
          message: '还没有喜欢视频。',
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('喜欢视频', style: t.type.label),
        SizedBox(height: t.metrics.xs),
        for (var index = 0; index < tracks.length; index += 1) ...[
          if (index > 0) SizedBox(height: t.metrics.xs),
          MusicTrackTile(
            key: ValueKey(
              'youtube-favorite-${tracks[index].remote?.id ?? index}',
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
            onMore: () => unawaited(_showFavoriteActions(tracks[index])),
            moreKey: ValueKey('youtube-favorite-more-$index'),
          ),
        ],
        if (state.hasMore) ...[
          SizedBox(height: t.metrics.sm),
          PixelButton(
            key: const ValueKey('youtube-favorites-load-more'),
            label: '加载更多',
            onTap: () => unawaited(library.loadMoreLiked()),
          ),
        ],
      ],
    );
  }

  Widget _buildPlaylists(
    BuildContext context,
    YoutubeAccountLibraryController library,
  ) {
    final t = context.tokens;
    final playlists = library.playlists;
    if (playlists.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
        child: PixelEmptyState(
          key: const ValueKey('youtube-playlists-empty'),
          icon: t.icons.playlist,
          message: '还没有歌单。',
          action: PixelButton(
            key: const ValueKey('youtube-playlists-create'),
            label: '新建歌单',
            primary: true,
            onTap: () => unawaited(_createPlaylist()),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final playlist in playlists) ...[
          _YoutubePlaylistRow(
            key: ValueKey('youtube-playlist-${playlist.id}'),
            playlist: playlist,
            onTap: () => _openPlaylist(playlist),
          ),
          SizedBox(height: t.metrics.xs),
        ],
      ],
    );
  }
}

class _YoutubePlaylistRow extends StatelessWidget {
  const _YoutubePlaylistRow({
    super.key,
    required this.playlist,
    required this.onTap,
  });

  final YoutubePlaylist playlist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = t.music;
    final url = playlist.coverUrl?.trim() ?? '';
    final count = playlist.trackCount;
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
                headers: youtubeCoverHeaders,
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
                  t.icons.playlist,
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
                  if (count != null) ...[
                    SizedBox(height: t.metrics.xs / 2),
                    Text(
                      '$count 首',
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
