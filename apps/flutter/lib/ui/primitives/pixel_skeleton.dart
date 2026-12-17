import 'package:material_ui/material_ui.dart';

import '../motion/runtime/motion_scope.dart';
import '../theme/app_theme.dart';

/// 骨架屏呼吸容器：内部占位块按主题 `motion.slow` 与 `disabledOpacity` 明暗起伏。
///
/// 减少动画（用户设置 / 系统关闭动画）时保持静止；只读主题令牌，不写死样式。
class PixelSkeleton extends StatefulWidget {
  const PixelSkeleton({super.key, required this.child});

  final Widget child;

  @override
  State<PixelSkeleton> createState() => _PixelSkeletonState();
}

class _PixelSkeletonState extends State<PixelSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final t = context.tokens;
    final reduced =
        (MotionScope.maybeOf(context)?.reduceMotion ?? false) ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    _controller.duration = t.motion.slow;
    if (reduced) {
      _controller
        ..stop()
        ..value = 1;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final low = t.metrics.disabledOpacity;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final opacity = low + (1 - low) * _controller.value;
        return Opacity(opacity: opacity, child: child);
      },
    );
  }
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
