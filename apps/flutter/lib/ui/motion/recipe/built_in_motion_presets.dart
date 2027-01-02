import '../model/built_in_motion_profile.dart';
import '../preset/motion_preset.dart';

/// 通用内置动画预设：内置在 App 中，不落盘、不能编辑 / 删除。
const List<String> builtInMotionPresetNames = ['轻简', '灵动'];

const Map<String, String> _briefOverrides = {
  'route.enter': 'builtin.fade',
  'route.exit': 'builtin.fade',
  'tab.switch': 'builtin.fade',
  'surface.open.dialog': 'builtin.scale',
  'surface.close.dialog': 'builtin.scale',
  'surface.open.popover': 'builtin.scale',
  'surface.close.popover': 'builtin.scale',
  'surface.open.sheet': 'builtin.sheet.slide',
  'surface.close.sheet': 'builtin.sheet.slide',
  'surface.open.drawer': 'builtin.drawer.slide',
  'surface.close.drawer': 'builtin.drawer.slide',
  'surface.open.toast': 'builtin.toast.slide',
  'surface.close.toast': 'builtin.toast.slide',
  'content.swap': 'builtin.fade',
  'theme.change': 'builtin.fade',
  'tap': 'builtin.tap.snow',
  'press': 'builtin.press',
  'reorder.lift': 'builtin.reorder.lift',
  'reorder.settle': 'builtin.fade',
  'item.add': 'builtin.sizeFade',
  'item.remove': 'builtin.sizeFade',
  'action.success': 'builtin.fade',
  'action.fail': 'builtin.shake',
  'asset.reveal': 'builtin.fade',
  'empty.reveal': builtinNoneProgramId,
  'progress.change': 'builtin.progress.fill',
  'selection.change': 'builtin.fade',
  'ambient': builtinNoneProgramId,
};

const Map<String, String> _livelyOverrides = {
  'route.enter': 'builtin.enter.sharedAxis',
  'route.exit': 'builtin.exit.sharedAxis',
  'tab.switch': 'builtin.fade',
  'surface.open.dialog': 'builtin.scale',
  'surface.close.dialog': 'builtin.scale',
  'surface.open.popover': 'builtin.scale',
  'surface.close.popover': 'builtin.scale',
  'surface.open.sheet': 'builtin.sheet.slide',
  'surface.close.sheet': 'builtin.sheet.slide',
  'surface.open.drawer': 'builtin.drawer.stagger',
  'surface.close.drawer': 'builtin.drawer.stagger',
  'surface.open.toast': 'builtin.toast.slide',
  'surface.close.toast': 'builtin.toast.slide',
  'drawerToggle': 'builtin.drawer.stagger',
  'drawerToggle.close': 'builtin.drawer.stagger',
  'content.swap': 'builtin.scale',
  'theme.change': 'builtin.scale',
  'tap': 'builtin.tap.fireworks',
  'press': 'builtin.press.squish',
  'reorder.lift': 'builtin.reorder.tilt',
  'reorder.settle': 'builtin.pop',
  'item.add': 'builtin.scale',
  'item.remove': 'builtin.dissolve',
  'action.success': 'builtin.scale',
  'action.fail': 'builtin.shake',
  'asset.reveal': 'builtin.scale',
  'empty.reveal': 'builtin.scale',
  'progress.change': 'builtin.progress.blocks',
  'selection.change': 'builtin.pop',
  'ambient': builtinNoneProgramId,
};

Map<String, String> _presetSelections(Map<String, String> overrides) {
  final selections = Map<String, String>.from(defaultMotionSelections());
  selections.addAll(overrides);
  return Map.unmodifiable(selections);
}

final List<MotionPreset> builtInMotionPresets = List.unmodifiable([
  MotionPreset(
    id: 'builtin-brief',
    name: '轻简',
    colorIndex: 1,
    selections: _presetSelections(_briefOverrides),
  ),
  MotionPreset(
    id: 'builtin-lively',
    name: '灵动',
    colorIndex: 2,
    selections: _presetSelections(_livelyOverrides),
  ),
]);
