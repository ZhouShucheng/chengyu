import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../motion/model/motion_target.dart';
import '../motion/model/motion_trigger.dart';
import '../motion/recipe/motion_recipe.dart';
import '../motion/runtime/motion_scope.dart';
import '../theme/app_theme.dart';

/// 列表首屏错峰入场：按索引延迟播放 `item.add` 程序。
///
/// - 只影响前 [maxStagger] 项；更靠后的项与后续追加的项直接显示；
/// - 同一滚动容器内每项只播放一次，滑出视口被回收后再滑回不会重播高度展开；
/// - 滚动容器已经处于滚动偏移时挂载的新项直接显示，避免滑动途中顶开列表；
/// - 延迟步长取当前主题 `t.motion.fast / 4`，时长、曲线与效果全部来自 `item.add`
///   方案，不新增触发器或白名单；
/// - 减少动画、无方案或零时长时直接显示，不创建 ticker。
class PixelListReveal extends StatefulWidget {
  const PixelListReveal({
    super.key,
    required this.index,
    required this.child,
    this.maxStagger = 8,
  });

  final int index;
  final Widget child;

  /// 首屏错峰的最大项数；超过后直接显示，避免长列表越晚越慢。
  final int maxStagger;

  @override
  State<PixelListReveal> createState() => _PixelListRevealState();
}

final Expando<Set<Object>> _revealedByScrollable = Expando<Set<Object>>(
  'pixelListRevealSeen',
);

class _PixelListRevealState extends State<PixelListReveal>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  ResolvedMotion? _motion;
  Duration _delay = Duration.zero;
  bool _started = false;

  bool _shouldSkipForScroll(BuildContext context) {
    final scrollable = Scrollable.maybeOf(context);
    if (scrollable == null) return false;
    final seen = _revealedByScrollable[scrollable] ??= <Object>{};
    final itemKey = widget.key ?? widget.index;
    final alreadySeen = !seen.add(itemKey);
    if (alreadySeen) return true;
    final position = scrollable.position;
    // 带初始偏移或滚动途中才挂载的项直接满高显示，避免 sizeFade 突然撑开顶动列表。
    return position.hasPixels && position.pixels > 0.5;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.index < 0 || widget.index >= widget.maxStagger) return;
    if (_shouldSkipForScroll(context)) return;
    if (readMotionSettings(context).reduceMotion) return;
    final motion = resolveOrDefaultMotion(
      context,
      MotionTriggerKind.itemAdd,
      target: const MotionTarget(roleId: MotionAnchorIds.listItemRole),
    );
    final duration = resolvedMotionDuration(context, motion);
    if (!motion.hasLayerMotion || duration == Duration.zero) return;
    final step = context.tokens.motion.fast ~/ 4;
    _motion = motion;
    _delay = step * widget.index;
    _controller = AnimationController(vsync: this, duration: _delay + duration)
      ..forward();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final motion = _motion;
    if (controller == null || motion == null) return widget.child;
    return AnimatedBuilder(
      animation: controller,
      child: widget.child,
      builder: (context, child) {
        final total = controller.duration!.inMicroseconds;
        final delay = _delay.inMicroseconds;
        final span = math.max(1, total - delay);
        final local = ((controller.value * total) - delay) / span;
        final progress = local.clamp(0.0, 1.0);
        if (motion.spring == null) return motion.build(progress, child!);
        return motion.buildSpring(motion.springProgress(progress), child!);
      },
    );
  }
}
