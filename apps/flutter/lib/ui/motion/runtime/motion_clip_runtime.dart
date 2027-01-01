import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../effects/motion_effect.dart';
import '../effects/motion_effect_kind.dart';
import '../events/motion_event.dart';
import '../preset/motion_preset.dart';
import '../recipe/built_in_motion_clips.dart';
import '../recipe/motion_clip.dart';
import '../recipe/motion_clip_targets.dart';
import '../recipe/motion_recipe.dart';
import 'motion_scope.dart';

const String _legacyClipPrefix = 'legacy:';

/// 是否是从传统事件配方即时合成的回落动画（不是可编辑成品）。
bool isSyntheticMotionClip(MotionClip clip) =>
    clip.id.startsWith(_legacyClipPrefix);

/// 整体动画在当前主题里的默认回退时长 / 曲线。
Duration motionClipBaseDuration(MotionClip clip, AppMotion base) =>
    clip.effectiveDuration(controlFallback: base.fast, baseFallback: base.base);

Curve motionClipBaseCurve(MotionClip clip, AppMotion base) =>
    clip.effectiveCurve(base.standard);

/// 按当前作用域把整体动画时长换算成实际播放时长（减少动画归零、预览倍速）。
Duration motionClipDurationFor(BuildContext context, MotionClip clip) {
  final base = context.tokens.motion;
  final settings = readMotionSettings(context);
  return scaleMotionDuration(
    motionClipBaseDuration(clip, base),
    reduceMotion: settings.reduceMotion,
    rate: settings.rate,
  );
}

/// 把强度的倍率作用在参数上（1 为档位默认值）。
double _applyStrength(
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

/// 把整体动画的某一层解析成可渲染配方。
MotionRecipe motionClipLayerRecipe(
  MotionClip clip,
  MotionClipLayer layer,
  AppMotion base, {
  MotionEvent? event,
}) {
  final params = <String, double>{
    ...motionTierParams(layer.effect, clip.tier),
    ...layer.params,
  };
  clampMotionParams(layer.effect, params);
  if (clip.strength != 1) {
    final keys = params.keys.toList(growable: false);
    for (final key in keys) {
      params[key] = _applyStrength(
        layer.effect,
        key,
        params[key]!,
        clip.strength,
      );
    }
    clampMotionParams(layer.effect, params);
  }
  final fallbackEvent = switch (clip.scope) {
    MotionClipScope.control => MotionEvent.buttonPress,
    MotionClipScope.tapFeedback => MotionEvent.screenTap,
    MotionClipScope.cardOpen => MotionEvent.homeCardOpen,
    MotionClipScope.drawer => MotionEvent.drawerOpen,
    MotionClipScope.parsingCard => MotionEvent.contentSwap,
  };
  return MotionRecipe(
    event: event ?? fallbackEvent,
    effect: layer.effect,
    tier: clip.tier,
    duration: motionClipBaseDuration(clip, base),
    curve: motionClipBaseCurve(clip, base),
    steps: clip.steps,
    params: Map.unmodifiable(params),
  );
}

/// 整体动画的缓动 / 步进进度（0–1），供遮罩、菜单变形等协同元素共用。
double motionClipProgress(MotionClip clip, AppMotion base, double raw) {
  final recipe = MotionRecipe(
    event: switch (clip.scope) {
      MotionClipScope.control => MotionEvent.buttonPress,
      MotionClipScope.tapFeedback => MotionEvent.screenTap,
      MotionClipScope.cardOpen => MotionEvent.homeCardOpen,
      MotionClipScope.drawer => MotionEvent.drawerOpen,
      MotionClipScope.parsingCard => MotionEvent.contentSwap,
    },
    effect: clip.layers.first.effect,
    tier: clip.tier,
    duration: motionClipBaseDuration(clip, base),
    curve: motionClipBaseCurve(clip, base),
    steps: clip.steps,
    params: const <String, double>{},
  );
  return recipe.progress(raw);
}

/// 按整体动画的进度渲染指定的效果层集合；层按顺序嵌套叠加。
Widget buildMotionClipLayersEffect(
  MotionClip clip,
  List<MotionClipLayer> layers,
  AppMotion base,
  double raw,
  Widget child,
) {
  var result = child;
  for (final layer in layers) {
    final recipe = motionClipLayerRecipe(clip, layer, base);
    result = buildMotionEffect(recipe, recipe.progress(raw), result);
  }
  return result;
}

/// 按整体动画的进度渲染全部主体效果层；层按顺序嵌套叠加。
Widget buildMotionClipEffect(
  MotionClip clip,
  AppMotion base,
  double raw,
  Widget child,
) => buildMotionClipLayersEffect(clip, clip.layers, base, raw, child);

/// 当前状态里可用的自定义成品 + 主题成品 + 内置成品（按 id 去重，前者优先）。
List<MotionClip> availableMotionClips({
  required AppMotion base,
  required List<MotionClip> customClips,
}) {
  final result = <MotionClip>[];
  final seen = <String>{};
  for (final clip in [...customClips, ...base.clips, ...builtinMotionClips]) {
    if (seen.add(clip.id)) result.add(clip);
  }
  return result;
}

/// 把事件配方即时封装成整体动画，兼容旧预设 / 主题里只写了事件效果的情况。
MotionClip syntheticClipFromRecipe(
  MotionOperation operation,
  MotionRecipe recipe,
) {
  // 只保留相对当前档位默认值发生变化的参数，方便复制后改档位时仍能生效。
  final tierDefaults = motionTierParams(recipe.effect, recipe.tier);
  final overrides = <String, double>{};
  recipe.params.forEach((key, value) {
    final fallback = tierDefaults[key];
    if (fallback == null || (fallback - value).abs() > 0.0001) {
      overrides[key] = value;
    }
  });
  return MotionClip(
    id: '$_legacyClipPrefix${operation.key}',
    name: '当前事件配方',
    scope: operation.scope,
    tier: recipe.tier,
    durationMs: recipe.duration.inMilliseconds,
    curveKey: motionCurveKey(recipe.curve),
    steps: recipe.steps,
    strength: 1,
    menuMorph: operation.scope == MotionClipScope.drawer
        ? MotionMenuMorph.foldX
        : null,
    layers: [
      MotionClipLayer(
        effect: recipe.effect,
        params: Map.unmodifiable(overrides),
      ),
    ],
  );
}

MotionClip? _findClip(
  String id, {
  required AppMotion base,
  MotionPreset? preset,
}) {
  if (preset != null) {
    for (final clip in preset.clips) {
      if (clip.id == id) return clip;
    }
  }
  for (final clip in base.clips) {
    if (clip.id == id) return clip;
  }
  return builtinMotionClipById(id);
}

/// 当前作用域下某个操作显式选择的成品动画；未选择时回落 null。
MotionClip? explicitOperationClip(
  BuildContext context,
  MotionOperation operation, {
  List<MotionClip>? customClips,
  Map<String, String>? assignments,
}) {
  final base = context.tokens.motion;
  final preset = MotionScope.maybeOf(context)?.preset;
  final clipId = assignments != null
      ? assignments[operation.key]
      : (preset?.assignments[operation.key] ?? base.assignments[operation.key]);
  if (clipId == null) return null;
  final clip =
      _findClip(clipId, base: base, preset: preset) ??
      (customClips == null
          ? null
          : [
              ...customClips,
              ...base.clips,
              ...builtinMotionClips,
            ].where((item) => item.id == clipId).firstOrNull);
  if (clip == null || clip.scope != operation.scope) return null;
  return clip;
}

bool _sameParams(Map<String, double> a, Map<String, double> b) {
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    final other = b[entry.key];
    if (other == null || (other - entry.value).abs() > 0.0001) return false;
  }
  return true;
}

MotionClip? _matchingBuiltinClip(
  MotionOperation operation,
  MotionRecipe recipe,
  AppMotion base,
) {
  for (final clip in builtinMotionClips) {
    if (clip.scope != operation.scope || clip.layers.length != 1) continue;
    if (clip.scope == MotionClipScope.drawer &&
        (clip.menuMorph ?? MotionMenuMorph.foldX) != MotionMenuMorph.foldX) {
      continue;
    }
    final layerRecipe = motionClipLayerRecipe(
      clip,
      clip.layers.first,
      base,
      event: operation.event,
    );
    if (layerRecipe.effect != recipe.effect ||
        layerRecipe.tier != recipe.tier) {
      continue;
    }
    if (_sameParams(layerRecipe.params, recipe.params)) {
      // 保留预设自己快照的时长 / 曲线，不让主题默认节奏覆盖预设。
      return clip.copyWith(
        durationMs: recipe.duration.inMilliseconds,
        curveKey: motionCurveKey(recipe.curve),
        steps: recipe.steps,
      );
    }
  }
  return null;
}

/// 用显式配置（草稿 / 只读预设）解析操作当前生效的整体动画。
MotionClip effectiveOperationClipFromConfig(
  AppMotion base,
  MotionPreset? sourcePreset,
  MotionOperation operation, {
  required List<MotionClip> customClips,
  required Map<String, String> assignments,
}) {
  if (operation.scope == MotionClipScope.parsingCard ||
      operation.scope == MotionClipScope.tapFeedback) {
    // 解析中卡片与点击反馈都有独立的内置默认成品；未显式选择时
    // 不回落通用事件动画，避免被全局事件覆盖（特殊位置优先级高于事件）。
    final clipId = assignments[operation.key] ?? operation.defaultClipId;
    for (final clip in [...customClips, ...base.clips, ...builtinMotionClips]) {
      if (clip.id == clipId && clip.scope == operation.scope) return clip;
    }
    return builtinMotionClipById(operation.defaultClipId)!;
  }
  final clipId = assignments[operation.key];
  if (clipId != null) {
    for (final clip in [...customClips, ...base.clips, ...builtinMotionClips]) {
      if (clip.id == clipId && clip.scope == operation.scope) return clip;
    }
  }
  final recipe = sourcePreset == null
      ? base.recipeFor(operation.event)
      : sourcePreset.recipeFor(operation.event, base);
  final matched = _matchingBuiltinClip(operation, recipe, base);
  if (matched != null) return matched;
  return syntheticClipFromRecipe(operation, recipe);
}

/// 当前生效的操作动画：显式成品优先，其次由事件配方回落合成。
MotionClip effectiveOperationClip(
  BuildContext context,
  MotionOperation operation, {
  List<MotionClip>? customClips,
  Map<String, String>? assignments,
}) {
  if (operation.scope == MotionClipScope.parsingCard ||
      operation.scope == MotionClipScope.tapFeedback) {
    final explicit = explicitOperationClip(
      context,
      operation,
      customClips: customClips,
      assignments: assignments,
    );
    if (explicit != null) return explicit;
    return builtinMotionClipById(operation.defaultClipId)!;
  }
  final base = context.tokens.motion;
  final preset = MotionScope.maybeOf(context)?.preset;
  if (customClips != null) {
    final clipId = assignments?[operation.key];
    if (clipId != null) {
      for (final clip in [
        ...customClips,
        ...base.clips,
        ...builtinMotionClips,
      ]) {
        if (clip.id == clipId && clip.scope == operation.scope) return clip;
      }
    }
  } else {
    final explicit = explicitOperationClip(context, operation);
    if (explicit != null) return explicit;
  }
  final recipe = customClips != null
      ? base.recipeFor(operation.event)
      : (preset == null
            ? base.recipeFor(operation.event)
            : preset.recipeFor(operation.event, base));
  final matched = _matchingBuiltinClip(operation, recipe, base);
  if (matched != null) return matched;
  return syntheticClipFromRecipe(operation, recipe);
}

/// 某张首页卡片生效的完整打开动画：卡片专属覆盖优先，否则跟随默认操作。
MotionClip effectiveCardOpenClip(BuildContext context, {String? tileId}) {
  final base = context.tokens.motion;
  final preset = MotionScope.maybeOf(context)?.preset;
  if (tileId != null) {
    final key = 'homeCardOpen.$tileId';
    final clipId = preset?.assignments[key] ?? base.assignments[key];
    if (clipId != null) {
      final clip = _findClip(clipId, base: base, preset: preset);
      if (clip != null && clip.scope == MotionClipScope.cardOpen) return clip;
    }
  }
  return effectiveOperationClip(context, MotionOperation.homeCardOpen);
}

/// 用显式配置解析某张首页卡片生效的完整打开动画。
MotionClip effectiveCardOpenClipFromConfig(
  AppMotion base,
  MotionPreset? sourcePreset, {
  required List<MotionClip> customClips,
  required Map<String, String> assignments,
  String? tileId,
}) {
  if (tileId != null) {
    final clipId = assignments['homeCardOpen.$tileId'];
    if (clipId != null) {
      for (final clip in [
        ...customClips,
        ...base.clips,
        ...builtinMotionClips,
      ]) {
        if (clip.id == clipId && clip.scope == MotionClipScope.cardOpen) {
          return clip;
        }
      }
    }
  }
  return effectiveOperationClipFromConfig(
    base,
    sourcePreset,
    MotionOperation.homeCardOpen,
    customClips: customClips,
    assignments: assignments,
  );
}

/// 把卡片打开动画里的卡片动作部分拆成按压驱动用的控制动画；
/// 没配置卡片动作时返回 null，沿用默认按钮按下配方。
MotionClip? cardPressClipFor(MotionClip clip) {
  if (clip.scope != MotionClipScope.cardOpen || clip.cardLayers.isEmpty) {
    return null;
  }
  return MotionClip(
    id: '${clip.id}#card',
    name: clip.name,
    scope: MotionClipScope.control,
    layers: List.unmodifiable(clip.cardLayers),
    tier: clip.tier,
    durationMs: clip.durationMs,
    curveKey: clip.curveKey,
    steps: clip.steps,
    strength: clip.strength,
  );
}

/// 当前作用域下某个控件绑定到的整体按压动画；没有绑定返回 null。
MotionClip? bindingClipFor(
  BuildContext context,
  String? motionId, {
  List<MotionClip>? customClips,
  Map<String, String>? bindings,
}) {
  final base = context.tokens.motion;
  final preset = MotionScope.maybeOf(context)?.preset;
  final ids = <String>[
    if (motionId != null && motionId.isNotEmpty) motionId,
    anyButtonMotionAnchorId,
  ];
  for (final id in ids) {
    final clipId = bindings != null
        ? bindings[id]
        : (preset?.bindings[id] ?? base.bindings[id]);
    if (clipId == null) continue;
    final clip =
        _findClip(clipId, base: base, preset: preset) ??
        (customClips == null
            ? null
            : [
                ...customClips,
                ...base.clips,
                ...builtinMotionClips,
              ].where((item) => item.id == clipId).firstOrNull);
    if (clip != null && clip.scope == MotionClipScope.control) return clip;
  }
  return null;
}

String _strengthLabel(double value) {
  if (value == value.roundToDouble()) return '${value.round()}×';
  return '${value.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')}×';
}

String motionClipSummary(MotionClip clip, AppMotion base) {
  final effects = clip.layers.map((layer) => layer.effect.label).join(' + ');
  final cardEffects = clip.cardLayers
      .map((layer) => layer.effect.label)
      .join(' + ');
  final duration = motionClipBaseDuration(clip, base).inMilliseconds;
  return [
    clip.name,
    clip.scope.label,
    effects,
    if (cardEffects.isNotEmpty) '卡片 $cardEffects',
    if (clip.scope == MotionClipScope.drawer && clip.menuMorph != null)
      clip.menuMorph!.label,
    if (clip.scope.isLoop) '循环',
    clip.tier.label,
    _strengthLabel(clip.strength),
    '$duration ms',
    motionCurveKey(motionClipBaseCurve(clip, base)),
  ].join(' · ');
}
