import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed_playlists.dart';
import '../../../ui/ui.dart';
import '../session/music_playlists_controller.dart';
import '../session/music_recommendation_controller.dart';
import '../session/music_session.dart';
import '../widgets/music_hero_tags.dart';
import 'recommended_playlist_page.dart';

/// 音乐首页「推荐歌单」：固定顶部标题 / 搜索行 / 平台 tab，下方独立滚动展示
/// 当前平台公开匿名推荐歌单或搜索结果。
class RecommendedPlaylistsPage extends StatefulWidget {
  const RecommendedPlaylistsPage({
    super.key,
    required this.session,
    this.recommendations,
    this.controller,
    this.embedded = false,
  });

  final MusicPlaybackSession session;
  final MusicRecommendationController? recommendations;

  /// true 时去掉页面标题与返回键，内嵌在统一音乐页的「歌单」顶部 tab 里。
  final bool embedded;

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
  late final TextEditingController _searchController = TextEditingController(
    text: _controller.currentState.search.query,
  );
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    unawaited(_controller.init());
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  Future<void> _changeBatch() async {
    final changed = await _controller.changeBatch();
    if (!mounted) return;
    if (changed) {
      _resetScroll();
      return;
    }
    final state = _controller.currentState;
    if (state.status == MusicPlaylistsStatus.error) return;
    showPixelToast(context, '暂时没有更多歌单');
  }

  void _submitSearch() {
    final keyword = _searchController.text.trim();
    if (keyword.isEmpty) {
      showPixelToast(context, '请输入搜索关键词');
      return;
    }
    FocusScope.of(context).unfocus();
    final platform = musicPlaylistsPlatforms[_controller.selected];
    if (platform.id == 'bilibili') {
      showPixelToast(context, 'B 站暂不支持搜索歌单');
      return;
    }
    unawaited(_controller.search(keyword));
    _resetScroll();
  }

  void _clearSearch() {
    _searchController.clear();
    _controller.clearSearch();
    _resetScroll();
    setState(() {});
  }

  void _selectTab(int index) {
    _controller.selectTab(index);
    final query = _controller.currentState.search.query;
    if (_searchController.text != query) {
      _searchController.text = query;
    }
    _resetScroll();
  }

  void _loadMore() {
    unawaited(_controller.loadMore());
  }

  void _resetScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(0);
    });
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
    'bilibili' => t.icons.public,
    'youtube' => t.icons.public,
    _ => t.icons.playlist,
  };

  Widget _changeBatchButton() => PixelIconButton(
    key: const ValueKey('music-playlists-change-batch'),
    icon: context.tokens.icons.refresh,
    label: '换一批',
    flat: true,
    onTap: () => unawaited(_changeBatch()),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final content = ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final selected = _controller.selected;
        final platform = musicPlaylistsPlatforms[selected];
        final searching = _controller.stateAt(selected).search.isActive;
        final header = widget.embedded
            ? Padding(
                padding: EdgeInsets.fromLTRB(
                  t.metrics.pagePadding.left,
                  t.metrics.xs,
                  t.metrics.pagePadding.right,
                  0,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: _buildSearchBar(context)),
                    if (!searching) ...[
                      SizedBox(width: t.metrics.xs),
                      _changeBatchButton(),
                    ],
                  ],
                ),
              )
            : Padding(
                padding: EdgeInsets.fromLTRB(
                  t.metrics.pagePadding.left,
                  t.metrics.pagePadding.top,
                  t.metrics.pagePadding.right,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PixelPageHeader(
                      title: '推荐歌单',
                      showBack: true,
                      trailing: searching ? null : _changeBatchButton(),
                    ),
                    SizedBox(height: t.metrics.sm),
                    _buildSearchBar(context),
                  ],
                ),
              );
        return Column(
          children: [
            header,
            SizedBox(height: widget.embedded ? t.metrics.xs : t.metrics.sm),
            PixelChipTabs(
              key: const ValueKey('music-playlists-tabs'),
              options: [
                for (final item in musicPlaylistsPlatforms)
                  (icon: _platformIcon(item.id, t), label: item.name),
              ],
              selected: selected,
              onChanged: _selectTab,
              contentPadding: EdgeInsets.only(
                left: t.metrics.pagePadding.left,
                right: t.metrics.pagePadding.right,
              ),
              itemKeys: [
                for (final item in musicPlaylistsPlatforms)
                  ValueKey('music-playlists-tab-${item.id}'),
              ],
            ),
            Expanded(child: _buildContent(context, selected, platform)),
          ],
        );
      },
    );
    if (widget.embedded) return content;
    return PixelPage(child: content);
  }

  Widget _buildSearchBar(BuildContext context) {
    final t = context.tokens;
    final hasText = _searchController.text.isNotEmpty;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: PixelTextField(
            key: const ValueKey('music-playlists-search-field'),
            controller: _searchController,
            hint: '搜索当前平台歌单',
            onSubmitted: (_) => _submitSearch(),
            onChanged: (_) => setState(() {}),
          ),
        ),
        if (hasText) ...[
          SizedBox(width: t.metrics.xs),
          PixelIconButton(
            key: const ValueKey('music-playlists-search-clear'),
            icon: t.icons.close,
            label: '清除搜索',
            flat: true,
            onTap: _clearSearch,
          ),
        ],
        SizedBox(width: t.metrics.xs),
        PixelButton(
          key: const ValueKey('music-playlists-search-button'),
          label: '搜索',
          primary: true,
          onTap: _submitSearch,
        ),
      ],
    );
  }

  Widget _buildContent(
    BuildContext context,
    int index,
    MusicPlaylistsPlatform platform,
  ) {
    final t = context.tokens;
    final state = _controller.stateAt(index);
    final search = state.search;
    final searching = search.isActive;
    final status = searching ? search.status : state.status;
    final items = searching ? search.playlists : state.playlists;
    final error = searching ? search.error : state.error;
    final loadingMore = searching ? search.loadingMore : state.loadingMore;
    final loadMoreError = searching
        ? search.loadMoreError
        : state.loadMoreError;
    final hasMore = searching ? search.hasMore : state.hasMore;

    final padding = EdgeInsets.fromLTRB(
      t.metrics.pagePadding.left,
      t.metrics.md,
      t.metrics.pagePadding.right,
      t.metrics.xl,
    );

    if (status == MusicPlaylistsStatus.loading ||
        status == MusicPlaylistsStatus.idle) {
      return ListView(
        key: const ValueKey('music-playlists-content'),
        controller: _scrollController,
        padding: padding,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
            child: PixelEmptyState(
              key: const ValueKey('music-playlists-loading'),
              icon: searching ? t.icons.search : t.icons.playlist,
              message: searching ? '正在搜索歌单…' : '正在加载推荐歌单…',
            ),
          ),
        ],
      );
    }
    if (status == MusicPlaylistsStatus.error) {
      return ListView(
        key: const ValueKey('music-playlists-content'),
        controller: _scrollController,
        padding: padding,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(vertical: t.metrics.lg),
            child: PixelEmptyState(
              key: const ValueKey('music-playlists-error'),
              icon: t.icons.refresh,
              message:
                  error ?? (searching ? '歌单搜索失败，请稍后重试。' : '推荐歌单加载失败，请稍后重试。'),
              action: PixelButton(
                key: const ValueKey('music-playlists-retry'),
                label: '重试',
                onTap: () {
                  if (searching) {
                    unawaited(_controller.search(search.query));
                  } else {
                    unawaited(_controller.load(index, force: true));
                  }
                  _resetScroll();
                },
              ),
            ),
          ),
        ],
      );
    }
    if (items.isEmpty) {
      return ListView(
        key: const ValueKey('music-playlists-content'),
        controller: _scrollController,
        padding: padding,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
            child: PixelEmptyState(
              key: const ValueKey('music-playlists-empty'),
              icon: searching ? t.icons.search : t.icons.playlist,
              message: searching ? '没有找到相关歌单' : '${platform.name}暂时没有推荐歌单。',
            ),
          ),
        ],
      );
    }

    return ListView(
      key: const ValueKey('music-playlists-content'),
      controller: _scrollController,
      padding: padding,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = (constraints.maxWidth - t.metrics.md) / 2;
            return GridView.builder(
              key: const ValueKey('music-playlists-grid'),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              itemCount: items.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: t.metrics.md,
                mainAxisSpacing: t.metrics.md,
                mainAxisExtent: width + t.metrics.actionButtonHeight,
              ),
              itemBuilder: (context, position) {
                final playlist = items[position];
                return PixelListReveal(
                  key: ValueKey(
                    'music-playlists-reveal-${platform.id}-${playlist.id}',
                  ),
                  index: position,
                  child: _PlaylistCard(
                    key: ValueKey('music-playlist-card-${playlist.id}'),
                    playlist: playlist,
                    heroTag: musicPlaylistCoverTag(platform.id, playlist.id),
                    onTap: () => _openPlaylist(playlist, platform.id),
                  ),
                );
              },
            );
          },
        ),
        if (loadMoreError != null) ...[
          SizedBox(height: t.metrics.md),
          Text(
            loadMoreError,
            textAlign: TextAlign.center,
            style: t.type.caption.copyWith(color: t.colors.danger),
          ),
          SizedBox(height: t.metrics.xs),
          PixelButton(
            key: const ValueKey('music-playlists-load-more-retry'),
            label: '重试',
            expanded: true,
            onTap: _loadMore,
          ),
        ] else if (loadingMore) ...[
          SizedBox(height: t.metrics.md),
          PixelButton(
            key: const ValueKey('music-playlists-load-more'),
            label: '加载中…',
            expanded: true,
          ),
        ] else if (hasMore) ...[
          SizedBox(height: t.metrics.md),
          PixelButton(
            key: const ValueKey('music-playlists-load-more'),
            label: '查看更多',
            expanded: true,
            onTap: _loadMore,
          ),
        ] else ...[
          SizedBox(height: t.metrics.md),
          Text(
            '没有更多歌单了',
            key: const ValueKey('music-playlists-no-more'),
            textAlign: TextAlign.center,
            style: t.type.caption.copyWith(color: t.music.muted),
          ),
        ],
      ],
    );
  }
}

class _PlaylistCard extends StatelessWidget {
  const _PlaylistCard({
    super.key,
    required this.playlist,
    required this.heroTag,
    required this.onTap,
  });

  final MusicFeedPlaylist playlist;
  final Object heroTag;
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
                  PixelSharedThumb(
                    tag: heroTag,
                    url: url,
                    size: side,
                    headers: playlist.coverHeaders,
                    cacheWidth: musicHeroCoverCacheWidth(context),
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
