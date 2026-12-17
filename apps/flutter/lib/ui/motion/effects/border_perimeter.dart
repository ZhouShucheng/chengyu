import 'dart:math' as math;
import 'dart:ui';

/// 圆角矩形边框的周长参数化：按真实弧长在四条边与四段圆角弧上匀速取值。
///
/// 起点位于顶边左端（左上圆角结束处），顺时针绕行。`pointAt` 接受任意距离
/// （自动按周长取模），[_sample] 会把经过的角点精确插入并限制最大步长，
/// 让高亮跨过循环接缝和圆角时保持连续、均匀，不出现跳段或折线毛刺。
class BorderPerimeter {
  BorderPerimeter({required this.rect, required this.radius})
    : corner = math.min(radius, math.min(rect.width, rect.height) / 2) {
    _sideX = math.max(0, rect.width - corner * 2);
    _sideY = math.max(0, rect.height - corner * 2);
    _arc = corner * math.pi / 2;
    total = (_sideX + _sideY) * 2 + _arc * 4;
    _boundaries = [
      0,
      _sideX,
      _sideX + _arc,
      _sideX + _arc + _sideY,
      _sideX + _arc * 2 + _sideY,
      _sideX * 2 + _arc * 2 + _sideY,
      _sideX * 2 + _arc * 3 + _sideY,
      _sideX * 2 + _arc * 3 + _sideY * 2,
      total,
    ];
  }

  final Rect rect;
  final double radius;

  /// 实际生效的圆角半径（不会超过短边的一半）。
  final double corner;

  late final double _sideX;
  late final double _sideY;
  late final double _arc;
  late final List<double> _boundaries;

  /// 边框总周长。
  late final double total;

  /// 角点 / 直边交界处的弧长位置（0 与 total 同时存在）。
  List<double> get boundaries => _boundaries;

  Offset pointAt(double distance) {
    if (total <= 0) return rect.topLeft;
    var d = distance % total;
    if (d < 0) d += total;
    final l = rect.left;
    final t = rect.top;
    final r = rect.right;
    final b = rect.bottom;
    final c = corner;
    // 1. 顶边：向右。
    if (d <= _sideX) return Offset(l + c + d, t);
    d -= _sideX;
    // 2. 右上圆角：-90° → 0°。
    if (d <= _arc) {
      final angle = -math.pi / 2 + (c == 0 ? 0 : d / c);
      return Offset(r - c + c * math.cos(angle), t + c + c * math.sin(angle));
    }
    d -= _arc;
    // 3. 右边：向下。
    if (d <= _sideY) return Offset(r, t + c + d);
    d -= _sideY;
    // 4. 右下圆角：0° → 90°。
    if (d <= _arc) {
      final angle = c == 0 ? 0 : d / c;
      return Offset(r - c + c * math.cos(angle), b - c + c * math.sin(angle));
    }
    d -= _arc;
    // 5. 底边：向左。
    if (d <= _sideX) return Offset(r - c - d, b);
    d -= _sideX;
    // 6. 左下圆角：90° → 180°。
    if (d <= _arc) {
      final angle = math.pi / 2 + (c == 0 ? 0 : d / c);
      return Offset(l + c + c * math.cos(angle), b - c + c * math.sin(angle));
    }
    d -= _arc;
    // 7. 左边：向上。
    if (d <= _sideY) return Offset(l, b - c - d);
    d -= _sideY;
    // 8. 左上圆角：180° → 270°。
    final angle = math.pi + (c == 0 ? 0 : (d / c).clamp(0.0, math.pi / 2));
    return Offset(l + c + c * math.cos(angle), t + c + c * math.sin(angle));
  }

  /// 在 `[start, end]`（未取模的连续弧长区间）上采样：自动插入经过的角点，
  /// 并把每段细分为不超过 [maxStep] 的步长，保证跨接缝也连续。
  List<double> sample(double start, double end, {double maxStep = 4}) {
    if (total <= 0 || end <= start) return [start];
    final points = <double>[start];
    final special = <double>[];
    final firstCycle = (start / total).floor() - 1;
    final lastCycle = (end / total).ceil() + 1;
    for (var cycle = firstCycle; cycle <= lastCycle; cycle += 1) {
      for (final boundary in _boundaries) {
        final value = boundary + cycle * total;
        if (value > start + 1e-6 && value < end - 1e-6) special.add(value);
      }
    }
    special.sort();
    var cursor = start;
    for (final target in [...special, end]) {
      if (target <= cursor + 1e-9) continue;
      final span = target - cursor;
      if (span > maxStep) {
        final steps = (span / maxStep).ceil();
        for (var index = 1; index < steps; index += 1) {
          points.add(cursor + span * index / steps);
        }
      }
      points.add(target);
      cursor = target;
    }
    return points;
  }
}
