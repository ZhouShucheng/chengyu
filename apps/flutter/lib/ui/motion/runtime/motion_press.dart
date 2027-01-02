import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../model/motion_target.dart';
import '../model/motion_trigger.dart';
import '../recipe/motion_recipe.dart';
import 'motion_scope.dart';

/// 状态型驱动组件：按 [trigger]（默认 press）把状态从 0 播放到 1，
/// 松开回到 0。目标默认是所有按钮（role:button），具名按钮可传 anchor。
class MotionPress extends StatefulWidget {
  const MotionPress({
    super.key,
    required this.pressed,
    required this.child,
    this.trigger = MotionTriggerKind.press,
    this.target = const MotionTarget(roleId: MotionAnchorIds.buttonRole),
    this.match = const <String, String>{},
  });

  final bool pressed;
  final Widget child;
  final MotionTriggerKind trigger;
  final MotionTarget? target;
  final Map<String, String> match;

  @override
  State<MotionPress> createState() => _MotionPressState();
}

class _MotionPressState extends State<MotionPress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  ResolvedMotion? _motion;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration.zero,
      lowerBound: -0.25,
      upperBound: 1.25,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion = resolveOrDefaultMotion(
      context,
      widget.trigger,
      target: widget.target,
      match: widget.match,
    );
    if (!_initialized) {
      _initialized = true;
      _sync(animate: false);
    }
  }

  @override
  void didUpdateWidget(covariant MotionPress oldWidget) {
    super.didUpdateWidget(oldWidget);
    _motion = resolveOrDefaultMotion(
      context,
      widget.trigger,
      target: widget.target,
      match: widget.match,
    );
    if (oldWidget.pressed != widget.pressed ||
        oldWidget.trigger != widget.trigger ||
        oldWidget.target?.anchorId != widget.target?.anchorId ||
        oldWidget.target?.instanceId != widget.target?.instanceId ||
        oldWidget.target?.roleId != widget.target?.roleId ||
        oldWidget.target?.surfaceId != widget.target?.surfaceId) {
      _sync(animate: true);
    }
  }

  void _sync({required bool animate}) {
    final motion = _motion;
    final target = widget.pressed ? 1.0 : 0.0;
    final duration = resolvedMotionDuration(context, motion);
    if (!animate ||
        motion == null ||
        !motion.hasLayerMotion ||
        duration == Duration.zero) {
      _controller
        ..stop()
        ..value = target;
      return;
    }
    final spring = motion.spring;
    if (spring != null) {
      final simulation = SpringSimulation(
        spring,
        _controller.value,
        target,
        _controller.velocity,
      );
      if (target >= _controller.value) {
        _controller.animateWith(simulation);
      } else {
        _controller.animateBackWith(simulation);
      }
      return;
    }
    _controller
      ..duration = duration
      ..animateTo(target);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = _motion;
    if (motion == null || !motion.hasLayerMotion) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) => motion.spring == null
          ? motion.build(_controller.value, child!)
          : motion.buildSpring(_controller.value, child!),
    );
  }
}
