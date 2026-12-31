import 'package:material_ui/material_ui.dart';

import '../../../core/home/home_tile.dart';
import '../../motion/effects/motion_effect_kind.dart';
import '../../motion/events/motion_event.dart';
import '../../motion/recipe/motion_clip.dart';
import '../../motion/recipe/motion_recipe.dart';
import '../color_overrides.dart';
import '../app_theme.dart';
import '../theme_color_role.dart';
import '../theme_icons.dart';
import '../theme_resources.dart';

/// 当前主题 JSON 写出的格式标识。
const String themeJsonFormat = 'chengyu-theme';

/// 一套主题的色板与可调参数；内置主题和安装的 `.tooltheme` 共用这一层。
///
/// 主题只能改这里的值，不能执行任意样式。颜色 / 字体 / 间距 / 圆角 / 动效 /
/// 图标都可以被主题覆盖；布局结构仍由组件决定。
class ThemePalette {
  const ThemePalette({
    required this.id,
    required this.name,
    required this.page,
    required this.pageDot,
    required this.panel,
    required this.panelDot,
    required this.sunk,
    required this.sunkDot,
    required this.frame,
    required this.shade,
    required this.accent,
    required this.accentDark,
    required this.success,
    required this.danger,
    required this.text,
    required this.muted,
    required this.label,
    this.icon,
    required this.field,
    required this.fieldDot,
    required this.focus,
    this.family = 'FusionPixel',
    this.cell = 8,
    this.border = 2,
    this.shadow = 4,
    this.dense = false,
    this.fontScale = 1,
    this.kind = ThemeKind.day,
    this.radius = 0,
    this.flat = false,
    this.extraColors = const {},
    this.radii = const {},
    this.metrics = const {},
    this.motion = const {},
    this.motionEffects = const {},
    this.motionClips = const [],
    this.motionAssignments = const {},
    this.motionBindings = const {},
    this.backgroundMotion = const {},
    this.icons = const {},
    this.iconTint = const {},
    this.homeShapes = defaultHomeTileShapes,
    this.author,
    this.license,
    this.source,
  });

  final String id;
  final String name;
  final Color page;
  final Color pageDot;
  final Color panel;
  final Color panelDot;
  final Color sunk;
  final Color sunkDot;
  final Color frame;
  final Color shade;
  final Color accent;
  final Color accentDark;
  final Color success;
  final Color danger;
  final Color text;
  final Color muted;
  final Color label;

  /// 图标色；缺失时由 `label` 派生，用户也可以在本机单独覆盖。
  final Color? icon;

  final Color field;
  final Color fieldDot;
  final Color focus;
  final String family;
  final double cell;
  final double border;
  final double shadow;

  /// 紧凑字号：与 [fontScale] 相乘，只缩小字号，不改间距与控件尺寸。
  final bool dense;

  /// 字号缩放（密度参数）：非像素字体通常需要稍微放大。
  final double fontScale;

  /// 日间 / 夜间；缺失或空值由 [fromJson] 默认为日间。
  final ThemeKind kind;

  /// 圆角与扁平开关（少量密度参数，不能改布局）。
  final double radius;
  final bool flat;

  /// 额外颜色：`disabled` / `overlay` / `selection` / `scrollbar` / `divider`。
  final Map<String, Color> extraColors;

  /// 分类圆角：`panel` / `button` / `field` / `dialog` / `thumb` / `chip` /
  /// `segment` / `badge`；未覆盖时回落到 [radius]。
  final Map<String, double> radii;

  /// 尺寸覆盖：标量用 `num`，四边距用 `[left, top, right, bottom]`。
  final Map<String, Object> metrics;

  /// 动效：`fast` / `base` / `slow` / `toast`（毫秒）与曲线名。
  final Map<String, Object> motion;

  /// 事件动画配方：事件名 → `{effect, tier, duration, curve, steps, params}`。
  /// 旧主题包里的 `preset` 在导入时迁移为 `tier`。
  /// 未写的事件继承基础主题或默认配方；语义事件不能设为 `none`。
  final Map<String, Object> motionEffects;

  /// 主题自带的整体动画成品（可选）。
  final List<MotionClip> motionClips;

  /// 操作 → 整体动画成品 id（可选）。
  final Map<String, String> motionAssignments;

  /// 控件锚点 / `any.button` → 控件整体动画成品 id（可选）。
  final Map<String, String> motionBindings;

  /// 图标覆盖：默认 Material 图标名 → 目录中的另一个 Material 图标名。
  final Map<String, String> icons;

  /// 背景星点动效：stars / twinkle / speed / drift / minSize / maxSize /
  /// colors / glow。为空表示静态背景。
  final Map<String, Object> backgroundMotion;

  /// 图标是否用 UI 颜色着色；false 保留位图 / SVG 原色。`*` 为全局默认。
  final Map<String, bool> iconTint;

  /// 首页磁贴可用的外观形状；旧主题包缺省时使用默认四种。
  final List<HomeTileShape> homeShapes;

  final String? author;
  final String? license;
  final String? source;

  Map<String, dynamic> toJson() => {
    'version': 1,
    'format': themeJsonFormat,
    'id': id,
    'name': name,
    'family': family,
    'cell': cell,
    'border': border,
    'shadow': shadow,
    'dense': dense,
    'fontScale': fontScale,
    'mode': kind.label,
    'radius': radius,
    'flat': flat,
    'homeShapes': [for (final shape in homeShapes) shape.id],
    if (radii.isNotEmpty) 'radii': radii,
    if (metrics.isNotEmpty) 'metrics': metrics,
    if (motion.isNotEmpty) 'motion': motion,
    if (motionEffects.isNotEmpty) 'motionEffects': motionEffects,
    if (motionClips.isNotEmpty)
      'motionClips': [for (final clip in motionClips) clip.toJson()],
    if (motionAssignments.isNotEmpty) 'motionAssignments': motionAssignments,
    if (motionBindings.isNotEmpty) 'motionBindings': motionBindings,
    if (backgroundMotion.isNotEmpty) 'backgroundMotion': backgroundMotion,
    if (icons.isNotEmpty) 'icons': icons,
    if (iconTint.isNotEmpty) 'iconTint': iconTint,
    if (author != null) 'author': author,
    if (license != null) 'license': license,
    if (source != null) 'source': source,
    'colors': {
      'page': _hex(page),
      'pageDot': _hex(pageDot),
      'panel': _hex(panel),
      'panelDot': _hex(panelDot),
      'sunk': _hex(sunk),
      'sunkDot': _hex(sunkDot),
      'frame': _hex(frame),
      'shade': _hex(shade),
      'accent': _hex(accent),
      'accentDark': _hex(accentDark),
      'success': _hex(success),
      'danger': _hex(danger),
      'text': _hex(text),
      'muted': _hex(muted),
      'label': _hex(label),
      if (icon != null) 'icon': _hex(icon!),
      'field': _hex(field),
      'fieldDot': _hex(fieldDot),
      'focus': _hex(focus),
      for (final entry in extraColors.entries) entry.key: _hex(entry.value),
    },
  };

  /// 保留排版 / 尺寸 / 圆角 / 动效 / 图标等全部参数，只替换颜色层。
  /// 用于仿汽水音乐的封面取色：整体配色从封面主色重新派生。
  ThemePalette recolor({
    required Color page,
    required Color pageDot,
    required Color panel,
    required Color panelDot,
    required Color sunk,
    required Color sunkDot,
    required Color frame,
    required Color shade,
    required Color accent,
    required Color accentDark,
    required Color success,
    required Color danger,
    required Color text,
    required Color muted,
    required Color label,
    required Color icon,
    required Color field,
    required Color fieldDot,
    required Color focus,
    required Map<String, Color> extraColors,
    ThemeKind? kind,
  }) {
    return ThemePalette(
      id: id,
      name: name,
      page: page,
      pageDot: pageDot,
      panel: panel,
      panelDot: panelDot,
      sunk: sunk,
      sunkDot: sunkDot,
      frame: frame,
      shade: shade,
      accent: accent,
      accentDark: accentDark,
      success: success,
      danger: danger,
      text: text,
      muted: muted,
      label: label,
      icon: icon,
      field: field,
      fieldDot: fieldDot,
      focus: focus,
      family: family,
      cell: cell,
      border: border,
      shadow: shadow,
      dense: dense,
      fontScale: fontScale,
      kind: kind ?? this.kind,
      radius: radius,
      flat: flat,
      extraColors: extraColors,
      radii: radii,
      metrics: metrics,
      motion: motion,
      motionEffects: motionEffects,
      motionClips: motionClips,
      motionAssignments: motionAssignments,
      motionBindings: motionBindings,
      backgroundMotion: backgroundMotion,
      icons: icons,
      iconTint: iconTint,
      homeShapes: homeShapes,
      author: author,
      license: license,
      source: source,
    );
  }

  /// [base] 非空时表示 `extends`：缺失的字段全部继承基础主题。
  static ThemePalette? fromJson(Object? raw, {ThemePalette? base}) {
    if (raw is! Map) return null;
    final format = raw['format'];
    if (format != null && format != themeJsonFormat) {
      return null;
    }
    final colors = raw['colors'];
    if (colors != null && colors is! Map) return null;

    Color color(String key, Color? fallback) {
      final value = colors is Map ? colors[key] : null;
      if (value is String) {
        final parsed = _parseColor(value);
        if (parsed != null) return parsed;
        throw FormatException('颜色 $key 格式不正确');
      }
      if (fallback != null) return fallback;
      throw FormatException('缺少颜色 $key');
    }

    Color? optionalColor(String key, Color? fallback) {
      final value = colors is Map ? colors[key] : null;
      if (value is String) {
        final parsed = _parseColor(value);
        if (parsed != null) return parsed;
        throw FormatException('颜色 $key 格式不正确');
      }
      return fallback;
    }

    try {
      final id = '${raw['id'] ?? ''}'.trim();
      final name = '${raw['name'] ?? ''}'.trim();
      if (id.isEmpty || id == '.' || id == '..' || name.isEmpty) return null;
      final font = '${raw['font'] ?? ''}'.trim();
      final familyText =
          '${raw['family'] ?? base?.family ?? (font.isNotEmpty ? id : 'FusionPixel')}'
              .trim();
      final family = familyText.isEmpty ? 'FusionPixel' : familyText;

      double scalar(String key, double fallback) {
        final value = raw[key];
        return value is num ? value.toDouble() : fallback;
      }

      bool flag(String key, bool fallback) =>
          raw[key] is bool ? raw[key] as bool : fallback;

      final extraColors = <String, Color>{...?base?.extraColors};
      for (final key in const [
        'disabled',
        'overlay',
        'selection',
        'scrollbar',
        'divider',
        'playerBackground',
        'playerTopScrim',
        'playerBottomScrim',
        'playerSurface',
        'playerSurfaceAlt',
        'playerSheet',
        'playerForeground',
        'playerMuted',
        'playerTrack',
        'playerBuffered',
        'playerPlayed',
        'playerThumb',
        'playerSeekRange',
        'playerHud',
        'playerHudForeground',
        'playerError',
        'playerSeekBookmark',
        'playerAmbientScrim',
        'musicBackground',
        'musicBackgroundTop',
        'musicBackgroundMiddle',
        'musicBackgroundBottom',
        'musicGlow',
        'musicCard',
        'musicSurface',
        'musicSurfaceAlt',
        'musicSheet',
        'musicOutline',
        'musicForeground',
        'musicMuted',
        'musicTrack',
        'musicPlayed',
        'musicAccentSoft',
        'musicThumb',
        'musicPlayForeground',
        'musicPlayGlow',
        'musicDisc',
        'musicDiscGroove',
        'musicDiscRim',
        'musicArm',
        'musicArmWeight',
        'musicNoticeBackground',
        'musicNoticeForeground',
        'musicError',
        'musicShadow',
        'sodaBackground',
        'sodaBackgroundTop',
        'sodaBackgroundMiddle',
        'sodaBackgroundBottom',
        'sodaGlow',
        'sodaSurface',
        'sodaSurfaceAlt',
        'sodaSheet',
        'sodaOutline',
        'sodaForeground',
        'sodaMuted',
        'sodaTrack',
        'sodaPlayed',
        'sodaProgressTrack',
        'sodaProgressPlayed',
        'sodaProgressThumb',
        'sodaProgressThumbGlow',
        'sodaAccentSoft',
        'sodaThumb',
        'sodaPlayForeground',
        'sodaPlayGlow',
        'sodaNoticeBackground',
        'sodaNoticeForeground',
        'sodaError',
        'sodaShadow',
        'sodaLyricCurrent',
        'sodaLyricNext',
        'sodaTabEqualizer',
        'sodaTabEqualizerScrim',
      ]) {
        final value = colors is Map ? colors[key] : null;
        if (value is String) {
          final parsed = _parseColor(value);
          if (parsed != null) extraColors[key] = parsed;
        }
      }

      final radii = <String, double>{...?base?.radii};
      if (raw['radii'] is Map) {
        (raw['radii'] as Map).forEach((key, value) {
          if (value is num) radii['$key'] = value.toDouble();
        });
      }

      var homeShapes = <HomeTileShape>[
        ...(base?.homeShapes ?? defaultHomeTileShapes),
      ];
      final rawShapes = raw['homeShapes'];
      if (rawShapes != null) {
        if (rawShapes is! List) {
          throw const FormatException('homeShapes 必须是数组');
        }
        final parsedShapes = <HomeTileShape>[];
        for (final item in rawShapes) {
          final shape = item is String ? HomeTileShape.parse(item) : null;
          if (shape == null) {
            throw const FormatException('homeShapes 包含未知形状');
          }
          if (!parsedShapes.contains(shape)) parsedShapes.add(shape);
        }
        if (parsedShapes.isNotEmpty) homeShapes = parsedShapes;
      }

      final metrics = <String, Object>{...?base?.metrics};
      if (raw['metrics'] is Map) {
        (raw['metrics'] as Map).forEach((key, value) {
          if (value is num) {
            metrics['$key'] = value.toDouble();
          } else if (value is List &&
              value.isNotEmpty &&
              value.every((item) => item is num)) {
            metrics['$key'] = value
                .map((item) => (item as num).toDouble())
                .toList(growable: false);
          }
        });
      }

      final motion = <String, Object>{...?base?.motion};
      if (raw['motion'] is Map) {
        (raw['motion'] as Map).forEach((key, value) {
          if (value is num) {
            motion['$key'] = value;
          } else if (value is String && value.trim().isNotEmpty) {
            motion['$key'] = value.trim();
          }
        });
      }

      // 动画配方按事件逐个覆盖：子主题写了的事件替换，没写的继承基础主题。
      final motionEffects = <String, Object>{...?base?.motionEffects};
      if (raw['motionEffects'] is Map) {
        (raw['motionEffects'] as Map).forEach((key, value) {
          final name = '$key'.trim();
          if (name.isEmpty || value is! Map) return;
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
          // 兼容旧主题包：preset 字段迁移为 tier，导出时只写 tier。
          if (entry.containsKey('preset')) {
            final legacy = entry.remove('preset');
            if (legacy != null) entry.putIfAbsent('tier', () => legacy);
          }
          motionEffects[name] = entry;
        });
      }

      final motionClips = <MotionClip>[...?base?.motionClips];
      if (raw['motionClips'] is List) {
        for (final item in raw['motionClips'] as List) {
          final clip = MotionClip.fromJson(item);
          if (clip == null) continue;
          final index = motionClips.indexWhere((old) => old.id == clip.id);
          if (index >= 0) {
            motionClips[index] = clip;
          } else {
            motionClips.add(clip);
          }
        }
      }
      final motionAssignments = <String, String>{...?base?.motionAssignments};
      if (raw['motionAssignments'] is Map) {
        (raw['motionAssignments'] as Map).forEach((key, value) {
          final name = '$key'.trim();
          if (name.isEmpty || value is! String || value.trim().isEmpty) return;
          motionAssignments[name] = value.trim();
        });
      }
      final motionBindings = <String, String>{...?base?.motionBindings};
      if (raw['motionBindings'] is Map) {
        (raw['motionBindings'] as Map).forEach((key, value) {
          final name = '$key'.trim();
          if (name.isEmpty || value is! String || value.trim().isEmpty) return;
          motionBindings[name] = value.trim();
        });
      }

      final icons = <String, String>{...?base?.icons};
      if (raw['icons'] is Map) {
        (raw['icons'] as Map).forEach((key, value) {
          if (value is String && value.trim().isNotEmpty) {
            icons['$key'] = value.trim();
          }
        });
      }

      final backgroundMotion = <String, Object>{...?base?.backgroundMotion};
      if (raw['backgroundMotion'] is Map) {
        (raw['backgroundMotion'] as Map).forEach((key, value) {
          if (value is num) {
            backgroundMotion['$key'] = value.toDouble();
          } else if (value is String && value.trim().isNotEmpty) {
            backgroundMotion['$key'] = value.trim();
          } else if (value is List) {
            backgroundMotion['$key'] = [
              for (final item in value)
                if (item is num) item.toDouble() else if (item is String) item,
            ];
          }
        });
      }

      final iconTint = <String, bool>{...?base?.iconTint};
      if (raw['iconTint'] is bool) {
        iconTint['*'] = raw['iconTint'] as bool;
      } else if (raw['iconTint'] is Map) {
        (raw['iconTint'] as Map).forEach((key, value) {
          if (value is bool) iconTint['$key'] = value;
        });
      }

      final kind = raw['mode'] == null
          ? (base?.kind ?? ThemeKind.day)
          : _parseKind(raw['mode']);

      String? meta(String key, String? fallback) {
        final value = raw[key];
        if (value is String && value.trim().isNotEmpty) return value.trim();
        return fallback;
      }

      return ThemePalette(
        id: id,
        name: name,
        page: color('page', base?.page),
        pageDot: color('pageDot', base?.pageDot),
        panel: color('panel', base?.panel),
        panelDot: color('panelDot', base?.panelDot),
        sunk: color('sunk', base?.sunk),
        sunkDot: color('sunkDot', base?.sunkDot),
        frame: color('frame', base?.frame),
        shade: color('shade', base?.shade),
        accent: color('accent', base?.accent),
        accentDark: color('accentDark', base?.accentDark),
        success: color('success', base?.success),
        danger: color('danger', base?.danger),
        text: color('text', base?.text),
        muted: color('muted', base?.muted),
        label: color('label', base?.label),
        icon: optionalColor('icon', base?.icon),
        field: color('field', base?.field),
        fieldDot: color('fieldDot', base?.fieldDot),
        focus: color('focus', base?.focus),
        family: family,
        cell: scalar('cell', base?.cell ?? 8),
        border: scalar('border', base?.border ?? 2),
        shadow: scalar('shadow', base?.shadow ?? 4),
        dense: flag('dense', base?.dense ?? false),
        fontScale: scalar('fontScale', base?.fontScale ?? 1),
        kind: kind,
        radius: scalar('radius', base?.radius ?? 0),
        flat: flag('flat', base?.flat ?? false),
        extraColors: extraColors,
        radii: radii,
        metrics: metrics,
        motion: motion,
        motionEffects: motionEffects,
        motionClips: motionClips,
        motionAssignments: motionAssignments,
        motionBindings: motionBindings,
        backgroundMotion: backgroundMotion,
        icons: icons,
        iconTint: iconTint,
        homeShapes: homeShapes,
        author: meta('author', base?.author),
        license: meta('license', base?.license),
        source: meta('source', base?.source),
      );
    } catch (_) {
      return null;
    }
  }
}

ThemeKind _parseKind(Object? raw) {
  final text = '${raw ?? ''}'.trim();
  // 没有该字段或没有赋值：默认日间主题。
  if (text.isEmpty) return ThemeKind.day;
  final parsed = ThemeKind.parse(text);
  if (parsed == null) {
    throw const FormatException('mode 只能是「日间」或「夜间」');
  }
  return parsed;
}

class PaletteTheme implements AppTheme {
  const PaletteTheme(
    this.palette, {
    this.resources = const ThemeResources(),
    this.accentOverride,
    this.textOverride,
    this.textRoleOverrides = const {},
  });

  final ThemePalette palette;

  /// 主题包携带的字体 / 背景 / 预览 / 图标字节。
  final ThemeResources resources;

  /// 用户在本机覆盖的主题色；null 表示使用 [palette] 自带的强调色。
  /// 只影响 token，不写回 [palette]，导出主题包时仍是作者原色。
  final Color? accentOverride;

  /// 用户在本机覆盖的字体色；其余文字角色按比例向页面底色派生。
  final Color? textOverride;

  /// 用户在本机单独覆盖的颜色角色；空表示全部跟随整体 / 主题原色。
  final Map<TextColorRole, Color> textRoleOverrides;

  @override
  String get id => palette.id;

  @override
  String get name => palette.name;

  @override
  ThemeKind get kind => palette.kind;

  @override
  ThemeTokens get tokens => buildTokens(
    palette,
    resources: resources,
    accentOverride: accentOverride,
    textOverride: textOverride,
    textRoleOverrides: textRoleOverrides,
  );
}

String _hex(Color color) {
  final value = color.toARGB32();
  return '#${value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
}

Color? _parseColor(String value) {
  final text = value.trim().replaceFirst('#', '');
  if (text.length == 6) return Color(int.parse('FF$text', radix: 16));
  if (text.length == 8) return Color(int.parse(text, radix: 16));
  return null;
}

/// 由色板推导完整 token；所有主题共享同一套排版 / 间距规则，
/// 但尺寸、圆角、动效、图标都可以被 `metrics` / `radii` / `motion` / `icons` 覆盖。
ThemeTokens buildTokens(
  ThemePalette palette, {
  ThemeResources resources = const ThemeResources(),
  Color? accentOverride,
  Color? textOverride,
  Map<TextColorRole, Color> textRoleOverrides = const {},
}) {
  final scale = (palette.dense ? 0.92 : 1.0) * palette.fontScale;
  final family = palette.family;
  final border = palette.border;
  final shadow = palette.shadow;

  final accent = accentOverride ?? palette.accent;
  final accentDark = accentOverride == null
      ? palette.accentDark
      : deriveAccentDark(accent);
  // 主题原本就用强调色做焦点框时，主题色也一起接管；像像素主题那种
  // 独立的青色焦点框保持原样，避免把双色主题改成单色。
  final focus = accentOverride == null || !_focusTracksAccent(palette)
      ? palette.focus
      : accent;
  final selection = accentOverride == null
      ? (palette.extraColors['selection'] ?? accent.withValues(alpha: 0.28))
      : accent.withValues(alpha: 0.28);

  final text = textOverride ?? palette.text;
  final label = textOverride == null
      ? palette.label
      : deriveTextRole(
          text: textOverride,
          page: palette.page,
          mix: 0.18,
          minContrast: 2.5,
        );
  final muted = textOverride == null
      ? palette.muted
      : deriveTextRole(
          text: textOverride,
          page: palette.page,
          mix: 0.42,
          minContrast: 2.0,
        );
  final disabledBase = palette.extraColors['disabled'] ?? palette.muted;
  final disabled = textOverride == null
      ? disabledBase
      : deriveTextRole(
          text: textOverride,
          page: palette.page,
          mix: 0.64,
          minContrast: 0,
        );

  Color roleColor(TextColorRole role, Color fallback) =>
      textRoleOverrides[role] ?? fallback;
  final displayColor = roleColor(TextColorRole.display, text);
  final headingColor = roleColor(TextColorRole.heading, text);
  final labelTextColor = roleColor(TextColorRole.label, text);
  final bodyColor = roleColor(TextColorRole.body, text);
  final captionColor = roleColor(TextColorRole.caption, muted);
  final iconColor = roleColor(TextColorRole.icon, palette.icon ?? label);
  final microColor = roleColor(TextColorRole.micro, label);

  double metric(String key, double fallback) {
    final value = palette.metrics[key];
    return value is num ? value.toDouble() : fallback;
  }

  EdgeInsets edgeInsets(String key, EdgeInsets fallback) {
    final value = palette.metrics[key];
    if (value is num) return EdgeInsets.all(value.toDouble());
    if (value is List<double> && value.length == 4) {
      return EdgeInsets.fromLTRB(value[0], value[1], value[2], value[3]);
    }
    if (value is List && value.length == 4 && value.every((e) => e is num)) {
      return EdgeInsets.fromLTRB(
        (value[0] as num).toDouble(),
        (value[1] as num).toDouble(),
        (value[2] as num).toDouble(),
        (value[3] as num).toDouble(),
      );
    }
    return fallback;
  }

  double radiusOf(String key) => palette.radii[key] ?? palette.radius;
  double radiusOr(String key, double fallback) =>
      palette.radii[key] ?? fallback;

  Duration duration(String key, int fallback) => Duration(
    milliseconds: (palette.motion[key] as num?)?.toInt() ?? fallback,
  );

  Curve curve(String key, Curve fallback) =>
      _parseCurve('${palette.motion[key] ?? ''}') ?? fallback;

  TextStyle style(
    double size,
    Color color, {
    double height = 1.2,
    double letterSpacing = 0,
    FontWeight weight = FontWeight.w400,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size * scale,
    height: height,
    letterSpacing: letterSpacing == 0 ? null : letterSpacing,
    fontWeight: weight,
    color: color,
  );

  final pagePadding = edgeInsets(
    'pagePadding',
    const EdgeInsets.fromLTRB(16, 24, 20, 24),
  );
  final panelPadding = edgeInsets('panelPadding', const EdgeInsets.all(14));
  final wellPadding = edgeInsets(
    'wellPadding',
    const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
  );

  final fastDuration = duration('fast', 120);
  final baseDuration = duration('base', 200);
  final standardCurve = curve('standard', Curves.easeOutCubic);
  Object? eventRaw(MotionEvent event) {
    if (event == MotionEvent.backgroundAmbient) {
      final explicit = palette.motionEffects[event.key];
      if (explicit != null) {
        // 旧主题包只改了 backgroundMotion，新包只在 backgroundAmbient 里调
        // 档位 / 步进而没有写 effect 时，仍视为启用星点。
        if (explicit is Map &&
            !explicit.containsKey('effect') &&
            palette.backgroundMotion.isNotEmpty) {
          return <String, Object>{
            ...explicit.cast<String, Object>(),
            'effect': 'starfield',
          };
        }
        return explicit;
      }
      // 兼容旧主题包：只写了 backgroundMotion 时等价于启用星点事件。
      if (palette.backgroundMotion.isNotEmpty) {
        return const <String, Object>{'effect': 'starfield'};
      }
      return null;
    }
    return palette.motionEffects[event.key];
  }

  final recipes = <MotionEvent, MotionRecipe>{
    for (final event in MotionEvent.values)
      event: resolveMotionRecipe(
        event,
        eventRaw(event),
        fast: fastDuration,
        base: baseDuration,
        standard: standardCurve,
      ),
  };

  return ThemeTokens(
    colors: AppColors(
      page: palette.page,
      pageDot: palette.pageDot,
      panel: palette.panel,
      panelDot: palette.panelDot,
      sunk: palette.sunk,
      sunkDot: palette.sunkDot,
      frame: palette.frame,
      shade: palette.shade,
      accent: accent,
      accentDark: accentDark,
      success: palette.success,
      danger: palette.danger,
      text: text,
      muted: muted,
      label: label,
      icon: iconColor,
      field: palette.field,
      fieldDot: palette.fieldDot,
      focus: focus,
      disabled: disabled,
      overlay: palette.extraColors['overlay'] ?? const Color(0x8A000000),
      selection: selection,
      scrollbar: palette.extraColors['scrollbar'] ?? palette.muted,
      divider: palette.extraColors['divider'] ?? palette.shade,
    ),
    type: AppType(
      family: family,
      display: style(
        28,
        displayColor,
        letterSpacing: 3,
        weight: FontWeight.w700,
      ),
      heading: style(
        16,
        headingColor,
        letterSpacing: 1.2,
        weight: FontWeight.w700,
      ),
      label: style(
        13,
        labelTextColor,
        height: 1.35,
        letterSpacing: 0.3,
        weight: FontWeight.w500,
      ),
      body: style(12, bodyColor, height: 1.5),
      caption: style(11, captionColor, height: 1.6),
      button: style(12, bodyColor, height: 1.4),
      micro: style(10, microColor),
    ),
    tabBar: AppTabBarTokens(
      label: style(14, muted, height: 1.2, weight: FontWeight.w600),
      selectedLabel: style(16, text, height: 1.2, weight: FontWeight.w700),
    ),
    metrics: AppMetrics(
      border: border,
      shadow: shadow,
      bracket: metric('bracket', 10),
      cell: palette.cell,
      xs: metric('xs', 4),
      sm: metric('sm', 6),
      md: metric('md', 10),
      lg: metric('lg', 16),
      xl: metric('xl', 22),
      pagePadding: pagePadding,
      buttonHeight: metric('buttonHeight', 36),
      fieldHeight: metric('fieldHeight', 32),
      iconSmall: metric('iconSmall', 14),
      icon: metric('icon', 18),
      iconGap: metric('iconGap', 5),
      progressHeight: metric('progressHeight', 8),
      coverThumb: metric('coverThumb', 88),
      historyThumb: metric('historyThumb', 56),
      indexBarWidth: metric('indexBarWidth', 18),
      indexBubbleSize: metric('indexBubbleSize', 72),
      indexBubbleGap: metric('indexBubbleGap', 44),
      tabBarHeight: metric('tabBarHeight', 52),
      tabBarCoverSize: metric('tabBarCoverSize', 22),
      tabBarCoverGap: metric('tabBarCoverGap', 5),
      quickButton: metric('quickButton', 40),
      selectAllButton: metric('selectAllButton', 68),
      homeHeaderHeight: metric('homeHeaderHeight', 48),
      homeTabIndicatorWidth: metric('homeTabIndicatorWidth', 28),
      homeTabIndicatorHeight: metric('homeTabIndicatorHeight', 3),
      menuWidth: metric('menuWidth', 20),
      menuLineHeight: metric('menuLineHeight', 2),
      menuLineGap: metric('menuLineGap', 4),
      homeGridGap: metric('homeGridGap', 12),
      homeTileCut: metric('homeTileCut', 10),
      drawerWidth: metric('drawerWidth', 300),
      popoverWidth: metric('popoverWidth', 280),
      popoverMaxHeight: metric('popoverMaxHeight', 440),
      colorLabelWidth: metric('colorLabelWidth', 84),
      panelPadding: panelPadding,
      wellPadding: wellPadding,
      actionButtonHeight: metric('actionButtonHeight', 56),
      radius: palette.radius,
      radiusPanel: radiusOf('panel'),
      radiusButton: radiusOf('button'),
      radiusField: radiusOf('field'),
      radiusDialog: radiusOf('dialog'),
      radiusThumb: radiusOf('thumb'),
      radiusChip: radiusOf('chip'),
      radiusSegment: radiusOr('segment', palette.radius * 0.55),
      radiusBadge: radiusOr('badge', palette.radius * 0.3),
      radiusTabCover: radiusOr('tabCover', 5),
      radiusHomeTile: radiusOf('homeTile'),
      disabledOpacity: metric('disabledOpacity', 0.6),
      flat: palette.flat,
    ),
    patterns: AppPatterns(
      page: AppPattern(
        base: palette.page,
        dot: palette.pageDot,
        cell: palette.cell,
        image: resources.backgroundBytes,
        svg: resources.backgroundSvgBytes,
      ),
      panel: AppPattern(
        base: palette.panel,
        dot: palette.panelDot,
        cell: palette.cell,
      ),
      sunk: AppPattern(
        base: palette.sunk,
        dot: palette.sunkDot,
        cell: palette.cell,
      ),
      field: AppPattern(
        base: palette.field,
        dot: palette.fieldDot,
        cell: palette.cell,
      ),
    ),
    backgroundMotion: _backdropMotion(
      palette,
      enabled: _isAmbientEffect(recipes[MotionEvent.backgroundAmbient]?.effect),
    ),
    motion: AppMotion(
      fast: fastDuration,
      base: baseDuration,
      slow: duration('slow', 320),
      standard: standardCurve,
      emphasized: curve('emphasized', Curves.easeOutBack),
      toast: duration('toast', 3000),
      recipes: Map.unmodifiable(recipes),
      clips: List.unmodifiable(palette.motionClips),
      assignments: Map.unmodifiable(palette.motionAssignments),
      bindings: Map.unmodifiable(palette.motionBindings),
    ),
    icons: AppIcons.resolve(
      palette.icons,
      resources.iconBytes,
      svgBytes: resources.iconSvgBytes,
      tint: palette.iconTint,
    ),
    player: AppPlayerTokens(
      background:
          palette.extraColors['playerBackground'] ?? const Color(0xFF000000),
      topScrim:
          palette.extraColors['playerTopScrim'] ?? const Color(0xE6000000),
      bottomScrim:
          palette.extraColors['playerBottomScrim'] ?? const Color(0xF2000000),
      surface: palette.extraColors['playerSurface'] ?? const Color(0xCC0B0B12),
      surfaceAlt:
          palette.extraColors['playerSurfaceAlt'] ?? const Color(0xFF20202E),
      sheet: palette.extraColors['playerSheet'] ?? const Color(0xF214141D),
      foreground:
          palette.extraColors['playerForeground'] ?? const Color(0xFFFFFFFF),
      muted: palette.extraColors['playerMuted'] ?? const Color(0xFFC8C8D8),
      track: palette.extraColors['playerTrack'] ?? const Color(0x66FFFFFF),
      buffered:
          palette.extraColors['playerBuffered'] ?? const Color(0xB3FFFFFF),
      played: palette.extraColors['playerPlayed'] ?? const Color(0xFFFFFFFF),
      thumb: palette.extraColors['playerThumb'] ?? const Color(0xFFFFFFFF),
      hudBackground:
          palette.extraColors['playerHud'] ?? const Color(0xB3000000),
      hudForeground:
          palette.extraColors['playerHudForeground'] ?? const Color(0xFFFFFFFF),
      error: palette.extraColors['playerError'] ?? const Color(0xFFFF8A8F),
      seekRange:
          palette.extraColors['playerSeekRange'] ?? const Color(0xFF8E8E93),
      seekBookmark:
          palette.extraColors['playerSeekBookmark'] ?? const Color(0xFFFFD54F),
      ambientScrim:
          palette.extraColors['playerAmbientScrim'] ?? const Color(0x8A000000),
    ),
    music: _buildMusicTokens(
      palette,
      accent: accent,
      accentDark: accentDark,
      text: text,
      muted: muted,
      label: label,
    ),
    soda: _buildSodaTokens(
      palette,
      accent: accent,
      text: text,
      muted: muted,
      label: label,
    ),
    homeShapes: List.unmodifiable(
      palette.homeShapes.isEmpty ? defaultHomeTileShapes : palette.homeShapes,
    ),
  );
}

/// 音乐播放器 token：日间主题为柔和浅色渐变，夜间主题为带主题色倾向的深色，
/// 不读取封面动态取色；主题包可用 `music*` 额外键覆盖。
AppMusicPlayerTokens _buildMusicTokens(
  ThemePalette palette, {
  required Color accent,
  required Color accentDark,
  required Color text,
  required Color muted,
  required Color label,
}) {
  final dark = palette.kind == ThemeKind.night;
  final page = palette.page;
  final panel = palette.panel;
  final topStrength = dark ? 0.14 : 0.22;
  final middleStrength = dark ? 0.06 : 0.08;
  final backgroundTop = dark
      ? Color.alphaBlend(accent.withValues(alpha: topStrength), panel)
      : Color.alphaBlend(accent.withValues(alpha: topStrength), page);
  final middleBase = dark ? Color.lerp(page, panel, 0.6)! : page;
  final backgroundMiddle = Color.alphaBlend(
    accent.withValues(alpha: middleStrength),
    middleBase,
  );
  final backgroundBottom = dark ? Color.lerp(page, panel, 0.45)! : page;
  final disc = dark
      ? Color.alphaBlend(accent.withValues(alpha: 0.30), panel)
      : Color.alphaBlend(accent.withValues(alpha: 0.38), page);
  final discGroove = dark
      ? Color.alphaBlend(accent.withValues(alpha: 0.40), disc)
      : Color.alphaBlend(accentDark.withValues(alpha: 0.28), disc);
  final discRim = dark
      ? Color.lerp(disc, text, 0.24)!
      : Color.lerp(disc, page, 0.42)!;
  final surface = dark
      ? Color.alphaBlend(panel.withValues(alpha: 0.82), backgroundTop)
      : Color.alphaBlend(panel.withValues(alpha: 0.72), page);
  final outline = dark
      ? Color.alphaBlend(palette.frame.withValues(alpha: 0.55), panel)
      : palette.frame;
  final track = dark
      ? Color.alphaBlend(palette.frame.withValues(alpha: 0.55), panel)
      : palette.frame;
  final arm = Color.alphaBlend(text.withValues(alpha: 0.55), panel);
  final armWeight = Color.alphaBlend(accent.withValues(alpha: 0.72), panel);
  final noticeBackground = Color.alphaBlend(
    accent.withValues(alpha: 0.12),
    dark ? panel : page,
  );

  Color pick(String key, Color fallback) =>
      palette.extraColors['music$key'] ?? fallback;

  final played = pick('Played', accent);
  final accentSoft = pick(
    'AccentSoft',
    Color.alphaBlend(
      accent.withValues(alpha: dark ? 0.18 : 0.12),
      dark ? panel : page,
    ),
  );
  final playForeground = pick(
    'PlayForeground',
    played.computeLuminance() > 0.5
        ? const Color(0xFF000000)
        : const Color(0xFFFFFFFF),
  );
  final playGlow = pick(
    'PlayGlow',
    accent.withValues(alpha: dark ? 0.34 : 0.28),
  );

  return AppMusicPlayerTokens(
    background: pick('Background', backgroundBottom),
    backgroundTop: pick('BackgroundTop', backgroundTop),
    backgroundMiddle: pick('BackgroundMiddle', backgroundMiddle),
    backgroundBottom: pick('BackgroundBottom', backgroundBottom),
    glow: pick('Glow', accent.withValues(alpha: dark ? 0.18 : 0.16)),
    card: pick('Card', panel.withValues(alpha: dark ? 0.55 : 0.46)),
    surface: pick('Surface', surface),
    surfaceAlt: pick('SurfaceAlt', dark ? palette.field : palette.sunk),
    sheet: pick('Sheet', panel),
    outline: pick('Outline', outline),
    foreground: pick('Foreground', text),
    muted: pick('Muted', muted),
    track: pick('Track', track),
    played: played,
    accentSoft: accentSoft,
    thumb: pick('Thumb', accent),
    playForeground: playForeground,
    playGlow: playGlow,
    disc: pick('Disc', disc),
    discGroove: pick('DiscGroove', discGroove),
    discRim: pick('DiscRim', discRim),
    arm: pick('Arm', arm),
    armWeight: pick('ArmWeight', armWeight),
    noticeBackground: pick('NoticeBackground', noticeBackground),
    noticeForeground: pick('NoticeForeground', label),
    error: pick('Error', palette.danger),
    shadow: pick('Shadow', palette.shade),
  );
}

/// 仿汽水音乐播放器 token：与经典模式分开配色，强调色氛围更浓，
/// 同样不读取封面动态取色；主题包可用 `soda*` 额外键覆盖。
AppSodaPlayerTokens _buildSodaTokens(
  ThemePalette palette, {
  required Color accent,
  required Color text,
  required Color muted,
  required Color label,
}) {
  final dark = palette.kind == ThemeKind.night;
  final page = palette.page;
  final panel = palette.panel;
  final topStrength = dark ? 0.28 : 0.30;
  final middleStrength = dark ? 0.12 : 0.12;
  final backgroundTop = Color.alphaBlend(
    accent.withValues(alpha: topStrength),
    dark ? panel : page,
  );
  final middleBase = dark ? Color.lerp(page, panel, 0.7)! : page;
  final backgroundMiddle = Color.alphaBlend(
    accent.withValues(alpha: middleStrength),
    middleBase,
  );
  final backgroundBottom = dark ? Color.lerp(page, panel, 0.35)! : page;
  final surface = dark
      ? Color.alphaBlend(panel.withValues(alpha: 0.86), backgroundTop)
      : Color.alphaBlend(panel.withValues(alpha: 0.78), page);
  final outline = dark
      ? Color.alphaBlend(palette.frame.withValues(alpha: 0.6), panel)
      : palette.frame;
  final track = dark
      ? Color.alphaBlend(palette.frame.withValues(alpha: 0.5), panel)
      : palette.frame;
  final noticeBackground = Color.alphaBlend(
    accent.withValues(alpha: dark ? 0.18 : 0.16),
    dark ? panel : page,
  );

  Color pick(String key, Color fallback) =>
      palette.extraColors['soda$key'] ?? fallback;

  final played = pick('Played', accent);
  final accentSoft = pick(
    'AccentSoft',
    Color.alphaBlend(
      accent.withValues(alpha: dark ? 0.24 : 0.18),
      dark ? panel : page,
    ),
  );
  final playForeground = pick(
    'PlayForeground',
    played.computeLuminance() > 0.5
        ? const Color(0xFF000000)
        : const Color(0xFFFFFFFF),
  );
  final playGlow = pick(
    'PlayGlow',
    accent.withValues(alpha: dark ? 0.40 : 0.30),
  );
  final foreground = pick('Foreground', text);
  final mutedColor = pick('Muted', muted);
  final progressTrack = pick(
    'ProgressTrack',
    foreground.withValues(alpha: 0.28),
  );
  final progressPlayed = pick('ProgressPlayed', foreground);
  final progressThumb = pick('ProgressThumb', foreground);
  final progressThumbGlow = pick('ProgressThumbGlow', const Color(0x00000000));
  final lyricScale = (palette.dense ? 0.92 : 1.0) * palette.fontScale;
  double lyricMetric(String key, double fallback) {
    final value = palette.metrics[key];
    return value is num ? value.toDouble() : fallback;
  }

  FontWeight lyricWeight(String key, int fallback) {
    final value = lyricMetric(key, fallback.toDouble()).round();
    final index = ((value ~/ 100) - 1).clamp(0, 8);
    return FontWeight.values[index];
  }

  final lyricLineHeight = lyricMetric('sodaLyricLineHeight', 1.35);
  final lyricLetterSpacing = lyricMetric('sodaLyricLetterSpacing', 0.2);
  final lyricCurrentColor = pick(
    'LyricCurrent',
    foreground.withValues(alpha: 0.92),
  );
  final lyricNextColor = pick('LyricNext', mutedColor.withValues(alpha: 0.88));
  TextStyle lyricStyle(double size, FontWeight weight, Color color) =>
      TextStyle(
        fontFamily: palette.family,
        fontSize: size * lyricScale,
        height: lyricLineHeight,
        letterSpacing: lyricLetterSpacing == 0 ? null : lyricLetterSpacing,
        fontWeight: weight,
        color: color,
      );

  return AppSodaPlayerTokens(
    lyric: AppSodaLyricTokens(
      currentStyle: lyricStyle(
        lyricMetric('sodaLyricCurrentSize', 16),
        lyricWeight('sodaLyricCurrentWeight', 500),
        lyricCurrentColor,
      ),
      nextStyle: lyricStyle(
        lyricMetric('sodaLyricNextSize', 15),
        lyricWeight('sodaLyricNextWeight', 400),
        lyricNextColor,
      ),
    ),
    background: pick('Background', backgroundBottom),
    backgroundTop: pick('BackgroundTop', backgroundTop),
    backgroundMiddle: pick('BackgroundMiddle', backgroundMiddle),
    backgroundBottom: pick('BackgroundBottom', backgroundBottom),
    glow: pick('Glow', accent.withValues(alpha: dark ? 0.24 : 0.20)),
    surface: pick('Surface', surface),
    surfaceAlt: pick('SurfaceAlt', dark ? palette.field : palette.sunk),
    sheet: pick('Sheet', panel),
    outline: pick('Outline', outline),
    foreground: foreground,
    muted: mutedColor,
    track: pick('Track', track),
    played: played,
    progressTrack: progressTrack,
    progressPlayed: progressPlayed,
    progressThumb: progressThumb,
    progressThumbGlow: progressThumbGlow,
    progressTouchHeight: lyricMetric('sodaProgressTouchHeight', 26),
    accentSoft: accentSoft,
    thumb: pick('Thumb', accent),
    playForeground: playForeground,
    playGlow: playGlow,
    noticeBackground: pick('NoticeBackground', noticeBackground),
    noticeForeground: pick('NoticeForeground', label),
    error: pick('Error', palette.danger),
    shadow: pick('Shadow', palette.shade),
    tabPlaySize: lyricMetric('sodaTabPlaySize', 52),
    tabPlayStroke: lyricMetric('sodaTabPlayStroke', 2.5),
    tabPlayIconSize: lyricMetric('sodaTabPlayIconSize', 30),
    actionIconSize: lyricMetric('sodaActionIconSize', 32),
    actionButtonSize: lyricMetric('sodaActionButtonSize', 48),
    actionGap: lyricMetric('sodaActionGap', 20),
    tabEqualizerBarWidth: lyricMetric('sodaTabEqualizerBarWidth', 2),
    tabEqualizerGap: lyricMetric('sodaTabEqualizerGap', 2),
    tabEqualizerMinHeight: lyricMetric('sodaTabEqualizerMinHeight', 4),
    tabEqualizerMaxHeight: lyricMetric('sodaTabEqualizerMaxHeight', 11),
    tabEqualizerPeriod: Duration(
      milliseconds: lyricMetric('sodaTabEqualizerPeriod', 1100).round(),
    ),
    tabEqualizerColor: pick('TabEqualizer', const Color(0xFFFFFFFF)),
    tabEqualizerScrim: pick('TabEqualizerScrim', const Color(0x59000000)),
  );
}

/// 主题原本的焦点框是否跟随强调色。
bool _focusTracksAccent(ThemePalette palette) {
  final accent = HSLColor.fromColor(palette.accent);
  final focus = HSLColor.fromColor(palette.focus);
  if (accent.saturation < 0.12 || focus.saturation < 0.12) return false;
  final raw = (accent.hue - focus.hue).abs() % 360;
  final distance = raw > 180 ? 360 - raw : raw;
  return distance <= 30 && (accent.saturation - focus.saturation).abs() < 0.35;
}

bool _isAmbientEffect(MotionEffectKind? effect) {
  if (effect == null || effect == MotionEffectKind.none) return false;
  return motionEffectDrivers[effect]?.contains(MotionDriver.ambient) ?? false;
}

AppBackdropMotion? _backdropMotion(
  ThemePalette palette, {
  required bool enabled,
}) {
  if (!enabled) return null;
  final raw = palette.backgroundMotion;
  double number(String key, double fallback) {
    final value = raw[key];
    return value is num ? value.toDouble() : fallback;
  }

  int seed() {
    var hash = 0x811c9dc5;
    for (final unit in palette.id.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }

  final stars = number('stars', 120).round().clamp(1, 400);
  final colors = <Color>[];
  final rawColors = raw['colors'];
  if (rawColors is List) {
    for (final item in rawColors) {
      if (item is! String) continue;
      final parsed = _parseColor(item);
      if (parsed != null) colors.add(parsed);
    }
  }
  if (colors.isEmpty) colors.add(const Color(0xFFFFFFFF));
  final minSize = number('minSize', 0.8);
  final maxSize = number('maxSize', 2.4);
  return AppBackdropMotion(
    stars: stars,
    twinkle: number('twinkle', 0.6).clamp(0.0, 1.0),
    speed: number('speed', 1).clamp(0.1, 4.0),
    drift: number('drift', 0.06).clamp(0.0, 0.5),
    minSize: minSize <= 0 ? 0.6 : minSize,
    maxSize: maxSize < minSize ? minSize : maxSize,
    colors: List.unmodifiable(colors),
    glow: number('glow', 0.35).clamp(0.0, 1.0),
    seed: seed(),
  );
}

Curve? _parseCurve(String name) => parseMotionCurve(name);
