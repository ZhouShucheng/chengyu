import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// 主题背景的星点动效：位置、颜色、大小全部来自 [AppBackdropMotion]。
///
/// 只在主题配置了 `backgroundMotion` 时由 [CheckerBackground] 叠加；
/// 关闭系统动画（`MediaQuery.disableAnimations`）时保持静态星点。
class PixelStarfield extends StatefulWidget {
  const PixelStarfield({super.key, required this.motion});

  final AppBackdropMotion motion;

  @override
  State<PixelStarfield> createState() => _PixelStarfieldState();
}

class _PixelStarfieldState extends State<PixelStarfield>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late List<_Star> _stars;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _stars = _seedStars(widget.motion);
    _controller = AnimationController(
      vsync: this,
      duration: widget.motion.cycle,
    )..repeat();
  }

  @override
  void didUpdateWidget(PixelStarfield oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.motion == widget.motion) return;
    _stars = _seedStars(widget.motion);
    _controller.duration = widget.motion.cycle;
    if (!_reduceMotion) _controller.repeat();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce == _reduceMotion) return;
    _reduceMotion = reduce;
    if (reduce) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _StarfieldPainter(
            stars: _stars,
            motion: widget.motion,
            animation: _controller,
            reduceMotion: _reduceMotion,
          ),
        ),
      ),
    );
  }
}

class _Star {
  const _Star({
    required this.x,
    required this.y,
    required this.size,
    required this.alpha,
    required this.phase,
    required this.twinkleRate,
    required this.driftRate,
    required this.color,
  });

  final double x;
  final double y;
  final double size;
  final double alpha;
  final double phase;
  final double twinkleRate;
  final double driftRate;
  final int color;
}

List<_Star> _seedStars(AppBackdropMotion motion) {
  var state = motion.seed;
  double next() {
    state = (state * 1664525 + 1013904223) & 0x7fffffff;
    return state / 0x7fffffff;
  }

  final colors = motion.colors.length;
  return List<_Star>.generate(motion.stars, (_) {
    return _Star(
      x: next(),
      y: next(),
      size: motion.minSize + next() * (motion.maxSize - motion.minSize),
      alpha: 0.35 + next() * 0.6,
      phase: next(),
      twinkleRate: 0.5 + next() * 1.8,
      driftRate: 0.4 + next() * 1.4,
      color: (next() * colors).floor().clamp(0, colors - 1),
    );
  }, growable: false);
}

class _StarfieldPainter extends CustomPainter {
  _StarfieldPainter({
    required this.stars,
    required this.motion,
    required this.animation,
    required this.reduceMotion,
  }) : super(repaint: animation);

  final List<_Star> stars;
  final AppBackdropMotion motion;
  final Animation<double> animation;
  final bool reduceMotion;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final progress = animation.value;
    final core = Paint();
    final halo = Paint();

    for (final star in stars) {
      final drift = reduceMotion
          ? 0.0
          : progress * motion.drift * star.driftRate;
      var y = star.y - drift;
      y -= y.floorToDouble();
      final x = star.x * size.width;
      final dy = y * size.height;

      var alpha = star.alpha;
      if (!reduceMotion) {
        final wave =
            0.5 +
            0.5 *
                math.sin(
                  (star.phase + progress * star.twinkleRate) * 2 * math.pi,
                );
        alpha *= 1 - motion.twinkle + motion.twinkle * wave;
      }
      if (alpha <= 0.015) continue;

      final color = motion.colors[star.color];
      if (motion.glow > 0) {
        halo.color = color.withValues(alpha: alpha * motion.glow * 0.16);
        canvas.drawCircle(Offset(x, dy), star.size * 3.4, halo);
      }
      core.color = color.withValues(alpha: alpha.clamp(0.0, 1.0));
      canvas.drawCircle(Offset(x, dy), star.size, core);
    }
  }

  @override
  bool shouldRepaint(_StarfieldPainter old) =>
      old.reduceMotion != reduceMotion ||
      old.motion != motion ||
      old.stars != stars;
}
