import 'package:material_ui/material_ui.dart';

import '../motion/model/motion_trigger.dart';
import '../motion/runtime/motion_transition.dart';

/// 统一页面过渡：效果、时长与曲线来自当前主题的 `pageEnter` / `pageExit` 配方。
/// 页面不写死动画参数；进入与退出可以分别由主题定义。
Route<T> pixelRoute<T>(BuildContext context, WidgetBuilder builder) {
  final enterDuration = motionTransitionDuration(
    context,
    MotionTriggerKind.routeEnter,
  );
  final exitDuration = motionTransitionDuration(
    context,
    MotionTriggerKind.routeExit,
  );
  return PageRouteBuilder<T>(
    transitionDuration: enterDuration,
    reverseTransitionDuration: exitDuration,
    pageBuilder: (routeContext, _, _) => builder(routeContext),
    transitionsBuilder: (routeContext, animation, _, child) {
      return buildMotionTransition(
        routeContext,
        enterTrigger: MotionTriggerKind.routeEnter,
        exitTrigger: MotionTriggerKind.routeExit,
        animation: animation,
        child: child,
      );
    },
  );
}
