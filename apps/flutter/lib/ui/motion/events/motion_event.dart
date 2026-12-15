import '../effects/motion_effect_kind.dart';

/// 事件由什么驱动：决定配方进度如何解释、渲染器怎么用这个进度。
enum MotionDriver {
  enter('进入'),
  exit('退出'),
  replay('重播'),
  state('状态'),
  progress('进度'),
  ambient('环境'),
  gesture('手势');

  const MotionDriver(this.label);

  final String label;
}

const Set<MotionEffectKind> _transitionEffects = {
  MotionEffectKind.fade,
  MotionEffectKind.slideFade,
  MotionEffectKind.scaleFade,
  MotionEffectKind.sizeFade,
  MotionEffectKind.split,
  MotionEffectKind.shatter,
  MotionEffectKind.dissolve,
  MotionEffectKind.shake,
};

const Set<MotionEffectKind> _decorativeEffects = {
  ..._transitionEffects,
  MotionEffectKind.none,
};

const Set<MotionEffectKind> _progressEffects = {MotionEffectKind.fill};

const Set<MotionEffectKind> _pressEffects = {MotionEffectKind.press};

const Set<MotionEffectKind> _ambientEffects = {
  MotionEffectKind.starfield,
  MotionEffectKind.none,
};

const Set<MotionEffectKind> _reorderEffects = {MotionEffectKind.lift};

/// UI 动画事件词表。由 App 定义、固定枚举；主题包只能映射已有事件，
/// 不能新增事件。每个事件带驱动类型与效果白名单：主题写白名单外的效果会被拒绝
/// 并回落到该事件的默认效果。
enum MotionEvent {
  pageEnter(
    'pageEnter',
    '页面进入',
    wired: true,
    usesFast: false,
    driver: MotionDriver.enter,
    defaultEffect: MotionEffectKind.slideFade,
    allowedEffects: _transitionEffects,
  ),
  pageExit(
    'pageExit',
    '页面退出',
    wired: true,
    usesFast: false,
    driver: MotionDriver.exit,
    defaultEffect: MotionEffectKind.slideFade,
    allowedEffects: _transitionEffects,
  ),
  tabSwitch(
    'tabSwitch',
    'Tab 切换',
    wired: true,
    usesFast: true,
    driver: MotionDriver.replay,
    defaultEffect: MotionEffectKind.fade,
    allowedEffects: _decorativeEffects,
  ),
  dialogOpen(
    'dialogOpen',
    '弹窗打开',
    wired: true,
    usesFast: true,
    driver: MotionDriver.enter,
    defaultEffect: MotionEffectKind.scaleFade,
    allowedEffects: _transitionEffects,
  ),
  dialogClose(
    'dialogClose',
    '弹窗关闭',
    wired: true,
    usesFast: true,
    driver: MotionDriver.exit,
    defaultEffect: MotionEffectKind.scaleFade,
    allowedEffects: _transitionEffects,
  ),
  popoverOpen(
    'popoverOpen',
    '浮层打开',
    wired: true,
    usesFast: true,
    driver: MotionDriver.enter,
    defaultEffect: MotionEffectKind.scaleFade,
    allowedEffects: _transitionEffects,
  ),
  popoverClose(
    'popoverClose',
    '浮层关闭',
    wired: true,
    usesFast: true,
    driver: MotionDriver.exit,
    defaultEffect: MotionEffectKind.scaleFade,
    allowedEffects: _transitionEffects,
  ),
  sheetOpen(
    'sheetOpen',
    '动作表打开',
    wired: true,
    usesFast: false,
    driver: MotionDriver.enter,
    defaultEffect: MotionEffectKind.slideFade,
    allowedEffects: _transitionEffects,
    defaultParams: {'dy': 1},
  ),
  sheetClose(
    'sheetClose',
    '动作表关闭',
    wired: true,
    usesFast: false,
    driver: MotionDriver.exit,
    defaultEffect: MotionEffectKind.slideFade,
    allowedEffects: _transitionEffects,
    defaultParams: {'dy': 1},
  ),
  toastShow(
    'toastShow',
    '轻提示出现',
    wired: true,
    usesFast: true,
    driver: MotionDriver.replay,
    defaultEffect: MotionEffectKind.slideFade,
    allowedEffects: _decorativeEffects,
  ),
  itemAdded(
    'itemAdded',
    '列表项加入',
    wired: true,
    usesFast: true,
    driver: MotionDriver.replay,
    defaultEffect: MotionEffectKind.sizeFade,
    allowedEffects: _transitionEffects,
  ),
  itemRemoved(
    'itemRemoved',
    '列表项删除',
    wired: true,
    usesFast: true,
    driver: MotionDriver.exit,
    defaultEffect: MotionEffectKind.sizeFade,
    allowedEffects: _transitionEffects,
  ),
  contentSwap(
    'contentSwap',
    '内容替换',
    wired: true,
    usesFast: true,
    driver: MotionDriver.replay,
    defaultEffect: MotionEffectKind.fade,
    allowedEffects: _transitionEffects,
  ),
  submitSuccess(
    'submitSuccess',
    '提交成功',
    wired: true,
    usesFast: true,
    driver: MotionDriver.replay,
    defaultEffect: MotionEffectKind.fade,
    allowedEffects: _transitionEffects,
  ),
  submitFail(
    'submitFail',
    '提交失败',
    wired: true,
    usesFast: true,
    driver: MotionDriver.replay,
    defaultEffect: MotionEffectKind.shake,
    allowedEffects: _transitionEffects,
  ),
  themeSwitch(
    'themeSwitch',
    '主题切换',
    wired: true,
    usesFast: false,
    driver: MotionDriver.replay,
    defaultEffect: MotionEffectKind.fade,
    allowedEffects: _decorativeEffects,
  ),
  progressUpdate(
    'progressUpdate',
    '进度变化',
    wired: true,
    usesFast: true,
    driver: MotionDriver.progress,
    defaultEffect: MotionEffectKind.fill,
    allowedEffects: _progressEffects,
  ),
  buttonPress(
    'buttonPress',
    '按钮按压',
    wired: true,
    usesFast: true,
    driver: MotionDriver.state,
    defaultEffect: MotionEffectKind.press,
    allowedEffects: _pressEffects,
  ),
  backgroundAmbient(
    'backgroundAmbient',
    '背景动效',
    wired: true,
    usesFast: false,
    driver: MotionDriver.ambient,
    defaultEffect: MotionEffectKind.none,
    allowedEffects: _ambientEffects,
  ),
  reorderLift(
    'reorderLift',
    '拖拽抬起',
    wired: true,
    usesFast: true,
    driver: MotionDriver.gesture,
    defaultEffect: MotionEffectKind.lift,
    allowedEffects: _reorderEffects,
  );

  const MotionEvent(
    this.key,
    this.label, {
    required this.wired,
    required this.usesFast,
    required this.driver,
    required this.defaultEffect,
    required this.allowedEffects,
    this.defaultParams = const <String, double>{},
  });

  /// 主题包 `motionEffects` 里用的键名。
  final String key;

  /// 动画预览页显示的中文名。
  final String label;

  /// 当前版本是否已接入真实交互。
  final bool wired;

  /// 默认时长取 `motion.fast` 还是 `motion.base`。
  final bool usesFast;

  /// 由什么驱动（过渡 / 重播 / 进度 / 状态 / 环境 / 手势）。
  final MotionDriver driver;

  final MotionEffectKind defaultEffect;

  /// 此事件允许绑定的效果白名单；主题写白名单外的效果会被拒绝。
  final Set<MotionEffectKind> allowedEffects;

  /// 事件自带的默认参数覆盖（例如动作表从底部整屏滑入 `dy = 1`）。
  final Map<String, double> defaultParams;

  /// 装饰类事件允许主题设为 `none`；语义事件不允许关掉。
  bool get allowsNone => allowedEffects.contains(MotionEffectKind.none);

  /// 退出型事件在预览页反向播放。
  bool get isExit => driver == MotionDriver.exit;

  static MotionEvent? parse(String name) {
    for (final event in MotionEvent.values) {
      if (event.key == name) return event;
    }
    return null;
  }
}
