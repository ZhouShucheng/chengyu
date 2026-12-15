import 'package:material_ui/material_ui.dart';

import '../motion/events/motion_event.dart';
import '../motion/runtime/motion_scope.dart';
import '../motion/runtime/motion_transition.dart';
import '../theme/app_theme.dart';

/// 统一页面过渡：效果、时长与曲线来自当前主题的 `pageEnter` / `pageExit` 配方。
/// 页面不写死动画参数；进入与退出可以分别由主题定义。
Route<T> pixelRoute<T>(BuildContext context, WidgetBuilder builder) {
  final t = context.tokens;
  final enter = t.motion.recipeFor(MotionEvent.pageEnter);
  final exit = t.motion.recipeFor(MotionEvent.pageExit);
  final settings = readMotionSettings(context);
  return PageRouteBuilder<T>(
    transitionDuration: scaleMotionDuration(
      enter.duration,
      reduceMotion: settings.reduceMotion,
      rate: settings.rate,
    ),
    reverseTransitionDuration: scaleMotionDuration(
      exit.duration,
      reduceMotion: settings.reduceMotion,
      rate: settings.rate,
    ),
    pageBuilder: (routeContext, _, _) => builder(routeContext),
    transitionsBuilder: (routeContext, animation, _, child) {
      return buildMotionTransition(
        routeContext,
        enterEvent: MotionEvent.pageEnter,
        exitEvent: MotionEvent.pageExit,
        animation: animation,
        child: child,
      );
    },
  );
}
