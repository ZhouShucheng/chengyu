import 'package:material_ui/material_ui.dart';

import '../events/motion_event.dart';
import '../preset/motion_preset.dart';
import 'motion_recipe.dart';

/// 通用内置动画预设：内置在 App 中，不落盘、不能编辑 / 删除。
const List<String> builtInMotionPresetNames = ['轻简', '灵动'];

const Map<String, Map<String, Object>> _briefOverrides =
    <String, Map<String, Object>>{
      'pageEnter': {
        'effect': 'slideFade',
        'tier': 'soft',
        'params': {'dx': 0.0, 'dy': 0.04},
      },
      'pageExit': {
        'effect': 'slideFade',
        'tier': 'soft',
        'params': {'dx': 0.0, 'dy': 0.04},
      },
      'dialogOpen': {'effect': 'scaleFade', 'tier': 'soft'},
      'dialogClose': {'effect': 'scaleFade', 'tier': 'soft'},
      'popoverOpen': {'effect': 'scaleFade', 'tier': 'soft'},
      'popoverClose': {'effect': 'scaleFade', 'tier': 'soft'},
      'sheetOpen': {'effect': 'slideFade', 'tier': 'soft'},
      'sheetClose': {'effect': 'slideFade', 'tier': 'soft'},
      'toastShow': {
        'effect': 'slideFade',
        'tier': 'soft',
        'params': {'dx': 0.0, 'dy': 0.06},
      },
      'itemAdded': {'effect': 'sizeFade'},
      'itemRemoved': {'effect': 'sizeFade'},
      'contentSwap': {'effect': 'fade'},
      'submitSuccess': {'effect': 'fade'},
      'submitFail': {'effect': 'shake', 'tier': 'soft'},
      'themeSwitch': {'effect': 'fade'},
      'progressUpdate': {'effect': 'fill'},
      'buttonPress': {'effect': 'press', 'tier': 'soft'},
      'screenTap': {'effect': 'snow', 'tier': 'soft'},
      'backgroundAmbient': {'effect': 'none'},
      'reorderLift': {'effect': 'lift', 'tier': 'soft'},
      'selectionToggle': {'effect': 'fade'},
      'imageReveal': {'effect': 'fade'},
      'reorderSettle': {'effect': 'fade'},
    };

const Map<String, Map<String, Object>> _livelyOverrides =
    <String, Map<String, Object>>{
      'pageEnter': {'effect': 'slideFade', 'tier': 'strong'},
      'pageExit': {'effect': 'slideFade', 'tier': 'strong'},
      'dialogOpen': {'effect': 'scaleFade', 'tier': 'default'},
      'dialogClose': {'effect': 'scaleFade', 'tier': 'default'},
      'popoverOpen': {'effect': 'scaleFade', 'tier': 'default'},
      'popoverClose': {'effect': 'scaleFade', 'tier': 'default'},
      'sheetOpen': {'effect': 'slideFade', 'tier': 'default'},
      'sheetClose': {'effect': 'slideFade', 'tier': 'default'},
      'toastShow': {'effect': 'slideFade', 'tier': 'default'},
      'itemAdded': {'effect': 'scaleFade', 'tier': 'default'},
      'itemRemoved': {'effect': 'dissolve', 'tier': 'strong'},
      'contentSwap': {'effect': 'scaleFade', 'tier': 'soft'},
      'submitSuccess': {'effect': 'scaleFade', 'tier': 'default'},
      'submitFail': {'effect': 'shake', 'tier': 'default'},
      'themeSwitch': {'effect': 'scaleFade', 'tier': 'soft'},
      'progressUpdate': {'effect': 'blocks'},
      'buttonPress': {'effect': 'squish', 'tier': 'default'},
      'screenTap': {'effect': 'fireworks', 'tier': 'strong'},
      'backgroundAmbient': {'effect': 'none'},
      'reorderLift': {'effect': 'tilt', 'tier': 'default'},
      'selectionToggle': {'effect': 'pop', 'tier': 'default'},
      'imageReveal': {'effect': 'scaleFade', 'tier': 'default'},
      'reorderSettle': {'effect': 'pop', 'tier': 'strong'},
    };

MotionPreset _buildBuiltIn({
  required String id,
  required String name,
  required int colorIndex,
  required int fastMs,
  required int baseMs,
  required Map<String, Map<String, Object>> overrides,
}) {
  final fast = Duration(milliseconds: fastMs);
  final base = Duration(milliseconds: baseMs);
  final events = <String, Object>{
    for (final event in MotionEvent.values)
      event.key: motionRecipeToRaw(
        resolveMotionRecipe(
          event,
          overrides[event.key],
          fast: fast,
          base: base,
          standard: Curves.easeOutCubic,
        ),
      ),
  };
  return MotionPreset(
    id: id,
    name: name,
    colorIndex: colorIndex,
    events: Map.unmodifiable(events),
  );
}

/// 两个通用内置预设：轻简（克制快速）与灵动（活泼回弹）。
final List<MotionPreset> builtInMotionPresets = List.unmodifiable([
  _buildBuiltIn(
    id: 'builtin-brief',
    name: '轻简',
    colorIndex: 1,
    fastMs: 90,
    baseMs: 150,
    overrides: _briefOverrides,
  ),
  _buildBuiltIn(
    id: 'builtin-lively',
    name: '灵动',
    colorIndex: 2,
    fastMs: 150,
    baseMs: 230,
    overrides: _livelyOverrides,
  ),
]);
