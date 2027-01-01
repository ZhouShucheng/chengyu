import 'package:material_ui/material_ui.dart';

import '../effects/motion_effect_kind.dart';
import '../events/motion_event.dart';

/// 一条解析完成的动画配方：事件 → 效果 + 参数 + 时长 + 曲线 + 步进帧数。
class MotionRecipe {
  const MotionRecipe({
    required this.event,
    required this.effect,
    required this.tier,
    required this.duration,
    required this.curve,
    this.steps,
    this.params = const <String, double>{},
  });

  final MotionEvent event;
  final MotionEffectKind effect;
  final MotionTier tier;
  final Duration duration;
  final Curve curve;

  /// 离散帧步进：非空时把进度量化到 N 帧（像素主题用）。
  final int? steps;

  final Map<String, double> params;

  double param(String key, double fallback) => params[key] ?? fallback;

  /// 把 0..1 的原始进度映射成最终视觉进度：先过曲线，再按帧步进量化。
  double progress(double raw) {
    final t = curve.transform(raw.clamp(0.0, 1.0));
    final frames = steps;
    if (frames == null) return t;
    return (t * frames).floor() / frames;
  }
}

/// 主题 `motion` 可用的曲线名。
Curve? parseMotionCurve(String name) => switch (name.trim()) {
  'linear' => Curves.linear,
  'ease' => Curves.ease,
  'easeIn' => Curves.easeIn,
  'easeOut' => Curves.easeOut,
  'easeInOut' => Curves.easeInOut,
  'easeInCubic' => Curves.easeInCubic,
  'easeOutCubic' => Curves.easeOutCubic,
  'easeInOutCubic' => Curves.easeInOutCubic,
  'easeOutBack' => Curves.easeOutBack,
  'easeOutQuint' => Curves.easeOutQuint,
  'fastOutSlowIn' => Curves.fastOutSlowIn,
  _ => null,
};

/// 反向映射曲线名，用于把当前配方快照保存为自定义动画预设。
String motionCurveKey(Curve curve) {
  if (curve == Curves.linear) return 'linear';
  if (curve == Curves.ease) return 'ease';
  if (curve == Curves.easeIn) return 'easeIn';
  if (curve == Curves.easeOut) return 'easeOut';
  if (curve == Curves.easeInOut) return 'easeInOut';
  if (curve == Curves.easeInCubic) return 'easeInCubic';
  if (curve == Curves.easeOutCubic) return 'easeOutCubic';
  if (curve == Curves.easeInOutCubic) return 'easeInOutCubic';
  if (curve == Curves.easeOutBack) return 'easeOutBack';
  if (curve == Curves.easeOutQuint) return 'easeOutQuint';
  if (curve == Curves.fastOutSlowIn) return 'fastOutSlowIn';
  return 'easeOutCubic';
}

/// 默认配方（主题没写 `motionEffects` 或某事件缺失时使用）。
MotionRecipe defaultMotionRecipe(
  MotionEvent event, {
  required Duration fast,
  required Duration base,
  required Curve standard,
}) => resolveMotionRecipe(
  event,
  null,
  fast: fast,
  base: base,
  standard: standard,
);

/// 解析单个事件的配方。
///
/// 规则：
/// - 未知效果 / 白名单外的效果 / 非法时长 / 非法帧数被忽略，回落到默认值；
/// - 语义事件写 `"effect": "none"` 直接拒绝，装饰事件允许；
/// - `params` 只接受当前效果白名单里的字段，越界值被夹到安全范围；
/// - 写入 `effect` 后，参数基数按该效果的档位档位重新计算；
/// - 事件自带的 `defaultParams` 优先于档位，主题 `params` 再覆盖它。
MotionRecipe resolveMotionRecipe(
  MotionEvent event,
  Object? raw, {
  required Duration fast,
  required Duration base,
  required Curve standard,
}) {
  var effect = event.defaultEffect;
  var tier = MotionTier.standard;
  int? rawDurationMs;
  var curve = standard;
  int? steps;
  final overrides = <String, double>{...event.defaultParams};

  if (raw is Map) {
    final rawEffect = raw['effect'];
    if (rawEffect is String) {
      final text = rawEffect.trim();
      if (text == 'none') {
        if (event.allowsNone) effect = MotionEffectKind.none;
      } else {
        final parsed = MotionEffectKind.parse(text);
        if (parsed != null &&
            parsed != MotionEffectKind.none &&
            event.allowedEffects.contains(parsed)) {
          effect = parsed;
        }
      }
    }
    // 新字段名是 tier（档位）；旧主题包里的 preset 仍可导入。
    final rawTier = raw['tier'] ?? raw['preset'];
    if (rawTier is String) {
      tier = MotionTier.parse(rawTier) ?? tier;
    }
    final rawDuration = raw['duration'];
    if (rawDuration is num && rawDuration.isFinite) {
      rawDurationMs = rawDuration.round().clamp(0, 2000);
    }
    final rawCurve = raw['curve'];
    if (rawCurve is String) {
      curve = parseMotionCurve(rawCurve) ?? curve;
    }
    final rawSteps = raw['steps'];
    if (rawSteps is num && rawSteps.isFinite) {
      final value = rawSteps.round();
      if (value >= 2 && value <= 24) steps = value;
    }
    final rawParams = raw['params'];
    if (rawParams is Map) {
      final allowed = motionEffectParams[effect] ?? const <String>{};
      rawParams.forEach((key, value) {
        if (value is num && value.isFinite && allowed.contains('$key')) {
          overrides['$key'] = value.toDouble();
        }
      });
    }
  }

  if (effect == MotionEffectKind.none) {
    steps = null;
    overrides.clear();
  }

  // 烟花 / 飘雪是一次性粒子反馈，默认给更完整的观感时长；
  // 其余效果仍跟随事件默认档位时长。
  final defaultDurationMs = switch (effect) {
    MotionEffectKind.fireworks => 700,
    MotionEffectKind.snow => 900,
    _ => (event.usesFast ? fast : base).inMilliseconds,
  };
  final duration = Duration(milliseconds: rawDurationMs ?? defaultDurationMs);

  final params = <String, double>{
    ...motionTierParams(effect, tier),
    ...overrides,
  };
  clampMotionParams(effect, params);

  return MotionRecipe(
    event: event,
    effect: effect,
    tier: tier,
    duration: duration,
    curve: curve,
    steps: steps,
    params: Map.unmodifiable(params),
  );
}
