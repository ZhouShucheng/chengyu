import 'package:flutter/physics.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

import '../model/motion_target.dart';
import '../effects/motion_effect_kind.dart';
import '../model/motion_trigger.dart';
import '../recipe/motion_recipe.dart';
import 'motion_scope.dart';

/// 当 [signal] 变化时按当前方案把 [child] 播一遍。
///
/// 用于 Tab 切换、内容替换、提交反馈、主题切换、列表项加入 / 删除等
/// “原地重播”的动画；空闲时直接渲染原 [child]，不产生任何包装。
class MotionReplay extends StatefulWidget {
  const MotionReplay({
    super.key,
    required this.trigger,
    required this.signal,
    required this.child,
    this.target,
    this.match = const <String, String>{},
    this.playOnMount = false,
    this.onCompleted,
  });

  final MotionTriggerKind trigger;
  final Object? signal;
  final Widget child;
  final MotionTarget? target;
  final Map<String, String> match;

  /// 首次挂载时若 [signal] 非空就立即播放。
  final bool playOnMount;
  final VoidCallback? onCompleted;

  @override
  State<MotionReplay> createState() => _MotionReplayState();
}

class _MotionReplayState extends State<MotionReplay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  ResolvedMotion? _motion;
  Timer? _resetTimer;
  bool _active = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration.zero,
      lowerBound: -0.25,
      upperBound: 1.25,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.playOnMount && widget.signal != null) {
      _play(initial: true);
    }
  }

  @override
  void didUpdateWidget(covariant MotionReplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.signal != widget.signal ||
        oldWidget.trigger != widget.trigger ||
        oldWidget.target?.instanceId != widget.target?.instanceId ||
        oldWidget.target?.anchorId != widget.target?.anchorId ||
        oldWidget.target?.roleId != widget.target?.roleId ||
        oldWidget.target?.surfaceId != widget.target?.surfaceId) {
      _play(initial: false);
    }
  }

  void _play({required bool initial}) {
    final tokens = context.tokens;
    final motion = resolveOrDefaultMotion(
      context,
      widget.trigger,
      target: widget.target,
      match: widget.match,
    );
    final duration = resolvedMotionDuration(context, motion);
    _resetTimer?.cancel();
    _motion = motion;
    if (!motion.hasLayerMotion || duration == Duration.zero) {
      _controller
        ..stop()
        ..value = 0;
      if (_active && !initial) {
        setState(() => _active = false);
      } else {
        _active = false;
      }
      _notifyDone();
      return;
    }
    if (initial) {
      _active = true;
    } else {
      setState(() => _active = true);
    }
    _controller
      ..stop()
      ..duration = duration
      ..value = 0;
    final spring = motion.spring;
    final future = spring != null
        ? _controller.animateWith(SpringSimulation(spring, 0, 1, 0))
        : _controller.forward();
    future.whenComplete(() {
      if (!mounted) return;
      if (widget.trigger.isExit) {
        _resetTimer = Timer(tokens.motion.slow, () {
          if (!mounted) return;
          setState(() => _active = false);
          _controller.value = 0;
        });
      }
      _notifyDone();
    });
  }

  void _notifyDone() {
    final callback = widget.onCompleted;
    if (callback == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) callback();
    });
  }

  @override
  void dispose() {
    _resetTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = _motion;
    if (!_active || motion == null || !motion.hasLayerMotion) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final raw = widget.trigger.isExit
            ? 1 - _controller.value
            : _controller.value;
        return motion.spring == null
            ? motion.build(raw, child!)
            : motion.buildSpring(raw, child!);
      },
    );
  }
}

/// 让一个列表项按当前方案的删除触发器退场，动画结束后通知页面移除它。
class PixelMotionExit extends StatefulWidget {
  const PixelMotionExit({
    super.key,
    required this.child,
    this.trigger = MotionTriggerKind.itemRemove,
    this.target = const MotionTarget(roleId: MotionAnchorIds.listItemRole),
    this.onDone,
  });

  final Widget child;
  final MotionTriggerKind trigger;
  final MotionTarget? target;
  final VoidCallback? onDone;

  @override
  State<PixelMotionExit> createState() => _PixelMotionExitState();
}

class _PixelMotionExitState extends State<PixelMotionExit>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  ResolvedMotion? _motion;
  bool _started = false;
  bool _instant = false;
  bool _collapseGap = false;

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
    final motion = resolveOrDefaultMotion(
      context,
      widget.trigger,
      target: widget.target,
    );
    _motion = motion;
    _collapseGap = !motion.layers.any(
      (layer) => layer.recipe.effect == MotionEffectKind.sizeFade,
    );
    final duration = resolvedMotionDuration(context, motion);
    if (!motion.hasLayerMotion || duration == Duration.zero) {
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
    final motion = _motion;
    if (_instant || motion == null || !motion.hasLayerMotion) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final progress = 1 - _controller.value;
        final animated = motion.build(progress, child!);
        if (!_collapseGap) return animated;
        // fade / dissolve / split 等不改变高度的退场也收拢空位，
        // 避免动画结束后列表整段跳一下。
        return ClipRect(
          child: SizeTransition(
            sizeFactor: AlwaysStoppedAnimation<double>(motion.ease(progress)),
            alignment: Alignment.topCenter,
            child: animated,
          ),
        );
      },
    );
  }
}

/// 持续循环播放某个位置（如解析中卡片）的等待程序，直到自身从树上移除。
class MotionLoop extends StatefulWidget {
  const MotionLoop({
    super.key,
    required this.trigger,
    required this.target,
    required this.child,
    this.match = const <String, String>{},
  });

  final MotionTriggerKind trigger;
  final MotionTarget target;
  final Map<String, String> match;
  final Widget child;

  @override
  State<MotionLoop> createState() => _MotionLoopState();
}

class _MotionLoopState extends State<MotionLoop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  ResolvedMotion? _motion;
  Duration _duration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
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
    _motion = motion;
    final duration = resolvedMotionDuration(context, motion);
    if (duration == Duration.zero || !motion.hasLayerMotion) {
      _controller
        ..stop()
        ..value = 0;
      _duration = Duration.zero;
      return;
    }
    final changed = _motion != motion || _duration != duration;
    _duration = duration;
    if (changed || !_controller.isAnimating) {
      _controller
        ..stop()
        ..duration = duration
        ..repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = _motion;
    if (motion == null ||
        !motion.hasLayerMotion ||
        _duration == Duration.zero) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) => motion.build(_controller.value, child!),
    );
  }
}
