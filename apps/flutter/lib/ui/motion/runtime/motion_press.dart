import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../effects/motion_effect.dart';
import '../effects/motion_effect_kind.dart';
import '../events/motion_event.dart';
import '../recipe/motion_recipe.dart';
import 'motion_scope.dart';

/// 状态型事件（按钮按压）的驱动组件：按下列表播到 1，松开回到 0。
///
/// 效果、时长、曲线与参数都来自主题对 `buttonPress` 的配方；减少动画时
/// 直接切到按下 / 松开状态，不播放过渡帧。
class MotionPress extends StatefulWidget {
  const MotionPress({
    super.key,
    required this.pressed,
    required this.child,
    this.event = MotionEvent.buttonPress,
  });

  final bool pressed;
  final Widget child;
  final MotionEvent event;

  @override
  State<MotionPress> createState() => _MotionPressState();
}

class _MotionPressState extends State<MotionPress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  MotionRecipe? _recipe;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: Duration.zero);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _recipe = context.tokens.motion.recipeFor(widget.event);
    if (!_initialized) {
      _initialized = true;
      _sync(animate: false);
    }
  }

  @override
  void didUpdateWidget(covariant MotionPress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pressed != widget.pressed ||
        oldWidget.event != widget.event) {
      _sync(animate: true);
    }
  }

  void _sync({required bool animate}) {
    final recipe = _recipe ?? context.tokens.motion.recipeFor(widget.event);
    final target = widget.pressed ? 1.0 : 0.0;
    final settings = readMotionSettings(context);
    final duration = scaleMotionDuration(
      recipe.duration,
      reduceMotion: settings.reduceMotion,
      rate: settings.rate,
    );
    if (!animate ||
        recipe.effect == MotionEffectKind.none ||
        duration == Duration.zero) {
      _controller
        ..stop()
        ..value = target;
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
