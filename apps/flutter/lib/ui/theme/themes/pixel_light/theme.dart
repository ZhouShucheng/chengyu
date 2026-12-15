import 'package:material_ui/material_ui.dart';

import '../../app_theme.dart';
import '../palette_theme.dart';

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
  motionEffects: pixelLightMotionEffects,
);

/// 像素（浅）主题内置动画：纸艺复古，分段填充、按压下沉、拖拽上浮、删除溶解。
const Map<String, Object> pixelLightMotionEffects = {
  'pageEnter': {'effect': 'scaleFade', 'tier': 'default'},
  'pageExit': {'effect': 'scaleFade', 'tier': 'default'},
  'dialogOpen': {'effect': 'scaleFade', 'tier': 'default'},
  'dialogClose': {'effect': 'scaleFade', 'tier': 'default'},
  'itemAdded': {'effect': 'sizeFade'},
  'itemRemoved': {'effect': 'dissolve', 'tier': 'default'},
  'contentSwap': {'effect': 'fade'},
  'selectionToggle': {'effect': 'pop', 'tier': 'soft'},
  'imageReveal': {'effect': 'dissolve', 'tier': 'default'},
  'reorderLift': {'effect': 'hover', 'tier': 'default'},
  'reorderSettle': {'effect': 'pop', 'tier': 'soft'},
  'progressUpdate': {'effect': 'blocks', 'tier': 'default'},
  'buttonPress': {'effect': 'sink', 'tier': 'default'},
  'backgroundAmbient': {'effect': 'none'},
};

class PixelLightTheme extends PaletteTheme {
  const PixelLightTheme() : super(pixelLightPalette);
}
