import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';
import '../session/music_format.dart';
import '../session/music_session.dart';
import '../session/music_track.dart';
import 'classic/music_turntable.dart';

enum _MusicPanel { queue, more }

/// 公共音乐播放器：全屏竖屏页，只依赖全局会话，不接触下载历史或曲库。
///
/// 视觉跟随当前主题的日间 / 夜间色板，布局采用 QQ 音乐式的唱机封面、
/// 曲目信息、六个操作入口、进度条与贴底的大号实心播放键；不做封面动态取色。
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
  String? _localNotice;
  Timer? _localNoticeTimer;

  @override
  void initState() {
    super.initState();
    session.addListener(_onSessionChanged);
    unawaited(_enterStage());
  }

  @override
  void dispose() {
    _localNoticeTimer?.cancel();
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

  void _showPlaceholderNotice() {
    final duration = context.tokens.motion.toast;
    _localNoticeTimer?.cancel();
    setState(() => _localNotice = '暂未支持');
    _localNoticeTimer = Timer(duration, () {
      if (mounted) setState(() => _localNotice = null);
    });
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
        background: t.music.background,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const _MusicStageBackdrop(),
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
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildTopBar(context, track),
                      Expanded(child: _buildCoverArea(context, track)),
                      _buildTrackInfo(context, track),
                      SizedBox(height: t.metrics.md),
                      _buildActions(context),
                      SizedBox(height: t.metrics.sm),
                      _buildProgress(context),
                      SizedBox(height: t.metrics.sm),
                      _buildTransport(context),
                      SizedBox(height: t.metrics.lg),
                    ],
                  ),
                ),
              ),
            if (track != null && (_localNotice ?? session.notice) != null)
              _buildNoticeOverlay(context, _localNotice ?? session.notice!),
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
          style: t.type.body.copyWith(color: t.music.foreground),
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, MusicTrack track) {
    final t = context.tokens;
    final m = t.music;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        t.metrics.sm,
        t.metrics.xs,
        t.metrics.sm,
        t.metrics.xs,
      ),
      child: Row(
        children: [
          _MusicIconButton(
            key: const ValueKey('music-collapse'),
            icon: t.icons.expandMore,
            label: '收起',
            onTap: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '正在播放',
                  style: t.type.label.copyWith(color: m.foreground),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (track.displaySource.isNotEmpty) ...[
                  SizedBox(height: t.metrics.xs / 2),
                  Text(
                    track.displaySource,
                    style: t.type.caption.copyWith(color: m.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          SizedBox(width: t.metrics.buttonHeight),
        ],
      ),
    );
  }

  Widget _buildCoverArea(BuildContext context, MusicTrack track) {
    final t = context.tokens;
    final m = t.music;
    if (session.error != null) {
      return Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: t.metrics.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PixelIcon(
                t.icons.error,
                size: t.metrics.icon + t.metrics.sm,
                color: m.error,
              ),
              SizedBox(height: t.metrics.sm),
              Text(
                session.error!,
                style: t.type.body.copyWith(color: m.foreground),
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
      child: MusicTurntable(
        track: track,
        playing: session.playing,
        loading: session.loading,
      ),
    );
  }

  Widget _buildTrackInfo(BuildContext context, MusicTrack track) {
    final t = context.tokens;
    final m = t.music;
    final total = session.duration > Duration.zero
        ? session.duration
        : track.duration;
    final meta = [
      if (track.displaySource.isNotEmpty) track.displaySource,
      if (total != null && total > Duration.zero) formatMusicClock(total),
    ].join(' · ');
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.metrics.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            track.displayTitle,
            style: t.type.heading.copyWith(color: m.foreground),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          SizedBox(height: t.metrics.xs / 2),
          Text(
            track.displayArtist,
            style: t.type.body.copyWith(color: m.muted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (meta.isNotEmpty) ...[
            SizedBox(height: t.metrics.xs / 2),
            Text(
              meta,
              style: t.type.caption.copyWith(color: m.muted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActions(BuildContext context) {
    final t = context.tokens;
    final placeholder = _showPlaceholderNotice;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.metrics.md),
      child: Row(
        children: [
          Expanded(
            child: _MusicActionButton(
              key: const ValueKey('music-action-favorite'),
              icon: t.icons.favorite,
              label: '收藏',
              placeholder: true,
              onTap: placeholder,
            ),
          ),
          Expanded(
            child: _MusicActionButton(
              key: const ValueKey('music-action-downloaded'),
              icon: t.icons.download,
              label: '已下载',
              placeholder: true,
              onTap: placeholder,
            ),
          ),
          Expanded(
            child: _MusicActionButton(
              key: const ValueKey('music-action-comment'),
              icon: t.icons.comment,
              label: '评论',
              placeholder: true,
              onTap: placeholder,
            ),
          ),
          Expanded(
            child: _MusicActionButton(
              key: const ValueKey('music-action-quality'),
              icon: t.icons.highQuality,
              label: '高音质',
              placeholder: true,
              onTap: placeholder,
            ),
          ),
          Expanded(
            child: _MusicActionButton(
              key: const ValueKey('music-action-effects'),
              icon: t.icons.tune,
              label: '音效',
              placeholder: true,
              onTap: placeholder,
            ),
          ),
          Expanded(
            child: _MusicActionButton(
              key: const ValueKey('music-more'),
              icon: t.icons.more,
              label: '更多',
              onTap: () => _openPanel(_MusicPanel.more),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgress(BuildContext context) {
    final t = context.tokens;
    final m = t.music;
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
          _MusicProgressBar(
            key: const ValueKey('music-progress'),
            value: fraction.toDouble(),
            enabled: total > Duration.zero && session.error == null,
            onChanged: _onProgressChanged,
            onChangeEnd: _onProgressEnd,
          ),
          SizedBox(height: t.metrics.xs),
          Row(
            children: [
              Text(
                formatMusicClock(shown),
                key: const ValueKey('music-elapsed'),
                style: t.type.caption.copyWith(color: m.foreground),
              ),
              const Spacer(),
              Text(
                formatMusicClock(total),
                key: const ValueKey('music-total'),
                style: t.type.caption.copyWith(color: m.muted),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTransport(BuildContext context) {
    final t = context.tokens;
    final mode = session.playMode;
    final modeIcon = switch (mode) {
      MusicPlayMode.sequential ||
      MusicPlayMode.repeatAll => t.icons.repeatRounded,
      MusicPlayMode.repeatOne => t.icons.repeatOneRounded,
      MusicPlayMode.shuffle => t.icons.shuffleRounded,
    };
    final hasError = session.error != null;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.metrics.md),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _MusicTransportButton(
            key: const ValueKey('music-playmode'),
            icon: modeIcon,
            label: '播放模式：${mode.label}',
            active: mode != MusicPlayMode.sequential,
            onTap: session.cyclePlayMode,
          ),
          _MusicTransportButton(
            key: const ValueKey('music-prev'),
            icon: t.icons.skipPreviousRounded,
            label: '上一首',
            onTap: () => unawaited(_skipPrevious()),
          ),
          _MusicPlayButton(
            key: const ValueKey('music-play'),
            icon: hasError
                ? t.icons.refresh
                : (session.playing
                      ? t.icons.pauseRounded
                      : t.icons.playRounded),
            label: hasError ? '重试' : (session.playing ? '暂停' : '播放'),
            error: hasError,
            onTap: hasError
                ? () => unawaited(session.retry())
                : () => unawaited(session.togglePlay()),
          ),
          _MusicTransportButton(
            key: const ValueKey('music-next'),
            icon: t.icons.skipNextRounded,
            label: '下一首',
            onTap: () => unawaited(_skipNext()),
          ),
          _MusicTransportButton(
            key: const ValueKey('music-queue'),
            icon: t.icons.queueMusicRounded,
            label: '播放队列',
            onTap: () => _openPanel(_MusicPanel.queue),
          ),
        ],
      ),
    );
  }

  Widget _buildNoticeOverlay(BuildContext context, String notice) {
    final t = context.tokens;
    final m = t.music;
    return Positioned.fill(
      child: IgnorePointer(
        child: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                t.metrics.xl,
                0,
                t.metrics.xl,
                t.metrics.lg + t.metrics.buttonHeight * 2 + t.metrics.sm,
              ),
              child: Container(
                key: const ValueKey('music-notice'),
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width - t.metrics.xl * 2,
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: t.metrics.md,
                  vertical: t.metrics.xs,
                ),
                decoration: BoxDecoration(
                  color: m.noticeBackground,
                  borderRadius: t.metrics.chipRadius,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PixelIcon(
                      t.icons.info,
                      size: t.metrics.iconSmall,
                      color: m.played,
                    ),
                    SizedBox(width: t.metrics.xs),
                    Flexible(
                      child: Text(
                        notice,
                        style: t.type.caption.copyWith(
                          color: m.noticeForeground,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPanelOverlay(BuildContext context) {
    final t = context.tokens;
    final m = t.music;
    final panel = _panel!;
    final title = switch (panel) {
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
                  color: m.sheet,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(t.metrics.radiusPanel),
                  ),
                  border: Border(
                    top: BorderSide(
                      color: m.outline,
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
                        color: m.track,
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
                              style: t.type.label.copyWith(color: m.foreground),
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
    final m = t.music;
    switch (panel) {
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
              style: t.type.caption.copyWith(color: m.muted),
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
              Text('播放速度', style: t.type.caption.copyWith(color: m.muted)),
              SizedBox(height: t.metrics.xs),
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
              SizedBox(height: t.metrics.md),
              Container(height: t.metrics.border / 2, color: m.outline),
              SizedBox(height: t.metrics.md),
              Text('曲目信息', style: t.type.caption.copyWith(color: m.muted)),
              SizedBox(height: t.metrics.sm),
              _MusicInfoRow(label: '标题', value: track.displayTitle),
              _MusicInfoRow(label: '作者', value: track.displayArtist),
              if (track.displaySource.isNotEmpty)
                _MusicInfoRow(label: '平台', value: track.displaySource),
              _MusicInfoRow(label: '文件名', value: track.displayFileName),
              if (total != null && total > Duration.zero)
                _MusicInfoRow(label: '时长', value: formatMusicClock(total)),
              SizedBox(height: t.metrics.md),
              Container(height: t.metrics.border / 2, color: m.outline),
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
                        color: m.error,
                      ),
                      SizedBox(width: t.metrics.sm),
                      Text('关闭播放', style: t.type.body.copyWith(color: m.error)),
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
    final m = t.music;
    final current = index == session.index;
    final upcoming = index > session.index;
    return Container(
      key: ValueKey('music-queue-${track.progressKey}'),
      decoration: BoxDecoration(
        color: current ? m.surfaceAlt : Colors.transparent,
        borderRadius: t.metrics.buttonRadius,
        border: Border(
          bottom: BorderSide(color: m.outline, width: t.metrics.border / 2),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: t.metrics.lg,
            child: Text(
              '${index + 1}',
              style: t.type.caption.copyWith(color: m.muted),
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
                        color: current ? m.played : m.foreground,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: t.metrics.xs / 2),
                    Text(
                      track.secondaryLine,
                      style: t.type.caption.copyWith(color: m.muted),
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
                color: m.played,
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
                  color: m.muted,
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

class _MusicStageBackdrop extends StatelessWidget {
  const _MusicStageBackdrop();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = t.music;
    return Positioned.fill(
      child: IgnorePointer(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        m.backgroundTop,
                        m.backgroundMiddle,
                        m.backgroundBottom,
                      ],
                      stops: const [0, 0.55, 1],
                    ),
                  ),
                ),
                Positioned(
                  right: -width * 0.28,
                  top: -width * 0.18,
                  child: SizedBox(
                    width: width * 0.86,
                    height: width * 0.86,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [m.glow, Colors.transparent],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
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
    final m = t.music;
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
                    color: m.track,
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
                        color: m.played,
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
                      color: m.thumb,
                      shape: BoxShape.circle,
                      boxShadow: [
                        if (!t.metrics.flat)
                          BoxShadow(
                            color: m.playGlow,
                            blurRadius: t.metrics.md,
                            spreadRadius: t.metrics.xs / 2,
                          ),
                      ],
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

class _MusicIconButton extends StatelessWidget {
  const _MusicIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final ThemeIcon icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: t.metrics.buttonHeight,
          height: t.metrics.buttonHeight,
          child: Center(
            child: PixelIcon(
              icon,
              size: t.metrics.icon + t.metrics.sm,
              color: t.music.foreground,
            ),
          ),
        ),
      ),
    );
  }
}

class _MusicActionButton extends StatelessWidget {
  const _MusicActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.placeholder = false,
  });

  final ThemeIcon icon;
  final String label;
  final VoidCallback onTap;
  final bool placeholder;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = t.music;
    final color = placeholder ? m.muted : m.foreground;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: t.metrics.xs),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PixelIcon(
                icon,
                size: t.metrics.icon + t.metrics.xs,
                color: color,
              ),
              SizedBox(height: t.metrics.xs / 2),
              Text(
                label,
                style: t.type.caption.copyWith(color: color),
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

class _MusicTransportButton extends StatelessWidget {
  const _MusicTransportButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final ThemeIcon icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = t.music;
    final size = t.metrics.actionButtonHeight;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: PixelIcon(
              icon,
              size: t.metrics.icon + t.metrics.md + t.metrics.sm,
              color: active ? m.played : m.foreground,
            ),
          ),
        ),
      ),
    );
  }
}

class _MusicPlayButton extends StatelessWidget {
  const _MusicPlayButton({
    super.key,
    required this.icon,
    required this.label,
    required this.error,
    required this.onTap,
  });

  final ThemeIcon icon;
  final String label;
  final bool error;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = t.music;
    final size = t.metrics.buttonHeight * 2;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: error ? m.surface : m.played,
            shape: BoxShape.circle,
            border: error
                ? Border.all(color: m.error, width: t.metrics.border)
                : null,
            boxShadow: [
              if (!error && !t.metrics.flat)
                BoxShadow(
                  color: m.playGlow,
                  blurRadius: t.metrics.lg,
                  spreadRadius: t.metrics.xs / 2,
                ),
            ],
          ),
          child: PixelIcon(
            icon,
            size: t.metrics.buttonHeight + t.metrics.md,
            color: error ? m.error : m.playForeground,
          ),
        ),
      ),
    );
  }
}

class _MusicCircleButton extends StatelessWidget {
  const _MusicCircleButton({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.small = false,
  });

  final ThemeIcon icon;
  final String label;
  final VoidCallback? onTap;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final m = t.music;
    final size = small
        ? t.metrics.buttonHeight - t.metrics.sm
        : t.metrics.buttonHeight;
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
            color: m.surface,
            shape: BoxShape.circle,
            border: Border.all(color: m.outline, width: t.metrics.border / 2),
          ),
          child: PixelIcon(
            icon,
            size: small ? t.metrics.iconSmall : t.metrics.icon,
            color: m.foreground,
          ),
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
    final m = t.music;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: t.metrics.buttonHeight,
        padding: EdgeInsets.symmetric(horizontal: t.metrics.md),
        decoration: BoxDecoration(
          color: m.surface,
          borderRadius: t.metrics.buttonRadius,
          border: Border.all(color: m.outline, width: t.metrics.border / 2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              PixelIcon(icon!, size: t.metrics.icon, color: m.foreground),
              SizedBox(width: t.metrics.xs),
            ],
            Text(label, style: t.type.button.copyWith(color: m.foreground)),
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
    final m = t.music;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: t.metrics.md),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: m.outline, width: t.metrics.border / 2),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: t.type.body.copyWith(
                  color: selected ? m.played : m.foreground,
                ),
              ),
            ),
            if (selected)
              PixelIcon(t.icons.check, size: t.metrics.icon, color: m.played),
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
    final m = t.music;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.metrics.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: t.metrics.colorLabelWidth,
            child: Text(label, style: t.type.caption.copyWith(color: m.muted)),
          ),
          Expanded(
            child: Text(
              value,
              style: t.type.body.copyWith(color: m.foreground),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
