import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/motion_recipe.dart';
import 'motion_scope.dart';

/// 按已缓动 / 已步进的进度 [t] 渲染一个效果。
///
/// 只动 opacity / transform / size，不触发布局以外的副作用；所有效果共用
/// 这一个实现，主题只能选效果与调参数。
Widget buildMotionEffect(MotionRecipe recipe, double t, Widget child) {
  final progress = t.clamp(0.0, 1.0);
  switch (recipe.effect) {
    case MotionEffectKind.none:
      return child;
    case MotionEffectKind.fade:
      return Opacity(opacity: progress, child: child);
    case MotionEffectKind.slideFade:
      final dx = recipe.param('dx', 0);
      final dy = recipe.param('dy', 0.02);
      return Opacity(
        opacity: progress,
        child: FractionalTranslation(
          translation: Offset(dx * (1 - progress), dy * (1 - progress)),
          child: child,
        ),
      );
    case MotionEffectKind.scaleFade:
      final start = recipe.param('scale', 0.98);
      return Opacity(
        opacity: progress,
        child: Transform.scale(
          scale: start + (1 - start) * progress,
          child: child,
        ),
      );
    case MotionEffectKind.sizeFade:
      return ClipRect(
        child: SizeTransition(
          sizeFactor: AlwaysStoppedAnimation<double>(progress),
          alignment: Alignment.topCenter,
          child: Opacity(opacity: progress, child: child),
        ),
      );
  }
}

/// 用配方驱动一段 [animation]（0..1）的过渡包装。
class MotionEffect extends StatelessWidget {
  const MotionEffect({
    super.key,
    required this.recipe,
    required this.animation,
    required this.child,
  });

  final MotionRecipe recipe;
  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (recipe.effect == MotionEffectKind.none) return child;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) =>
          buildMotionEffect(recipe, recipe.progress(animation.value), child!),
    );
  }
}

/// 让一个列表项按当前主题的「删除」配方退场，动画结束后通知页面移除它。
class PixelMotionExit extends StatefulWidget {
  const PixelMotionExit({
    super.key,
    required this.child,
    this.event = MotionEvent.itemRemoved,
    this.onDone,
  });

  final Widget child;
  final MotionEvent event;
  final VoidCallback? onDone;

  @override
  State<PixelMotionExit> createState() => _PixelMotionExitState();
}

class _PixelMotionExitState extends State<PixelMotionExit>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _started = false;
  bool _instant = false;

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
    final tokens = context.tokens;
    final recipe = tokens.motion.recipeFor(widget.event);
    final settings = readMotionSettings(context);
    final duration = scaleMotionDuration(
      recipe.duration,
      reduceMotion: settings.reduceMotion,
      rate: settings.rate,
    );
    if (recipe.effect == MotionEffectKind.none || duration == Duration.zero) {
      _instant = true;
      _finishAfterFrame();
      return;
    }
    _controller
      ..duration = duration
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _finishAfterFrame();
      })
      ..forward();
  }

  void _finishAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onDone?.call();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final recipe = context.tokens.motion.recipeFor(widget.event);
    if (_instant || recipe.effect == MotionEffectKind.none) {
      return widget.child;
    }
    return MotionEffect(
      recipe: recipe,
      animation: ReverseAnimation(_controller),
      child: widget.child,
    );
  }
}
