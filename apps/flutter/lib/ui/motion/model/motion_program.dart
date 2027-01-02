import 'package:material_ui/material_ui.dart';

import '../effects/motion_effect_kind.dart';
import 'motion_curve.dart';
import 'motion_spring.dart';
import 'motion_trigger.dart';
import 'motion_visual.dart';

/// 侧边栏菜单按钮顶部三横线的形态变化。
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

/// 动画程序里的一个模板层：效果模板 + 覆盖参数 + 归一化时间窗口。
class MotionLayer {
  const MotionLayer({
    required this.effect,
    this.params = const <String, double>{},
    this.start = 0,
    this.end = 1,
  });

  final MotionEffectKind effect;
  final Map<String, double> params;

  /// 归一化开始 / 结束位置（0..1）；默认整段。
  final double start;
  final double end;

  MotionLayer copyWith({
    Map<String, double>? params,
    double? start,
    double? end,
  }) => MotionLayer(
    effect: effect,
    params: Map.unmodifiable(params ?? this.params),
    start: start ?? this.start,
    end: end ?? this.end,
  );

  Map<String, dynamic> toJson() => {
    'effect': effect.key,
    if (params.isNotEmpty) 'params': params,
    if (start != 0) 'start': start,
    if (end != 1) 'end': end,
  };

  static MotionLayer? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = raw['effect'];
    if (name is! String) return null;
    final effect = MotionEffectKind.parse(name);
    if (effect == null) return null;
    final params = <String, double>{};
    final keys = motionEffectParams[effect] ?? const <String>{};
    final rawParams = raw['params'];
    if (rawParams is Map) {
      rawParams.forEach((key, value) {
        final paramKey = '$key'.trim();
        if (!keys.contains(paramKey)) return;
        if (value is num && value.isFinite) {
          params[paramKey] = value.toDouble();
        }
      });
    }
    var start = 0.0;
    var end = 1.0;
    final rawStart = raw['start'];
    if (rawStart is num && rawStart.isFinite) {
      start = rawStart.toDouble().clamp(0.0, 0.95);
    }
    final rawEnd = raw['end'];
    if (rawEnd is num && rawEnd.isFinite) {
      end = rawEnd.toDouble().clamp(0.05, 1.0);
    }
    if (end <= start) {
      start = 0;
      end = 1;
    }
    return MotionLayer(
      effect: effect,
      params: Map.unmodifiable(params),
      start: start,
      end: end,
    );
  }
}

/// 可复用的完整动画成品：多个效果层 + 档位 + 强度 + 时长 + 曲线 + 步进。
///
/// 程序与驱动无关：同一份程序既可用于一次性播放，也可用于状态、手势或循环；
/// 触发器 / 驱动只决定进度怎样喂给程序。主题包与预设只能引用白名单模板。
const int maxMotionProgramLayers = 6;
const int maxMotionProgramDurationMs = 6000;
const int maxMotionProgramSteps = 24;

class MotionProgram {
  const MotionProgram({
    required this.id,
    required this.name,
    required this.layers,
    this.tier = MotionTier.standard,
    this.durationMs,
    this.curveKey,
    this.springKey,
    this.steps,
    this.strength = 1,
    this.menuMorph,
    this.visual,
  });

  final String id;
  final String name;
  final List<MotionLayer> layers;
  final MotionTier tier;

  /// 毫秒；为空时按触发器节奏回落主题 fast / base。
  final int? durationMs;
  final String? curveKey;

  /// Material 3 Expressive 弹簧 token 名；非空时运行时优先使用弹簧。
  final String? springKey;

  /// 解析后的弹簧；非法 / 未配置时为 null。
  SpringDescription? get spring => motionSpringFor(springKey);

  /// 离散帧步进（像素主题用）；为空表示平滑。
  final int? steps;

  /// 参数强度倍率（0.5–1.5）。
  final double strength;

  /// 侧边栏成品的菜单形态；仅侧边栏程序使用。
  final MotionMenuMorph? menuMorph;

  /// 空状态视觉成品引用的内置素材；只影响视觉呈现，不引入外部资源。
  final MotionVisualKind? visual;

  /// 是否有需要按效果层播放的动效；仅视觉素材或纯 none 层时为 false。
  bool get hasLayerMotion =>
      layers.any((layer) => layer.effect != MotionEffectKind.none);

  /// 视觉成品也是有效动效，不能因为 layers 为空就当成「无动效」。
  bool get isNone => visual == null && !hasLayerMotion;

  String get effectiveCurveKey => curveKey ?? 'easeOutCubic';

  Curve effectiveCurve(Curve standard) =>
      curveKey == null ? standard : parseMotionCurve(curveKey!) ?? standard;

  MotionProgram copyWith({
    String? id,
    String? name,
    List<MotionLayer>? layers,
    MotionTier? tier,
    int? durationMs,
    String? curveKey,
    String? springKey,
    int? steps,
    double? strength,
    MotionMenuMorph? menuMorph,
    MotionVisualKind? visual,
    bool clearDuration = false,
    bool clearCurve = false,
    bool clearSpring = false,
    bool clearSteps = false,
    bool clearMenuMorph = false,
    bool clearVisual = false,
  }) => MotionProgram(
    id: id ?? this.id,
    name: name ?? this.name,
    layers: List.unmodifiable(layers ?? this.layers),
    tier: tier ?? this.tier,
    durationMs: clearDuration ? null : (durationMs ?? this.durationMs),
    curveKey: clearCurve ? null : (curveKey ?? this.curveKey),
    springKey: clearSpring ? null : (springKey ?? this.springKey),
    steps: clearSteps ? null : (steps ?? this.steps),
    strength: strength ?? this.strength,
    menuMorph: clearMenuMorph ? null : (menuMorph ?? this.menuMorph),
    visual: clearVisual ? null : (visual ?? this.visual),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'tier': tier.key,
    if (durationMs != null) 'duration': durationMs,
    if (curveKey != null) 'curve': curveKey,
    if (springKey != null) 'spring': springKey,
    if (steps != null) 'steps': steps,
    if (strength != 1) 'strength': strength,
    if (menuMorph != null) 'menuMorph': menuMorph!.key,
    if (visual != null) 'visual': visual!.key,
    'layers': [for (final layer in layers) layer.toJson()],
  };

  static MotionProgram? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}'.trim();
    final name = '${raw['name'] ?? ''}'.trim();
    if (id.isEmpty || name.isEmpty) return null;
    final layers = <MotionLayer>[];
    final rawLayers = raw['layers'];
    if (rawLayers is List) {
      for (final item in rawLayers) {
        final layer = MotionLayer.fromJson(item);
        if (layer == null) continue;
        layers.add(layer);
        if (layers.length >= maxMotionProgramLayers) break;
      }
    }
    if (rawLayers is! List || (rawLayers.isNotEmpty && layers.isEmpty)) {
      return null;
    }
    MotionTier tier = MotionTier.standard;
    final rawTier = raw['tier'];
    if (rawTier is String) tier = MotionTier.parse(rawTier) ?? tier;
    int? durationMs;
    final rawDuration = raw['duration'];
    if (rawDuration is num && rawDuration.isFinite) {
      durationMs = rawDuration.round().clamp(0, maxMotionProgramDurationMs);
    }
    String? curveKey;
    final rawCurve = raw['curve'];
    if (rawCurve is String && parseMotionCurve(rawCurve) != null) {
      curveKey = rawCurve.trim();
    }
    String? springKey;
    final rawSpring = raw['spring'];
    if (rawSpring is String && motionSpringFor(rawSpring) != null) {
      springKey = rawSpring.trim();
    }
    int? steps;
    final rawSteps = raw['steps'];
    if (rawSteps is num && rawSteps.isFinite) {
      final value = rawSteps.round();
      if (value >= 2 && value <= maxMotionProgramSteps) steps = value;
    }
    var strength = 1.0;
    final rawStrength = raw['strength'];
    if (rawStrength is num && rawStrength.isFinite) {
      strength = rawStrength.toDouble().clamp(0.5, 1.5);
    }
    MotionMenuMorph? menuMorph;
    final rawMorph = raw['menuMorph'];
    if (rawMorph is String) menuMorph = MotionMenuMorph.parse(rawMorph);
    MotionVisualKind? visual;
    final rawVisual = raw['visual'];
    if (rawVisual is String) visual = MotionVisualKind.parse(rawVisual);
    return MotionProgram(
      id: id,
      name: name,
      layers: List.unmodifiable(layers),
      tier: tier,
      durationMs: durationMs,
      curveKey: curveKey,
      springKey: springKey,
      steps: steps,
      strength: strength,
      menuMorph: menuMorph,
      visual: visual,
    );
  }
}

/// 判断一个程序是否可用于某个触发器（所有非 none 层都支持该驱动）。
bool motionProgramCompatibleWithTrigger(
  MotionProgram program,
  MotionTriggerKind trigger,
) {
  if (program.visual != null && trigger != MotionTriggerKind.emptyReveal) {
    return false;
  }
  if (!program.hasLayerMotion) return true;
  return program.layers.every(
    (layer) =>
        layer.effect == MotionEffectKind.none ||
        motionTemplateAllowedForTrigger(layer.effect, trigger),
  );
}
