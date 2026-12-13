import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';

/// 一套主题的色板配置；内置主题和安装的 `.tooltheme` 共用这一层。
///
/// 主题只能改这里的色板与少量密度参数，不能执行任意样式：
/// 字号、间距、描边都由代码推导，页面永远只读 [ThemeTokens]。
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

  Map<String, dynamic> toJson() => {
    'version': 1,
    'format': 'toolbox-theme',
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
      'field': _hex(field),
      'fieldDot': _hex(fieldDot),
      'focus': _hex(focus),
    },
  };

  static ThemePalette? fromJson(Object? raw) {
    if (raw is! Map) return null;
    if (raw['format'] != null && raw['format'] != 'toolbox-theme') return null;
    final colors = raw['colors'];
    if (colors is! Map) return null;
    Color color(String key) {
      final value = colors[key];
      if (value is! String) throw FormatException('缺少颜色 $key');
      return _parseColor(value)!;
    }

    try {
      final id = '${raw['id'] ?? ''}'.trim();
      final name = '${raw['name'] ?? ''}'.trim();
      if (id.isEmpty || name.isEmpty) return null;
      return ThemePalette(
        id: id,
        name: name,
        page: color('page'),
        pageDot: color('pageDot'),
        panel: color('panel'),
        panelDot: color('panelDot'),
        sunk: color('sunk'),
        sunkDot: color('sunkDot'),
        frame: color('frame'),
        shade: color('shade'),
        accent: color('accent'),
        accentDark: color('accentDark'),
        success: color('success'),
        danger: color('danger'),
        text: color('text'),
        muted: color('muted'),
        label: color('label'),
        field: color('field'),
        fieldDot: color('fieldDot'),
        focus: color('focus'),
        family: '${raw['family'] ?? 'FusionPixel'}',
        cell: (raw['cell'] as num?)?.toDouble() ?? 8,
        border: (raw['border'] as num?)?.toDouble() ?? 2,
        shadow: (raw['shadow'] as num?)?.toDouble() ?? 4,
        dense: raw['dense'] == true,
        fontScale: (raw['fontScale'] as num?)?.toDouble() ?? 1,
        kind: _parseKind(raw['mode']),
        radius: (raw['radius'] as num?)?.toDouble() ?? 0,
        flat: raw['flat'] == true,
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
  const PaletteTheme(this.palette);

  final ThemePalette palette;

  @override
  String get id => palette.id;

  @override
  String get name => palette.name;

  @override
  ThemeKind get kind => palette.kind;

  @override
  ThemeTokens get tokens => buildTokens(palette);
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

/// 由色板推导完整 token；所有主题共享同一套排版 / 间距规则。
ThemeTokens buildTokens(ThemePalette palette) {
  final scale = (palette.dense ? 0.92 : 1.0) * palette.fontScale;
  final family = palette.family;
  final border = palette.border;
  final shadow = palette.shadow;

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
      accent: palette.accent,
      accentDark: palette.accentDark,
      success: palette.success,
      danger: palette.danger,
      text: palette.text,
      muted: palette.muted,
      label: palette.label,
      field: palette.field,
      fieldDot: palette.fieldDot,
      focus: palette.focus,
    ),
    type: AppType(
      family: family,
      display: style(
        28,
        palette.text,
        letterSpacing: 3,
        weight: FontWeight.w700,
      ),
      heading: style(
        15,
        palette.text,
        letterSpacing: 1.2,
        weight: FontWeight.w700,
      ),
      body: style(12, palette.text, height: 1.5),
      caption: style(12, palette.muted, height: 1.6),
      label: style(12, palette.label, height: 1.4, letterSpacing: 0.5),
      button: style(11, palette.label),
      micro: style(10, palette.muted),
    ),
    metrics: AppMetrics(
      border: border,
      shadow: shadow,
      bracket: 10,
      cell: palette.cell,
      xs: 4,
      sm: 6,
      md: 10,
      lg: 16,
      xl: 22,
      pagePadding: const EdgeInsets.fromLTRB(16, 24, 20, 120),
      buttonHeight: 36,
      fieldHeight: 32,
      iconSmall: 14,
      icon: 18,
      iconGap: 5,
      progressHeight: 8,
      coverThumb: 88,
      historyThumb: 56,
      tabBarHeight: 60,
      quickButton: 40,
      selectAllButton: 68,
      panelPadding: const EdgeInsets.all(14),
      wellPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      actionButtonHeight: 56,
      radius: palette.radius,
      flat: palette.flat,
    ),
    patterns: AppPatterns(
      page: AppPattern(
        base: palette.page,
        dot: palette.pageDot,
        cell: palette.cell,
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
    // 动效与色板解耦：所有主题共用同一套节奏，避免皮肤把交互动效改坏。
    motion: const AppMotion(
      fast: Duration(milliseconds: 120),
      base: Duration(milliseconds: 200),
      slow: Duration(milliseconds: 320),
      standard: Curves.easeOutCubic,
      emphasized: Curves.easeOutBack,
      toast: Duration(seconds: 3),
    ),
  );
}
