import 'package:material_ui/material_ui.dart';

/// UI 动画事件词表。由 App 定义、固定枚举；主题包只能映射已有事件，
/// 不能新增事件。
enum MotionEvent {
  pageEnter(
    'pageEnter',
    '页面进入',
    wired: true,
    allowsNone: false,
    usesFast: false,
    defaultEffect: MotionEffectKind.slideFade,
  ),
  pageExit(
    'pageExit',
    '页面退出',
    wired: true,
    allowsNone: false,
    usesFast: false,
    defaultEffect: MotionEffectKind.slideFade,
  ),
  tabSwitch(
    'tabSwitch',
    'Tab 切换',
    wired: true,
    allowsNone: true,
    usesFast: true,
    defaultEffect: MotionEffectKind.fade,
  ),
  dialogOpen(
    'dialogOpen',
    '弹窗打开',
    wired: true,
    allowsNone: false,
    usesFast: true,
    defaultEffect: MotionEffectKind.scaleFade,
  ),
  dialogClose(
    'dialogClose',
    '弹窗关闭',
    wired: true,
    allowsNone: false,
    usesFast: true,
    defaultEffect: MotionEffectKind.scaleFade,
  ),
  popoverOpen(
    'popoverOpen',
    '浮层打开',
    wired: true,
    allowsNone: false,
    usesFast: true,
    defaultEffect: MotionEffectKind.scaleFade,
  ),
  popoverClose(
    'popoverClose',
    '浮层关闭',
    wired: true,
    allowsNone: false,
    usesFast: true,
    defaultEffect: MotionEffectKind.scaleFade,
  ),
  sheetOpen(
    'sheetOpen',
    '动作表打开',
    wired: true,
    allowsNone: false,
    usesFast: false,
    defaultEffect: MotionEffectKind.slideFade,
    defaultParams: {'dy': 1},
  ),
  sheetClose(
    'sheetClose',
    '动作表关闭',
    wired: true,
    allowsNone: false,
    usesFast: false,
    defaultEffect: MotionEffectKind.slideFade,
    defaultParams: {'dy': 1},
  ),
  toastShow(
    'toastShow',
    '轻提示出现',
    wired: true,
    allowsNone: true,
    usesFast: true,
    defaultEffect: MotionEffectKind.slideFade,
  ),
  itemAdded(
    'itemAdded',
    '列表项加入',
    wired: true,
    allowsNone: false,
    usesFast: true,
    defaultEffect: MotionEffectKind.sizeFade,
  ),
  itemRemoved(
    'itemRemoved',
    '列表项删除',
    wired: true,
    allowsNone: false,
    usesFast: true,
    defaultEffect: MotionEffectKind.sizeFade,
  ),
  contentSwap(
    'contentSwap',
    '内容替换',
    wired: true,
    allowsNone: false,
    usesFast: true,
    defaultEffect: MotionEffectKind.fade,
  ),
  submitSuccess(
    'submitSuccess',
    '提交成功',
    wired: true,
    allowsNone: false,
    usesFast: true,
    defaultEffect: MotionEffectKind.fade,
  ),
  submitFail(
    'submitFail',
    '提交失败',
    wired: true,
    allowsNone: false,
    usesFast: true,
    defaultEffect: MotionEffectKind.shake,
  ),
  themeSwitch(
    'themeSwitch',
    '主题切换',
    wired: true,
    allowsNone: true,
    usesFast: false,
    defaultEffect: MotionEffectKind.fade,
  );

  const MotionEvent(
    this.key,
    this.label, {
    required this.wired,
    required this.allowsNone,
    required this.usesFast,
    required this.defaultEffect,
    this.defaultParams = const <String, double>{},
  });

  /// 主题包 `motionEffects` 里用的键名。
  final String key;

  /// 动画预览页显示的中文名。
  final String label;

  /// 当前版本是否已接入真实交互。
  final bool wired;

  /// 装饰类事件允许主题设为 `none`；语义事件不允许关掉。
  final bool allowsNone;

  /// 默认时长取 `motion.fast` 还是 `motion.base`。
  final bool usesFast;

  final MotionEffectKind defaultEffect;

  /// 事件自带的默认参数覆盖（例如动作表从底部整屏滑入 `dy = 1`）。
  final Map<String, double> defaultParams;

  /// 退出型事件在预览页反向播放。
  bool get isExit =>
      this == pageExit ||
      this == dialogClose ||
      this == popoverClose ||
      this == sheetClose ||
      this == itemRemoved;

  static MotionEvent? parse(String name) {
    for (final event in MotionEvent.values) {
      if (event.key == name) return event;
    }
    return null;
  }
}

/// 效果词表：主题能选、能调参数，不能注入新代码。
enum MotionEffectKind {
  none('none', '无动画'),
  fade('fade', '淡入淡出'),
  slideFade('slideFade', '淡入位移'),
  scaleFade('scaleFade', '淡入缩放'),
  sizeFade('sizeFade', '收缩淡出'),
  split('split', '撕开'),
  shatter('shatter', '粉碎'),
  dissolve('dissolve', '溶解'),
  shake('shake', '抖动');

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
    _ => const <String, double>{},
  };
}

/// 一条解析完成的动画配方：事件 → 效果 + 参数 + 时长 + 曲线 + 步进帧数。
class MotionRecipe {
  const MotionRecipe({
    required this.event,
    required this.effect,
    required this.preset,
    required this.duration,
    required this.curve,
    this.steps,
    this.params = const <String, double>{},
  });

  final MotionEvent event;
  final MotionEffectKind effect;
  final MotionPreset preset;
  final Duration duration;
  final Curve curve;

  /// 离散帧步进：非空时把进度量化到 N 帧（像素主题用）。
  final int? steps;

  final Map<String, double> params;

  double param(String key, double fallback) => params[key] ?? fallback;

  /// 把 0..1 的原始进度映射成最终视觉进度：先过曲线，再按帧步进量化。
  double progress(double raw) {
    final t = curve.transform(raw.clamp(0.0, 1.0));
    final frames = steps;
    if (frames == null) return t;
    return (t * frames).floor() / frames;
  }
}

/// 主题 `motion` 可用的曲线名。
Curve? parseMotionCurve(String name) => switch (name.trim()) {
  'linear' => Curves.linear,
  'ease' => Curves.ease,
  'easeIn' => Curves.easeIn,
  'easeOut' => Curves.easeOut,
  'easeInOut' => Curves.easeInOut,
  'easeInCubic' => Curves.easeInCubic,
  'easeOutCubic' => Curves.easeOutCubic,
  'easeInOutCubic' => Curves.easeInOutCubic,
  'easeOutBack' => Curves.easeOutBack,
  'easeOutQuint' => Curves.easeOutQuint,
  'fastOutSlowIn' => Curves.fastOutSlowIn,
  _ => null,
};

/// 默认配方（主题没写 `motionEffects` 或某事件缺失时使用）。
MotionRecipe defaultMotionRecipe(
  MotionEvent event, {
  required Duration fast,
  required Duration base,
  required Curve standard,
}) => resolveMotionRecipe(
  event,
  null,
  fast: fast,
  base: base,
  standard: standard,
);

/// 解析单个事件的配方。
///
/// 规则：
/// - 未知效果 / 非法时长 / 非法帧数被忽略，回落到默认值；
/// - 语义事件写 `"effect": "none"` 直接拒绝，装饰事件允许；
/// - `params` 只接受当前效果白名单里的字段，越界值被夹到安全范围；
/// - 写入 `effect` 后，参数基数按该效果的预设档位重新计算；
/// - 事件自带的 `defaultParams` 优先于预设，主题 `params` 再覆盖它。
MotionRecipe resolveMotionRecipe(
  MotionEvent event,
  Object? raw, {
  required Duration fast,
  required Duration base,
  required Curve standard,
}) {
  var effect = event.defaultEffect;
  var preset = MotionPreset.standard;
  var duration = event.usesFast ? fast : base;
  var curve = standard;
  int? steps;
  final overrides = <String, double>{...event.defaultParams};

  if (raw is Map) {
    final rawEffect = raw['effect'];
    if (rawEffect is String) {
      final text = rawEffect.trim();
      if (text == 'none') {
        if (event.allowsNone) effect = MotionEffectKind.none;
      } else {
        final parsed = MotionEffectKind.parse(text);
        if (parsed != null && parsed != MotionEffectKind.none) effect = parsed;
      }
    }
    final rawPreset = raw['preset'];
    if (rawPreset is String) {
      preset = MotionPreset.parse(rawPreset) ?? preset;
    }
    final rawDuration = raw['duration'];
    if (rawDuration is num && rawDuration.isFinite) {
      duration = Duration(milliseconds: rawDuration.round().clamp(0, 2000));
    }
    final rawCurve = raw['curve'];
    if (rawCurve is String) {
      curve = parseMotionCurve(rawCurve) ?? curve;
    }
    final rawSteps = raw['steps'];
    if (rawSteps is num && rawSteps.isFinite) {
      final value = rawSteps.round();
      if (value >= 2 && value <= 24) steps = value;
    }
    final rawParams = raw['params'];
    if (rawParams is Map) {
      final allowed = motionEffectParams[effect] ?? const <String>{};
      rawParams.forEach((key, value) {
        if (value is num && value.isFinite && allowed.contains('$key')) {
          overrides['$key'] = value.toDouble();
        }
      });
    }
  }

  if (effect == MotionEffectKind.none) {
    steps = null;
    overrides.clear();
  }

  final params = <String, double>{
    ...motionPresetParams(effect, preset),
    ...overrides,
  };
  _clampMotionParams(effect, params);

  return MotionRecipe(
    event: event,
    effect: effect,
    preset: preset,
    duration: duration,
    curve: curve,
    steps: steps,
    params: Map.unmodifiable(params),
  );
}

/// 把白名单参数夹到安全范围，避免主题写出离谱数值。
void _clampMotionParams(MotionEffectKind effect, Map<String, double> params) {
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
    case MotionEffectKind.none:
    case MotionEffectKind.fade:
    case MotionEffectKind.sizeFade:
      break;
  }
}
