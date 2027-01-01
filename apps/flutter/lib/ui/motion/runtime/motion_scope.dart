import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../model/built_in_motion_profile.dart';
import '../model/motion_profile.dart';
import '../model/motion_target.dart';
import '../model/motion_trigger.dart';
import '../preset/motion_preset.dart';
import '../recipe/motion_recipe.dart';

/// 动效作用域：统一承载「减少动画」、预览倍速与当前动画预设。
class MotionScope extends InheritedWidget {
  const MotionScope({
    super.key,
    required this.reduceMotion,
    this.rate = 1,
    this.preset,
    required super.child,
  });

  /// 是否减少动画：为 true 时所有动效时长压到 0。
  final bool reduceMotion;

  /// 播放速率倍率：1 正常，0.5 半速（只用于动画预览页）。
  final double rate;

  /// 当前选中的全局自定义动画预设；null 表示使用当前主题的动画方案。
  final MotionPreset? preset;

  static MotionScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MotionScope>();

  static MotionScope? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<MotionScope>();

  @override
  bool updateShouldNotify(MotionScope oldWidget) =>
      oldWidget.reduceMotion != reduceMotion ||
      oldWidget.rate != rate ||
      oldWidget.preset != preset;
}

/// 当前生效方案：有用户预设时使用预设的完整快照；否则合并内置方案与主题补丁。
MotionProfile effectiveMotionProfile(AppMotion base, {MotionPreset? preset}) {
  if (preset != null) return preset.profile;
  return builtinMotionProfile.merge(base.profile);
}

/// 用显式方案解析一个触发器的动画。
ResolvedMotion? resolveMotionFromProfile({
  required MotionProfile profile,
  required AppMotion base,
  required MotionTriggerKind trigger,
  MotionTarget? target,
  Map<String, String> match = const <String, String>{},
}) {
  final resolution = profile.resolve(trigger, target: target, match: match);
  if (resolution == null) return null;
  return resolvedMotionFrom(
    program: resolution.program,
    binding: resolution.binding,
    trigger: trigger,
    match: match,
    fast: base.fast,
    base: base.base,
    standard: base.standard,
  );
}

/// 解析当前上下文中某个触发器 / 目标生效的动画。
ResolvedMotion? resolveMotion(
  BuildContext context,
  MotionTriggerKind trigger, {
  MotionTarget? target,
  Map<String, String> match = const <String, String>{},
}) {
  final base = context.tokens.motion;
  final preset = MotionScope.maybeOf(context)?.preset;
  final profile = effectiveMotionProfile(base, preset: preset);
  return resolveMotionFromProfile(
    profile: profile,
    base: base,
    trigger: trigger,
    target: target,
    match: match,
  );
}

/// 解析当前上下文动效；方案里缺失绑定时回落到内置默认绑定。
ResolvedMotion resolveOrDefaultMotion(
  BuildContext context,
  MotionTriggerKind trigger, {
  MotionTarget? target,
  Map<String, String> match = const <String, String>{},
}) {
  final base = context.tokens.motion;
  final preset = MotionScope.maybeOf(context)?.preset;
  final profile = effectiveMotionProfile(base, preset: preset);
  final found = resolveMotionFromProfile(
    profile: profile,
    base: base,
    trigger: trigger,
    target: target,
    match: match,
  );
  if (found != null) return found;
  final fallback = resolveMotionFromProfile(
    profile: builtinMotionProfile,
    base: base,
    trigger: trigger,
    target: target,
    match: match,
  );
  if (fallback != null) return fallback;
  // 兜底：不播放。
  return resolvedMotionFrom(
    program: builtinMotionProfile.programs[builtinNoneProgramId]!,
    trigger: trigger,
    match: match,
    fast: base.fast,
    base: base.base,
    standard: base.standard,
  );
}

/// 把解析后的时长换算成实际播放时长：减少动画 → 0；倍速 → 按比例缩放。
Duration scaleMotionDuration(
  Duration duration, {
  required bool reduceMotion,
  double rate = 1,
}) {
  if (reduceMotion) return Duration.zero;
  final safeRate = rate <= 0 ? 1.0 : rate;
  if (safeRate == 1) return duration;
  return Duration(microseconds: (duration.inMicroseconds / safeRate).round());
}

Duration resolvedMotionDuration(BuildContext context, ResolvedMotion? motion) {
  if (motion == null) return Duration.zero;
  final settings = readMotionSettings(context);
  return scaleMotionDuration(
    motion.baseDuration,
    reduceMotion: settings.reduceMotion,
    rate: settings.rate,
  );
}

/// 读取当前上下文的动效设置；没有 [MotionScope] 时保持正常播放。
({bool reduceMotion, double rate}) readMotionSettings(BuildContext context) {
  final scope = MotionScope.read(context);
  return (reduceMotion: scope?.reduceMotion ?? false, rate: scope?.rate ?? 1.0);
}
