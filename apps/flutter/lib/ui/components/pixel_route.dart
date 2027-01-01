import 'package:material_ui/material_ui.dart';

import '../motion/model/motion_trigger.dart';
import '../motion/runtime/motion_transition.dart';

/// 统一页面过渡：效果、时长与曲线来自当前主题的 `route.enter` / `route.exit` 配方。
///
/// 使用 `MaterialRouteTransitionMixin` 让下层页面（包括 `MaterialApp.home`
/// 根页面）收到 `secondaryAnimation`，共享轴下一起错位淡出；页面不写死动画参数。
Route<T> pixelRoute<T>(BuildContext context, WidgetBuilder builder) {
  final enterDuration = motionTransitionDuration(
    context,
    MotionTriggerKind.routeEnter,
  );
  final exitDuration = motionTransitionDuration(
    context,
    MotionTriggerKind.routeExit,
  );
  return _PixelPageRoute<T>(
    builder: builder,
    enterDuration: enterDuration,
    exitDuration: exitDuration,
  );
}

class _PixelPageRoute<T> extends PageRoute<T>
    with MaterialRouteTransitionMixin<T> {
  _PixelPageRoute({
    required this.builder,
    required this.enterDuration,
    required this.exitDuration,
  });

  final WidgetBuilder builder;
  final Duration enterDuration;
  final Duration exitDuration;

  @override
  Duration get transitionDuration => enterDuration;

  @override
  Duration get reverseTransitionDuration => exitDuration;

  @override
  bool get maintainState => true;

  @override
  Widget buildContent(BuildContext context) => builder(context);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return buildMotionTransition(
      context,
      enterTrigger: MotionTriggerKind.routeEnter,
      exitTrigger: MotionTriggerKind.routeExit,
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
    );
  }
}

/// 根页面（`MaterialApp.home` 等 MaterialPageRoute）使用的页面转场。
///
/// 根页面平时不播进入动画，但被 `pixelRoute` 页面覆盖时会收到
/// `secondaryAnimation`；共享轴下它跟随新页面反向错位并淡出，返回时复位。
class PixelPageTransitionsBuilder extends PageTransitionsBuilder {
  const PixelPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return buildMotionTransition(
      context,
      enterTrigger: MotionTriggerKind.routeEnter,
      exitTrigger: MotionTriggerKind.routeExit,
      animation: animation,
      secondaryAnimation: secondaryAnimation,
      child: child,
    );
  }
}

/// 所有平台统一切到 [PixelPageTransitionsBuilder]：页面转场完全由主题动效驱动，
/// 不跟随平台自带缩放 / 淡入。
PageTransitionsTheme pixelPageTransitionsTheme() => PageTransitionsTheme(
  builders: <TargetPlatform, PageTransitionsBuilder>{
    for (final platform in TargetPlatform.values)
      platform: const PixelPageTransitionsBuilder(),
  },
);
