import 'package:flutter/widgets.dart';

/// 跟踪根 Navigator 的顶层路由：用于在二级页显示全局迷你播放条、
/// 在弹窗 / 底部动作表打开时隐藏它。
class AppRouteTracker extends NavigatorObserver {
  final ValueNotifier<Route<dynamic>?> topRoute = ValueNotifier(null);

  /// 当前是否停留在根路由（AppShell 底部导航所在页面）。
  final ValueNotifier<bool> atRoot = ValueNotifier(true);

  final List<Route<dynamic>> _routes = [];
  bool _updateScheduled = false;
  bool _disposed = false;

  void _update() {
    if (_updateScheduled || _disposed) return;
    _updateScheduled = true;
    // Navigator 在构建期间推送初始路由 / 新路由，延后到帧末同步，避免
    // 监听者在 build 阶段被标记重建。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateScheduled = false;
      if (_disposed) return;
      topRoute.value = _routes.isEmpty ? null : _routes.last;
      atRoot.value = _routes.length <= 1;
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.add(route);
    _update();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _update();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routes.remove(route);
    _update();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (newRoute != null) {
      if (index >= 0) {
        _routes[index] = newRoute;
      } else {
        _routes.add(newRoute);
      }
    } else if (index >= 0) {
      _routes.removeAt(index);
    }
    _update();
  }

  void dispose() {
    _disposed = true;
    topRoute.dispose();
    atRoot.dispose();
  }
}
