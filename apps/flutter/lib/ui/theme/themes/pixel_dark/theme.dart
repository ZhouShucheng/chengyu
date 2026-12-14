import 'package:material_ui/material_ui.dart';

import '../../app_theme.dart';
import '../palette_theme.dart';
import '../pixel_motion.dart';

/// 像素（深）：黑底、8px 棋盘格、2px 描边、硬投影、点阵字。
const pixelDarkPalette = ThemePalette(
  id: 'pixel',
  name: '像素（深）',
  kind: ThemeKind.night,
  page: Color(0xFF000000),
  pageDot: Color(0xFF0F0F19),
  panel: Color(0xFF14141D),
  panelDot: Color(0xFF1A1A26),
  sunk: Color(0xFF0B0B12),
  sunkDot: Color(0xFF14141F),
  frame: Color(0xFF6A6A99),
  shade: Color(0xFF26263C),
  accent: Color(0xFFFFD23F),
  accentDark: Color(0xFFF4C437),
  success: Color(0xFF5CFF8F),
  danger: Color(0xFFFF5A5F),
  text: Color(0xFFDCDCF0),
  muted: Color(0xFF8E8EA8),
  label: Color(0xFFB4B4CC),
  field: Color(0xFF20202E),
  fieldDot: Color(0xFF272738),
  focus: Color(0xFF38E8FF),
  motionEffects: pixelStepMotionEffects,
);

class PixelDarkTheme extends PaletteTheme {
  const PixelDarkTheme() : super(pixelDarkPalette);
}
