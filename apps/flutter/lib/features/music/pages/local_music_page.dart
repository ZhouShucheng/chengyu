import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_library/music_library.dart';
import '../../../ui/ui.dart';
import '../session/music_library_controller.dart';
import '../session/music_library_store.dart';
import '../session/music_session.dart';
import '../player/music_navigation.dart';
import '../session/music_sources.dart';
import '../widgets/music_track_tile.dart';

enum _LocalSort { name, artist, duration, modified }

extension on _LocalSort {
  String get label => switch (this) {
    _LocalSort.name => '按名称',
    _LocalSort.artist => '按作者',
    _LocalSort.duration => '按时长',
    _LocalSort.modified => '按最近修改',
  };
}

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
  _LocalSort _sort = _LocalSort.name;
  String _query = '';
  bool _bootstrapped = false;

  MusicLibraryController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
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
    _search.dispose();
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
    final picked = await showPixelChoiceDialog<_LocalSort>(
      context: context,
      title: '排序方式',
      options: [
        for (final sort in _LocalSort.values)
          PixelChoiceOption(
            value: sort,
            title: sort.label,
            selected: sort == _sort,
          ),
      ],
    );
    if (picked != null && mounted) setState(() => _sort = picked);
  }

  List<LocalMusicItem> _visibleItems() {
    final query = _query.trim().toLowerCase();
    final list = [
      for (final item in controller.items)
        if (query.isEmpty ||
            item.displayTitle.toLowerCase().contains(query) ||
            (item.displayArtist ?? '').toLowerCase().contains(query) ||
            item.folder.toLowerCase().contains(query))
          item,
    ];
    list.sort((a, b) {
      final result = switch (_sort) {
        _LocalSort.name => a.displayTitle.toLowerCase().compareTo(
          b.displayTitle.toLowerCase(),
        ),
        _LocalSort.artist => localMusicArtist(
          a,
        ).toLowerCase().compareTo(localMusicArtist(b).toLowerCase()),
        _LocalSort.duration => b.duration.compareTo(a.duration),
        _LocalSort.modified => (b.modifiedAt ?? DateTime(0)).compareTo(
          a.modifiedAt ?? DateTime(0),
        ),
      };
      if (result != 0) return result;
      return localMusicIdentity(a).compareTo(localMusicIdentity(b));
    });
    return list;
  }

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
          return Column(
            children: [
              Padding(
                padding: t.metrics.pagePadding.copyWith(bottom: 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PixelPageHeader(
                      title: '本地音乐',
                      showBack: true,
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
        },
      ),
    );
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
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            t.metrics.pagePadding.left,
            t.metrics.md,
            t.metrics.pagePadding.right,
            t.metrics.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '共 ${visible.length} 首音频',
                  style: t.type.caption.copyWith(color: t.music.muted),
                ),
              ),
              PixelButton(
                key: const ValueKey('local-music-play-all'),
                label: '播放全部',
                primary: true,
                compact: true,
                onTap: () => unawaited(_play(visible, 0)),
              ),
            ],
          ),
        ),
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
          child: ListView.builder(
            padding: t.metrics.pagePadding.copyWith(top: t.metrics.xs),
            itemCount: visible.length,
            itemBuilder: (context, index) {
              final item = visible[index];
              final track = localMusicTrack(item);
              final highlighted =
                  widget.session.currentTrack?.progressKey == track.progressKey;
              return MusicTrackTile(
                key: ValueKey('local-music-${localMusicIdentity(item)}'),
                track: track,
                subtitle: localMusicSubtitle(item),
                highlighted: highlighted,
                onTap: () => unawaited(_play(visible, index)),
                onMore: () => unawaited(_showItemActions(item)),
                moreKey: ValueKey('local-music-more-$index'),
              );
            },
          ),
        ),
      ],
    );
  }
}
