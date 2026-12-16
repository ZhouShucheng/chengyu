import '../../theme/app_theme.dart';
import '../effects/motion_effect_kind.dart';
import '../recipe/motion_clip.dart';
import '../events/motion_event.dart';
import '../recipe/motion_recipe.dart';

/// 一套全局 UI 动画预设：事件 → 配方快照。
///
/// 「当前主题」预设是虚拟的，不在本模型里；其余预设各自保存全部事件的
/// 配方快照，不和主题绑定。主题通过 `motionEffects` 提供的配方可以在复制
/// 预设时作为快照来源。
class MotionPreset {
  const MotionPreset({
    required this.id,
    required this.name,
    required this.colorIndex,
    required this.events,
    this.clips = const <MotionClip>[],
    this.assignments = const <String, String>{},
    this.bindings = const <String, String>{},
  });

  final String id;
  final String name;

  /// 胶囊标签圆点的配色序号；实际颜色由当前主题 token 派生。
  final int colorIndex;

  /// 事件 key → 原始配方字段（与主题 motionEffects 条目同格式）。
  final Map<String, Object> events;

  /// 自定义整体动画成品。
  final List<MotionClip> clips;

  /// 操作名 → 整体动画成品 id。
  final Map<String, String> assignments;

  /// 控件锚点 id / `any.button` → 控件整体动画成品 id。
  final Map<String, String> bindings;

  MotionPreset copyWith({
    String? id,
    String? name,
    int? colorIndex,
    Map<String, Object>? events,
    List<MotionClip>? clips,
    Map<String, String>? assignments,
    Map<String, String>? bindings,
  }) => MotionPreset(
    id: id ?? this.id,
    name: name ?? this.name,
    colorIndex: colorIndex ?? this.colorIndex,
    events: events ?? this.events,
    clips: clips ?? this.clips,
    assignments: assignments ?? this.assignments,
    bindings: bindings ?? this.bindings,
  );

  bool hasEvent(MotionEvent event) => events.containsKey(event.key);

  /// 解析某个事件的配方；预设缺少该事件时回落到基础主题。
  MotionRecipe recipeFor(MotionEvent event, AppMotion base) {
    final raw = events[event.key];
    if (raw is! Map) return base.recipeFor(event);
    return resolveMotionRecipe(
      event,
      raw,
      fast: base.fast,
      base: base.base,
      standard: base.standard,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'color': colorIndex,
    'events': events,
    if (clips.isNotEmpty) 'clips': [for (final clip in clips) clip.toJson()],
    if (assignments.isNotEmpty) 'assignments': assignments,
    if (bindings.isNotEmpty) 'bindings': bindings,
  };

  static MotionPreset? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}'.trim();
    final name = '${raw['name'] ?? ''}'.trim();
    if (id.isEmpty || name.isEmpty) return null;
    final color = raw['color'] is num ? (raw['color'] as num).round() : 0;
    final events = <String, Object>{};
    final rawEvents = raw['events'];
    if (rawEvents is Map) {
      rawEvents.forEach((key, value) {
        final eventKey = '$key'.trim();
        if (eventKey.isEmpty || value is! Map) return;
        final entry = <String, Object>{};
        value.forEach((entryKey, entryValue) {
          final field = '$entryKey'.trim();
          if (entryValue is num && entryValue.isFinite) {
            entry[field] = entryValue;
          } else if (entryValue is String && entryValue.trim().isNotEmpty) {
            entry[field] = entryValue.trim();
          } else if (field == 'params' && entryValue is Map) {
            final params = <String, double>{};
            entryValue.forEach((paramKey, paramValue) {
              if (paramValue is num && paramValue.isFinite) {
                params['$paramKey'] = paramValue.toDouble();
              }
            });
            entry['params'] = params;
          }
        });
        if (entry.isNotEmpty) events[eventKey] = entry;
      });
    }
    final clips = <MotionClip>[];
    final clipIds = <String>{};
    final rawClips = raw['clips'];
    if (rawClips is List) {
      for (final item in rawClips) {
        final clip = MotionClip.fromJson(item);
        if (clip == null || !clipIds.add(clip.id)) continue;
        clips.add(clip);
      }
    }
    final assignments = _parseStringMap(raw['assignments']);
    final bindings = _parseStringMap(raw['bindings']);
    return MotionPreset(
      id: id,
      name: name,
      colorIndex: color < 0 ? 0 : color,
      events: Map.unmodifiable(events),
      clips: List.unmodifiable(clips),
      assignments: Map.unmodifiable(assignments),
      bindings: Map.unmodifiable(bindings),
    );
  }
}

/// 把一个已解析配方序列化成可持久化的原始字段。
Map<String, Object> motionRecipeToRaw(MotionRecipe recipe) => {
  'effect': recipe.effect.key,
  'tier': recipe.tier.key,
  'duration': recipe.duration.inMilliseconds,
  'curve': motionCurveKey(recipe.curve),
  if (recipe.steps != null) 'steps': recipe.steps!,
  if (recipe.params.isNotEmpty) 'params': <String, double>{...recipe.params},
};

/// 复制某个预设（或当前主题）全部 26 个事件的动画效果。
Map<String, Object> snapshotMotionEvents(
  AppMotion base, {
  MotionPreset? source,
}) {
  return Map.unmodifiable(<String, Object>{
    for (final event in MotionEvent.values)
      event.key: motionRecipeToRaw(
        source == null ? base.recipeFor(event) : source.recipeFor(event, base),
      ),
  });
}

/// 编辑单个事件后生成新的原始配置：继承原配方时长 / 曲线 / 步进，
/// 参数按目标效果与档位重新取默认值（与动画库切档行为一致）。
Map<String, Object> editedMotionEventRaw(
  MotionEvent event, {
  required MotionRecipe current,
  required MotionEffectKind effect,
  required MotionTier tier,
}) => {
  'effect': effect.key,
  'tier': tier.key,
  'duration': current.duration.inMilliseconds,
  'curve': motionCurveKey(current.curve),
  if (current.steps != null) 'steps': current.steps!,
};

Map<String, String> _parseStringMap(Object? raw) {
  final result = <String, String>{};
  if (raw is! Map) return result;
  raw.forEach((key, value) {
    final name = '$key'.trim();
    final id = value is String ? value.trim() : '';
    if (name.isNotEmpty && id.isNotEmpty) result[name] = id;
  });
  return result;
}

/// 从主题 / 预设复制一份整体动画配置（用于新预设草稿）。
({
  List<MotionClip> clips,
  Map<String, String> assignments,
  Map<String, String> bindings,
})
snapshotMotionClipConfig(AppMotion base, {MotionPreset? source}) {
  return (
    clips: List.unmodifiable(source?.clips ?? base.clips),
    assignments: Map.unmodifiable(source?.assignments ?? base.assignments),
    bindings: Map.unmodifiable(source?.bindings ?? base.bindings),
  );
}
