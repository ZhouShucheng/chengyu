import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

/// Material 3 Expressive 的弹簧 token；主题与内置成品按名称引用。
const Map<String, SpringDescription> motionSprings = {
  'standardFastSpatial': Springs.standardFastSpatial,
  'standardDefaultSpatial': Springs.standardDefaultSpatial,
  'standardSlowSpatial': Springs.standardSlowSpatial,
  'standardFastEffects': Springs.standardFastEffects,
  'standardDefaultEffects': Springs.standardDefaultEffects,
  'standardSlowEffects': Springs.standardSlowEffects,
  'expressiveFastSpatial': Springs.expressiveFastSpatial,
  'expressiveDefaultSpatial': Springs.expressiveDefaultSpatial,
  'expressiveSlowSpatial': Springs.expressiveSlowSpatial,
  'expressiveFastEffects': Springs.expressiveFastEffects,
  'expressiveDefaultEffects': Springs.expressiveDefaultEffects,
  'expressiveSlowEffects': Springs.expressiveSlowEffects,
};

SpringDescription? motionSpringFor(String? name) {
  final key = name?.trim();
  if (key == null || key.isEmpty) return null;
  return motionSprings[key];
}

String? motionSpringKey(SpringDescription? spring) {
  if (spring == null) return null;
  for (final entry in motionSprings.entries) {
    if (entry.value.mass == spring.mass &&
        entry.value.stiffness == spring.stiffness &&
        entry.value.damping == spring.damping) {
      return entry.key;
    }
  }
  return null;
}

final Map<String, Duration> _settleDurations = {};

/// 弹簧从 0 到 1 完成振荡所需的名义时长；用于路由 / 页面转场的过渡时长。
///
/// 物理动画本身仍由 [SpringSimulation] 驱动；这个时长只给 Flutter 的
/// `Route.transitionDuration` 与摘要展示使用。
Duration motionSpringDuration(String name) {
  final key = name.trim();
  return _settleDurations.putIfAbsent(key, () {
    final spring = motionSpringFor(key);
    if (spring == null) return const Duration(milliseconds: 260);
    final simulation = SpringSimulation(spring, 0, 1, 0);
    for (var micros = 1000; micros <= 2000000; micros += 1000) {
      if (simulation.isDone(micros / 1000000)) {
        return Duration(milliseconds: (micros / 1000).ceil());
      }
    }
    return const Duration(milliseconds: 1000);
  });
}

/// 把 0..1 的路线进度映射为同一段自然弹簧曲线；用于 Navigator 路由动画
/// 这类由 Flutter 自己推进时间的场景。
class MotionSpringCurve extends Curve {
  MotionSpringCurve(this.spring, {required Duration duration})
    : _durationSeconds = duration.inMicroseconds / 1000000;

  final SpringDescription spring;
  final double _durationSeconds;

  @override
  double transform(double t) {
    final clamped = t.clamp(0.0, 1.0);
    if (clamped == 0) return 0;
    if (clamped == 1) return 1;
    final simulation = SpringSimulation(spring, 0, 1, 0);
    final end = simulation.x(_durationSeconds);
    if (!end.isFinite || end.abs() < 0.000001) return clamped;
    return simulation.x(clamped * _durationSeconds) / end;
  }
}
