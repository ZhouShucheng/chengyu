import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../effects/motion_effect.dart';
import '../events/motion_event.dart';
import '../recipe/motion_recipe.dart';
import 'motion_scope.dart';

/// 读取某个事件在当前作用域下的实际播放时长。
Duration motionDurationFor(BuildContext context, MotionRecipe recipe) {
  final settings = readMotionSettings(context);
  return scaleMotionDuration(
    recipe.duration,
    reduceMotion: settings.reduceMotion,
    rate: settings.rate,
  );
}

/// 页面 / 弹窗 / 浮层共用的配方转场：正向播进入事件，反向播退出事件。
Widget buildMotionTransition(
  BuildContext context, {
  required MotionEvent enterEvent,
  required MotionEvent exitEvent,
  required Animation<double> animation,
  required Widget child,
}) {
  final recipe = context.tokens.motion.recipeFor(
    animation.status == AnimationStatus.reverse ? exitEvent : enterEvent,
  );
  return MotionEffect(recipe: recipe, animation: animation, child: child);
}
