import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../runtime/motion_scope.dart';
import 'motion_effect_kind.dart';

/// 按 `backgroundAmbient` 配方效果渲染环境背景层（星点 / 雨滴 / 光点）。
class PixelAmbientBackdrop extends StatelessWidget {
  const PixelAmbientBackdrop({
    super.key,
    required this.effect,
    required this.motion,
  });

  final MotionEffectKind effect;
  final AppBackdropMotion motion;

  @override
  Widget build(BuildContext context) {
    return switch (effect) {
      MotionEffectKind.starfield => PixelStarfield(
        key: ValueKey<String>('starfield-${motion.seed}'),
        motion: motion,
      ),
      MotionEffectKind.rain => PixelRain(
        key: ValueKey<String>('rain-${motion.seed}'),
        motion: motion,
      ),
      MotionEffectKind.bubbles => PixelBubbles(
        key: ValueKey<String>('bubbles-${motion.seed}'),
        motion: motion,
      ),
      _ => const SizedBox.shrink(),
    };
  }
}

/// 主题没有配置 `backgroundMotion` 但自定义预设选了环境背景效果时的兜底参数。
AppBackdropMotion fallbackBackdropMotion(ThemeTokens tokens) =>
    AppBackdropMotion(
      stars: 28,
      twinkle: 0.6,
      speed: 1,
      drift: 0.04,
      minSize: 0.8,
      maxSize: 2.4,
      colors: [tokens.colors.text, tokens.colors.accent],
      glow: 0.35,
      seed: 1,
    );

/// 主题背景的星点动效：位置、颜色、大小全部来自 [AppBackdropMotion]。
///
/// 由 `backgroundAmbient` 事件配方的星点效果启用，参数来自主题的
/// `backgroundMotion`；开启减少动画或系统关闭动画时保持静态星点。
class PixelStarfield extends StatelessWidget {
  const PixelStarfield({super.key, required this.motion});

  final AppBackdropMotion motion;

  @override
  Widget build(BuildContext context) {
    return _AmbientLayer(
      motion: motion,
      painterBuilder: (particles, motion, time, reduceMotion) =>
          _StarfieldPainter(
            stars: particles,
            motion: motion,
            time: time,
            reduceMotion: reduceMotion,
          ),
    );
  }
}

/// 背景雨滴：细线从上方落下，参数复用 [AppBackdropMotion]。
class PixelRain extends StatelessWidget {
  const PixelRain({super.key, required this.motion});

  final AppBackdropMotion motion;

  @override
  Widget build(BuildContext context) {
    return _AmbientLayer(
      motion: motion,
      painterBuilder: (particles, motion, time, reduceMotion) => _RainPainter(
        drops: particles,
        motion: motion,
        time: time,
        reduceMotion: reduceMotion,
      ),
    );
  }
}

/// 背景光点上浮：圆点缓慢上升并轻微摆动，参数复用 [AppBackdropMotion]。
class PixelBubbles extends StatelessWidget {
  const PixelBubbles({super.key, required this.motion});

  final AppBackdropMotion motion;

  @override
  Widget build(BuildContext context) {
    return _AmbientLayer(
      motion: motion,
      painterBuilder: (particles, motion, time, reduceMotion) =>
          _BubblesPainter(
            bubbles: particles,
            motion: motion,
            time: time,
            reduceMotion: reduceMotion,
          ),
    );
  }
}

/// 共享的粒子驱动层：单调时间轴、减少动画静止与种子刷新。
class _AmbientLayer extends StatefulWidget {
  const _AmbientLayer({required this.motion, required this.painterBuilder});

  final AppBackdropMotion motion;
  final CustomPainter Function(
    List<_Star> particles,
    AppBackdropMotion motion,
    ValueNotifier<double> time,
    bool reduceMotion,
  )
  painterBuilder;

  @override
  State<_AmbientLayer> createState() => _AmbientLayerState();
}

class _AmbientLayerState extends State<_AmbientLayer>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<double> _time = ValueNotifier<double>(0);
  late List<_Star> _particles;
  bool _reduceMotion = false;
  double _base = 0;

  @override
  void initState() {
    super.initState();
    _particles = _seedStars(widget.motion);
    _ticker = createTicker((elapsed) {
      _time.value =
          _base + elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    })..start();
  }

  @override
  void didUpdateWidget(_AmbientLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.motion == widget.motion) return;
    _particles = _seedStars(widget.motion);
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
          painter: widget.painterBuilder(
            _particles,
            widget.motion,
            _time,
            _reduceMotion,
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

class _RainPainter extends CustomPainter {
  _RainPainter({
    required this.drops,
    required this.motion,
    required this.time,
    required this.reduceMotion,
  }) : super(repaint: time);

  final List<_Star> drops;
  final AppBackdropMotion motion;
  final ValueNotifier<double> time;
  final bool reduceMotion;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final progress = reduceMotion ? 0.0 : time.value * motion.speed;
    final paint = Paint()..strokeCap = StrokeCap.butt;

    for (final drop in drops) {
      final fall = progress * (0.35 + drop.driftRate * 0.5) / 3;
      var y = drop.y + fall;
      y -= y.floorToDouble();
      final x = drop.x * size.width;
      final top = y * size.height;
      final length =
          size.height * 0.025 * (0.6 + drop.size / (motion.maxSize + 0.1));
      var alpha = drop.alpha;
      if (!reduceMotion) {
        alpha *=
            0.7 +
            0.3 *
                math.sin(
                  (drop.phase + progress * drop.twinkleRate / 3) * 2 * math.pi,
                );
      }
      if (alpha <= 0.015) continue;
      final color = motion.colors[drop.color];
      paint
        ..color = color.withValues(alpha: alpha.clamp(0.0, 1.0))
        ..strokeWidth = math.max(1.0, drop.size * 0.45)
        ..isAntiAlias = false;
      canvas.drawLine(Offset(x, top), Offset(x, top + length), paint);
    }
  }

  @override
  bool shouldRepaint(_RainPainter old) =>
      old.reduceMotion != reduceMotion ||
      old.motion != motion ||
      old.drops != drops;
}

class _BubblesPainter extends CustomPainter {
  _BubblesPainter({
    required this.bubbles,
    required this.motion,
    required this.time,
    required this.reduceMotion,
  }) : super(repaint: time);

  final List<_Star> bubbles;
  final AppBackdropMotion motion;
  final ValueNotifier<double> time;
  final bool reduceMotion;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final progress = reduceMotion ? 0.0 : time.value * motion.speed;
    final paint = Paint();
    final halo = Paint();

    for (final bubble in bubbles) {
      final rise = progress * (0.25 + bubble.driftRate * 0.4) / 4;
      var y = bubble.y - rise;
      y -= y.floorToDouble();
      final wobble = reduceMotion
          ? 0.0
          : math.sin(
              (bubble.phase + progress * bubble.twinkleRate / 3) * 2 * math.pi,
            );
      final x =
          (bubble.x + wobble * 0.012 * (1 + motion.drift * 6)) * size.width;
      final center = Offset(x, y * size.height);
      var alpha = bubble.alpha;
      if (!reduceMotion) {
        alpha *=
            0.65 +
            0.35 *
                math.sin(
                  (bubble.phase + progress * bubble.twinkleRate / 2.5) *
                      2 *
                      math.pi,
                );
      }
      if (alpha <= 0.015) continue;
      final color = motion.colors[bubble.color];
      if (motion.glow > 0) {
        halo.color = color.withValues(alpha: alpha * motion.glow * 0.22);
        canvas.drawCircle(center, bubble.size * 2.6, halo);
      }
      paint.color = color.withValues(alpha: alpha.clamp(0.0, 1.0));
      canvas.drawCircle(center, bubble.size * 0.85, paint);
    }
  }

  @override
  bool shouldRepaint(_BubblesPainter old) =>
      old.reduceMotion != reduceMotion ||
      old.motion != motion ||
      old.bubbles != bubbles;
}
