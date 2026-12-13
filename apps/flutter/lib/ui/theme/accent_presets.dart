import 'package:material_ui/material_ui.dart';

/// 主题色预设：只提供数据，不允许主题包注入代码或任意样式。
class AccentPreset {
  const AccentPreset(this.label, this.color);

  final String label;
  final Color color;
}

/// 内置预设色板。主题色的「默认」由当前主题的 `accent` 提供，不在这里。
const accentPresets = <AccentPreset>[
  AccentPreset('珊瑚', Color(0xFFD97757)),
  AccentPreset('靛蓝', Color(0xFF4D6BFE)),
  AccentPreset('青', Color(0xFF0EA5A5)),
  AccentPreset('紫', Color(0xFF8B5CF6)),
  AccentPreset('绿', Color(0xFF16A34A)),
  AccentPreset('粉', Color(0xFFEC4899)),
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

/// WCAG 对比度，用于提示「与页面背景对比度偏低」。
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}
