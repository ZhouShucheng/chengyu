import 'package:flutter/gestures.dart'
    show kLongPressTimeout, kPrimaryButton, kTouchSlop;
import 'package:material_ui/material_ui.dart';

import '../effects/motion_effect_kind.dart';
import '../effects/motion_particles.dart';
import '../events/motion_event.dart';
import '../recipe/motion_recipe.dart';
import 'motion_scope.dart';

/// 协调「特殊位置点击」与「屏幕点击」：特殊位置在 pointerDown 时标记
/// 该指针已被消费，根层在 pointerUp 时跳过屏幕点击事件，实现特殊位置
/// 优先于全局事件。
class MotionTapCoordinator {
  final Set<int> _handledPointers = <int>{};

  void markHandled(int pointer) => _handledPointers.add(pointer);

  bool consumeHandled(int pointer) => _handledPointers.remove(pointer);

  void clear(int pointer) => _handledPointers.remove(pointer);
}

class MotionTapScope extends InheritedWidget {
  const MotionTapScope({
    super.key,
    required this.coordinator,
    required super.child,
  });

  final MotionTapCoordinator coordinator;

  static MotionTapCoordinator? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<MotionTapScope>()?.coordinator;

  @override
  bool updateShouldNotify(MotionTapScope oldWidget) =>
      oldWidget.coordinator != coordinator;
}

class _TapTrack {
  _TapTrack({required this.position, required this.timeStamp});

  final Offset position;
  final Duration timeStamp;
  bool moved = false;
}

class _ScreenTapBurst {
  const _ScreenTapBurst({
    required this.id,
    required this.position,
    required this.recipe,
    required this.duration,
  });

  final int id;
  final Offset position;
  final MotionRecipe recipe;
  final Duration duration;
}

/// 全局「屏幕点击」事件层：监听根页面 pointer，未命中特殊位置时在点击
/// 位置播放当前主题 / 自动画预设配置的 `screenTap` 配方（默认烟花）。
///
/// 粒子在页面内容之上绘制且不参与命中测试；滚动 / 拖动 / 长按不触发。
class MotionScreenTapLayer extends StatefulWidget {
  const MotionScreenTapLayer({super.key, required this.child});

  final Widget child;

  @override
  State<MotionScreenTapLayer> createState() => _MotionScreenTapLayerState();
}

class _MotionScreenTapLayerState extends State<MotionScreenTapLayer> {
  final MotionTapCoordinator _coordinator = MotionTapCoordinator();
  final Map<int, _TapTrack> _tracks = <int, _TapTrack>{};
  final List<_ScreenTapBurst> _bursts = <_ScreenTapBurst>[];
  int _nextId = 0;
  MotionRecipe? _screenTapRecipe;
  Duration _screenTapDuration = Duration.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final settings = readMotionSettings(context);
    final recipe = motionRecipeFor(context, MotionEvent.screenTap);
    _screenTapRecipe = recipe;
    _screenTapDuration = scaleMotionDuration(
      recipe.duration,
      reduceMotion: settings.reduceMotion,
      rate: settings.rate,
    );
  }

  void _onPointerDown(PointerDownEvent event) {
    if (event.buttons != 0 && (event.buttons & kPrimaryButton) == 0) return;
    _tracks[event.pointer] = _TapTrack(
      position: event.localPosition,
      timeStamp: event.timeStamp,
    );
  }

  void _onPointerMove(PointerMoveEvent event) {
    final track = _tracks[event.pointer];
    if (track == null || track.moved) return;
    if ((event.localPosition - track.position).distance > kTouchSlop) {
      track.moved = true;
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    final track = _tracks.remove(event.pointer);
    final handled = _coordinator.consumeHandled(event.pointer);
    if (track == null || handled || track.moved) return;
    if (event.timeStamp - track.timeStamp > kLongPressTimeout) {
      return;
    }
    _trigger(event.localPosition);
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _tracks.remove(event.pointer);
    _coordinator.clear(event.pointer);
  }

  void _trigger(Offset position) {
    final recipe = _screenTapRecipe;
    final duration = _screenTapDuration;
    if (recipe == null || duration == Duration.zero) return;
    if (!isMotionParticleEffect(recipe.effect)) return;
    final burst = _ScreenTapBurst(
      id: _nextId++,
      position: position,
      recipe: recipe,
      duration: duration,
    );
    setState(() {
      if (_bursts.length >= 8) _bursts.removeAt(0);
      _bursts.add(burst);
    });
  }

  void _removeBurst(int id) {
    if (!mounted) return;
    setState(() => _bursts.removeWhere((burst) => burst.id == id));
  }

  @override
  Widget build(BuildContext context) {
    return MotionTapScope(
      coordinator: _coordinator,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _onPointerDown,
        onPointerMove: _onPointerMove,
        onPointerUp: _onPointerUp,
        onPointerCancel: _onPointerCancel,
        child: Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            for (final burst in _bursts)
              Positioned.fill(
                key: ValueKey('motion-screen-tap-${burst.id}'),
                child: IgnorePointer(
                  child: _ScreenTapEffect(
                    key: ValueKey('motion-screen-tap-effect-${burst.id}'),
                    burst: burst,
                    onCompleted: () => _removeBurst(burst.id),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ScreenTapEffect extends StatefulWidget {
  const _ScreenTapEffect({
    super.key,
    required this.burst,
    required this.onCompleted,
  });

  final _ScreenTapBurst burst;
  final VoidCallback onCompleted;

  @override
  State<_ScreenTapEffect> createState() => _ScreenTapEffectState();
}

class _ScreenTapEffectState extends State<_ScreenTapEffect>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _reported = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.burst.duration,
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_reported) {
        _reported = true;
        widget.onCompleted();
      }
    });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final recipe = widget.burst.recipe;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => MotionParticleLayer(
        recipe: recipe,
        progress: recipe.progress(_controller.value),
        origin: widget.burst.position,
      ),
    );
  }
}
