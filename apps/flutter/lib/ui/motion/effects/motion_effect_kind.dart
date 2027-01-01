import '../events/motion_driver.dart';

/// 效果词表：主题能选、能调参数，不能注入新代码。
///
/// 效果实现、档位与参数夹取集中在 `lib/ui/motion/effects/`；
/// 触发器可用的模板由驱动能力决定；动画程序由用户 / 主题自由组合。
enum MotionEffectKind {
  none('none', '无动画'),
  fade('fade', '淡入淡出'),
  slideFade('slideFade', '淡入位移'),
  scaleFade('scaleFade', '淡入缩放'),
  sizeFade('sizeFade', '收缩淡出'),
  split('split', '撕开'),
  shatter('shatter', '粉碎'),
  dissolve('dissolve', '溶解'),
  shake('shake', '抖动'),
  fill('fill', '进度填充'),
  press('press', '按压'),
  lift('lift', '抬起'),
  starfield('starfield', '星点'),
  runner('runner', '小人跑'),
  blocks('blocks', '分段填充'),
  squish('squish', '压扁'),
  sink('sink', '下沉'),
  tilt('tilt', '倾斜'),
  hover('hover', '上浮'),
  rain('rain', '雨滴'),
  bubbles('bubbles', '光点'),
  fireworks('fireworks', '烟花'),
  snow('snow', '飘雪'),
  pop('pop', '回弹'),
  breathe('breathe', '呼吸'),
  shimmer('shimmer', '流光扫过'),
  scan('scan', '扫描线'),
  borderPulse('borderPulse', '边框流光');

  const MotionEffectKind(this.key, this.label);

  final String key;
  final String label;

  /// 性能不足或不可用时的降级目标；`fade` 与 `none` 是地板。
  MotionEffectKind get fallback => switch (this) {
    MotionEffectKind.none => MotionEffectKind.none,
    MotionEffectKind.fade => MotionEffectKind.fade,
    MotionEffectKind.slideFade => MotionEffectKind.fade,
    MotionEffectKind.scaleFade => MotionEffectKind.fade,
    MotionEffectKind.sizeFade => MotionEffectKind.fade,
    MotionEffectKind.split => MotionEffectKind.sizeFade,
    MotionEffectKind.shatter => MotionEffectKind.dissolve,
    MotionEffectKind.dissolve => MotionEffectKind.sizeFade,
    MotionEffectKind.shake => MotionEffectKind.fade,
    MotionEffectKind.fill => MotionEffectKind.fill,
    MotionEffectKind.press => MotionEffectKind.press,
    MotionEffectKind.lift => MotionEffectKind.lift,
    MotionEffectKind.starfield => MotionEffectKind.none,
    MotionEffectKind.runner => MotionEffectKind.fill,
    MotionEffectKind.blocks => MotionEffectKind.fill,
    MotionEffectKind.squish => MotionEffectKind.press,
    MotionEffectKind.sink => MotionEffectKind.press,
    MotionEffectKind.tilt => MotionEffectKind.lift,
    MotionEffectKind.hover => MotionEffectKind.lift,
    MotionEffectKind.rain => MotionEffectKind.starfield,
    MotionEffectKind.bubbles => MotionEffectKind.starfield,
    MotionEffectKind.fireworks => MotionEffectKind.none,
    MotionEffectKind.snow => MotionEffectKind.none,
    MotionEffectKind.pop => MotionEffectKind.fade,
    MotionEffectKind.breathe => MotionEffectKind.none,
    MotionEffectKind.shimmer => MotionEffectKind.none,
    MotionEffectKind.scan => MotionEffectKind.none,
    MotionEffectKind.borderPulse => MotionEffectKind.none,
  };

  static MotionEffectKind? parse(String name) => switch (name.trim()) {
    'none' => MotionEffectKind.none,
    'fade' => MotionEffectKind.fade,
    'slideFade' || 'slide' => MotionEffectKind.slideFade,
    'scaleFade' || 'scale' => MotionEffectKind.scaleFade,
    'sizeFade' || 'size' => MotionEffectKind.sizeFade,
    'split' || 'tear' => MotionEffectKind.split,
    'shatter' => MotionEffectKind.shatter,
    'dissolve' => MotionEffectKind.dissolve,
    'shake' => MotionEffectKind.shake,
    'fill' || 'progressFill' => MotionEffectKind.fill,
    'press' => MotionEffectKind.press,
    'lift' => MotionEffectKind.lift,
    'starfield' || 'stars' => MotionEffectKind.starfield,
    'runner' || 'progressRunner' => MotionEffectKind.runner,
    'blocks' || 'progressBlocks' => MotionEffectKind.blocks,
    'squish' => MotionEffectKind.squish,
    'sink' => MotionEffectKind.sink,
    'tilt' => MotionEffectKind.tilt,
    'hover' => MotionEffectKind.hover,
    'rain' => MotionEffectKind.rain,
    'bubbles' => MotionEffectKind.bubbles,
    'fireworks' => MotionEffectKind.fireworks,
    'snow' => MotionEffectKind.snow,
    'pop' => MotionEffectKind.pop,
    'breathe' || 'breathing' => MotionEffectKind.breathe,
    'shimmer' => MotionEffectKind.shimmer,
    'scan' => MotionEffectKind.scan,
    'borderPulse' ||
    'borderGlow' ||
    'borderFlow' => MotionEffectKind.borderPulse,
    _ => null,
  };
}

/// 每个效果支持的驱动类型；事件白名单只能包含与事件驱动匹配的效果。
const Map<MotionEffectKind, Set<MotionDriver>> motionEffectDrivers = {
  MotionEffectKind.none: {
    MotionDriver.enter,
    MotionDriver.exit,
    MotionDriver.replay,
    MotionDriver.state,
    MotionDriver.progress,
    MotionDriver.ambient,
    MotionDriver.gesture,
    MotionDriver.loop,
  },
  MotionEffectKind.fade: {
    MotionDriver.enter,
    MotionDriver.exit,
    MotionDriver.replay,
  },
  MotionEffectKind.slideFade: {
    MotionDriver.enter,
    MotionDriver.exit,
    MotionDriver.replay,
  },
  MotionEffectKind.scaleFade: {
    MotionDriver.enter,
    MotionDriver.exit,
    MotionDriver.replay,
  },
  MotionEffectKind.sizeFade: {
    MotionDriver.enter,
    MotionDriver.exit,
    MotionDriver.replay,
  },
  MotionEffectKind.split: {
    MotionDriver.enter,
    MotionDriver.exit,
    MotionDriver.replay,
  },
  MotionEffectKind.shatter: {
    MotionDriver.enter,
    MotionDriver.exit,
    MotionDriver.replay,
  },
  MotionEffectKind.dissolve: {
    MotionDriver.enter,
    MotionDriver.exit,
    MotionDriver.replay,
  },
  MotionEffectKind.shake: {MotionDriver.replay},
  MotionEffectKind.fill: {MotionDriver.progress},
  MotionEffectKind.press: {MotionDriver.state},
  MotionEffectKind.lift: {MotionDriver.gesture},
  MotionEffectKind.starfield: {MotionDriver.ambient},
  MotionEffectKind.runner: {MotionDriver.progress},
  MotionEffectKind.blocks: {MotionDriver.progress},
  MotionEffectKind.squish: {MotionDriver.state},
  MotionEffectKind.sink: {MotionDriver.state},
  MotionEffectKind.tilt: {MotionDriver.gesture},
  MotionEffectKind.hover: {MotionDriver.gesture},
  MotionEffectKind.rain: {MotionDriver.ambient},
  MotionEffectKind.bubbles: {MotionDriver.ambient},
  MotionEffectKind.fireworks: {MotionDriver.replay},
  MotionEffectKind.snow: {MotionDriver.replay},
  MotionEffectKind.pop: {MotionDriver.replay},
  MotionEffectKind.breathe: {MotionDriver.loop},
  MotionEffectKind.shimmer: {MotionDriver.loop},
  MotionEffectKind.scan: {MotionDriver.loop},
  MotionEffectKind.borderPulse: {MotionDriver.loop},
};

/// 效果预设档位：软 / 标准 / 强硬。
enum MotionTier {
  soft('soft', '柔和'),
  standard('default', '标准'),
  strong('strong', '强硬');

  const MotionTier(this.key, this.label);

  final String key;
  final String label;

  static MotionTier? parse(String name) => switch (name.trim()) {
    'soft' => MotionTier.soft,
    'default' || 'standard' => MotionTier.standard,
    'strong' => MotionTier.strong,
    _ => null,
  };
}

/// 每个效果允许主题在 `params` 里覆盖的字段白名单。
const Map<MotionEffectKind, Set<String>> motionEffectParams = {
  MotionEffectKind.none: <String>{},
  MotionEffectKind.fade: <String>{},
  MotionEffectKind.slideFade: {'dx', 'dy'},
  MotionEffectKind.scaleFade: {'scale'},
  MotionEffectKind.sizeFade: <String>{},
  MotionEffectKind.split: {'angle', 'gap', 'spin'},
  MotionEffectKind.shatter: {'cols', 'rows', 'spread', 'spin'},
  MotionEffectKind.dissolve: {'cols', 'rows'},
  MotionEffectKind.shake: {'amplitude'},
  MotionEffectKind.fill: <String>{},
  MotionEffectKind.press: {'scale'},
  MotionEffectKind.lift: {'scale'},
  MotionEffectKind.starfield: <String>{},
  MotionEffectKind.runner: {'bounce'},
  MotionEffectKind.blocks: {'cols'},
  MotionEffectKind.squish: {'stretch'},
  MotionEffectKind.sink: {'depth'},
  MotionEffectKind.tilt: {'angle', 'scale'},
  MotionEffectKind.hover: {'rise', 'scale'},
  MotionEffectKind.rain: <String>{},
  MotionEffectKind.bubbles: <String>{},
  MotionEffectKind.fireworks: {'count', 'spread'},
  MotionEffectKind.snow: {'count', 'spread'},
  MotionEffectKind.pop: {'scale'},
  MotionEffectKind.breathe: {'depth'},
  MotionEffectKind.shimmer: {'width'},
  MotionEffectKind.scan: {'thickness'},
  MotionEffectKind.borderPulse: {'length', 'thickness'},
};

/// 参数编辑规格：中文标签、安全范围、步进与是否整数。
class MotionParamSpec {
  const MotionParamSpec({
    required this.label,
    required this.min,
    required this.max,
    required this.step,
    this.integer = false,
  });

  final String label;
  final double min;
  final double max;
  final double step;
  final bool integer;

  double clampValue(double value) {
    final clamped = value.clamp(min, max).toDouble();
    return integer ? clamped.roundToDouble() : clamped;
  }
}

/// 各效果模板可调参数的顺序化规格（与 [motionEffectParams] 白名单一致）。
const Map<MotionEffectKind, Map<String, MotionParamSpec>> motionParamSpecs = {
  MotionEffectKind.slideFade: {
    'dx': MotionParamSpec(label: '横向偏移', min: -2, max: 2, step: 0.05),
    'dy': MotionParamSpec(label: '纵向偏移', min: -2, max: 2, step: 0.05),
  },
  MotionEffectKind.scaleFade: {
    'scale': MotionParamSpec(label: '起始缩放', min: 0.5, max: 1, step: 0.02),
  },
  MotionEffectKind.split: {
    'angle': MotionParamSpec(label: '角度', min: -180, max: 180, step: 5),
    'gap': MotionParamSpec(label: '间隙', min: 0, max: 1.5, step: 0.05),
    'spin': MotionParamSpec(label: '旋转', min: 0, max: 1, step: 0.05),
  },
  MotionEffectKind.shatter: {
    'cols': MotionParamSpec(
      label: '列数',
      min: 2,
      max: 8,
      step: 1,
      integer: true,
    ),
    'rows': MotionParamSpec(
      label: '行数',
      min: 2,
      max: 6,
      step: 1,
      integer: true,
    ),
    'spread': MotionParamSpec(label: '扩散', min: 0, max: 4, step: 0.1),
    'spin': MotionParamSpec(label: '旋转', min: 0, max: 3, step: 0.1),
  },
  MotionEffectKind.dissolve: {
    'cols': MotionParamSpec(
      label: '列数',
      min: 2,
      max: 16,
      step: 1,
      integer: true,
    ),
    'rows': MotionParamSpec(
      label: '行数',
      min: 2,
      max: 12,
      step: 1,
      integer: true,
    ),
  },
  MotionEffectKind.shake: {
    'amplitude': MotionParamSpec(label: '幅度', min: 0, max: 0.2, step: 0.005),
  },
  MotionEffectKind.press: {
    'scale': MotionParamSpec(label: '按下缩放', min: 0.85, max: 1, step: 0.01),
  },
  MotionEffectKind.lift: {
    'scale': MotionParamSpec(label: '抬起缩放', min: 1, max: 1.25, step: 0.01),
  },
  MotionEffectKind.runner: {
    'bounce': MotionParamSpec(label: '弹跳', min: 0, max: 1, step: 0.05),
  },
  MotionEffectKind.blocks: {
    'cols': MotionParamSpec(
      label: '列数',
      min: 4,
      max: 24,
      step: 1,
      integer: true,
    ),
  },
  MotionEffectKind.squish: {
    'stretch': MotionParamSpec(label: '拉伸', min: 0, max: 0.25, step: 0.01),
  },
  MotionEffectKind.sink: {
    'depth': MotionParamSpec(label: '下沉深度', min: 0, max: 0.15, step: 0.005),
  },
  MotionEffectKind.tilt: {
    'angle': MotionParamSpec(label: '角度', min: 0, max: 15, step: 1),
    'scale': MotionParamSpec(label: '缩放', min: 1, max: 1.15, step: 0.01),
  },
  MotionEffectKind.hover: {
    'rise': MotionParamSpec(label: '上浮', min: 0, max: 0.25, step: 0.01),
    'scale': MotionParamSpec(label: '缩放', min: 1, max: 1.15, step: 0.01),
  },
  MotionEffectKind.fireworks: {
    'count': MotionParamSpec(
      label: '粒子数量',
      min: 4,
      max: 32,
      step: 1,
      integer: true,
    ),
    'spread': MotionParamSpec(label: '扩散', min: 0.4, max: 2, step: 0.05),
  },
  MotionEffectKind.snow: {
    'count': MotionParamSpec(
      label: '粒子数量',
      min: 4,
      max: 32,
      step: 1,
      integer: true,
    ),
    'spread': MotionParamSpec(label: '扩散', min: 0.4, max: 2, step: 0.05),
  },
  MotionEffectKind.pop: {
    'scale': MotionParamSpec(label: '回弹幅度', min: 0, max: 0.3, step: 0.01),
  },
  MotionEffectKind.breathe: {
    'depth': MotionParamSpec(label: '呼吸深度', min: 0.05, max: 0.85, step: 0.05),
  },
  MotionEffectKind.shimmer: {
    'width': MotionParamSpec(label: '光带宽度', min: 0.1, max: 0.8, step: 0.02),
  },
  MotionEffectKind.scan: {
    'thickness': MotionParamSpec(
      label: '扫描线粗细',
      min: 0.02,
      max: 0.25,
      step: 0.01,
    ),
  },
  MotionEffectKind.borderPulse: {
    'length': MotionParamSpec(label: '流光线长', min: 0.05, max: 0.7, step: 0.02),
    'thickness': MotionParamSpec(label: '边框粗细', min: 1.5, max: 6, step: 0.5),
  },
};

/// 档位对应的默认参数；`params` 只覆盖白名单里的字段。
Map<String, double> motionTierParams(MotionEffectKind effect, MotionTier tier) {
  return switch (effect) {
    MotionEffectKind.slideFade => {
      'dx': 0,
      'dy': switch (tier) {
        MotionTier.soft => 0.04,
        MotionTier.standard => 0.10,
        MotionTier.strong => 0.22,
      },
    },
    MotionEffectKind.scaleFade => {
      'scale': switch (tier) {
        MotionTier.soft => 0.96,
        MotionTier.standard => 0.90,
        MotionTier.strong => 0.80,
      },
    },
    MotionEffectKind.split => {
      'angle': 0,
      'gap': switch (tier) {
        MotionTier.soft => 0.06,
        MotionTier.standard => 0.12,
        MotionTier.strong => 0.24,
      },
      'spin': switch (tier) {
        MotionTier.soft => 0.02,
        MotionTier.standard => 0.04,
        MotionTier.strong => 0.08,
      },
    },
    MotionEffectKind.shatter => {
      'cols': switch (tier) {
        MotionTier.soft => 3,
        MotionTier.standard => 5,
        MotionTier.strong => 8,
      },
      'rows': switch (tier) {
        MotionTier.soft => 2,
        MotionTier.standard => 3,
        MotionTier.strong => 4,
      },
      'spread': switch (tier) {
        MotionTier.soft => 0.6,
        MotionTier.standard => 1.0,
        MotionTier.strong => 1.5,
      },
      'spin': switch (tier) {
        MotionTier.soft => 0.4,
        MotionTier.standard => 0.7,
        MotionTier.strong => 1.1,
      },
    },
    MotionEffectKind.dissolve => {
      'cols': switch (tier) {
        MotionTier.soft => 6,
        MotionTier.standard => 8,
        MotionTier.strong => 12,
      },
      'rows': switch (tier) {
        MotionTier.soft => 4,
        MotionTier.standard => 6,
        MotionTier.strong => 8,
      },
    },
    MotionEffectKind.shake => {
      'amplitude': switch (tier) {
        MotionTier.soft => 0.015,
        MotionTier.standard => 0.035,
        MotionTier.strong => 0.06,
      },
    },
    MotionEffectKind.press => {
      'scale': switch (tier) {
        MotionTier.soft => 0.985,
        MotionTier.standard => 0.97,
        MotionTier.strong => 0.94,
      },
    },
    MotionEffectKind.lift => {
      'scale': switch (tier) {
        MotionTier.soft => 1.02,
        MotionTier.standard => 1.04,
        MotionTier.strong => 1.08,
      },
    },
    MotionEffectKind.runner => {
      'bounce': switch (tier) {
        MotionTier.soft => 0.4,
        MotionTier.standard => 0.7,
        MotionTier.strong => 1.0,
      },
    },
    MotionEffectKind.blocks => {
      'cols': switch (tier) {
        MotionTier.soft => 8,
        MotionTier.standard => 12,
        MotionTier.strong => 16,
      },
    },
    MotionEffectKind.squish => {
      'stretch': switch (tier) {
        MotionTier.soft => 0.06,
        MotionTier.standard => 0.12,
        MotionTier.strong => 0.20,
      },
    },
    MotionEffectKind.sink => {
      'depth': switch (tier) {
        MotionTier.soft => 0.02,
        MotionTier.standard => 0.05,
        MotionTier.strong => 0.08,
      },
    },
    MotionEffectKind.tilt => {
      'angle': switch (tier) {
        MotionTier.soft => 2,
        MotionTier.standard => 4,
        MotionTier.strong => 7,
      },
      'scale': switch (tier) {
        MotionTier.soft => 1.02,
        MotionTier.standard => 1.04,
        MotionTier.strong => 1.07,
      },
    },
    MotionEffectKind.hover => {
      'rise': switch (tier) {
        MotionTier.soft => 0.02,
        MotionTier.standard => 0.05,
        MotionTier.strong => 0.09,
      },
      'scale': switch (tier) {
        MotionTier.soft => 1.02,
        MotionTier.standard => 1.04,
        MotionTier.strong => 1.06,
      },
    },
    MotionEffectKind.fireworks => {
      'count': switch (tier) {
        MotionTier.soft => 8,
        MotionTier.standard => 12,
        MotionTier.strong => 18,
      },
      'spread': switch (tier) {
        MotionTier.soft => 0.85,
        MotionTier.standard => 1.0,
        MotionTier.strong => 1.25,
      },
    },
    MotionEffectKind.snow => {
      'count': switch (tier) {
        MotionTier.soft => 10,
        MotionTier.standard => 16,
        MotionTier.strong => 24,
      },
      'spread': switch (tier) {
        MotionTier.soft => 0.9,
        MotionTier.standard => 1.1,
        MotionTier.strong => 1.35,
      },
    },
    MotionEffectKind.pop => {
      'scale': switch (tier) {
        MotionTier.soft => 0.04,
        MotionTier.standard => 0.08,
        MotionTier.strong => 0.14,
      },
    },
    MotionEffectKind.breathe => {
      'depth': switch (tier) {
        MotionTier.soft => 0.32,
        MotionTier.standard => 0.55,
        MotionTier.strong => 0.72,
      },
    },
    MotionEffectKind.shimmer => {
      'width': switch (tier) {
        MotionTier.soft => 0.2,
        MotionTier.standard => 0.3,
        MotionTier.strong => 0.42,
      },
    },
    MotionEffectKind.scan => {
      'thickness': switch (tier) {
        MotionTier.soft => 0.03,
        MotionTier.standard => 0.06,
        MotionTier.strong => 0.1,
      },
    },
    MotionEffectKind.borderPulse => {
      'length': switch (tier) {
        MotionTier.soft => 0.22,
        MotionTier.standard => 0.32,
        MotionTier.strong => 0.44,
      },
      'thickness': switch (tier) {
        MotionTier.soft => 2.8,
        MotionTier.standard => 3.8,
        MotionTier.strong => 5.0,
      },
    },
    _ => const <String, double>{},
  };
}

/// 把白名单参数夹到安全范围，避免主题写出离谱数值。
void clampMotionParams(MotionEffectKind effect, Map<String, double> params) {
  double clamp(String key, double min, double max) {
    final value = params[key];
    if (value == null) return 0;
    final next = value.clamp(min, max).toDouble();
    params[key] = next;
    return next;
  }

  switch (effect) {
    case MotionEffectKind.slideFade:
      clamp('dx', -2, 2);
      clamp('dy', -2, 2);
    case MotionEffectKind.scaleFade:
      clamp('scale', 0.5, 1.0);
    case MotionEffectKind.split:
      clamp('angle', -180, 180);
      clamp('gap', 0, 1.5);
      clamp('spin', 0, 1);
    case MotionEffectKind.shatter:
      final cols = clamp('cols', 2, 8).roundToDouble();
      final rows = clamp('rows', 2, 6).roundToDouble();
      params['cols'] = cols;
      params['rows'] = rows;
      clamp('spread', 0, 4);
      clamp('spin', 0, 3);
    case MotionEffectKind.dissolve:
      final cols = clamp('cols', 2, 16).roundToDouble();
      final rows = clamp('rows', 2, 12).roundToDouble();
      params['cols'] = cols;
      params['rows'] = rows;
    case MotionEffectKind.shake:
      clamp('amplitude', 0, 0.2);
    case MotionEffectKind.press:
      clamp('scale', 0.85, 1.0);
    case MotionEffectKind.lift:
      clamp('scale', 1.0, 1.25);
    case MotionEffectKind.runner:
      clamp('bounce', 0, 1);
    case MotionEffectKind.blocks:
      params['cols'] = clamp('cols', 4, 24).roundToDouble();
    case MotionEffectKind.squish:
      clamp('stretch', 0, 0.25);
    case MotionEffectKind.sink:
      clamp('depth', 0, 0.15);
    case MotionEffectKind.tilt:
      clamp('angle', 0, 15);
      clamp('scale', 1.0, 1.15);
    case MotionEffectKind.hover:
      clamp('rise', 0, 0.25);
      clamp('scale', 1.0, 1.15);
    case MotionEffectKind.fireworks:
    case MotionEffectKind.snow:
      params['count'] = clamp('count', 4, 32).roundToDouble();
      clamp('spread', 0.4, 2.0);
    case MotionEffectKind.pop:
      clamp('scale', 0, 0.3);
    case MotionEffectKind.breathe:
      clamp('depth', 0.05, 0.85);
    case MotionEffectKind.shimmer:
      clamp('width', 0.1, 0.8);
    case MotionEffectKind.scan:
      clamp('thickness', 0.02, 0.25);
    case MotionEffectKind.borderPulse:
      clamp('length', 0.05, 0.7);
      clamp('thickness', 1.5, 6);
    case MotionEffectKind.none:
    case MotionEffectKind.fade:
    case MotionEffectKind.sizeFade:
    case MotionEffectKind.fill:
    case MotionEffectKind.starfield:
    case MotionEffectKind.rain:
    case MotionEffectKind.bubbles:
      break;
  }
}

/// 粒子类效果（烟花 / 飘雪）：渲染在文字或点击位置周围，不改变组件布局。
bool isMotionParticleEffect(MotionEffectKind effect) =>
    effect == MotionEffectKind.fireworks || effect == MotionEffectKind.snow;

/// 环境背景效果（星点 / 雨滴 / 光点）：由 PixelAmbientBackdrop 绘制。
bool isMotionAmbientEffect(MotionEffectKind effect) =>
    effect == MotionEffectKind.starfield ||
    effect == MotionEffectKind.rain ||
    effect == MotionEffectKind.bubbles;
