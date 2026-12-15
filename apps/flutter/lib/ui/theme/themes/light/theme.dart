import 'package:material_ui/material_ui.dart';

import '../../app_theme.dart';
import '../palette_theme.dart';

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
  motionEffects: deepseekLightMotionEffects,
);

/// 浅色主题内置动画：清透、轻量，页面用纯淡入，删除用细格溶解，拖拽上浮。
const Map<String, Object> deepseekLightMotionEffects = {
  'pageEnter': {'effect': 'fade', 'tier': 'soft', 'duration': 180},
  'pageExit': {'effect': 'fade', 'tier': 'soft', 'duration': 150},
  'dialogOpen': {'effect': 'scaleFade', 'tier': 'soft'},
  'dialogClose': {'effect': 'scaleFade', 'tier': 'soft'},
  'popoverOpen': {'effect': 'scaleFade', 'tier': 'soft'},
  'popoverClose': {'effect': 'scaleFade', 'tier': 'soft'},
  'itemAdded': {'effect': 'sizeFade'},
  'itemRemoved': {'effect': 'dissolve', 'tier': 'soft'},
  'contentSwap': {'effect': 'fade'},
  'selectionToggle': {'effect': 'pop', 'tier': 'soft'},
  'imageReveal': {'effect': 'fade'},
  'reorderLift': {'effect': 'hover', 'tier': 'soft'},
  'reorderSettle': {'effect': 'pop', 'tier': 'soft'},
  'progressUpdate': {'effect': 'fill'},
  'buttonPress': {'effect': 'press', 'tier': 'soft'},
  'backgroundAmbient': {'effect': 'none'},
};

class DeepseekLightTheme extends PaletteTheme {
  const DeepseekLightTheme() : super(deepseekLightPalette);
}
