import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'pixel_pattern.dart';

/// 面板状态色：只改描边 / 括角，不改底纹、文字与布局。
enum PixelPanelTone { neutral, accent, success, danger }

/// 像素面板：描边 + 抖动底 + 角落括角 + 硬投影，全部来自主题 token。
class PixelPanel extends StatelessWidget {
  const PixelPanel({
    super.key,
    required this.child,
    this.padding,
    this.bracket,
    this.tone = PixelPanelTone.neutral,
    this.shadow = true,
  });

  final Widget child;

  /// 不传时用主题的 `metrics.panelPadding`，页面不要写死内边距。
  final EdgeInsets? padding;
  final Color? bracket;
  final PixelPanelTone tone;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pattern = t.patterns.panel;
    final toneColor = switch (tone) {
      PixelPanelTone.neutral => null,
      PixelPanelTone.accent => t.colors.accent,
      PixelPanelTone.success => t.colors.success,
      PixelPanelTone.danger => t.colors.danger,
    };
    final frame = toneColor ?? t.colors.frame;
    final content = Padding(
      padding: padding ?? t.metrics.panelPadding,
      child: child,
    );
    return Container(
      clipBehavior: t.metrics.panelRadius == null ? Clip.none : Clip.antiAlias,
      decoration: BoxDecoration(
        color: t.colors.panel,
        borderRadius: t.metrics.panelRadius,
        border: Border.all(color: frame, width: t.metrics.border),
        boxShadow: shadow && !t.metrics.flat
            ? [
                BoxShadow(
                  color: t.colors.shade,
                  offset: Offset(t.metrics.shadow, t.metrics.shadow),
                ),
              ]
            : null,
      ),
      child: t.metrics.flat
          ? content
          : CustomPaint(
              painter: CheckerPainter(
                base: pattern.base,
                dot: pattern.dot,
                cell: pattern.cell,
              ),
              foregroundPainter: BracketsPainter(
                color: bracket ?? frame,
                length: t.metrics.bracket,
                thickness: t.metrics.border,
              ),
              child: content,
            ),
    );
  }
}

/// 凹陷区域（输入框、分段控件）：更深一档的抖动，没有投影。
class PixelWell extends StatelessWidget {
  const PixelWell({
    super.key,
    required this.child,
    this.padding,
    this.accent = false,
  });

  final Widget child;

  /// 不传时用主题的 `metrics.wellPadding`。
  final EdgeInsets? padding;

  /// 强调当前字段（例如已启用的自定义主题选择器）。
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pattern = t.patterns.field;
    final content = Padding(
      padding: padding ?? t.metrics.wellPadding,
      child: child,
    );
    return Container(
      clipBehavior: t.metrics.fieldRadius == null ? Clip.none : Clip.antiAlias,
      decoration: BoxDecoration(
        color: t.metrics.flat ? t.colors.field : null,
        borderRadius: t.metrics.fieldRadius,
        border: Border.all(
          color: accent ? t.colors.accent : t.colors.frame,
          width: t.metrics.border,
        ),
        boxShadow: t.metrics.flat
            ? null
            : [
                BoxShadow(
                  color: t.colors.page.withValues(alpha: 0.4),
                  offset: Offset(t.metrics.shadow / 2, t.metrics.shadow / 2),
                ),
              ],
      ),
      child: t.metrics.flat
          ? content
          : CustomPaint(
              painter: CheckerPainter(
                base: pattern.base,
                dot: pattern.dot,
                cell: pattern.cell,
              ),
              child: content,
            ),
    );
  }
}

/// 虚线框：用于「更多工具」占位卡。
class DashedBox extends StatelessWidget {
  const DashedBox({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    if (t.metrics.flat) {
      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: t.colors.sunk,
          borderRadius: t.metrics.panelRadius,
          border: Border.all(color: t.colors.frame, width: t.metrics.border),
        ),
        child: child,
      );
    }
    final pattern = t.patterns.sunk;
    return CustomPaint(
      painter: _DashedPainter(
        color: t.colors.frame,
        thickness: t.metrics.border,
      ),
      child: CustomPaint(
        painter: CheckerPainter(
          base: pattern.base,
          dot: pattern.dot,
          cell: pattern.cell,
        ),
        child: child,
      ),
    );
  }
}

class _DashedPainter extends CustomPainter {
  const _DashedPainter({required this.color, required this.thickness});

  final Color color;
  final double thickness;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness;
    const dash = 6.0;
    const gap = 4.0;
    final rect = Offset.zero & size;
    _dashedLine(canvas, paint, rect.topLeft, rect.topRight, dash, gap);
    _dashedLine(canvas, paint, rect.bottomLeft, rect.bottomRight, dash, gap);
    _dashedLine(canvas, paint, rect.topLeft, rect.bottomLeft, dash, gap);
    _dashedLine(canvas, paint, rect.topRight, rect.bottomRight, dash, gap);
  }

  void _dashedLine(
    Canvas canvas,
    Paint paint,
    Offset from,
    Offset to,
    double dash,
    double gap,
  ) {
    final total = (to - from).distance;
    final direction = (to - from) / total;
    var drawn = 0.0;
    while (drawn < total) {
      final end = (drawn + dash).clamp(0.0, total);
      canvas.drawLine(from + direction * drawn, from + direction * end, paint);
      drawn = end + gap;
    }
  }

  @override
  bool shouldRepaint(_DashedPainter old) =>
      old.color != color || old.thickness != thickness;
}
