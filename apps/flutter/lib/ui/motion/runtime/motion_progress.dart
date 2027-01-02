import 'package:material_ui/material_ui.dart';

import '../model/motion_target.dart';
import '../model/motion_trigger.dart';
import '../recipe/motion_recipe.dart';
import 'motion_scope.dart';

/// 进度型驱动组件：把数值变化按当前方案过渡成 0..1 的进度。
class MotionProgress extends StatefulWidget {
  const MotionProgress({
    super.key,
    required this.value,
    required this.builder,
    this.trigger = MotionTriggerKind.progressChange,
    this.target,
    this.match = const <String, String>{},
  });

  final double value;

  /// 参数为当前动画后的最终进度（0..1）与解析出的方案。
  final Widget Function(
    BuildContext context,
    double progress,
    ResolvedMotion motion,
  )
  builder;

  final MotionTriggerKind trigger;
  final MotionTarget? target;
  final Map<String, String> match;

  @override
  State<MotionProgress> createState() => _MotionProgressState();
}

class _MotionProgressState extends State<MotionProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  ResolvedMotion? _motion;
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
    final motion = resolveOrDefaultMotion(
      context,
      widget.trigger,
      target: widget.target,
      match: widget.match,
    );
    if (!_initialized) {
      _initialized = true;
      _motion = motion;
      final value = widget.value.clamp(0.0, 1.0);
      _from = value;
      _to = value;
      _controller.value = 1;
      return;
    }
    _motion = motion;
  }

  @override
  void didUpdateWidget(covariant MotionProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trigger != widget.trigger ||
        oldWidget.value != widget.value) {
      _animateTo(widget.value.clamp(0.0, 1.0));
    }
  }

  double _display(ResolvedMotion motion, double raw) {
    final eased = motion.ease(raw);
    return _from + (_to - _from) * eased;
  }

  void _animateTo(double target) {
    final motion =
        _motion ??
        resolveOrDefaultMotion(
          context,
          widget.trigger,
          target: widget.target,
          match: widget.match,
        );
    final current = _display(motion, _controller.value);
    _motion = motion;
    _from = current;
    _to = target;
    final duration = resolvedMotionDuration(context, motion);
    if (!motion.hasLayerMotion || duration == Duration.zero) {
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
    final motion =
        _motion ??
        resolveOrDefaultMotion(
          context,
          widget.trigger,
          target: widget.target,
          match: widget.match,
        );
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) =>
          widget.builder(context, _display(motion, _controller.value), motion),
    );
  }
}
