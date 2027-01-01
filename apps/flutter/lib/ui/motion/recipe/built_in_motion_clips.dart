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
    id: 'builtin-loading-breathe',
    name: '呼吸',
    scope: MotionClipScope.parsingCard,
    durationMs: 2200,
    curveKey: 'linear',
    layers: [
      MotionClipLayer(effect: MotionEffectKind.breathe),
      MotionClipLayer(effect: MotionEffectKind.borderPulse),
    ],
  ),
  MotionClip(
    id: 'builtin-loading-border',
    name: '边框流光',
    scope: MotionClipScope.parsingCard,
    durationMs: 2600,
    curveKey: 'linear',
    layers: [MotionClipLayer(effect: MotionEffectKind.borderPulse)],
  ),
  MotionClip(
    id: 'builtin-loading-shimmer',
    name: '流光扫过',
    scope: MotionClipScope.parsingCard,
    durationMs: 2200,
    curveKey: 'linear',
    layers: [MotionClipLayer(effect: MotionEffectKind.shimmer)],
  ),
  MotionClip(
    id: 'builtin-loading-scan',
    name: '扫描线',
    scope: MotionClipScope.parsingCard,
    durationMs: 1300,
    curveKey: 'linear',
    layers: [MotionClipLayer(effect: MotionEffectKind.scan)],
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
  MotionClip(
    id: 'builtin-tap-snow',
    name: '飘雪',
    scope: MotionClipScope.tapFeedback,
    durationMs: 900,
    layers: [MotionClipLayer(effect: MotionEffectKind.snow)],
  ),
  MotionClip(
    id: 'builtin-tap-fireworks',
    name: '烟花',
    scope: MotionClipScope.tapFeedback,
    durationMs: 700,
    layers: [MotionClipLayer(effect: MotionEffectKind.fireworks)],
  ),
  MotionClip(
    id: 'builtin-tap-snow-pop',
    name: '飘雪回弹',
    scope: MotionClipScope.tapFeedback,
    durationMs: 900,
    layers: [
      MotionClipLayer(effect: MotionEffectKind.snow),
      MotionClipLayer(effect: MotionEffectKind.pop),
    ],
  ),
  MotionClip(
    id: 'builtin-tap-fireworks-pop',
    name: '烟花回弹',
    scope: MotionClipScope.tapFeedback,
    durationMs: 700,
    layers: [
      MotionClipLayer(effect: MotionEffectKind.fireworks),
      MotionClipLayer(effect: MotionEffectKind.pop),
    ],
  ),
  MotionClip(
    id: 'builtin-tap-none',
    name: '无动效',
    scope: MotionClipScope.tapFeedback,
    durationMs: 0,
    layers: [MotionClipLayer(effect: MotionEffectKind.none)],
  ),
];

MotionClip? builtinMotionClipById(String id) {
  for (final clip in builtinMotionClips) {
    if (clip.id == id) return clip;
  }
  return null;
}

bool isBuiltinMotionClip(String id) => builtinMotionClipById(id) != null;
