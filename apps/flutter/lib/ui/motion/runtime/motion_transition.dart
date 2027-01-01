import 'package:material_ui/material_ui.dart';

import '../model/motion_target.dart';
import '../model/motion_trigger.dart';
import 'motion_scope.dart';

/// 读取某个转场触发器的实际播放时长（减少动画归零）。
Duration motionTransitionDuration(
  BuildContext context,
  MotionTriggerKind trigger, {
  MotionTarget? target,
  Map<String, String> match = const <String, String>{},
}) {
  final motion = resolveOrDefaultMotion(
    context,
    trigger,
    target: target,
    match: match,
  );
  return resolvedMotionDuration(context, motion);
}

/// 页面 / 弹窗 / 浮层共用的方案转场：正向播进入触发器，反向播退出触发器。
Widget buildMotionTransition(
  BuildContext context, {
  required MotionTriggerKind enterTrigger,
  required MotionTriggerKind exitTrigger,
  required Animation<double> animation,
  required Widget child,
  MotionTarget? target,
  Map<String, String> match = const <String, String>{},
}) {
  final trigger = animation.status == AnimationStatus.reverse
      ? exitTrigger
      : enterTrigger;
  final motion = resolveOrDefaultMotion(
    context,
    trigger,
    target: target,
    match: match,
  );
  if (motion.isNone) return child;
  return AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, current) => motion.spring == null
        ? motion.build(animation.value, current!)
        : motion.buildSpringEased(animation.value, current!),
  );
}
