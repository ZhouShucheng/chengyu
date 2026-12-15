/// 效果词表：主题能选、能调参数，不能注入新代码。
///
/// 效果实现、预设与参数夹取集中在 `lib/ui/motion/effects/`；
/// 事件允许使用哪些效果由 `events/motion_event.dart` 的白名单决定。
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
  starfield('starfield', '星点');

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
    _ => null,
  };
}

/// 效果预设档位：软 / 标准 / 强硬。
enum MotionPreset {
  soft('soft', '柔和'),
  standard('default', '标准'),
  strong('strong', '强硬');

  const MotionPreset(this.key, this.label);

  final String key;
  final String label;

  static MotionPreset? parse(String name) => switch (name.trim()) {
    'soft' => MotionPreset.soft,
    'default' || 'standard' => MotionPreset.standard,
    'strong' => MotionPreset.strong,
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
};

/// 预设档位对应的默认参数；`params` 只覆盖白名单里的字段。
Map<String, double> motionPresetParams(
  MotionEffectKind effect,
  MotionPreset preset,
) {
  return switch (effect) {
    MotionEffectKind.slideFade => {
      'dx': 0,
      'dy': switch (preset) {
        MotionPreset.soft => 0.012,
        MotionPreset.standard => 0.02,
        MotionPreset.strong => 0.06,
      },
    },
    MotionEffectKind.scaleFade => {
      'scale': switch (preset) {
        MotionPreset.soft => 0.99,
        MotionPreset.standard => 0.98,
        MotionPreset.strong => 0.93,
      },
    },
    MotionEffectKind.split => {
      'angle': 0,
      'gap': switch (preset) {
        MotionPreset.soft => 0.06,
        MotionPreset.standard => 0.12,
        MotionPreset.strong => 0.24,
      },
      'spin': switch (preset) {
        MotionPreset.soft => 0.02,
        MotionPreset.standard => 0.04,
        MotionPreset.strong => 0.08,
      },
    },
    MotionEffectKind.shatter => {
      'cols': switch (preset) {
        MotionPreset.soft => 3,
        MotionPreset.standard => 5,
        MotionPreset.strong => 8,
      },
      'rows': switch (preset) {
        MotionPreset.soft => 2,
        MotionPreset.standard => 3,
        MotionPreset.strong => 4,
      },
      'spread': switch (preset) {
        MotionPreset.soft => 0.6,
        MotionPreset.standard => 1.0,
        MotionPreset.strong => 1.5,
      },
      'spin': switch (preset) {
        MotionPreset.soft => 0.4,
        MotionPreset.standard => 0.7,
        MotionPreset.strong => 1.1,
      },
    },
    MotionEffectKind.dissolve => {
      'cols': switch (preset) {
        MotionPreset.soft => 6,
        MotionPreset.standard => 8,
        MotionPreset.strong => 12,
      },
      'rows': switch (preset) {
        MotionPreset.soft => 4,
        MotionPreset.standard => 6,
        MotionPreset.strong => 8,
      },
    },
    MotionEffectKind.shake => {
      'amplitude': switch (preset) {
        MotionPreset.soft => 0.015,
        MotionPreset.standard => 0.035,
        MotionPreset.strong => 0.06,
      },
    },
    MotionEffectKind.press => {
      'scale': switch (preset) {
        MotionPreset.soft => 0.985,
        MotionPreset.standard => 0.97,
        MotionPreset.strong => 0.94,
      },
    },
    MotionEffectKind.lift => {
      'scale': switch (preset) {
        MotionPreset.soft => 1.02,
        MotionPreset.standard => 1.04,
        MotionPreset.strong => 1.08,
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
    case MotionEffectKind.none:
    case MotionEffectKind.fade:
    case MotionEffectKind.sizeFade:
    case MotionEffectKind.fill:
    case MotionEffectKind.starfield:
      break;
  }
}
