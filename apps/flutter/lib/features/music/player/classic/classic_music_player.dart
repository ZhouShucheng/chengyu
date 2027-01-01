import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/ui.dart';
import '../../../platform_login/platform_login_page.dart';
import '../../session/music_format.dart';
import '../../session/music_session.dart';
import '../../session/music_track.dart';
import '../shared/music_player_style.dart';
import '../shared/music_player_widgets.dart';
import 'music_turntable.dart';

/// 经典模式（QQ 音乐式唱机）全屏播放器主体。
///
/// 只负责唱机布局与交互；背景、底部面板与轻提示浮层由外层舞台统一渲染。
class ClassicMusicPlayerBody extends StatefulWidget {
  const ClassicMusicPlayerBody({
    super.key,
    required this.session,
    required this.palette,
    required this.onCollapse,
    required this.onOpenQueue,
    required this.onOpenMore,
    required this.onShowPlaceholder,
    required this.onToggleMode,
    this.embedded = false,
  });

  final MusicPlaybackSession session;
  final MusicPlayerPalette palette;
  final bool embedded;
  final VoidCallback onCollapse;
  final VoidCallback onOpenQueue;
  final VoidCallback onOpenMore;
  final VoidCallback onShowPlaceholder;
  final VoidCallback onToggleMode;

  @override
  State<ClassicMusicPlayerBody> createState() => _ClassicMusicPlayerBodyState();
}

class _ClassicMusicPlayerBodyState extends State<ClassicMusicPlayerBody> {
  MusicPlaybackSession get session => widget.session;

  double? _dragFraction;
  double _stageDragOffset = 0;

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
    if (dismiss) widget.onCollapse();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final track = session.currentTrack;
    if (track == null) return _buildEmpty(context);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragStart: _onStageDragStart,
      onVerticalDragUpdate: _onStageDragUpdate,
      onVerticalDragEnd: _onStageDragEnd,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.embedded)
              SizedBox(height: t.metrics.buttonHeight + t.metrics.xs * 2)
            else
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
    );
  }

  Widget _buildEmpty(BuildContext context) {
    final t = context.tokens;
    return SafeArea(
      child: Center(
        child: Text(
          '没有可播放的音频。',
          style: t.type.body.copyWith(color: widget.palette.foreground),
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, MusicTrack track) {
    final t = context.tokens;
    final palette = widget.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        t.metrics.sm,
        t.metrics.xs,
        t.metrics.sm,
        t.metrics.xs,
      ),
      child: Row(
        children: [
          MusicPlayerIconButton(
            key: const ValueKey('music-collapse'),
            icon: t.icons.expandMore,
            label: '收起',
            color: palette.foreground,
            onTap: widget.onCollapse,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '正在播放',
                  style: t.type.label.copyWith(color: palette.foreground),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (track.displaySource.isNotEmpty) ...[
                  SizedBox(height: t.metrics.xs / 2),
                  Text(
                    track.displaySource,
                    style: t.type.caption.copyWith(color: palette.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          MusicPlayerIconButton(
            key: const ValueKey('music-mode-toggle'),
            icon: t.icons.tune,
            label: '切换听歌模式',
            color: palette.foreground,
            onTap: widget.onToggleMode,
          ),
        ],
      ),
    );
  }

  Widget _buildCoverArea(BuildContext context, MusicTrack track) {
    final t = context.tokens;
    final palette = widget.palette;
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
                color: palette.error,
              ),
              SizedBox(height: t.metrics.sm),
              Text(
                session.error!,
                style: t.type.body.copyWith(color: palette.foreground),
                textAlign: TextAlign.center,
              ),
              SizedBox(height: t.metrics.md),
              MusicPlayerPillButton(
                key: const ValueKey('music-retry'),
                label: '重试',
                icon: t.icons.refresh,
                palette: palette,
                onTap: () => unawaited(session.retry()),
              ),
              if (session.errorAction ==
                  MusicPlaybackErrorAction.platformLogin) ...[
                SizedBox(height: t.metrics.sm),
                MusicPlayerPillButton(
                  key: const ValueKey('music-open-playback-settings'),
                  label: '去设置',
                  icon: t.icons.settings,
                  palette: palette,
                  onTap: () => unawaited(openPlatformLoginPage(context)),
                ),
              ],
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
    final palette = widget.palette;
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
            style: t.type.heading.copyWith(color: palette.foreground),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          SizedBox(height: t.metrics.xs / 2),
          Text(
            track.displayArtist,
            style: t.type.body.copyWith(color: palette.muted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (meta.isNotEmpty) ...[
            SizedBox(height: t.metrics.xs / 2),
            Text(
              meta,
              style: t.type.caption.copyWith(color: palette.muted),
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
    final palette = widget.palette;
    final placeholder = widget.onShowPlaceholder;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: t.metrics.md),
      child: Row(
        children: [
          Expanded(
            child: ListenableBuilder(
              listenable: widget.session.taste,
              builder: (context, _) {
                final track = widget.session.currentTrack;
                final favorite =
                    track != null &&
                    !track.isRemote &&
                    widget.session.taste.isFavorite(track.progressKey);
                return MusicPlayerActionButton(
                  key: const ValueKey('music-action-favorite'),
                  icon: favorite ? t.icons.favoriteFilled : t.icons.favorite,
                  label: favorite ? '已收藏' : '收藏',
                  placeholder: track == null || track.isRemote,
                  color: favorite ? palette.played : palette.muted,
                  onTap: track == null || track.isRemote
                      ? placeholder
                      : () => unawaited(
                          widget.session.taste.toggleFavorite(track),
                        ),
                );
              },
            ),
          ),
          Expanded(
            child: MusicPlayerActionButton(
              key: const ValueKey('music-action-downloaded'),
              icon: t.icons.download,
              label: '已下载',
              placeholder: true,
              color: palette.muted,
              onTap: placeholder,
            ),
          ),
          Expanded(
            child: MusicPlayerActionButton(
              key: const ValueKey('music-action-comment'),
              icon: t.icons.comment,
              label: '评论',
              placeholder: true,
              color: palette.muted,
              onTap: placeholder,
            ),
          ),
          Expanded(
            child: MusicPlayerActionButton(
              key: const ValueKey('music-action-quality'),
              icon: t.icons.highQuality,
              label: '高音质',
              placeholder: true,
              color: palette.muted,
              onTap: placeholder,
            ),
          ),
          Expanded(
            child: MusicPlayerActionButton(
              key: const ValueKey('music-action-effects'),
              icon: t.icons.tune,
              label: '音效',
              placeholder: true,
              color: palette.muted,
              onTap: placeholder,
            ),
          ),
          Expanded(
            child: MusicPlayerActionButton(
              key: const ValueKey('music-more'),
              icon: t.icons.more,
              label: '更多',
              color: palette.foreground,
              onTap: widget.onOpenMore,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgress(BuildContext context) {
    final t = context.tokens;
    final palette = widget.palette;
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
          MusicPlayerProgressBar(
            key: const ValueKey('music-progress'),
            value: fraction.toDouble(),
            enabled: total > Duration.zero && session.error == null,
            palette: palette,
            onChanged: _onProgressChanged,
            onChangeEnd: _onProgressEnd,
          ),
          SizedBox(height: t.metrics.xs),
          Row(
            children: [
              Text(
                formatMusicClock(shown),
                key: const ValueKey('music-elapsed'),
                style: t.type.caption.copyWith(color: palette.foreground),
              ),
              const Spacer(),
              Text(
                formatMusicClock(total),
                key: const ValueKey('music-total'),
                style: t.type.caption.copyWith(color: palette.muted),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTransport(BuildContext context) {
    final t = context.tokens;
    final palette = widget.palette;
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
          MusicPlayerTransportButton(
            key: const ValueKey('music-playmode'),
            icon: modeIcon,
            label: '播放模式：${mode.label}',
            active: mode != MusicPlayMode.sequential,
            color: palette.foreground,
            activeColor: palette.played,
            onTap: session.cyclePlayMode,
          ),
          MusicPlayerTransportButton(
            key: const ValueKey('music-prev'),
            icon: t.icons.skipPreviousRounded,
            label: '上一首',
            color: palette.foreground,
            activeColor: palette.played,
            onTap: () => unawaited(session.skipPrevious()),
          ),
          MusicPlayerPlayButton(
            key: const ValueKey('music-play'),
            icon: hasError
                ? t.icons.refresh
                : (session.playing
                      ? t.icons.pauseRounded
                      : t.icons.playRounded),
            label: hasError ? '重试' : (session.playing ? '暂停' : '播放'),
            error: hasError,
            palette: palette,
            onTap: hasError
                ? () => unawaited(session.retry())
                : () => unawaited(session.togglePlay()),
          ),
          MusicPlayerTransportButton(
            key: const ValueKey('music-next'),
            icon: t.icons.skipNextRounded,
            label: '下一首',
            color: palette.foreground,
            activeColor: palette.played,
            onTap: () => unawaited(session.skipNext()),
          ),
          MusicPlayerTransportButton(
            key: const ValueKey('music-queue'),
            icon: t.icons.queueMusicRounded,
            label: '播放队列',
            color: palette.foreground,
            activeColor: palette.played,
            onTap: widget.onOpenQueue,
          ),
        ],
      ),
    );
  }
}
