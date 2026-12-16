import 'package:material_ui/material_ui.dart';

import '../effects/motion_effect_kind.dart';
import 'motion_recipe.dart';

/// 整体动画（成品动画）的适用范围。
enum MotionClipScope {
  control('control', '控件按压'),
  enter('enter', '进入动画'),
  drawer('drawer', '侧边栏开关');

  const MotionClipScope(this.key, this.label);

  final String key;
  final String label;

  static MotionClipScope? parse(String value) {
    final text = value.trim();
    for (final scope in values) {
      if (scope.key == text) return scope;
    }
    return null;
  }
}

/// 侧边栏开关时顶部三横线的形态变化。
enum MotionMenuMorph {
  foldX('foldX', '三线收拢成 X'),
  staggerFold('staggerFold', '三线错峰折叠');

  const MotionMenuMorph(this.key, this.label);

  final String key;
  final String label;

  static MotionMenuMorph? parse(String value) {
    final text = value.trim();
    for (final morph in values) {
      if (morph.key == text) return morph;
    }
    return null;
  }
}

/// 各范围允许拼进整体动画的效果白名单。
const Map<MotionClipScope, Set<MotionEffectKind>> motionClipEffects = {
  MotionClipScope.control: {
    MotionEffectKind.press,
    MotionEffectKind.squish,
    MotionEffectKind.sink,
  },
  MotionClipScope.enter: {
    MotionEffectKind.fade,
    MotionEffectKind.slideFade,
    MotionEffectKind.scaleFade,
    MotionEffectKind.sizeFade,
    MotionEffectKind.dissolve,
  },
  MotionClipScope.drawer: {
    MotionEffectKind.fade,
    MotionEffectKind.slideFade,
    MotionEffectKind.scaleFade,
    MotionEffectKind.sizeFade,
    MotionEffectKind.dissolve,
  },
};

/// 整体动画允许使用的最多效果层数，避免叠出难以预期的视觉效果。
const int maxMotionClipLayers = 4;

/// 整体动画里的一个效果层；参数只允许覆盖该效果白名单内的字段。
class MotionClipLayer {
  const MotionClipLayer({required this.effect, this.params = const {}});

  final MotionEffectKind effect;
  final Map<String, double> params;

  MotionClipLayer copyWith({Map<String, double>? params}) => MotionClipLayer(
    effect: effect,
    params: Map.unmodifiable(params ?? this.params),
  );

  Map<String, dynamic> toJson() => {
    'effect': effect.key,
    if (params.isNotEmpty) 'params': params,
  };

  static MotionClipLayer? fromJson(Object? raw, MotionClipScope scope) {
    if (raw is! Map) return null;
    final effectName = raw['effect'];
    if (effectName is! String) return null;
    final effect = MotionEffectKind.parse(effectName);
    if (effect == null) return null;
    final allowed = motionClipEffects[scope];
    if (allowed == null || !allowed.contains(effect)) return null;
    final params = <String, double>{};
    final rawParams = raw['params'];
    final keys = motionEffectParams[effect] ?? const <String>{};
    if (rawParams is Map) {
      rawParams.forEach((key, value) {
        final name = '$key'.trim();
        if (name.isEmpty || !keys.contains(name)) return;
        if (value is num && value.isFinite) params[name] = value.toDouble();
      });
    }
    return MotionClipLayer(effect: effect, params: Map.unmodifiable(params));
  }
}

/// 一个完整动画成品：用户只选择它，不再逐个配置内部部件。
///
/// 控件按压、页面进入与侧边栏面板由 [layers] 叠加白名单效果；
/// 侧边栏还额外携带顶部三横线的形态 [menuMorph]。
class MotionClip {
  const MotionClip({
    required this.id,
    required this.name,
    required this.scope,
    required this.layers,
    this.menuMorph,
    this.tier = MotionTier.standard,
    this.durationMs,
    this.curveKey,
    this.steps,
    this.strength = 1,
  });

  final String id;
  final String name;
  final MotionClipScope scope;
  final List<MotionClipLayer> layers;
  final MotionMenuMorph? menuMorph;

  /// 所有效果层共用的档位（参数强度基线）。
  final MotionTier tier;

  /// 毫秒；为空时随主题默认时长（控件用 fast，其余用 base）。
  final int? durationMs;

  /// 曲线名；为空时随主题标准曲线。
  final String? curveKey;

  /// 步进帧数；为空表示平滑播放。
  final int? steps;

  /// 参数强度倍率（0.5–1.5），1 表示按档位参数原样播放。
  final double strength;

  String get effectiveCurveKey => curveKey ?? 'easeOutCubic';

  Duration effectiveDuration({
    required Duration controlFallback,
    required Duration baseFallback,
  }) => Duration(
    milliseconds:
        durationMs ??
        (scope == MotionClipScope.control
            ? controlFallback.inMilliseconds
            : baseFallback.inMilliseconds),
  );

  Curve effectiveCurve(Curve standard) =>
      curveKey == null ? standard : parseMotionCurve(curveKey!) ?? standard;

  MotionClip copyWith({
    String? id,
    String? name,
    MotionClipScope? scope,
    List<MotionClipLayer>? layers,
    MotionMenuMorph? menuMorph,
    MotionTier? tier,
    int? durationMs,
    String? curveKey,
    int? steps,
    double? strength,
    bool clearDuration = false,
    bool clearCurve = false,
    bool clearSteps = false,
    bool clearMenuMorph = false,
  }) => MotionClip(
    id: id ?? this.id,
    name: name ?? this.name,
    scope: scope ?? this.scope,
    layers: List.unmodifiable(layers ?? this.layers),
    menuMorph: clearMenuMorph ? null : (menuMorph ?? this.menuMorph),
    tier: tier ?? this.tier,
    durationMs: clearDuration ? null : (durationMs ?? this.durationMs),
    curveKey: clearCurve ? null : (curveKey ?? this.curveKey),
    steps: clearSteps ? null : (steps ?? this.steps),
    strength: strength ?? this.strength,
  );

  /// 把内置 / 当前主题里的动画复制成可编辑成品时，补齐当前生效的时长与曲线。
  MotionClip materialize({
    required Duration controlFallback,
    required Duration baseFallback,
    required Curve standard,
  }) => copyWith(
    durationMs: effectiveDuration(
      controlFallback: controlFallback,
      baseFallback: baseFallback,
    ).inMilliseconds,
    curveKey: curveKey ?? motionCurveKey(standard),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'scope': scope.key,
    'tier': tier.key,
    'duration': durationMs,
    'curve': effectiveCurveKey,
    if (steps != null) 'steps': steps,
    'strength': strength,
    if (scope == MotionClipScope.drawer)
      'menuMorph': (menuMorph ?? MotionMenuMorph.foldX).key,
    'layers': [for (final layer in layers) layer.toJson()],
  };

  static MotionClip? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}'.trim();
    final name = '${raw['name'] ?? ''}'.trim();
    if (id.isEmpty || name.isEmpty) return null;
    final scope = MotionClipScope.parse('${raw['scope'] ?? ''}');
    if (scope == null) return null;
    final tier =
        MotionTier.parse('${raw['tier'] ?? raw['preset'] ?? ''}') ??
        MotionTier.standard;
    final rawDuration = raw['duration'];
    int? durationMs;
    if (rawDuration is num && rawDuration.isFinite) {
      durationMs = rawDuration.round().clamp(0, 2000);
    }
    final rawCurve = raw['curve'];
    String? curveKey;
    if (rawCurve is String && parseMotionCurve(rawCurve) != null) {
      curveKey = rawCurve.trim();
    }
    final rawSteps = raw['steps'];
    int? steps;
    if (rawSteps is num && rawSteps.isFinite) {
      final value = rawSteps.round();
      if (value >= 2 && value <= 24) steps = value;
    }
    final rawStrength = raw['strength'];
    final strength = rawStrength is num && rawStrength.isFinite
        ? rawStrength.toDouble().clamp(0.5, 1.5)
        : 1.0;
    final layers = <MotionClipLayer>[];
    final seen = <MotionEffectKind>{};
    final rawLayers = raw['layers'];
    if (rawLayers is List) {
      for (final item in rawLayers) {
        if (layers.length >= maxMotionClipLayers) break;
        final layer = MotionClipLayer.fromJson(item, scope);
        if (layer == null || !seen.add(layer.effect)) continue;
        layers.add(layer);
      }
    }
    if (layers.isEmpty) return null;
    MotionMenuMorph? menuMorph;
    if (scope == MotionClipScope.drawer) {
      menuMorph =
          MotionMenuMorph.parse('${raw['menuMorph'] ?? ''}') ??
          MotionMenuMorph.foldX;
    }
    return MotionClip(
      id: id,
      name: name,
      scope: scope,
      layers: List.unmodifiable(layers),
      menuMorph: menuMorph,
      tier: tier,
      durationMs: durationMs,
      curveKey: curveKey,
      steps: steps,
      strength: strength,
    );
  }
}

/// 整体动画可用的效果列表（按词表顺序）。
List<MotionEffectKind> motionClipEffectsFor(MotionClipScope scope) {
  final allowed = motionClipEffects[scope] ?? const <MotionEffectKind>{};
  return MotionEffectKind.values
      .where(
        (effect) => effect != MotionEffectKind.none && allowed.contains(effect),
      )
      .toList(growable: false);
}
