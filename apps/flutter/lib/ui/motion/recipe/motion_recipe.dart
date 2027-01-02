import 'package:material_ui/material_ui.dart';

import '../effects/motion_effect.dart';
import '../effects/motion_effect_kind.dart';
import '../model/motion_binding.dart';
import '../model/motion_curve.dart';
import '../model/motion_program.dart';
import '../model/motion_spring.dart';
import '../model/motion_trigger.dart';
import '../model/motion_visual.dart';

export '../model/motion_curve.dart';

/// 单个效果层的渲染配方：模板 + 已解析参数。
class MotionRecipe {
  const MotionRecipe({
    required this.effect,
    required this.tier,
    required this.params,
    required this.duration,
    required this.curve,
    this.steps,
  });

  final MotionEffectKind effect;
  final MotionTier tier;
  final Duration duration;
  final Curve curve;
  final int? steps;
  final Map<String, double> params;

  double param(String key, double fallback) => params[key] ?? fallback;
}

/// 已解析的单个层：时间窗口 + 渲染配方。
class ResolvedMotionLayer {
  const ResolvedMotionLayer({
    required this.recipe,
    required this.start,
    required this.end,
  });

  final MotionRecipe recipe;
  final double start;
  final double end;
}

double applyStrength(
  MotionEffectKind effect,
  String key,
  double value,
  double strength,
) {
  if (strength == 1) return value;
  return switch (effect) {
    MotionEffectKind.slideFade => value * strength,
    MotionEffectKind.scaleFade ||
    MotionEffectKind.press ||
    MotionEffectKind.lift =>
      key == 'scale' ? 1 + (value - 1) * strength : value,
    MotionEffectKind.squish => value * strength,
    MotionEffectKind.sink => value * strength,
    MotionEffectKind.hover || MotionEffectKind.tilt =>
      key == 'scale' ? 1 + (value - 1) * strength : value * strength,
    MotionEffectKind.borderPulse =>
      key == 'thickness' ? 1 + (value - 1) * strength : value * strength,
    MotionEffectKind.fireworks || MotionEffectKind.snow =>
      key == 'count' ? (value * strength).roundToDouble() : value * strength,
    MotionEffectKind.pop ||
    MotionEffectKind.breathe ||
    MotionEffectKind.shimmer ||
    MotionEffectKind.scan => value * strength,
    _ => value,
  };
}

Duration motionProgramBaseDuration(
  MotionProgram program, {
  required MotionTriggerKind trigger,
  Map<String, String> match = const {},
  required Duration fast,
  required Duration base,
}) {
  if (program.durationMs != null) {
    return Duration(milliseconds: program.durationMs!);
  }
  return trigger.usesFastFor(match) ? fast : base;
}

/// 已解析的完整动画程序：包含层配方、时长、曲线、步进与合成逻辑。
class ResolvedMotion {
  const ResolvedMotion({
    required this.program,
    required this.layers,
    required this.baseDuration,
    required this.curve,
    required this.trigger,
    this.binding,
    this.steps,
    this.spring,
  });

  final MotionProgram program;
  final List<ResolvedMotionLayer> layers;
  final Duration baseDuration;
  final Curve curve;
  final MotionTriggerKind trigger;
  final MotionBinding? binding;
  final int? steps;

  /// 非空时运行时优先使用弹簧；[baseDuration] 是弹簧名义落位时长。
  final SpringDescription? spring;

  /// 程序携带的内置视觉素材；空状态场景据此渲染对应动效。
  MotionVisualKind? get visual => program.visual;

  /// 是否有需要用 controller / ticker 驱动的效果层；视觉素材由自身组件播放。
  bool get hasLayerMotion =>
      layers.any((layer) => layer.recipe.effect != MotionEffectKind.none);

  /// 视觉成品也是有效动效，不能因为 layers 为空就当成「无动效」。
  bool get isNone => program.isNone;

  /// 程序的缓动 + 步进进度（0..1），供进度型驱动插值使用。
  double ease(double raw) => _curveSteps(raw.clamp(0.0, 1.0));

  double _curveSteps(double raw) {
    final t = curve.transform(raw.clamp(0.0, 1.0));
    final frames = steps;
    if (frames == null) return t;
    return (t * frames).floor() / frames;
  }

  /// 某一层在原始程序进度下的最终进度（窗口 + 曲线 + 步进）。
  double layerProgress(ResolvedMotionLayer layer, double raw) {
    final clamped = raw.clamp(0.0, 1.0);
    final span = layer.end - layer.start;
    final local = span <= 0
        ? clamped
        : ((clamped - layer.start) / span).clamp(0.0, 1.0);
    return _curveSteps(local);
  }

  /// 弹簧路线进度（Navigator 等由 Flutter 自己推进时间的场景）。
  double springProgress(double raw) {
    final spring = this.spring;
    if (spring == null) return ease(raw);
    return MotionSpringCurve(spring, duration: baseDuration).transform(raw);
  }

  /// 反向播放（退出 / 收起）时的弹簧进度：从终点以自然速度落回起点，
  /// 避免正向曲线的缓尾拖慢退场。
  double springProgressReverse(double raw) {
    final spring = this.spring;
    if (spring == null) return ease(raw);
    return 1 - springProgress(1 - raw);
  }

  /// 按弹簧进度渲染；位移 / 缩放允许 overshoot，透明度与尺寸由效果层夹取。
  Widget buildSpring(double raw, Widget child) {
    if (spring == null) return build(raw, child);
    return _buildProgress(raw, child, allowOvershoot: true);
  }

  /// 把正常路线进度映射成弹簧曲线后渲染，供路由 transitionBuilder 使用。
  Widget buildSpringEased(double raw, Widget child) {
    if (spring == null) return build(raw, child);
    return _buildProgress(springProgress(raw), child, allowOvershoot: true);
  }

  /// 横向共享轴（Shared Axis X）的位移量：进入 / 退出使用覆盖完整窗口的
  /// 水平 `slideFade`（`dx≠0`、`dy=0`）时返回 dx。路由转场据此让被覆盖
  /// 的旧页面反向错位淡出；竖向位移、缩放、淡入淡出等程序返回 null。
  double? get sharedAxisDx {
    for (final layer in layers) {
      final recipe = layer.recipe;
      if (recipe.effect != MotionEffectKind.slideFade) continue;
      if (layer.start > 0.001 || layer.end < 0.999) continue;
      final dx = recipe.param('dx', 0);
      final dy = recipe.param('dy', 0.02);
      if (dx.abs() > 0.0001 && dy.abs() <= 0.0001) return dx;
    }
    return null;
  }

  Widget _buildProgress(
    double raw,
    Widget child, {
    required bool allowOvershoot,
  }) {
    if (isNone) return child;
    var result = child;
    final clamped = allowOvershoot
        ? (raw < 0 ? 0.0 : raw)
        : raw.clamp(0.0, 1.0);
    for (final layer in layers) {
      if (layer.recipe.effect == MotionEffectKind.none) continue;
      final span = layer.end - layer.start;
      final local = span <= 0
          ? clamped
          : ((clamped - layer.start) / span).clamp(0.0, double.infinity);
      result = buildMotionEffect(layer.recipe, local, result);
    }
    return result;
  }

  /// 按原始进度渲染全部层；每层先落到自己的时间窗口再过曲线 / 步进。
  Widget build(double raw, Widget child) {
    if (isNone) return child;
    var result = child;
    for (final layer in layers) {
      if (layer.recipe.effect == MotionEffectKind.none) continue;
      result = buildMotionEffect(
        layer.recipe,
        layerProgress(layer, raw),
        result,
      );
    }
    return result;
  }

  /// 用已经过缓动 / 插值的最终进度渲染（进度型驱动使用）。
  Widget buildEased(double progress, Widget child) {
    if (isNone) return child;
    var result = child;
    final clamped = progress.clamp(0.0, 1.0);
    for (final layer in layers) {
      if (layer.recipe.effect == MotionEffectKind.none) continue;
      final span = layer.end - layer.start;
      final local = span <= 0
          ? clamped
          : ((clamped - layer.start) / span).clamp(0.0, 1.0);
      result = buildMotionEffect(layer.recipe, local, result);
    }
    return result;
  }
}

/// 把（可能叠加的）程序解析成可直接渲染的 [ResolvedMotion]。
ResolvedMotion resolvedMotionFrom({
  required MotionProgram program,
  required Duration fast,
  required Duration base,
  required Curve standard,
  required MotionTriggerKind trigger,
  Map<String, String> match = const <String, String>{},
  MotionBinding? binding,
}) {
  final springKey = program.springKey;
  final spring = motionSpringFor(springKey);
  final duration = springKey == null
      ? motionProgramBaseDuration(
          program,
          trigger: trigger,
          match: match,
          fast: fast,
          base: base,
        )
      : motionSpringDuration(springKey);
  final curve = program.effectiveCurve(standard);
  final layers = <ResolvedMotionLayer>[];
  for (final layer in program.layers) {
    if (layer.effect == MotionEffectKind.none) {
      layers.add(
        ResolvedMotionLayer(
          recipe: MotionRecipe(
            effect: MotionEffectKind.none,
            tier: program.tier,
            params: const <String, double>{},
            duration: duration,
            curve: curve,
            steps: program.steps,
          ),
          start: layer.start,
          end: layer.end,
        ),
      );
      continue;
    }
    final params = <String, double>{
      ...motionTierParams(layer.effect, program.tier),
      ...layer.params,
    };
    clampMotionParams(layer.effect, params);
    if (program.strength != 1) {
      final keys = params.keys.toList(growable: false);
      for (final key in keys) {
        params[key] = applyStrength(
          layer.effect,
          key,
          params[key]!,
          program.strength,
        );
      }
      clampMotionParams(layer.effect, params);
    }
    layers.add(
      ResolvedMotionLayer(
        recipe: MotionRecipe(
          effect: layer.effect,
          tier: program.tier,
          params: Map.unmodifiable(params),
          duration: duration,
          curve: curve,
          steps: program.steps,
        ),
        start: layer.start,
        end: layer.end,
      ),
    );
  }
  return ResolvedMotion(
    program: program,
    layers: List.unmodifiable(layers),
    baseDuration: duration,
    curve: curve,
    trigger: trigger,
    binding: binding,
    steps: program.steps,
    spring: spring,
  );
}

String motionProgramLayerSummary(ResolvedMotion motion) {
  final visual = motion.program.visual;
  final layers = motion.layers
      .where((layer) => layer.recipe.effect != MotionEffectKind.none)
      .map((layer) => layer.recipe.effect.label)
      .join(' + ');
  if (visual == null) return layers.isEmpty ? '无动效' : layers;
  return layers.isEmpty ? visual.label : '${visual.label} + $layers';
}

String motionProgramSummary(ResolvedMotion motion, {String? name}) {
  final durationMs = motion.baseDuration.inMilliseconds;
  final parts = <String>[
    if (name != null && name.trim().isNotEmpty) name.trim(),
    motionProgramLayerSummary(motion),
    motion.program.tier.label,
    _strengthText(motion.program.strength),
    '$durationMs ms',
    motionCurveKey(motion.curve),
    if (motion.steps != null) '${motion.steps} 帧',
  ];
  return parts.join(' · ');
}

String _strengthText(double value) {
  if (value == value.roundToDouble()) return '${value.round()}×';
  return '${value.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')}×';
}

/// 程序示例 / 解析后的简短短语（用于列表副标题）。
String motionProgramShortLabel(ResolvedMotion? motion) {
  if (motion == null) return '未绑定';
  if (!motion.hasLayerMotion) {
    return motion.program.visual?.label ?? '无动效';
  }
  return '${motionProgramLayerSummary(motion)} · ${motion.baseDuration.inMilliseconds} ms';
}
