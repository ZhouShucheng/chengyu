import 'package:material_ui/material_ui.dart';

import '../../app_theme.dart';
import '../../../motion/model/built_in_motion_profile.dart';
import '../palette_theme.dart';

/// 像素（深）：黑底、8px 棋盘格、2px 描边、硬投影、点阵字。
final pixelDarkPalette = ThemePalette(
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
  motionProfile: motionProfilePatchFromTemplates(_motionOverrides),
);

/// 像素（深）主题内置动画：街机感，进度小人跑、按压压扁、删除撕开、拖拽倾斜。
const Map<String, Map<String, Object?>> _motionOverrides = {
  'route.enter': {
    'effect': 'slideFade',
    'tier': 'strong',
    'params': {'dx': 0.1, 'dy': 0},
    'spring': 'standardDefaultSpatial',
  },
  'route.exit': {
    'effect': 'slideFade',
    'tier': 'strong',
    'params': {'dx': 0.1, 'dy': 0},
    'spring': 'standardDefaultSpatial',
  },
  'surface.open.dialog': {'effect': 'scaleFade', 'tier': 'default'},
  'surface.close.dialog': {'effect': 'scaleFade', 'tier': 'default'},
  'item.add': {'effect': 'sizeFade'},
  'item.remove': {'effect': 'split', 'tier': 'strong'},
  'content.swap': {'effect': 'fade'},
  'selection.change': {'effect': 'pop', 'tier': 'strong'},
  'asset.reveal': {'effect': 'dissolve', 'tier': 'default'},
  'reorder.lift': {'effect': 'tilt', 'tier': 'strong'},
  'reorder.settle': {'effect': 'pop', 'tier': 'strong'},
  'progress.change': {'effect': 'runner', 'tier': 'strong'},
  'press': {'effect': 'squish', 'tier': 'strong'},
  'ambient': {'effect': 'none'},
};

class PixelDarkTheme extends PaletteTheme {
  PixelDarkTheme() : super(pixelDarkPalette);
}
