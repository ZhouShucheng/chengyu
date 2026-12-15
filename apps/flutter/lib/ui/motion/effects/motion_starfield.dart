import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../runtime/motion_scope.dart';

/// 主题背景的星点动效：位置、颜色、大小全部来自 [AppBackdropMotion]。
///
/// 由 `backgroundAmbient` 事件配方的星点效果启用，参数来自主题的
/// `backgroundMotion`；开启减少动画或系统关闭动画时保持静态星点。
class PixelStarfield extends StatefulWidget {
  const PixelStarfield({super.key, required this.motion});

  final AppBackdropMotion motion;

  @override
  State<PixelStarfield> createState() => _PixelStarfieldState();
}

class _PixelStarfieldState extends State<PixelStarfield>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;

  /// 单调递增的秒数：不做周期性回零，闪烁与漂移在循环边界不会跳。
  final ValueNotifier<double> _time = ValueNotifier<double>(0);
  late List<_Star> _stars;
  bool _reduceMotion = false;
  double _base = 0;

  @override
  void initState() {
    super.initState();
    _stars = _seedStars(widget.motion);
    _ticker = createTicker((elapsed) {
      _time.value =
          _base + elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    })..start();
  }

  @override
  void didUpdateWidget(PixelStarfield oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.motion == widget.motion) return;
    _stars = _seedStars(widget.motion);
    if (_ticker.isActive) _ticker.stop();
    _base = 0;
    _time.value = 0;
    _syncTicker();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion =
        (MotionScope.maybeOf(context)?.reduceMotion ?? false) ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    // 首次依赖变化也必须走一次，否则 Ticker 永远不会启动。
    _syncTicker();
  }

  void _syncTicker() {
    if (_reduceMotion) {
      if (_ticker.isActive) {
        _base = _time.value;
        _ticker.stop();
      }
      return;
    }
    if (!_ticker.isActive) _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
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
            time: _time,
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
      alpha: 0.45 + next() * 0.55,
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
    required this.time,
    required this.reduceMotion,
  }) : super(repaint: time);

  final List<_Star> stars;
  final AppBackdropMotion motion;
  final ValueNotifier<double> time;
  final bool reduceMotion;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final progress = reduceMotion ? 0.0 : time.value * motion.speed;
    final core = Paint();
    final halo = Paint();

    for (final star in stars) {
      // 12 秒作为漂移的基准周期；ticker 单调递增，没有全局回零。
      final drift = progress * motion.drift * star.driftRate / 12;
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
                  (star.phase + progress * star.twinkleRate / 4) * 2 * math.pi,
                );
        alpha *= 1 - motion.twinkle + motion.twinkle * wave;
      }
      if (alpha <= 0.015) continue;

      final color = motion.colors[star.color];
      if (motion.glow > 0) {
        halo.color = color.withValues(alpha: alpha * motion.glow * 0.16);
        canvas.drawCircle(Offset(x, dy), star.size * 3.4, halo);
      }
      // 小星点关闭抗锯齿，避免糊成一团；大星点保留圆润边缘。
      core.isAntiAlias = star.size >= 1.2;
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
