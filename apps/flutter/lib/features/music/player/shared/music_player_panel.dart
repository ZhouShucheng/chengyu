import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/ui.dart';
import '../../session/music_format.dart';
import '../../session/music_session.dart';
import '../../session/music_track.dart';
import '../../session/soda_account_library_controller.dart';
import '../../widgets/music_playlist_dialogs.dart';
import '../../widgets/soda_account_dialogs.dart';
import 'music_player_style.dart';
import 'music_player_widgets.dart';

enum MusicPlayerPanelKind { queue, more, speed, info }

/// 推荐流只有两态：顺序播放与单曲循环。
MusicPlayMode _feedPlayMode(MusicPlaybackSession session) =>
    session.repeatMode == MusicRepeatMode.one
    ? MusicPlayMode.repeatOne
    : MusicPlayMode.sequential;

/// 底部弹出面板：播放队列、更多（经典）与仿汽水音乐的「更多」。
class MusicPlayerPanelSheet extends StatefulWidget {
  const MusicPlayerPanelSheet({
    super.key,
    required this.panel,
    required this.session,
    required this.palette,
    required this.onClose,
    required this.onSwitchPanel,
    required this.onClosePlayback,
    this.soda = false,
    this.onOpenSourcePicker,
    this.sodaLibrary,
  });

  final MusicPlayerPanelKind panel;
  final MusicPlaybackSession session;
  final MusicPlayerPalette palette;
  final VoidCallback onClose;

  /// 在同一个底部弹窗宿主内切换到另一个面板（例如更多 → 播放速度）。
  final ValueChanged<MusicPlayerPanelKind> onSwitchPanel;
  final VoidCallback onClosePlayback;

  /// true 时使用仿汽水音乐的「更多」布局（圆形操作行 + 播放列表卡片）。
  final bool soda;

  /// 仿汽水「更多」面板第一位的「推荐源」按钮回调；为空时不显示该按钮。
  final VoidCallback? onOpenSourcePicker;

  /// 汽水账号库控制器：汽水推荐曲目的「加歌单」同步到官方账号。
  final SodaAccountLibraryController? sodaLibrary;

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
    final showHeader =
        widget.panel == MusicPlayerPanelKind.queue ||
        (widget.panel == MusicPlayerPanelKind.more && !widget.soda);
    final title = switch (widget.panel) {
      MusicPlayerPanelKind.queue => '播放队列',
      MusicPlayerPanelKind.more => '更多',
      MusicPlayerPanelKind.speed => '播放速度',
      MusicPlayerPanelKind.info => '曲目信息',
    };
    final sheetKey = switch (widget.panel) {
      MusicPlayerPanelKind.speed => 'soda-speed-sheet',
      MusicPlayerPanelKind.info => 'soda-info-sheet',
      MusicPlayerPanelKind.more =>
        sodaMore ? 'soda-more-sheet' : 'music-more-sheet',
      MusicPlayerPanelKind.queue => 'music-more-sheet',
    };
    final maxHeightFactor = switch (widget.panel) {
      MusicPlayerPanelKind.more => sodaMore ? 0.84 : 0.72,
      MusicPlayerPanelKind.speed => 0.62,
      MusicPlayerPanelKind.info => 0.72,
      MusicPlayerPanelKind.queue => 0.72,
    };
    return SizedBox.expand(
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
                key: ValueKey(sheetKey),
                constraints: BoxConstraints(
                  maxHeight:
                      MediaQuery.sizeOf(context).height * maxHeightFactor,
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
                    if (showHeader)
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
                      child: switch (widget.panel) {
                        MusicPlayerPanelKind.queue => _buildClassicQueue(
                          context,
                        ),
                        MusicPlayerPanelKind.more =>
                          widget.soda
                              ? _buildSodaMore(context)
                              : _buildClassicMore(context),
                        MusicPlayerPanelKind.speed => _buildSodaSpeed(context),
                        MusicPlayerPanelKind.info => _buildSodaInfo(context),
                      },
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
    final feedWindow = session.isFeedQueue;
    final queue = feedWindow ? session.activeQueue : session.queue;
    final baseIndex = feedWindow ? session.activeQueueStart : 0;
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
        itemCount: queue.length,
        onReorderItem: (oldIndex, newIndex) =>
            session.reorderUpcoming(baseIndex + oldIndex, baseIndex + newIndex),
        itemBuilder: (context, index) =>
            _queueRow(context, baseIndex + index, queue[index]),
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
    final remote = track.remote;
    final album = remote?.album?.trim() ?? '';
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
        if (remote != null && album.isNotEmpty)
          MusicPlayerInfoRow(label: '专辑', value: album, palette: palette),
        if (track.displaySource.isNotEmpty)
          MusicPlayerInfoRow(
            label: '平台',
            value: track.remote?.preview == true
                ? '${track.displaySource} · 试听'
                : track.displaySource,
            palette: palette,
          ),
        if (remote == null)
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
                _SodaLinkRow(
                  key: const ValueKey('soda-more-speed'),
                  title: '播放速度',
                  value: formatMusicSpeed(session.speed),
                  palette: palette,
                  onTap: () => widget.onSwitchPanel(MusicPlayerPanelKind.speed),
                ),
                Container(height: t.metrics.border / 2, color: palette.outline),
                _SodaLinkRow(
                  key: const ValueKey('soda-more-info'),
                  title: '曲目信息',
                  palette: palette,
                  onTap: () => widget.onSwitchPanel(MusicPlayerPanelKind.info),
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

  Widget _buildSodaSpeed(BuildContext context) {
    final t = context.tokens;
    final speed = session.speed;
    final appliesToAll = session.speedAppliesToAll;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        t.metrics.lg,
        t.metrics.md,
        t.metrics.lg,
        t.metrics.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '倍速播放 ${formatMusicSpeed(speed)}',
            key: const ValueKey('soda-speed-title'),
            textAlign: TextAlign.center,
            style: t.type.heading.copyWith(color: palette.foreground),
          ),
          SizedBox(height: t.metrics.xl),
          MusicSpeedSlider(
            key: const ValueKey('soda-speed-slider'),
            value: speed,
            palette: palette,
            onChanged: (value) => unawaited(
              session.setSpeed(
                quantizeMusicSpeed(value),
                applyToAll: appliesToAll,
                persist: false,
              ),
            ),
            onChangeEnd: () => unawaited(
              session.setSpeed(
                session.speed,
                applyToAll: session.speedAppliesToAll,
              ),
            ),
          ),
          SizedBox(height: t.metrics.sm),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: t.metrics.xs),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final label in const ['0.5x', '1.0x', '1.5x', '2.0x'])
                  Text(
                    label,
                    style: t.type.caption.copyWith(color: palette.muted),
                  ),
              ],
            ),
          ),
          SizedBox(height: t.metrics.xl),
          _SodaApplyAllRow(
            checked: appliesToAll,
            palette: palette,
            onTap: () => unawaited(
              session.setSpeed(session.speed, applyToAll: !appliesToAll),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSodaInfo(BuildContext context) {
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
        t.metrics.lg,
        t.metrics.md,
        t.metrics.lg,
        t.metrics.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '曲目信息',
            textAlign: TextAlign.center,
            style: t.type.heading.copyWith(color: palette.foreground),
          ),
          SizedBox(height: t.metrics.md),
          _trackInfoRows(track),
        ],
      ),
    );
  }

  Future<void> _toggleDislike(BuildContext context, MusicTrack track) async {
    final next = !session.taste.isDisliked(track.progressKey);
    await session.taste.toggleDisliked(track);
    if (context.mounted) showPixelToast(context, next ? '已减少推荐' : '已恢复推荐');
  }

  Widget _sodaActionRow(BuildContext context) {
    final t = context.tokens;
    final feed = session.isFeedQueue || session.isRecommendationQueue;
    final track = session.currentTrack;
    final localTrack = track != null && !track.isRemote ? track : null;
    final mode = feed ? _feedPlayMode(session) : session.playMode;
    final modeIcon = switch (mode) {
      MusicPlayMode.sequential ||
      MusicPlayMode.repeatAll => t.icons.repeatRounded,
      MusicPlayMode.repeatOne => t.icons.repeatOneRounded,
      MusicPlayMode.shuffle => t.icons.shuffleRounded,
    };
    void placeholder() => showPixelToast(context, '暂未支持');
    final actions = <(Key, ThemeIcon, String, VoidCallback)>[
      if (widget.onOpenSourcePicker != null)
        (
          const ValueKey('soda-more-source'),
          t.icons.flame,
          '推荐源',
          widget.onOpenSourcePicker!,
        ),
      (
        const ValueKey('soda-more-add'),
        t.icons.add,
        '加歌单',
        localTrack != null
            ? () => unawaited(
                showAddToPlaylistSheet(context, session, localTrack),
              )
            : track != null &&
                  track.remote?.sourceId == 'soda' &&
                  widget.sodaLibrary != null
            ? () => unawaited(
                showSodaAddToPlaylistSheet(context, widget.sodaLibrary!, track),
              )
            : placeholder,
      ),
      (
        const ValueKey('soda-more-playmode'),
        modeIcon,
        mode.label,
        feed ? session.cycleFeedPlayMode : session.cyclePlayMode,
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
        localTrack == null
            ? placeholder
            : () => unawaited(_toggleDislike(context, localTrack)),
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
    final entryKey = session.queueEntryKeyAt(index);
    final feedRow = session.isFeedQueue;
    final displayNumber = session.isFeedQueue
        ? index - session.activeQueueStart + 1
        : index + 1;
    return Container(
      key: ValueKey('music-queue-$entryKey'),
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
          // 推荐流播放列表不显示序号；经典队列保留序号。
          if (!feedRow)
            SizedBox(
              width: t.metrics.lg,
              child: Text(
                '$displayNumber',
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
                    if (!feedRow) SizedBox(height: t.metrics.xs / 2),
                    Text(
                      // 推荐流第二行只显示「作者 · 专辑」，不显示推荐来源；
                      // 用紧凑的 L5 变体并去掉固定间隔，避免两行被行高撑开。
                      feedRow ? track.artistAlbumLine : track.secondaryLine,
                      style: feedRow
                          ? t.type.micro.copyWith(color: palette.muted)
                          : t.type.caption.copyWith(color: palette.muted),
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

class _SodaLinkRow extends StatelessWidget {
  const _SodaLinkRow({
    super.key,
    required this.title,
    this.value,
    required this.palette,
    required this.onTap,
  });

  final String title;
  final String? value;
  final MusicPlayerPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.sm),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: t.type.body.copyWith(color: palette.foreground),
              ),
            ),
            if (value != null) ...[
              Text(
                value!,
                style: t.type.caption.copyWith(color: palette.muted),
              ),
              SizedBox(width: t.metrics.xs),
            ],
            PixelIcon(
              t.icons.chevronRight,
              size: t.metrics.iconSmall,
              color: palette.muted,
            ),
          ],
        ),
      ),
    );
  }
}

class _SodaApplyAllRow extends StatelessWidget {
  const _SodaApplyAllRow({
    required this.checked,
    required this.palette,
    required this.onTap,
  });

  final bool checked;
  final MusicPlayerPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      key: const ValueKey('soda-speed-all'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.sm),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            PixelIcon(
              checked ? t.icons.radioOn : t.icons.radioOff,
              size: t.metrics.icon + t.metrics.xs,
              color: checked ? palette.played : palette.muted,
            ),
            SizedBox(width: t.metrics.sm),
            Text(
              '应用到全部音乐',
              style: t.type.body.copyWith(
                color: checked ? palette.foreground : palette.muted,
              ),
            ),
          ],
        ),
      ),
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
    final feedWindow = session.isFeedQueue;
    final queue = feedWindow ? session.activeQueue : session.queue;
    if (queue.isEmpty) return const SizedBox.shrink();
    final baseIndex = feedWindow ? session.activeQueueStart : 0;
    final currentInQueue = feedWindow ? 0 : session.index;
    final collapsedCount = 4;
    final canExpand = queue.length > collapsedCount;
    final start = !_expanded && queue.length > collapsedCount
        ? (currentInQueue < collapsedCount
              ? 0
              : (currentInQueue - 1).clamp(0, queue.length - collapsedCount))
        : 0;
    final count = _expanded
        ? queue.length
        : queue.length.clamp(0, collapsedCount);
    final feed = session.isFeedQueue || session.isRecommendationQueue;
    final mode = feed ? _feedPlayMode(session) : session.playMode;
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
                onTap: feed ? session.cycleFeedPlayMode : session.cyclePlayMode,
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
              session.reorderUpcoming(
                baseIndex + start + oldIndex,
                baseIndex + start + newIndex,
              );
            },
            itemBuilder: (context, localIndex) {
              final activeIndex = start + localIndex;
              final actualIndex = baseIndex + activeIndex;
              return widget.rowBuilder(
                context,
                actualIndex,
                localIndex,
                queue[activeIndex],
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
