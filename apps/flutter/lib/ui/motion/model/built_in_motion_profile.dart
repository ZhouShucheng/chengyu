import '../effects/motion_effect_kind.dart';
import 'motion_binding.dart';
import 'motion_profile.dart';
import 'motion_program.dart';
import 'motion_spring.dart';
import 'motion_target.dart';
import 'motion_trigger.dart';
import 'motion_visual.dart';

const String builtinNoneProgramId = 'builtin.none';

/// 选择表里表示「跟随更宽作用域 / 全局」的哨兵值。
const String motionInheritSelection = 'inherit';

MotionProgram _program(
  String id,
  String name,
  List<MotionLayer> layers, {
  MotionTier tier = MotionTier.standard,
  int? durationMs,
  String? curveKey,
  String? spring,
  int? steps,
  double strength = 1,
  MotionMenuMorph? menuMorph,
  MotionVisualKind? visual,
}) => MotionProgram(
  id: id,
  name: name,
  layers: List.unmodifiable(layers),
  tier: tier,
  durationMs: durationMs,
  curveKey: curveKey,
  springKey: spring,
  steps: steps,
  strength: strength,
  menuMorph: menuMorph,
  visual: visual,
);

MotionLayer _layer(
  MotionEffectKind effect, [
  Map<String, double> params = const <String, double>{},
]) => MotionLayer(effect: effect, params: Map.unmodifiable(params));

/// App 内置动画目录：用户只能从这些成品中按事件白名单选择。
///
/// 成品内部仍可组合多个效果层并携带参数 / 档位 / 时长 / 曲线 / 步进；
/// 这些属于作者侧定义，不出现在用户界面的可调项里。
final List<MotionProgram> _builtinPrograms = [
  _program(builtinNoneProgramId, '无动效', const <MotionLayer>[], durationMs: 0),
  _program('builtin.fade', '淡入淡出', [_layer(MotionEffectKind.fade)]),
  _program('builtin.scale', '缩放淡入淡出', [
    _layer(MotionEffectKind.scaleFade),
  ], spring: 'standardFastSpatial'),
  _program('builtin.enter.sharedAxis', '横向推进', [
    _layer(MotionEffectKind.slideFade, const {'dx': 0.08, 'dy': 0}),
  ], spring: 'standardDefaultSpatial'),
  _program('builtin.exit.sharedAxis', '横向退回', [
    _layer(MotionEffectKind.slideFade, const {'dx': 0.08, 'dy': 0}),
  ], spring: 'standardDefaultSpatial'),
  _program('builtin.enter.slideUp', '上滑淡入', [
    _layer(MotionEffectKind.slideFade, const {'dx': 0, 'dy': 0.1}),
  ], spring: 'standardDefaultSpatial'),
  _program('builtin.exit.slideDown', '下滑淡出', [
    _layer(MotionEffectKind.slideFade, const {'dx': 0, 'dy': 0.1}),
  ], spring: 'standardDefaultSpatial'),
  _program('builtin.sizeFade', '展开收起', [_layer(MotionEffectKind.sizeFade)]),
  _program('builtin.dissolve', '溶解', [_layer(MotionEffectKind.dissolve)]),
  _program('builtin.split', '撕开', [_layer(MotionEffectKind.split)]),
  _program('builtin.shatter', '粉碎', [_layer(MotionEffectKind.shatter)]),
  _program('builtin.shake', '抖动', [_layer(MotionEffectKind.shake)]),
  _program('builtin.pop', '回弹', [_layer(MotionEffectKind.pop)]),
  _program('builtin.sheet.slide', '从底部滑动', [
    _layer(MotionEffectKind.slideFade, const {'dx': 0, 'dy': 1}),
  ], spring: 'standardDefaultSpatial'),
  _program(
    'builtin.drawer.slide',
    '左侧滑入滑出',
    [
      _layer(MotionEffectKind.slideFade, const {'dx': -1, 'dy': 0}),
    ],
    spring: 'standardDefaultSpatial',
    menuMorph: MotionMenuMorph.foldX,
  ),
  _program(
    'builtin.drawer.stagger',
    '错峰侧滑',
    [
      _layer(MotionEffectKind.slideFade, const {'dx': -1, 'dy': 0}),
      _layer(MotionEffectKind.scaleFade),
    ],
    spring: 'standardDefaultSpatial',
    menuMorph: MotionMenuMorph.staggerFold,
  ),
  _program('builtin.toast.slide', '轻微上滑', [
    _layer(MotionEffectKind.slideFade, const {'dx': 0, 'dy': 0.06}),
  ], spring: 'standardFastSpatial'),
  _program('builtin.tap.fireworks', '烟花', [
    _layer(MotionEffectKind.fireworks),
  ], durationMs: 700),
  _program('builtin.tap.snow', '飘雪', [
    _layer(MotionEffectKind.snow),
  ], durationMs: 900),
  _program('builtin.press', '按下缩小', [
    _layer(MotionEffectKind.press),
  ], spring: 'standardFastSpatial'),
  _program('builtin.press.squish', '压扁', [
    _layer(MotionEffectKind.squish),
  ], spring: 'standardFastSpatial'),
  _program('builtin.press.sink', '下沉', [
    _layer(MotionEffectKind.sink),
  ], spring: 'standardFastSpatial'),
  _program('builtin.reorder.lift', '抬起放大', [_layer(MotionEffectKind.lift)]),
  _program('builtin.reorder.tilt', '倾斜抬起', [_layer(MotionEffectKind.tilt)]),
  _program('builtin.reorder.hover', '上浮放大', [_layer(MotionEffectKind.hover)]),
  _program('builtin.reorder.settle', '落位回弹', [_layer(MotionEffectKind.pop)]),
  _program('builtin.progress.fill', '进度填充', [_layer(MotionEffectKind.fill)]),
  _program('builtin.progress.runner', '小人跑', [_layer(MotionEffectKind.runner)]),
  _program('builtin.progress.blocks', '分段填充', [
    _layer(MotionEffectKind.blocks),
  ]),
  _program(
    'builtin.loading.breathe',
    '呼吸',
    [_layer(MotionEffectKind.breathe), _layer(MotionEffectKind.borderPulse)],
    durationMs: 2200,
    curveKey: 'linear',
  ),
  _program(
    'builtin.loading.border',
    '边框流光',
    [_layer(MotionEffectKind.borderPulse)],
    durationMs: 2600,
    curveKey: 'linear',
  ),
  _program(
    'builtin.loading.shimmer',
    '流光扫过',
    [_layer(MotionEffectKind.shimmer)],
    durationMs: 2200,
    curveKey: 'linear',
  ),
  _program(
    'builtin.loading.scan',
    '扫描线',
    [_layer(MotionEffectKind.scan)],
    durationMs: 1300,
    curveKey: 'linear',
  ),
  _program(
    'builtin.empty.musicRecord',
    '唱片声波',
    const <MotionLayer>[],
    durationMs: 3000,
    visual: MotionVisualKind.musicRecord,
  ),
  _program('builtin.ambient.starfield', '星点', [
    _layer(MotionEffectKind.starfield),
  ]),
  _program('builtin.ambient.rain', '雨滴', [_layer(MotionEffectKind.rain)]),
  _program('builtin.ambient.bubbles', '光点', [_layer(MotionEffectKind.bubbles)]),
];

/// 目录成品 id → 程序。
final Map<String, MotionProgram> builtinMotionPrograms = Map.unmodifiable({
  for (final program in _builtinPrograms) program.id: program,
});

/// 每个事件（全局条目 key，含浮层类型与目标专属的 `loading.loop`）允许的成品。
///
/// 目标位置的白名单直接继承所属事件；列表顺序即选择器展示顺序。
const Map<String, List<String>> motionGlobalWhitelists = {
  'route.enter': [
    'builtin.enter.sharedAxis',
    'builtin.enter.slideUp',
    'builtin.scale',
    'builtin.fade',
    builtinNoneProgramId,
  ],
  'route.exit': [
    'builtin.exit.sharedAxis',
    'builtin.exit.slideDown',
    'builtin.scale',
    'builtin.fade',
    builtinNoneProgramId,
  ],
  'tab.switch': ['builtin.fade', 'builtin.scale', builtinNoneProgramId],
  'surface.open.dialog': [
    'builtin.scale',
    'builtin.fade',
    builtinNoneProgramId,
  ],
  'surface.close.dialog': [
    'builtin.scale',
    'builtin.fade',
    builtinNoneProgramId,
  ],
  'surface.open.popover': [
    'builtin.scale',
    'builtin.fade',
    builtinNoneProgramId,
  ],
  'surface.close.popover': [
    'builtin.scale',
    'builtin.fade',
    builtinNoneProgramId,
  ],
  'surface.open.sheet': [
    'builtin.sheet.slide',
    'builtin.fade',
    builtinNoneProgramId,
  ],
  'surface.close.sheet': [
    'builtin.sheet.slide',
    'builtin.fade',
    builtinNoneProgramId,
  ],
  'surface.open.drawer': [
    'builtin.drawer.slide',
    'builtin.drawer.stagger',
    builtinNoneProgramId,
  ],
  'surface.close.drawer': [
    'builtin.drawer.slide',
    'builtin.drawer.stagger',
    builtinNoneProgramId,
  ],
  'surface.open.toast': [
    'builtin.toast.slide',
    'builtin.fade',
    builtinNoneProgramId,
  ],
  'surface.close.toast': [
    'builtin.toast.slide',
    'builtin.fade',
    builtinNoneProgramId,
  ],
  'content.swap': ['builtin.fade', 'builtin.scale', builtinNoneProgramId],
  'theme.change': ['builtin.fade', 'builtin.scale', builtinNoneProgramId],
  'tap': ['builtin.tap.fireworks', 'builtin.tap.snow', builtinNoneProgramId],
  'press': [
    'builtin.press',
    'builtin.press.squish',
    'builtin.press.sink',
    builtinNoneProgramId,
  ],
  'reorder.lift': [
    'builtin.reorder.lift',
    'builtin.reorder.tilt',
    'builtin.reorder.hover',
    builtinNoneProgramId,
  ],
  'reorder.settle': [
    'builtin.reorder.settle',
    'builtin.fade',
    'builtin.scale',
    builtinNoneProgramId,
  ],
  'item.add': [
    'builtin.sizeFade',
    'builtin.enter.slideUp',
    'builtin.scale',
    'builtin.fade',
    builtinNoneProgramId,
  ],
  'item.remove': [
    'builtin.sizeFade',
    'builtin.dissolve',
    'builtin.fade',
    'builtin.split',
    'builtin.shatter',
    builtinNoneProgramId,
  ],
  'action.success': [
    'builtin.fade',
    'builtin.scale',
    'builtin.pop',
    builtinNoneProgramId,
  ],
  'action.fail': ['builtin.shake', builtinNoneProgramId],
  'asset.reveal': [
    'builtin.fade',
    'builtin.scale',
    'builtin.dissolve',
    builtinNoneProgramId,
  ],
  'empty.reveal': [
    'builtin.empty.musicRecord',
    'builtin.fade',
    'builtin.scale',
    'builtin.enter.slideUp',
    builtinNoneProgramId,
  ],
  'progress.change': [
    'builtin.progress.fill',
    'builtin.progress.blocks',
    'builtin.progress.runner',
    builtinNoneProgramId,
  ],
  'selection.change': [
    'builtin.pop',
    'builtin.scale',
    'builtin.fade',
    builtinNoneProgramId,
  ],
  'loading.loop': [
    'builtin.loading.breathe',
    'builtin.loading.border',
    'builtin.loading.shimmer',
    'builtin.loading.scan',
    builtinNoneProgramId,
  ],
  'ambient': [
    'builtin.ambient.starfield',
    'builtin.ambient.rain',
    'builtin.ambient.bubbles',
    builtinNoneProgramId,
  ],
};

/// 每个全局条目的默认成品；必须落在对应白名单内。
const Map<String, String> motionGlobalDefaultSelections = {
  'route.enter': 'builtin.enter.sharedAxis',
  'route.exit': 'builtin.exit.sharedAxis',
  'tab.switch': 'builtin.fade',
  'surface.open.dialog': 'builtin.scale',
  'surface.close.dialog': 'builtin.scale',
  'surface.open.popover': 'builtin.scale',
  'surface.close.popover': 'builtin.scale',
  'surface.open.sheet': 'builtin.sheet.slide',
  'surface.close.sheet': 'builtin.sheet.slide',
  'surface.open.drawer': 'builtin.drawer.slide',
  'surface.close.drawer': 'builtin.drawer.slide',
  'surface.open.toast': 'builtin.toast.slide',
  'surface.close.toast': 'builtin.toast.slide',
  'content.swap': 'builtin.fade',
  'theme.change': 'builtin.fade',
  'tap': 'builtin.tap.fireworks',
  'press': 'builtin.press',
  'reorder.lift': 'builtin.reorder.lift',
  'reorder.settle': 'builtin.reorder.settle',
  'item.add': 'builtin.sizeFade',
  'item.remove': 'builtin.sizeFade',
  'action.success': 'builtin.fade',
  'action.fail': 'builtin.shake',
  'asset.reveal': 'builtin.fade',
  'empty.reveal': builtinNoneProgramId,
  'progress.change': 'builtin.progress.fill',
  'selection.change': 'builtin.pop',
  'ambient': builtinNoneProgramId,
  'loading.loop': 'builtin.loading.breathe',
};

/// 特殊位置的默认成品；未列出的可继承位置默认跟随更宽作用域。
const Map<String, String> motionTargetDefaultSelections = {
  'homeCardOpen': 'builtin.scale',
  'drawerToggle': 'builtin.drawer.slide',
  'drawerToggle.close': 'builtin.drawer.slide',
  'parseLoading': 'builtin.loading.breathe',
  'emptyMusic': 'builtin.empty.musicRecord',
  'recommendSourceTap': 'builtin.tap.snow',
};

/// 全局条目 / 目标共用的事件 key（浮层带类型，例如 surface.open.drawer）。
String motionEventKey(MotionTriggerKind trigger, Map<String, String> match) {
  final surface = match['surface'];
  if (surface != null &&
      surface.isNotEmpty &&
      (trigger == MotionTriggerKind.surfaceOpen ||
          trigger == MotionTriggerKind.surfaceClose)) {
    return '${trigger.key}.$surface';
  }
  return trigger.key;
}

List<String> motionWhitelistForEvent(String eventKey) =>
    motionGlobalWhitelists[eventKey] ?? const <String>[];

List<String> motionWhitelistForGlobalEntry(MotionTriggerEntry entry) =>
    motionWhitelistForEvent(entry.key);

List<String> motionWhitelistForTarget(MotionTargetEntry entry) =>
    motionWhitelistForEvent(motionEventKey(entry.trigger, entry.match));

bool motionProgramAllowedForEvent(String eventKey, String programId) =>
    motionWhitelistForEvent(eventKey).contains(programId);

bool motionProgramAllowedForTarget(MotionTargetEntry entry, String programId) =>
    motionWhitelistForTarget(entry).contains(programId);

MotionProgram? motionCatalogProgram(String id) => builtinMotionPrograms[id];

/// 内置默认选择表：所有全局事件 + 所有特殊位置的完整快照。
Map<String, String> defaultMotionSelections() => Map.unmodifiable({
  for (final entry in motionGlobalTriggerEntries)
    entry.key: motionGlobalDefaultSelections[entry.key]!,
  for (final entry in motionTargetEntries)
    entry.key:
        motionTargetDefaultSelections[entry.key] ?? motionInheritSelection,
});

/// 过滤掉未知 key / 成品以及非白名单值，保证选择表可安全应用。
Map<String, String> sanitizeMotionSelections(Map<dynamic, dynamic> raw) {
  final globalKeys = {
    for (final entry in motionGlobalTriggerEntries) entry.key,
  };
  final targets = {for (final entry in motionTargetEntries) entry.key: entry};
  final result = <String, String>{};
  raw.forEach((key, value) {
    if (key is! String || value is! String) return;
    final name = key.trim();
    final id = value.trim();
    if (globalKeys.contains(name)) {
      if (id == motionInheritSelection) return;
      if (motionProgramAllowedForEvent(name, id)) result[name] = id;
      return;
    }
    final target = targets[name];
    if (target == null) return;
    if (id == motionInheritSelection) {
      if (target.canInherit) result[name] = id;
      return;
    }
    if (motionProgramAllowedForTarget(target, id)) result[name] = id;
  });
  return Map.unmodifiable(result);
}

/// 由选择表生成运行时方案：目录程序 + 每个事件的全局绑定 + 目标显式绑定。
MotionProfile motionProfileFromSelections(Map<String, String> selections) {
  final bindings = <String, MotionBinding>{};
  for (final entry in motionGlobalTriggerEntries) {
    var programId = selections[entry.key];
    if (programId == null ||
        programId == motionInheritSelection ||
        !motionProgramAllowedForEvent(entry.key, programId)) {
      programId = motionGlobalDefaultSelections[entry.key]!;
    }
    final binding = MotionBinding(
      trigger: entry.trigger,
      scope: const MotionTargetScope.global(),
      match: entry.match,
      programId: programId,
    );
    bindings[binding.key] = binding;
  }
  for (final entry in motionTargetEntries) {
    var programId = selections[entry.key];
    if (programId == motionInheritSelection) continue;
    programId ??= motionTargetDefaultSelections[entry.key];
    if (programId == null || programId == motionInheritSelection) continue;
    if (!motionProgramAllowedForTarget(entry, programId)) {
      final fallback = motionTargetDefaultSelections[entry.key];
      if (fallback == null ||
          fallback == motionInheritSelection ||
          !motionProgramAllowedForTarget(entry, fallback)) {
        continue;
      }
      programId = fallback;
    }
    final binding = MotionBinding(
      trigger: entry.trigger,
      scope: entry.scope,
      match: entry.match,
      programId: programId,
    );
    bindings[binding.key] = binding;
  }
  return MotionProfile(
    programs: builtinMotionPrograms,
    bindings: Map.unmodifiable(bindings),
  );
}

MotionBinding? _directBindingFor(
  MotionProfile profile,
  MotionTargetEntry entry,
) {
  final key = bindingKey(
    trigger: entry.trigger,
    scope: entry.scope,
    match: entry.match,
  );
  return profile.bindings[key] ??
      profile.bindings[bindingKey(trigger: entry.trigger, scope: entry.scope)];
}

/// 从任意完整方案（含主题高级程序）提取可保存为选择表的成品选择。
///
/// 主题自定义程序不在目录里，对应条目回落到内置默认；主题直接绑定目录成品
/// 的选择会被保留。
Map<String, String> motionSelectionsFromProfile(MotionProfile profile) {
  final result = <String, String>{};
  for (final entry in motionGlobalTriggerEntries) {
    final resolution = profile.resolve(entry.trigger, match: entry.match);
    final programId = resolution?.binding.programId;
    if (programId != null &&
        builtinMotionPrograms.containsKey(programId) &&
        motionProgramAllowedForEvent(entry.key, programId)) {
      result[entry.key] = programId;
    } else {
      result[entry.key] = motionGlobalDefaultSelections[entry.key]!;
    }
  }
  for (final entry in motionTargetEntries) {
    final direct = _directBindingFor(profile, entry);
    final programId = direct?.programId;
    if (programId != null &&
        builtinMotionPrograms.containsKey(programId) &&
        motionProgramAllowedForTarget(entry, programId)) {
      result[entry.key] = programId;
    } else if (entry.canInherit) {
      result[entry.key] = motionInheritSelection;
    } else {
      result[entry.key] =
          motionTargetDefaultSelections[entry.key] ?? motionInheritSelection;
    }
  }
  return Map.unmodifiable(result);
}

/// 内置默认方案：目录程序 + 默认选择表绑定。
final MotionProfile builtinMotionProfile = motionProfileFromSelections(
  defaultMotionSelections(),
);

bool isBuiltinMotionProgram(String id) => builtinMotionPrograms.containsKey(id);

/// 主题简写：把 `route.enter` / `surface.open.dialog` 之类的键解析成
/// 绑定需要的 (trigger, match)，供内置主题与预设差异表使用。
(MotionTriggerKind, Map<String, String>)? parseMotionTemplateKey(String key) {
  final text = key.trim();
  if (text.startsWith('surface.open.') || text.startsWith('surface.close.')) {
    final parts = text.split('.');
    if (parts.length == 3) {
      final trigger = MotionTriggerKind.parse('${parts[0]}.${parts[1]}');
      if (trigger != null) return (trigger, {'surface': parts[2]});
    }
  }
  final trigger = MotionTriggerKind.parse(text);
  if (trigger == null) return null;
  return (trigger, const <String, String>{});
}

/// 用「触发器简写 → 模板配置」生成局部主题方案补丁。
MotionProfile motionProfilePatchFromTemplates(
  Map<String, Map<String, Object?>> templateOverrides,
) {
  final programs = <String, MotionProgram>{};
  final bindings = <String, MotionBinding>{};
  for (final entry in templateOverrides.entries) {
    final parsed = parseMotionTemplateKey(entry.key);
    if (parsed == null) continue;
    final (trigger, match) = parsed;
    final raw = entry.value;
    final effectName = raw['effect'];
    final effect = effectName is String
        ? MotionEffectKind.parse(effectName)
        : trigger.defaultEffect;
    if (effect == null) continue;
    final rawTier = raw['tier'];
    final tier = rawTier is String
        ? (MotionTier.parse(rawTier) ?? MotionTier.standard)
        : MotionTier.standard;
    final params = <String, double>{};
    final rawParams = raw['params'];
    if (rawParams is Map) {
      rawParams.forEach((key, value) {
        if (value is num && value.isFinite) {
          params['$key'] = value.toDouble();
        }
      });
    }
    int? durationMs;
    final rawDuration = raw['duration'];
    if (rawDuration is num && rawDuration.isFinite) {
      durationMs = rawDuration.round().clamp(0, maxMotionProgramDurationMs);
    }
    String? curveKey;
    final rawCurve = raw['curve'];
    if (rawCurve is String && rawCurve.trim().isNotEmpty) {
      curveKey = rawCurve.trim();
    }
    String? springKey;
    final rawSpring = raw['spring'];
    if (rawSpring is String && motionSpringFor(rawSpring) != null) {
      springKey = rawSpring.trim();
    }
    int? steps;
    final rawSteps = raw['steps'];
    if (rawSteps is num && rawSteps.isFinite) steps = rawSteps.round();
    final id = 'theme.${entry.key}';
    programs[id] = MotionProgram(
      id: id,
      name: effect.label,
      tier: tier,
      durationMs: durationMs,
      curveKey: curveKey,
      springKey: springKey,
      steps: steps,
      layers: [MotionLayer(effect: effect, params: Map.unmodifiable(params))],
    );
    final binding = MotionBinding(
      trigger: trigger,
      scope: const MotionTargetScope.global(),
      programId: id,
      match: match,
    );
    bindings[binding.key] = binding;
  }
  return MotionProfile(
    programs: Map.unmodifiable(programs),
    bindings: Map.unmodifiable(bindings),
  );
}
