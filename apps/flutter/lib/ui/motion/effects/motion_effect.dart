import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../events/motion_event.dart';
import '../recipe/motion_recipe.dart';
import '../runtime/motion_scope.dart';
import 'motion_effect_kind.dart';

/// 按已缓动 / 已步进的进度 [t] 渲染一个效果。
///
/// 只动 opacity / transform / size / 裁剪 / 位图切片，不触发布局以外的副作用；
/// 所有效果共用这一个实现，主题只能选效果与调参数。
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
    case MotionEffectKind.split:
      return _SplitEffect(recipe: recipe, progress: progress, child: child);
    case MotionEffectKind.shatter:
      return _ShatterEffect(recipe: recipe, progress: progress, child: child);
    case MotionEffectKind.dissolve:
      return ClipPath(
        clipper: _DissolveClipper(
          cols: recipe.param('cols', 8).round().clamp(2, 16),
          rows: recipe.param('rows', 6).round().clamp(2, 12),
          progress: progress,
        ),
        child: child,
      );
    case MotionEffectKind.shake:
      final amplitude = recipe.param('amplitude', 0.035);
      final dx =
          math.sin(progress * math.pi * 2 * 3) * (1 - progress) * amplitude;
      return FractionalTranslation(translation: Offset(dx, 0), child: child);
    case MotionEffectKind.fill:
      return FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: progress,
        child: child,
      );
    case MotionEffectKind.press:
      final scale = recipe.param('scale', 0.97);
      return Transform.scale(scale: 1 - (1 - scale) * progress, child: child);
    case MotionEffectKind.lift:
      final scale = recipe.param('scale', 1.04);
      return Transform.scale(scale: 1 + (scale - 1) * progress, child: child);
    case MotionEffectKind.starfield:
      return child;
  }
}

/// 「撕开」：把 child 沿一条过中心的直线裁成两半，向两侧分开并轻微旋转。
class _SplitEffect extends StatelessWidget {
  const _SplitEffect({
    required this.recipe,
    required this.progress,
    required this.child,
  });

  final MotionRecipe recipe;
  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final angle = recipe.param('angle', 0) * math.pi / 180;
    final gap = recipe.param('gap', 0.12);
    final spin = recipe.param('spin', 0.04);
    final direction = Offset(math.cos(angle), math.sin(angle));
    final shift = direction * (gap * progress);
    final fade = progress < 0.7 ? 1.0 : ((1 - progress) / 0.3).clamp(0.0, 1.0);

    Widget half(bool positive) {
      return Transform.rotate(
        angle: (positive ? 1 : -1) * spin * progress,
        child: FractionalTranslation(
          translation: positive ? shift : -shift,
          child: ClipPath(
            clipper: _HalfPlaneClipper(
              direction: direction,
              positive: positive,
            ),
            child: child,
          ),
        ),
      );
    }

    return Opacity(
      opacity: fade,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [half(false), half(true)],
      ),
    );
  }
}

/// 沿过中心的直线裁出半个平面。
class _HalfPlaneClipper extends CustomClipper<Path> {
  _HalfPlaneClipper({required this.direction, required this.positive});

  final Offset direction;
  final bool positive;

  @override
  Path getClip(Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final dir = positive ? direction : -direction;
    final perp = Offset(-dir.dy, dir.dx);
    final reach = size.longestSide * 4;
    final polygon = Path()
      ..moveTo(center.dx + perp.dx * reach, center.dy + perp.dy * reach)
      ..lineTo(center.dx - perp.dx * reach, center.dy - perp.dy * reach)
      ..lineTo(
        center.dx - perp.dx * reach + dir.dx * reach,
        center.dy - perp.dy * reach + dir.dy * reach,
      )
      ..lineTo(
        center.dx + perp.dx * reach + dir.dx * reach,
        center.dy + perp.dy * reach + dir.dy * reach,
      )
      ..close();
    return Path.combine(
      PathOperation.intersect,
      Path()..addRect(Offset.zero & size),
      polygon,
    );
  }

  @override
  bool shouldReclip(covariant _HalfPlaneClipper oldClipper) =>
      oldClipper.direction != direction || oldClipper.positive != positive;
}

/// 「粉碎」：先抓取当前 child 的位图，再切成碎片向四周飞散、旋转并淡出。
///
/// 抓图是异步的：t=1 时直接显示原 child（同时后台截图）；截图未完成或失败时
/// 退回淡出，不阻塞删除等交互。
class _ShatterEffect extends StatefulWidget {
  const _ShatterEffect({
    required this.recipe,
    required this.progress,
    required this.child,
  });

  final MotionRecipe recipe;
  final double progress;
  final Widget child;

  @override
  State<_ShatterEffect> createState() => _ShatterEffectState();
}

class _ShatterEffectState extends State<_ShatterEffect> {
  final GlobalKey _boundaryKey = GlobalKey();
  ui.Image? _image;
  bool _requested = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _capture());
  }

  Future<void> _capture() async {
    if (_requested || _image != null) return;
    final boundary = _boundaryKey.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary) return;
    _requested = true;
    try {
      final image = await boundary.toImage(pixelRatio: 1);
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() => _image = image);
    } catch (_) {
      // 抓图失败：保持淡出兜底。
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.progress.clamp(0.0, 1.0);
    if (t >= 0.999) {
      return RepaintBoundary(key: _boundaryKey, child: widget.child);
    }
    final image = _image;
    if (image == null) {
      // 截图未完成：淡出兜底；RepaintBoundary 放在 Opacity 内，保证截到的是原图。
      return Opacity(
        opacity: t,
        child: RepaintBoundary(key: _boundaryKey, child: widget.child),
      );
    }
    final width = image.width.toDouble();
    final height = image.height.toDouble();
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _ShatterPainter(
          image: image,
          progress: t,
          cols: widget.recipe.param('cols', 5).round().clamp(2, 8),
          rows: widget.recipe.param('rows', 3).round().clamp(2, 6),
          spread: widget.recipe.param('spread', 1.0),
          spin: widget.recipe.param('spin', 0.7),
        ),
      ),
    );
  }
}

class _ShatterPainter extends CustomPainter {
  _ShatterPainter({
    required this.image,
    required this.progress,
    required this.cols,
    required this.rows,
    required this.spread,
    required this.spin,
  });

  final ui.Image image;
  final double progress;
  final int cols;
  final int rows;
  final double spread;
  final double spin;

  @override
  void paint(Canvas canvas, Size size) {
    final cellW = size.width / cols;
    final cellH = size.height / rows;
    final longest = math.max(size.width, size.height);
    final opacity = ((1 - progress) / 0.5).clamp(0.0, 1.0);
    // 只借位图画笔的 alpha 通道做淡出，不引入任何界面颜色。
    final paint = Paint()
      ..color = Color.fromRGBO(255, 255, 255, opacity)
      ..filterQuality = FilterQuality.none;
    for (var row = 0; row < rows; row += 1) {
      for (var col = 0; col < cols; col += 1) {
        final center = Offset((col + 0.5) * cellW, (row + 0.5) * cellH);
        final norm = Offset(
          (center.dx - size.width / 2) / (size.width / 2 + 1),
          (center.dy - size.height / 2) / (size.height / 2 + 1),
        );
        final length = norm.distance;
        final dir = length < 0.001 ? const Offset(0, -1) : norm / length;
        final noise = _cellNoise(col, row);
        final fly =
            dir * (spread * longest * (0.6 + 0.4 * noise) * progress) +
            Offset(0, spread * longest * 0.3 * progress * progress);
        final rotation =
            spin * (noise < 0.5 ? -1 : 1) * (0.5 + noise) * progress;
        final src = Rect.fromLTWH(col * cellW, row * cellH, cellW, cellH);
        final dst = Rect.fromCenter(
          center: Offset.zero,
          width: cellW,
          height: cellH,
        );
        canvas.save();
        canvas.translate(center.dx + fly.dx, center.dy + fly.dy);
        canvas.rotate(rotation);
        canvas.drawImageRect(image, src, dst, paint);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ShatterPainter oldDelegate) =>
      oldDelegate.image != image ||
      oldDelegate.progress != progress ||
      oldDelegate.cols != cols ||
      oldDelegate.rows != rows ||
      oldDelegate.spread != spread ||
      oldDelegate.spin != spin;
}

/// 「溶解」：把 child 划成格，按固定随机顺序逐格消失。
class _DissolveClipper extends CustomClipper<Path> {
  _DissolveClipper({
    required this.cols,
    required this.rows,
    required this.progress,
  });

  final int cols;
  final int rows;
  final double progress;

  @override
  Path getClip(Size size) {
    final path = Path();
    if (progress >= 0.999) {
      return path..addRect(Offset.zero & size);
    }
    final cellW = size.width / cols;
    final cellH = size.height / rows;
    for (var row = 0; row < rows; row += 1) {
      for (var col = 0; col < cols; col += 1) {
        if (progress > _cellNoise(col, row)) {
          path.addRect(
            Rect.fromLTWH(col * cellW, row * cellH, cellW, cellH).inflate(0.5),
          );
        }
      }
    }
    return path;
  }

  @override
  bool shouldReclip(covariant _DissolveClipper oldClipper) =>
      oldClipper.progress != progress ||
      oldClipper.cols != cols ||
      oldClipper.rows != rows;
}

/// 稳定的格子噪声（0..1），保证同一主题 / 同一列表项的溶解与飞行方向不跳。
double _cellNoise(int col, int row) {
  var hash = (col * 374761393 + row * 668265263) & 0x7fffffff;
  hash = ((hash ^ (hash >> 13)) * 1274126177) & 0x7fffffff;
  hash = hash ^ (hash >> 16);
  return (hash & 0xffff) / 65535.0;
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

/// 当 [trigger] 变化时按当前主题的 [event] 配方把 [child] 播一遍。
///
/// 用于 Tab 切换、内容替换、提交反馈、主题切换等“原地重播”的动画；
/// 空闲时直接渲染原 [child]，不产生任何包装。
class MotionReplay extends StatefulWidget {
  const MotionReplay({
    super.key,
    required this.event,
    required this.trigger,
    required this.child,
    this.playOnMount = false,
    this.onCompleted,
  });

  final MotionEvent event;
  final Object? trigger;
  final Widget child;

  /// 首次挂载时若 [trigger] 非空就立即播放（用于条件插入的卡片 / 提示）。
  final bool playOnMount;
  final VoidCallback? onCompleted;

  @override
  State<MotionReplay> createState() => _MotionReplayState();
}

class _MotionReplayState extends State<MotionReplay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  MotionRecipe? _recipe;
  Timer? _resetTimer;
  bool _active = false;
  bool _started = false;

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
    if (widget.playOnMount && widget.trigger != null) {
      _play(initial: true);
    }
  }

  @override
  void didUpdateWidget(covariant MotionReplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trigger != widget.trigger) {
      _play(initial: false);
    }
  }

  void _play({required bool initial}) {
    final tokens = context.tokens;
    final recipe = tokens.motion.recipeFor(widget.event);
    final settings = readMotionSettings(context);
    final duration = scaleMotionDuration(
      recipe.duration,
      reduceMotion: settings.reduceMotion,
      rate: settings.rate,
    );
    _resetTimer?.cancel();
    _recipe = recipe;
    if (recipe.effect == MotionEffectKind.none || duration == Duration.zero) {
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
    final event = widget.event;
    _controller.forward().whenComplete(() {
      if (!mounted) return;
      if (event.isExit) {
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
    final recipe = _recipe;
    if (!_active || recipe == null) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final raw = widget.event.isExit
            ? 1 - _controller.value
            : _controller.value;
        return buildMotionEffect(recipe, recipe.progress(raw), child!);
      },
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
