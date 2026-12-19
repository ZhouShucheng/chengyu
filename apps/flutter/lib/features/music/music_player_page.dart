import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'music_artwork.dart';
import 'music_format.dart';
import 'music_session.dart';
import 'music_track.dart';

enum _MusicPanel { speed, queue, more }

/// 公共沉浸式音乐播放器：全屏播放页，只依赖全局会话，不接触下载历史或曲库。
class MusicPlayerPage extends StatefulWidget {
  const MusicPlayerPage({super.key, required this.session});

  final MusicPlaybackSession session;

  @override
  State<MusicPlayerPage> createState() => _MusicPlayerPageState();
}

class _MusicPlayerPageState extends State<MusicPlayerPage> {
  MusicPlaybackSession get session => widget.session;

  _MusicPanel? _panel;
  double? _dragFraction;
  double _stageDragOffset = 0;

  @override
  void initState() {
    super.initState();
    session.addListener(_onSessionChanged);
    unawaited(_enterStage());
  }

  @override
  void dispose() {
    session.removeListener(_onSessionChanged);
    unawaited(_restoreSystem());
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MusicPlayerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      oldWidget.session.removeListener(_onSessionChanged);
      widget.session.addListener(_onSessionChanged);
    }
  }

  void _onSessionChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _enterStage() async {
    try {
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]);
    } catch (_) {
      // 桌面 / 测试环境不支持方向锁定
    }
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } catch (_) {
      // 不支持沉浸式时保持系统栏
    }
  }

  Future<void> _restoreSystem() async {
    try {
      await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[]);
    } catch (_) {
      // 忽略
    }
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } catch (_) {
      // 忽略
    }
  }

  void _openPanel(_MusicPanel panel) {
    setState(() => _panel = panel);
  }

  void _closePanel() {
    setState(() => _panel = null);
  }

  Future<void> _seekToFraction(double fraction) async {
    final total = session.duration;
    if (total <= Duration.zero) {
      if (mounted) setState(() => _dragFraction = null);
      return;
    }
    final target = Duration(
      milliseconds: (total.inMilliseconds * fraction.clamp(0.0, 1.0)).round(),
    );
    await session.seek(target);
    if (mounted) setState(() => _dragFraction = null);
  }

  void _onProgressChanged(double value) {
    setState(() => _dragFraction = value.clamp(0.0, 1.0));
  }

  void _onProgressEnd() {
    final fraction = _dragFraction;
    if (fraction == null) return;
    unawaited(_seekToFraction(fraction));
  }

  Future<void> _skipPrevious() async {
    await session.skipPrevious();
  }

  Future<void> _skipNext() async {
    await session.skipNext();
  }

  Future<void> _closePlayback() async {
    await session.close();
    if (!mounted) return;
    Navigator.of(context).maybePop();
  }

  void _onStageDragStart(DragStartDetails details) {
    _stageDragOffset = 0;
  }

  void _onStageDragUpdate(DragUpdateDetails details) {
    if (details.delta.dy > 0) {
      _stageDragOffset += details.delta.dy;
    } else {
      _stageDragOffset = 0;
    }
  }

  void _onStageDragEnd(DragEndDetails details) {
    final threshold = context.tokens.metrics.buttonHeight * 1.5;
    final dismiss = _stageDragOffset >= threshold;
    _stageDragOffset = 0;
    if (dismiss) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final track = session.currentTrack;
    return PopScope<Object?>(
      canPop: _panel == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_panel != null) _closePanel();
      },
      child: PixelMediaStage(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        t.player.topScrim.withValues(alpha: 0.55),
                        t.player.background,
                        t.player.bottomScrim.withValues(alpha: 0.85),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (track == null)
              _buildEmpty(context)
            else
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onVerticalDragStart: _onStageDragStart,
                onVerticalDragUpdate: _onStageDragUpdate,
                onVerticalDragEnd: _onStageDragEnd,
                child: SafeArea(
                  child: Column(
                    children: [
                      _buildTopBar(context, track),
                      Expanded(child: _buildCoverArea(context, track)),
                      _buildTrackInfo(context, track),
                      SizedBox(height: t.metrics.md),
                      _buildProgress(context),
                      SizedBox(height: t.metrics.xs),
                      _buildTransport(context),
                      SizedBox(height: t.metrics.sm),
                      _buildBottomActions(context),
                      SizedBox(height: t.metrics.sm),
                    ],
                  ),
                ),
              ),
            if (session.notice != null) _buildNotice(context),
            if (_panel != null) _buildPanelOverlay(context),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty(BuildContext context) {
    final t = context.tokens;
    return SafeArea(
      child: Center(
        child: Text(
          '没有可播放的音频。',
          style: t.type.body.copyWith(color: t.player.foreground),
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, MusicTrack track) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        t.metrics.sm,
        t.metrics.xs,
        t.metrics.sm,
        t.metrics.xs,
      ),
      child: Row(
        children: [
          _MusicCircleButton(
            key: const ValueKey('music-collapse'),
            icon: t.icons.expandMore,
            label: '收起',
            onTap: () => Navigator.of(context).maybePop(),
          ),
          SizedBox(width: t.metrics.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '正在播放',
                  style: t.type.label.copyWith(color: t.player.foreground),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (track.displaySource.isNotEmpty) ...[
                  SizedBox(height: t.metrics.xs / 2),
                  Text(
                    track.displaySource,
                    style: t.type.caption.copyWith(color: t.player.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          _MusicCircleButton(
            key: const ValueKey('music-more'),
            icon: t.icons.more,
            label: '更多',
            onTap: () => _openPanel(_MusicPanel.more),
          ),
        ],
      ),
    );
  }

  Widget _buildCoverArea(BuildContext context, MusicTrack track) {
    final t = context.tokens;
    if (session.error != null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: t.metrics.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PixelIcon(
                t.icons.error,
                size: t.metrics.icon + 8,
                color: t.player.error,
              ),
              SizedBox(height: t.metrics.sm),
              Text(
                session.error!,
                style: t.type.body.copyWith(color: t.player.foreground),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: t.metrics.md),
              _MusicPillButton(
                key: const ValueKey('music-retry'),
                label: '重试',
                icon: t.icons.refresh,
                onTap: () => unawaited(session.retry()),
              ),
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: t.metrics.xl,
        vertical: t.metrics.sm,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final side = math.max(
            0.0,
            math.min(constraints.maxWidth, constraints.maxHeight),
          );
          return Center(
            child: SizedBox(
              width: side,
              height: side,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MusicArtwork(
                    track: track,
                    radius: BorderRadius.circular(t.metrics.radiusPanel),
                  ),
                  if (session.loading)
                    IgnorePointer(
                      child: Center(
                        child: CircularProgressIndicator(
                          color: t.player.played,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTrackInfo(BuildContext context, MusicTrack track) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.metrics.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            track.displayTitle,
            style: t.type.heading.copyWith(color: t.player.foreground),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          SizedBox(height: t.metrics.xs),
          Text(
            track.secondaryLine,
            style: t.type.body.copyWith(color: t.player.muted),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildProgress(BuildContext context) {
    final t = context.tokens;
    final total = session.duration;
    final totalMs = total.inMilliseconds;
    final drag = _dragFraction;
    final fraction =
        drag ??
        (totalMs > 0
            ? (session.position.inMilliseconds / totalMs).clamp(0.0, 1.0)
            : 0.0);
    final shown = drag != null && totalMs > 0
        ? Duration(milliseconds: (totalMs * drag).round())
        : session.position;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.metrics.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                formatMusicClock(shown),
                key: const ValueKey('music-elapsed'),
                style: t.type.caption.copyWith(color: t.player.foreground),
              ),
              const Spacer(),
              Text(
                formatMusicClock(total),
                key: const ValueKey('music-total'),
                style: t.type.caption.copyWith(color: t.player.muted),
              ),
            ],
          ),
          SizedBox(height: t.metrics.xs),
          _MusicProgressBar(
            key: const ValueKey('music-progress'),
            value: fraction.toDouble(),
            enabled: total > Duration.zero && session.error == null,
            onChanged: _onProgressChanged,
            onChangeEnd: _onProgressEnd,
          ),
        ],
      ),
    );
  }

  Widget _buildTransport(BuildContext context) {
    final t = context.tokens;
    final repeatIcon = session.repeatMode == MusicRepeatMode.one
        ? t.icons.repeatOne
        : t.icons.repeat;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.metrics.sm),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _MusicCircleButton(
            key: const ValueKey('music-shuffle'),
            icon: t.icons.shuffle,
            label: session.shuffle ? '关闭随机播放' : '开启随机播放',
            active: session.shuffle,
            onTap: session.toggleShuffle,
          ),
          _MusicCircleButton(
            key: const ValueKey('music-prev'),
            icon: t.icons.skipPrevious,
            label: '上一首',
            onTap: () => unawaited(_skipPrevious()),
          ),
          _MusicCircleButton(
            key: const ValueKey('music-play'),
            icon: session.error != null
                ? t.icons.refresh
                : (session.playing ? t.icons.pause : t.icons.play),
            label: session.error != null
                ? '重试'
                : (session.playing ? '暂停' : '播放'),
            emphasized: true,
            onTap: session.error != null
                ? () => unawaited(session.retry())
                : () => unawaited(session.togglePlay()),
          ),
          _MusicCircleButton(
            key: const ValueKey('music-next'),
            icon: t.icons.skipNext,
            label: '下一首',
            onTap: () => unawaited(_skipNext()),
          ),
          _MusicCircleButton(
            key: const ValueKey('music-repeat'),
            icon: repeatIcon,
            label: '循环模式：${session.repeatMode.label}',
            active: session.repeatMode != MusicRepeatMode.off,
            onTap: session.cycleRepeatMode,
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActions(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.metrics.lg),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _MusicPillButton(
            key: const ValueKey('music-speed'),
            label: formatMusicSpeed(session.speed),
            icon: t.icons.speed,
            onTap: () => _openPanel(_MusicPanel.speed),
          ),
          _MusicPillButton(
            key: const ValueKey('music-queue'),
            label: '队列',
            icon: t.icons.playlist,
            onTap: () => _openPanel(_MusicPanel.queue),
          ),
          _MusicPillButton(
            key: const ValueKey('music-more-bottom'),
            label: '更多',
            icon: t.icons.more,
            onTap: () => _openPanel(_MusicPanel.more),
          ),
        ],
      ),
    );
  }

  Widget _buildNotice(BuildContext context) {
    final t = context.tokens;
    return IgnorePointer(
      child: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: EdgeInsets.only(
              top: t.metrics.buttonHeight + t.metrics.md,
            ),
            child: Container(
              key: const ValueKey('music-notice'),
              padding: EdgeInsets.symmetric(
                horizontal: t.metrics.md,
                vertical: t.metrics.xs,
              ),
              decoration: BoxDecoration(
                color: t.player.hudBackground,
                borderRadius: t.metrics.badgeRadius,
              ),
              child: Text(
                session.notice ?? '',
                style: t.type.caption.copyWith(color: t.player.hudForeground),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPanelOverlay(BuildContext context) {
    final t = context.tokens;
    final panel = _panel!;
    final title = switch (panel) {
      _MusicPanel.speed => '播放速度',
      _MusicPanel.queue => '播放队列',
      _MusicPanel.more => '更多',
    };
    return Positioned.fill(
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _closePanel,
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
                  color: t.player.sheet,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(t.metrics.radiusPanel),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        t.metrics.lg,
                        t.metrics.md,
                        t.metrics.sm,
                        t.metrics.xs,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: t.type.label.copyWith(
                                color: t.player.foreground,
                              ),
                            ),
                          ),
                          _MusicCircleButton(
                            key: const ValueKey('music-panel-close'),
                            icon: t.icons.close,
                            label: '关闭面板',
                            small: true,
                            onTap: _closePanel,
                          ),
                        ],
                      ),
                    ),
                    Flexible(child: _buildPanelBody(context, panel)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPanelBody(BuildContext context, _MusicPanel panel) {
    final t = context.tokens;
    switch (panel) {
      case _MusicPanel.speed:
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            t.metrics.lg,
            0,
            t.metrics.lg,
            t.metrics.lg,
          ),
          child: Column(
            children: [
              for (final speed in musicSpeedPresets)
                _MusicOptionRow(
                  key: ValueKey('music-speed-${formatMusicSpeed(speed)}'),
                  label: formatMusicSpeed(speed),
                  selected: (session.speed - speed).abs() < 0.001,
                  onTap: () {
                    setState(() => _panel = null);
                    unawaited(session.setSpeed(speed));
                  },
                ),
            ],
          ),
        );
      case _MusicPanel.queue:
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
                _buildQueueRow(context, index, session.queue[index]),
          ),
        );
      case _MusicPanel.more:
        final track = session.currentTrack;
        if (track == null) {
          return Padding(
            padding: EdgeInsets.all(t.metrics.lg),
            child: Text(
              '没有可播放的音频。',
              style: t.type.caption.copyWith(color: t.player.muted),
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
                '曲目信息',
                style: t.type.caption.copyWith(color: t.player.muted),
              ),
              SizedBox(height: t.metrics.sm),
              _MusicInfoRow(label: '标题', value: track.displayTitle),
              _MusicInfoRow(label: '作者', value: track.displayArtist),
              if (track.displaySource.isNotEmpty)
                _MusicInfoRow(label: '平台', value: track.displaySource),
              _MusicInfoRow(label: '文件名', value: track.displayFileName),
              if (total != null && total > Duration.zero)
                _MusicInfoRow(label: '时长', value: formatMusicClock(total)),
              SizedBox(height: t.metrics.md),
              Container(height: t.metrics.border / 2, color: t.player.track),
              GestureDetector(
                key: const ValueKey('music-close-playback'),
                behavior: HitTestBehavior.opaque,
                onTap: () => unawaited(_closePlayback()),
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: t.metrics.md),
                  child: Row(
                    children: [
                      PixelIcon(
                        t.icons.close,
                        size: t.metrics.icon,
                        color: t.player.error,
                      ),
                      SizedBox(width: t.metrics.sm),
                      Text(
                        '关闭播放',
                        style: t.type.body.copyWith(color: t.player.error),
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

  Widget _buildQueueRow(BuildContext context, int index, MusicTrack track) {
    final t = context.tokens;
    final current = index == session.index;
    final upcoming = index > session.index;
    return Container(
      key: ValueKey('music-queue-${track.progressKey}'),
      decoration: BoxDecoration(
        color: current ? t.player.surfaceAlt : Colors.transparent,
        border: Border(
          bottom: BorderSide(
            color: t.player.track,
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
              style: t.type.caption.copyWith(color: t.player.muted),
              textAlign: TextAlign.center,
            ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: current
                  ? null
                  : () {
                      setState(() => _panel = null);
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
                        color: current ? t.player.played : t.player.foreground,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: t.metrics.xs / 2),
                    Text(
                      track.secondaryLine,
                      style: t.type.caption.copyWith(color: t.player.muted),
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
                color: t.player.played,
              ),
            ),
          if (upcoming) ...[
            _MusicCircleButton(
              key: ValueKey('music-queue-more-$index'),
              icon: t.icons.moreHorizontal,
              label: '队列操作',
              small: true,
              onTap: () => unawaited(_showQueueActions(index, track)),
            ),
            ReorderableDragStartListener(
              index: index,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: t.metrics.xs),
                child: PixelIcon(
                  t.icons.dragHandle,
                  size: t.metrics.iconSmall + 2,
                  color: t.player.muted,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showQueueActions(int index, MusicTrack track) async {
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
    if (!mounted || picked == null) return;
    if (picked == 'next') {
      unawaited(session.playNext(track));
    } else if (picked == 'remove') {
      session.removeAt(index);
    }
  }
}

class _MusicProgressBar extends StatelessWidget {
  const _MusicProgressBar({
    super.key,
    required this.value,
    required this.enabled,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final double value;
  final bool enabled;
  final ValueChanged<double> onChanged;
  final VoidCallback onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final clamped = value.clamp(0.0, 1.0).toDouble();
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        double fraction(double dx) =>
            width <= 0 ? 0 : (dx / width).clamp(0.0, 1.0).toDouble();
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: enabled
              ? (details) {
                  onChanged(fraction(details.localPosition.dx));
                  onChangeEnd();
                }
              : null,
          onHorizontalDragStart: enabled
              ? (details) => onChanged(fraction(details.localPosition.dx))
              : null,
          onHorizontalDragUpdate: enabled
              ? (details) => onChanged(fraction(details.localPosition.dx))
              : null,
          onHorizontalDragEnd: enabled ? (_) => onChangeEnd() : null,
          child: SizedBox(
            height: t.metrics.buttonHeight,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: t.metrics.xs,
                  decoration: BoxDecoration(
                    color: t.player.track,
                    borderRadius: t.metrics.borderRadiusScaled(0.35),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: clamped,
                    child: Container(
                      height: t.metrics.xs,
                      decoration: BoxDecoration(
                        color: t.player.played,
                        borderRadius: t.metrics.borderRadiusScaled(0.35),
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment(clamped * 2 - 1, 0),
                  child: Container(
                    width: t.metrics.iconSmall,
                    height: t.metrics.iconSmall,
                    decoration: BoxDecoration(
                      color: t.player.thumb,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MusicCircleButton extends StatelessWidget {
  const _MusicCircleButton({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.emphasized = false,
    this.active = false,
    this.small = false,
  });

  final ThemeIcon icon;
  final String label;
  final VoidCallback? onTap;
  final bool emphasized;
  final bool active;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final size = small
        ? t.metrics.buttonHeight - t.metrics.sm
        : (emphasized ? t.metrics.actionButtonHeight : t.metrics.buttonHeight);
    final iconSize = emphasized
        ? t.metrics.icon + 6
        : (small ? t.metrics.icon : t.metrics.icon);
    final foreground = active ? t.player.played : t.player.foreground;
    final button = Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: emphasized ? t.player.surfaceAlt : t.player.surface,
            shape: BoxShape.circle,
            border: Border.all(
              color: emphasized || active ? t.player.played : t.player.track,
              width: t.metrics.border / 2,
            ),
          ),
          child: PixelIcon(icon, size: iconSize, color: foreground),
        ),
      ),
    );
    return onTap == null
        ? Opacity(opacity: t.metrics.disabledOpacity, child: button)
        : button;
  }
}

class _MusicPillButton extends StatelessWidget {
  const _MusicPillButton({
    super.key,
    required this.label,
    this.icon,
    required this.onTap,
  });

  final String label;
  final ThemeIcon? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: t.metrics.buttonHeight,
        padding: EdgeInsets.symmetric(horizontal: t.metrics.md),
        decoration: BoxDecoration(
          color: t.player.surface,
          borderRadius: t.metrics.buttonRadius,
          border: Border.all(
            color: t.player.track,
            width: t.metrics.border / 2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              PixelIcon(
                icon!,
                size: t.metrics.icon,
                color: t.player.foreground,
              ),
              SizedBox(width: t.metrics.xs),
            ],
            Text(
              label,
              style: t.type.button.copyWith(color: t.player.foreground),
            ),
          ],
        ),
      ),
    );
  }
}

class _MusicOptionRow extends StatelessWidget {
  const _MusicOptionRow({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: t.metrics.md),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: t.player.track,
              width: t.metrics.border / 2,
            ),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: t.type.body.copyWith(
                  color: selected ? t.player.played : t.player.foreground,
                ),
              ),
            ),
            if (selected)
              PixelIcon(
                t.icons.check,
                size: t.metrics.icon,
                color: t.player.played,
              ),
          ],
        ),
      ),
    );
  }
}

class _MusicInfoRow extends StatelessWidget {
  const _MusicInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.metrics.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: t.metrics.colorLabelWidth,
            child: Text(
              label,
              style: t.type.caption.copyWith(color: t.player.muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: t.type.body.copyWith(color: t.player.foreground),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
