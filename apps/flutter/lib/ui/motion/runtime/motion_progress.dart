import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../effects/motion_effect_kind.dart';
import '../events/motion_event.dart';
import '../recipe/motion_recipe.dart';
import 'motion_scope.dart';

/// 进度型事件的驱动组件：把数值变化按事件配方过渡成 0..1 的进度。
///
/// 进度事件（如进度条）由数据驱动，不由控制器一次性播完；主题通过
/// `motionEffects.progressUpdate` 决定使用哪种进度效果与时长 / 曲线。
class MotionProgress extends StatefulWidget {
  const MotionProgress({
    super.key,
    required this.value,
    required this.builder,
    this.event = MotionEvent.progressUpdate,
  });

  final double value;

  /// 参数为当前动画后的进度（0..1）与解析出的配方。
  final Widget Function(
    BuildContext context,
    double progress,
    MotionRecipe recipe,
  )
  builder;

  final MotionEvent event;

  @override
  State<MotionProgress> createState() => _MotionProgressState();
}

class _MotionProgressState extends State<MotionProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  MotionRecipe? _recipe;
  double _from = 0;
  double _to = 0;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration.zero,
      value: 1,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final recipe = context.tokens.motion.recipeFor(widget.event);
    if (!_initialized) {
      _initialized = true;
      _recipe = recipe;
      final value = widget.value.clamp(0.0, 1.0);
      _from = value;
      _to = value;
      _controller.value = 1;
      return;
    }
    _recipe = recipe;
  }

  @override
  void didUpdateWidget(covariant MotionProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.event != widget.event || oldWidget.value != widget.value) {
      _animateTo(widget.value.clamp(0.0, 1.0));
    }
  }

  double _display(MotionRecipe recipe, double raw) {
    final eased = recipe.progress(raw);
    return _from + (_to - _from) * eased;
  }

  void _animateTo(double target) {
    final recipe = _recipe ?? context.tokens.motion.recipeFor(widget.event);
    final current = _display(recipe, _controller.value);
    _recipe = recipe;
    _from = current;
    _to = target;
    final settings = readMotionSettings(context);
    final duration = scaleMotionDuration(
      recipe.duration,
      reduceMotion: settings.reduceMotion,
      rate: settings.rate,
    );
    if (recipe.effect == MotionEffectKind.none || duration == Duration.zero) {
      _controller
        ..stop()
        ..value = 1;
      return;
    }
    _controller
      ..stop()
      ..duration = duration
      ..value = 0
      ..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final recipe = _recipe ?? context.tokens.motion.recipeFor(widget.event);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) =>
          widget.builder(context, _display(recipe, _controller.value), recipe),
    );
  }
}
