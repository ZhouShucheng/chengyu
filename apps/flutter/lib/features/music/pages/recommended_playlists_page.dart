import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed_playlists.dart';
import '../../../ui/ui.dart';
import '../session/music_playlists_controller.dart';
import '../session/music_recommendation_controller.dart';
import '../session/music_session.dart';
import 'recommended_playlist_page.dart';

/// 音乐首页「推荐歌单」：顶部三个平台 tab，各自展示公开匿名推荐歌单。
class RecommendedPlaylistsPage extends StatefulWidget {
  const RecommendedPlaylistsPage({
    super.key,
    required this.session,
    this.recommendations,
    this.controller,
  });

  final MusicPlaybackSession session;
  final MusicRecommendationController? recommendations;

  /// 测试注入；为空时页面自己创建并释放。
  final MusicRecommendedPlaylistsController? controller;

  @override
  State<RecommendedPlaylistsPage> createState() =>
      _RecommendedPlaylistsPageState();
}

class _RecommendedPlaylistsPageState extends State<RecommendedPlaylistsPage> {
  late final MusicRecommendedPlaylistsController _controller =
      widget.controller ??
      MusicRecommendedPlaylistsController(
        recommendations: widget.recommendations,
      );
  late final bool _ownsController = widget.controller == null;

  @override
  void initState() {
    super.initState();
    unawaited(_controller.init());
  }

  @override
  void dispose() {
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  Future<void> _changeBatch() async {
    final changed = await _controller.changeBatch();
    if (!mounted || changed) return;
    final state = _controller.currentState;
    if (state.status == MusicPlaylistsStatus.error) return;
    showPixelToast(context, '暂时没有更多歌单');
  }

  void _openPlaylist(MusicFeedPlaylist playlist, String sourceId) {
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => RecommendedPlaylistPage(
          session: widget.session,
          controller: _controller,
          sourceId: sourceId,
          playlist: playlist,
        ),
      ),
    );
  }

  ThemeIcon _platformIcon(String id, ThemeTokens t) => switch (id) {
    'soda' => t.icons.flame,
    'qq' => t.icons.music,
    _ => t.icons.playlist,
  };

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final selected = _controller.selected;
          final platform = musicPlaylistsPlatforms[selected];
          return PixelPageList(
            children: [
              PixelPageHeader(
                title: '推荐歌单',
                showBack: true,
                trailing: PixelIconButton(
                  key: const ValueKey('music-playlists-change-batch'),
                  icon: t.icons.refresh,
                  label: '换一批',
                  flat: true,
                  onTap: () => unawaited(_changeBatch()),
                ),
              ),
              SizedBox(height: t.metrics.sm),
              PixelSegmented(
                key: const ValueKey('music-playlists-tabs'),
                options: [
                  for (final item in musicPlaylistsPlatforms)
                    (icon: _platformIcon(item.id, t), label: item.name),
                ],
                selected: selected,
                onChanged: _controller.selectTab,
              ),
              SizedBox(height: t.metrics.md),
              _buildContent(context, selected, platform),
              SizedBox(height: t.metrics.xl),
            ],
          );
        },
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    int index,
    MusicPlaylistsPlatform platform,
  ) {
    final t = context.tokens;
    final state = _controller.stateAt(index);
    if (state.status == MusicPlaylistsStatus.loading ||
        state.status == MusicPlaylistsStatus.idle) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
        child: PixelEmptyState(
          key: const ValueKey('music-playlists-loading'),
          icon: t.icons.playlist,
          message: '正在加载推荐歌单…',
        ),
      );
    }
    if (state.status == MusicPlaylistsStatus.error) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.lg),
        child: PixelEmptyState(
          key: const ValueKey('music-playlists-error'),
          icon: t.icons.refresh,
          message: state.error ?? '推荐歌单加载失败，请稍后重试。',
          action: PixelButton(
            key: const ValueKey('music-playlists-retry'),
            label: '重试',
            onTap: () => unawaited(_controller.load(index, force: true)),
          ),
        ),
      );
    }
    if (state.playlists.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
        child: PixelEmptyState(
          key: const ValueKey('music-playlists-empty'),
          icon: t.icons.playlist,
          message: '${platform.name}暂时没有推荐歌单。',
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - t.metrics.md) / 2;
        return GridView.builder(
          key: const ValueKey('music-playlists-grid'),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          itemCount: state.playlists.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: t.metrics.md,
            mainAxisSpacing: t.metrics.md,
            mainAxisExtent: width + t.metrics.actionButtonHeight,
          ),
          itemBuilder: (context, position) {
            final playlist = state.playlists[position];
            return _PlaylistCard(
              key: ValueKey('music-playlist-card-${playlist.id}'),
              playlist: playlist,
              onTap: () => _openPlaylist(playlist, platform.id),
            );
          },
        );
      },
    );
  }
}

class _PlaylistCard extends StatelessWidget {
  const _PlaylistCard({super.key, required this.playlist, required this.onTap});

  final MusicFeedPlaylist playlist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = t.music;
    final url = playlist.coverUrl?.trim() ?? '';
    final parts = <String>[
      if (playlist.trackCount != null) '${playlist.trackCount} 首',
      if (playlist.playCount != null)
        '${_formatPlayCount(playlist.playCount!)}次播放',
    ];
    final subtitle = parts.isNotEmpty
        ? parts.join(' · ')
        : (playlist.owner?.trim() ?? '');
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Semantics(
        button: true,
        label: playlist.title,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final side = constraints.maxWidth;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (url.isNotEmpty)
                  PixelThumb(
                    url: url,
                    size: side,
                    headers: playlist.coverHeaders,
                    cacheWidth: (side * MediaQuery.devicePixelRatioOf(context))
                        .round(),
                    placeholder: t.icons.playlist,
                    broken: t.icons.playlist,
                  )
                else
                  Container(
                    width: side,
                    height: side,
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
                SizedBox(height: t.metrics.xs),
                Text(
                  playlist.title,
                  style: t.type.label.copyWith(color: m.foreground),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle.isNotEmpty) ...[
                  SizedBox(height: t.metrics.xs / 2),
                  Text(
                    subtitle,
                    style: t.type.caption.copyWith(color: m.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

String _formatPlayCount(int value) {
  if (value >= 100000000) {
    final tenths = value ~/ 10000000;
    return '${(tenths / 10).toStringAsFixed(1)} 亿';
  }
  if (value >= 10000) {
    final tenths = value ~/ 1000;
    return '${(tenths / 10).toStringAsFixed(1)} 万';
  }
  return '$value ';
}
