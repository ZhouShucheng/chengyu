import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';
import 'color_overrides.dart';
import 'themes/palette_theme.dart';

/// 封面取色派生的背景渐变（仿汽水音乐播放器整页背景）。
///
/// [begin] / [end] 由封面明暗分布决定：从封面较暗区域指向较亮区域；
/// [start] / [middle] / [finish] 围绕低饱和氛围色做小幅明度变化，避免大反差。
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

/// 在保持色相 / 饱和度的前提下二分求一个目标相对亮度的颜色。
Color _withTargetLuminance(HSLColor hsl, double targetLuminance) {
  var low = 0.0;
  var high = 1.0;
  var result = hsl.withLightness(0.4).toColor();
  for (var i = 0; i < 18; i += 1) {
    final mid = (low + high) / 2;
    final color = hsl.withLightness(mid).toColor();
    final luminance = color.computeLuminance();
    if (luminance < targetLuminance) {
      low = mid;
    } else {
      high = mid;
    }
    result = color;
  }
  return result;
}

/// 把原始封面平均色压成汽水式低饱和、中等偏深的氛围底色。
///
/// 色相来自封面整体平均色；饱和度限制在低区间；亮度按目标相对亮度求解，
/// 保证不同色相（暖棕 / 绿 / 蓝）都能承载白色文字并保持足够对比度。
Color coverAmbientColor(Color cover) {
  final hsl = HSLColor.fromColor(cover);
  final sourceLuminance = cover.computeLuminance();
  final saturation = (hsl.saturation * 0.85 + 0.07).clamp(0.06, 0.24);
  final targetLuminance = (0.14 + 0.018 * sourceLuminance).clamp(0.125, 0.16);
  return _withTargetLuminance(
    hsl.withSaturation(saturation.toDouble()),
    targetLuminance.toDouble(),
  );
}

/// 封面氛围底色 + 明暗方向 → 整页背景三段柔和渐变。
CoverBackdropColors coverBackdropColors(
  Color cover, {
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
  final base = coverAmbientColor(cover);
  final hsl = HSLColor.fromColor(base);
  Color tone(double delta) =>
      hsl.withLightness((hsl.lightness + delta).clamp(0.0, 1.0)).toColor();
  return CoverBackdropColors(
    begin: begin,
    end: end,
    start: tone(-0.018),
    middle: base,
    finish: tone(0.018),
  );
}

/// 由封面氛围色重算播放器局部色板：保留主题原有字体 / 尺寸 / 圆角 / 动效 / 图标，
/// 只替换颜色层；仿汽水音乐播放器统一使用低饱和氛围底 + 浅色文字，不再跟随
/// 外层主题的日 / 夜明暗，其它页面仍由根主题控制。
ThemePalette coverTintedPalette(ThemePalette base, Color cover) {
  final ambient = coverAmbientColor(cover);
  final hsl = HSLColor.fromColor(ambient);

  Color tone(
    double delta, {
    double satScale = 1.0,
    double? saturation,
    double? lightness,
  }) {
    final nextSat = (saturation ?? hsl.saturation * satScale).clamp(0.0, 1.0);
    final nextLight = (lightness ?? hsl.lightness + delta).clamp(0.0, 1.0);
    return hsl
        .withSaturation(nextSat.toDouble())
        .withLightness(nextLight.toDouble())
        .toColor();
  }

  final page = ambient;
  final pageDot = tone(0.02);
  final panel = tone(0.03);
  final panelDot = tone(0.05);
  final sunk = tone(-0.045);
  final sunkDot = tone(-0.025);
  final frame = tone(0.16, satScale: 1.15);
  final shade = tone(-0.07);
  final field = tone(0.045);
  final fieldDot = tone(0.065);
  final accent = _withTargetLuminance(
    hsl.withSaturation((hsl.saturation + 0.16).clamp(0.28, 0.48)),
    0.55,
  );
  final accentDark = deriveAccentDark(accent);
  final textBase = tone(0, saturation: 0.08, lightness: 0.97);
  final labelBase = tone(0, saturation: 0.12, lightness: 0.90);
  final mutedBase = tone(0, saturation: 0.16, lightness: 0.76);

  final text = ensureContrast(textBase, page, 7);
  final label = ensureContrast(labelBase, page, 4.5);
  final muted = ensureContrast(mutedBase, page, 3.2);
  final icon = ensureContrast(labelBase, panel, 4.5);
  final success = ensureContrast(base.success, page, 3.0);
  final danger = ensureContrast(base.danger, page, 4.5);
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
    success: success,
    danger: danger,
    text: text,
    muted: muted,
    label: label,
    icon: icon,
    field: field,
    fieldDot: fieldDot,
    focus: focus,
    extraColors: const {},
    kind: ThemeKind.night,
  );
}

/// 用封面氛围色派生播放器局部主题（颜色层统一为低饱和氛围底 + 浅色文字）。
AppTheme coverTintedTheme(AppTheme base, Color cover) {
  if (base is! PaletteTheme) return base;
  final palette = coverTintedPalette(base.palette, cover);
  return PaletteTheme(palette, resources: base.resources);
}

/// 当前主题是否处于夜间（用于给非封面兜底场景选浅 / 深渐变）。
bool isDarkTokens(ThemeTokens tokens) =>
    tokens.colors.page.computeLuminance() < 0.45;

/// 把图像 RGBA 像素量化为主色：跳过近黑 / 近白 / 透明，按饱和度加权取最优色桶。
Color? dominantAmbientColorFromRgba(Uint8List rgba, int width, int height) {
  final total = width * height;
  if (total <= 0 || rgba.length < total * 4) return null;
  final buckets = <int, List<double>>{};
  var anyAlpha = false;
  for (var i = 0; i < total; i += 1) {
    final off = i * 4;
    final a = rgba[off + 3];
    if (a < 128) continue;
    anyAlpha = true;
    final r = rgba[off];
    final g = rgba[off + 1];
    final b = rgba[off + 2];
    final hsl = HSLColor.fromColor(Color.fromARGB(255, r, g, b));
    if (hsl.lightness >= 0.96 || hsl.lightness <= 0.04) continue;
    final weight = 0.35 + hsl.saturation * 1.65;
    final bucket = ((r >> 5) << 10) | ((g >> 5) << 5) | (b >> 5);
    final sums = buckets.putIfAbsent(bucket, () => [0, 0, 0, 0, 0]);
    sums[0] += r * weight;
    sums[1] += g * weight;
    sums[2] += b * weight;
    sums[3] += weight;
    sums[4] += 1;
  }
  if (!anyAlpha) return null;
  List<double>? best;
  for (final sums in buckets.values) {
    if (best == null || sums[3] > best[3]) best = sums;
  }
  if (best == null || best[3] <= 0) return null;
  final r = (best[0] / best[3]).round().clamp(0, 255);
  final g = (best[1] / best[3]).round().clamp(0, 255);
  final b = (best[2] / best[3]).round().clamp(0, 255);
  return Color.fromARGB(255, r, g, b);
}
