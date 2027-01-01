import 'package:material_ui/material_ui.dart';

import '../../app_theme.dart';
import '../../../motion/model/built_in_motion_profile.dart';
import '../palette_theme.dart';

/// 浅色：仿 DeepSeek Android App 的日间配色（白底、蓝色强调、扁平圆角）。
final deepseekLightPalette = ThemePalette(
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
  motionProfile: motionProfilePatchFromTemplates(_motionOverrides),
);

/// 浅色主题内置动画：清透、轻量，页面用纯淡入，删除用细格溶解，拖拽上浮。
const Map<String, Map<String, Object?>> _motionOverrides = {
  'route.enter': {
    'effect': 'slideFade',
    'tier': 'soft',
    'params': {'dx': 0.06, 'dy': 0},
    'spring': 'standardFastSpatial',
  },
  'route.exit': {
    'effect': 'slideFade',
    'tier': 'soft',
    'params': {'dx': 0.06, 'dy': 0},
    'spring': 'standardFastSpatial',
  },
  'surface.open.dialog': {'effect': 'scaleFade', 'tier': 'soft'},
  'surface.close.dialog': {'effect': 'scaleFade', 'tier': 'soft'},
  'surface.open.popover': {'effect': 'scaleFade', 'tier': 'soft'},
  'surface.close.popover': {'effect': 'scaleFade', 'tier': 'soft'},
  'item.add': {'effect': 'sizeFade'},
  'item.remove': {'effect': 'dissolve', 'tier': 'soft'},
  'content.swap': {'effect': 'fade'},
  'selection.change': {'effect': 'pop', 'tier': 'soft'},
  'asset.reveal': {'effect': 'fade'},
  'reorder.lift': {'effect': 'hover', 'tier': 'soft'},
  'reorder.settle': {'effect': 'pop', 'tier': 'soft'},
  'progress.change': {'effect': 'fill'},
  'press': {'effect': 'press', 'tier': 'soft'},
  'ambient': {'effect': 'none'},
};

class DeepseekLightTheme extends PaletteTheme {
  DeepseekLightTheme() : super(deepseekLightPalette);
}
