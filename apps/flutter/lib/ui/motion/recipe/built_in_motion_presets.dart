import '../effects/motion_effect_kind.dart';
import '../model/built_in_motion_profile.dart';
import '../model/motion_binding.dart';
import '../model/motion_program.dart';
import '../model/motion_profile.dart';
import '../model/motion_target.dart';
import '../preset/motion_preset.dart';

/// 通用内置动画预设：内置在 App 中，不落盘、不能编辑 / 删除。
const List<String> builtInMotionPresetNames = ['轻简', '灵动'];

const Map<String, Map<String, Object?>> _briefOverrides = {
  'route.enter': {
    'effect': 'slideFade',
    'tier': 'soft',
    'params': {'dx': 0.0, 'dy': 0.04},
  },
  'route.exit': {
    'effect': 'slideFade',
    'tier': 'soft',
    'params': {'dx': 0.0, 'dy': 0.04},
  },
  'surface.open.dialog': {'effect': 'scaleFade', 'tier': 'soft'},
  'surface.close.dialog': {'effect': 'scaleFade', 'tier': 'soft'},
  'surface.open.popover': {'effect': 'scaleFade', 'tier': 'soft'},
  'surface.close.popover': {'effect': 'scaleFade', 'tier': 'soft'},
  'surface.open.sheet': {'effect': 'slideFade', 'tier': 'soft'},
  'surface.close.sheet': {'effect': 'slideFade', 'tier': 'soft'},
  'surface.open.toast': {
    'effect': 'slideFade',
    'tier': 'soft',
    'params': {'dx': 0.0, 'dy': 0.06},
  },
  'item.add': {'effect': 'sizeFade'},
  'item.remove': {'effect': 'sizeFade'},
  'content.swap': {'effect': 'fade'},
  'action.success': {'effect': 'fade'},
  'action.fail': {'effect': 'shake', 'tier': 'soft'},
  'theme.change': {'effect': 'fade'},
  'progress.change': {'effect': 'fill'},
  'press': {'effect': 'press', 'tier': 'soft'},
  'tap': {'effect': 'snow', 'tier': 'soft'},
  'ambient': {'effect': 'none'},
  'reorder.lift': {'effect': 'lift', 'tier': 'soft'},
  'selection.change': {'effect': 'fade'},
  'asset.reveal': {'effect': 'fade'},
  'reorder.settle': {'effect': 'fade'},
};

const Map<String, Map<String, Object?>> _livelyOverrides = {
  'route.enter': {'effect': 'slideFade', 'tier': 'strong'},
  'route.exit': {'effect': 'slideFade', 'tier': 'strong'},
  'surface.open.dialog': {'effect': 'scaleFade', 'tier': 'default'},
  'surface.close.dialog': {'effect': 'scaleFade', 'tier': 'default'},
  'surface.open.popover': {'effect': 'scaleFade', 'tier': 'default'},
  'surface.close.popover': {'effect': 'scaleFade', 'tier': 'default'},
  'surface.open.sheet': {'effect': 'slideFade', 'tier': 'default'},
  'surface.close.sheet': {'effect': 'slideFade', 'tier': 'default'},
  'surface.open.toast': {'effect': 'slideFade', 'tier': 'default'},
  'item.add': {'effect': 'scaleFade', 'tier': 'default'},
  'item.remove': {'effect': 'dissolve', 'tier': 'strong'},
  'content.swap': {'effect': 'scaleFade', 'tier': 'soft'},
  'action.success': {'effect': 'scaleFade', 'tier': 'default'},
  'action.fail': {'effect': 'shake', 'tier': 'default'},
  'theme.change': {'effect': 'scaleFade', 'tier': 'soft'},
  'progress.change': {'effect': 'blocks'},
  'press': {'effect': 'squish', 'tier': 'default'},
  'tap': {'effect': 'fireworks', 'tier': 'strong'},
  'ambient': {'effect': 'none'},
  'reorder.lift': {'effect': 'tilt', 'tier': 'default'},
  'selection.change': {'effect': 'pop', 'tier': 'default'},
  'asset.reveal': {'effect': 'scaleFade', 'tier': 'default'},
  'reorder.settle': {'effect': 'pop', 'tier': 'strong'},
};

MotionProfile _variantProfile({
  required int fastMs,
  required int baseMs,
  required Map<String, Map<String, Object?>> overrides,
}) {
  final baseProfile = builtinMotionProfile;
  final programs = <String, MotionProgram>{...baseProfile.programs};
  final bindings = <String, MotionBinding>{...baseProfile.bindings};

  String overrideKeyFor(MotionBinding binding) {
    if (binding.match['surface'] != null) {
      return '${binding.trigger.key}.${binding.match['surface']}';
    }
    return binding.trigger.key;
  }

  // 所有绑定都复制成带明确时长的预设程序，保证内置预设节奏独立于当前主题。
  final originalBindings = [...bindings.values];
  for (final binding in originalBindings) {
    final source = baseProfile.programs[binding.programId];
    if (source == null) continue;
    final isGlobal = binding.scope == const MotionTargetScope.global();
    final override = isGlobal ? overrides[overrideKeyFor(binding)] : null;
    final fallbackDuration = binding.trigger.usesFastFor(binding.match)
        ? fastMs
        : baseMs;
    MotionProgram next;
    if (override != null) {
      final effectName = override['effect'];
      final effect = effectName is String
          ? MotionEffectKind.parse(effectName)
          : binding.trigger.defaultEffect;
      if (effect == null) continue;
      final tierRaw = override['tier'];
      final tier = tierRaw is String
          ? (MotionTier.parse(tierRaw) ?? MotionTier.standard)
          : MotionTier.standard;
      final params = <String, double>{};
      final rawParams = override['params'];
      if (rawParams is Map) {
        rawParams.forEach((key, value) {
          if (value is num && value.isFinite) {
            params['$key'] = value.toDouble();
          }
        });
      }
      final durationRaw = override['duration'];
      final durationMs = durationRaw is num && durationRaw.isFinite
          ? durationRaw.round().clamp(0, maxMotionProgramDurationMs)
          : fallbackDuration;
      final curveRaw = override['curve'];
      final curveKey = curveRaw is String && curveRaw.trim().isNotEmpty
          ? curveRaw.trim()
          : 'easeOutCubic';
      next = MotionProgram(
        id: '',
        name: binding.trigger.label,
        tier: tier,
        durationMs: durationMs,
        curveKey: curveKey,
        layers: [MotionLayer(effect: effect, params: Map.unmodifiable(params))],
      );
    } else {
      next = source.copyWith(
        durationMs: source.durationMs ?? fallbackDuration,
        curveKey: source.curveKey ?? 'easeOutCubic',
      );
    }
    final suffix = binding.key
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '.')
        .replaceAll(RegExp(r'^\.+|\.+$'), '');
    final id = 'preset.$suffix';
    next = next.copyWith(id: id);
    programs[id] = next;
    final updated = MotionBinding(
      trigger: binding.trigger,
      scope: binding.scope,
      programId: id,
      match: binding.match,
      mode: binding.mode,
    );
    bindings.remove(binding.key);
    bindings[updated.key] = updated;
  }

  return MotionProfile(
    programs: Map.unmodifiable(programs),
    bindings: Map.unmodifiable(bindings),
  );
}

final List<MotionPreset> builtInMotionPresets = List.unmodifiable([
  MotionPreset(
    id: 'builtin-brief',
    name: '轻简',
    colorIndex: 1,
    profile: _variantProfile(
      fastMs: 90,
      baseMs: 150,
      overrides: _briefOverrides,
    ),
  ),
  MotionPreset(
    id: 'builtin-lively',
    name: '灵动',
    colorIndex: 2,
    profile: _variantProfile(
      fastMs: 150,
      baseMs: 230,
      overrides: _livelyOverrides,
    ),
  ),
]);
