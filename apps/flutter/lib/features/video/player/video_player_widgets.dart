import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';
import '../session/video_feed_session.dart';
import '../session/video_models.dart';
import '../session/video_prefs_controller.dart';

/// 视频画面宽高比超过这个值按横屏片处理；正方形与未知都按竖屏。
const double _landscapeAspectThreshold = 1.02;

bool isLandscapeVideoAspect(double? aspect) =>
    aspect != null && aspect > _landscapeAspectThreshold;

String videoSpeedLabel(double speed) {
  final text = speed.toStringAsFixed(2);
  return '${text.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')}x';
}

/// 共享播放舞台：按当前会话状态渲染视频 / 加载 / 错误与画面比例。
class VideoPlaybackStage extends StatelessWidget {
  const VideoPlaybackStage({
    super.key,
    required this.session,
    required this.prefs,
  });

  final VideoFeedSession session;
  final VideoPrefsController prefs;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    if (session.status == VideoFeedStatus.error) {
      return _buildError(context, t);
    }
    final controller = session.controller;
    if (controller == null) {
      return Center(
        child: Text(
          '加载中…',
          style: t.type.caption.copyWith(color: t.player.muted),
        ),
      );
    }
    final view = controller.buildVideoView(context);
    final aspect = controller.aspectRatio;
    if (aspect == null || aspect <= 0) return view;
    switch (prefs.fit) {
      case VideoFitMode.contain:
        return Center(
          child: AspectRatio(aspectRatio: aspect, child: view),
        );
      case VideoFitMode.cover:
        return ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(width: aspect * 1000, height: 1000, child: view),
          ),
        );
      case VideoFitMode.stretch:
        return ClipRect(
          child: FittedBox(
            fit: BoxFit.fill,
            child: SizedBox(width: aspect * 1000, height: 1000, child: view),
          ),
        );
    }
  }

  Widget _buildError(BuildContext context, ThemeTokens t) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(t.metrics.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PixelIcon(
              t.icons.info,
              size: t.metrics.actionButtonHeight,
              color: t.player.error,
            ),
            SizedBox(height: t.metrics.md),
            Text(
              session.error ?? '播放失败了。',
              style: t.type.body.copyWith(color: t.player.foreground),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: t.metrics.lg),
            PixelButton(
              label: '重试',
              compact: true,
              onTap: () => unawaited(session.retry()),
            ),
          ],
        ),
      ),
    );
  }
}

/// 非当前页的占位（竖滑翻页只保留一个解码器）。
class VideoPagePlaceholder extends StatelessWidget {
  const VideoPagePlaceholder({super.key, required this.series});

  final VideoSeries series;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(t.metrics.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PixelIcon(
              t.icons.movie,
              size: t.metrics.actionButtonHeight,
              color: t.player.muted,
            ),
            SizedBox(height: t.metrics.md),
            Text(
              series.title,
              style: t.type.heading.copyWith(color: t.player.foreground),
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

/// 播放器浮层上的透明图标按钮（顶部栏、横屏底栏）。
class VideoChromeButton extends StatelessWidget {
  const VideoChromeButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.showLabel = false,
    this.labelText,
    this.iconSize,
  });

  final ThemeIcon icon;
  final String label;
  final VoidCallback? onTap;
  final bool showLabel;
  final String? labelText;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    final icon = PixelIcon(
      this.icon,
      size: iconSize ?? t.metrics.icon + t.metrics.xs,
      color: p.foreground,
    );
    final child = showLabel
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              SizedBox(width: t.metrics.xs),
              Text(
                labelText ?? label,
                style: t.type.label.copyWith(color: p.foreground),
              ),
            ],
          )
        : icon;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: t.metrics.buttonHeight,
            minHeight: t.metrics.buttonHeight,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: t.metrics.sm),
            child: Center(widthFactor: 1, heightFactor: 1, child: child),
          ),
        ),
      ),
    );
  }
}

/// 红果式紧凑操作按钮：透明底、白色图标、下面一行小字，无圆形底和描边。
class VideoActionRailButton extends StatelessWidget {
  const VideoActionRailButton({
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
    final p = t.player;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: t.metrics.xs,
            vertical: t.metrics.xs / 2,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PixelIcon(
                icon,
                size: t.metrics.icon + t.metrics.sm,
                color: p.foreground,
              ),
              SizedBox(height: t.metrics.xs / 2),
              Text(
                label,
                style: t.type.micro.copyWith(color: p.foreground),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 推荐流顶部正中「推荐源 / 当前来源」两行文字按钮（与音乐 tab 一致）。
class VideoSourceSwitchButton extends StatelessWidget {
  const VideoSourceSwitchButton({
    super.key,
    required this.sourceName,
    required this.onTap,
  });

  final String sourceName;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    return Semantics(
      button: true,
      label: '推荐源，当前$sourceName',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: t.metrics.buttonHeight,
            maxWidth: t.metrics.popoverWidth * 0.5,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: t.metrics.sm,
              vertical: t.metrics.xs / 2,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '推荐源',
                  style: t.type.label.copyWith(color: p.foreground),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  sourceName,
                  key: const ValueKey('video-source-name'),
                  style: t.type.caption.copyWith(color: p.foreground),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 横屏片在竖屏页画面下方的「全屏观看」按钮。
class VideoFullscreenPill extends StatelessWidget {
  const VideoFullscreenPill({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    return Semantics(
      button: true,
      label: '全屏观看',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: t.metrics.md,
            vertical: t.metrics.sm,
          ),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.all(
              Radius.circular(t.metrics.buttonHeight / 2),
            ),
            border: Border.all(color: p.surfaceAlt, width: t.metrics.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PixelIcon(
                t.icons.fullscreen,
                size: t.metrics.icon,
                color: p.foreground,
              ),
              SizedBox(width: t.metrics.xs),
              Text('全屏观看', style: t.type.label.copyWith(color: p.foreground)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 中央播放 / 重播按钮。
class VideoCenterPlayButton extends StatelessWidget {
  const VideoCenterPlayButton({super.key, required this.replay});

  final bool replay;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    // 只是视觉提示：不自己接手势，点击穿过它交给下面的播放器手势，
    // 这样暂停时从画面正中上下滑切集不会被按钮挡住。
    return Semantics(
      button: true,
      label: replay ? '重播' : '播放',
      child: IgnorePointer(
        child: Container(
          width: t.metrics.actionButtonHeight,
          height: t.metrics.actionButtonHeight,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: p.surface.withValues(alpha: 0.82),
            shape: BoxShape.circle,
            border: Border.all(color: p.foreground, width: t.metrics.border),
          ),
          child: PixelIcon(
            replay ? t.icons.replay10 : t.icons.playRounded,
            size: t.metrics.icon * 2,
            color: p.foreground,
          ),
        ),
      ),
    );
  }
}

/// 只读播放进度线（推荐流 / 竖屏整剧页）。
class VideoProgressLine extends StatelessWidget {
  const VideoProgressLine({super.key, required this.session});

  final VideoFeedSession session;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    final duration = session.duration;
    final ratio = duration > Duration.zero
        ? (session.position.inMilliseconds / duration.inMilliseconds).clamp(
            0.0,
            1.0,
          )
        : 0.0;
    return SizedBox(
      height: t.metrics.progressHeight + t.metrics.xs,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          Container(
            height: t.metrics.progressHeight / 2,
            decoration: BoxDecoration(
              color: p.track,
              borderRadius: t.metrics.badgeRadius ?? BorderRadius.zero,
            ),
          ),
          FractionallySizedBox(
            widthFactor: ratio,
            child: Container(
              height: t.metrics.progressHeight / 2,
              decoration: BoxDecoration(
                color: p.played,
                borderRadius: t.metrics.badgeRadius ?? BorderRadius.zero,
              ),
            ),
          ),
          Align(
            alignment: Alignment(ratio * 2 - 1, 0),
            child: Container(
              width: t.metrics.md,
              height: t.metrics.md,
              decoration: BoxDecoration(color: p.thumb, shape: BoxShape.circle),
            ),
          ),
        ],
      ),
    );
  }
}

/// 横屏底栏的可拖动进度条；拖动时回调 onInteracting 让外层暂停自动隐藏。
class VideoSeekBar extends StatefulWidget {
  const VideoSeekBar({super.key, required this.session, this.onInteracting});

  final VideoFeedSession session;
  final ValueChanged<bool>? onInteracting;

  @override
  State<VideoSeekBar> createState() => _VideoSeekBarState();
}

class _VideoSeekBarState extends State<VideoSeekBar> {
  double? _dragRatio;

  double get _ratio {
    final drag = _dragRatio;
    if (drag != null) return drag;
    final duration = widget.session.duration;
    if (duration <= Duration.zero) return 0;
    return (widget.session.position.inMilliseconds / duration.inMilliseconds)
        .clamp(0.0, 1.0);
  }

  Future<void> _commit() async {
    final ratio = _dragRatio;
    if (ratio == null) return;
    final duration = widget.session.duration;
    setState(() => _dragRatio = null);
    if (duration > Duration.zero) {
      await widget.session.seek(
        Duration(milliseconds: (duration.inMilliseconds * ratio).round()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    final ratio = _ratio;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        void update(Offset position) {
          if (width <= 0) return;
          setState(() {
            _dragRatio = (position.dx / width).clamp(0.0, 1.0);
          });
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) {
            widget.onInteracting?.call(true);
            update(details.localPosition);
          },
          onTapUp: (_) => unawaited(
            _commit().whenComplete(() {
              widget.onInteracting?.call(false);
            }),
          ),
          onHorizontalDragStart: (details) {
            widget.onInteracting?.call(true);
            update(details.localPosition);
          },
          onHorizontalDragUpdate: (details) => update(details.localPosition),
          onHorizontalDragEnd: (_) => unawaited(
            _commit().whenComplete(() {
              widget.onInteracting?.call(false);
            }),
          ),
          child: SizedBox(
            height: t.metrics.buttonHeight,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Container(
                  height: t.metrics.progressHeight / 2,
                  decoration: BoxDecoration(
                    color: p.track,
                    borderRadius: t.metrics.badgeRadius ?? BorderRadius.zero,
                  ),
                ),
                FractionallySizedBox(
                  widthFactor: ratio,
                  child: Container(
                    height: t.metrics.progressHeight / 2,
                    decoration: BoxDecoration(
                      color: p.played,
                      borderRadius: t.metrics.badgeRadius ?? BorderRadius.zero,
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment(ratio * 2 - 1, 0),
                  child: Container(
                    width: t.metrics.md,
                    height: t.metrics.md,
                    decoration: BoxDecoration(
                      color: p.thumb,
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

/// 居中轻提示（±10 秒、倍速、横屏切集）。
class VideoHud extends StatelessWidget {
  const VideoHud({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    return IgnorePointer(
      child: Center(
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: t.metrics.lg,
            vertical: t.metrics.sm,
          ),
          decoration: BoxDecoration(
            color: p.hudBackground,
            borderRadius:
                t.metrics.chipRadius ??
                t.metrics.badgeRadius ??
                BorderRadius.zero,
          ),
          child: Text(
            text,
            style: t.type.label.copyWith(color: p.hudForeground),
          ),
        ),
      ),
    );
  }
}

/// 横屏全屏叠层：顶部返回 / 标题 / 更多，底部播放、时间、进度、收藏、分享与倍速。
///
/// 控件是否显示由调用方管理（含自动隐藏与暂停保持）；这里只摆控件。
class VideoLandscapeOverlay extends StatelessWidget {
  const VideoLandscapeOverlay({
    super.key,
    required this.session,
    required this.title,
    this.episodeLabel,
    required this.onExit,
    required this.onMore,
    required this.onToggleFavorite,
    required this.onShare,
    required this.onSeekingChanged,
  });

  final VideoFeedSession session;
  final String title;
  final String? episodeLabel;
  final VoidCallback onExit;
  final VoidCallback onMore;
  final VoidCallback onToggleFavorite;
  final VoidCallback onShare;
  final ValueChanged<bool> onSeekingChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    final duration = session.duration;
    final position = session.position;
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: Column(
            children: [
              Container(
                height: t.metrics.homeHeaderHeight * 2,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [p.topScrim, Colors.transparent],
                  ),
                ),
              ),
              const Spacer(),
              Container(
                height: t.metrics.homeHeaderHeight * 2.5,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [p.bottomScrim, Colors.transparent],
                  ),
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: t.metrics.md,
              vertical: t.metrics.sm,
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    VideoChromeButton(
                      key: const ValueKey('video-landscape-exit'),
                      icon: t.icons.fullscreenExit,
                      label: '退出全屏',
                      onTap: onExit,
                    ),
                    SizedBox(width: t.metrics.xs),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              style: t.type.label.copyWith(color: p.foreground),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (episodeLabel != null) ...[
                            SizedBox(width: t.metrics.sm),
                            Text(
                              episodeLabel!,
                              style: t.type.caption.copyWith(color: p.muted),
                              maxLines: 1,
                            ),
                          ],
                        ],
                      ),
                    ),
                    VideoChromeButton(
                      key: const ValueKey('video-landscape-more'),
                      icon: t.icons.more,
                      label: '更多',
                      onTap: onMore,
                    ),
                  ],
                ),
                const Spacer(),
                Row(
                  children: [
                    VideoChromeButton(
                      key: const ValueKey('video-landscape-play'),
                      icon: session.playing
                          ? t.icons.pauseRounded
                          : (session.completed
                                ? t.icons.replay10
                                : t.icons.playRounded),
                      label: session.playing ? '暂停' : '播放',
                      onTap: () => unawaited(session.togglePlay()),
                    ),
                    SizedBox(width: t.metrics.xs),
                    Text(
                      formatVideoClock(position),
                      style: t.type.caption.copyWith(color: p.foreground),
                    ),
                    SizedBox(width: t.metrics.sm),
                    Expanded(
                      child: VideoSeekBar(
                        key: const ValueKey('video-landscape-seek'),
                        session: session,
                        onInteracting: onSeekingChanged,
                      ),
                    ),
                    SizedBox(width: t.metrics.sm),
                    Text(
                      formatVideoClock(duration),
                      style: t.type.caption.copyWith(color: p.foreground),
                    ),
                  ],
                ),
                SizedBox(height: t.metrics.xs),
                Row(
                  children: [
                    VideoActionRailButton(
                      key: const ValueKey('video-landscape-favorite'),
                      icon: session.isFavorite
                          ? t.icons.favoriteFilled
                          : t.icons.favorite,
                      label: session.isFavorite ? '已收藏' : '收藏',
                      onTap: onToggleFavorite,
                    ),
                    SizedBox(width: t.metrics.md),
                    VideoActionRailButton(
                      key: const ValueKey('video-landscape-share'),
                      icon: t.icons.share,
                      label: '分享',
                      onTap: onShare,
                    ),
                    const Spacer(),
                    VideoChromeButton(
                      key: const ValueKey('video-landscape-speed'),
                      icon: t.icons.speed,
                      label: '倍速',
                      labelText: videoSpeedLabel(session.prefs.speed),
                      showLabel: true,
                      onTap: onMore,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
