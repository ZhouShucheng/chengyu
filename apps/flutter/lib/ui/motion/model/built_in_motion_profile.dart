import '../effects/motion_effect_kind.dart';
import 'motion_binding.dart';
import 'motion_profile.dart';
import 'motion_program.dart';
import 'motion_target.dart';
import 'motion_trigger.dart';

const String builtinNoneProgramId = 'builtin.none';

MotionProgram _program(
  String id,
  String name,
  List<MotionLayer> layers, {
  MotionTier tier = MotionTier.standard,
  int? durationMs,
  String? curveKey,
  int? steps,
  double strength = 1,
  MotionMenuMorph? menuMorph,
}) => MotionProgram(
  id: id,
  name: name,
  layers: List.unmodifiable(layers),
  tier: tier,
  durationMs: durationMs,
  curveKey: curveKey,
  steps: steps,
  strength: strength,
  menuMorph: menuMorph,
);

MotionLayer _layer(
  MotionEffectKind effect, [
  Map<String, double> params = const <String, double>{},
]) => MotionLayer(effect: effect, params: Map.unmodifiable(params));

MotionBinding _binding(
  MotionTriggerKind trigger,
  MotionTargetScope scope,
  String programId, {
  Map<String, String> match = const <String, String>{},
  MotionBindingMode mode = MotionBindingMode.replace,
}) => MotionBinding(
  trigger: trigger,
  scope: scope,
  programId: programId,
  match: match,
  mode: mode,
);

const MotionTargetScope _global = MotionTargetScope.global();

final List<MotionProgram> _builtinPrograms = [
  _program(builtinNoneProgramId, '无动效', const <MotionLayer>[], durationMs: 0),
  _program('builtin.page.enter', '页面进入', [_layer(MotionEffectKind.slideFade)]),
  _program('builtin.page.exit', '页面退出', [_layer(MotionEffectKind.slideFade)]),
  _program('builtin.tab.switch', 'Tab 切换', [_layer(MotionEffectKind.fade)]),
  _program('builtin.dialog.open', '弹窗打开', [_layer(MotionEffectKind.scaleFade)]),
  _program('builtin.dialog.close', '弹窗关闭', [
    _layer(MotionEffectKind.scaleFade),
  ]),
  _program('builtin.popover.open', '浮层打开', [
    _layer(MotionEffectKind.scaleFade),
  ]),
  _program('builtin.popover.close', '浮层关闭', [
    _layer(MotionEffectKind.scaleFade),
  ]),
  _program('builtin.sheet.open', '动作表打开', [
    _layer(MotionEffectKind.slideFade, const {'dx': 0, 'dy': 1}),
  ]),
  _program('builtin.sheet.close', '动作表关闭', [
    _layer(MotionEffectKind.slideFade, const {'dx': 0, 'dy': 1}),
  ]),
  _program('builtin.drawer.open', '侧边栏打开', [
    _layer(MotionEffectKind.slideFade, const {'dx': -1, 'dy': 0}),
  ], menuMorph: MotionMenuMorph.foldX),
  _program('builtin.drawer.close', '侧边栏关闭', [
    _layer(MotionEffectKind.slideFade, const {'dx': -1, 'dy': 0}),
  ], menuMorph: MotionMenuMorph.foldX),
  _program('builtin.drawer.open.stagger', '侧边栏错峰', [
    _layer(MotionEffectKind.slideFade, const {'dx': -1, 'dy': 0}),
    _layer(MotionEffectKind.scaleFade),
  ], menuMorph: MotionMenuMorph.staggerFold),
  _program('builtin.toast.open', '轻提示出现', [
    _layer(MotionEffectKind.slideFade, const {'dx': 0, 'dy': 0.06}),
  ]),
  _program('builtin.content.swap', '内容替换', [_layer(MotionEffectKind.fade)]),
  _program('builtin.theme.change', '主题切换', [_layer(MotionEffectKind.fade)]),
  _program('builtin.tap.fireworks', '烟花', [
    _layer(MotionEffectKind.fireworks),
  ], durationMs: 700),
  _program('builtin.tap.snow', '飘雪', [
    _layer(MotionEffectKind.snow),
  ], durationMs: 900),
  _program('builtin.tap.snow.pop', '飘雪回弹', [
    _layer(MotionEffectKind.snow),
    _layer(MotionEffectKind.pop),
  ], durationMs: 900),
  _program('builtin.tap.fireworks.pop', '烟花回弹', [
    _layer(MotionEffectKind.fireworks),
    _layer(MotionEffectKind.pop),
  ], durationMs: 700),
  _program('builtin.press', '按压', [_layer(MotionEffectKind.press)]),
  _program('builtin.press.squish', '压扁', [_layer(MotionEffectKind.squish)]),
  _program('builtin.press.sink', '下沉', [_layer(MotionEffectKind.sink)]),
  _program('builtin.reorder.lift', '抬起', [_layer(MotionEffectKind.lift)]),
  _program('builtin.reorder.settle', '落位回弹', [_layer(MotionEffectKind.pop)]),
  _program('builtin.item.add', '列表项加入', [_layer(MotionEffectKind.sizeFade)]),
  _program('builtin.item.remove', '列表项删除', [_layer(MotionEffectKind.sizeFade)]),
  _program('builtin.action.success', '提交成功', [_layer(MotionEffectKind.fade)]),
  _program('builtin.action.fail', '提交失败', [_layer(MotionEffectKind.shake)]),
  _program('builtin.asset.reveal', '图片出现', [_layer(MotionEffectKind.fade)]),
  _program('builtin.progress.fill', '进度填充', [_layer(MotionEffectKind.fill)]),
  _program('builtin.progress.runner', '小人跑', [_layer(MotionEffectKind.runner)]),
  _program('builtin.progress.blocks', '分段填充', [
    _layer(MotionEffectKind.blocks),
  ]),
  _program('builtin.selection.pop', '选项回弹', [_layer(MotionEffectKind.pop)]),
  _program('builtin.card.open.pop', '弹起缩放', [
    _layer(MotionEffectKind.scaleFade),
  ]),
  _program('builtin.card.open.slide', '上滑淡入', [
    _layer(MotionEffectKind.slideFade),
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
    'builtin.ambient.none',
    '无背景动效',
    const <MotionLayer>[],
    durationMs: 0,
  ),
  _program('builtin.ambient.starfield', '星点', [
    _layer(MotionEffectKind.starfield),
  ]),
  _program('builtin.ambient.rain', '雨滴', [_layer(MotionEffectKind.rain)]),
  _program('builtin.ambient.bubbles', '光点', [_layer(MotionEffectKind.bubbles)]),
];

final List<MotionBinding> _builtinBindings = [
  _binding(MotionTriggerKind.routeEnter, _global, 'builtin.page.enter'),
  _binding(MotionTriggerKind.routeExit, _global, 'builtin.page.exit'),
  _binding(MotionTriggerKind.tabSwitch, _global, 'builtin.tab.switch'),
  _binding(
    MotionTriggerKind.surfaceOpen,
    _global,
    'builtin.dialog.open',
    match: {'surface': 'dialog'},
  ),
  _binding(
    MotionTriggerKind.surfaceClose,
    _global,
    'builtin.dialog.close',
    match: {'surface': 'dialog'},
  ),
  _binding(
    MotionTriggerKind.surfaceOpen,
    _global,
    'builtin.popover.open',
    match: {'surface': 'popover'},
  ),
  _binding(
    MotionTriggerKind.surfaceClose,
    _global,
    'builtin.popover.close',
    match: {'surface': 'popover'},
  ),
  _binding(
    MotionTriggerKind.surfaceOpen,
    _global,
    'builtin.sheet.open',
    match: {'surface': 'sheet'},
  ),
  _binding(
    MotionTriggerKind.surfaceClose,
    _global,
    'builtin.sheet.close',
    match: {'surface': 'sheet'},
  ),
  _binding(
    MotionTriggerKind.surfaceOpen,
    _global,
    'builtin.drawer.open',
    match: {'surface': 'drawer'},
  ),
  _binding(
    MotionTriggerKind.surfaceClose,
    _global,
    'builtin.drawer.close',
    match: {'surface': 'drawer'},
  ),
  _binding(
    MotionTriggerKind.surfaceOpen,
    _global,
    'builtin.toast.open',
    match: {'surface': 'toast'},
  ),
  _binding(
    MotionTriggerKind.surfaceClose,
    _global,
    'builtin.toast.open',
    match: {'surface': 'toast'},
  ),
  _binding(MotionTriggerKind.contentSwap, _global, 'builtin.content.swap'),
  _binding(MotionTriggerKind.themeChange, _global, 'builtin.theme.change'),
  _binding(MotionTriggerKind.tap, _global, 'builtin.tap.fireworks'),
  _binding(MotionTriggerKind.press, _global, 'builtin.press'),
  _binding(MotionTriggerKind.reorderLift, _global, 'builtin.reorder.lift'),
  _binding(MotionTriggerKind.reorderSettle, _global, 'builtin.reorder.settle'),
  _binding(MotionTriggerKind.itemAdd, _global, 'builtin.item.add'),
  _binding(MotionTriggerKind.itemRemove, _global, 'builtin.item.remove'),
  _binding(MotionTriggerKind.actionSuccess, _global, 'builtin.action.success'),
  _binding(MotionTriggerKind.actionFail, _global, 'builtin.action.fail'),
  _binding(MotionTriggerKind.imageReveal, _global, 'builtin.asset.reveal'),
  _binding(MotionTriggerKind.progressChange, _global, 'builtin.progress.fill'),
  _binding(MotionTriggerKind.selectionChange, _global, 'builtin.selection.pop'),
  _binding(MotionTriggerKind.ambient, _global, 'builtin.ambient.none'),
  _binding(
    MotionTriggerKind.routeEnter,
    const MotionTargetScope(MotionScopeLevel.anchor, MotionAnchorIds.homeCard),
    'builtin.card.open.pop',
  ),
  _binding(
    MotionTriggerKind.surfaceOpen,
    const MotionTargetScope(MotionScopeLevel.anchor, MotionAnchorIds.drawer),
    'builtin.drawer.open',
    match: {'surface': 'drawer'},
  ),
  _binding(
    MotionTriggerKind.surfaceClose,
    const MotionTargetScope(MotionScopeLevel.anchor, MotionAnchorIds.drawer),
    'builtin.drawer.close',
    match: {'surface': 'drawer'},
  ),
  _binding(
    MotionTriggerKind.loadingLoop,
    const MotionTargetScope(
      MotionScopeLevel.anchor,
      MotionAnchorIds.parsingCard,
    ),
    'builtin.loading.breathe',
  ),
  _binding(
    MotionTriggerKind.tap,
    const MotionTargetScope(
      MotionScopeLevel.anchor,
      MotionAnchorIds.recommendSource,
    ),
    'builtin.tap.snow',
  ),
];

/// 内置默认方案：覆盖所有全局触发器与标准特殊位置。
final MotionProfile builtinMotionProfile = MotionProfile(
  programs: Map.unmodifiable({
    for (final program in _builtinPrograms) program.id: program,
  }),
  bindings: Map.unmodifiable({
    for (final binding in _builtinBindings) binding.key: binding,
  }),
);

bool isBuiltinMotionProgram(String id) =>
    builtinMotionProfile.programs.containsKey(id);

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
  if (trigger == MotionTriggerKind.loadingLoop) {
    return (trigger, const <String, String>{});
  }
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
      durationMs = rawDuration.round().clamp(0, 6000);
    }
    String? curveKey;
    final rawCurve = raw['curve'];
    if (rawCurve is String && rawCurve.trim().isNotEmpty) {
      curveKey = rawCurve.trim();
    }
    int? steps;
    final rawSteps = raw['steps'];
    if (rawSteps is num && rawSteps.isFinite) steps = rawSteps.round();
    final id = 'theme.${entry.key}';
    programs[id] = MotionProgram(
      id: id,
      name: trigger.label,
      tier: tier,
      durationMs: durationMs,
      curveKey: curveKey,
      steps: steps,
      layers: [MotionLayer(effect: effect, params: Map.unmodifiable(params))],
    );
    final binding = MotionBinding(
      trigger: trigger,
      scope: _global,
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
