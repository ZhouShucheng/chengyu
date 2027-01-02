import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../model/motion_target.dart';
import '../model/motion_trigger.dart';
import '../recipe/motion_recipe.dart';
import 'motion_scope.dart';

/// 自定义浮层宿主的进入 / 退场动画：按 [enterTrigger] 与 [exitTrigger]
/// 解析当前主题方案，关闭时反向播放并在结束后回调 [onExited]。
///
/// 用于 OverlayPortal 等不走 Navigator 路由的自定义浮层（音乐面板、
/// 视频工具气泡等），保证它们与 `showPixelSheet` / `showPixelPopover` 共用
/// 同一个 `surface.open/close` 事件程序与减少动画规则。
class MotionSurfaceTransition extends StatefulWidget {
  const MotionSurfaceTransition({
    super.key,
    required this.open,
    required this.enterTrigger,
    required this.exitTrigger,
    required this.child,
    this.target,
    this.match = const <String, String>{},
    this.onExited,
  });

  final bool open;
  final MotionTriggerKind enterTrigger;
  final MotionTriggerKind exitTrigger;
  final MotionTarget? target;
  final Map<String, String> match;
  final Widget child;
  final VoidCallback? onExited;

  @override
  State<MotionSurfaceTransition> createState() =>
      _MotionSurfaceTransitionState();
}

class _MotionSurfaceTransitionState extends State<MotionSurfaceTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  ResolvedMotion? _enterMotion;
  ResolvedMotion? _exitMotion;
  bool _initialized = false;
  bool _exitedNotified = false;

  @override
  void initState() {
    super.initState();
    _controller =
        AnimationController(
          vsync: this,
          duration: Duration.zero,
          lowerBound: -0.25,
          upperBound: 1.25,
        )..addStatusListener((status) {
          if (status == AnimationStatus.dismissed) _notifyExited();
        });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveMotions();
    if (_initialized) return;
    _initialized = true;
    _sync(animate: false);
  }

  @override
  void didUpdateWidget(covariant MotionSurfaceTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.open != widget.open ||
        oldWidget.enterTrigger != widget.enterTrigger ||
        oldWidget.exitTrigger != widget.exitTrigger ||
        oldWidget.target?.instanceId != widget.target?.instanceId ||
        oldWidget.target?.anchorId != widget.target?.anchorId ||
        oldWidget.target?.roleId != widget.target?.roleId ||
        oldWidget.target?.surfaceId != widget.target?.surfaceId ||
        oldWidget.match['surface'] != widget.match['surface']) {
      _sync(animate: true);
    }
  }

  void _resolveMotions() {
    _enterMotion = resolveOrDefaultMotion(
      context,
      widget.enterTrigger,
      target: widget.target,
      match: widget.match,
    );
    _exitMotion = resolveOrDefaultMotion(
      context,
      widget.exitTrigger,
      target: widget.target,
      match: widget.match,
    );
  }

  void _sync({required bool animate}) {
    final motion = widget.open ? _enterMotion : _exitMotion;
    final duration = resolvedMotionDuration(context, motion);
    final canAnimate =
        motion != null && motion.hasLayerMotion && duration != Duration.zero;
    if (widget.open) {
      _exitedNotified = false;
      if (!canAnimate) {
        _controller
          ..stop()
          ..value = 1;
        return;
      }
      _controller.duration = duration;
      if (!animate) _controller.value = 0;
      final spring = motion.spring;
      if (spring != null) {
        _controller.animateWith(
          SpringSimulation(spring, _controller.value, 1, _controller.velocity),
        );
        return;
      }
      _controller.forward();
      return;
    }
    if (!canAnimate) {
      _controller
        ..stop()
        ..value = 0;
      _notifyExited();
      return;
    }
    _controller.duration = duration;
    if (!animate) _controller.value = 1;
    final spring = motion.spring;
    if (spring != null) {
      final simulation = SpringSimulation(
        spring,
        _controller.value,
        0,
        _controller.velocity,
      );
      _controller.animateBackWith(simulation);
      return;
    }
    _controller.reverse();
  }

  void _notifyExited() {
    if (widget.open || _exitedNotified) return;
    _exitedNotified = true;
    final callback = widget.onExited;
    if (callback == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) callback();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = widget.open ? _enterMotion : _exitMotion;
    if (motion == null || !motion.hasLayerMotion) {
      return widget.open ? widget.child : const SizedBox.shrink();
    }
    if (!widget.open &&
        (_controller.value <= 0 ||
            resolvedMotionDuration(context, motion) == Duration.zero)) {
      return const SizedBox.shrink();
    }
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) => motion.spring == null
          ? motion.build(_controller.value, child!)
          : motion.buildSpring(_controller.value, child!),
    );
  }
}
