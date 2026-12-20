import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';
import 'music_artwork.dart';
import '../session/music_session.dart';

/// 全局迷你播放条：跟随主题浅 / 深色的圆角卡片，显示封面、标题、提示 / 作者、
/// 播放暂停、下一首与细进度条。
class MusicMiniPlayer extends StatelessWidget {
  const MusicMiniPlayer({
    super.key,
    required this.session,
    required this.onOpen,
    this.floating = false,
  });

  final MusicPlaybackSession session;
  final VoidCallback onOpen;

  /// 二级页面浮在底部时使用；首页壳层贴底部导航使用。
  final bool floating;

  static double _lineHeight(TextStyle style) =>
      (style.fontSize ?? 0) * (style.height ?? 1.2);

  static double barHeight(ThemeTokens t) {
    final textHeight =
        _lineHeight(t.type.body) +
        _lineHeight(t.type.caption) +
        t.metrics.xs / 2 +
        t.metrics.border +
        t.metrics.xs * 2;
    final controlHeight = t.metrics.buttonHeight + t.metrics.sm;
    return math.max(controlHeight, textHeight);
  }

  static double heightFor(ThemeTokens t) => barHeight(t) + t.metrics.xs * 2;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final t = context.tokens;
        final m = t.music;
        final track = session.currentTrack;
        if (track == null) return const SizedBox.shrink();
        final totalMs = session.duration.inMilliseconds;
        final fraction = totalMs > 0
            ? (session.position.inMilliseconds / totalMs).clamp(0.0, 1.0)
            : 0.0;
        final subtitle =
            session.notice ??
            (session.error != null ? session.error! : track.secondaryLine);
        final subtitleColor = session.notice != null
            ? m.played
            : session.error != null
            ? m.error
            : m.muted;
        final coverSize = barHeight(t) - t.metrics.sm * 2;
        final progressHeight = math.max(t.metrics.border, t.metrics.xs / 2);
        final card = Container(
          key: const ValueKey('music-mini-player'),
          height: barHeight(t),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: m.sheet,
            borderRadius: t.metrics.panelRadius,
            border: Border.all(color: m.outline, width: t.metrics.border / 2),
            boxShadow: [
              if (floating && !t.metrics.flat && t.metrics.shadow > 0)
                BoxShadow(
                  color: m.shadow,
                  offset: Offset(t.metrics.shadow, t.metrics.shadow),
                ),
            ],
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.only(
                    left: t.metrics.sm,
                    right: t.metrics.xs,
                    bottom: progressHeight,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onOpen,
                          child: Row(
                            children: [
                              MusicArtwork(
                                track: track,
                                size: coverSize,
                                radius: t.metrics.thumbRadius,
                              ),
                              SizedBox(width: t.metrics.sm),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      track.displayTitle,
                                      style: t.type.body.copyWith(
                                        color: m.foreground,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    SizedBox(height: t.metrics.xs / 2),
                                    Text(
                                      subtitle,
                                      style: t.type.caption.copyWith(
                                        color: subtitleColor,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      _MiniIconButton(
                        key: const ValueKey('mini-play'),
                        icon: session.error != null
                            ? t.icons.refresh
                            : (session.playing ? t.icons.pause : t.icons.play),
                        label: session.error != null
                            ? '重试'
                            : (session.playing ? '暂停' : '播放'),
                        color: session.error != null ? m.error : m.foreground,
                        onTap: session.error != null
                            ? () => unawaited(session.retry())
                            : () => unawaited(session.togglePlay()),
                      ),
                      _MiniIconButton(
                        key: const ValueKey('mini-next'),
                        icon: t.icons.skipNext,
                        label: '下一首',
                        color: m.foreground,
                        onTap: () => unawaited(session.skipNext()),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: progressHeight,
                child: ColoredBox(
                  color: m.track,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: fraction,
                      heightFactor: 1,
                      child: ColoredBox(color: m.played),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
        // 根级浮层不在 Scaffold / Material 里，缺少 Material 祖先时 Text 会继承
        // MaterialApp 的调试文本样式（红色 / 黄色双下划线 / w900），这里自带一层透明 Material。
        return Padding(
          padding: EdgeInsets.symmetric(
            horizontal: t.metrics.sm,
            vertical: t.metrics.xs,
          ),
          child: Material(type: MaterialType.transparency, child: card),
        );
      },
    );
  }
}

class _MiniIconButton extends StatelessWidget {
  const _MiniIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final ThemeIcon icon;
  final String label;
  final Color color;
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
            child: PixelIcon(icon, size: t.metrics.icon, color: color),
          ),
        ),
      ),
    );
  }
}
