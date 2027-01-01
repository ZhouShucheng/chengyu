import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../recipe/motion_recipe.dart';
import 'motion_effect_kind.dart';

/// 一次性粒子效果层：烟花 / 飘雪。
///
/// 只读 [recipe] 的事件效果与参数，颜色跟随当前主题 token；由
/// [buildMotionEffect]、特殊位置点击反馈与全屏点击反馈共用。
class MotionParticleLayer extends StatelessWidget {
  const MotionParticleLayer({
    super.key,
    required this.recipe,
    required this.progress,
    this.origin,
  });

  final MotionRecipe recipe;

  /// 已过曲线 / 步进的视觉进度（0–1），不再重复应用 recipe.progress。
  final double progress;

  /// 画布坐标系内的中心点；为空时使用画布中心。
  final Offset? origin;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final count = recipe.param('count', 12).round().clamp(4, 32);
    final spread = recipe.param('spread', 1).clamp(0.4, 2.0).toDouble();
    return IgnorePointer(
      child: CustomPaint(
        painter: MotionParticlePainter(
          effect: recipe.effect,
          progress: progress.clamp(0.0, 1.0),
          count: count,
          spread: spread,
          origin: origin,
          accent: t.colors.accent,
          text: t.colors.text,
          radius: t.metrics.xl * 2 + t.metrics.md,
          unit: t.metrics.xs,
        ),
      ),
    );
  }
}

/// 烟花 / 飘雪粒子绘制。所有位置由进度与确定性散列推导，跨帧稳定不抖动。
class MotionParticlePainter extends CustomPainter {
  const MotionParticlePainter({
    required this.effect,
    required this.progress,
    required this.count,
    required this.spread,
    required this.origin,
    required this.accent,
    required this.text,
    required this.radius,
    required this.unit,
  });

  final MotionEffectKind effect;
  final double progress;
  final int count;
  final double spread;
  final Offset? origin;
  final Color accent;
  final Color text;
  final double radius;
  final double unit;

  double _hash(int index, int salt) {
    final value = math.sin((index + 1) * 12.9898 + salt * 78.233) * 43758.5453;
    return value - value.floorToDouble();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    if (size.isEmpty && origin == null) return;
    final center = origin ?? Offset(size.width / 2, size.height / 2);
    switch (effect) {
      case MotionEffectKind.fireworks:
        _paintFireworks(canvas, center);
      case MotionEffectKind.snow:
        _paintSnow(canvas, center);
      default:
        break;
    }
  }

  void _paintFireworks(Canvas canvas, Offset center) {
    final p = progress;
    final eased = Curves.easeOutCubic.transform(p);
    final appear = (p / 0.12).clamp(0.0, 1.0);
    final alphaBase = appear * (1 - p).clamp(0.0, 1.0);
    if (alphaBase <= 0.01) return;
    final glow = Paint()..isAntiAlias = true;
    final core = Paint()..isAntiAlias = true;
    final trail = Paint()
      ..isAntiAlias = true
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final gravity = radius * 0.38 * spread * p * p;
    final baseDistance = radius * spread;
    for (var i = 0; i < count; i += 1) {
      final angle = (i / count) * math.pi * 2 + (_hash(i, 1) - 0.5) * 0.9;
      final speed = 0.55 + 0.45 * _hash(i, 2);
      final distance = baseDistance * speed * eased;
      final dir = Offset(math.cos(angle), math.sin(angle));
      final pos = center + dir * distance + Offset(0, gravity);
      final prevT = (eased - 0.16).clamp(0.0, 1.0);
      final prev =
          center +
          dir * (baseDistance * speed * prevT) +
          Offset(0, gravity * prevT * prevT);
      final color = i.isEven ? accent : text;
      final alpha = (alphaBase * (0.7 + 0.3 * _hash(i, 3))).clamp(0.0, 1.0);
      final dot = unit * (0.55 + 0.45 * _hash(i, 4)) * (0.85 + 0.3 * spread);
      glow.color = color.withValues(alpha: alpha * 0.18);
      core.color = color.withValues(alpha: alpha);
      trail
        ..color = color.withValues(alpha: alpha * 0.55)
        ..strokeWidth = math.max(1.0, dot * 0.55);
      canvas.drawCircle(pos, dot * 2.4, glow);
      canvas.drawLine(prev, pos, trail);
      canvas.drawCircle(pos, dot, core);
    }
  }

  void _paintSnow(Canvas canvas, Offset center) {
    final p = progress;
    final appear = (p / 0.16).clamp(0.0, 1.0);
    final disappear = ((1 - p) / 0.35).clamp(0.0, 1.0);
    final alphaBase = appear * disappear;
    if (alphaBase <= 0.01) return;
    final paint = Paint()..isAntiAlias = true;
    final stroke = Paint()
      ..isAntiAlias = true
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final fall = radius * 2.4 * spread;
    final width = radius * 2.1 * spread;
    for (var i = 0; i < count; i += 1) {
      final startY =
          center.dy -
          radius * 1.05 * spread +
          (_hash(i, 2) - 0.5) * radius * 0.7;
      final y = startY + fall * p * (0.7 + 0.3 * _hash(i, 3));
      final sway =
          math.sin(p * math.pi * 2 + _hash(i, 4) * math.pi * 2) *
          unit *
          1.2 *
          spread;
      final x = center.dx + (_hash(i, 1) - 0.5) * width + sway;
      final pos = Offset(x, y);
      final color = i % 4 == 0 ? accent : text;
      final alpha = (alphaBase * (0.55 + 0.45 * _hash(i, 5))).clamp(0.0, 1.0);
      final dot = unit * (0.45 + 0.35 * _hash(i, 6));
      paint.color = color.withValues(alpha: alpha);
      canvas.drawCircle(pos, dot, paint);
      if (_hash(i, 7) > 0.55) {
        stroke
          ..color = color.withValues(alpha: alpha * 0.7)
          ..strokeWidth = math.max(1.0, dot * 0.45);
        canvas.drawLine(
          pos + Offset(-dot * 1.8, 0),
          pos + Offset(dot * 1.8, 0),
          stroke,
        );
        canvas.drawLine(
          pos + Offset(0, -dot * 1.8),
          pos + Offset(0, dot * 1.8),
          stroke,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant MotionParticlePainter oldDelegate) =>
      oldDelegate.effect != effect ||
      oldDelegate.progress != progress ||
      oldDelegate.count != count ||
      oldDelegate.spread != spread ||
      oldDelegate.origin != origin ||
      oldDelegate.accent != accent ||
      oldDelegate.text != text ||
      oldDelegate.radius != radius ||
      oldDelegate.unit != unit;
}
