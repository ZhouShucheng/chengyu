import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// 统一页面过渡：时长与曲线来自主题的 `motion`，页面不写死动画参数。
Route<T> pixelRoute<T>(BuildContext context, WidgetBuilder builder) {
  final t = context.tokens;
  return PageRouteBuilder<T>(
    transitionDuration: t.motion.base,
    reverseTransitionDuration: t.motion.fast,
    pageBuilder: (routeContext, _, _) => builder(routeContext),
    transitionsBuilder: (routeContext, animation, _, child) {
      final tokens = routeContext.tokens;
      final curved = CurvedAnimation(
        parent: animation,
        curve: tokens.motion.standard,
        reverseCurve: tokens.motion.standard.flipped,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.02),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}
