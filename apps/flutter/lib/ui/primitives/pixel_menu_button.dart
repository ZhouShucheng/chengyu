import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../motion/model/motion_program.dart';
import '../theme/app_theme.dart';

/// 三横线菜单按钮：三条横线自上而下递减到一半，颜色与模块标题一致。
///
/// [progress] 0 = 三横线，1 = 侧边栏打开后的形态；[morph] 决定顶部按钮
/// 变成关闭 X，还是三线错峰折叠成强调色把手。
class PixelMenuButton extends StatelessWidget {
  const PixelMenuButton({
    super.key,
    required this.label,
    this.onTap,
    this.progress = 0,
    this.morph = MotionMenuMorph.foldX,
  });

  final String label;
  final VoidCallback? onTap;
  final double progress;
  final MotionMenuMorph morph;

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
                children: morph == MotionMenuMorph.foldX
                    ? _foldXBars(
                        width: width,
                        lineHeight: lineHeight,
                        totalHeight: totalHeight,
                        gap: gap,
                        color: color,
                        p: p,
                      )
                    : _staggerFoldBars(
                        width: width,
                        lineHeight: lineHeight,
                        gap: gap,
                        color: color,
                        p: p,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _foldXBars({
    required double width,
    required double lineHeight,
    required double totalHeight,
    required double gap,
    required Color color,
    required double p,
  }) {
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
    return [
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
    ];
  }

  List<Widget> _staggerFoldBars({
    required double width,
    required double lineHeight,
    required double gap,
    required Color color,
    required double p,
  }) {
    // 上、中、下三条错峰变化：上 / 下两条依次收短，中间一条伸长成把手。
    final topOut = (p * 1.6).clamp(0.0, 1.0);
    final midIn = ((p - 0.18) / 0.82).clamp(0.0, 1.0);
    final bottomOut = ((p - 0.35) / 0.65).clamp(0.0, 1.0);
    final topWidth = width * _topFactor * (1 - topOut);
    final midWidth = width * (_midFactor + (1 - _midFactor) * midIn);
    final bottomWidth = width * _bottomFactor * (1 - bottomOut);
    final topY = lineHeight / 2;
    final midY = lineHeight + gap + lineHeight / 2;
    final bottomY = (lineHeight + gap) * 2 + lineHeight / 2;
    return [
      _bar(
        center: Offset(topWidth / 2, topY),
        width: topWidth,
        lineHeight: lineHeight,
        color: color,
        angle: -p * math.pi / 18,
        opacity: 1 - topOut * 0.35,
      ),
      _bar(
        center: Offset(midWidth / 2, midY),
        width: midWidth,
        lineHeight: lineHeight,
        color: color,
        angle: 0,
      ),
      _bar(
        center: Offset(bottomWidth / 2, bottomY),
        width: bottomWidth,
        lineHeight: lineHeight,
        color: color,
        angle: p * math.pi / 18,
        opacity: 1 - bottomOut * 0.35,
      ),
    ];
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
