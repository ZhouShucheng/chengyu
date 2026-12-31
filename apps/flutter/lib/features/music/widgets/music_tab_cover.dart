import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../ui/ui.dart';
import '../session/music_track.dart';
import 'music_artwork.dart';

/// 底部「音乐」标签前的小封面：有当前曲用封面，无曲 / 无封面回退主题化音符占位。
///
/// [feedPlaying] 为 true 时（仿汽水推荐流正在播放、且封面显示在其他 tab 的
/// 底栏上）在封面中央叠加三条随播放律动的圆角竖条；普通播放器点播不走这里。
class MusicTabCover extends StatelessWidget {
  const MusicTabCover({
    super.key,
    this.track,
    this.soda = false,
    this.feedPlaying = false,
  });

  final MusicTrack? track;

  /// 仿汽水悬浮底栏使用 `soda` 配色，普通页面沿用经典音乐配色。
  final bool soda;

  /// 推荐流正在播放：显示封面的均衡器提示。
  final bool feedPlaying;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final size = t.metrics.tabBarCoverSize;
    final radius = t.metrics.tabCoverRadius;
    final background = soda ? t.soda.surfaceAlt : t.music.surfaceAlt;
    final borderColor = soda ? t.soda.outline : t.music.outline;
    final placeholderColor = soda ? t.soda.muted : t.music.muted;
    final current = track;
    final Widget cover;
    if (current != null) {
      cover = MusicArtwork(
        key: const ValueKey('music-tab-cover'),
        track: current,
        size: size,
        radius: radius,
        background: background,
        borderColor: borderColor,
        placeholderColor: placeholderColor,
      );
    } else {
      cover = Container(
        key: const ValueKey('music-tab-cover'),
        width: size,
        height: size,
        alignment: Alignment.center,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: background,
          borderRadius: radius,
          border: Border.all(color: borderColor, width: t.metrics.border / 2),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final side = constraints.biggest.shortestSide;
            return PixelIcon(
              t.icons.music,
              size: side.isFinite && side > 0
                  ? side * 0.55
                  : t.metrics.iconSmall,
              color: placeholderColor,
            );
          },
        ),
      );
    }
    if (!feedPlaying) return cover;
    final sodaTokens = t.soda;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          cover,
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: sodaTokens.tabEqualizerScrim,
                borderRadius: radius,
              ),
            ),
          ),
          Center(
            child: _MusicTabEqualizer(
              key: const ValueKey('music-tab-equalizer'),
              barWidth: sodaTokens.tabEqualizerBarWidth,
              gap: sodaTokens.tabEqualizerGap,
              minHeight: sodaTokens.tabEqualizerMinHeight,
              maxHeight: sodaTokens.tabEqualizerMaxHeight,
              period: sodaTokens.tabEqualizerPeriod,
              color: sodaTokens.tabEqualizerColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// 封面上的三条圆角均衡器竖条：错开相位循环起伏；减少动画时停在固定形态。
class _MusicTabEqualizer extends StatefulWidget {
  const _MusicTabEqualizer({
    super.key,
    required this.barWidth,
    required this.gap,
    required this.minHeight,
    required this.maxHeight,
    required this.period,
    required this.color,
  });

  final double barWidth;
  final double gap;
  final double minHeight;
  final double maxHeight;
  final Duration period;
  final Color color;

  @override
  State<_MusicTabEqualizer> createState() => _MusicTabEqualizerState();
}

class _MusicTabEqualizerState extends State<_MusicTabEqualizer>
    with SingleTickerProviderStateMixin {
  static const List<double> _barPhases = <double>[0, 2.1, 4.2];

  late final AnimationController _phase = AnimationController(vsync: this);
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final t = context.tokens;
    _reduceMotion = MotionScope.maybeOf(context)?.reduceMotion ?? false;
    final period = t.soda.tabEqualizerPeriod;
    final changed = _phase.duration != period;
    if (changed) _phase.duration = period;
    if (_reduceMotion) {
      _phase.stop();
      _phase.value = 0;
    } else if (changed && _phase.isAnimating) {
      _phase.stop();
    }
    _sync();
  }

  void _sync() {
    if (_reduceMotion) return;
    final period = _phase.duration;
    if (period == null || period <= Duration.zero) return;
    if (!_phase.isAnimating) _phase.repeat();
  }

  @override
  void dispose() {
    _phase.dispose();
    super.dispose();
  }

  double _heightFor(int index, double phase) {
    final wave = (math.sin(phase * 2 * math.pi + _barPhases[index]) + 1) / 2;
    return widget.minHeight + (widget.maxHeight - widget.minHeight) * wave;
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _phase,
        builder: (context, _) {
          final phase = _reduceMotion ? 0.0 : _phase.value;
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              for (var i = 0; i < _barPhases.length; i += 1) ...[
                if (i > 0) SizedBox(width: widget.gap),
                Container(
                  key: ValueKey('music-tab-equalizer-bar-$i'),
                  width: widget.barWidth,
                  height: _heightFor(i, phase),
                  decoration: BoxDecoration(
                    color: widget.color,
                    borderRadius: BorderRadius.circular(widget.barWidth / 2),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
