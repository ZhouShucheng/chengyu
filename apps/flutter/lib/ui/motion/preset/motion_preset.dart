import '../../theme/app_theme.dart';
import '../model/built_in_motion_profile.dart';
import '../model/motion_profile.dart';

/// 一套全局动画预设：保存完整的动画程序与绑定快照。
class MotionPreset {
  const MotionPreset({
    required this.id,
    required this.name,
    required this.colorIndex,
    required this.profile,
  });

  final String id;
  final String name;

  /// 胶囊标签圆点的配色序号；实际颜色由当前主题 token 派生。
  final int colorIndex;

  /// 完整方案：程序库 + 绑定表。
  final MotionProfile profile;

  MotionPreset copyWith({
    String? id,
    String? name,
    int? colorIndex,
    MotionProfile? profile,
  }) => MotionPreset(
    id: id ?? this.id,
    name: name ?? this.name,
    colorIndex: colorIndex ?? this.colorIndex,
    profile: profile ?? this.profile,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'color': colorIndex,
    'profile': profile.toJson(),
  };

  static MotionPreset? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}'.trim();
    final name = '${raw['name'] ?? ''}'.trim();
    if (id.isEmpty || name.isEmpty) return null;
    if (raw['profile'] is! Map) return null;
    final color = raw['color'] is num ? (raw['color'] as num).round() : 0;
    final profile = MotionProfile.fromJson(raw['profile']);
    return MotionPreset(
      id: id,
      name: name,
      colorIndex: color < 0 ? 0 : color,
      profile: profile,
    );
  }
}

/// 复制当前主题 / 预设的完整方案快照，用于新建用户预设草稿。
MotionProfile snapshotMotionProfile(AppMotion base, {MotionPreset? source}) {
  if (source != null) return source.profile;
  return builtinMotionProfile.merge(base.profile);
}
