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
    final p = t.player;
    if (session.status == VideoFeedStatus.error) {
      return _buildError(context, t);
    }
    final controller = session.controller;
    if (controller == null) {
      return Center(child: Text('加载中…', style: p.type.meta));
    }
    final view = controller.buildVideoView(context);
    final aspect = controller.aspectRatio;
    if (aspect == null || aspect <= 0) return view;
    final size = MediaQuery.sizeOf(context);
    final portraitViewport = size.height >= size.width;
    // 竖屏片默认铺满整屏，让顶部 / 底部控件直接浮在视频上；
    // 横屏片在竖屏页保持完整显示（不裁两侧），下方仍给「全屏观看」。
    final fit =
        portraitViewport &&
            isLandscapeVideoAspect(aspect) &&
            prefs.fit == VideoFitMode.cover
        ? VideoFitMode.contain
        : prefs.fit;
    switch (fit) {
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
    final p = t.player;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(t.metrics.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PixelIcon(
              t.icons.info,
              size: t.metrics.actionButtonHeight,
              color: p.error,
            ),
            SizedBox(height: t.metrics.md),
            Text(
              session.error ?? '播放失败了。',
              style: p.type.meta,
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
    final p = t.player;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(t.metrics.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PixelIcon(
              t.icons.movie,
              size: t.metrics.actionButtonHeight,
              color: p.muted,
            ),
            SizedBox(height: t.metrics.md),
            Text(
              series.title,
              style: p.type.heading,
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

/// 竖屏播放器顶部 / 底部渐变遮罩：用 Positioned 贴边，矮窗口也不溢出。
class VideoPortraitScrims extends StatelessWidget {
  const VideoPortraitScrims({
    super.key,
    required this.topHeight,
    required this.bottomHeight,
  });

  final double topHeight;
  final double bottomHeight;

  @override
  Widget build(BuildContext context) {
    final p = context.tokens.player;
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              height: topHeight,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [p.topScrim, Colors.transparent],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              height: bottomHeight,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [p.bottomScrim, Colors.transparent],
                ),
              ),
            ),
          ),
        ],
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
      size: iconSize ?? p.chromeIconSize,
      color: p.foreground,
      shadows: p.iconShadows,
    );
    final child = showLabel
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              SizedBox(width: t.metrics.xs),
              Text(labelText ?? label, style: p.type.chromeLabel),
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
            minWidth: p.chromeTouchSize,
            minHeight: p.chromeTouchSize,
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

/// 红果式纯白操作按钮：透明底、实心纯白大图标、下面一行白色粗字。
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
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: p.actionTouchSize,
            minHeight: p.actionTouchSize,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: t.metrics.xs,
              vertical: t.metrics.xs / 2,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                PixelIcon(
                  icon,
                  size: p.actionIconSize,
                  color: p.foreground,
                  shadows: p.iconShadows,
                ),
                SizedBox(height: t.metrics.xs / 2),
                Text(
                  label,
                  style: p.type.actionLabel,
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

/// 视频画面上的半透明深色标签（集数、路径 / 时长 / 分辨率等）。
class VideoPlayerTag extends StatelessWidget {
  const VideoPlayerTag(this.label, {super.key, this.style});

  final String label;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = t.player;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: t.metrics.sm,
        vertical: t.metrics.xs / 2,
      ),
      decoration: BoxDecoration(
        color: p.tagBackground,
        borderRadius:
            t.metrics.chipRadius ?? t.metrics.badgeRadius ?? BorderRadius.zero,
      ),
      child: Text(
        label,
        style: style ?? p.type.tag,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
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
            minHeight: p.chromeTouchSize,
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
                  style: p.type.heading,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: t.metrics.xs / 2),
                Text(
                  sourceName,
                  key: const ValueKey('video-source-name'),
                  style: p.type.sourceName,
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
                size: p.chromeIconSize - t.metrics.xs,
                color: p.foreground,
                shadows: p.iconShadows,
              ),
              SizedBox(width: t.metrics.xs),
              Text('全屏观看', style: p.type.chromeLabel),
            ],
          ),
        ),
      ),
    );
  }
}

/// 中央播放 / 重播按钮：红果式纯白实心播放三角，无深色圆底 / 描边。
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
        child: PixelIcon(
          replay ? t.icons.replay10 : t.icons.playRounded,
          size: p.centerPlaySize,
          color: p.foreground,
          shadows: p.iconShadows,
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
          child: Text(text, style: p.type.hud),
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
                              style: p.type.heading,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (episodeLabel != null) ...[
                            SizedBox(width: t.metrics.sm),
                            Text(
                              episodeLabel!,
                              style: p.type.meta,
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
                    Text(formatVideoClock(position), style: p.type.time),
                    SizedBox(width: t.metrics.sm),
                    Expanded(
                      child: VideoSeekBar(
                        key: const ValueKey('video-landscape-seek'),
                        session: session,
                        onInteracting: onSeekingChanged,
                      ),
                    ),
                    SizedBox(width: t.metrics.sm),
                    Text(formatVideoClock(duration), style: p.type.time),
                  ],
                ),
                SizedBox(height: t.metrics.xs),
                Row(
                  children: [
                    VideoActionRailButton(
                      key: const ValueKey('video-landscape-favorite'),
                      icon: t.icons.favoriteFilled,
                      label: session.isFavorite ? '已收藏' : '收藏',
                      onTap: onToggleFavorite,
                    ),
                    SizedBox(width: t.metrics.md),
                    VideoActionRailButton(
                      key: const ValueKey('video-landscape-share'),
                      icon: t.icons.shareFilled,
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
