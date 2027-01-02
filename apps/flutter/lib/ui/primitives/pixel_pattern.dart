import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/effects/motion_effect_kind.dart';
import '../motion/effects/motion_starfield.dart';
import '../motion/model/motion_trigger.dart';
import '../motion/runtime/motion_scope.dart';
import '../theme/app_theme.dart';

/// 棋盘格抖动。底纹参数来自当前主题的 [AppPattern]。
class CheckerPainter extends CustomPainter {
  const CheckerPainter({required this.base, required this.dot, this.cell = 8});

  final Color base;
  final Color dot;
  final double cell;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = base);
    if (cell <= 0) return;
    final paint = Paint()..color = dot;
    final columns = (size.width / cell).ceil();
    final rows = (size.height / cell).ceil();
    for (var row = 0; row < rows; row += 1) {
      for (var column = 0; column < columns; column += 1) {
        if ((row + column).isEven) continue;
        canvas.drawRect(
          Rect.fromLTWH(column * cell, row * cell, cell, cell),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(CheckerPainter old) =>
      old.base != base || old.dot != dot || old.cell != cell;
}

/// 整屏背景，底纹由主题决定。
class CheckerBackground extends StatelessWidget {
  const CheckerBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final base = _buildBase(context);
    final resolved = resolveOrDefaultMotion(context, MotionTriggerKind.ambient);
    MotionEffectKind? effect;
    if (resolved.hasLayerMotion) {
      for (final layer in resolved.layers) {
        if (isMotionAmbientEffect(layer.recipe.effect)) {
          effect = layer.recipe.effect;
          break;
        }
      }
    }
    if (effect == null) return base;
    final motion = t.backgroundMotion ?? fallbackBackdropMotion(t);
    return Stack(
      fit: StackFit.expand,
      children: [
        base,
        PixelAmbientBackdrop(effect: effect, motion: motion),
      ],
    );
  }

  Widget _buildBase(BuildContext context) {
    final t = context.tokens;
    final svg = t.patterns.page.svg;
    if (svg != null) {
      // 整屏矢量背景：解析结果由 flutter_svg 内部缓存，外层再隔离重绘。
      return RepaintBoundary(
        child: SvgPicture.memory(
          svg,
          fit: BoxFit.cover,
          alignment: Alignment.center,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => ColoredBox(color: t.colors.page),
        ),
      );
    }
    final image = t.patterns.page.image;
    if (image != null) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
          final maxWidth = constraints.maxWidth;
          final cacheWidth = maxWidth.isFinite && maxWidth > 0
              ? (maxWidth * dpr).round()
              : null;
          return Image.memory(
            image,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            cacheWidth: cacheWidth,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => ColoredBox(color: t.colors.page),
          );
        },
      );
    }
    if (t.metrics.flat) {
      return ColoredBox(color: t.colors.page);
    }
    final pattern = t.patterns.page;
    return RepaintBoundary(
      child: CustomPaint(
        painter: CheckerPainter(
          base: pattern.base,
          dot: pattern.dot,
          cell: pattern.cell,
        ),
        size: Size.infinite,
      ),
    );
  }
}

/// 面板角落的像素括角：四段直角。
class BracketsPainter extends CustomPainter {
  const BracketsPainter({
    required this.color,
    this.length = 10,
    this.thickness = 2,
  });

  final Color color;
  final double length;
  final double thickness;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final horizontal = length;
    final vertical = length;

    // 左上
    canvas.drawRect(Rect.fromLTWH(0, 0, horizontal, thickness), paint);
    canvas.drawRect(Rect.fromLTWH(0, 0, thickness, vertical), paint);
    // 右上
    canvas.drawRect(
      Rect.fromLTWH(size.width - horizontal, 0, horizontal, thickness),
      paint,
    );
    canvas.drawRect(
      Rect.fromLTWH(size.width - thickness, 0, thickness, vertical),
      paint,
    );
    // 左下
    canvas.drawRect(
      Rect.fromLTWH(0, size.height - thickness, horizontal, thickness),
      paint,
    );
    canvas.drawRect(
      Rect.fromLTWH(0, size.height - vertical, thickness, vertical),
      paint,
    );
    // 右下
    canvas.drawRect(
      Rect.fromLTWH(
        size.width - horizontal,
        size.height - thickness,
        horizontal,
        thickness,
      ),
      paint,
    );
    canvas.drawRect(
      Rect.fromLTWH(
        size.width - thickness,
        size.height - vertical,
        thickness,
        vertical,
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(BracketsPainter old) => old.color != color;
}
