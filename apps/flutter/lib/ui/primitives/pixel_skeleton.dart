import 'package:material_ui/material_ui.dart';

import '../motion/runtime/motion_replay.dart';
import '../motion/model/motion_target.dart';
import '../motion/model/motion_trigger.dart';
import '../theme/app_theme.dart';

/// 骨架屏容器：占位内容交给 [MotionLoop] 按指定操作位置持续循环播放整体动画。
///
/// 不内置固定动效；解析中卡片等目标的 `loading.loop` 绑定决定循环程序，开启减少动画
/// 时直接显示静态占位内容。
class PixelSkeleton extends StatelessWidget {
  const PixelSkeleton({
    super.key,
    this.target = const MotionTarget(anchorId: MotionAnchorIds.parsingCard),
    required this.child,
  });

  final MotionTarget target;
  final Widget child;

  @override
  Widget build(BuildContext context) => MotionLoop(
    trigger: MotionTriggerKind.loadingLoop,
    target: target,
    child: child,
  );
}

/// 骨架占位块：主题底色 + 细描边，尺寸由调用方按 token 传入。
class PixelSkeletonBlock extends StatelessWidget {
  const PixelSkeletonBlock({
    super.key,
    this.width,
    this.height,
    this.borderRadius,
  });

  final double? width;
  final double? height;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      width: width,
      height: height ?? t.metrics.icon,
      decoration: BoxDecoration(
        color: t.colors.sunk,
        borderRadius: borderRadius ?? t.metrics.borderRadiusScaled(0.3),
        border: Border.all(color: t.colors.frame, width: t.metrics.border / 2),
      ),
    );
  }
}
