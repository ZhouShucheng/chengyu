import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../capabilities/files/app_files.dart';
import '../../capabilities/playback/playback.dart';
import '../../capabilities/player_system/player_system.dart';
import '../../capabilities/video_library/video_library.dart';
import '../../ui/ui.dart';
import '../video/player/video_route.dart';
import '../video/session/video_models.dart';
import '../video/session/video_progress_store.dart';

enum _LibrarySort { modified, name, duration, size }

extension on _LibrarySort {
  String get label => switch (this) {
    _LibrarySort.modified => '按修改时间',
    _LibrarySort.name => '按名称',
    _LibrarySort.duration => '按时长',
    _LibrarySort.size => '按大小',
  };
}

/// 本地视频库：只读扫描系统媒体库，2 列缩略图网格 + 搜索 / 排序 / 刷新。
class LocalVideoLibraryPage extends StatefulWidget {
  const LocalVideoLibraryPage({
    super.key,
    required this.library,
    required this.playback,
    required this.playerSystem,
    required this.progressStore,
    this.onVideoPlaybackStarted,
    this.showBack = false,
  });

  final VideoLibrary library;
  final PlaybackEngine playback;
  final PlayerSystem playerSystem;
  final VideoProgressStore progressStore;

  /// 视频开始播放时通知外部（例如暂停全局音乐会话）。
  final VoidCallback? onVideoPlaybackStarted;

  /// 作为二级页面打开（视频 tab 首页磁贴）时显示标题与返回键；
  /// 嵌入首页模块时由外壳承担导航。
  final bool showBack;

  @override
  State<LocalVideoLibraryPage> createState() => _LocalVideoLibraryPageState();
}

class _LocalVideoLibraryPageState extends State<LocalVideoLibraryPage>
    with WidgetsBindingObserver {
  final _search = TextEditingController();
  final Map<String, Future<Uint8List?>> _thumbs = {};
  VideoLibraryPermission? _permission;
  List<LocalVideoItem> _items = const [];
  _LibrarySort _sort = _LibrarySort.modified;
  String _query = '';
  bool _loading = true;
  bool _requesting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_bootstrap());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _search.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !widget.library.supported) return;
    unawaited(_recheckPermission());
  }

  Future<void> _recheckPermission() async {
    final permission = await widget.library.permissionStatus();
    if (!mounted) return;
    if (permission != _permission) {
      setState(() => _permission = permission);
    }
    if (permission != VideoLibraryPermission.denied) {
      await _refresh();
    }
  }

  Future<void> _bootstrap() async {
    if (!widget.library.supported) {
      if (mounted) {
        setState(() {
          _loading = false;
          _permission = VideoLibraryPermission.denied;
        });
      }
      return;
    }
    var permission = await widget.library.permissionStatus();
    if (!mounted) return;
    if (permission == VideoLibraryPermission.denied) {
      permission = await widget.library.requestPermission();
      if (!mounted) return;
    }
    setState(() => _permission = permission);
    if (permission != VideoLibraryPermission.denied) {
      await _refresh();
    } else if (mounted) {
      setState(() => _loading = false);
    }
  }

  Future<void> _requestPermission() async {
    if (_requesting) return;
    setState(() => _requesting = true);
    final permission = await widget.library.requestPermission();
    if (!mounted) return;
    setState(() {
      _requesting = false;
      _permission = permission;
    });
    if (permission != VideoLibraryPermission.denied) {
      await _refresh();
    }
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await widget.library.listVideos();
      if (!mounted) return;
      setState(() {
        _items = items;
        _thumbs.clear();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '读取本地视频失败，请稍后重试。';
      });
    }
  }

  List<LocalVideoItem> get _visibleItems {
    final query = _query.trim().toLowerCase();
    final list = [
      for (final item in _items)
        if (query.isEmpty ||
            item.title.toLowerCase().contains(query) ||
            item.name.toLowerCase().contains(query))
          item,
    ];
    list.sort((a, b) {
      final result = switch (_sort) {
        _LibrarySort.modified => b.modifiedAt.compareTo(a.modifiedAt),
        _LibrarySort.name => a.title.toLowerCase().compareTo(
          b.title.toLowerCase(),
        ),
        _LibrarySort.duration => b.duration.compareTo(a.duration),
        _LibrarySort.size => b.sizeBytes.compareTo(a.sizeBytes),
      };
      return result != 0 ? result : b.modifiedAt.compareTo(a.modifiedAt);
    });
    return list;
  }

  Future<void> _openSort() async {
    final picked = await showPixelChoiceDialog<_LibrarySort>(
      context: context,
      title: '排序方式',
      options: [
        for (final sort in _LibrarySort.values)
          PixelChoiceOption(
            value: sort,
            title: sort.label,
            selected: sort == _sort,
          ),
      ],
    );
    if (picked != null && mounted) setState(() => _sort = picked);
  }

  Future<Uint8List?> _thumb(LocalVideoItem item) {
    return _thumbs.putIfAbsent(
      item.uri,
      () => widget.library.loadThumbnail(item.uri, width: 360, height: 360),
    );
  }

  Future<void> _play(LocalVideoItem item) async {
    final visible = _visibleItems;
    final index = visible.indexWhere((entry) => entry.id == item.id);
    if (index < 0) return;
    final series = <VideoSeries>[
      for (final entry in visible) _seriesFrom(entry),
    ];
    await openVideoSeriesPlayer(
      context,
      series: series,
      initialIndex: index,
      engine: widget.playback,
      progressStore: widget.progressStore,
      system: widget.playerSystem,
      onPlaybackStarted: widget.onVideoPlaybackStarted,
    );
    if (mounted) await _refresh();
  }

  VideoSeries _seriesFrom(LocalVideoItem item) {
    final location = DownloadLocation.contentUri(item.uri);
    return VideoSeries(
      id: 'local:${location.kind.name}:${location.value}',
      title: item.title,
      sourceLabel: '本地视频',
      folder: item.folder,
      duration: item.duration,
      width: item.width,
      height: item.height,
      sizeBytes: item.sizeBytes,
      episodes: [
        VideoEpisodeInfo(
          index: 0,
          title: item.title,
          location: location,
          duration: item.duration,
        ),
      ],
    );
  }

  Future<void> _showInfo(LocalVideoItem item) {
    return showPixelDialog<void>(
      context: context,
      title: '文件信息',
      actions: const [PixelDialogAction<void>(label: '关闭')],
      body: (dialogContext) {
        final t = dialogContext.tokens;
        final rows = <(String, String)>[
          ('名称', item.name),
          ('时长', _formatClock(item.duration)),
          if (item.width > 0 && item.height > 0)
            ('分辨率', '${item.width}×${item.height}'),
          ('大小', _formatBytes(item.sizeBytes)),
          ('修改时间', _formatDate(item.modifiedAt)),
          if (item.folder.trim().isNotEmpty) ('位置', item.folder.trim()),
        ];
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final row in rows)
              Padding(
                padding: EdgeInsets.symmetric(vertical: t.metrics.xs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: t.metrics.colorLabelWidth,
                      child: Text(row.$1, style: t.type.caption),
                    ),
                    Expanded(child: Text(row.$2, style: t.type.body)),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    if (!widget.library.supported) {
      return PixelEmptyState(icon: t.icons.movie, message: '当前平台不支持本地视频库。');
    }
    if (_loading && _items.isEmpty && _permission != null) {
      return Center(child: CircularProgressIndicator(color: t.colors.accent));
    }
    if (_permission == VideoLibraryPermission.denied) {
      return ListView(
        padding: t.metrics.pagePadding.copyWith(top: t.metrics.sm),
        children: [
          PixelPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    PixelIcon(
                      t.icons.movie,
                      size: t.metrics.icon,
                      color: t.colors.accent,
                    ),
                    SizedBox(width: t.metrics.sm),
                    Expanded(child: Text('允许访问本机视频', style: t.type.heading)),
                  ],
                ),
                SizedBox(height: t.metrics.sm),
                Text(
                  '本地视频库只在本机读取系统里的视频，用于浏览和播放，不会上传文件。',
                  style: t.type.caption,
                ),
                SizedBox(height: t.metrics.md),
                Row(
                  children: [
                    Expanded(
                      child: PixelButton(
                        label: _requesting ? '请求中…' : '去授权',
                        primary: true,
                        expanded: true,
                        onTap: _requesting ? null : _requestPermission,
                      ),
                    ),
                    SizedBox(width: t.metrics.sm),
                    PixelButton(
                      label: '打开设置',
                      onTap: () => unawaited(widget.library.openSettings()),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      );
    }
    final visible = _visibleItems;
    return RefreshIndicator(
      color: t.colors.accent,
      backgroundColor: t.colors.panel,
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: t.metrics.pagePadding.copyWith(top: t.metrics.sm),
        children: [
          if (widget.showBack) ...[
            PixelPageHeader(title: '本地视频', showBack: true),
            SizedBox(height: t.metrics.md),
          ],
          Row(
            children: [
              Expanded(
                child: Text(
                  _loading ? '正在扫描视频…' : '共 ${_items.length} 个视频',
                  style: t.type.caption,
                ),
              ),
              PixelIconButton(
                key: const ValueKey('video-library-sort'),
                icon: t.icons.sort,
                label: '排序',
                onTap: _openSort,
              ),
              SizedBox(width: t.metrics.sm),
              PixelIconButton(
                key: const ValueKey('video-library-refresh'),
                icon: t.icons.refresh,
                label: '刷新',
                onTap: _loading ? null : _refresh,
              ),
            ],
          ),
          SizedBox(height: t.metrics.sm),
          PixelTextField(
            controller: _search,
            hint: '搜索视频名称',
            onChanged: (value) => setState(() => _query = value),
          ),
          if (_permission == VideoLibraryPermission.limited) ...[
            SizedBox(height: t.metrics.sm),
            Row(
              children: [
                Expanded(child: Text('当前只显示你授权的部分视频。', style: t.type.caption)),
                PixelButton(
                  label: '管理授权',
                  compact: true,
                  onTap: _requestPermission,
                ),
              ],
            ),
          ],
          if (_error != null) ...[
            SizedBox(height: t.metrics.md),
            PixelMessageCard(
              kind: PixelMessageKind.danger,
              message: _error!,
              action: PixelButton(label: '重新扫描', onTap: _refresh),
            ),
          ],
          SizedBox(height: t.metrics.md),
          if (_loading && _items.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
              child: Center(
                child: CircularProgressIndicator(color: t.colors.accent),
              ),
            )
          else if (_items.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
              child: PixelEmptyState(
                icon: t.icons.movie,
                message: '还没有找到本地视频。',
                action: PixelButton(label: '刷新', onTap: _refresh),
              ),
            )
          else if (visible.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: t.metrics.xl),
              child: Text(
                '没有匹配的视频。',
                style: t.type.caption,
                textAlign: TextAlign.center,
              ),
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: visible.length,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: t.metrics.md,
                crossAxisSpacing: t.metrics.md,
                childAspectRatio: 0.82,
              ),
              itemBuilder: (context, index) =>
                  _buildCard(context, visible[index]),
            ),
          SizedBox(height: t.metrics.xl),
        ],
      ),
    );
  }

  Widget _buildCard(BuildContext context, LocalVideoItem item) {
    final t = context.tokens;
    return GestureDetector(
      key: ValueKey('local-video-${item.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => unawaited(_play(item)),
      onLongPress: () => unawaited(_showInfo(item)),
      child: PixelPanel(
        padding: EdgeInsets.all(t.metrics.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: ClipRRect(
                borderRadius: t.metrics.thumbRadius ?? BorderRadius.zero,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    FutureBuilder<Uint8List?>(
                      future: _thumb(item),
                      builder: (context, snapshot) {
                        final bytes = snapshot.data;
                        if (snapshot.connectionState != ConnectionState.done ||
                            bytes == null ||
                            bytes.isEmpty) {
                          return ColoredBox(
                            color: t.colors.sunk,
                            child: Center(
                              child: PixelIcon(
                                t.icons.movie,
                                size: t.metrics.icon,
                                color: t.colors.icon,
                              ),
                            ),
                          );
                        }
                        return PixelImageReveal(
                          signal: item.uri,
                          child: Image.memory(
                            bytes,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            errorBuilder: (_, _, _) => ColoredBox(
                              color: t.colors.sunk,
                              child: Center(
                                child: PixelIcon(
                                  t.icons.movie,
                                  size: t.metrics.icon,
                                  color: t.colors.icon,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    Positioned(
                      right: t.metrics.xs,
                      bottom: t.metrics.xs,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: t.metrics.xs,
                          vertical: t.metrics.xs / 2,
                        ),
                        decoration: BoxDecoration(
                          color: t.player.hudBackground,
                          borderRadius: t.metrics.badgeRadius,
                        ),
                        child: Text(
                          _formatClock(item.duration),
                          style: t.type.micro.copyWith(
                            color: t.player.hudForeground,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: t.metrics.sm),
            Text(
              item.title,
              style: t.type.body,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            SizedBox(height: t.metrics.xs),
            Text(
              '${_formatBytes(item.sizeBytes)} · ${_formatDate(item.modifiedAt)}',
              style: t.type.caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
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

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit += 1;
  }
  final text = value >= 100
      ? value.toStringAsFixed(0)
      : value >= 10
      ? value.toStringAsFixed(1)
      : value.toStringAsFixed(1);
  return '$text ${units[unit]}';
}

String _formatDate(DateTime date) {
  String pad(int value) => value.toString().padLeft(2, '0');
  return '${date.year}-${pad(date.month)}-${pad(date.day)}';
}
