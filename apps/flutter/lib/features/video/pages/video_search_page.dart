import 'package:material_ui/material_ui.dart';

import '../../../capabilities/playback/playback.dart';
import '../../../capabilities/player_system/player_system.dart';
import '../../../capabilities/share/share.dart';
import '../../../capabilities/video_library/video_library.dart';
import '../../../ui/ui.dart';
import '../player/video_route.dart';
import '../session/video_catalog.dart';
import '../session/video_models.dart';
import '../session/video_progress_store.dart';
import '../widgets/video_thumb.dart';

/// 视频搜索：在本地媒体库与已下载成品里按标题 / 文件夹过滤。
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
  });

  final VideoCatalog catalog;
  final VideoLibrary library;
  final PlaybackEngine playback;
  final VideoProgressStore progressStore;
  final PlayerSystem? playerSystem;
  final MediaShare? share;
  final VoidCallback? onVideoPlaybackStarted;

  @override
  State<VideoSearchPage> createState() => _VideoSearchPageState();
}

class _VideoSearchPageState extends State<VideoSearchPage> {
  final TextEditingController _controller = TextEditingController();
  List<VideoSeries> _results = const [];
  bool _loading = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load('');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load(String query) async {
    setState(() {
      _query = query;
      _loading = true;
    });
    try {
      final results = await widget.catalog.search(query);
      if (!mounted) return;
      setState(() {
        _results = results;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _results = const [];
        _loading = false;
      });
    }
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
          PixelTextField(
            controller: _controller,
            hint: '搜索标题或文件夹',
            onChanged: (value) => _load(value),
            onSubmitted: _load,
          ),
          SizedBox(height: t.metrics.md),
          if (_loading)
            Padding(
              padding: EdgeInsets.symmetric(vertical: t.metrics.lg),
              child: Text(
                '正在读取视频…',
                style: t.type.caption.copyWith(color: t.colors.label),
              ),
            )
          else if (_results.isEmpty)
            PixelEmptyState(
              icon: t.icons.search,
              message: _query.trim().isEmpty ? '还没有找到本地视频。' : '没有找到相关视频。',
            )
          else
            for (final item in _results)
              Padding(
                padding: EdgeInsets.only(bottom: t.metrics.sm),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _play(_results.indexOf(item)),
                  child: PixelPanel(
                    padding: EdgeInsets.all(t.metrics.sm),
                    child: Row(
                      children: [
                        VideoThumb(
                          library: widget.library,
                          title: item.title,
                          uri: item.location.isContentUri
                              ? item.location.value
                              : null,
                          size: t.metrics.historyThumb,
                        ),
                        SizedBox(width: t.metrics.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.title,
                                style: t.type.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              SizedBox(height: t.metrics.xs),
                              Text(
                                [
                                  item.sourceLabel,
                                  if ((item.folder ?? '').isNotEmpty)
                                    item.folder!,
                                  if (item.duration > Duration.zero)
                                    formatVideoClock(item.duration),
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
        ],
      ),
    );
  }
}
