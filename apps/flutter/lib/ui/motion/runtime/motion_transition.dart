import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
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
///
/// 传了 [secondaryAnimation]（页面路由）且进入程序是横向共享轴时，被新页面
/// 覆盖的旧页面按同一弹簧反向错位、保持不透明，返回时复位；减少动画时不做位移。
/// 旧页不再同步淡出，避免双层透明度叠加时透出窗口底色造成闪烁。
/// 竖向位移、缩放、淡入淡出等程序保持原行为，旧页面不动。
Widget buildMotionTransition(
  BuildContext context, {
  required MotionTriggerKind enterTrigger,
  required MotionTriggerKind exitTrigger,
  required Animation<double> animation,
  required Widget child,
  Animation<double>? secondaryAnimation,
  MotionTarget? target,
  Map<String, String> match = const <String, String>{},
}) {
  final enterMotion = resolveOrDefaultMotion(
    context,
    enterTrigger,
    target: target,
    match: match,
  );
  final exitMotion = resolveOrDefaultMotion(
    context,
    exitTrigger,
    target: target,
    match: match,
  );
  final reduceMotion = readMotionSettings(context).reduceMotion;
  final sharedDx = reduceMotion || secondaryAnimation == null
      ? null
      : enterMotion.sharedAxisDx;
  if (!enterMotion.hasLayerMotion &&
      !exitMotion.hasLayerMotion &&
      sharedDx == null) {
    return child;
  }

  final pageColor = sharedDx == null ? null : context.tokens.colors.page;

  Widget buildFrame(Widget current) {
    final leaving = animation.status == AnimationStatus.reverse;
    final motion = leaving ? exitMotion : enterMotion;
    var result = current;
    if (motion.hasLayerMotion) {
      if (motion.spring == null) {
        result = motion.build(animation.value, result);
      } else if (leaving) {
        result = motion.buildSpring(
          motion.springProgressReverse(animation.value),
          result,
        );
      } else {
        result = motion.buildSpringEased(animation.value, result);
      }
    }
    if (sharedDx != null) {
      final raw = secondaryAnimation!.value;
      if (raw > 0) {
        final eased = enterMotion.spring == null
            ? enterMotion.ease(raw)
            : secondaryAnimation.status == AnimationStatus.reverse
            ? enterMotion.springProgressReverse(raw)
            : enterMotion.springProgress(raw);
        // 底层页左移会在右侧露出透明缝隙；补一层不透明主题底色，避免透出窗口黑底形成灰条阴影。
        result = ColoredBox(
          color: pageColor!,
          child: FractionalTranslation(
            translation: Offset(-sharedDx * eased, 0),
            child: result,
          ),
        );
      }
    }
    return result;
  }

  final listenable = secondaryAnimation == null
      ? animation
      : Listenable.merge(<Listenable>[animation, secondaryAnimation]);
  return AnimatedBuilder(
    animation: listenable,
    child: child,
    builder: (context, current) => buildFrame(current!),
  );
}
