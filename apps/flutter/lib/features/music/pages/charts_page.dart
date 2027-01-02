import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed_charts.dart';
import '../../../ui/ui.dart';
import '../session/music_charts_controller.dart';
import '../session/music_recommendation_controller.dart';
import '../session/music_session.dart';
import '../widgets/music_hero_tags.dart';
import 'chart_detail_page.dart';

/// 音乐首页「榜单」：固定顶部标题 / 平台 tab，下方独立滚动展示当前平台公开
/// 匿名榜单目录（每次展示 / 追加 8 个）。
class ChartsPage extends StatefulWidget {
  const ChartsPage({
    super.key,
    required this.session,
    this.recommendations,
    this.controller,
    this.embedded = false,
  });

  final MusicPlaybackSession session;
  final MusicRecommendationController? recommendations;

  /// true 时去掉页面标题与返回键，内嵌在统一音乐页的「榜单」顶部 tab 里。
  final bool embedded;

  /// 测试注入；为空时页面自己创建并释放。
  final MusicRecommendedChartsController? controller;

  @override
  State<ChartsPage> createState() => _ChartsPageState();
}

class _ChartsPageState extends State<ChartsPage> {
  late final MusicRecommendedChartsController _controller =
      widget.controller ??
      MusicRecommendedChartsController(recommendations: widget.recommendations);
  late final bool _ownsController = widget.controller == null;
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    unawaited(_controller.init());
  }

  @override
  void dispose() {
    _scrollController.dispose();
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  void _selectTab(int index) {
    _controller.selectTab(index);
    _resetScroll();
  }

  void _showMore() {
    _controller.showMoreCharts();
  }

  void _resetScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(0);
    });
  }

  void _openChart(MusicFeedChart chart, String sourceId) {
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => ChartDetailPage(
          session: widget.session,
          controller: _controller,
          sourceId: sourceId,
          chart: chart,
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

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final content = ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final selected = _controller.selected;
        final platform = musicChartPlatforms[selected];
        return Column(
          children: [
            if (!widget.embedded)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  t.metrics.pagePadding.left,
                  t.metrics.pagePadding.top,
                  t.metrics.pagePadding.right,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [PixelPageHeader(title: '榜单', showBack: true)],
                ),
              ),
            SizedBox(height: widget.embedded ? t.metrics.xs : t.metrics.sm),
            PixelChipTabs(
              key: const ValueKey('music-charts-tabs'),
              options: [
                for (final item in musicChartPlatforms)
                  (icon: _platformIcon(item.id, t), label: item.name),
              ],
              selected: selected,
              onChanged: _selectTab,
              contentPadding: EdgeInsets.only(
                left: t.metrics.pagePadding.left,
                right: t.metrics.pagePadding.right,
              ),
              itemKeys: [
                for (final item in musicChartPlatforms)
                  ValueKey('music-charts-tab-${item.id}'),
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

  Widget _buildContent(
    BuildContext context,
    int index,
    MusicChartPlatform platform,
  ) {
    final t = context.tokens;
    final state = _controller.stateAt(index);
    final padding = EdgeInsets.fromLTRB(
      t.metrics.pagePadding.left,
      t.metrics.md,
      t.metrics.pagePadding.right,
      t.metrics.xl,
    );

    if (state.status == MusicChartsStatus.loading ||
        state.status == MusicChartsStatus.idle) {
      return ListView(
        key: const ValueKey('music-charts-content'),
        controller: _scrollController,
        padding: padding,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
            child: PixelEmptyState(
              key: const ValueKey('music-charts-loading'),
              icon: t.icons.trophy,
              message: '正在加载榜单…',
            ),
          ),
        ],
      );
    }
    if (state.status == MusicChartsStatus.error) {
      return ListView(
        key: const ValueKey('music-charts-content'),
        controller: _scrollController,
        padding: padding,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(vertical: t.metrics.lg),
            child: PixelEmptyState(
              key: const ValueKey('music-charts-error'),
              icon: t.icons.refresh,
              message: state.error ?? '榜单加载失败，请稍后重试。',
              action: PixelButton(
                key: const ValueKey('music-charts-retry'),
                label: '重试',
                onTap: () {
                  unawaited(_controller.load(index, force: true));
                  _resetScroll();
                },
              ),
            ),
          ),
        ],
      );
    }
    final items = state.visibleCharts;
    if (items.isEmpty) {
      return ListView(
        key: const ValueKey('music-charts-content'),
        controller: _scrollController,
        padding: padding,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
            child: PixelEmptyState(
              key: const ValueKey('music-charts-empty'),
              icon: t.icons.trophy,
              message: '${platform.name}暂时没有榜单。',
            ),
          ),
        ],
      );
    }

    return ListView(
      key: const ValueKey('music-charts-content'),
      controller: _scrollController,
      padding: padding,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = (constraints.maxWidth - t.metrics.md) / 2;
            return GridView.builder(
              key: const ValueKey('music-charts-grid'),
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
                final chart = items[position];
                return PixelListReveal(
                  key: ValueKey(
                    'music-charts-reveal-${platform.id}-${chart.id}',
                  ),
                  index: position,
                  child: _ChartCard(
                    key: ValueKey('music-chart-card-${chart.id}'),
                    chart: chart,
                    heroTag: musicChartCoverTag(platform.id, chart.id),
                    onTap: () => _openChart(chart, platform.id),
                  ),
                );
              },
            );
          },
        ),
        if (state.hasMoreVisible) ...[
          SizedBox(height: t.metrics.md),
          PixelButton(
            key: const ValueKey('music-charts-load-more'),
            label: '查看更多',
            expanded: true,
            onTap: _showMore,
          ),
        ] else ...[
          SizedBox(height: t.metrics.md),
          Text(
            '没有更多榜单了',
            key: const ValueKey('music-charts-no-more'),
            textAlign: TextAlign.center,
            style: t.type.caption.copyWith(color: t.music.muted),
          ),
        ],
      ],
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    super.key,
    required this.chart,
    required this.heroTag,
    required this.onTap,
  });

  final MusicFeedChart chart;
  final Object heroTag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = t.music;
    final url = chart.coverUrl?.trim() ?? '';
    final parts = <String>[
      if ((chart.updateFrequency?.trim() ?? '').isNotEmpty)
        chart.updateFrequency!.trim(),
      if (chart.trackCount != null) '${chart.trackCount} 首',
      if (chart.trackCount == null && chart.playCount != null)
        '${_formatPlayCount(chart.playCount!)}次播放',
    ];
    final subtitle = parts.isNotEmpty
        ? parts.join(' · ')
        : (chart.description?.trim() ?? '');
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Semantics(
        button: true,
        label: chart.title,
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
                    headers: chart.coverHeaders,
                    cacheWidth: musicHeroCoverCacheWidth(context),
                    placeholder: t.icons.trophy,
                    broken: t.icons.trophy,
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
                      t.icons.trophy,
                      size: t.metrics.icon,
                      color: m.muted,
                    ),
                  ),
                SizedBox(height: t.metrics.xs),
                Text(
                  chart.title,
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
