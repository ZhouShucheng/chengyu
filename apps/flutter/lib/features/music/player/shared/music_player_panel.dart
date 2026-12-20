import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/ui.dart';
import '../../session/music_format.dart';
import '../../session/music_session.dart';
import '../../session/music_track.dart';
import 'music_player_style.dart';
import 'music_player_widgets.dart';

enum MusicPlayerPanelKind { queue, more }

/// 底部弹出面板：播放队列与更多（倍速 / 曲目信息 / 关闭播放）。
class MusicPlayerPanelSheet extends StatelessWidget {
  const MusicPlayerPanelSheet({
    super.key,
    required this.panel,
    required this.session,
    required this.palette,
    required this.onClose,
    required this.onClosePlayback,
  });

  final MusicPlayerPanelKind panel;
  final MusicPlaybackSession session;
  final MusicPlayerPalette palette;
  final VoidCallback onClose;
  final VoidCallback onClosePlayback;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final title = switch (panel) {
      MusicPlayerPanelKind.queue => '播放队列',
      MusicPlayerPanelKind.more => '更多',
    };
    return Positioned.fill(
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onClose,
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
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.72,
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
                            onTap: onClose,
                          ),
                        ],
                      ),
                    ),
                    Flexible(child: _buildBody(context)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final t = context.tokens;
    switch (panel) {
      case MusicPlayerPanelKind.queue:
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
      case MusicPlayerPanelKind.more:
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
        final total = session.duration > Duration.zero
            ? session.duration
            : track.duration;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            t.metrics.lg,
            0,
            t.metrics.lg,
            t.metrics.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '播放速度',
                style: t.type.caption.copyWith(color: palette.muted),
              ),
              SizedBox(height: t.metrics.xs),
              for (final speed in musicSpeedPresets)
                MusicPlayerOptionRow(
                  key: ValueKey('music-speed-${formatMusicSpeed(speed)}'),
                  label: formatMusicSpeed(speed),
                  selected: (session.speed - speed).abs() < 0.001,
                  palette: palette,
                  onTap: () {
                    onClose();
                    unawaited(session.setSpeed(speed));
                  },
                ),
              SizedBox(height: t.metrics.md),
              Container(height: t.metrics.border / 2, color: palette.outline),
              SizedBox(height: t.metrics.md),
              Text(
                '曲目信息',
                style: t.type.caption.copyWith(color: palette.muted),
              ),
              SizedBox(height: t.metrics.sm),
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
              SizedBox(height: t.metrics.md),
              Container(height: t.metrics.border / 2, color: palette.outline),
              GestureDetector(
                key: const ValueKey('music-close-playback'),
                behavior: HitTestBehavior.opaque,
                onTap: onClosePlayback,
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
                      Text(
                        '关闭播放',
                        style: t.type.body.copyWith(color: palette.error),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
    }
  }

  Widget _queueRow(BuildContext context, int index, MusicTrack track) {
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
                      onClose();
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
              child: PixelIcon(
                t.icons.check,
                size: t.metrics.iconSmall,
                color: palette.played,
              ),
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
              index: index,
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
