import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../capabilities/music_feed/sources/bilibili/bilibili_endpoints.dart';
import '../../../capabilities/music_feed/sources/bilibili/bilibili_models.dart';
import '../../../ui/ui.dart';
import '../pages/bilibili_playlist_page.dart';
import '../player/music_navigation.dart';
import '../session/bilibili_account_library_controller.dart';
import '../session/music_session.dart';
import '../session/music_track.dart';
import 'bilibili_account_dialogs.dart';
import 'music_track_tile.dart';

/// 音乐首页「B 站」tab：展示与管理 B 站账号收藏夹与收藏曲目。
class BilibiliAccountTab extends StatefulWidget {
  const BilibiliAccountTab({
    super.key,
    required this.library,
    required this.session,
  });

  final BilibiliAccountLibraryController library;
  final MusicPlaybackSession session;

  @override
  State<BilibiliAccountTab> createState() => _BilibiliAccountTabState();
}

class _BilibiliAccountTabState extends State<BilibiliAccountTab> {
  int _subTab = 0;
  bool _loadScheduled = false;

  @override
  void initState() {
    super.initState();
    widget.library.addListener(_onLibraryChanged);
    _scheduleInitialLoad();
  }

  @override
  void didUpdateWidget(covariant BilibiliAccountTab oldWidget) {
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
    if (library.status == BilibiliLibraryStatus.idle) {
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
    if (library.status == BilibiliLibraryStatus.idle) {
      _scheduleInitialLoad();
      return;
    }
    if (_subTab == 0 &&
        library.status == BilibiliLibraryStatus.ready &&
        library.favoritesState.status == BilibiliTrackListStatus.idle) {
      _scheduleInitialLoad();
    }
  }

  void _selectSubTab(int index) {
    if (_subTab != index) setState(() => _subTab = index);
    if (index == 0) unawaited(widget.library.ensureFavoritesLoaded());
  }

  void _openPlaylist(BilibiliFavoriteFolder folder) {
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => BilibiliPlaylistPage(
          library: widget.library,
          folderId: folder.id,
          session: widget.session,
        ),
      ),
    );
  }

  Future<void> _createFolder() async {
    final library = widget.library;
    final loggedIn = await ensureBilibiliAccountLogin(context, library);
    if (!loggedIn || !mounted) return;
    final name = await showPixelTextInputDialog(
      context: context,
      title: '新建收藏夹',
      hint: '收藏夹名称',
      confirmLabel: '创建',
      validator: (value) => value.trim().isEmpty ? '请输入收藏夹名称' : null,
    );
    if (!mounted || name == null) return;
    try {
      final folder = await library.createPlaylist(name);
      if (!mounted) return;
      setState(() => _subTab = 1);
      showPixelToast(context, '已创建收藏夹：${folder.title}');
    } on MusicFeedException catch (failure) {
      if (mounted) showPixelToast(context, failure.message);
    } catch (_) {
      if (mounted) showPixelToast(context, '新建收藏夹失败，请稍后重试');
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
            key: const ValueKey('bilibili-account-login'),
            icon: t.icons.person,
            message: '登录 B 站后查看收藏和歌单。',
            action: PixelButton(
              key: const ValueKey('bilibili-account-login-button'),
              label: '登录 B 站',
              primary: true,
              onTap: () =>
                  unawaited(ensureBilibiliAccountLogin(context, library)),
            ),
          );
        }
        if (library.status == BilibiliLibraryStatus.idle ||
            (library.status == BilibiliLibraryStatus.loading &&
                library.folders.isEmpty)) {
          return PixelEmptyState(
            key: const ValueKey('bilibili-account-loading'),
            icon: t.icons.music,
            message: '正在加载 B 站账号…',
          );
        }
        if (library.status == BilibiliLibraryStatus.error &&
            library.folders.isEmpty) {
          return PixelEmptyState(
            key: const ValueKey('bilibili-account-error'),
            icon: t.icons.refresh,
            message: library.error ?? 'B 站账号数据加载失败，请稍后重试',
            action: PixelButton(
              key: const ValueKey('bilibili-account-retry'),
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
                  key: const ValueKey('bilibili-account-add'),
                  icon: t.icons.add,
                  label: '新建收藏夹',
                  flat: true,
                  onTap: () => unawaited(_createFolder()),
                ),
                PixelIconButton(
                  key: const ValueKey('bilibili-account-refresh'),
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
    BilibiliAccountLibraryController library,
  ) {
    final t = context.tokens;
    final state = library.favoritesState;
    final tracks = state.tracks;
    if (state.status == BilibiliTrackListStatus.loading && tracks.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
        child: PixelEmptyState(
          key: const ValueKey('bilibili-favorites-loading'),
          icon: t.icons.favorite,
          message: '正在加载收藏歌曲…',
        ),
      );
    }
    if (state.status == BilibiliTrackListStatus.error && tracks.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.lg),
        child: PixelEmptyState(
          key: const ValueKey('bilibili-favorites-error'),
          icon: t.icons.refresh,
          message: state.error ?? '收藏歌曲加载失败，请稍后重试',
          action: PixelButton(
            key: const ValueKey('bilibili-favorites-retry'),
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
          key: const ValueKey('bilibili-favorites-empty'),
          icon: t.icons.favorite,
          message: '还没有收藏歌曲。',
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('默认收藏夹', style: t.type.label),
        SizedBox(height: t.metrics.xs),
        for (var index = 0; index < tracks.length; index += 1) ...[
          if (index > 0) SizedBox(height: t.metrics.xs),
          MusicTrackTile(
            key: ValueKey(
              'bilibili-favorite-${tracks[index].remote?.id ?? index}',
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
            onMore: () => unawaited(_showFavoriteActions(tracks[index])),
            moreKey: ValueKey('bilibili-favorite-more-$index'),
          ),
        ],
        if (state.hasMore) ...[
          SizedBox(height: t.metrics.sm),
          PixelButton(
            key: const ValueKey('bilibili-favorites-load-more'),
            label: '加载更多',
            onTap: () => unawaited(library.loadMoreFavorites()),
          ),
        ],
      ],
    );
  }

  Widget _buildPlaylists(
    BuildContext context,
    BilibiliAccountLibraryController library,
  ) {
    final t = context.tokens;
    final folders = library.folders;
    if (folders.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
        child: PixelEmptyState(
          key: const ValueKey('bilibili-playlists-empty'),
          icon: t.icons.playlist,
          message: '还没有收藏夹。',
          action: PixelButton(
            key: const ValueKey('bilibili-playlists-create'),
            label: '新建收藏夹',
            primary: true,
            onTap: () => unawaited(_createFolder()),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final folder in folders) ...[
          _BilibiliFolderRow(
            key: ValueKey('bilibili-playlist-${folder.id}'),
            folder: folder,
            icon: folder.id == library.defaultFolder?.id
                ? t.icons.favorite
                : t.icons.playlist,
            onTap: () => _openPlaylist(folder),
          ),
          SizedBox(height: t.metrics.xs),
        ],
      ],
    );
  }
}

class _BilibiliFolderRow extends StatelessWidget {
  const _BilibiliFolderRow({
    super.key,
    required this.folder,
    required this.onTap,
    this.icon,
  });

  final BilibiliFavoriteFolder folder;
  final VoidCallback onTap;
  final ThemeIcon? icon;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = t.music;
    final url = folder.coverUrl?.trim() ?? '';
    final count = folder.trackCount;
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
                headers: bilibiliCoverHeaders,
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
                    folder.title,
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
