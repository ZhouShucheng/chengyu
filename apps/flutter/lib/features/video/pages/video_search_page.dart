import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/playback/playback.dart';
import '../../../capabilities/player_system/player_system.dart';
import '../../../capabilities/share/share.dart';
import '../../../capabilities/video_feed/video_feed.dart';
import '../../../capabilities/video_library/video_library.dart';
import '../../../ui/ui.dart';
import '../player/video_route.dart';
import '../session/video_catalog.dart';
import '../session/video_feed_controller.dart';
import '../session/video_models.dart';
import '../session/video_progress_store.dart';
import '../widgets/video_thumb.dart';

/// 视频搜索：本地媒体库 / 已下载，或当前可用的红果短剧在线来源。
class VideoSearchPage extends StatefulWidget {
  const VideoSearchPage({
    super.key,
    required this.catalog,
    required this.library,
    required this.playback,
    required this.progressStore,
    this.playerSystem,
    this.share,
    this.onVideoPlaybackStarted,
    this.remoteSource,
    this.initialOnline = false,
    this.disposeRemoteSource = false,
  });

  final VideoCatalog catalog;
  final VideoLibrary library;
  final PlaybackEngine playback;
  final VideoProgressStore progressStore;
  final PlayerSystem? playerSystem;
  final MediaShare? share;
  final VoidCallback? onVideoPlaybackStarted;
  final VideoFeedSource? remoteSource;
  final bool initialOnline;
  final bool disposeRemoteSource;

  @override
  State<VideoSearchPage> createState() => _VideoSearchPageState();
}

class _VideoSearchPageState extends State<VideoSearchPage> {
  final TextEditingController _controller = TextEditingController();
  List<VideoSeries> _results = const [];
  bool _loading = false;
  bool _loadingMore = false;
  bool _online = false;
  bool _hasMore = false;
  String? _cursor;
  String _query = '';

  bool get _canOnline =>
      widget.remoteSource != null && widget.remoteSource!.info.available;

  @override
  void initState() {
    super.initState();
    _online = _canOnline && widget.initialOnline;
    _load('');
  }

  @override
  void dispose() {
    _controller.dispose();
    if (widget.disposeRemoteSource) {
      unawaited(widget.remoteSource?.close());
    }
    super.dispose();
  }

  Future<void> _load(String query, {bool append = false}) async {
    if (!append) {
      setState(() {
        _query = query;
        _loading = true;
        _results = const [];
        _cursor = null;
        _hasMore = false;
      });
    } else {
      if (_loadingMore || !_hasMore) return;
      setState(() => _loadingMore = true);
    }
    try {
      final search = widget.remoteSource is VideoFeedSearchSource
          ? widget.remoteSource as VideoFeedSearchSource
          : null;
      if (_online && search != null) {
        final page = await search.search(
          query,
          cursor: append ? _cursor : null,
          limit: 20,
        );
        final mapped = VideoFeedController.mapItems(page.items);
        if (!mounted) return;
        setState(() {
          _results = append ? [..._results, ...mapped] : mapped;
          _cursor = page.nextCursor;
          _hasMore = page.hasMore;
          _loading = false;
          _loadingMore = false;
        });
        return;
      }
      final results = await widget.catalog.search(query);
      if (!mounted) return;
      setState(() {
        _results = results;
        _cursor = null;
        _hasMore = false;
        _loading = false;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _results = const [];
        _loading = false;
        _loadingMore = false;
        _hasMore = false;
      });
      if (_online) {
        showPixelToast(
          context,
          error is VideoFeedException ? error.message : '红果短剧搜索失败，稍后重试。',
        );
      }
    }
  }

  void _setOnline(bool value) {
    if (_online == value || (value && !_canOnline)) return;
    setState(() => _online = value);
    _load(_controller.text.trim());
  }

  Future<void> _play(int index) async {
    await openVideoSeriesPlayer(
      context,
      series: _results,
      initialIndex: index,
      engine: widget.playback,
      progressStore: widget.progressStore,
      system: widget.playerSystem,
      share: widget.share,
      onPlaybackStarted: widget.onVideoPlaybackStarted,
      remoteSource: _online ? widget.remoteSource : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: PixelPageList(
        children: [
          PixelPageHeader(title: '搜索视频', showBack: true),
          SizedBox(height: t.metrics.md),
          if (_canOnline) ...[
            PixelSegmented(
              options: [
                (icon: t.icons.folder, label: '本地'),
                (icon: t.icons.public, label: '红果短剧'),
              ],
              selected: _online ? 1 : 0,
              onChanged: (index) => _setOnline(index == 1),
            ),
            SizedBox(height: t.metrics.md),
          ],
          PixelTextField(
            controller: _controller,
            hint: _online ? '搜索红果短剧' : '搜索标题或文件夹',
            onChanged: (value) => _load(value),
            onSubmitted: _load,
          ),
          SizedBox(height: t.metrics.md),
          if (_loading)
            Padding(
              padding: EdgeInsets.symmetric(vertical: t.metrics.lg),
              child: Text(
                _online ? '正在搜索红果短剧…' : '正在读取视频…',
                style: t.type.caption.copyWith(color: t.colors.label),
              ),
            )
          else if (_results.isEmpty)
            PixelEmptyState(
              icon: t.icons.search,
              message: _query.trim().isEmpty
                  ? (_online ? '输入关键词搜索红果短剧。' : '还没有找到本地视频。')
                  : '没有找到相关视频。',
            )
          else
            for (var index = 0; index < _results.length; index++)
              PixelListReveal(
                key: ValueKey(
                  'video-search-reveal-${_results[index].id}-$index',
                ),
                index: index,
                child: Padding(
                  padding: EdgeInsets.only(bottom: t.metrics.sm),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _play(index),
                    child: PixelPanel(
                      padding: EdgeInsets.all(t.metrics.sm),
                      child: Row(
                        children: [
                          VideoThumb(
                            library: widget.library,
                            title: _results[index].title,
                            uri: _results[index].location?.isContentUri ?? false
                                ? _results[index].location!.value
                                : null,
                            networkUrl: _results[index].coverUrl,
                            size: t.metrics.historyThumb,
                          ),
                          SizedBox(width: t.metrics.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _results[index].title,
                                  style: t.type.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                SizedBox(height: t.metrics.xs),
                                Text(
                                  [
                                    _results[index].sourceLabel,
                                    if ((_results[index].folder ?? '')
                                        .isNotEmpty)
                                      _results[index].folder!,
                                    if (_results[index].episodeCount > 1)
                                      '共 ${_results[index].episodeCount} 集',
                                    if (_results[index].duration >
                                        Duration.zero)
                                      formatVideoClock(
                                        _results[index].duration,
                                      ),
                                  ].join(' · '),
                                  style: t.type.caption.copyWith(
                                    color: t.colors.label,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          PixelIcon(
                            t.icons.play,
                            size: t.metrics.icon,
                            color: t.colors.icon,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          if (_online && _hasMore && !_loading)
            Padding(
              padding: EdgeInsets.only(top: t.metrics.sm),
              child: PixelButton(
                label: _loadingMore ? '加载中…' : '加载更多',
                compact: true,
                onTap: _loadingMore ? null : () => _load(_query, append: true),
              ),
            ),
        ],
      ),
    );
  }
}
