import 'package:material_ui/material_ui.dart';

/// 动效作用域：统一承载「减少动画」与预览倍速。
///
/// 根节点按「用户设置 > 系统关闭动画」合成 [reduceMotion]；
/// 预览页在局部再包一层只改 [rate]。主题配方不能绕过这里强制播放。
class MotionScope extends InheritedWidget {
  const MotionScope({
    super.key,
    required this.reduceMotion,
    this.rate = 1,
    required super.child,
  });

  /// 是否减少动画：为 true 时所有动效时长压到 0。
  final bool reduceMotion;

  /// 播放速率倍率：1 正常，0.5 半速（只用于动画预览页）。
  final double rate;

  static MotionScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MotionScope>();

  /// 不建立依赖的一次性读取：事件回调里取当前作用域。
  static MotionScope? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<MotionScope>();

  @override
  bool updateShouldNotify(MotionScope oldWidget) =>
      oldWidget.reduceMotion != reduceMotion || oldWidget.rate != rate;
}

/// 把配方时长换算成实际播放时长：减少动画 → 0；倍速 → 按比例缩放。
Duration scaleMotionDuration(
  Duration duration, {
  required bool reduceMotion,
  double rate = 1,
}) {
  if (reduceMotion) return Duration.zero;
  final safeRate = rate <= 0 ? 1.0 : rate;
  if (safeRate == 1) return duration;
  return Duration(microseconds: (duration.inMicroseconds / safeRate).round());
}

/// 读取当前上下文的动效设置；没有 [MotionScope] 时保持正常播放。
({bool reduceMotion, double rate}) readMotionSettings(BuildContext context) {
  final scope = MotionScope.read(context);
  return (reduceMotion: scope?.reduceMotion ?? false, rate: scope?.rate ?? 1.0);
}
