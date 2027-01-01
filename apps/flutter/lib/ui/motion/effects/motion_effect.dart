import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../events/motion_event.dart';
import '../recipe/motion_clip.dart';
import '../recipe/motion_clip_targets.dart';
import '../recipe/motion_recipe.dart';
import '../runtime/motion_clip_runtime.dart';
import '../runtime/motion_scope.dart';
import 'border_perimeter.dart';
import 'motion_effect_kind.dart';
import 'motion_particles.dart';

/// 按已缓动 / 已步进的进度 [t] 渲染一个效果。
///
/// 只动 opacity / transform / size / 裁剪 / 位图切片，不触发布局以外的副作用；
/// 所有效果共用这一个实现，主题只能选效果与调参数。
Widget buildMotionEffect(MotionRecipe recipe, double t, Widget child) {
  final progress = t.clamp(0.0, 1.0);
  switch (recipe.effect) {
    case MotionEffectKind.none:
      return child;
    case MotionEffectKind.fade:
      return Opacity(opacity: progress, child: child);
    case MotionEffectKind.slideFade:
      final dx = recipe.param('dx', 0);
      final dy = recipe.param('dy', 0.02);
      return Opacity(
        opacity: progress,
        child: FractionalTranslation(
          translation: Offset(dx * (1 - progress), dy * (1 - progress)),
          child: child,
        ),
      );
    case MotionEffectKind.scaleFade:
      final start = recipe.param('scale', 0.98);
      return Opacity(
        opacity: progress,
        child: Transform.scale(
          scale: start + (1 - start) * progress,
          child: child,
        ),
      );
    case MotionEffectKind.sizeFade:
      return ClipRect(
        child: SizeTransition(
          sizeFactor: AlwaysStoppedAnimation<double>(progress),
          alignment: Alignment.topCenter,
          child: Opacity(opacity: progress, child: child),
        ),
      );
    case MotionEffectKind.split:
      return _SplitEffect(recipe: recipe, progress: progress, child: child);
    case MotionEffectKind.shatter:
      return _ShatterEffect(recipe: recipe, progress: progress, child: child);
    case MotionEffectKind.dissolve:
      return ClipPath(
        clipper: _DissolveClipper(
          cols: recipe.param('cols', 8).round().clamp(2, 16),
          rows: recipe.param('rows', 6).round().clamp(2, 12),
          progress: progress,
        ),
        child: child,
      );
    case MotionEffectKind.shake:
      final amplitude = recipe.param('amplitude', 0.035);
      final dx =
          math.sin(progress * math.pi * 2 * 3) * (1 - progress) * amplitude;
      return FractionalTranslation(translation: Offset(dx, 0), child: child);
    case MotionEffectKind.fill:
      return FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: progress,
        child: child,
      );
    case MotionEffectKind.press:
      final scale = recipe.param('scale', 0.97);
      return Transform.scale(scale: 1 - (1 - scale) * progress, child: child);
    case MotionEffectKind.lift:
      final scale = recipe.param('scale', 1.04);
      return Transform.scale(scale: 1 + (scale - 1) * progress, child: child);
    case MotionEffectKind.runner:
      return _ProgressRunnerEffect(
        recipe: recipe,
        progress: progress,
        child: child,
      );
    case MotionEffectKind.blocks:
      return _ProgressBlocksEffect(recipe: recipe, progress: progress);
    case MotionEffectKind.squish:
      final stretch = recipe.param('stretch', 0.12);
      return Transform.scale(
        scaleX: 1 + stretch * progress,
        scaleY: 1 - stretch * 0.8 * progress,
        child: child,
      );
    case MotionEffectKind.sink:
      final depth = recipe.param('depth', 0.05);
      return FractionalTranslation(
        translation: Offset(0, depth * progress),
        child: Transform.scale(scale: 1 - depth * 0.6 * progress, child: child),
      );
    case MotionEffectKind.tilt:
      final angle = recipe.param('angle', 4) * math.pi / 180;
      final scale = recipe.param('scale', 1.04);
      return Transform.scale(
        scale: 1 + (scale - 1) * progress,
        child: Transform.rotate(angle: angle * progress, child: child),
      );
    case MotionEffectKind.hover:
      final rise = recipe.param('rise', 0.05);
      final scale = recipe.param('scale', 1.04);
      return FractionalTranslation(
        translation: Offset(0, -rise * progress),
        child: Transform.scale(scale: 1 + (scale - 1) * progress, child: child),
      );
    case MotionEffectKind.pop:
      final scale = recipe.param('scale', 0.08);
      return Transform.scale(
        scale: 1 + scale * math.sin(progress * math.pi),
        child: child,
      );
    case MotionEffectKind.breathe:
      final depth = recipe.param('depth', 0.55);
      final wave = 0.5 - 0.5 * math.cos(progress * math.pi * 2);
      return Opacity(opacity: (1 - depth * wave).clamp(0.0, 1.0), child: child);
    case MotionEffectKind.shimmer:
      return _ShimmerEffect(recipe: recipe, progress: progress, child: child);
    case MotionEffectKind.scan:
      return _ScanEffect(recipe: recipe, progress: progress, child: child);
    case MotionEffectKind.borderPulse:
      return _BorderPulseEffect(
        recipe: recipe,
        progress: progress,
        child: child,
      );
    case MotionEffectKind.fireworks:
    case MotionEffectKind.snow:
      return Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          child,
          Positioned.fill(
            child: MotionParticleLayer(recipe: recipe, progress: progress),
          ),
        ],
      );
    case MotionEffectKind.starfield:
    case MotionEffectKind.rain:
    case MotionEffectKind.bubbles:
      return child;
  }
}

/// 「流光扫过」：主题强调色的柔和光带沿卡片横向循环扫过。
class _ShimmerEffect extends StatelessWidget {
  const _ShimmerEffect({
    required this.recipe,
    required this.progress,
    required this.child,
  });

  final MotionRecipe recipe;
  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final widthFactor = recipe.param('width', 0.3);
    final highlight = t.colors.accent.withValues(alpha: 0.26);
    final clear = t.colors.accent.withValues(alpha: 0);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final bandWidth = width * widthFactor;
        final left = -bandWidth + (width + bandWidth) * progress;
        return ClipRect(
          child: Stack(
            children: [
              child,
              Positioned(
                left: left,
                top: 0,
                bottom: 0,
                width: bandWidth,
                child: IgnorePointer(
                  key: const ValueKey('motion-shimmer-band'),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [clear, highlight, clear],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 「扫描线」：强调色细线自上而下循环扫过卡片。
class _ScanEffect extends StatelessWidget {
  const _ScanEffect({
    required this.recipe,
    required this.progress,
    required this.child,
  });

  final MotionRecipe recipe;
  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final thickness = recipe.param('thickness', 0.06);
    final line = t.colors.accent.withValues(alpha: 0.85);
    final glow = t.colors.accent.withValues(alpha: 0.35);
    return ClipRect(
      child: Stack(
        children: [
          child,
          Positioned.fill(
            child: IgnorePointer(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final height = constraints.maxHeight;
                  final lineHeight = math.max(
                    t.metrics.border,
                    height * thickness,
                  );
                  final top = -lineHeight + (height + lineHeight) * progress;
                  return Stack(
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: top,
                        height: lineHeight,
                        child: DecoratedBox(
                          key: const ValueKey('motion-scan-line'),
                          decoration: BoxDecoration(
                            color: line,
                            boxShadow: [
                              BoxShadow(
                                color: glow,
                                blurRadius: t.metrics.sm,
                                spreadRadius: t.metrics.border,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 「边框流光」：强调色高亮段沿卡片四周循环移动，越靠近头部越粗越亮。
class _BorderPulseEffect extends StatelessWidget {
  const _BorderPulseEffect({
    required this.recipe,
    required this.progress,
    required this.child,
  });

  final MotionRecipe recipe;
  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final baseWidth = math.max(t.metrics.border, 1.0);
    final length = recipe.param('length', 0.32);
    final thickness = recipe.param('thickness', 3.8);
    final radius = t.metrics.panelRadius?.topLeft.x ?? 0;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              key: const ValueKey('motion-border-pulse'),
              painter: _BorderPulsePainter(
                progress: progress,
                frame: t.colors.frame,
                accent: t.colors.accent,
                borderWidth: baseWidth,
                radius: radius,
                lengthFactor: length,
                thickness: thickness,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BorderPulsePainter extends CustomPainter {
  const _BorderPulsePainter({
    required this.progress,
    required this.frame,
    required this.accent,
    required this.borderWidth,
    required this.radius,
    required this.lengthFactor,
    required this.thickness,
  });

  final double progress;
  final Color frame;
  final Color accent;
  final double borderWidth;
  final double radius;
  final double lengthFactor;
  final double thickness;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final inset = borderWidth / 2;
    final rect = Rect.fromLTWH(
      inset,
      inset,
      size.width - borderWidth,
      size.height - borderWidth,
    );
    if (rect.width <= 0 || rect.height <= 0) return;
    final geometry = BorderPerimeter(rect: rect, radius: radius);
    if (geometry.total <= 0) return;
    final highlight = (geometry.total * lengthFactor).clamp(
      0.0,
      geometry.total,
    );
    if (highlight <= 0) return;
    final maxWidth = borderWidth * thickness;
    final head = (((progress % 1) + 1) % 1) * geometry.total;
    final distances = geometry.sample(head - highlight, head);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    Offset? previous;
    double? previousDistance;
    for (final distance in distances) {
      final point = geometry.pointAt(distance);
      final prev = previous;
      final prevDistance = previousDistance;
      if (prev != null && prevDistance != null) {
        final mid = (distance + prevDistance) / 2;
        final u = 1 - (head - mid) / highlight;
        final intensity = math.pow(u.clamp(0.0, 1.0), 1.4).toDouble();
        paint
          ..color = Color.lerp(frame, accent, intensity)!
          ..strokeWidth = borderWidth + (maxWidth - borderWidth) * intensity;
        canvas.drawLine(prev, point, paint);
      }
      previous = point;
      previousDistance = distance;
    }
  }

  @override
  bool shouldRepaint(covariant _BorderPulsePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.frame != frame ||
      oldDelegate.accent != accent ||
      oldDelegate.borderWidth != borderWidth ||
      oldDelegate.radius != radius ||
      oldDelegate.lengthFactor != lengthFactor ||
      oldDelegate.thickness != thickness;
}

/// 「撕开」：把 child 沿一条过中心的直线裁成两半，向两侧分开并轻微旋转。
class _SplitEffect extends StatelessWidget {
  const _SplitEffect({
    required this.recipe,
    required this.progress,
    required this.child,
  });

  final MotionRecipe recipe;
  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final angle = recipe.param('angle', 0) * math.pi / 180;
    final gap = recipe.param('gap', 0.12);
    final spin = recipe.param('spin', 0.04);
    final direction = Offset(math.cos(angle), math.sin(angle));
    // 约定 1 = 完整，0 = 消失；破碎程度随进度减小而增大。
    final broken = 1 - progress;
    final shift = direction * (gap * broken);
    final fade = progress < 0.3 ? (progress / 0.3).clamp(0.0, 1.0) : 1.0;

    Widget half(bool positive) {
      return Transform.rotate(
        angle: (positive ? 1 : -1) * spin * broken,
        child: FractionalTranslation(
          translation: positive ? shift : -shift,
          child: ClipPath(
            clipper: _HalfPlaneClipper(
              direction: direction,
              positive: positive,
            ),
            child: child,
          ),
        ),
      );
    }

    return Opacity(
      opacity: fade,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [half(false), half(true)],
      ),
    );
  }
}

/// 沿过中心的直线裁出半个平面。
class _HalfPlaneClipper extends CustomClipper<Path> {
  _HalfPlaneClipper({required this.direction, required this.positive});

  final Offset direction;
  final bool positive;

  @override
  Path getClip(Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final dir = positive ? direction : -direction;
    final perp = Offset(-dir.dy, dir.dx);
    final reach = size.longestSide * 4;
    final polygon = Path()
      ..moveTo(center.dx + perp.dx * reach, center.dy + perp.dy * reach)
      ..lineTo(center.dx - perp.dx * reach, center.dy - perp.dy * reach)
      ..lineTo(
        center.dx - perp.dx * reach + dir.dx * reach,
        center.dy - perp.dy * reach + dir.dy * reach,
      )
      ..lineTo(
        center.dx + perp.dx * reach + dir.dx * reach,
        center.dy + perp.dy * reach + dir.dy * reach,
      )
      ..close();
    return Path.combine(
      PathOperation.intersect,
      Path()..addRect(Offset.zero & size),
      polygon,
    );
  }

  @override
  bool shouldReclip(covariant _HalfPlaneClipper oldClipper) =>
      oldClipper.direction != direction || oldClipper.positive != positive;
}

/// 「粉碎」：先抓取当前 child 的位图，再切成碎片向四周飞散、旋转并淡出。
///
/// 抓图是异步的：t=1 时直接显示原 child（同时后台截图）；截图未完成或失败时
/// 退回淡出，不阻塞删除等交互。
class _ShatterEffect extends StatefulWidget {
  const _ShatterEffect({
    required this.recipe,
    required this.progress,
    required this.child,
  });

  final MotionRecipe recipe;
  final double progress;
  final Widget child;

  @override
  State<_ShatterEffect> createState() => _ShatterEffectState();
}

class _ShatterEffectState extends State<_ShatterEffect> {
  final GlobalKey _boundaryKey = GlobalKey();
  ui.Image? _image;
  bool _requested = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _capture());
  }

  Future<void> _capture() async {
    if (_requested || _image != null) return;
    final boundary = _boundaryKey.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary) return;
    _requested = true;
    try {
      final image = await boundary.toImage(pixelRatio: 1);
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() => _image = image);
    } catch (_) {
      // 抓图失败：保持淡出兜底。
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.progress.clamp(0.0, 1.0);
    if (t >= 0.999) {
      return RepaintBoundary(key: _boundaryKey, child: widget.child);
    }
    final image = _image;
    if (image == null) {
      // 截图未完成：淡出兜底；RepaintBoundary 放在 Opacity 内，保证截到的是原图。
      return Opacity(
        opacity: t,
        child: RepaintBoundary(key: _boundaryKey, child: widget.child),
      );
    }
    final width = image.width.toDouble();
    final height = image.height.toDouble();
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _ShatterPainter(
          image: image,
          progress: t,
          cols: widget.recipe.param('cols', 5).round().clamp(2, 8),
          rows: widget.recipe.param('rows', 3).round().clamp(2, 6),
          spread: widget.recipe.param('spread', 1.0),
          spin: widget.recipe.param('spin', 0.7),
        ),
      ),
    );
  }
}

class _ShatterPainter extends CustomPainter {
  _ShatterPainter({
    required this.image,
    required this.progress,
    required this.cols,
    required this.rows,
    required this.spread,
    required this.spin,
  });

  final ui.Image image;
  final double progress;
  final int cols;
  final int rows;
  final double spread;
  final double spin;

  @override
  void paint(Canvas canvas, Size size) {
    final cellW = size.width / cols;
    final cellH = size.height / rows;
    final longest = math.max(size.width, size.height);
    // 约定 1 = 完整，0 = 消失；越接近 0 碎片飞得越远、越透明。
    final broken = 1 - progress;
    final opacity = (progress / 0.5).clamp(0.0, 1.0);
    // 只借位图画笔的 alpha 通道做淡出，不引入任何界面颜色。
    final paint = Paint()
      ..color = Color.fromRGBO(255, 255, 255, opacity)
      ..filterQuality = FilterQuality.none;
    for (var row = 0; row < rows; row += 1) {
      for (var col = 0; col < cols; col += 1) {
        final center = Offset((col + 0.5) * cellW, (row + 0.5) * cellH);
        final norm = Offset(
          (center.dx - size.width / 2) / (size.width / 2 + 1),
          (center.dy - size.height / 2) / (size.height / 2 + 1),
        );
        final length = norm.distance;
        final dir = length < 0.001 ? const Offset(0, -1) : norm / length;
        final noise = _cellNoise(col, row);
        final fly =
            dir * (spread * longest * (0.6 + 0.4 * noise) * broken) +
            Offset(0, spread * longest * 0.3 * broken * broken);
        final rotation = spin * (noise < 0.5 ? -1 : 1) * (0.5 + noise) * broken;
        final src = Rect.fromLTWH(col * cellW, row * cellH, cellW, cellH);
        final dst = Rect.fromCenter(
          center: Offset.zero,
          width: cellW,
          height: cellH,
        );
        canvas.save();
        canvas.translate(center.dx + fly.dx, center.dy + fly.dy);
        canvas.rotate(rotation);
        canvas.drawImageRect(image, src, dst, paint);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ShatterPainter oldDelegate) =>
      oldDelegate.image != image ||
      oldDelegate.progress != progress ||
      oldDelegate.cols != cols ||
      oldDelegate.rows != rows ||
      oldDelegate.spread != spread ||
      oldDelegate.spin != spin;
}

/// 「小人跑」：进度条填充之外，在进度头部画一个像素小人。
class _ProgressRunnerEffect extends StatelessWidget {
  const _ProgressRunnerEffect({
    required this.recipe,
    required this.progress,
    required this.child,
  });

  final MotionRecipe recipe;
  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final color = context.tokens.colors.text;
    final bounce = recipe.param('bounce', 0.7);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final runnerWidth = height * 0.75;
        final left = (width * progress - runnerWidth / 2).clamp(
          0.0,
          width - runnerWidth,
        );
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: progress,
              child: child,
            ),
            Positioned(
              left: left,
              top: 0,
              width: runnerWidth,
              height: height,
              child: CustomPaint(
                painter: _RunnerPainter(
                  progress: progress,
                  bounce: bounce,
                  color: color,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RunnerPainter extends CustomPainter {
  _RunnerPainter({
    required this.progress,
    required this.bounce,
    required this.color,
  });

  final double progress;
  final double bounce;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..isAntiAlias = false;
    final cellW = size.width / 4;
    final cellH = size.height / 6;
    final bob = math.sin(progress * math.pi * 8) * bounce * cellH * 0.25;
    void block(int col, int row, [int cols = 1, int rows = 1]) {
      canvas.drawRect(
        Rect.fromLTWH(
          col * cellW,
          row * cellH + bob,
          cols * cellW,
          rows * cellH,
        ),
        paint,
      );
    }

    // 简化像素小人：头、身体、摆动的四肢。
    block(1, 0, 2, 2);
    block(1, 2, 2, 2);
    final step = (progress * 8).floor() % 2;
    block(0, 2 + step);
    block(3, 3 - step);
    block(1, 4, 1, 2);
    block(2, 4 + step, 1, 2 - step);
  }

  @override
  bool shouldRepaint(_RunnerPainter old) =>
      old.progress != progress || old.bounce != bounce || old.color != color;
}

/// 「分段填充」：把进度条切开，按进度逐块点亮。
class _ProgressBlocksEffect extends StatelessWidget {
  const _ProgressBlocksEffect({required this.recipe, required this.progress});

  final MotionRecipe recipe;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final color = context.tokens.colors.accent;
    final cols = recipe.param('cols', 12).round().clamp(4, 24);
    return CustomPaint(
      painter: _BlocksPainter(progress: progress, cols: cols, color: color),
      child: const SizedBox.expand(),
    );
  }
}

class _BlocksPainter extends CustomPainter {
  _BlocksPainter({
    required this.progress,
    required this.cols,
    required this.color,
  });

  final double progress;
  final int cols;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final cellW = size.width / cols;
    final gap = cellW * 0.14;
    final blockW = cellW - gap * 2;
    final filled = size.width * progress;
    final paint = Paint()..color = color;
    for (var index = 0; index < cols; index += 1) {
      final left = index * cellW + gap;
      final width = (filled - left).clamp(0.0, blockW);
      if (width <= 0) continue;
      canvas.drawRect(Rect.fromLTWH(left, 0, width, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(_BlocksPainter old) =>
      old.progress != progress || old.cols != cols || old.color != color;
}

/// 「溶解」：把 child 划成格，按固定随机顺序逐格消失。
class _DissolveClipper extends CustomClipper<Path> {
  _DissolveClipper({
    required this.cols,
    required this.rows,
    required this.progress,
  });

  final int cols;
  final int rows;
  final double progress;

  @override
  Path getClip(Size size) {
    final path = Path();
    if (progress >= 0.999) {
      return path..addRect(Offset.zero & size);
    }
    final cellW = size.width / cols;
    final cellH = size.height / rows;
    for (var row = 0; row < rows; row += 1) {
      for (var col = 0; col < cols; col += 1) {
        if (progress > _cellNoise(col, row)) {
          path.addRect(
            Rect.fromLTWH(col * cellW, row * cellH, cellW, cellH).inflate(0.5),
          );
        }
      }
    }
    return path;
  }

  @override
  bool shouldReclip(covariant _DissolveClipper oldClipper) =>
      oldClipper.progress != progress ||
      oldClipper.cols != cols ||
      oldClipper.rows != rows;
}

/// 稳定的格子噪声（0..1），保证同一主题 / 同一列表项的溶解与飞行方向不跳。
double _cellNoise(int col, int row) {
  var hash = (col * 374761393 + row * 668265263) & 0x7fffffff;
  hash = ((hash ^ (hash >> 13)) * 1274126177) & 0x7fffffff;
  hash = hash ^ (hash >> 16);
  return (hash & 0xffff) / 65535.0;
}

/// 用配方驱动一段 [animation]（0..1）的过渡包装。
class MotionEffect extends StatelessWidget {
  const MotionEffect({
    super.key,
    required this.recipe,
    required this.animation,
    required this.child,
  });

  final MotionRecipe recipe;
  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (recipe.effect == MotionEffectKind.none) return child;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) =>
          buildMotionEffect(recipe, recipe.progress(animation.value), child!),
    );
  }
}

/// 持续循环播放某个操作位置的整体动画成品，直到自身从树上移除。
///
/// 用于解析中卡片等「等待期间持续播放」的位置：解析结果返回后轮廓卡移除，
/// 循环随之停止；开启减少动画或时长为 0 时直接显示静态 [child]。
class MotionLoop extends StatefulWidget {
  const MotionLoop({super.key, required this.operation, required this.child});

  final MotionOperation operation;
  final Widget child;

  @override
  State<MotionLoop> createState() => _MotionLoopState();
}

class _MotionLoopState extends State<MotionLoop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  MotionClip? _clip;
  Duration _duration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final clip = effectiveOperationClip(context, widget.operation);
    final duration = motionClipDurationFor(context, clip);
    if (duration == Duration.zero || clip.layers.isEmpty) {
      _controller
        ..stop()
        ..value = 0;
      _clip = null;
      _duration = Duration.zero;
      return;
    }
    final changed =
        _clip == null ||
        _clip!.id != clip.id ||
        _clip != clip ||
        _duration != duration;
    _clip = clip;
    _duration = duration;
    if (changed || !_controller.isAnimating) {
      _controller
        ..stop()
        ..duration = duration
        ..repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clip = _clip;
    if (clip == null) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) => buildMotionClipEffect(
        clip,
        context.tokens.motion,
        _controller.value,
        child!,
      ),
    );
  }
}

/// 当 [trigger] 变化时按当前主题的 [event] 配方把 [child] 播一遍。
///
/// 用于 Tab 切换、内容替换、提交反馈、主题切换等“原地重播”的动画；
/// 空闲时直接渲染原 [child]，不产生任何包装。
class MotionReplay extends StatefulWidget {
  const MotionReplay({
    super.key,
    required this.event,
    required this.trigger,
    required this.child,
    this.playOnMount = false,
    this.onCompleted,
    this.clipOperation,
    this.cardOpenTileId,
  });

  final MotionEvent event;
  final Object? trigger;
  final Widget child;

  /// 优先按操作成品动画播放；为空或未选择时使用事件配方。
  final MotionOperation? clipOperation;

  /// 从首页卡片打开时带来源卡片 id，用于解析该卡片专属的打开动画。
  final String? cardOpenTileId;

  /// 首次挂载时若 [trigger] 非空就立即播放（用于条件插入的卡片 / 提示）。
  final bool playOnMount;
  final VoidCallback? onCompleted;

  @override
  State<MotionReplay> createState() => _MotionReplayState();
}

class _MotionReplayState extends State<MotionReplay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  MotionRecipe? _recipe;
  MotionClip? _clip;
  Timer? _resetTimer;
  bool _active = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: Duration.zero);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.playOnMount && widget.trigger != null) {
      _play(initial: true);
    }
  }

  @override
  void didUpdateWidget(covariant MotionReplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trigger != widget.trigger) {
      _play(initial: false);
    }
  }

  void _play({required bool initial}) {
    final tokens = context.tokens;
    final recipe = motionRecipeFor(context, widget.event);
    final operation = widget.clipOperation;
    final clip = operation == null
        ? null
        : operation == MotionOperation.homeCardOpen
        ? effectiveCardOpenClip(context, tileId: widget.cardOpenTileId)
        : effectiveOperationClip(context, operation);
    final settings = readMotionSettings(context);
    final duration = scaleMotionDuration(
      clip == null
          ? recipe.duration
          : motionClipBaseDuration(clip, tokens.motion),
      reduceMotion: settings.reduceMotion,
      rate: settings.rate,
    );
    _resetTimer?.cancel();
    _recipe = recipe;
    _clip = clip;
    if ((clip == null && recipe.effect == MotionEffectKind.none) ||
        duration == Duration.zero) {
      _controller
        ..stop()
        ..value = 0;
      if (_active && !initial) {
        setState(() => _active = false);
      } else {
        _active = false;
      }
      _notifyDone();
      return;
    }
    if (initial) {
      _active = true;
    } else {
      setState(() => _active = true);
    }
    _controller
      ..stop()
      ..duration = duration
      ..value = 0;
    final event = widget.event;
    _controller.forward().whenComplete(() {
      if (!mounted) return;
      if (event.isExit) {
        _resetTimer = Timer(tokens.motion.slow, () {
          if (!mounted) return;
          setState(() => _active = false);
          _controller.value = 0;
        });
      }
      _notifyDone();
    });
  }

  void _notifyDone() {
    final callback = widget.onCompleted;
    if (callback == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) callback();
    });
  }

  @override
  void dispose() {
    _resetTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final recipe = _recipe;
    final clip = _clip;
    if (!_active || (recipe == null && clip == null)) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final raw = widget.event.isExit
            ? 1 - _controller.value
            : _controller.value;
        if (clip != null) {
          return buildMotionClipEffect(
            clip,
            context.tokens.motion,
            raw,
            child!,
          );
        }
        return buildMotionEffect(recipe!, recipe.progress(raw), child!);
      },
    );
  }
}

/// 让一个列表项按当前主题的「删除」配方退场，动画结束后通知页面移除它。
class PixelMotionExit extends StatefulWidget {
  const PixelMotionExit({
    super.key,
    required this.child,
    this.event = MotionEvent.itemRemoved,
    this.onDone,
  });

  final Widget child;
  final MotionEvent event;
  final VoidCallback? onDone;

  @override
  State<PixelMotionExit> createState() => _PixelMotionExitState();
}

class _PixelMotionExitState extends State<PixelMotionExit>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _started = false;
  bool _instant = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: Duration.zero);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final recipe = motionRecipeFor(context, widget.event);
    final settings = readMotionSettings(context);
    final duration = scaleMotionDuration(
      recipe.duration,
      reduceMotion: settings.reduceMotion,
      rate: settings.rate,
    );
    if (recipe.effect == MotionEffectKind.none || duration == Duration.zero) {
      _instant = true;
      _finishAfterFrame();
      return;
    }
    _controller
      ..duration = duration
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _finishAfterFrame();
      })
      ..forward();
  }

  void _finishAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onDone?.call();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final recipe = motionRecipeFor(context, widget.event);
    if (_instant || recipe.effect == MotionEffectKind.none) {
      return widget.child;
    }
    return MotionEffect(
      recipe: recipe,
      animation: ReverseAnimation(_controller),
      child: widget.child,
    );
  }
}
