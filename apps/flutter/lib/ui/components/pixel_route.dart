import 'package:material_ui/material_ui.dart';

import '../motion/model/motion_trigger.dart';
import '../motion/runtime/motion_transition.dart';

/// 路由内容外壳扩展点：应用可以在 Navigator 外层提供，让所有 `pixelRoute`
/// 页面自动套上统一的底部浮层（例如音乐迷你播放条）与安全区留白。
///
/// 外壳位于路由内容内部，因此全屏页面压在其上时，被覆盖页面的浮层会自然被
/// 盖住并在退场时随页面一起露出，不需要等全屏页销毁再显示。
typedef PixelRouteChromeBuilder = Widget Function(
  BuildContext context,
  Widget child,
);

class PixelRouteChromeScope extends InheritedWidget {
  const PixelRouteChromeScope({
    super.key,
    required this.builder,
    required super.child,
  });

  final PixelRouteChromeBuilder builder;

  static PixelRouteChromeBuilder? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PixelRouteChromeScope>()?.builder;

  @override
  bool updateShouldNotify(PixelRouteChromeScope oldWidget) =>
      oldWidget.builder != builder;
}

/// 统一页面过渡：效果、时长与曲线来自当前主题的 `route.enter` / `route.exit` 配方。
///
/// 使用 `MaterialRouteTransitionMixin` 让下层页面（包括 `MaterialApp.home`
/// 根页面）收到 `secondaryAnimation`，共享轴下一起错位淡出；页面不写死动画参数。
///
/// [useRouteChrome] 为 false 时跳过 [PixelRouteChromeScope] 外壳，供全屏媒体
/// 播放页使用（它们自己铺满舞台，不应在内部再渲染浮动迷你条）。
Route<T> pixelRoute<T>(
  BuildContext context,
  WidgetBuilder builder, {
  bool useRouteChrome = true,
}) {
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
    useRouteChrome: useRouteChrome,
  );
}

class _PixelPageRoute<T> extends PageRoute<T>
    with MaterialRouteTransitionMixin<T> {
  _PixelPageRoute({
    required this.builder,
    required this.enterDuration,
    required this.exitDuration,
    this.useRouteChrome = true,
  });

  final WidgetBuilder builder;
  final Duration enterDuration;
  final Duration exitDuration;
  final bool useRouteChrome;

  @override
  Duration get transitionDuration => enterDuration;

  @override
  Duration get reverseTransitionDuration => exitDuration;

  @override
  bool get maintainState => true;

  @override
  Widget buildContent(BuildContext context) {
    final content = builder(context);
    if (!useRouteChrome) return content;
    final chrome = PixelRouteChromeScope.maybeOf(context);
    return chrome == null ? content : chrome(context, content);
  }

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
