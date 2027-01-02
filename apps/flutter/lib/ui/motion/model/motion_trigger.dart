import '../effects/motion_effect_kind.dart';
import '../events/motion_driver.dart';

/// 触发器大类：设置页与文档按此分组展示。
enum MotionTriggerCategory {
  navigation('导航与容器'),
  pointer('指针与输入'),
  gesture('手势与滑动'),
  data('数据与内容'),
  control('控件状态'),
  environment('持续与环境');

  const MotionTriggerCategory(this.label);
  final String label;
}

/// 交互触发器词表。由 App 固定定义语义；主题与预设只能通过绑定
/// 引用触发器，不能新增触发器或注入代码。
enum MotionTriggerKind {
  routeEnter(
    'route.enter',
    '页面进入',
    MotionTriggerCategory.navigation,
    MotionDriver.enter,
  ),
  routeExit(
    'route.exit',
    '页面退出',
    MotionTriggerCategory.navigation,
    MotionDriver.exit,
  ),
  tabSwitch(
    'tab.switch',
    'Tab 切换',
    MotionTriggerCategory.navigation,
    MotionDriver.replay,
  ),
  surfaceOpen(
    'surface.open',
    '浮层打开',
    MotionTriggerCategory.navigation,
    MotionDriver.enter,
  ),
  surfaceClose(
    'surface.close',
    '浮层关闭',
    MotionTriggerCategory.navigation,
    MotionDriver.exit,
  ),
  contentSwap(
    'content.swap',
    '内容替换',
    MotionTriggerCategory.navigation,
    MotionDriver.replay,
  ),
  themeChange(
    'theme.change',
    '主题切换',
    MotionTriggerCategory.navigation,
    MotionDriver.replay,
  ),
  tap('tap', '点击', MotionTriggerCategory.pointer, MotionDriver.replay),
  press('press', '按压', MotionTriggerCategory.pointer, MotionDriver.state),
  reorderLift(
    'reorder.lift',
    '拖拽抬起',
    MotionTriggerCategory.gesture,
    MotionDriver.gesture,
  ),
  reorderSettle(
    'reorder.settle',
    '拖拽落位',
    MotionTriggerCategory.gesture,
    MotionDriver.replay,
  ),
  itemAdd('item.add', '列表项加入', MotionTriggerCategory.data, MotionDriver.replay),
  itemRemove(
    'item.remove',
    '列表项删除',
    MotionTriggerCategory.data,
    MotionDriver.exit,
  ),
  actionSuccess(
    'action.success',
    '提交成功',
    MotionTriggerCategory.data,
    MotionDriver.replay,
  ),
  actionFail(
    'action.fail',
    '提交失败',
    MotionTriggerCategory.data,
    MotionDriver.replay,
  ),
  imageReveal(
    'asset.reveal',
    '图片出现',
    MotionTriggerCategory.data,
    MotionDriver.replay,
  ),
  emptyReveal(
    'empty.reveal',
    '空状态出现',
    MotionTriggerCategory.data,
    MotionDriver.replay,
  ),
  progressChange(
    'progress.change',
    '进度变化',
    MotionTriggerCategory.data,
    MotionDriver.progress,
  ),
  selectionChange(
    'selection.change',
    '选项切换',
    MotionTriggerCategory.control,
    MotionDriver.replay,
  ),
  loadingLoop(
    'loading.loop',
    '等待循环',
    MotionTriggerCategory.environment,
    MotionDriver.loop,
  ),
  ambient(
    'ambient',
    '背景动效',
    MotionTriggerCategory.environment,
    MotionDriver.ambient,
  );

  const MotionTriggerKind(this.key, this.label, this.category, this.driver);

  final String key;
  final String label;
  final MotionTriggerCategory category;
  final MotionDriver driver;

  bool get isExit => driver == MotionDriver.exit;
  bool get isLoop => driver == MotionDriver.loop;
  bool get isAmbient => driver == MotionDriver.ambient;

  /// 没有显式时长时使用主题 fast；页面 / 浮层 / 动作表 / 侧边栏 / 主题切换用 base。
  bool usesFastFor(Map<String, String> match) {
    switch (this) {
      case MotionTriggerKind.routeEnter:
      case MotionTriggerKind.routeExit:
      case MotionTriggerKind.themeChange:
        return false;
      case MotionTriggerKind.surfaceOpen:
      case MotionTriggerKind.surfaceClose:
        final surface = match['surface'];
        return surface != 'sheet' && surface != 'drawer';
      default:
        return true;
    }
  }

  /// 编辑器 / 预设里的默认效果模板。
  MotionEffectKind get defaultEffect => switch (this) {
    MotionTriggerKind.routeEnter ||
    MotionTriggerKind.routeExit ||
    MotionTriggerKind.surfaceOpen ||
    MotionTriggerKind.surfaceClose => MotionEffectKind.slideFade,
    MotionTriggerKind.tap => MotionEffectKind.fireworks,
    MotionTriggerKind.press => MotionEffectKind.press,
    MotionTriggerKind.reorderLift => MotionEffectKind.lift,
    MotionTriggerKind.reorderSettle => MotionEffectKind.pop,
    MotionTriggerKind.itemAdd ||
    MotionTriggerKind.itemRemove => MotionEffectKind.sizeFade,
    MotionTriggerKind.actionFail => MotionEffectKind.shake,
    MotionTriggerKind.progressChange => MotionEffectKind.fill,
    MotionTriggerKind.selectionChange => MotionEffectKind.pop,
    MotionTriggerKind.loadingLoop => MotionEffectKind.breathe,
    MotionTriggerKind.ambient => MotionEffectKind.none,
    _ => MotionEffectKind.fade,
  };

  static MotionTriggerKind? parse(String value) {
    final text = value.trim();
    for (final trigger in values) {
      if (trigger.key == text) return trigger;
    }
    return null;
  }
}

/// 浮层子类型；绑定里用 `match: {'surface': kind}` 区分。
enum MotionSurfaceKind {
  dialog('dialog', '弹窗'),
  popover('popover', '浮层'),
  sheet('sheet', '动作表'),
  drawer('drawer', '侧边栏'),
  toast('toast', '轻提示');

  const MotionSurfaceKind(this.key, this.label);
  final String key;
  final String label;

  static MotionSurfaceKind? parse(String? value) {
    for (final kind in values) {
      if (kind.key == value) return kind;
    }
    return null;
  }
}

/// 全局事件页面上的一个触发器条目（同一触发器可用 match 区分多个预设）。
class MotionTriggerEntry {
  const MotionTriggerEntry({
    required this.key,
    required this.label,
    required this.trigger,
    this.match = const <String, String>{},
  });

  final String key;
  final String label;
  final MotionTriggerKind trigger;
  final Map<String, String> match;
}

/// 全局事件列表：按自然顺序给出每个可配置的全局触发器。
final List<MotionTriggerEntry> motionGlobalTriggerEntries = List.unmodifiable([
  const MotionTriggerEntry(
    key: 'route.enter',
    label: '页面进入',
    trigger: MotionTriggerKind.routeEnter,
  ),
  const MotionTriggerEntry(
    key: 'route.exit',
    label: '页面退出',
    trigger: MotionTriggerKind.routeExit,
  ),
  const MotionTriggerEntry(
    key: 'tab.switch',
    label: 'Tab 切换',
    trigger: MotionTriggerKind.tabSwitch,
  ),
  for (final kind in [
    MotionSurfaceKind.dialog,
    MotionSurfaceKind.popover,
    MotionSurfaceKind.sheet,
    MotionSurfaceKind.drawer,
    MotionSurfaceKind.toast,
  ]) ...[
    MotionTriggerEntry(
      key: 'surface.open.${kind.key}',
      label: '${kind.label}打开',
      trigger: MotionTriggerKind.surfaceOpen,
      match: {'surface': kind.key},
    ),
    MotionTriggerEntry(
      key: 'surface.close.${kind.key}',
      label: '${kind.label}关闭',
      trigger: MotionTriggerKind.surfaceClose,
      match: {'surface': kind.key},
    ),
  ],
  const MotionTriggerEntry(
    key: 'content.swap',
    label: '内容替换',
    trigger: MotionTriggerKind.contentSwap,
  ),
  const MotionTriggerEntry(
    key: 'theme.change',
    label: '主题切换',
    trigger: MotionTriggerKind.themeChange,
  ),
  const MotionTriggerEntry(
    key: 'tap',
    label: '点击',
    trigger: MotionTriggerKind.tap,
  ),
  const MotionTriggerEntry(
    key: 'press',
    label: '按压',
    trigger: MotionTriggerKind.press,
  ),
  const MotionTriggerEntry(
    key: 'reorder.lift',
    label: '拖拽抬起',
    trigger: MotionTriggerKind.reorderLift,
  ),
  const MotionTriggerEntry(
    key: 'reorder.settle',
    label: '拖拽落位',
    trigger: MotionTriggerKind.reorderSettle,
  ),
  const MotionTriggerEntry(
    key: 'item.add',
    label: '列表项加入',
    trigger: MotionTriggerKind.itemAdd,
  ),
  const MotionTriggerEntry(
    key: 'item.remove',
    label: '列表项删除',
    trigger: MotionTriggerKind.itemRemove,
  ),
  const MotionTriggerEntry(
    key: 'action.success',
    label: '提交成功',
    trigger: MotionTriggerKind.actionSuccess,
  ),
  const MotionTriggerEntry(
    key: 'action.fail',
    label: '提交失败',
    trigger: MotionTriggerKind.actionFail,
  ),
  const MotionTriggerEntry(
    key: 'asset.reveal',
    label: '图片出现',
    trigger: MotionTriggerKind.imageReveal,
  ),
  const MotionTriggerEntry(
    key: 'empty.reveal',
    label: '空状态出现',
    trigger: MotionTriggerKind.emptyReveal,
  ),
  const MotionTriggerEntry(
    key: 'progress.change',
    label: '进度变化',
    trigger: MotionTriggerKind.progressChange,
  ),
  const MotionTriggerEntry(
    key: 'selection.change',
    label: '选项切换',
    trigger: MotionTriggerKind.selectionChange,
  ),
  const MotionTriggerEntry(
    key: 'ambient',
    label: '背景动效',
    trigger: MotionTriggerKind.ambient,
  ),
]);

/// 某个触发器驱动下可用的效果模板：登记的效果必须支持该驱动。
Set<MotionEffectKind> motionTemplatesForTrigger(MotionTriggerKind trigger) {
  return {
    for (final effect in MotionEffectKind.values)
      if (effect == MotionEffectKind.none ||
          (motionEffectDrivers[effect]?.contains(trigger.driver) ?? false))
        effect,
  };
}

/// 某个效果是否可用于该触发器驱动。
bool motionTemplateAllowedForTrigger(
  MotionEffectKind effect,
  MotionTriggerKind trigger,
) {
  if (effect == MotionEffectKind.none) return true;
  return motionEffectDrivers[effect]?.contains(trigger.driver) ?? false;
}
