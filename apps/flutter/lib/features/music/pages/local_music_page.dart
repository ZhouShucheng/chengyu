import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_library/music_library.dart';
import '../../../ui/ui.dart';
import '../session/music_library_controller.dart';
import '../session/local_music_index.dart';
import '../session/music_library_store.dart';
import '../session/music_session.dart';
import '../player/music_navigation.dart';
import '../session/music_sources.dart';
import '../widgets/music_track_tile.dart';

/// 本地音乐：系统媒体库全部音频或用户指定文件夹的扫描列表。
class LocalMusicPage extends StatefulWidget {
  const LocalMusicPage({
    super.key,
    required this.controller,
    required this.session,
  });

  final MusicLibraryController controller;
  final MusicPlaybackSession session;

  @override
  State<LocalMusicPage> createState() => _LocalMusicPageState();
}

class _LocalMusicPageState extends State<LocalMusicPage> {
  final TextEditingController _search = TextEditingController();
  LocalMusicSort _sort = LocalMusicSort.name;
  String _query = '';
  bool _bootstrapped = false;

  /// 拼音 / 分组缓存，页面生命周期内复用（833 首每首只算一次）。
  final LocalMusicSortIndex _index = LocalMusicSortIndex();
  final ScrollController _listScroll = ScrollController();

  /// 首行 / 首个分组标题实测高度，用于把分组换算成准确滚动位置。
  final GlobalKey _firstTileKey = GlobalKey();
  final GlobalKey _firstHeaderKey = GlobalKey();
  double? _tileExtent;
  double? _headerExtent;
  bool _measuring = false;

  /// 当前列表顶端所在分组，驱动索引条高亮。
  String? _activeBucket;
  List<String> _bucketOrder = const [];
  Map<String, double> _bucketOffsets = const {};

  /// 索引条按住的大字母提示：先停留一会儿再淡出。
  String? _bubbleLabel;
  bool _bubbleVisible = false;
  Timer? _bubbleStay;
  Timer? _bubbleClear;

  /// 少于这个数量不显示字母分组与索引条：几首歌挂一条 A–Z 没有意义。
  static const int _indexThreshold = 30;

  MusicLibraryController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _listScroll.addListener(_syncActiveBucket);
    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
    await controller.load();
    if (!mounted || _bootstrapped) return;
    _bootstrapped = true;
    if (!controller.supported) return;
    if (controller.mode == MusicLibraryMode.all) {
      if (!controller.askedAudioPermission) {
        await controller.requestPermission();
        return;
      }
      await controller.refreshPermission();
      if (!mounted) return;
      if (controller.permission == MusicLibraryPermission.granted) {
        await controller.refresh();
      }
      return;
    }
    await controller.refresh();
  }

  @override
  void dispose() {
    _bubbleStay?.cancel();
    _bubbleClear?.cancel();
    _search.dispose();
    _listScroll
      ..removeListener(_syncActiveBucket)
      ..dispose();
    super.dispose();
  }

  Future<void> _changeMode(int index) async {
    final mode = MusicLibraryMode.values[index];
    await controller.setMode(mode);
    if (!mounted) return;
    if (mode == MusicLibraryMode.all &&
        controller.permission == MusicLibraryPermission.denied &&
        !controller.askedAudioPermission) {
      await controller.requestPermission();
    }
  }

  Future<void> _openSort() async {
    final picked = await showPixelChoiceDialog<LocalMusicSort>(
      context: context,
      title: '排序方式',
      options: [
        for (final sort in LocalMusicSort.values)
          PixelChoiceOption(
            value: sort,
            title: sort.label,
            selected: sort == _sort,
          ),
      ],
    );
    if (picked != null && mounted) setState(() => _sort = picked);
  }

  List<LocalMusicItem> _visibleItems() => visibleLocalMusicItems(
    controller.items,
    sort: _sort,
    query: _query,
    index: _index,
  );

  Future<void> _play(List<LocalMusicItem> visible, int index) async {
    final tracks = [for (final item in visible) localMusicTrack(item)];
    await playMusicQueue(context, widget.session, tracks, startIndex: index);
  }

  Future<void> _showItemActions(LocalMusicItem item) async {
    final t = context.tokens;
    final track = localMusicTrack(item);
    final picked = await showPixelActionSheet<String>(
      context: context,
      title: item.displayTitle,
      actions: [
        PixelSheetAction(icon: t.icons.playlist, label: '下一首播放', value: 'next'),
      ],
    );
    if (picked == 'next') unawaited(widget.session.playNext(track));
  }

  Future<void> _openFolderManager() async {
    await showPixelDialog<void>(
      context: context,
      title: '扫描文件夹',
      subtitle: '指定文件夹模式只扫描这里列出的目录；移除只取消授权，不会删除文件。',
      actions: const [PixelDialogAction<void>(label: '关闭')],
      body: (dialogContext) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final t = context.tokens;
          final folders = controller.folders;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (folders.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: t.metrics.md),
                  child: Text('还没有添加文件夹。', style: t.type.caption),
                )
              else
                for (var index = 0; index < folders.length; index += 1) ...[
                  if (index > 0) SizedBox(height: t.metrics.sm),
                  Row(
                    children: [
                      PixelIcon(
                        t.icons.folder,
                        size: t.metrics.icon,
                        color: t.music.played,
                      ),
                      SizedBox(width: t.metrics.sm),
                      Expanded(
                        child: Text(
                          folders[index].name,
                          style: t.type.body.copyWith(
                            color: t.music.foreground,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      SizedBox(width: t.metrics.sm),
                      PixelButton(
                        key: ValueKey('music-folder-remove-$index'),
                        label: '移除',
                        compact: true,
                        onTap: () => unawaited(
                          controller.removeFolder(folders[index].uri),
                        ),
                      ),
                    ],
                  ),
                ],
              SizedBox(height: t.metrics.md),
              PixelButton(
                key: const ValueKey('music-folder-add'),
                label: '添加文件夹',
                primary: true,
                expanded: true,
                onTap: () => unawaited(controller.addFolder()),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPage(
      child: ListenableBuilder(
        listenable: Listenable.merge([controller, widget.session]),
        builder: (context, _) {
          if (!controller.supported) {
            return PixelPageList(
              children: [
                const PixelPageHeader(title: '本地音乐', showBack: true),
                SizedBox(height: t.metrics.lg),
                PixelEmptyState(
                  icon: t.icons.music,
                  message: '当前平台暂不支持本地音乐扫描。',
                ),
              ],
            );
          }
          final visible = _visibleItems();
          final page = Column(
            children: [
              Padding(
                padding: t.metrics.pagePadding.copyWith(bottom: 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PixelPageHeader(
                      title: '本地音乐',
                      showBack: true,
                      subtitle: visible.isEmpty && controller.items.isEmpty
                          ? null
                          : '共 ${visible.length} 首音频',
                      actions: [
                        PixelHeaderAction(
                          icon: t.icons.refresh,
                          label: '刷新',
                          onTap: () => unawaited(controller.refresh()),
                        ),
                        PixelHeaderAction(
                          icon: t.icons.more,
                          label: '管理文件夹',
                          onTap: () => unawaited(_openFolderManager()),
                        ),
                      ],
                    ),
                    SizedBox(height: t.metrics.md),
                    PixelSegmented(
                      options: [
                        (icon: t.icons.music, label: '全部音乐'),
                        (icon: t.icons.folder, label: '指定文件夹'),
                      ],
                      selected: controller.mode.index,
                      onChanged: (index) => unawaited(_changeMode(index)),
                    ),
                    SizedBox(height: t.metrics.sm),
                    Row(
                      children: [
                        Expanded(
                          child: PixelTextField(
                            key: const ValueKey('local-music-search'),
                            controller: _search,
                            hint: '搜索本地音乐',
                            onChanged: (value) =>
                                setState(() => _query = value),
                          ),
                        ),
                        SizedBox(width: t.metrics.xs),
                        PixelIconButton(
                          key: const ValueKey('local-music-sort'),
                          icon: t.icons.sort,
                          label: '排序',
                          onTap: () => unawaited(_openSort()),
                        ),
                      ],
                    ),
                    if (controller.scanning && controller.items.isNotEmpty)
                      Padding(
                        padding: EdgeInsets.only(top: t.metrics.xs),
                        child: LinearProgressIndicator(
                          key: const ValueKey('local-music-scanning'),
                          minHeight: t.metrics.border,
                          color: t.colors.accent,
                          backgroundColor: t.colors.sunk,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(child: _buildBody(context, visible)),
            ],
          );
          return Stack(
            children: [
              page,
              if (_bubbleLabel != null)
                Positioned(
                  right:
                      t.metrics.xs +
                      t.metrics.indexBarWidth +
                      t.metrics.indexBubbleGap,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: AnimatedOpacity(
                      opacity: _bubbleVisible ? 1 : 0,
                      duration: t.motion.fast,
                      child: PixelIndexBubble(label: _bubbleLabel!),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// 索引条按住 / 松开：按住时立刻显示大字母，松开后停一会儿再淡出。
  void _onIndexPressed(String? label) {
    final t = context.tokens;
    _bubbleStay?.cancel();
    _bubbleClear?.cancel();
    if (label != null) {
      setState(() {
        _bubbleLabel = label;
        _bubbleVisible = true;
      });
      return;
    }
    _bubbleStay = Timer(t.motion.base, () {
      if (!mounted) return;
      setState(() => _bubbleVisible = false);
      _bubbleClear = Timer(t.motion.fast, () {
        if (!mounted) return;
        setState(() => _bubbleLabel = null);
      });
    });
  }

  /// 索引条消失（切排序 / 开始搜索）时把提示一并收掉。
  void _dismissBubble() {
    if (_bubbleLabel == null && _bubbleStay == null) return;
    _bubbleStay?.cancel();
    _bubbleClear?.cancel();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _bubbleLabel = null;
        _bubbleVisible = false;
      });
    });
  }

  Widget _buildBody(BuildContext context, List<LocalMusicItem> visible) {
    final t = context.tokens;
    if (controller.mode == MusicLibraryMode.all &&
        controller.permission == MusicLibraryPermission.denied) {
      return ListView(
        padding: t.metrics.pagePadding.copyWith(top: t.metrics.md),
        children: [
          PixelPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    PixelIcon(
                      t.icons.music,
                      size: t.metrics.icon,
                      color: t.music.played,
                    ),
                    SizedBox(width: t.metrics.sm),
                    Expanded(
                      child: Text(
                        '允许访问本机音乐',
                        style: t.type.heading.copyWith(
                          color: t.music.foreground,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: t.metrics.sm),
                Text(
                  '本地音乐只在本机读取系统里的音频，用于浏览和播放，不会上传文件。',
                  style: t.type.caption.copyWith(color: t.music.muted),
                ),
                SizedBox(height: t.metrics.md),
                Row(
                  children: [
                    Expanded(
                      child: PixelButton(
                        key: const ValueKey('local-music-grant'),
                        label: '去授权',
                        primary: true,
                        expanded: true,
                        onTap: () => unawaited(controller.requestPermission()),
                      ),
                    ),
                    SizedBox(width: t.metrics.sm),
                    PixelButton(
                      key: const ValueKey('local-music-settings'),
                      label: '打开设置',
                      onTap: () => unawaited(controller.openSettings()),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      );
    }
    if (controller.mode == MusicLibraryMode.folders &&
        controller.folders.isEmpty) {
      return PixelEmptyState(
        icon: t.icons.folder,
        message: '还没有添加扫描文件夹。',
        action: PixelButton(
          key: const ValueKey('local-music-add-folder-empty'),
          label: '添加文件夹',
          primary: true,
          onTap: () => unawaited(controller.addFolder()),
        ),
      );
    }
    if (controller.scanning &&
        controller.items.isEmpty &&
        controller.error == null) {
      return Center(child: CircularProgressIndicator(color: t.colors.accent));
    }
    if (visible.isEmpty) {
      final query = _query.trim();
      return PixelEmptyState(
        icon: t.icons.music,
        message: controller.error != null
            ? controller.error!
            : query.isNotEmpty
            ? '没有找到相关音乐。'
            : controller.mode == MusicLibraryMode.all
            ? '没有找到本地音乐。'
            : '这些文件夹里没有找到音频。',
      );
    }
    final grouped =
        _sort.grouped &&
        _query.trim().isEmpty &&
        visible.length >= _indexThreshold;
    final rows = _buildRows(visible, grouped);
    _prepareOffsets(rows, t, grouped);
    return Column(
      children: [
        if (controller.error != null)
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: t.metrics.pagePadding.left,
              vertical: t.metrics.xs,
            ),
            child: Text(
              controller.error!,
              style: t.type.caption.copyWith(color: t.music.error),
            ),
          ),
        Expanded(
          child: Stack(
            children: [
              ListView.builder(
                key: const ValueKey('local-music-list'),
                controller: _listScroll,
                padding: t.metrics.pagePadding.copyWith(
                  top: t.metrics.xs,
                  right: grouped
                      ? t.metrics.pagePadding.right +
                            t.metrics.indexBarWidth +
                            t.metrics.xs
                      : t.metrics.pagePadding.right,
                ),
                itemCount: rows.length,
                itemBuilder: (context, index) => _buildRow(
                  context,
                  rows,
                  index,
                  visible,
                  firstTile: grouped ? 1 : 0,
                ),
              ),
              if (grouped)
                Positioned(
                  right: t.metrics.xs,
                  top: t.metrics.xs,
                  bottom: t.metrics.xs,
                  child: PixelIndexBar(
                    labels: _bucketOrder,
                    active: _activeBucket,
                    onSelected: _jumpToBucket,
                    onDragged: _dragToBucket,
                    onInteractionEnd: _syncActiveBucket,
                    onPressedLabel: _onIndexPressed,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  List<_LocalRow> _buildRows(List<LocalMusicItem> visible, bool grouped) {
    final rows = <_LocalRow>[];
    if (!grouped) {
      for (var index = 0; index < visible.length; index += 1) {
        rows.add(_LocalRow.item(visible[index], index));
      }
      return rows;
    }
    var index = 0;
    for (final section in groupLocalMusicItems(
      visible,
      sort: _sort,
      index: _index,
    )) {
      rows.add(_LocalRow.section(section));
      for (final item in section.items) {
        rows.add(_LocalRow.item(item, index));
        index += 1;
      }
    }
    return rows;
  }

  Widget _buildRow(
    BuildContext context,
    List<_LocalRow> rows,
    int index,
    List<LocalMusicItem> visible, {
    required int firstTile,
  }) {
    final t = context.tokens;
    final row = rows[index];
    final section = row.section;
    if (section != null) {
      final header = Padding(
        key: ValueKey('local-music-section-${section.bucket}'),
        padding: EdgeInsets.only(
          left: t.metrics.sm,
          top: index == 0 ? t.metrics.xs : t.metrics.md,
          bottom: t.metrics.xs,
        ),
        child: Text(
          section.label,
          style: t.type.caption.copyWith(color: t.music.muted),
        ),
      );
      // 首个分组标题挂测量 key，用来把分组换算成准确滚动位置。
      return index == 0
          ? KeyedSubtree(key: _firstHeaderKey, child: header)
          : header;
    }
    final item = row.item!;
    final track = localMusicTrack(item);
    final highlighted =
        widget.session.currentTrack?.progressKey == track.progressKey;
    final tile = MusicTrackTile(
      key: ValueKey('local-music-${localMusicIdentity(item)}'),
      track: track,
      subtitle: localMusicSubtitle(item),
      highlighted: highlighted,
      onTap: () => unawaited(_play(visible, row.visibleIndex)),
      onMore: () => unawaited(_showItemActions(item)),
      moreKey: ValueKey('local-music-more-${row.visibleIndex}'),
    );
    // 首个曲目行挂测量 key：行高一致，量一行就能算出全部分组位置。
    return index == firstTile
        ? KeyedSubtree(key: _firstTileKey, child: tile)
        : tile;
  }

  /// 记录每个分组的滚动位置；分组顺序与索引条一致。
  void _prepareOffsets(List<_LocalRow> rows, ThemeTokens t, bool grouped) {
    _bucketOrder = <String>[];
    _bucketOffsets = <String, double>{};
    if (!grouped) {
      _dismissBubble();
      return;
    }
    final tileExtent = _tileExtent ??=
        t.metrics.historyThumb + t.metrics.sm * 2;
    final headerExtent = _headerExtent ??= t.metrics.lg;
    var top = t.metrics.xs;
    for (final row in rows) {
      final section = row.section;
      if (section != null) {
        _bucketOrder.add(section.bucket);
        _bucketOffsets[section.bucket] = top;
        top += headerExtent;
      } else {
        top += tileExtent;
      }
    }
    _scheduleMeasure();
  }

  /// 首帧之后用真实行高替换估算值，再算一次分组位置。
  void _scheduleMeasure() {
    if (_measuring || (_tileExtent != null && _headerExtent != null)) return;
    _measuring = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measuring = false;
      if (!mounted) return;
      var changed = false;
      final tile = _firstTileKey.currentContext?.findRenderObject();
      if (tile is RenderBox && tile.hasSize && tile.size.height > 0) {
        if (_tileExtent != tile.size.height) {
          _tileExtent = tile.size.height;
          changed = true;
        }
      }
      final header = _firstHeaderKey.currentContext?.findRenderObject();
      if (header is RenderBox && header.hasSize && header.size.height > 0) {
        if (_headerExtent != header.size.height) {
          _headerExtent = header.size.height;
          changed = true;
        }
      }
      if (changed) setState(() {});
    });
  }

  /// 点按 / 拖动索引条：跳到该分组；拖动中直接跳，点按用一次短动画。
  void _jumpToBucket(String bucket) {
    final offset = _bucketOffsets[bucket];
    if (offset == null || !_listScroll.hasClients) return;
    final position = _listScroll.position;
    final target = offset.clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    final t = context.tokens;
    unawaited(
      _listScroll.animateTo(
        target,
        duration: t.motion.fast,
        curve: t.motion.standard,
      ),
    );
    if (_activeBucket != bucket) setState(() => _activeBucket = bucket);
  }

  /// 拖动索引条：直接跳，不做动画。
  void _dragToBucket(String bucket) {
    final offset = _bucketOffsets[bucket];
    if (offset == null || !_listScroll.hasClients) return;
    final position = _listScroll.position;
    _listScroll.jumpTo(
      offset.clamp(position.minScrollExtent, position.maxScrollExtent),
    );
    if (_activeBucket != bucket) setState(() => _activeBucket = bucket);
  }

  /// 列表滚动时更新当前分组高亮。
  void _syncActiveBucket() {
    if (_bucketOffsets.isEmpty || !_listScroll.hasClients) return;
    final offset = _listScroll.offset + _headerExtent! * 0.5;
    String? current;
    for (final bucket in _bucketOrder) {
      final start = _bucketOffsets[bucket];
      if (start == null) continue;
      if (start <= offset) {
        current = bucket;
      } else {
        break;
      }
    }
    if (current != _activeBucket) setState(() => _activeBucket = current);
  }
}

/// 分组标题或曲目行；[visibleIndex] 是它在过滤后列表里的下标（播放整表要用）。
class _LocalRow {
  const _LocalRow.section(LocalMusicSection this.section)
    : item = null,
      visibleIndex = 0;
  const _LocalRow.item(LocalMusicItem this.item, this.visibleIndex)
    : section = null;

  final LocalMusicSection? section;
  final LocalMusicItem? item;
  final int visibleIndex;
}
