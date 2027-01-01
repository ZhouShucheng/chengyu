import 'package:material_ui/material_ui.dart';

import '../effects/motion_effect_kind.dart';
import 'motion_recipe.dart';

/// 整体动画（成品动画）的播放方式 / 适用范围。
enum MotionClipScope {
  control('control', '按钮按下'),
  tapFeedback('tapFeedback', '点击反馈'),
  cardOpen('cardOpen', '卡片打开'),
  drawer('drawer', '侧边栏开关'),
  parsingCard('parsingCard', '解析中卡片');

  const MotionClipScope(this.key, this.label);

  final String key;
  final String label;

  /// 是否持续循环播放（解析中卡片等等待状态）。
  bool get isLoop => this == MotionClipScope.parsingCard;

  static MotionClipScope? parse(String value) {
    final text = value.trim();
    // 旧版本把首页卡片进入叫 enter，按卡片打开读取以保留已保存预设。
    if (text == 'enter') return MotionClipScope.cardOpen;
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

const Set<MotionEffectKind> _clipControlEffects = {
  MotionEffectKind.press,
  MotionEffectKind.squish,
  MotionEffectKind.sink,
};

const Set<MotionEffectKind> _clipEnterEffects = {
  MotionEffectKind.fade,
  MotionEffectKind.slideFade,
  MotionEffectKind.scaleFade,
  MotionEffectKind.sizeFade,
  MotionEffectKind.dissolve,
};

const Set<MotionEffectKind> _clipTapFeedbackEffects = {
  MotionEffectKind.fireworks,
  MotionEffectKind.snow,
  MotionEffectKind.pop,
  MotionEffectKind.none,
};

const Set<MotionEffectKind> _clipLoadingEffects = {
  MotionEffectKind.breathe,
  MotionEffectKind.borderPulse,
  MotionEffectKind.shimmer,
  MotionEffectKind.scan,
};

/// 各播放方式下主体层（页面 / 面板 / 按钮 / 解析中卡片）允许的效果白名单。
const Map<MotionClipScope, Set<MotionEffectKind>> motionClipEffects = {
  MotionClipScope.control: _clipControlEffects,
  MotionClipScope.tapFeedback: _clipTapFeedbackEffects,
  MotionClipScope.cardOpen: _clipEnterEffects,
  MotionClipScope.drawer: _clipEnterEffects,
  MotionClipScope.parsingCard: _clipLoadingEffects,
};

/// 卡片打开动画里可选的卡片按下动作白名单（为空表示沿用默认按下效果）。
const Set<MotionEffectKind> motionClipCardEffects = _clipControlEffects;

/// 整体动画允许使用的最多主体效果层数，避免叠出难以预期的视觉效果。
const int maxMotionClipLayers = 4;

/// 整体动画时长上限（毫秒）；循环成品可以比事件配方更慢。
const int maxMotionClipDurationMs = 6000;

/// 卡片打开动画最多叠加的卡片动作层数。
const int maxMotionClipCardLayers = 2;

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

  static MotionClipLayer? fromJson(
    Object? raw, {
    required Set<MotionEffectKind> allowed,
  }) {
    if (raw is! Map) return null;
    final effectName = raw['effect'];
    if (effectName is! String) return null;
    final effect = MotionEffectKind.parse(effectName);
    if (effect == null || !allowed.contains(effect)) return null;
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
/// - 按钮按下 / 侧边栏开关：由 [layers] 叠加主体效果；
/// - 解析中卡片：由 [layers] 叠加循环效果，播放时持续循环直到卡片移除；
/// - 卡片打开：主体 [layers] 管目标页面进入，[cardLayers] 管卡片自身按下动作；
/// - 侧边栏还额外携带顶部三横线的形态 [menuMorph]。
class MotionClip {
  const MotionClip({
    required this.id,
    required this.name,
    required this.scope,
    required this.layers,
    this.cardLayers = const <MotionClipLayer>[],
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

  /// 卡片打开时卡片自身的按下 / 抬起动作（仅 `cardOpen` 使用，可为空）。
  final List<MotionClipLayer> cardLayers;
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
    List<MotionClipLayer>? cardLayers,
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
    cardLayers: List.unmodifiable(cardLayers ?? this.cardLayers),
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
    if (scope == MotionClipScope.cardOpen && cardLayers.isNotEmpty)
      'cardLayers': [for (final layer in cardLayers) layer.toJson()],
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
      durationMs = rawDuration.round().clamp(0, maxMotionClipDurationMs);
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
    final allowed = motionClipEffects[scope] ?? const <MotionEffectKind>{};
    final layers = <MotionClipLayer>[];
    final seen = <MotionEffectKind>{};
    final rawLayers = raw['layers'];
    if (rawLayers is List) {
      for (final item in rawLayers) {
        if (layers.length >= maxMotionClipLayers) break;
        final layer = MotionClipLayer.fromJson(item, allowed: allowed);
        if (layer == null || !seen.add(layer.effect)) continue;
        layers.add(layer);
      }
    }
    if (layers.isEmpty) return null;
    final cardLayers = <MotionClipLayer>[];
    if (scope == MotionClipScope.cardOpen) {
      final seenCard = <MotionEffectKind>{};
      final rawCardLayers = raw['cardLayers'];
      if (rawCardLayers is List) {
        for (final item in rawCardLayers) {
          if (cardLayers.length >= maxMotionClipCardLayers) break;
          final layer = MotionClipLayer.fromJson(
            item,
            allowed: motionClipCardEffects,
          );
          if (layer == null || !seenCard.add(layer.effect)) continue;
          cardLayers.add(layer);
        }
      }
    }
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
      cardLayers: List.unmodifiable(cardLayers),
      menuMorph: menuMorph,
      tier: tier,
      durationMs: durationMs,
      curveKey: curveKey,
      steps: steps,
      strength: strength,
    );
  }
}

/// 整体动画主体效果列表（按词表顺序）。
List<MotionEffectKind> motionClipEffectsFor(MotionClipScope scope) {
  final allowed = motionClipEffects[scope] ?? const <MotionEffectKind>{};
  return MotionEffectKind.values
      .where(
        (effect) => effect != MotionEffectKind.none && allowed.contains(effect),
      )
      .toList(growable: false);
}

/// 卡片打开动画可选的卡片按下动作（按词表顺序）。
List<MotionEffectKind> motionClipCardEffectsList() {
  return MotionEffectKind.values
      .where(
        (effect) =>
            effect != MotionEffectKind.none &&
            motionClipCardEffects.contains(effect),
      )
      .toList(growable: false);
}
