import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_library/music_library.dart';
import '../../../ui/ui.dart';
import '../session/local_music_index.dart';
import '../session/music_library_controller.dart';
import '../session/music_library_store.dart';
import '../session/music_session.dart';
import '../player/music_navigation.dart';
import '../session/music_sources.dart';
import '../widgets/music_artwork.dart';
import '../widgets/music_track_tile.dart';
import 'local_music_group_page.dart';

/// 本地音乐的浏览方式：歌曲列表（按来源）/ 艺术家 / 专辑。
enum _LocalView { songs, artists, albums }

/// 本地音乐：系统媒体库全部音频或用户指定文件夹的扫描列表。
///
/// 顶部一行是四种浏览方式；艺术家 / 专辑视图各自记住自己的来源（全部音乐 /
/// 指定文件夹），互不影响，也在各自视图里切换。
class LocalMusicPage extends StatefulWidget {
  const LocalMusicPage({
    super.key,
    required this.controller,
    required this.session,
    this.embedded = false,
  });

  final MusicLibraryController controller;
  final MusicPlaybackSession session;

  /// true 时去掉页面标题与返回键，内嵌在统一音乐页的「音乐库」顶部 tab 里。
  final bool embedded;

  @override
  State<LocalMusicPage> createState() => _LocalMusicPageState();
}

class _LocalMusicPageState extends State<LocalMusicPage> {
  final TextEditingController _search = TextEditingController();
  LocalMusicSort _sort = LocalMusicSort.name;
  String _query = '';
  bool _bootstrapped = false;
  _LocalView _view = _LocalView.songs;

  /// 拼音 / 分组缓存，页面生命周期内复用（833 首每首只算一次）。
  final LocalMusicSortIndex _index = LocalMusicSortIndex();
  final ScrollController _listScroll = ScrollController();

  /// 已经在本页触发过扫描的来源，避免每次重建都重扫。
  final Set<MusicLibraryMode> _ensuredSources = <MusicLibraryMode>{};

  /// 首行 / 首个分组标题实测高度，用于把分组换算成准确滚动位置。
  final GlobalKey _firstTileKey = GlobalKey();
  final GlobalKey _firstHeaderKey = GlobalKey();
  double? _rowExtent;
  double? _headerExtent;
  bool _measuring = false;

  /// 当前视图的行高已经用真实渲染量过。
  bool _measured = false;

  /// 当前列表顶端所在分组，驱动索引条高亮。
  String? _activeBucket;
  List<String> _bucketOrder = const [];
  Map<String, double> _bucketOffsets = const {};

  /// 索引条按住的大字母提示：先停留一会儿再淡出。
  String? _bubbleLabel;
  bool _bubbleVisible = false;
  Timer? _bubbleStay;
  Timer? _bubbleClear;

  /// 歌曲列表的分组 / 索引阈值；分组视图按「有多少组」算，阈值低一些。
  static const int _indexThreshold = 30;
  static const int _groupIndexThreshold = 8;

  MusicLibraryController get controller => widget.controller;

  /// 艺术家 / 专辑视图选中的来源文件夹；`null` = 全部音乐（歌曲列表不用它）。
  String? get _viewFolder => switch (_view) {
    _LocalView.artists => controller.artistFolder,
    _LocalView.albums => controller.albumFolder,
    _LocalView.songs => null,
  };

  /// 当前视图要扫的那一路：选了文件夹就是文件夹那一路，否则全部音乐。
  MusicLibraryMode get _source => switch (_view) {
    _LocalView.songs => controller.mode,
    _LocalView.artists || _LocalView.albums =>
      _viewFolder == null ? MusicLibraryMode.all : MusicLibraryMode.folders,
  };

  List<LocalMusicItem> get _sourceItems {
    if (_view == _LocalView.songs) return controller.items;
    final folder = _viewFolder;
    return folder == null
        ? controller.itemsFor(MusicLibraryMode.all)
        : controller.itemsInFolder(folder);
  }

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
        await _ensureSource(MusicLibraryMode.all);
      }
      return;
    }
    await _ensureSource(MusicLibraryMode.folders);
  }

  /// 某个来源还没准备好数据就扫一次（艺术家 / 专辑各记来源，不能只靠 mode）。
  Future<void> _ensureSource(MusicLibraryMode source) async {
    if (!controller.supported) return;
    if (source == MusicLibraryMode.all) {
      await controller.refreshPermission();
      if (!mounted) return;
      if (controller.permission == MusicLibraryPermission.denied) {
        if (!controller.askedAudioPermission) {
          await controller.requestPermission();
        }
        return;
      }
    }
    if (_ensuredSources.contains(source)) return;
    _ensuredSources.add(source);
    await controller.refreshSource(source);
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

  Future<void> _selectView(int index) async {
    final view = switch (index) {
      0 || 1 => _LocalView.songs,
      2 => _LocalView.artists,
      _ => _LocalView.albums,
    };
    if (view == _view && index < 2) {
      await _changeMode(index);
      return;
    }
    _dismissBubble();
    setState(() {
      _view = view;
      _rowExtent = null;
      _measured = false;
    });
    if (view == _LocalView.songs) {
      await _changeMode(index);
      return;
    }
    await _ensureSource(_source);
  }

  /// 打开来源列表：全部音乐 + 每个已添加文件夹（有缓存时带首数）。
  Future<void> _openViewSource() async {
    final artist = _view == _LocalView.artists;
    final current = _viewFolder;
    final folders = controller.folders;
    final folderItems = controller.itemsFor(MusicLibraryMode.folders);
    final allItems = controller.itemsFor(MusicLibraryMode.all);
    final picked = await showPixelChoiceDialog<String>(
      context: context,
      title: '浏览来源',
      subtitle: folders.isEmpty ? '还没有添加扫描文件夹。' : null,
      options: [
        PixelChoiceOption(
          value: '',
          title: '全部音乐',
          detail: allItems.isEmpty ? null : '${allItems.length} 首',
          selected: current == null,
        ),
        for (final folder in folders)
          PixelChoiceOption(
            value: folder.uri,
            title: folder.name,
            // 文件夹那一路还没扫过时先不显示首数，避免显示成 0。
            detail: folderItems.isEmpty
                ? null
                : '${controller.countInFolder(folder.uri)} 首',
            selected: current == folder.uri,
          ),
      ],
    );
    if (!mounted || picked == null) return;
    final uri = picked.isEmpty ? null : picked;
    if (uri == current) return;
    await controller.setViewFolder(uri, artist: artist);
    if (!mounted) return;
    setState(() {
      _rowExtent = null;
      _measured = false;
    });
    await _ensureSource(
      uri == null ? MusicLibraryMode.all : MusicLibraryMode.folders,
    );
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

  List<LocalMusicItem> _visibleSongs() => visibleLocalMusicItems(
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

  void _openGroup(LocalMusicGroup group, {required bool album}) {
    Navigator.of(context).push(
      pixelRoute<void>(
        context,
        (_) => LocalMusicGroupPage(
          session: widget.session,
          group: group,
          album: album,
        ),
      ),
    );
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
    final content = ListenableBuilder(
      listenable: Listenable.merge([controller, widget.session]),
      builder: (context, _) {
        if (!controller.supported) {
          if (widget.embedded) {
            return Padding(
              padding: t.metrics.pagePadding,
              child: PixelEmptyState(
                icon: t.icons.music,
                message: '当前平台暂不支持本地音乐扫描。',
              ),
            );
          }
          return PixelPage(
            child: PixelPageList(
              children: [
                const PixelPageHeader(title: '本地音乐', showBack: true),
                SizedBox(height: t.metrics.lg),
                PixelEmptyState(
                  icon: t.icons.music,
                  message: '当前平台暂不支持本地音乐扫描。',
                ),
              ],
            ),
          );
        }
        final count = _viewCount();
        final header = widget.embedded
            ? Padding(
                padding: EdgeInsets.fromLTRB(
                  t.metrics.pagePadding.left,
                  t.metrics.xs,
                  t.metrics.pagePadding.right,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            count == null ? '本地音乐' : _countLine(count),
                            style: t.type.caption.copyWith(
                              color: t.music.muted,
                            ),
                          ),
                        ),
                        PixelIconButton(
                          icon: t.icons.refresh,
                          label: '刷新',
                          flat: true,
                          onTap: () =>
                              unawaited(controller.refreshSource(_source)),
                        ),
                        PixelIconButton(
                          icon: t.icons.more,
                          label: '管理文件夹',
                          flat: true,
                          onTap: () => unawaited(_openFolderManager()),
                        ),
                      ],
                    ),
                    SizedBox(height: t.metrics.md),
                    PixelChipTabs(
                      key: const ValueKey('local-music-views'),
                      options: [
                        (icon: t.icons.music, label: '全部音乐'),
                        (icon: t.icons.folder, label: '指定文件夹'),
                        (icon: t.icons.person, label: '艺术家'),
                        (icon: t.icons.album, label: '专辑'),
                      ],
                      selected: _selectedChip,
                      onChanged: (index) => unawaited(_selectView(index)),
                      contentPadding: EdgeInsets.zero,
                      itemKeys: const [
                        ValueKey('local-music-view-all'),
                        ValueKey('local-music-view-folders'),
                        ValueKey('local-music-view-artists'),
                        ValueKey('local-music-view-albums'),
                      ],
                    ),
                    SizedBox(height: t.metrics.sm),
                    _buildSearchRow(context),
                    _buildSourceRow(context),
                    _buildScanning(t),
                  ],
                ),
              )
            : Padding(
                padding: t.metrics.pagePadding.copyWith(bottom: 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PixelPageHeader(
                      title: '本地音乐',
                      showBack: true,
                      subtitle: count == null ? null : _countLine(count),
                      actions: [
                        PixelHeaderAction(
                          icon: t.icons.refresh,
                          label: '刷新',
                          onTap: () =>
                              unawaited(controller.refreshSource(_source)),
                        ),
                        PixelHeaderAction(
                          icon: t.icons.more,
                          label: '管理文件夹',
                          onTap: () => unawaited(_openFolderManager()),
                        ),
                      ],
                    ),
                    SizedBox(height: t.metrics.md),
                    PixelChipTabs(
                      key: const ValueKey('local-music-views'),
                      options: [
                        (icon: t.icons.music, label: '全部音乐'),
                        (icon: t.icons.folder, label: '指定文件夹'),
                        (icon: t.icons.person, label: '艺术家'),
                        (icon: t.icons.album, label: '专辑'),
                      ],
                      selected: _selectedChip,
                      onChanged: (index) => unawaited(_selectView(index)),
                      contentPadding: EdgeInsets.zero,
                      itemKeys: const [
                        ValueKey('local-music-view-all'),
                        ValueKey('local-music-view-folders'),
                        ValueKey('local-music-view-artists'),
                        ValueKey('local-music-view-albums'),
                      ],
                    ),
                    SizedBox(height: t.metrics.sm),
                    _buildSearchRow(context),
                    _buildSourceRow(context),
                    _buildScanning(t),
                  ],
                ),
              );
        final page = Column(
          children: [
            header,
            Expanded(child: _buildBody(context)),
          ],
        );
        final withBubble = Stack(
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
        if (widget.embedded) return withBubble;
        return PixelPage(child: withBubble);
      },
    );
    return content;
  }

  Widget _buildSearchRow(BuildContext context) {
    final t = context.tokens;
    return Row(
      children: [
        Expanded(
          child: PixelTextField(
            key: const ValueKey('local-music-search'),
            controller: _search,
            hint: _searchHint,
            onChanged: (value) => setState(() => _query = value),
          ),
        ),
        if (_view == _LocalView.songs) ...[
          SizedBox(width: t.metrics.xs),
          PixelIconButton(
            key: const ValueKey('local-music-sort'),
            icon: t.icons.sort,
            label: '排序',
            onTap: () => unawaited(_openSort()),
          ),
        ],
      ],
    );
  }

  Widget _buildSourceRow(BuildContext context) {
    final t = context.tokens;
    if (_view == _LocalView.songs) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: t.metrics.xs),
      child: Row(
        children: [
          Text('来源', style: t.type.caption.copyWith(color: t.music.muted)),
          SizedBox(width: t.metrics.sm),
          Flexible(
            child: PixelChoiceChip(
              key: const ValueKey('local-music-view-source'),
              icon: _viewFolder == null ? t.icons.music : t.icons.folder,
              label: _sourceLabel,
              selected: true,
              trailing: t.icons.expandMore,
              onTap: () => unawaited(_openViewSource()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScanning(ThemeTokens t) {
    if (!controller.scanning) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: t.metrics.xs),
      child: LinearProgressIndicator(
        key: const ValueKey('local-music-scanning'),
        minHeight: t.metrics.border,
        color: t.colors.accent,
        backgroundColor: t.colors.sunk,
      ),
    );
  }

  int get _selectedChip => switch (_view) {
    _LocalView.songs => controller.mode.index,
    _LocalView.artists => 2,
    _LocalView.albums => 3,
  };

  /// 来源标签：文件夹名过长由 chip 自己省略。
  String get _sourceLabel {
    final folder = _viewFolder;
    if (folder == null) return '全部音乐';
    for (final entry in controller.folders) {
      if (entry.uri == folder) return entry.name;
    }
    return '全部音乐';
  }

  String get _searchHint => switch (_view) {
    _LocalView.songs => '搜索本地音乐',
    _LocalView.artists => '搜索艺术家',
    _LocalView.albums => '搜索专辑',
  };

  int? _viewCount() {
    if (_view == _LocalView.songs) {
      final visible = _visibleSongs();
      if (visible.isEmpty && controller.items.isEmpty) return null;
      return visible.length;
    }
    final groups = _groups();
    if (groups.isEmpty && _sourceItems.isEmpty) return null;
    return groups.length;
  }

  String _countLine(int count) => switch (_view) {
    _LocalView.songs => '共 $count 首音频',
    _LocalView.artists => '共 $count 位艺术家',
    _LocalView.albums => '共 $count 张专辑',
  };

  List<LocalMusicGroup> _groups() {
    final items = _sourceItems;
    if (items.isEmpty) return const [];
    return _view == _LocalView.artists
        ? localMusicArtistGroups(items, index: _index, query: _query)
        : localMusicAlbumGroups(items, index: _index, query: _query);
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

  Widget _buildBody(BuildContext context) {
    final t = context.tokens;
    if (_source == MusicLibraryMode.all &&
        controller.permission == MusicLibraryPermission.denied) {
      return _permissionCard(context);
    }
    if (_source == MusicLibraryMode.folders && controller.folders.isEmpty) {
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
        _sourceItems.isEmpty &&
        controller.error == null) {
      return Center(child: CircularProgressIndicator(color: t.colors.accent));
    }
    return switch (_view) {
      _LocalView.songs => _buildSongs(context),
      _LocalView.artists => _buildGroups(context),
      _LocalView.albums => _buildAlbums(context),
    };
  }

  Widget _permissionCard(BuildContext context) {
    final t = context.tokens;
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
                      style: t.type.heading.copyWith(color: t.music.foreground),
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

  // ---------------------------------------------------------------- 歌曲列表

  Widget _buildSongs(BuildContext context) {
    final t = context.tokens;
    final visible = _visibleSongs();
    if (visible.isEmpty) {
      final query = _query.trim();
      return PixelEmptyState(
        icon: t.icons.music,
        motionTarget: controller.error == null
            ? MotionAnchorIds.musicEmptyTarget
            : null,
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
    final rows = _songRows(visible, grouped);
    return _indexedBody(context, rows, grouped: grouped);
  }

  List<_LocalRow> _songRows(List<LocalMusicItem> visible, bool grouped) {
    final rows = <_LocalRow>[];
    if (!grouped) {
      for (var index = 0; index < visible.length; index += 1) {
        rows.add(_LocalRow.track(visible[index], index));
      }
      return rows;
    }
    var index = 0;
    for (final section in groupLocalMusicItems(
      visible,
      sort: _sort,
      index: _index,
    )) {
      rows.add(_LocalRow.header(section.bucket));
      for (final item in section.items) {
        rows.add(_LocalRow.track(item, index));
        index += 1;
      }
    }
    return rows;
  }

  // ------------------------------------------------------------ 艺术家 / 专辑

  Widget _buildGroups(BuildContext context) {
    final t = context.tokens;
    final groups = _groups();
    if (groups.isEmpty) {
      final query = _query.trim();
      return PixelEmptyState(
        icon: t.icons.person,
        motionTarget: controller.error == null
            ? MotionAnchorIds.musicEmptyTarget
            : null,
        message: controller.error != null
            ? controller.error!
            : query.isNotEmpty
            ? '没有找到相关艺术家。'
            : _viewFolder != null
            ? '这个文件夹里没有找到艺术家信息。'
            : '没有找到艺术家信息。',
      );
    }
    final indexed = _query.trim().isEmpty;
    final rows = <_LocalRow>[];
    String? bucket;
    for (final group in groups) {
      if (group.bucket != bucket) {
        bucket = group.bucket;
        rows.add(_LocalRow.header(group.bucket));
      }
      rows.add(_LocalRow.group(group));
    }
    return _indexedBody(
      context,
      rows,
      grouped: indexed && groups.length >= _groupIndexThreshold,
    );
  }

  Widget _buildAlbums(BuildContext context) {
    final t = context.tokens;
    final groups = _groups();
    if (groups.isEmpty) {
      final query = _query.trim();
      return PixelEmptyState(
        icon: t.icons.album,
        motionTarget: controller.error == null
            ? MotionAnchorIds.musicEmptyTarget
            : null,
        message: controller.error != null
            ? controller.error!
            : query.isNotEmpty
            ? '没有找到相关专辑。'
            : _viewFolder != null
            ? '这个文件夹里没有找到专辑信息。'
            : '没有找到专辑信息。',
      );
    }
    final indexed = _query.trim().isEmpty;
    final rows = <_LocalRow>[];
    // 网格里两两一行、整体填满，不为分组留半格；字母靠右侧索引条与居中提示。
    final bucketRows = <String, int>{};
    for (var index = 0; index < groups.length; index += 2) {
      final rowIndex = rows.length;
      final pair = <LocalMusicGroup>[
        groups[index],
        if (index + 1 < groups.length) groups[index + 1],
      ];
      for (final group in pair) {
        bucketRows.putIfAbsent(group.bucket, () => rowIndex);
      }
      rows.add(_LocalRow.albums(pair));
    }
    return _indexedBody(
      context,
      rows,
      grouped: indexed && groups.length >= _groupIndexThreshold,
      bucketRowStarts: bucketRows,
    );
  }

  // ------------------------------------------------------------ 公共列表外壳

  Widget _indexedBody(
    BuildContext context,
    List<_LocalRow> rows, {
    required bool grouped,
    Map<String, int>? bucketRowStarts,
  }) {
    final t = context.tokens;
    _prepareOffsets(rows, t, grouped, bucketRowStarts: bucketRowStarts);
    return Stack(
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
          itemBuilder: (context, index) =>
              _buildRow(context, rows, index, firstTile: grouped ? 1 : 0),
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
    );
  }

  Widget _buildRow(
    BuildContext context,
    List<_LocalRow> rows,
    int index, {
    required int firstTile,
  }) {
    final t = context.tokens;
    final row = rows[index];
    if (row.kind == _RowKind.header) {
      final header = Padding(
        key: ValueKey('local-music-section-${row.label}'),
        padding: EdgeInsets.only(
          left: t.metrics.sm,
          top: index == 0 ? t.metrics.xs : t.metrics.md,
          bottom: t.metrics.xs,
        ),
        child: Text(
          row.label!,
          style: t.type.caption.copyWith(color: t.music.muted),
        ),
      );
      // 测量锚点留在动画子树内部，拿到完整行高而不是收缩中的外层高度。
      final measured = index == 0
          ? KeyedSubtree(key: _firstHeaderKey, child: header)
          : header;
      return PixelListReveal(
        key: _revealKey(row),
        index: index,
        child: measured,
      );
    }
    final Widget content = switch (row.kind) {
      _RowKind.track => _trackTile(row.item!, row.itemIndex),
      _RowKind.group => _groupRow(row.group!),
      _RowKind.albums => _albumRow(row.albums),
      _RowKind.header => const SizedBox.shrink(),
    };
    final measured = index == firstTile
        ? KeyedSubtree(key: _firstTileKey, child: content)
        : content;
    return PixelListReveal(key: _revealKey(row), index: index, child: measured);
  }

  Key _revealKey(_LocalRow row) => switch (row.kind) {
    _RowKind.header => ValueKey(
      'local-music-reveal-${_view.name}-h-${row.label}',
    ),
    _RowKind.track => ValueKey(
      'local-music-reveal-${_view.name}-t-${row.item!.id}',
    ),
    _RowKind.group => ValueKey(
      'local-music-reveal-${_view.name}-g-${row.group!.bucket}-${row.group!.name}-${row.group!.subtitle}',
    ),
    _RowKind.albums => ValueKey(
      'local-music-reveal-${_view.name}-a-${row.albums.map((album) => '${album.bucket}-${album.name}-${album.subtitle}').join('|')}',
    ),
  };

  Widget _trackTile(LocalMusicItem item, int itemIndex) {
    final track = localMusicTrack(item);
    final highlighted =
        widget.session.currentTrack?.progressKey == track.progressKey;
    return MusicTrackTile(
      key: ValueKey('local-music-${localMusicIdentity(item)}'),
      track: track,
      subtitle: localMusicSubtitle(item),
      highlighted: highlighted,
      onTap: () => unawaited(_play(_visibleSongs(), itemIndex)),
      onMore: () => unawaited(_showItemActions(item)),
      moreKey: ValueKey('local-music-more-$itemIndex'),
    );
  }

  Widget _groupRow(LocalMusicGroup group) {
    final t = context.tokens;
    final track = localMusicTrack(group.coverItem);
    return GestureDetector(
      key: ValueKey('local-music-group-${group.name}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _openGroup(group, album: _view == _LocalView.albums),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: t.metrics.sm,
          vertical: t.metrics.sm,
        ),
        child: Row(
          children: [
            MusicArtwork(
              track: track,
              size: t.metrics.historyThumb,
              radius: t.metrics.thumbRadius,
            ),
            SizedBox(width: t.metrics.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    group.name,
                    style: t.type.label.copyWith(color: t.music.foreground),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: t.metrics.xs / 2),
                  Text(
                    group.subtitle,
                    style: t.type.caption.copyWith(color: t.music.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            PixelIcon(
              t.icons.chevronRight,
              size: t.metrics.iconSmall,
              color: t.music.muted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _albumRow(List<LocalMusicGroup> albums) {
    final t = context.tokens;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - t.metrics.md) / 2;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var index = 0; index < 2; index += 1) ...[
              if (index > 0) SizedBox(width: t.metrics.md),
              Expanded(
                child: index < albums.length
                    ? _albumCell(albums[index], width)
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _albumCell(LocalMusicGroup album, double width) {
    final t = context.tokens;
    final track = localMusicTrack(album.coverItem);
    return GestureDetector(
      key: ValueKey('local-music-album-${album.name}-${album.subtitle}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _openGroup(album, album: true),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MusicArtwork(
            track: track,
            size: width,
            radius: t.metrics.thumbRadius,
          ),
          SizedBox(height: t.metrics.xs),
          Text(
            album.name,
            style: t.type.label.copyWith(color: t.music.foreground),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            album.subtitle,
            style: t.type.caption.copyWith(color: t.music.muted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  /// 记录每个分组的滚动位置；分组顺序与索引条一致。
  void _prepareOffsets(
    List<_LocalRow> rows,
    ThemeTokens t,
    bool grouped, {
    Map<String, int>? bucketRowStarts,
  }) {
    _bucketOrder = <String>[];
    _bucketOffsets = <String, double>{};
    if (!grouped) {
      _dismissBubble();
      return;
    }
    final rowExtent = _rowExtent ??= _rowEstimate(t);
    if (bucketRowStarts != null) {
      // 网格没有分组标题：按「该组第一张所在行」算位置。
      for (final entry in bucketRowStarts.entries) {
        _bucketOrder.add(entry.key);
        _bucketOffsets[entry.key] = t.metrics.xs + entry.value * rowExtent;
      }
      _scheduleMeasure();
      return;
    }
    final headerExtent = _headerExtent ??= t.metrics.lg;
    var top = t.metrics.xs;
    for (final row in rows) {
      if (row.kind == _RowKind.header) {
        _bucketOrder.add(row.label!);
        _bucketOffsets[row.label!] = top;
        top += headerExtent;
      } else {
        top += rowExtent;
      }
    }
    _scheduleMeasure();
  }

  /// 首帧前的估算值：实测后会被真实高度替换。
  double _rowEstimate(ThemeTokens t) => switch (_view) {
    _LocalView.songs => t.metrics.historyThumb + t.metrics.sm * 2,
    _LocalView.artists => t.metrics.historyThumb + t.metrics.sm * 2,
    _LocalView.albums => t.metrics.actionButtonHeight * 2,
  };

  /// 首帧之后用真实行高替换估算值，再算一次分组位置。
  void _scheduleMeasure() {
    if (_measuring || _measured) return;
    _measuring = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measuring = false;
      if (!mounted) return;
      var changed = false;
      final tile = _firstTileKey.currentContext?.findRenderObject();
      if (tile is RenderBox && tile.hasSize && tile.size.height > 0) {
        if (_rowExtent != tile.size.height) {
          _rowExtent = tile.size.height;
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
      if (changed) {
        _measured = true;
        setState(() {});
      }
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

enum _RowKind { header, track, group, albums }

/// 列表里的一行：分组标题 / 曲目 / 艺术家 / 专辑行（两两一行）。
class _LocalRow {
  const _LocalRow.header(this.label)
    : kind = _RowKind.header,
      item = null,
      group = null,
      albums = const [],
      itemIndex = 0;
  const _LocalRow.track(LocalMusicItem this.item, this.itemIndex)
    : kind = _RowKind.track,
      label = null,
      group = null,
      albums = const [];
  const _LocalRow.group(this.group)
    : kind = _RowKind.group,
      label = null,
      item = null,
      albums = const [],
      itemIndex = 0;
  const _LocalRow.albums(this.albums)
    : kind = _RowKind.albums,
      label = null,
      item = null,
      group = null,
      itemIndex = 0;

  final _RowKind kind;
  final String? label;
  final LocalMusicItem? item;
  final LocalMusicGroup? group;
  final List<LocalMusicGroup> albums;
  final int itemIndex;
}
