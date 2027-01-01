import 'motion_target.dart';
import 'motion_trigger.dart';

/// 同一位置命中多个绑定时：替换下层，或叠加上层（下层在前）。
enum MotionBindingMode {
  replace('replace', '覆盖'),
  add('add', '叠加');

  const MotionBindingMode(this.key, this.label);
  final String key;
  final String label;

  static MotionBindingMode parse(String? value) =>
      value == 'add' ? MotionBindingMode.add : MotionBindingMode.replace;
}

/// 绑定：某个触发器在某个作用域（可带 match）播放哪个动画程序。
class MotionBinding {
  const MotionBinding({
    required this.trigger,
    required this.scope,
    required this.programId,
    this.match = const <String, String>{},
    this.mode = MotionBindingMode.replace,
  });

  final MotionTriggerKind trigger;
  final MotionTargetScope scope;
  final String programId;
  final Map<String, String> match;
  final MotionBindingMode mode;

  String get key => bindingKey(trigger: trigger, scope: scope, match: match);

  MotionBinding copyWith({
    MotionTriggerKind? trigger,
    MotionTargetScope? scope,
    String? programId,
    Map<String, String>? match,
    MotionBindingMode? mode,
  }) => MotionBinding(
    trigger: trigger ?? this.trigger,
    scope: scope ?? this.scope,
    programId: programId ?? this.programId,
    match: Map.unmodifiable(match ?? this.match),
    mode: mode ?? this.mode,
  );

  Map<String, dynamic> toJson() => {
    'trigger': trigger.key,
    'scope': scope.key,
    if (match.isNotEmpty) 'match': match,
    'program': programId,
    if (mode != MotionBindingMode.replace) 'mode': mode.key,
  };

  static MotionBinding? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final triggerRaw = raw['trigger'];
    final scopeRaw = raw['scope'];
    final programRaw = raw['program'];
    if (triggerRaw is! String || scopeRaw is! String || programRaw is! String) {
      return null;
    }
    final trigger = MotionTriggerKind.parse(triggerRaw);
    final scope = MotionTargetScope.parse(scopeRaw);
    if (trigger == null || scope == null) return null;
    final programId = programRaw.trim();
    if (programId.isEmpty) return null;
    final match = <String, String>{};
    final rawMatch = raw['match'];
    if (rawMatch is Map) {
      rawMatch.forEach((key, value) {
        final name = '$key'.trim();
        final text = value is String ? value.trim() : '';
        if (name.isNotEmpty && text.isNotEmpty) match[name] = text;
      });
    }
    final morph = raw['mode'];
    return MotionBinding(
      trigger: trigger,
      scope: scope,
      programId: programId,
      match: Map.unmodifiable(match),
      mode: MotionBindingMode.parse(morph is String ? morph : null),
    );
  }
}

String bindingKey({
  required MotionTriggerKind trigger,
  required MotionTargetScope scope,
  Map<String, String> match = const <String, String>{},
}) {
  final matchKeys = match.keys.toList(growable: false)..sort();
  final matchPart = matchKeys.map((key) => '$key=${match[key]}').join('&');
  return '${trigger.key}|${scope.key}|$matchPart';
}
