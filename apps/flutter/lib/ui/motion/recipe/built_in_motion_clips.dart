import '../effects/motion_effect_kind.dart';
import 'motion_clip.dart';

/// 内置动画成品：不落盘、不能直接修改；复制为自定义成品后可调参。
const List<MotionClip> builtinMotionClips = [
  MotionClip(
    id: 'builtin-enter-pop',
    name: '弹起缩放',
    scope: MotionClipScope.cardOpen,
    cardLayers: [MotionClipLayer(effect: MotionEffectKind.press)],
    layers: [MotionClipLayer(effect: MotionEffectKind.scaleFade)],
  ),
  MotionClip(
    id: 'builtin-enter-slide',
    name: '上滑淡入',
    scope: MotionClipScope.cardOpen,
    cardLayers: [MotionClipLayer(effect: MotionEffectKind.press)],
    layers: [MotionClipLayer(effect: MotionEffectKind.slideFade)],
  ),
  MotionClip(
    id: 'builtin-drawer-fold-x',
    name: '三线收拢成 X',
    scope: MotionClipScope.drawer,
    menuMorph: MotionMenuMorph.foldX,
    layers: [
      MotionClipLayer(
        effect: MotionEffectKind.slideFade,
        params: {'dx': -1, 'dy': 0},
      ),
    ],
  ),
  MotionClip(
    id: 'builtin-drawer-stagger',
    name: '三线错峰折叠',
    scope: MotionClipScope.drawer,
    menuMorph: MotionMenuMorph.staggerFold,
    layers: [
      MotionClipLayer(
        effect: MotionEffectKind.slideFade,
        params: {'dx': -1, 'dy': 0},
      ),
      MotionClipLayer(effect: MotionEffectKind.scaleFade),
    ],
  ),
  MotionClip(
    id: 'builtin-result-rise',
    name: '上浮显现',
    scope: MotionClipScope.resultCard,
    layers: [MotionClipLayer(effect: MotionEffectKind.slideFade)],
  ),
  MotionClip(
    id: 'builtin-result-pop',
    name: '弹入显现',
    scope: MotionClipScope.resultCard,
    layers: [MotionClipLayer(effect: MotionEffectKind.scaleFade)],
  ),
  MotionClip(
    id: 'builtin-control-press',
    name: '按压',
    scope: MotionClipScope.control,
    layers: [MotionClipLayer(effect: MotionEffectKind.press)],
  ),
  MotionClip(
    id: 'builtin-control-squish',
    name: '压扁',
    scope: MotionClipScope.control,
    layers: [MotionClipLayer(effect: MotionEffectKind.squish)],
  ),
  MotionClip(
    id: 'builtin-control-sink',
    name: '下沉',
    scope: MotionClipScope.control,
    layers: [MotionClipLayer(effect: MotionEffectKind.sink)],
  ),
];

MotionClip? builtinMotionClipById(String id) {
  for (final clip in builtinMotionClips) {
    if (clip.id == id) return clip;
  }
  return null;
}

bool isBuiltinMotionClip(String id) => builtinMotionClipById(id) != null;
