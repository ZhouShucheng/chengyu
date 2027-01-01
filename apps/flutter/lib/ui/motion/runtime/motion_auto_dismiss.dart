import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../model/motion_target.dart';
import '../model/motion_trigger.dart';
import '../recipe/motion_recipe.dart';
import 'motion_scope.dart';

/// 自动退场的进入型动效：挂载时按 [trigger] 正向播放，停留 [holdDuration]
/// 后用 [closeTrigger] 对应的程序退场，再回调 [onDismiss]。
class MotionAutoDismiss extends StatefulWidget {
  const MotionAutoDismiss({
    super.key,
    required this.onDismiss,
    required this.child,
    this.trigger = MotionTriggerKind.surfaceOpen,
    this.closeTrigger = MotionTriggerKind.surfaceClose,
    this.target = const MotionTarget(surfaceId: 'toast'),
    this.match = const <String, String>{'surface': 'toast'},
    this.holdDuration,
  });

  final MotionTriggerKind trigger;
  final MotionTriggerKind closeTrigger;
  final MotionTarget? target;
  final Map<String, String> match;
  final Duration? holdDuration;
  final VoidCallback onDismiss;
  final Widget child;

  @override
  State<MotionAutoDismiss> createState() => _MotionAutoDismissState();
}

class _MotionAutoDismissState extends State<MotionAutoDismiss>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  ResolvedMotion? _motion;
  ResolvedMotion? _closeMotion;
  Timer? _timer;
  bool _started = false;
  bool _closing = false;
  bool _closingAnimated = false;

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
    final motion = resolveOrDefaultMotion(
      context,
      widget.trigger,
      target: widget.target,
      match: widget.match,
    );
    final closeMotion = resolveOrDefaultMotion(
      context,
      widget.closeTrigger,
      target: widget.target,
      match: widget.match,
    );
    _motion = motion;
    _closeMotion = closeMotion;
    final duration = resolvedMotionDuration(context, motion);
    final canAnimate = !motion.isNone && duration != Duration.zero;
    if (canAnimate) {
      _controller
        ..duration = duration
        ..forward();
    } else {
      _controller.value = 1;
    }
    _timer = Timer(widget.holdDuration ?? t.motion.toast, _close);
  }

  void _close() {
    if (_closing || !mounted) return;
    _closing = true;
    _timer?.cancel();
    final closeMotion = _closeMotion;
    final closeDuration = resolvedMotionDuration(context, closeMotion);
    final canAnimate =
        closeMotion != null &&
        !closeMotion.isNone &&
        closeDuration != Duration.zero;
    if (!canAnimate) {
      widget.onDismiss();
      return;
    }
    setState(() {
      _motion = closeMotion;
      _closingAnimated = true;
    });
    _controller
      ..stop()
      ..duration = closeDuration
      ..value = 0
      ..forward().whenComplete(() {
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
    final motion = _motion;
    if (motion == null || motion.isNone) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final raw = _closingAnimated
            ? 1 - _controller.value
            : _controller.value;
        return motion.build(raw, child!);
      },
    );
  }
}
