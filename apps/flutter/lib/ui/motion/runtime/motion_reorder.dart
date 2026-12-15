import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../effects/motion_effect.dart';
import '../effects/motion_effect_kind.dart';
import '../events/motion_event.dart';
import 'motion_scope.dart';

/// 拖拽排序的代理装饰：由 `reorderLift` 配方决定被拖起项的外观。
///
/// 手势位移本身由 Flutter 的 ReorderableList 负责；主题可以替换抬起时的
/// 效果（默认轻微放大），并遵守减少动画。
Widget Function(Widget child, int index, Animation<double> animation)
buildMotionReorderLift(BuildContext context) {
  final recipe = context.tokens.motion.recipeFor(MotionEvent.reorderLift);
  final settings = readMotionSettings(context);
  return (child, index, animation) {
    if (recipe.effect == MotionEffectKind.none) return child;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = settings.reduceMotion
            ? 1.0
            : recipe.progress(animation.value);
        return Material(
          color: Colors.transparent,
          child: buildMotionEffect(recipe, t, child!),
        );
      },
    );
  };
}
