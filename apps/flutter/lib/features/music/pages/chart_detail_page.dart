import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_feed/music_feed_charts.dart';
import '../../../capabilities/music_feed/music_feed_types.dart';
import '../../../ui/ui.dart';
import '../player/music_navigation.dart';
import '../session/music_charts_controller.dart';
import '../session/music_session.dart';
import '../session/music_track.dart';
import '../widgets/music_hero_tags.dart';
import '../widgets/music_track_tile.dart';

enum _ChartStatus { idle, loading, ready, error }

/// 在线榜单详情：按名次查看榜单歌曲、播放全部或从某一首开始播放。
class ChartDetailPage extends StatefulWidget {
  const ChartDetailPage({
    super.key,
    required this.session,
    required this.controller,
    required this.sourceId,
    required this.chart,
  });

  final MusicPlaybackSession session;
  final MusicRecommendedChartsController controller;
  final String sourceId;
  final MusicFeedChart chart;

  @override
  State<ChartDetailPage> createState() => _ChartDetailPageState();
}

class _ChartDetailPageState extends State<ChartDetailPage> {
  static const int _pageSize = 100;

  late MusicFeedChart _chart = widget.chart;
  _ChartStatus _status = _ChartStatus.idle;
  List<MusicTrack> _tracks = const [];
  bool _hasMore = false;
  int _nextOffset = 0;
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load(refresh: true));
  }

  Future<void> _load({bool refresh = false}) async {
    if (_loading) return;
    _loading = true;
    setState(() {
      _status = _ChartStatus.loading;
      _error = null;
    });
    try {
      final page = await widget.controller.loadChartTracks(
        sourceId: widget.sourceId,
        chartId: _chart.id,
        offset: refresh ? 0 : _nextOffset,
        limit: _pageSize,
      );
      if (!mounted) return;
      final tracks = [for (final item in page.items) _toTrack(item)];
      setState(() {
        _status = _ChartStatus.ready;
        _tracks = refresh ? tracks : [..._tracks, ...tracks];
        _hasMore = page.hasMore;
        _nextOffset = page.nextOffset;
        final meta = page.chart;
        if (meta != null) {
          final hasCover = (_chart.coverUrl ?? '').trim().isNotEmpty;
          _chart = _chart.copyWith(
            // 保留列表传入的封面，避免 Hero 期间或进入后换图重载。
            coverUrl: hasCover ? _chart.coverUrl : meta.coverUrl,
            trackCount: meta.trackCount,
            playCount: meta.playCount,
            updateFrequency: meta.updateFrequency,
            description: meta.description,
          );
        }
      });
    } on MusicFeedException catch (failure) {
      if (!mounted) return;
      setState(() {
        _status = _ChartStatus.error;
        _error = failure.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _status = _ChartStatus.error;
        _error = '榜单歌曲加载失败，请稍后重试。';
      });
    } finally {
      _loading = false;
    }
  }

  MusicTrack _toTrack(MusicFeedItem item) => MusicTrack(
    title: item.title,
    artist: item.artist,
    album: item.album,
    source: item.source ?? '在线榜单',
    duration: item.duration,
    cover: item.coverUrl,
    coverHeaders: item.coverHeaders,
    remote: RemoteMusicInfo(
      id: item.id,
      sourceId: widget.sourceId,
      streamUrl: '',
      album: item.album,
      headers: item.headers,
      preview: item.preview,
    ),
  );

  Future<void> _showTrackActions(MusicTrack track) async {
    final t = context.tokens;
    final picked = await showPixelActionSheet<String>(
      context: context,
      title: track.displayTitle,
      actions: [
        PixelSheetAction(icon: t.icons.playlist, label: '下一首播放', value: 'next'),
      ],
    );
    if (!mounted || picked != 'next') return;
    unawaited(widget.session.playNext(track));
  }

  void _playFrom(int index) {
    if (_tracks.isEmpty) return;
    unawaited(
      playMusicQueue(
        context,
        widget.session,
        _tracks,
        startIndex: index.clamp(0, _tracks.length - 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final total = _chart.trackCount;
    final countLabel = total != null
        ? '共 $total 首歌曲'
        : _tracks.isEmpty
        ? null
        : '已加载 ${_tracks.length} 首歌曲';
    return PixelPage(
      child: ListenableBuilder(
        listenable: widget.session,
        builder: (context, _) => PixelPageList(
          children: [
            PixelPageHeader(
              title: _chart.title,
              showBack: true,
              trailing: PixelIconButton(
                key: const ValueKey('music-chart-refresh'),
                icon: t.icons.refresh,
                label: '刷新',
                flat: true,
                onTap: () => unawaited(_load(refresh: true)),
              ),
            ),
            SizedBox(height: t.metrics.sm),
            _ChartHeader(
              chart: _chart,
              heroTag: musicChartCoverTag(widget.sourceId, _chart.id),
              countLabel: countLabel,
            ),
            SizedBox(height: t.metrics.md),
            if (_status == _ChartStatus.loading && _tracks.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
                child: PixelEmptyState(
                  key: const ValueKey('music-chart-loading'),
                  icon: t.icons.trophy,
                  message: '正在加载歌曲…',
                ),
              )
            else if (_status == _ChartStatus.error && _tracks.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: t.metrics.lg),
                child: PixelEmptyState(
                  key: const ValueKey('music-chart-error'),
                  icon: t.icons.refresh,
                  message: _error ?? '榜单歌曲加载失败，请稍后重试。',
                  action: PixelButton(
                    key: const ValueKey('music-chart-retry'),
                    label: '重试',
                    onTap: () => unawaited(_load(refresh: true)),
                  ),
                ),
              )
            else if (_tracks.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
                child: PixelEmptyState(
                  key: const ValueKey('music-chart-empty'),
                  icon: t.icons.trophy,
                  motionTarget: MotionAnchorIds.musicEmptyTarget,
                  message: '这个榜单暂时没有歌曲。',
                ),
              )
            else ...[
              PixelButton(
                key: const ValueKey('music-chart-play-all'),
                label: '播放全部',
                primary: true,
                onTap: () => _playFrom(0),
              ),
              SizedBox(height: t.metrics.sm),
              for (var index = 0; index < _tracks.length; index += 1)
                PixelListReveal(
                  key: ValueKey('music-chart-track-$index'),
                  index: index,
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: index == _tracks.length - 1 ? 0 : t.metrics.xs,
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: t.metrics.lg,
                          child: Text(
                            '${index + 1}',
                            key: ValueKey('music-chart-rank-$index'),
                            textAlign: TextAlign.center,
                            style: t.type.label.copyWith(
                              color: index < 3
                                  ? t.colors.accent
                                  : t.music.muted,
                            ),
                          ),
                        ),
                        Expanded(
                          child: MusicTrackTile(
                            track: _tracks[index],
                            subtitle: _tracks[index].artistAlbumLine,
                            highlighted:
                                widget.session.currentTrack?.progressKey ==
                                _tracks[index].progressKey,
                            onTap: () => _playFrom(index),
                            onMore: () =>
                                unawaited(_showTrackActions(_tracks[index])),
                            moreKey: ValueKey('music-chart-more-$index'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_hasMore) ...[
                SizedBox(height: t.metrics.sm),
                PixelButton(
                  key: const ValueKey('music-chart-load-more'),
                  label: '加载更多',
                  onTap: () => unawaited(_load()),
                ),
              ],
            ],
            SizedBox(height: t.metrics.xl),
          ],
        ),
      ),
    );
  }
}

class _ChartHeader extends StatelessWidget {
  const _ChartHeader({
    required this.chart,
    required this.heroTag,
    this.countLabel,
  });

  final MusicFeedChart chart;
  final Object heroTag;
  final String? countLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final url = chart.coverUrl?.trim() ?? '';
    final description = chart.description?.trim() ?? '';
    final update = chart.updateFrequency?.trim() ?? '';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (url.isNotEmpty)
          PixelSharedThumb(
            tag: heroTag,
            url: url,
            size: t.metrics.historyThumb * 2,
            headers: chart.coverHeaders,
            cacheWidth: musicHeroCoverCacheWidth(context),
            placeholder: t.icons.trophy,
            broken: t.icons.trophy,
          )
        else
          Container(
            width: t.metrics.historyThumb * 2,
            height: t.metrics.historyThumb * 2,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: t.music.surfaceAlt,
              borderRadius: t.metrics.thumbRadius,
              border: Border.all(
                color: t.music.outline,
                width: t.metrics.border / 2,
              ),
            ),
            child: PixelIcon(
              t.icons.trophy,
              size: t.metrics.icon,
              color: t.music.muted,
            ),
          ),
        SizedBox(width: t.metrics.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                chart.title,
                style: t.type.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (countLabel != null) ...[
                SizedBox(height: t.metrics.xs / 2),
                Text(countLabel!, style: t.type.caption),
              ],
              if (update.isNotEmpty) ...[
                SizedBox(height: t.metrics.xs / 2),
                Text(
                  update,
                  style: t.type.caption.copyWith(color: t.music.muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (description.isNotEmpty) ...[
                SizedBox(height: t.metrics.xs),
                Text(
                  description,
                  style: t.type.caption,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
