import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/ui.dart';
import '../../session/music_format.dart';
import '../../session/music_session.dart';
import '../../session/music_track.dart';
import 'music_player_style.dart';
import 'music_player_widgets.dart';

enum MusicPlayerPanelKind { queue, more }

/// 底部弹出面板：播放队列、更多（经典）与仿汽水音乐的「更多」。
class MusicPlayerPanelSheet extends StatefulWidget {
  const MusicPlayerPanelSheet({
    super.key,
    required this.panel,
    required this.session,
    required this.palette,
    required this.onClose,
    required this.onClosePlayback,
    this.soda = false,
  });

  final MusicPlayerPanelKind panel;
  final MusicPlaybackSession session;
  final MusicPlayerPalette palette;
  final VoidCallback onClose;
  final VoidCallback onClosePlayback;

  /// true 时使用仿汽水音乐的「更多」布局（圆形操作行 + 播放列表卡片）。
  final bool soda;

  @override
  State<MusicPlayerPanelSheet> createState() => _MusicPlayerPanelSheetState();
}

class _MusicPlayerPanelSheetState extends State<MusicPlayerPanelSheet> {
  MusicPlaybackSession get session => widget.session;

  MusicPlayerPalette get palette => widget.palette;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final sodaMore = widget.soda && widget.panel == MusicPlayerPanelKind.more;
    final title = switch (widget.panel) {
      MusicPlayerPanelKind.queue => '播放队列',
      MusicPlayerPanelKind.more => '更多',
    };
    return Positioned.fill(
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onClose,
              child: ColoredBox(color: t.colors.overlay),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Container(
                key: ValueKey(
                  sodaMore ? 'soda-more-sheet' : 'music-more-sheet',
                ),
                constraints: BoxConstraints(
                  maxHeight:
                      MediaQuery.sizeOf(context).height *
                      (sodaMore ? 0.84 : 0.72),
                ),
                decoration: BoxDecoration(
                  color: palette.sheet,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(t.metrics.radiusPanel),
                  ),
                  border: Border(
                    top: BorderSide(
                      color: palette.outline,
                      width: t.metrics.border / 2,
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(height: t.metrics.sm),
                    Container(
                      width: t.metrics.buttonHeight,
                      height: t.metrics.xs / 2,
                      decoration: BoxDecoration(
                        color: palette.track,
                        borderRadius: t.metrics.chipRadius,
                      ),
                    ),
                    if (!sodaMore)
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          t.metrics.lg,
                          t.metrics.sm,
                          t.metrics.sm,
                          t.metrics.xs,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                style: t.type.label.copyWith(
                                  color: palette.foreground,
                                ),
                              ),
                            ),
                            MusicPlayerCircleButton(
                              key: const ValueKey('music-panel-close'),
                              icon: t.icons.close,
                              label: '关闭面板',
                              small: true,
                              palette: palette,
                              onTap: widget.onClose,
                            ),
                          ],
                        ),
                      ),
                    Flexible(
                      child: widget.panel == MusicPlayerPanelKind.queue
                          ? _buildClassicQueue(context)
                          : sodaMore
                          ? _buildSodaMore(context)
                          : _buildClassicMore(context),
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

  Widget _buildClassicQueue(BuildContext context) {
    final t = context.tokens;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.45,
      child: ReorderableListView.builder(
        padding: EdgeInsets.fromLTRB(
          t.metrics.sm,
          0,
          t.metrics.sm,
          t.metrics.lg,
        ),
        buildDefaultDragHandles: false,
        itemCount: session.queue.length,
        onReorderItem: session.reorderUpcoming,
        itemBuilder: (context, index) =>
            _queueRow(context, index, session.queue[index]),
      ),
    );
  }

  Widget _buildClassicMore(BuildContext context) {
    final t = context.tokens;
    final track = session.currentTrack;
    if (track == null) {
      return Padding(
        padding: EdgeInsets.all(t.metrics.lg),
        child: Text(
          '没有可播放的音频。',
          style: t.type.caption.copyWith(color: palette.muted),
        ),
      );
    }
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(t.metrics.lg, 0, t.metrics.lg, t.metrics.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CollapsibleSection(
            headerKey: const ValueKey('music-more-speed'),
            title: '播放速度',
            palette: palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final speed in musicSpeedPresets)
                  MusicPlayerOptionRow(
                    key: ValueKey('music-speed-${formatMusicSpeed(speed)}'),
                    label: formatMusicSpeed(speed),
                    selected: (session.speed - speed).abs() < 0.001,
                    palette: palette,
                    onTap: () {
                      widget.onClose();
                      unawaited(session.setSpeed(speed));
                    },
                  ),
              ],
            ),
          ),
          SizedBox(height: t.metrics.xs),
          Container(height: t.metrics.border / 2, color: palette.outline),
          _CollapsibleSection(
            headerKey: const ValueKey('music-more-info'),
            title: '曲目信息',
            palette: palette,
            child: _trackInfoRows(track),
          ),
          SizedBox(height: t.metrics.sm),
          Container(height: t.metrics.border / 2, color: palette.outline),
          _closePlaybackRow(context),
        ],
      ),
    );
  }

  Widget _trackInfoRows(MusicTrack track) {
    final t = context.tokens;
    final total = session.duration > Duration.zero
        ? session.duration
        : track.duration;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MusicPlayerInfoRow(
          label: '标题',
          value: track.displayTitle,
          palette: palette,
        ),
        MusicPlayerInfoRow(
          label: '作者',
          value: track.displayArtist,
          palette: palette,
        ),
        if (track.displaySource.isNotEmpty)
          MusicPlayerInfoRow(
            label: '平台',
            value: track.displaySource,
            palette: palette,
          ),
        MusicPlayerInfoRow(
          label: '文件名',
          value: track.displayFileName,
          palette: palette,
        ),
        if (total != null && total > Duration.zero)
          MusicPlayerInfoRow(
            label: '时长',
            value: formatMusicClock(total),
            palette: palette,
          ),
        SizedBox(height: t.metrics.xs),
      ],
    );
  }

  Widget _closePlaybackRow(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      key: const ValueKey('music-close-playback'),
      behavior: HitTestBehavior.opaque,
      onTap: widget.onClosePlayback,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.md),
        child: Row(
          children: [
            PixelIcon(
              t.icons.close,
              size: t.metrics.icon,
              color: palette.error,
            ),
            SizedBox(width: t.metrics.sm),
            Text('关闭播放', style: t.type.body.copyWith(color: palette.error)),
          ],
        ),
      ),
    );
  }

  Widget _buildSodaMore(BuildContext context) {
    final t = context.tokens;
    final track = session.currentTrack;
    if (track == null) {
      return Padding(
        padding: EdgeInsets.all(t.metrics.lg),
        child: Text(
          '没有可播放的音频。',
          style: t.type.caption.copyWith(color: palette.muted),
        ),
      );
    }
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        t.metrics.md,
        t.metrics.sm,
        t.metrics.md,
        t.metrics.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sodaActionRow(context),
          SizedBox(height: t.metrics.md),
          _SodaPlaylistCard(
            session: session,
            palette: palette,
            onClose: widget.onClose,
            rowBuilder: (context, actualIndex, localIndex, track) =>
                _queueRow(context, actualIndex, track, dragIndex: localIndex),
          ),
          SizedBox(height: t.metrics.sm),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: t.metrics.xs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _CollapsibleSection(
                  headerKey: const ValueKey('music-more-speed'),
                  title: '播放速度',
                  palette: palette,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final speed in musicSpeedPresets)
                        MusicPlayerOptionRow(
                          key: ValueKey(
                            'music-speed-${formatMusicSpeed(speed)}',
                          ),
                          label: formatMusicSpeed(speed),
                          selected: (session.speed - speed).abs() < 0.001,
                          palette: palette,
                          onTap: () {
                            widget.onClose();
                            unawaited(session.setSpeed(speed));
                          },
                        ),
                    ],
                  ),
                ),
                Container(height: t.metrics.border / 2, color: palette.outline),
                _CollapsibleSection(
                  headerKey: const ValueKey('music-more-info'),
                  title: '曲目信息',
                  palette: palette,
                  child: _trackInfoRows(track),
                ),
                Container(height: t.metrics.border / 2, color: palette.outline),
                _closePlaybackRow(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sodaActionRow(BuildContext context) {
    final t = context.tokens;
    final mode = session.playMode;
    final modeIcon = switch (mode) {
      MusicPlayMode.sequential ||
      MusicPlayMode.repeatAll => t.icons.repeatRounded,
      MusicPlayMode.repeatOne => t.icons.repeatOneRounded,
      MusicPlayMode.shuffle => t.icons.shuffleRounded,
    };
    void placeholder() => showPixelToast(context, '暂未支持');
    final actions = <(Key, ThemeIcon, String, VoidCallback)>[
      (const ValueKey('soda-more-add'), t.icons.add, '加歌单', placeholder),
      (
        const ValueKey('soda-more-playmode'),
        modeIcon,
        mode.label,
        session.cyclePlayMode,
      ),
      (
        const ValueKey('soda-more-timer'),
        t.icons.schedule,
        '定时关闭',
        placeholder,
      ),
      (
        const ValueKey('soda-more-download'),
        t.icons.download,
        '下载',
        placeholder,
      ),
      (
        const ValueKey('soda-more-dislike'),
        t.icons.thumbDown,
        '少推荐',
        placeholder,
      ),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.symmetric(horizontal: t.metrics.xs),
      child: Row(
        children: [
          for (final action in actions) ...[
            _SodaRoundAction(
              key: action.$1,
              icon: action.$2,
              label: action.$3,
              palette: palette,
              onTap: action.$4,
            ),
            if (action != actions.last) SizedBox(width: t.metrics.sm),
          ],
        ],
      ),
    );
  }

  Widget _queueRow(
    BuildContext context,
    int index,
    MusicTrack track, {
    int? dragIndex,
  }) {
    final t = context.tokens;
    final current = index == session.index;
    final upcoming = index > session.index;
    return Container(
      key: ValueKey('music-queue-${track.progressKey}'),
      decoration: BoxDecoration(
        color: current ? palette.surfaceAlt : Colors.transparent,
        borderRadius: t.metrics.buttonRadius,
        border: Border(
          bottom: BorderSide(
            color: palette.outline,
            width: t.metrics.border / 2,
          ),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: t.metrics.lg,
            child: Text(
              '${index + 1}',
              style: t.type.caption.copyWith(color: palette.muted),
              textAlign: TextAlign.center,
            ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: current
                  ? null
                  : () {
                      widget.onClose();
                      unawaited(session.jumpTo(index));
                    },
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: t.metrics.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      track.displayTitle,
                      style: t.type.body.copyWith(
                        color: current ? palette.played : palette.foreground,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: t.metrics.xs / 2),
                    Text(
                      track.secondaryLine,
                      style: t.type.caption.copyWith(color: palette.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (current)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: t.metrics.sm),
              child: _PlayingBars(palette: palette),
            ),
          if (upcoming) ...[
            MusicPlayerCircleButton(
              key: ValueKey('music-queue-more-$index'),
              icon: t.icons.moreHorizontal,
              label: '队列操作',
              small: true,
              palette: palette,
              onTap: () => unawaited(_showQueueActions(context, index, track)),
            ),
            ReorderableDragStartListener(
              index: dragIndex ?? index,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: t.metrics.xs),
                child: PixelIcon(
                  t.icons.dragHandle,
                  size: t.metrics.iconSmall + 2,
                  color: palette.muted,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showQueueActions(
    BuildContext context,
    int index,
    MusicTrack track,
  ) async {
    final t = context.tokens;
    final picked = await showPixelActionSheet<String>(
      context: context,
      title: track.displayTitle,
      actions: [
        PixelSheetAction(icon: t.icons.playlist, label: '下一首播放', value: 'next'),
        PixelSheetAction(
          icon: t.icons.delete,
          label: '移除',
          value: 'remove',
          danger: true,
        ),
      ],
    );
    if (picked == null) return;
    if (picked == 'next') {
      unawaited(session.playNext(track));
    } else if (picked == 'remove') {
      session.removeAt(index);
    }
  }
}

/// 默认收起的折叠区块：只显示标题，点击展开详细内容，再点收起。
class _CollapsibleSection extends StatefulWidget {
  const _CollapsibleSection({
    required this.headerKey,
    required this.title,
    required this.palette,
    required this.child,
  });

  final Key headerKey;
  final String title;
  final MusicPlayerPalette palette;
  final Widget child;

  @override
  State<_CollapsibleSection> createState() => _CollapsibleSectionState();
}

class _CollapsibleSectionState extends State<_CollapsibleSection> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final palette = widget.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          key: widget.headerKey,
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: t.metrics.sm),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: t.type.body.copyWith(color: palette.foreground),
                  ),
                ),
                AnimatedRotation(
                  turns: _expanded ? 0.5 : 0,
                  duration: t.motion.fast,
                  child: PixelIcon(
                    t.icons.expandMore,
                    size: t.metrics.icon,
                    color: palette.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_expanded)
          Padding(
            padding: EdgeInsets.only(bottom: t.metrics.xs),
            child: widget.child,
          ),
      ],
    );
  }
}

class _SodaRoundAction extends StatelessWidget {
  const _SodaRoundAction({
    super.key,
    required this.icon,
    required this.label,
    required this.palette,
    required this.onTap,
  });

  final ThemeIcon icon;
  final String label;
  final MusicPlayerPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final side = t.metrics.buttonHeight + t.metrics.xs;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: t.metrics.actionButtonHeight + t.metrics.sm,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: side,
                height: side,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette.surface,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: palette.outline,
                    width: t.metrics.border / 2,
                  ),
                ),
                child: PixelIcon(
                  icon,
                  size: t.metrics.icon + t.metrics.xs,
                  color: palette.foreground,
                ),
              ),
              SizedBox(height: t.metrics.xs),
              Text(
                label,
                style: t.type.caption.copyWith(color: palette.muted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlayingBars extends StatelessWidget {
  const _PlayingBars({required this.palette});

  final MusicPlayerPalette palette;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final barWidth = t.metrics.xs / 2 + 1;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final factor in const [0.55, 1.0, 0.7]) ...[
          Container(
            width: barWidth,
            height: t.metrics.icon * factor,
            decoration: BoxDecoration(
              color: palette.played,
              borderRadius: t.metrics.chipRadius,
            ),
          ),
          if (factor != 0.7) SizedBox(width: t.metrics.xs / 2),
        ],
      ],
    );
  }
}

class _SodaPlaylistCard extends StatefulWidget {
  const _SodaPlaylistCard({
    required this.session,
    required this.palette,
    required this.onClose,
    required this.rowBuilder,
  });

  final MusicPlaybackSession session;
  final MusicPlayerPalette palette;
  final VoidCallback onClose;
  final Widget Function(BuildContext, int, int, MusicTrack) rowBuilder;

  @override
  State<_SodaPlaylistCard> createState() => _SodaPlaylistCardState();
}

class _SodaPlaylistCardState extends State<_SodaPlaylistCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final palette = widget.palette;
    final session = widget.session;
    final queue = session.queue;
    if (queue.isEmpty) return const SizedBox.shrink();
    final collapsedCount = 4;
    final canExpand = queue.length > collapsedCount;
    final start = !_expanded && queue.length > collapsedCount
        ? (session.index < collapsedCount
              ? 0
              : (session.index - 1).clamp(0, queue.length - collapsedCount))
        : 0;
    final count = _expanded
        ? queue.length
        : queue.length.clamp(0, collapsedCount);
    final mode = session.playMode;
    final modeIcon = switch (mode) {
      MusicPlayMode.sequential ||
      MusicPlayMode.repeatAll => t.icons.repeatRounded,
      MusicPlayMode.repeatOne => t.icons.repeatOneRounded,
      MusicPlayMode.shuffle => t.icons.shuffleRounded,
    };
    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: t.metrics.panelRadius,
        border: Border.all(color: palette.outline, width: t.metrics.border / 2),
      ),
      padding: EdgeInsets.fromLTRB(
        t.metrics.md,
        t.metrics.sm,
        t.metrics.xs,
        t.metrics.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '播放列表',
                  style: t.type.label.copyWith(color: palette.foreground),
                ),
              ),
              GestureDetector(
                key: const ValueKey('soda-playlist-mode'),
                behavior: HitTestBehavior.opaque,
                onTap: session.cyclePlayMode,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: t.metrics.sm,
                    vertical: t.metrics.xs / 2,
                  ),
                  decoration: BoxDecoration(
                    color: palette.surfaceAlt,
                    borderRadius: t.metrics.chipRadius,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PixelIcon(
                        modeIcon,
                        size: t.metrics.iconSmall,
                        color: palette.foreground,
                      ),
                      SizedBox(width: t.metrics.xs / 2),
                      Text(
                        mode.label,
                        style: t.type.caption.copyWith(
                          color: palette.foreground,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(width: t.metrics.xs),
            ],
          ),
          SizedBox(height: t.metrics.xs),
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: count,
            onReorderItem: (oldIndex, newIndex) {
              session.reorderUpcoming(start + oldIndex, start + newIndex);
            },
            itemBuilder: (context, localIndex) {
              final actualIndex = start + localIndex;
              return widget.rowBuilder(
                context,
                actualIndex,
                localIndex,
                queue[actualIndex],
              );
            },
          ),
          if (canExpand) ...[
            SizedBox(height: t.metrics.xs),
            GestureDetector(
              key: const ValueKey('soda-playlist-expand'),
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: t.metrics.sm),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _expanded ? '收起' : '查看更多',
                      style: t.type.caption.copyWith(color: palette.muted),
                    ),
                    SizedBox(width: t.metrics.xs / 2),
                    AnimatedRotation(
                      turns: _expanded ? 0.5 : 0,
                      duration: t.motion.fast,
                      child: PixelIcon(
                        t.icons.expandMore,
                        size: t.metrics.iconSmall,
                        color: palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
