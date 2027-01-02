import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../effects/motion_effect.dart';
import '../effects/motion_effect_kind.dart';
import '../effects/motion_particles.dart';
import '../model/motion_target.dart';
import '../model/motion_trigger.dart';
import '../recipe/motion_recipe.dart';
import 'motion_screen_tap.dart';
import 'motion_scope.dart';

/// 局部点击反馈：按当前方案解析该位置作用域的 `tap` 绑定。
///
/// - 本地作用域（instance / anchor / role）有绑定时消费该次指针，不触发全局
///   屏幕点击；`mode: add` 已由解析器把全局程序叠在下面一起播放。
/// - 只有全局绑定时不消费指针，交给根层 [MotionScreenTapLayer] 在点击坐标播放。
class MotionTapFeedback extends StatefulWidget {
  const MotionTapFeedback({
    super.key,
    required this.child,
    this.target = const MotionTarget(anchorId: MotionAnchorIds.recommendSource),
    this.onTap,
    this.haptic = true,
    this.behavior = HitTestBehavior.opaque,
    this.trigger = MotionTriggerKind.tap,
    this.match = const <String, String>{},
  });

  final MotionTarget target;
  final Widget child;
  final VoidCallback? onTap;
  final bool haptic;
  final HitTestBehavior behavior;
  final MotionTriggerKind trigger;
  final Map<String, String> match;

  @override
  State<MotionTapFeedback> createState() => _MotionTapFeedbackState();
}

class _MotionTapFeedbackState extends State<MotionTapFeedback>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Duration.zero,
  );
  final OverlayPortalController _portal = OverlayPortalController();
  ResolvedMotion? _playing;
  int _sequence = 0;

  bool get _hasLocalBinding {
    final motion = resolveOrDefaultMotion(
      context,
      widget.trigger,
      target: widget.target,
      match: widget.match,
    );
    final binding = motion.binding;
    return binding != null && binding.scope.level.rank > 0;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTap() {
    final motion = resolveOrDefaultMotion(
      context,
      widget.trigger,
      target: widget.target,
      match: widget.match,
    );
    if (widget.haptic) {
      unawaited(HapticFeedback.selectionClick());
    }
    widget.onTap?.call();
    // 只有全局绑定时不本地播放，交给根层 screenTap 在真实点击坐标播放。
    if (!_hasLocalBinding) {
      return;
    }
    final duration = resolvedMotionDuration(context, motion);
    final hasParticle =
        motion.hasLayerMotion &&
        duration > Duration.zero &&
        motion.layers.any(
          (layer) => isMotionParticleEffect(layer.recipe.effect),
        );
    final hasTransform =
        motion.hasLayerMotion &&
        duration > Duration.zero &&
        motion.layers.any(
          (layer) =>
              layer.recipe.effect != MotionEffectKind.none &&
              !isMotionParticleEffect(layer.recipe.effect),
        );
    if (!hasParticle && !hasTransform) {
      _controller.stop();
      if (_portal.isShowing) _portal.hide();
      if (_playing != null) setState(() => _playing = null);
      return;
    }
    final sequence = ++_sequence;
    setState(() => _playing = motion);
    _controller
      ..stop()
      ..duration = duration
      ..value = 0;
    if (hasParticle) {
      _portal.show();
    } else if (_portal.isShowing) {
      _portal.hide();
    }
    _controller.forward().whenComplete(() {
      if (!mounted || sequence != _sequence) return;
      setState(() => _playing = null);
      if (_portal.isShowing) _portal.hide();
    });
  }

  @override
  Widget build(BuildContext context) {
    final motion = _playing;
    Widget content = widget.child;
    if (motion != null) {
      final transformLayers = motion.layers
          .where(
            (layer) =>
                layer.recipe.effect != MotionEffectKind.none &&
                !isMotionParticleEffect(layer.recipe.effect),
          )
          .toList(growable: false);
      if (transformLayers.isNotEmpty) {
        content = AnimatedBuilder(
          animation: _controller,
          child: widget.child,
          builder: (context, child) {
            var result = child!;
            for (final layer in transformLayers) {
              result = buildMotionEffect(
                layer.recipe,
                motion.layerProgress(layer, _controller.value),
                result,
              );
            }
            return result;
          },
        );
      }
    }
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _portal,
      overlayChildBuilder: (overlayContext, info) {
        final active = _playing;
        if (active == null) return const SizedBox.shrink();
        final layers = active.layers
            .where((layer) => isMotionParticleEffect(layer.recipe.effect))
            .toList(growable: false);
        if (layers.isEmpty) return const SizedBox.shrink();
        final tokens = overlayContext.tokens;
        final center = MatrixUtils.transformPoint(
          info.childPaintTransform,
          Offset(info.childSize.width / 2, info.childSize.height / 2),
        );
        final box = tokens.metrics.xl * 9;
        return Positioned(
          left: center.dx - box / 2,
          top: center.dy - box / 2,
          width: box,
          height: box,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => Stack(
                fit: StackFit.expand,
                clipBehavior: Clip.none,
                children: [
                  for (final layer in layers)
                    Positioned.fill(
                      child: MotionParticleLayer(
                        recipe: layer.recipe,
                        progress: active.layerProgress(
                          layer,
                          _controller.value,
                        ),
                        origin: Offset(box / 2, box / 2),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
      child: Listener(
        onPointerDown: (event) {
          if (_hasLocalBinding) {
            MotionTapScope.read(context)?.markHandled(event.pointer);
          }
        },
        child: GestureDetector(
          behavior: widget.behavior,
          onTap: _handleTap,
          child: content,
        ),
      ),
    );
  }
}
