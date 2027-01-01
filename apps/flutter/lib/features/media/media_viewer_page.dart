import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../capabilities/files/app_files.dart';
import '../../capabilities/playback/playback.dart';
import '../../ui/ui.dart';
import 'playable.dart';

/// 下载历史里图片成品的查看器；视频由公共竖滑播放器（`VideoFeedPlayer`）、音频由公共
/// 音乐播放器负责。
class MediaViewerPage extends StatefulWidget {
  const MediaViewerPage({
    super.key,
    required this.title,
    required this.items,
    this.engine,
  });

  final String title;

  /// 同一类型的成品列表；任务卡的类型按钮会先筛选再传入。
  final List<MediaPlayable> items;
  final PlaybackEngine? engine;

  @override
  State<MediaViewerPage> createState() => _MediaViewerPageState();
}

class _MediaViewerPageState extends State<MediaViewerPage> {
  late final PlaybackEngine _engine;
  PageController? _imagePageController;
  final Map<int, Future<Uint8List?>> _imageFutures = {};
  int _index = 0;

  List<int> get _imageIndices => [
    for (var index = 0; index < widget.items.length; index += 1)
      if (widget.items[index].kind == MediaPlayableKind.image) index,
  ];

  @override
  void initState() {
    super.initState();
    _engine = widget.engine ?? createPlaybackEngine();
    final images = _imageIndices;
    if (images.isNotEmpty) {
      _index = images.first;
      _imagePageController = PageController();
    }
  }

  @override
  void dispose() {
    _imagePageController?.dispose();
    super.dispose();
  }

  Future<Uint8List?> _imageFuture(int index, DownloadLocation location) {
    return _imageFutures.putIfAbsent(index, () {
      return _engine
          .loadImage(location)
          .then<Uint8List?>((bytes) => bytes, onError: (_) => null);
    });
  }

  /// 只保留当前图片与左右相邻页的字节，避免长图集把全部原图留在内存。
  void _pruneImageCache(int currentItemIndex) {
    final images = _imageIndices;
    final position = images.indexOf(currentItemIndex);
    if (position < 0) return;
    final keep = <int>{
      for (var index = position - 1; index <= position + 1; index += 1)
        if (index >= 0 && index < images.length) images[index],
    };
    _imageFutures.removeWhere((key, _) => !keep.contains(key));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final images = _imageIndices;
    final currentItem = widget.items.isEmpty
        ? null
        : widget.items[_index.clamp(0, widget.items.length - 1)];
    return PixelPage(
      child: Padding(
        padding: t.metrics.pagePadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PixelPageHeader(title: widget.title, showBack: true),
            SizedBox(height: t.metrics.md),
            Expanded(
              child: images.isEmpty
                  ? _buildMessage(context, switch (currentItem?.kind) {
                      MediaPlayableKind.audio => '请使用音乐播放器打开。',
                      MediaPlayableKind.video => '请使用视频播放器打开。',
                      _ => '没有可查看的图片。',
                    })
                  : _buildImageGallery(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessage(BuildContext context, String message) {
    final t = context.tokens;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PixelIcon(t.icons.error, size: t.metrics.icon, color: t.colors.icon),
          SizedBox(height: t.metrics.sm),
          Text(message, style: t.type.caption, textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Widget _buildImageGallery(BuildContext context) {
    final t = context.tokens;
    final indices = _imageIndices;
    final controller = _imagePageController;
    if (indices.isEmpty || controller == null) {
      return _buildMessage(context, '文件已不存在或无法打开');
    }
    return PageView.builder(
      key: const ValueKey('media-image-pager'),
      controller: controller,
      itemCount: indices.length,
      onPageChanged: (page) {
        final itemIndex = indices[page];
        if (itemIndex != _index) {
          setState(() => _index = itemIndex);
          _pruneImageCache(itemIndex);
        }
      },
      itemBuilder: (context, page) {
        final itemIndex = indices[page];
        final item = widget.items[itemIndex];
        return Container(
          clipBehavior: t.metrics.radiusThumb > 0 ? Clip.antiAlias : Clip.none,
          decoration: BoxDecoration(
            color: t.colors.sunk,
            borderRadius: t.metrics.thumbRadius,
            border: Border.all(color: t.colors.frame, width: t.metrics.border),
          ),
          child: FutureBuilder<Uint8List?>(
            future: _imageFuture(itemIndex, item.location),
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return Center(
                  child: PixelIcon(t.icons.image, color: t.colors.icon),
                );
              }
              final bytes = snapshot.data;
              if (bytes == null || bytes.isEmpty) {
                return _buildMessage(context, '图片已不存在或无法打开');
              }
              final width = MediaQuery.sizeOf(context).width;
              final pixelRatio = MediaQuery.devicePixelRatioOf(context);
              return InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Center(
                  child: PixelImageReveal(
                    signal: item.location,
                    child: Image.memory(
                      bytes,
                      fit: BoxFit.contain,
                      cacheWidth: (width * pixelRatio).round(),
                      gaplessPlayback: true,
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
