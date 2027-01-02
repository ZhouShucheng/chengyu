import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../capabilities/playback/playback.dart';
import '../../../capabilities/player_system/player_system.dart';
import '../../../ui/ui.dart';
import '../../media/media_format.dart';
import '../../media/task.dart';
import '../../media/tasks_page.dart';
import '../../video/session/video_progress_store.dart';
import 'downloaded_music_page.dart';
import 'music_playlist_page.dart';
import 'online_cache_page.dart';
import 'recent_music_page.dart';
import '../player/music_navigation.dart';
import '../session/music_library_controller.dart';
import '../session/music_online_cache_controller.dart';
import '../session/music_session.dart';
import '../session/music_sources.dart';
import '../session/bilibili_account_library_controller.dart';
import '../session/netease_account_library_controller.dart';
import '../session/qq_account_library_controller.dart';
import '../session/soda_account_library_controller.dart';
import '../session/youtube_account_library_controller.dart';
import '../session/music_taste_store.dart';
import '../session/music_track.dart';
import '../widgets/music_track_tile.dart';
import '../widgets/bilibili_account_dialogs.dart';
import '../widgets/bilibili_account_tab.dart';
import '../widgets/netease_account_dialogs.dart';
import '../widgets/netease_account_tab.dart';
import '../widgets/qq_account_tab.dart';
import '../widgets/soda_account_tab.dart';
import '../widgets/youtube_account_dialogs.dart';
import '../widgets/youtube_account_tab.dart';

/// 统一音乐页「我的」顶部 tab：最近播放 / 在线缓存 / 已下载音乐 / 下载管理
/// 四个入口，下方是收藏（本机自建歌单 + 收藏歌曲）与各平台账号歌单。
class MusicMineTab extends StatefulWidget {
  const MusicMineTab({
    super.key,
    required this.tasks,
    required this.session,
    required this.library,
    this.playback,
    this.playerSystem,
    this.progressStore,
    this.onVideoPlaybackStarted,
    this.sodaLibrary,
    this.qqLibrary,
    this.neteaseLibrary,
    this.bilibiliLibrary,
    this.youtubeLibrary,
    this.onlineCache,
  });

  final MediaTaskStore tasks;
  final MusicPlaybackSession session;
  final MusicLibraryController library;
  final MusicOnlineCacheController? onlineCache;
  final SodaAccountLibraryController? sodaLibrary;
  final QqAccountLibraryController? qqLibrary;
  final NeteaseAccountLibraryController? neteaseLibrary;
  final BilibiliAccountLibraryController? bilibiliLibrary;
  final YoutubeAccountLibraryController? youtubeLibrary;
  final PlaybackEngine? playback;
  final PlayerSystem? playerSystem;
  final VideoProgressStore? progressStore;
  final VoidCallback? onVideoPlaybackStarted;

  @override
  State<MusicMineTab> createState() => _MusicMineTabState();
}

class _MusicMineTabState extends State<MusicMineTab> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    unawaited(widget.tasks.loadAllHistory());
  }

  @override
  void didUpdateWidget(covariant MusicMineTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tasks != widget.tasks) {
      unawaited(widget.tasks.loadAllHistory());
    }
  }

  void _placeholder() {
    showPixelToast(context, '暂未支持');
  }

  void _openRecent() {
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => RecentMusicPage(
          session: widget.session,
          onlineCache: widget.onlineCache,
        ),
      ),
    );
  }

  void _openOnlineCache() {
    final cache = widget.onlineCache;
    if (cache == null) {
      _placeholder();
      return;
    }
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => OnlineCachePage(session: widget.session, cache: cache),
      ),
    );
  }

  void _openDownloads() {
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => TasksPage(
          store: widget.tasks,
          playback: widget.playback,
          playerSystem: widget.playerSystem,
          progressStore: widget.progressStore,
          musicSession: widget.session,
          onVideoPlaybackStarted: widget.onVideoPlaybackStarted,
        ),
      ),
    );
  }

  void _openDownloadedMusic() {
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) =>
            DownloadedMusicPage(tasks: widget.tasks, session: widget.session),
      ),
    );
  }

  void _openPlaylist(String playlistId) {
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) =>
            MusicPlaylistPage(session: widget.session, playlistId: playlistId),
      ),
    );
  }

  Future<void> _createPlaylist() async {
    if (_tab == 4) {
      final library =
          widget.bilibiliLibrary ??
          BilibiliAccountLibraryScope.maybeOf(context);
      if (library == null) {
        _placeholder();
        return;
      }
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
        showPixelToast(context, '已创建收藏夹：${folder.title}');
      } on MusicFeedException catch (failure) {
        if (mounted) showPixelToast(context, failure.message);
      } catch (_) {
        if (mounted) showPixelToast(context, '新建收藏夹失败，请稍后重试');
      }
      return;
    }
    if (_tab == 5) {
      final library =
          widget.youtubeLibrary ?? YoutubeAccountLibraryScope.maybeOf(context);
      if (library == null) {
        _placeholder();
        return;
      }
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
        showPixelToast(context, '已创建歌单：${playlist.title}');
      } on MusicFeedException catch (failure) {
        if (mounted) showPixelToast(context, failure.message);
      } catch (_) {
        if (mounted) showPixelToast(context, '新建歌单失败，请稍后重试');
      }
      return;
    }
    if (_tab == 3) {
      final library =
          widget.neteaseLibrary ?? NeteaseAccountLibraryScope.maybeOf(context);
      if (library == null) {
        _placeholder();
        return;
      }
      final loggedIn = await ensureNeteaseAccountLogin(context, library);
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
        showPixelToast(context, '已创建歌单：${playlist.title}');
      } on MusicFeedException catch (failure) {
        if (mounted) showPixelToast(context, failure.message);
      } catch (_) {
        if (mounted) showPixelToast(context, '新建歌单失败，请稍后重试');
      }
      return;
    }
    final name = await showPixelTextInputDialog(
      context: context,
      title: '新建歌单',
      hint: '歌单名称',
      confirmLabel: '创建',
      validator: (value) => value.trim().isEmpty ? '请输入歌单名称' : null,
    );
    if (!mounted || name == null) return;
    final playlist = await widget.session.taste.createPlaylist(name);
    if (!mounted) return;
    setState(() => _tab = 0);
    showPixelToast(context, '已创建歌单：${playlist.name}');
  }

  Future<void> _showFavoriteActions(
    BuildContext context,
    MusicTrack track,
  ) async {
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
    if (picked == 'next') {
      unawaited(widget.session.playNext(track));
    } else if (picked == 'unfavorite') {
      await widget.session.taste.toggleFavorite(track);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final sodaLibrary =
        widget.sodaLibrary ?? SodaAccountLibraryScope.maybeOf(context);
    final qqLibrary =
        widget.qqLibrary ?? QqAccountLibraryScope.maybeOf(context);
    final neteaseLibrary =
        widget.neteaseLibrary ?? NeteaseAccountLibraryScope.maybeOf(context);
    final bilibiliLibrary =
        widget.bilibiliLibrary ?? BilibiliAccountLibraryScope.maybeOf(context);
    final youtubeLibrary =
        widget.youtubeLibrary ?? YoutubeAccountLibraryScope.maybeOf(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.tasks,
        widget.session,
        widget.session.taste,
        ?sodaLibrary,
        ?qqLibrary,
        ?neteaseLibrary,
        ?bilibiliLibrary,
        ?youtubeLibrary,
        ?widget.onlineCache,
      ]),
      builder: (context, _) {
        final tracks = downloadedMusicTracks(widget.tasks);
        final favorites = widget.session.taste.favorites;
        final playlists = widget.session.taste.playlists;
        final recent = widget.session.recentTracks;
        final latest = recent.isEmpty ? null : recent.first.displayTitle;
        final unfinished = widget.tasks.unfinishedCount;
        return ListView(
          padding: t.metrics.pagePadding.copyWith(top: t.metrics.sm),
          children: [
            _RecentCard(
              key: const ValueKey('music-home-recent'),
              icon: t.icons.history,
              title: '最近播放',
              subtitle: latest ?? '还没有播放记录',
              onTap: _openRecent,
            ),
            SizedBox(height: t.metrics.sm),
            _RecentCard(
              key: const ValueKey('music-home-online-cache'),
              icon: t.icons.download,
              title: '在线缓存',
              subtitle: widget.onlineCache == null
                  ? '还没有缓存歌曲'
                  : widget.onlineCache!.entries.isEmpty
                  ? '还没有缓存歌曲'
                  : '${widget.onlineCache!.entries.length} 首 · '
                        '${formatBytes(widget.onlineCache!.totalBytes)}',
              onTap: _openOnlineCache,
            ),
            SizedBox(height: t.metrics.sm),
            _RecentCard(
              key: const ValueKey('music-playlist-downloaded'),
              icon: t.icons.fileDownload,
              title: '已下载音乐',
              subtitle: tracks.isEmpty ? '还没有已下载音乐' : '${tracks.length} 首',
              onTap: _openDownloadedMusic,
            ),
            SizedBox(height: t.metrics.sm),
            _RecentCard(
              key: const ValueKey('music-home-downloads'),
              icon: t.icons.downloading,
              title: '下载管理',
              subtitle: unfinished > 0 ? '$unfinished 个任务进行中' : '查看任务与历史',
              onTap: _openDownloads,
            ),
            SizedBox(height: t.metrics.lg),
            Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _HomeTab(
                          key: const ValueKey('music-tab-favorites'),
                          label: '收藏',
                          selected: _tab == 0,
                          onTap: () => setState(() => _tab = 0),
                        ),
                        SizedBox(width: t.metrics.lg),
                        _HomeTab(
                          key: const ValueKey('music-tab-soda'),
                          label: '汽水音乐',
                          selected: _tab == 1,
                          onTap: () {
                            setState(() => _tab = 1);
                            unawaited(sodaLibrary?.ensureLoaded());
                          },
                        ),
                        SizedBox(width: t.metrics.lg),
                        _HomeTab(
                          key: const ValueKey('music-tab-qq'),
                          label: 'QQ 音乐',
                          selected: _tab == 2,
                          onTap: () {
                            setState(() => _tab = 2);
                            unawaited(qqLibrary?.ensureLoaded());
                          },
                        ),
                        SizedBox(width: t.metrics.lg),
                        _HomeTab(
                          key: const ValueKey('music-tab-netease'),
                          label: '网易云音乐',
                          selected: _tab == 3,
                          onTap: () {
                            setState(() => _tab = 3);
                            unawaited(neteaseLibrary?.ensureLoaded());
                          },
                        ),
                        SizedBox(width: t.metrics.lg),
                        _HomeTab(
                          key: const ValueKey('music-tab-bilibili'),
                          label: 'B 站',
                          selected: _tab == 4,
                          onTap: () {
                            setState(() => _tab = 4);
                            unawaited(bilibiliLibrary?.ensureLoaded());
                          },
                        ),
                        SizedBox(width: t.metrics.lg),
                        _HomeTab(
                          key: const ValueKey('music-tab-youtube'),
                          label: 'YouTube',
                          selected: _tab == 5,
                          onTap: () {
                            setState(() => _tab = 5);
                            unawaited(youtubeLibrary?.ensureLoaded());
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                if (_tab == 0 || _tab == 3 || _tab == 4 || _tab == 5) ...[
                  SizedBox(width: t.metrics.xs),
                  PixelIconButton(
                    key: const ValueKey('music-home-add'),
                    icon: t.icons.add,
                    label: '新建歌单',
                    flat: true,
                    onTap: () => unawaited(_createPlaylist()),
                  ),
                ],
              ],
            ),
            SizedBox(height: t.metrics.sm),
            if (_tab == 1)
              sodaLibrary == null
                  ? PixelEmptyState(
                      key: const ValueKey('soda-account-unavailable'),
                      icon: t.icons.person,
                      message: '登录汽水音乐后查看收藏和歌单。',
                    )
                  : SodaAccountTab(
                      library: sodaLibrary,
                      session: widget.session,
                    )
            else if (_tab == 2)
              qqLibrary == null
                  ? PixelEmptyState(
                      key: const ValueKey('qq-account-unavailable'),
                      icon: t.icons.person,
                      message: '登录 QQ 音乐后查看收藏和歌单。',
                    )
                  : QqAccountTab(library: qqLibrary, session: widget.session)
            else if (_tab == 3)
              neteaseLibrary == null
                  ? PixelEmptyState(
                      key: const ValueKey('netease-account-unavailable'),
                      icon: t.icons.person,
                      message: '登录网易云音乐后查看收藏和歌单。',
                    )
                  : NeteaseAccountTab(
                      library: neteaseLibrary,
                      session: widget.session,
                    )
            else if (_tab == 4)
              bilibiliLibrary == null
                  ? PixelEmptyState(
                      key: const ValueKey('bilibili-account-unavailable'),
                      icon: t.icons.person,
                      message: '登录 B 站后查看收藏和歌单。',
                    )
                  : BilibiliAccountTab(
                      library: bilibiliLibrary,
                      session: widget.session,
                    )
            else if (_tab == 5)
              youtubeLibrary == null
                  ? PixelEmptyState(
                      key: const ValueKey('youtube-account-unavailable'),
                      icon: t.icons.person,
                      message: '登录 YouTube 后查看喜欢视频和歌单。',
                    )
                  : YoutubeAccountTab(
                      library: youtubeLibrary,
                      session: widget.session,
                    )
            else ...[
              if (playlists.isNotEmpty) ...[
                Text(
                  '本机歌单',
                  style: t.type.label.copyWith(color: t.music.foreground),
                ),
                SizedBox(height: t.metrics.xs),
                for (final playlist in playlists) ...[
                  _LocalPlaylistRow(
                    key: ValueKey('music-playlist-${playlist.id}'),
                    playlist: playlist,
                    onTap: () => _openPlaylist(playlist.id),
                  ),
                ],
                SizedBox(height: t.metrics.sm),
              ],
              if (favorites.isEmpty)
                PixelEmptyState(
                  key: const ValueKey('music-favorites-empty'),
                  icon: t.icons.favorite,
                  motionTarget: MotionAnchorIds.musicEmptyTarget,
                  message: '还没有收藏歌曲。',
                )
              else ...[
                Text(
                  '收藏歌曲',
                  style: t.type.label.copyWith(color: t.music.foreground),
                ),
                SizedBox(height: t.metrics.xs),
                for (var index = 0; index < favorites.length; index += 1) ...[
                  if (index > 0) SizedBox(height: t.metrics.xs),
                  MusicTrackTile(
                    key: ValueKey(
                      'music-favorite-${favorites[index].progressKey}',
                    ),
                    track: favorites[index],
                    subtitle: favorites[index].secondaryLine,
                    highlighted:
                        widget.session.currentTrack?.progressKey ==
                        favorites[index].progressKey,
                    onTap: () => unawaited(
                      playMusicQueue(
                        context,
                        widget.session,
                        favorites,
                        startIndex: index,
                      ),
                    ),
                    onMore: () => unawaited(
                      _showFavoriteActions(context, favorites[index]),
                    ),
                    moreKey: ValueKey('music-favorite-more-$index'),
                  ),
                ],
              ],
            ],
            SizedBox(height: t.metrics.xl),
          ],
        );
      },
    );
  }
}

class _MusicHomeCard extends StatelessWidget {
  const _MusicHomeCard({required this.child, required this.onTap});

  final Widget child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = t.music;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(t.metrics.md),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: m.sheet,
          borderRadius: t.metrics.panelRadius,
          border: Border.all(color: m.outline, width: t.metrics.border / 2),
          boxShadow: [
            if (!t.metrics.flat && t.metrics.shadow > 0)
              BoxShadow(
                color: m.shadow,
                offset: Offset(t.metrics.shadow, t.metrics.shadow),
              ),
          ],
        ),
        child: child,
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({required this.icon});

  final ThemeIcon icon;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = t.music;
    return Container(
      width: t.metrics.buttonHeight,
      height: t.metrics.buttonHeight,
      decoration: BoxDecoration(
        color: m.accentSoft,
        borderRadius: t.metrics.buttonRadius,
      ),
      alignment: Alignment.center,
      child: PixelIcon(icon, size: t.metrics.icon, color: m.played),
    );
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final ThemeIcon icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = t.music;
    return _MusicHomeCard(
      onTap: onTap,
      child: Row(
        children: [
          _IconTile(icon: icon),
          SizedBox(width: t.metrics.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: t.type.label.copyWith(color: m.foreground),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: t.metrics.xs / 2),
                Text(
                  subtitle,
                  style: t.type.caption.copyWith(color: m.muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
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
    );
  }
}

class _HomeTab extends StatelessWidget {
  const _HomeTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = t.music;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: t.metrics.xs),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: t.type.label.copyWith(
                  color: selected ? m.played : m.muted,
                ),
              ),
              SizedBox(height: t.metrics.xs),
              AnimatedContainer(
                duration: t.motion.fast,
                curve: t.motion.standard,
                width: selected ? t.metrics.homeTabIndicatorWidth : 0,
                height: t.metrics.homeTabIndicatorHeight,
                decoration: BoxDecoration(
                  color: selected ? m.played : Colors.transparent,
                  borderRadius: t.metrics.badgeRadius,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LocalPlaylistRow extends StatelessWidget {
  const _LocalPlaylistRow({
    super.key,
    required this.playlist,
    required this.onTap,
  });

  final MusicPlaylist playlist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = t.music;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.sm),
        child: Row(
          children: [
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
                    playlist.name,
                    style: t.type.label.copyWith(color: m.foreground),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: t.metrics.xs / 2),
                  Text(
                    '${playlist.tracks.length} 首',
                    style: t.type.caption.copyWith(color: m.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
