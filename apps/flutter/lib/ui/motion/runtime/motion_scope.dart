import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../events/motion_event.dart';
import '../preset/motion_preset.dart';
import '../recipe/motion_recipe.dart';

/// 动效作用域：统一承载「减少动画」与预览倍速。
///
/// 根节点按「用户设置 > 系统关闭动画」合成 [reduceMotion]；
/// 预览页在局部再包一层只改 [rate]。主题配方不能绕过这里强制播放。
class MotionScope extends InheritedWidget {
  const MotionScope({
    super.key,
    required this.reduceMotion,
    this.rate = 1,
    this.preset,
    required super.child,
  });

  /// 是否减少动画：为 true 时所有动效时长压到 0。
  final bool reduceMotion;

  /// 播放速率倍率：1 正常，0.5 半速（只用于动画预览页）。
  final double rate;

  /// 当前选中的全局自定义动画预设；null 表示使用当前主题的动画。
  final MotionPreset? preset;

  static MotionScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MotionScope>();

  /// 不建立依赖的一次性读取：事件回调里取当前作用域。
  static MotionScope? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<MotionScope>();

  @override
  bool updateShouldNotify(MotionScope oldWidget) =>
      oldWidget.reduceMotion != reduceMotion ||
      oldWidget.rate != rate ||
      oldWidget.preset != preset;
}

/// 读取当前事件真正生效的动画配方：选中的全局自定义预设优先，
/// 预设缺少该事件或未选择预设时回落到当前主题。
MotionRecipe motionRecipeFor(BuildContext context, MotionEvent event) {
  final base = context.tokens.motion;
  final preset = MotionScope.maybeOf(context)?.preset;
  if (preset == null) return base.recipeFor(event);
  return preset.recipeFor(event, base);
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
