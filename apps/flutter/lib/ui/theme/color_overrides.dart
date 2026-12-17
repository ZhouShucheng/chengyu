import 'package:material_ui/material_ui.dart';

/// 主题色预设：只提供数据，不允许主题包注入代码或任意样式。
class ColorPreset {
  const ColorPreset(this.label, this.color);

  final String label;
  final Color color;
}

/// 主题色组合内置预设的成对字体墨色：亮底用深墨，暗底用浅墨。
const Color tealTextLight = Color(0xFF0B3B36);
const Color tealTextDark = Color(0xFFC7F5EA);
const Color violetTextLight = Color(0xFF2D1B4E);
const Color violetTextDark = Color(0xFFE6D9FF);

/// 强调色预设。主题色的「默认」由当前主题的 `accent` 提供，不在这里。
const accentPresets = <ColorPreset>[
  ColorPreset('珊瑚', Color(0xFFD97757)),
  ColorPreset('靛蓝', Color(0xFF4D6BFE)),
  ColorPreset('青', Color(0xFF0EA5A5)),
  ColorPreset('紫', Color(0xFF8B5CF6)),
  ColorPreset('绿', Color(0xFF16A34A)),
  ColorPreset('粉', Color(0xFFEC4899)),
];

/// `#RRGGBB` 形式的展示值；主题色不带透明度。
String colorHex(Color color) {
  final rgb = color.toARGB32() & 0xFFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

/// 接受 `#RRGGBB` 或 `RRGGBB`；其他格式返回 null。
Color? parseHexColor(String value) {
  final text = value.trim().replaceFirst('#', '');
  if (text.length != 6) return null;
  final parsed = int.tryParse(text, radix: 16);
  if (parsed == null) return null;
  return Color(0xFF000000 | parsed);
}

/// 按下态：亮色加深、深色提亮，保证在按钮上肉眼可辨。
Color deriveAccentDark(Color accent) {
  final hsl = HSLColor.fromColor(accent);
  final light = hsl.lightness;
  final target = light <= 0.28 ? light + 0.10 : light - 0.10;
  return hsl.withLightness(target.clamp(0.0, 1.0)).toColor();
}

/// WCAG 对比度，用于提示「与背景对比度偏低」。
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// 一组背景里最低的对比度；空集合视为无限大。
double contrastAgainst(Color color, Iterable<Color> backgrounds) {
  if (backgrounds.isEmpty) return double.infinity;
  return backgrounds
      .map((background) => contrastRatio(color, background))
      .reduce((a, b) => a < b ? a : b);
}

/// 把颜色朝黑或白推到满足 [minRatio]；用于派生文字角色的最低可读性。
Color ensureContrast(Color color, Color background, double minRatio) {
  if (minRatio <= 0 || contrastRatio(color, background) >= minRatio) {
    return color;
  }
  final hsl = HSLColor.fromColor(color);
  final dark = hsl.withLightness(0).toColor();
  final light = hsl.withLightness(1).toColor();
  final target =
      contrastRatio(dark, background) >= contrastRatio(light, background)
      ? dark
      : light;
  var result = color;
  for (var i = 0; i < 24; i += 1) {
    result = Color.lerp(result, target, 0.18)!;
    if (contrastRatio(result, background) >= minRatio) break;
  }
  return result;
}

/// 把颜色朝黑或白推到在所有背景上达到 [minRatio]。
Color autoReadableColor(
  Color color,
  Iterable<Color> backgrounds, {
  double minRatio = 4.5,
}) {
  if (backgrounds.isEmpty || contrastAgainst(color, backgrounds) >= minRatio) {
    return color;
  }
  final hsl = HSLColor.fromColor(color);
  final dark = hsl.withLightness(0).toColor();
  final light = hsl.withLightness(1).toColor();
  final target =
      contrastAgainst(dark, backgrounds) >= contrastAgainst(light, backgrounds)
      ? dark
      : light;
  var result = color;
  for (var i = 0; i < 24; i += 1) {
    result = Color.lerp(result, target, 0.15)!;
    if (contrastAgainst(result, backgrounds) >= minRatio) break;
  }
  return result;
}

/// 字体色自动调整：在所有背景上至少保持 4.5:1。
Color autoReadableText(Color color, Iterable<Color> backgrounds) =>
    autoReadableColor(color, backgrounds, minRatio: 4.5);

/// 「高对比」预设：亮底用黑、暗底用白。
Color highContrastText(Color background) => background.computeLuminance() > 0.5
    ? const Color(0xFF000000)
    : const Color(0xFFFFFFFF);

/// 「柔和」预设：文字色向页面底色靠拢，但仍保证 4.5:1。
Color softTextColor(Color text, Color page) {
  final soft = Color.lerp(text, page, 0.28)!;
  return ensureContrast(soft, page, 4.5);
}

/// 由用户字体色派生文字角色：按比例向页面底色靠拢，保留「正文 → 标签 → 次要文字」层级。
Color deriveTextRole({
  required Color text,
  required Color page,
  required double mix,
  double minContrast = 2.5,
}) {
  final candidate = Color.lerp(text, page, mix.clamp(0.0, 1.0))!;
  return minContrast <= 0
      ? candidate
      : ensureContrast(candidate, page, minContrast);
}
