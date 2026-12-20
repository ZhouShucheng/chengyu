import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';
import 'color_overrides.dart';
import 'themes/palette_theme.dart';

/// 封面取色派生的背景渐变（仿汽水音乐播放器整页背景）。
///
/// [begin] / [end] 由封面明暗分布决定：从封面较暗区域指向较亮区域；
/// [start] / [middle] / [finish] 只用封面主色做小幅明度变化，避免大反差。
class CoverBackdropColors {
  const CoverBackdropColors({
    required this.begin,
    required this.end,
    required this.start,
    required this.middle,
    required this.finish,
  });

  final Alignment begin;
  final Alignment end;
  final Color start;
  final Color middle;
  final Color finish;
}

Color _seed(Color cover, {required double lightness, double? saturation}) {
  final hsl = HSLColor.fromColor(cover);
  final sat = (saturation ?? math.max(hsl.saturation, 0.28)).clamp(0.0, 1.0);
  return hsl
      .withSaturation(sat)
      .withLightness(lightness.clamp(0.0, 1.0))
      .toColor();
}

bool _isDarkTheme(ThemeKind kind) => kind == ThemeKind.night;

/// 封面主色 + 明暗方向 + 当前主题明暗 → 整页背景三段柔和渐变。
CoverBackdropColors coverBackdropColors(
  Color cover, {
  required bool dark,
  Offset lightDirection = const Offset(0, 1),
}) {
  var dir = lightDirection;
  if (!dir.isFinite || dir.distanceSquared < 1e-6) {
    dir = const Offset(0, 1);
  }
  final length = dir.distance;
  dir = Offset(dir.dx / length, dir.dy / length);
  const span = 0.92;
  final begin = Alignment(-dir.dx * span, -dir.dy * span);
  final end = Alignment(dir.dx * span, dir.dy * span);
  final hsl = HSLColor.fromColor(cover);
  if (dark) {
    final sat = math.max(hsl.saturation, 0.30);
    Color tone(double lightness, double alpha) => Color.alphaBlend(
      _seed(
        cover,
        lightness: lightness,
        saturation: sat,
      ).withValues(alpha: alpha),
      const Color(0xFF080B0A),
    );
    return CoverBackdropColors(
      begin: begin,
      end: end,
      start: tone(0.235, 0.86),
      middle: tone(0.255, 0.86),
      finish: tone(0.275, 0.86),
    );
  }
  final sat = math.max(hsl.saturation, 0.28);
  Color tone(double lightness, double satFactor, double alpha) =>
      Color.alphaBlend(
        _seed(
          cover,
          lightness: lightness,
          saturation: sat * satFactor,
        ).withValues(alpha: alpha),
        Colors.white,
      );
  return CoverBackdropColors(
    begin: begin,
    end: end,
    start: tone(0.70, 0.40, 0.44),
    middle: tone(0.72, 0.37, 0.435),
    finish: tone(0.74, 0.34, 0.43),
  );
}

/// 由封面主色重算整份色板：保留主题原有字体 / 尺寸 / 圆角 / 动效 / 图标，
/// 只替换颜色层；明暗跟随当前主题，文字与强调色保证对比度。
ThemePalette coverTintedPalette(ThemePalette base, Color cover) {
  final dark = _isDarkTheme(base.kind);
  final hsl = HSLColor.fromColor(cover);
  final sat = math.max(hsl.saturation, 0.28);
  late final Color page;
  late final Color pageDot;
  late final Color panel;
  late final Color panelDot;
  late final Color sunk;
  late final Color sunkDot;
  late final Color frame;
  late final Color shade;
  late final Color field;
  late final Color fieldDot;
  late final Color accent;
  late final Color accentDark;
  late final Color textBase;
  late final Color labelBase;
  late final Color mutedBase;

  if (dark) {
    page = Color.alphaBlend(
      _seed(cover, lightness: 0.26, saturation: sat).withValues(alpha: 0.86),
      const Color(0xFF0B0E0D),
    );
    pageDot = Color.alphaBlend(
      _seed(cover, lightness: 0.36, saturation: sat).withValues(alpha: 0.80),
      const Color(0xFF101413),
    );
    panel = Color.alphaBlend(
      _seed(cover, lightness: 0.24, saturation: sat).withValues(alpha: 0.80),
      const Color(0xFF101413),
    );
    panelDot = Color.alphaBlend(
      _seed(cover, lightness: 0.34, saturation: sat).withValues(alpha: 0.78),
      const Color(0xFF141817),
    );
    sunk = Color.alphaBlend(
      _seed(cover, lightness: 0.18, saturation: sat).withValues(alpha: 0.82),
      const Color(0xFF070A09),
    );
    sunkDot = Color.alphaBlend(
      _seed(cover, lightness: 0.28, saturation: sat).withValues(alpha: 0.78),
      const Color(0xFF0C100F),
    );
    frame = Color.alphaBlend(
      _seed(
        cover,
        lightness: 0.62,
        saturation: math.max(sat, 0.35),
      ).withValues(alpha: 0.55),
      panel,
    );
    shade = Color.alphaBlend(
      _seed(cover, lightness: 0.16, saturation: sat).withValues(alpha: 0.85),
      const Color(0xFF050706),
    );
    field = Color.alphaBlend(
      _seed(cover, lightness: 0.30, saturation: sat).withValues(alpha: 0.78),
      const Color(0xFF131716),
    );
    fieldDot = Color.alphaBlend(
      _seed(cover, lightness: 0.38, saturation: sat).withValues(alpha: 0.78),
      const Color(0xFF171B1A),
    );
    accent = _seed(cover, lightness: 0.66, saturation: math.max(sat, 0.55));
    accentDark = deriveAccentDark(accent);
    textBase = _seed(cover, lightness: 0.96, saturation: 0.12);
    labelBase = _seed(cover, lightness: 0.88, saturation: 0.20);
    mutedBase = _seed(cover, lightness: 0.72, saturation: 0.24);
  } else {
    page = Color.alphaBlend(
      _seed(
        cover,
        lightness: 0.58,
        saturation: sat * 0.62,
      ).withValues(alpha: 0.42),
      Colors.white,
    );
    pageDot = Color.alphaBlend(
      _seed(
        cover,
        lightness: 0.52,
        saturation: sat * 0.62,
      ).withValues(alpha: 0.48),
      Colors.white,
    );
    panel = Color.alphaBlend(
      _seed(
        cover,
        lightness: 0.66,
        saturation: sat * 0.48,
      ).withValues(alpha: 0.34),
      Colors.white,
    );
    panelDot = Color.alphaBlend(
      _seed(
        cover,
        lightness: 0.58,
        saturation: sat * 0.52,
      ).withValues(alpha: 0.40),
      Colors.white,
    );
    sunk = Color.alphaBlend(
      _seed(
        cover,
        lightness: 0.62,
        saturation: sat * 0.56,
      ).withValues(alpha: 0.42),
      Colors.white,
    );
    sunkDot = Color.alphaBlend(
      _seed(
        cover,
        lightness: 0.56,
        saturation: sat * 0.56,
      ).withValues(alpha: 0.46),
      Colors.white,
    );
    frame = Color.alphaBlend(
      _seed(
        cover,
        lightness: 0.52,
        saturation: math.max(sat * 0.7, 0.30),
      ).withValues(alpha: 0.50),
      Colors.white,
    );
    shade = _seed(cover, lightness: 0.72, saturation: sat * 0.45);
    field = Color.alphaBlend(
      _seed(
        cover,
        lightness: 0.68,
        saturation: sat * 0.46,
      ).withValues(alpha: 0.34),
      Colors.white,
    );
    fieldDot = Color.alphaBlend(
      _seed(
        cover,
        lightness: 0.60,
        saturation: sat * 0.50,
      ).withValues(alpha: 0.40),
      Colors.white,
    );
    accent = _seed(cover, lightness: 0.40, saturation: math.max(sat, 0.58));
    accentDark = deriveAccentDark(accent);
    textBase = _seed(cover, lightness: 0.14, saturation: 0.30);
    labelBase = _seed(cover, lightness: 0.28, saturation: 0.32);
    mutedBase = _seed(cover, lightness: 0.40, saturation: 0.30);
  }

  final text = ensureContrast(textBase, page, 7);
  final label = ensureContrast(labelBase, page, 4.5);
  final muted = ensureContrast(mutedBase, page, 3.2);
  final icon = ensureContrast(labelBase, panel, 4.5);
  final focus = accent;

  return base.recolor(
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
    success: base.success,
    danger: base.danger,
    text: text,
    muted: muted,
    label: label,
    icon: icon,
    field: field,
    fieldDot: fieldDot,
    focus: focus,
    extraColors: const {},
  );
}

/// 用封面主色派生整份主题（仅颜色层变化，id / 明暗 / 资源保持原主题）。
AppTheme coverTintedTheme(AppTheme base, Color cover) {
  if (base is! PaletteTheme) return base;
  final palette = coverTintedPalette(base.palette, cover);
  return PaletteTheme(palette, resources: base.resources);
}

/// 当前主题是否处于夜间（用于给播放器页选浅 / 深封面渐变）。
bool isDarkTokens(ThemeTokens tokens) =>
    tokens.colors.page.computeLuminance() < 0.45;
