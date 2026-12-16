import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// 三横线菜单按钮：三条横线自上而下递减到一半，颜色与模块标题一致；
/// 打开时上/下两条旋转收拢成 X，颜色过渡到强调色。
///
/// [progress] 0 = 三横线，1 = 关闭 X；中间值用于打开 / 关闭动画插值。
class PixelMenuButton extends StatelessWidget {
  const PixelMenuButton({
    super.key,
    required this.label,
    this.onTap,
    this.progress = 0,
  });

  final String label;
  final VoidCallback? onTap;
  final double progress;

  static const _topFactor = 1.0;
  static const _midFactor = 0.75;
  static const _bottomFactor = 0.5;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final p = progress.clamp(0.0, 1.0);
    final width = t.metrics.menuWidth;
    final lineHeight = t.metrics.menuLineHeight;
    final gap = t.metrics.menuLineGap;
    final totalHeight = lineHeight * 3 + gap * 2;
    final baseColor = t.type.heading.color ?? t.colors.text;
    final color = Color.lerp(baseColor, t.colors.accent, p)!;
    final center = Offset(width / 2, totalHeight / 2);
    final topClosed = Offset(width * _topFactor / 2, lineHeight / 2);
    final midClosed = Offset(
      width * _midFactor / 2,
      lineHeight + gap + lineHeight / 2,
    );
    final bottomClosed = Offset(
      width * _bottomFactor / 2,
      (lineHeight + gap) * 2 + lineHeight / 2,
    );
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: t.metrics.buttonHeight,
          height: t.metrics.buttonHeight,
          child: Center(
            child: SizedBox(
              width: width,
              height: totalHeight,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  _bar(
                    center: Offset.lerp(topClosed, center, p)!,
                    width: width,
                    lineHeight: lineHeight,
                    color: color,
                    angle: p * math.pi / 4,
                  ),
                  _bar(
                    center: Offset.lerp(midClosed, center, p)!,
                    width: width * _midFactor * (1 - p),
                    lineHeight: lineHeight,
                    color: color,
                    angle: 0,
                    opacity: 1 - p,
                  ),
                  _bar(
                    center: Offset.lerp(bottomClosed, center, p)!,
                    width: width * (_bottomFactor + (1 - _bottomFactor) * p),
                    lineHeight: lineHeight,
                    color: color,
                    angle: -p * math.pi / 4,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bar({
    required Offset center,
    required double width,
    required double lineHeight,
    required Color color,
    required double angle,
    double opacity = 1,
  }) {
    return Positioned(
      left: center.dx - width / 2,
      top: center.dy - lineHeight / 2,
      child: Transform.rotate(
        angle: angle,
        child: Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Container(width: width, height: lineHeight, color: color),
        ),
      ),
    );
  }
}
