import 'package:material_ui/material_ui.dart';

import '../../app_theme.dart';
import '../palette_theme.dart';

/// 深色：仿 DeepSeek Android App 的夜间配色（近黑底、蓝色强调、扁平圆角）。
const deepseekDarkPalette = ThemePalette(
  id: 'dark',
  name: '深色',
  kind: ThemeKind.night,
  family: 'sans-serif',
  fontScale: 1.15,
  flat: true,
  radius: 14,
  border: 1,
  shadow: 0,
  page: Color(0xFF111214),
  pageDot: Color(0xFF111214),
  panel: Color(0xFF1A1B1E),
  panelDot: Color(0xFF1A1B1E),
  sunk: Color(0xFF202226),
  sunkDot: Color(0xFF202226),
  frame: Color(0xFF2C2E33),
  shade: Color(0xFF17181B),
  accent: Color(0xFF5B7BFF),
  accentDark: Color(0xFF4D6BFE),
  success: Color(0xFF4ADE80),
  danger: Color(0xFFF87171),
  text: Color(0xFFF2F3F5),
  muted: Color(0xFF8E939B),
  label: Color(0xFFC7CBD1),
  field: Color(0xFF202226),
  fieldDot: Color(0xFF202226),
  focus: Color(0xFF5B7BFF),
);

class DeepseekDarkTheme extends PaletteTheme {
  const DeepseekDarkTheme() : super(deepseekDarkPalette);
}
