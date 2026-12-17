import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';

/// 单个颜色的覆盖状态：只影响对应的 token，不影响主题包本身。
class ThemeColorState {
  const ThemeColorState({required this.enabled, this.color});

  final bool enabled;

  /// 用户选的颜色；null 表示「跟随主题原色」。
  final Color? color;

  ThemeColorState copyWith({
    bool? enabled,
    Color? color,
    bool clearColor = false,
  }) => ThemeColorState(
    enabled: enabled ?? this.enabled,
    color: clearColor ? null : (color ?? this.color),
  );
}

/// 一个主题（或一套全局主题色预设）的强调色 / 字体色覆盖。
class ThemeOverrides {
  const ThemeOverrides({
    this.accent = const ThemeColorState(enabled: false),
    this.text = const ThemeColorState(enabled: false),
    this.roles = const {},
  });

  final ThemeColorState accent;
  final ThemeColorState text;

  /// 单独覆盖的颜色角色；未设置的角色跟随整体或主题原色。
  final Map<TextColorRole, Color> roles;

  bool get isEmpty =>
      !accent.enabled &&
      accent.color == null &&
      !text.enabled &&
      text.color == null &&
      roles.isEmpty;

  ThemeOverrides copyWith({
    ThemeColorState? accent,
    ThemeColorState? text,
    Map<TextColorRole, Color>? roles,
  }) => ThemeOverrides(
    accent: accent ?? this.accent,
    text: text ?? this.text,
    roles: roles ?? this.roles,
  );
}

/// 动态文字风格内置预设：按当前主题的色板计算，保证任意主题下可读。
enum ThemeColorTextStyle { highContrast, soft }

/// 主题色预设：保存一套完整强调色 / 字体色配置。
///
/// 内置预设只读；自定义预设保存为独立文件。虚拟的「主题默认」不在模型里，
/// 由每个主题自己的本地主题色配置提供。
class ThemeColorPreset {
  const ThemeColorPreset({
    required this.id,
    required this.name,
    this.overrides = const ThemeOverrides(),
    this.textStyle,
    this.isBuiltIn = false,
  });

  final String id;
  final String name;

  /// 固定的完整颜色配置；[textStyle] 非空时由当前主题动态推导。
  final ThemeOverrides overrides;

  /// 动态文字风格（仅内置「高对比」「柔和」使用）。
  final ThemeColorTextStyle? textStyle;

  final bool isBuiltIn;

  bool get isCustom => !isBuiltIn;

  /// 按当前主题色板解析实际覆盖配置。
  ThemeOverrides resolve(ThemePalette palette) {
    final style = textStyle;
    if (style == null) return overrides;
    final color = switch (style) {
      ThemeColorTextStyle.highContrast => highContrastText(palette.page),
      ThemeColorTextStyle.soft => softTextColor(palette.text, palette.page),
    };
    return ThemeOverrides(text: ThemeColorState(enabled: true, color: color));
  }

  ThemeColorPreset copyWith({String? name, ThemeOverrides? overrides}) =>
      ThemeColorPreset(
        id: id,
        name: name ?? this.name,
        overrides: overrides ?? this.overrides,
        textStyle: textStyle,
        isBuiltIn: isBuiltIn,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    ...?themeOverridesToJson(overrides),
  };

  static ThemeColorPreset? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}'.trim();
    final name = '${raw['name'] ?? ''}'.trim();
    if (id.isEmpty || name.isEmpty) return null;
    final overrides = themeOverridesFromJson(raw);
    if (overrides == null || overrides.isEmpty) return null;
    return ThemeColorPreset(id: id, name: name, overrides: overrides);
  }
}

ThemeColorState? themeColorStateFromJson(Object? raw) {
  if (raw is! Map) return null;
  final enabled = raw['enabled'] == true;
  final color = raw['color'] is String
      ? parseHexColor(raw['color'] as String)
      : null;
  if (!enabled && color == null) return null;
  return ThemeColorState(enabled: enabled, color: color);
}

/// 兼容旧 themes.json 的 overrides 结构：只有分级颜色时自动打开字体色。
ThemeOverrides? themeOverridesFromJson(Object? raw) {
  if (raw is! Map) return null;
  final accent = themeColorStateFromJson(raw['accent']);
  var text = themeColorStateFromJson(raw['text']);
  final roles = <TextColorRole, Color>{};
  final rawRoles = raw['roles'];
  if (rawRoles is Map) {
    rawRoles.forEach((roleKey, roleValue) {
      TextColorRole? role;
      for (final item in TextColorRole.values) {
        if (item.name == '$roleKey') {
          role = item;
          break;
        }
      }
      if (role == null || roleValue is! String) return;
      final color = parseHexColor(roleValue);
      if (color != null) roles[role] = color;
    });
  }
  text ??= roles.isEmpty ? null : const ThemeColorState(enabled: true);
  if (accent == null && text == null && roles.isEmpty) return null;
  return ThemeOverrides(
    accent: accent ?? const ThemeColorState(enabled: false),
    text: text ?? const ThemeColorState(enabled: false),
    roles: roles,
  );
}

Map<String, Object>? themeOverridesToJson(ThemeOverrides overrides) {
  if (overrides.isEmpty) return null;
  return {
    if (overrides.accent.enabled || overrides.accent.color != null)
      'accent': {
        'enabled': overrides.accent.enabled,
        if (overrides.accent.color != null)
          'color': colorHex(overrides.accent.color!),
      },
    if (overrides.text.enabled || overrides.text.color != null)
      'text': {
        'enabled': overrides.text.enabled,
        if (overrides.text.color != null)
          'color': colorHex(overrides.text.color!),
      },
    if (overrides.roles.isNotEmpty)
      'roles': {
        for (final role in overrides.roles.entries)
          role.key.name: colorHex(role.value),
      },
  };
}

/// 内置全局主题色预设：强调色系列 + 动态文字风格系列。
final List<ThemeColorPreset> builtInThemeColorPresets = List.unmodifiable([
  for (var index = 0; index < accentPresets.length; index += 1)
    ThemeColorPreset(
      id: 'builtin-color-accent-$index',
      name: accentPresets[index].label,
      isBuiltIn: true,
      overrides: ThemeOverrides(
        accent: ThemeColorState(
          enabled: true,
          color: accentPresets[index].color,
        ),
      ),
    ),
  const ThemeColorPreset(
    id: 'builtin-color-high-contrast',
    name: '高对比',
    textStyle: ThemeColorTextStyle.highContrast,
    isBuiltIn: true,
  ),
  const ThemeColorPreset(
    id: 'builtin-color-soft',
    name: '柔和',
    textStyle: ThemeColorTextStyle.soft,
    isBuiltIn: true,
  ),
]);

ThemeColorPreset? builtInThemeColorPresetById(String id) {
  for (final preset in builtInThemeColorPresets) {
    if (preset.id == id) return preset;
  }
  return null;
}
