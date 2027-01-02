import 'package:material_ui/material_ui.dart';

import '../model/motion_target.dart';
import '../model/motion_trigger.dart';
import 'motion_scope.dart';

/// 拖拽排序的代理装饰：由 `reorder.lift` 触发器的程序决定被拖起项外观。
Widget Function(Widget child, int index, Animation<double> animation)
buildMotionReorderLift(BuildContext context) {
  final motion = resolveOrDefaultMotion(
    context,
    MotionTriggerKind.reorderLift,
    target: const MotionTarget(roleId: MotionAnchorIds.listItemRole),
  );
  final settings = readMotionSettings(context);
  return (child, index, animation) {
    if (!motion.hasLayerMotion || settings.reduceMotion) return child;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) => Material(
        color: Colors.transparent,
        child: motion.build(animation.value, child!),
      ),
    );
  };
}
