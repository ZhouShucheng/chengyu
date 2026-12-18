import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/ui/motion/effects/border_perimeter.dart';

void main() {
  test('圆角矩形周长按直边与四段圆角弧计算并闭合', () {
    const radius = 16.0;
    const rect = Rect.fromLTWH(8, 8, 300, 200);
    final geometry = BorderPerimeter(rect: rect, radius: radius);
    final expected =
        (rect.width - radius * 2 + rect.height - radius * 2) * 2 +
        radius * math.pi * 2;
    expect(geometry.total, closeTo(expected, 0.0001));
    expect(geometry.pointAt(0).dx, closeTo(rect.left + radius, 0.0001));
    expect(geometry.pointAt(0).dy, closeTo(rect.top, 0.0001));
    final nearEnd = geometry.pointAt(geometry.total - 1e-6);
    expect((nearEnd - geometry.pointAt(0)).distance, lessThan(1e-4));
    expect(
      (geometry.pointAt(geometry.total * 0.25) - geometry.pointAt(0)).distance,
      greaterThan(0),
    );
  });

  test('直角矩形四角位置正确', () {
    final geometry = BorderPerimeter(
      rect: const Rect.fromLTWH(0, 0, 200, 100),
      radius: 0,
    );
    expect(geometry.total, 600);
    expect(geometry.pointAt(0), const Offset(0, 0));
    expect(geometry.pointAt(200), const Offset(200, 0));
    expect(geometry.pointAt(300), const Offset(200, 100));
    expect(geometry.pointAt(500), const Offset(0, 100));
    expect(geometry.pointAt(600), geometry.pointAt(0));
  });

  test('等高亮采样在圆角、直边与循环接缝处都连续且步长均匀', () {
    final geometry = BorderPerimeter(
      rect: const Rect.fromLTWH(8, 8, 300, 200),
      radius: 16,
    );
    const highlight = 260.0;
    for (final head in [
      10.0,
      120.0,
      320.0,
      geometry.total - 20,
      geometry.total - 1,
    ]) {
      final points = geometry.sample(head - highlight, head);
      expect(points.first, closeTo(head - highlight, 1e-6));
      expect(points.last, closeTo(head, 1e-6));
      for (var index = 1; index < points.length; index += 1) {
        final step = points[index] - points[index - 1];
        expect(step, greaterThan(0));
        expect(step, lessThanOrEqualTo(4.0001));
        final chord =
            (geometry.pointAt(points[index]) -
                    geometry.pointAt(points[index - 1]))
                .distance;
        expect(chord, lessThanOrEqualTo(step + 0.0001));
      }
    }
  });

  test('采样会精确包含经过的角点，循环跨接缝不跳段', () {
    final geometry = BorderPerimeter(
      rect: const Rect.fromLTWH(0, 0, 200, 100),
      radius: 0,
    );
    final points = geometry.sample(-15, 15);
    expect(points, contains(0));
    final wrapped = geometry.sample(geometry.total - 15, geometry.total + 15);
    expect(wrapped, contains(geometry.total));
    var maxChord = 0.0;
    for (var index = 1; index < wrapped.length; index += 1) {
      final chord =
          (geometry.pointAt(wrapped[index]) -
                  geometry.pointAt(wrapped[index - 1]))
              .distance;
      if (chord > maxChord) maxChord = chord;
    }
    expect(maxChord, lessThanOrEqualTo(4.0001));
  });
}
