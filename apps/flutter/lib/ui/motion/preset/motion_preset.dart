import '../model/built_in_motion_profile.dart';
import '../model/motion_profile.dart';

/// 一套全局动画预设：保存「事件 / 位置 → 目录成品」选择表快照。
class MotionPreset {
  const MotionPreset({
    required this.id,
    required this.name,
    required this.colorIndex,
    required this.selections,
  });

  final String id;
  final String name;

  /// 胶囊标签圆点的配色序号；实际颜色由当前主题 token 派生。
  final int colorIndex;

  /// 选择表：全局条目 key / 目标条目 key → 目录成品 id（或 inherit）。
  final Map<String, String> selections;

  /// 由选择表生成的运行时方案；预设本身不携带程序库。
  MotionProfile get profile => motionProfileFromSelections(selections);

  MotionPreset copyWith({
    String? id,
    String? name,
    int? colorIndex,
    Map<String, String>? selections,
  }) => MotionPreset(
    id: id ?? this.id,
    name: name ?? this.name,
    colorIndex: colorIndex ?? this.colorIndex,
    selections: Map.unmodifiable(selections ?? this.selections),
  );

  Map<String, dynamic> toJson() {
    final keys = selections.keys.toList(growable: false)..sort();
    return {
      'id': id,
      'name': name,
      'color': colorIndex,
      'selections': {for (final key in keys) key: selections[key]},
    };
  }

  static MotionPreset? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}'.trim();
    final name = '${raw['name'] ?? ''}'.trim();
    if (id.isEmpty || name.isEmpty) return null;
    final rawSelections = raw['selections'];
    if (rawSelections is! Map) return null;
    final color = raw['color'] is num ? (raw['color'] as num).round() : 0;
    return MotionPreset(
      id: id,
      name: name,
      colorIndex: color < 0 ? 0 : color,
      selections: sanitizeMotionSelections(rawSelections),
    );
  }
}
