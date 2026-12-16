import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/home/home_tile.dart';
import '../primitives/pixel_pattern.dart';
import '../theme/app_theme.dart';

/// 首页磁贴外观：圆角 / 切角 / 胶囊 / 圆形由主题 token 决定。
class PixelTileCard extends StatelessWidget {
  const PixelTileCard({
    super.key,
    required this.shape,
    required this.child,
    this.selected = false,
  });

  final HomeTileShape shape;
  final Widget child;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 0.0;
        final maxHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : 0.0;
        final shadow = t.metrics.flat ? 0.0 : t.metrics.shadow;
        final width = math.max(0.0, maxWidth - shadow);
        final height = math.max(0.0, maxHeight - shadow);
        final bodyRect = Rect.fromLTWH(0, 0, width, height);
        final bodyPath = _tilePath(
          shape,
          bodyRect,
          radius: t.metrics.radiusHomeTile,
          cut: t.metrics.homeTileCut,
        );
        final content = SizedBox(
          width: width,
          height: height,
          child: ClipPath(
            clipper: _TilePathClipper(bodyPath),
            child: Padding(padding: t.metrics.panelPadding, child: child),
          ),
        );
        return CustomPaint(
          painter: _TileFillPainter(
            bodyPath: bodyPath,
            shadowPath: bodyPath.shift(Offset(shadow, shadow)),
            panelColor: t.colors.panel,
            shadowColor: t.colors.shade,
            flat: t.metrics.flat,
            pattern: t.patterns.panel,
          ),
          foregroundPainter: _TileBorderPainter(
            path: bodyPath,
            color: selected ? t.colors.accent : t.colors.frame,
            width: t.metrics.border,
          ),
          child: content,
        );
      },
    );
  }
}

Path _tilePath(
  HomeTileShape shape,
  Rect rect, {
  required double radius,
  required double cut,
}) {
  final path = Path();
  switch (shape) {
    case HomeTileShape.rounded:
      if (radius <= 0) {
        path.addRect(rect);
      } else {
        path.addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
      }
    case HomeTileShape.cut:
      final value = math.min(cut, rect.shortestSide / 2);
      if (value <= 0) {
        path.addRect(rect);
      } else {
        path
          ..moveTo(rect.left + value, rect.top)
          ..lineTo(rect.right - value, rect.top)
          ..lineTo(rect.right, rect.top + value)
          ..lineTo(rect.right, rect.bottom - value)
          ..lineTo(rect.right - value, rect.bottom)
          ..lineTo(rect.left + value, rect.bottom)
          ..lineTo(rect.left, rect.bottom - value)
          ..lineTo(rect.left, rect.top + value)
          ..close();
      }
    case HomeTileShape.pill:
      final value = math.min(rect.width, rect.height) / 2;
      path.addRRect(RRect.fromRectAndRadius(rect, Radius.circular(value)));
    case HomeTileShape.circle:
      path.addOval(rect);
  }
  return path;
}

class _TilePathClipper extends CustomClipper<Path> {
  const _TilePathClipper(this.path);

  final Path path;

  @override
  Path getClip(Size size) => path;

  @override
  bool shouldReclip(covariant _TilePathClipper oldClipper) =>
      oldClipper.path != path;
}

class _TileFillPainter extends CustomPainter {
  const _TileFillPainter({
    required this.bodyPath,
    required this.shadowPath,
    required this.panelColor,
    required this.shadowColor,
    required this.flat,
    required this.pattern,
  });

  final Path bodyPath;
  final Path shadowPath;
  final Color panelColor;
  final Color shadowColor;
  final bool flat;
  final AppPattern pattern;

  @override
  void paint(Canvas canvas, Size size) {
    if (!flat) {
      canvas.drawPath(shadowPath, Paint()..color = shadowColor);
    }
    if (flat) {
      canvas.drawPath(bodyPath, Paint()..color = panelColor);
      return;
    }
    canvas.save();
    canvas.clipPath(bodyPath);
    CheckerPainter(
      base: pattern.base,
      dot: pattern.dot,
      cell: pattern.cell,
    ).paint(canvas, size);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TileFillPainter oldDelegate) =>
      oldDelegate.bodyPath != bodyPath ||
      oldDelegate.panelColor != panelColor ||
      oldDelegate.shadowColor != shadowColor ||
      oldDelegate.flat != flat;
}

class _TileBorderPainter extends CustomPainter {
  const _TileBorderPainter({
    required this.path,
    required this.color,
    required this.width,
  });

  final Path path;
  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _TileBorderPainter oldDelegate) =>
      oldDelegate.path != path ||
      oldDelegate.color != color ||
      oldDelegate.width != width;
}
