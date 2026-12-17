import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../effects/motion_effect.dart';
import '../effects/motion_effect_kind.dart';
import '../events/motion_event.dart';
import '../recipe/motion_recipe.dart';
import 'motion_scope.dart';

/// 自动退场的进入型动效：挂载时按事件配方正向播放，停留 [tokens.motion.toast]
/// 后反向播放并回调 [onDismiss]。
///
/// 轻提示等 Overlay 浮层用它统一处理进入 / 退出动画与减少动画，不另写控制器。
/// [recipe] 可覆盖事件配方；[holdDuration] 可覆盖停留时长。
class MotionAutoDismiss extends StatefulWidget {
  const MotionAutoDismiss({
    super.key,
    required this.event,
    required this.onDismiss,
    required this.child,
    this.recipe,
    this.holdDuration,
  });

  final MotionEvent event;
  final MotionRecipe? recipe;
  final Duration? holdDuration;
  final VoidCallback onDismiss;
  final Widget child;

  @override
  State<MotionAutoDismiss> createState() => _MotionAutoDismissState();
}

class _MotionAutoDismissState extends State<MotionAutoDismiss>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  MotionRecipe? _recipe;
  Timer? _timer;
  bool _started = false;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: Duration.zero);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final t = context.tokens;
    final recipe = widget.recipe ?? motionRecipeFor(context, widget.event);
    final settings = readMotionSettings(context);
    final duration = scaleMotionDuration(
      recipe.duration,
      reduceMotion: settings.reduceMotion,
      rate: settings.rate,
    );
    _recipe = recipe;
    final canAnimate =
        recipe.effect != MotionEffectKind.none && duration != Duration.zero;
    if (canAnimate) {
      _controller
        ..duration = duration
        ..forward();
    } else {
      _controller.value = 1;
    }
    _timer = Timer(
      widget.holdDuration ?? t.motion.toast,
      () => _close(animate: canAnimate),
    );
  }

  void _close({required bool animate}) {
    if (_closing) return;
    _closing = true;
    _timer?.cancel();
    if (!animate) {
      widget.onDismiss();
      return;
    }
    _controller.reverse().whenComplete(() {
      if (mounted) widget.onDismiss();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final recipe = _recipe;
    if (recipe == null || recipe.effect == MotionEffectKind.none) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) =>
          buildMotionEffect(recipe, recipe.progress(_controller.value), child!),
    );
  }
}
