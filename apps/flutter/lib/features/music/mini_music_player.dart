import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'music_artwork.dart';
import 'music_session.dart';

/// 全局迷你播放条：显示封面、标题、提示 / 作者、播放暂停、下一首与细进度条。
class MusicMiniPlayer extends StatelessWidget {
  const MusicMiniPlayer({
    super.key,
    required this.session,
    required this.onOpen,
    this.floating = false,
  });

  final MusicPlaybackSession session;
  final VoidCallback onOpen;

  /// 二级页面浮在底部时使用圆角与外边距；首页壳层贴底部导航使用通栏。
  final bool floating;

  static double barHeight(ThemeTokens t) =>
      t.metrics.buttonHeight + t.metrics.sm;

  static double heightFor(ThemeTokens t) => barHeight(t);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final t = context.tokens;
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
            ? t.player.played
            : session.error != null
            ? t.player.error
            : t.player.muted;
        final coverSize = barHeight(t) - t.metrics.sm;
        final bar = Container(
          key: const ValueKey('music-mini-player'),
          height: barHeight(t),
          clipBehavior: floating ? Clip.antiAlias : Clip.none,
          decoration: BoxDecoration(
            color: t.player.sheet,
            borderRadius: floating
                ? BorderRadius.circular(t.metrics.radiusPanel)
                : null,
            border: Border(
              top: BorderSide(
                color: t.player.track,
                width: t.metrics.border / 2,
              ),
            ),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.only(left: t.metrics.sm),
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
                                        color: t.player.foreground,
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
                        onTap: session.error != null
                            ? () => unawaited(session.retry())
                            : () => unawaited(session.togglePlay()),
                      ),
                      _MiniIconButton(
                        key: const ValueKey('mini-next'),
                        icon: t.icons.skipNext,
                        label: '下一首',
                        onTap: () => unawaited(session.skipNext()),
                      ),
                      SizedBox(width: t.metrics.xs),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: t.metrics.border,
                child: ColoredBox(
                  color: t.player.track,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: fraction,
                      child: ColoredBox(color: t.player.played),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
        if (!floating) return bar;
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: t.metrics.sm),
          child: bar,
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
              size: t.metrics.icon,
              color: t.player.foreground,
            ),
          ),
        ),
      ),
    );
  }
}
