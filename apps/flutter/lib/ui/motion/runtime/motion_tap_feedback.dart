import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../effects/motion_effect.dart';
import '../effects/motion_effect_kind.dart';
import '../effects/motion_particles.dart';
import '../recipe/motion_clip.dart';
import '../recipe/motion_clip_targets.dart';
import 'motion_clip_runtime.dart';
import 'motion_screen_tap.dart';
import '../../theme/app_theme.dart';

/// 特殊位置点击反馈：读取指定位置（如「推荐源点击」）的特殊位置成品，
/// 默认回落该位置的内置成品，不读取通用事件动画。
///
/// 点击时立即调用 [onTap]；若成品不是「无动效」，在文字周围用不裁切、
/// 不拦截点击的覆盖层播放粒子（烟花 / 飘雪），并把非粒子效果（回弹等）
/// 叠加到子组件上。同时向根层登记该指针已被特殊位置消费，避免再触发
/// 全局 `screenTap` 动画。
class MotionTapFeedback extends StatefulWidget {
  const MotionTapFeedback({
    super.key,
    required this.operation,
    required this.child,
    this.onTap,
    this.haptic = true,
    this.behavior = HitTestBehavior.opaque,
  });

  final MotionOperation operation;
  final Widget child;
  final VoidCallback? onTap;
  final bool haptic;
  final HitTestBehavior behavior;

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
  MotionClip? _playingClip;
  int _sequence = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTap() {
    final clip = effectiveOperationClip(context, widget.operation);
    final duration = motionClipDurationFor(context, clip);
    final hasLayers =
        duration > Duration.zero &&
        clip.layers.any((layer) => layer.effect != MotionEffectKind.none);
    final hasParticles =
        hasLayers &&
        clip.layers.any((layer) => isMotionParticleEffect(layer.effect));
    if (widget.haptic) {
      unawaited(HapticFeedback.selectionClick());
    }
    widget.onTap?.call();
    if (!hasLayers) {
      _controller.stop();
      if (_portal.isShowing) _portal.hide();
      if (_playingClip != null) setState(() => _playingClip = null);
      return;
    }
    final sequence = ++_sequence;
    setState(() => _playingClip = clip);
    _controller
      ..stop()
      ..duration = duration
      ..value = 0;
    if (hasParticles) {
      _portal.show();
    } else if (_portal.isShowing) {
      _portal.hide();
    }
    _controller.forward().whenComplete(() {
      if (!mounted || sequence != _sequence) return;
      setState(() => _playingClip = null);
      if (_portal.isShowing) _portal.hide();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final clip = _playingClip;
    Widget content = widget.child;
    if (clip != null) {
      final transformLayers = clip.layers
          .where(
            (layer) =>
                layer.effect != MotionEffectKind.none &&
                !isMotionParticleEffect(layer.effect),
          )
          .toList(growable: false);
      if (transformLayers.isNotEmpty) {
        content = AnimatedBuilder(
          animation: _controller,
          child: widget.child,
          builder: (context, child) {
            var result = child!;
            for (final layer in transformLayers) {
              final recipe = motionClipLayerRecipe(clip, layer, t.motion);
              result = buildMotionEffect(
                recipe,
                recipe.progress(_controller.value),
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
        final activeClip = _playingClip;
        if (activeClip == null) return const SizedBox.shrink();
        final layers = activeClip.layers
            .where((layer) => isMotionParticleEffect(layer.effect))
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
              builder: (context, _) {
                final raw = _controller.value;
                return Stack(
                  fit: StackFit.expand,
                  clipBehavior: Clip.none,
                  children: [
                    for (final layer in layers)
                      Positioned.fill(
                        child: Builder(
                          builder: (context) {
                            final recipe = motionClipLayerRecipe(
                              activeClip,
                              layer,
                              tokens.motion,
                            );
                            return MotionParticleLayer(
                              recipe: recipe,
                              progress: recipe.progress(raw),
                              origin: Offset(box / 2, box / 2),
                            );
                          },
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        );
      },
      child: Listener(
        onPointerDown: (event) {
          MotionTapScope.read(context)?.markHandled(event.pointer);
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
