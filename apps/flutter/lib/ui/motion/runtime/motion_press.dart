import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../effects/motion_effect.dart';
import '../effects/motion_effect_kind.dart';
import '../events/motion_event.dart';
import '../recipe/motion_clip.dart';
import '../recipe/motion_recipe.dart';
import 'motion_clip_runtime.dart';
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
    this.motionId,
    this.motionClip,
  });

  final bool pressed;
  final Widget child;
  final MotionEvent event;

  /// 具名控件锚点；设置了专属按压动画时只覆盖该控件。
  final String? motionId;

  /// 直接指定的按钮按下动画（例如首页卡片打开成品里的卡片动作部分）。
  final MotionClip? motionClip;

  @override
  State<MotionPress> createState() => _MotionPressState();
}

class _MotionPressState extends State<MotionPress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  MotionRecipe? _recipe;
  MotionClip? _clip;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: Duration.zero);
  }

  void _resolveClip() {
    final direct = widget.motionClip;
    if (direct != null) {
      _clip = direct;
      return;
    }
    _clip = widget.motionId == null && widget.event != MotionEvent.buttonPress
        ? null
        : bindingClipFor(context, widget.motionId);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveClip();
    _recipe = motionRecipeFor(context, widget.event);
    if (!_initialized) {
      _initialized = true;
      _sync(animate: false);
    }
  }

  @override
  void didUpdateWidget(covariant MotionPress oldWidget) {
    super.didUpdateWidget(oldWidget);
    final clipChanged = oldWidget.motionClip?.id != widget.motionClip?.id;
    _resolveClip();
    _recipe = motionRecipeFor(context, widget.event);
    if (oldWidget.pressed != widget.pressed ||
        oldWidget.event != widget.event ||
        oldWidget.motionId != widget.motionId ||
        clipChanged) {
      _sync(animate: true);
    }
  }

  void _sync({required bool animate}) {
    final recipe = _recipe ?? motionRecipeFor(context, widget.event);
    final clip = _clip;
    final target = widget.pressed ? 1.0 : 0.0;
    final settings = readMotionSettings(context);
    final baseDuration = clip == null
        ? recipe.duration
        : motionClipBaseDuration(clip, context.tokens.motion);
    final duration = scaleMotionDuration(
      baseDuration,
      reduceMotion: settings.reduceMotion,
      rate: settings.rate,
    );
    if (!animate ||
        (clip == null && recipe.effect == MotionEffectKind.none) ||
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
    final clip = _clip;
    if (clip != null) {
      return AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) => buildMotionClipEffect(
          clip,
          context.tokens.motion,
          _controller.value,
          child!,
        ),
      );
    }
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
