import 'package:material_ui/material_ui.dart';

import '../../app_theme.dart';
import '../palette_theme.dart';
import '../pixel_motion.dart';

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
  motionEffects: pixelStepMotionEffects,
);

class PixelLightTheme extends PaletteTheme {
  const PixelLightTheme() : super(pixelLightPalette);
}
