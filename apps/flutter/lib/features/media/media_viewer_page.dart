import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../capabilities/files/app_files.dart';
import '../../capabilities/playback/playback.dart';
import '../../ui/ui.dart';
import 'playable.dart';

/// 下载历史里单个任务成品的查看器：图片翻页、视频播放、音频播放。
class MediaViewerPage extends StatefulWidget {
  const MediaViewerPage({
    super.key,
    required this.title,
    required this.items,
    this.initialIndex = 0,
    this.engine,
  });

  final String title;
  final List<MediaPlayable> items;

  /// 初始定位到的成品下标；类型按钮用它直接打开对应类型。
  final int initialIndex;
  final PlaybackEngine? engine;

  @override
  State<MediaViewerPage> createState() => _MediaViewerPageState();
}

class _MediaViewerPageState extends State<MediaViewerPage>
    with WidgetsBindingObserver {
  late final PlaybackEngine _engine;
  MediaPlaybackController? _controller;
  PageController? _imagePageController;
  final Map<int, Future<Uint8List?>> _imageFutures = {};
  int _index = 0;
  int _loadToken = 0;
  bool _loading = false;
  bool _fullscreen = false;
  double? _dragValue;
  String? _error;

  List<int> get _imageIndices => [
    for (var index = 0; index < widget.items.length; index += 1)
      if (widget.items[index].kind == MediaPlayableKind.image) index,
  ];

  bool get _hasMultiple => widget.items.length > 1;

  @override
  void initState() {
    super.initState();
    _engine = widget.engine ?? createPlaybackEngine();
    WidgetsBinding.instance.addObserver(this);
    if (widget.items.isNotEmpty) {
      _index = widget.initialIndex.clamp(0, widget.items.length - 1);
      final initial = widget.items[_index];
      if (initial.kind == MediaPlayableKind.image) {
        final imagePage = _imageIndices.indexOf(_index);
        _imagePageController = PageController(
          initialPage: imagePage < 0 ? 0 : imagePage,
        );
      } else {
        unawaited(_activate(_index, initial: true));
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _loadToken += 1;
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_onControllerChanged);
      unawaited(controller.close());
    }
    final pageController = _imagePageController;
    _imagePageController = null;
    pageController?.dispose();
    if (_fullscreen) {
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.inactive &&
        state != AppLifecycleState.paused &&
        state != AppLifecycleState.hidden) {
      return;
    }
    final controller = _controller;
    if (controller != null && controller.playing) {
      unawaited(controller.pause());
    }
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _releaseController() async {
    final controller = _controller;
    _controller = null;
    if (controller == null) return;
    controller.removeListener(_onControllerChanged);
    try {
      await controller.close();
    } catch (_) {
      // 释放失败不影响切换到下一个成品
    }
  }

  Future<void> _activate(int index, {bool initial = false}) async {
    if (index < 0 || index >= widget.items.length) return;
    final token = ++_loadToken;
    final item = widget.items[index];
    final isImage = item.kind == MediaPlayableKind.image;

    void apply(VoidCallback update) {
      if (initial) {
        update();
      } else if (mounted) {
        setState(update);
      }
    }

    if (_fullscreen && item.kind != MediaPlayableKind.video) {
      _fullscreen = false;
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    }
    apply(() {
      _index = index;
      _loading = !isImage;
      _error = null;
      _dragValue = null;
    });

    if (isImage) {
      _pruneImageCache(index);
      final imagePage = _imageIndices.indexOf(index);
      final current = _imagePageController;
      if (current == null) {
        _imagePageController = PageController(
          initialPage: imagePage < 0 ? 0 : imagePage,
        );
      } else if (current.hasClients) {
        final page = current.page?.round() ?? imagePage;
        if (imagePage >= 0 && page != imagePage) {
          current.jumpToPage(imagePage);
        }
      }
    } else {
      _imageFutures.clear();
      final pageController = _imagePageController;
      _imagePageController = null;
      if (pageController != null) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => pageController.dispose(),
        );
      }
    }

    await _releaseController();
    if (!mounted || token != _loadToken) return;
    if (isImage) {
      if (mounted && !initial) setState(() {});
      return;
    }

    try {
      final MediaPlaybackController controller =
          item.kind == MediaPlayableKind.video
          ? await _engine.openVideo(item.location)
          : await _engine.openAudio(item.location);
      if (!mounted || token != _loadToken) {
        unawaited(controller.close());
        return;
      }
      controller.addListener(_onControllerChanged);
      setState(() {
        _controller = controller;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        _loading = false;
        _error = '文件已不存在或无法打开';
      });
    }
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

  Future<void> _togglePlay(MediaPlaybackController controller) async {
    try {
      if (controller.playing) {
        await controller.pause();
      } else {
        await controller.play();
      }
    } catch (_) {
      await _releaseController();
      if (!mounted) return;
      setState(() => _error = '文件已不存在或无法打开');
    }
  }

  Future<void> _commitSeek(MediaPlaybackController controller) async {
    final fraction = _dragValue;
    if (fraction == null) return;
    final target = Duration(
      milliseconds: (controller.duration.inMilliseconds * fraction).round(),
    );
    try {
      await controller.seek(target);
    } catch (_) {
      // seek 失败时保持原播放位置
    }
    if (mounted) setState(() => _dragValue = null);
  }

  Future<void> _setFullscreen(bool value) async {
    if (!mounted) return;
    setState(() => _fullscreen = value);
    try {
      await SystemChrome.setEnabledSystemUIMode(
        value ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      );
    } catch (_) {
      // 系统不支持沉浸式时保持当前系统栏
    }
  }

  String _itemLabel(int index, Map<MediaPlayableKind, int> totals) {
    final item = widget.items[index];
    final position = widget.items
        .take(index + 1)
        .where((entry) => entry.kind == item.kind)
        .length;
    final base = switch (item.kind) {
      MediaPlayableKind.video => '视频',
      MediaPlayableKind.audio => '音频',
      MediaPlayableKind.image => '图片',
    };
    return (totals[item.kind] ?? 0) > 1 ? '$base $position' : base;
  }

  ThemeIcon _itemIcon(MediaPlayableKind kind) {
    final icons = context.tokens.icons;
    return switch (kind) {
      MediaPlayableKind.video => icons.movie,
      MediaPlayableKind.audio => icons.music,
      MediaPlayableKind.image => icons.image,
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final items = widget.items;
    final totals = <MediaPlayableKind, int>{};
    for (final item in items) {
      totals[item.kind] = (totals[item.kind] ?? 0) + 1;
    }
    final item = items.isEmpty ? null : items[_index];
    return PixelPage(
      child: Padding(
        padding: _fullscreen ? EdgeInsets.zero : t.metrics.pagePadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_fullscreen)
              PixelPageHeader(title: widget.title, showBack: true),
            if (!_fullscreen && _hasMultiple) ...[
              SizedBox(height: t.metrics.md),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var index = 0; index < items.length; index += 1) ...[
                      if (index > 0) SizedBox(width: t.metrics.sm),
                      PixelChoiceChip(
                        icon: _itemIcon(items[index].kind),
                        label: _itemLabel(index, totals),
                        selected: index == _index,
                        onTap: () => unawaited(_activate(index)),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (!_fullscreen) SizedBox(height: t.metrics.md),
            Expanded(
              child: item == null
                  ? _buildMessage(context, '没有可播放的文件。')
                  : _buildContent(context, item),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, MediaPlayable item) {
    if (item.kind == MediaPlayableKind.image) {
      return _buildImageGallery(context);
    }
    return _buildPlayer(context, item);
  }

  Widget _buildMessage(
    BuildContext context,
    String message, {
    bool retry = false,
  }) {
    final t = context.tokens;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PixelIcon(t.icons.error, size: t.metrics.icon, color: t.colors.icon),
          SizedBox(height: t.metrics.sm),
          Text(message, style: t.type.caption, textAlign: TextAlign.center),
          if (retry) ...[
            SizedBox(height: t.metrics.md),
            PixelButton(
              label: '重试',
              primary: true,
              onTap: () => unawaited(_activate(_index)),
            ),
          ],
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
        if (itemIndex != _index) unawaited(_activate(itemIndex));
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
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    cacheWidth: (width * pixelRatio).round(),
                    gaplessPlayback: true,
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildPlayer(BuildContext context, MediaPlayable item) {
    final t = context.tokens;
    if (_loading) {
      return Center(
        child: PixelIcon(
          _itemIcon(item.kind),
          size: t.metrics.icon,
          color: t.colors.icon,
        ),
      );
    }
    final controller = _controller;
    if (_error != null || controller == null) {
      return _buildMessage(context, _error ?? '文件已不存在或无法打开', retry: true);
    }
    final controls = _buildControls(context, controller);
    if (item.kind == MediaPlayableKind.video) {
      return Column(
        children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: controller.aspectRatio ?? 1,
                child: Container(
                  clipBehavior: t.metrics.radiusThumb > 0
                      ? Clip.antiAlias
                      : Clip.none,
                  decoration: BoxDecoration(
                    color: t.colors.sunk,
                    borderRadius: t.metrics.thumbRadius,
                    border: Border.all(
                      color: t.colors.frame,
                      width: t.metrics.border,
                    ),
                  ),
                  child: controller.buildVideoView(context),
                ),
              ),
            ),
          ),
          SizedBox(height: t.metrics.md),
          controls,
        ],
      );
    }
    return Column(
      children: [
        Expanded(
          child: Center(
            child: PixelPanel(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PixelIcon(
                    t.icons.music,
                    size: t.metrics.icon,
                    color: t.colors.accent,
                  ),
                  SizedBox(height: t.metrics.sm),
                  Text(
                    item.name,
                    style: t.type.body,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(height: t.metrics.md),
        controls,
      ],
    );
  }

  Widget _buildControls(
    BuildContext context,
    MediaPlaybackController controller,
  ) {
    final t = context.tokens;
    final duration = controller.duration;
    final position = controller.position;
    final totalMs = duration.inMilliseconds;
    final progress = totalMs > 0
        ? (position.inMilliseconds / totalMs).clamp(0.0, 1.0)
        : 0.0;
    final drag = _dragValue;
    final shownProgress = drag ?? progress;
    final shownPosition = drag != null && totalMs > 0
        ? Duration(milliseconds: (totalMs * drag).round())
        : position;
    return Column(
      children: [
        Row(
          children: [
            PixelIconButton(
              icon: controller.playing ? t.icons.pause : t.icons.play,
              label: controller.playing ? '暂停' : '播放',
              onTap: () => unawaited(_togglePlay(controller)),
            ),
            SizedBox(width: t.metrics.sm),
            Expanded(
              child: Text(
                '${_formatClock(shownPosition)} / ${_formatClock(duration)}',
                style: t.type.caption,
              ),
            ),
            if (widget.items[_index].kind == MediaPlayableKind.video)
              PixelIconButton(
                icon: _fullscreen ? t.icons.fullscreenExit : t.icons.fullscreen,
                label: _fullscreen ? '退出全屏' : '全屏',
                onTap: () => unawaited(_setFullscreen(!_fullscreen)),
              ),
          ],
        ),
        SizedBox(height: t.metrics.xs),
        PixelSlider(
          value: shownProgress,
          semanticLabel: '播放进度',
          onChanged: (value) => setState(() => _dragValue = value),
          onChangeEnd: () => unawaited(_commitSeek(controller)),
        ),
      ],
    );
  }
}

String _formatClock(Duration duration) {
  final total = duration.isNegative ? 0 : duration.inSeconds;
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  String pad(int value) => value.toString().padLeft(2, '0');
  return hours > 0
      ? '$hours:${pad(minutes)}:${pad(seconds)}'
      : '${pad(minutes)}:${pad(seconds)}';
}
