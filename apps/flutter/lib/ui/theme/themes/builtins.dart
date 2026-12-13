import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import 'palette_theme.dart';
import 'pixel_dark.dart';

/// 浅色：仿 DeepSeek Android App 的日间配色（白底、蓝色强调、扁平圆角）。
const deepseekLightPalette = ThemePalette(
  id: 'light',
  name: '浅色',
  kind: ThemeKind.day,
  family: 'sans-serif',
  fontScale: 1.15,
  flat: true,
  radius: 14,
  border: 1,
  shadow: 0,
  page: Color(0xFFFFFFFF),
  pageDot: Color(0xFFFFFFFF),
  panel: Color(0xFFFFFFFF),
  panelDot: Color(0xFFFFFFFF),
  sunk: Color(0xFFF4F5F7),
  sunkDot: Color(0xFFF4F5F7),
  frame: Color(0xFFE3E5E8),
  shade: Color(0xFFEEF0F3),
  accent: Color(0xFF4D6BFE),
  accentDark: Color(0xFF3B5BDB),
  success: Color(0xFF16A34A),
  danger: Color(0xFFDC2626),
  text: Color(0xFF1B1C1E),
  muted: Color(0xFF8A8F99),
  label: Color(0xFF4B4F55),
  field: Color(0xFFF4F5F7),
  fieldDot: Color(0xFFF4F5F7),
  focus: Color(0xFF4D6BFE),
);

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

/// 像素（浅）：保留原有的像素风格日间主题。
const pixelLightPalette = ThemePalette(
  id: 'pixel-light',
  name: '像素（浅）',
  kind: ThemeKind.day,
  page: Color(0xFFF3F0E6),
  pageDot: Color(0xFFE4DFCF),
  panel: Color(0xFFFFFDF5),
  panelDot: Color(0xFFF0EBDD),
  sunk: Color(0xFFE8E1D0),
  sunkDot: Color(0xFFDDD5C2),
  frame: Color(0xFF9A8F70),
  shade: Color(0xFFC9BFA5),
  accent: Color(0xFFD97706),
  accentDark: Color(0xFFB45309),
  success: Color(0xFF15803D),
  danger: Color(0xFFB91C1C),
  text: Color(0xFF2B2B2B),
  muted: Color(0xFF6B6353),
  label: Color(0xFF4A4437),
  field: Color(0xFFF7F3E8),
  fieldDot: Color(0xFFE9E3D3),
  focus: Color(0xFF0E7490),
);

/// 内置主题顺序：浅色 / 深色作为默认日夜主题，像素主题保留为可选。
const List<AppTheme> builtInThemes = [
  PaletteTheme(deepseekLightPalette),
  PaletteTheme(deepseekDarkPalette),
  PixelDarkTheme(),
  PaletteTheme(pixelLightPalette),
];
