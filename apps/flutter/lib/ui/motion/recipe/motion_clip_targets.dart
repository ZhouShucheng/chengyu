import '../events/motion_event.dart';
import 'motion_clip.dart';

/// 全局操作（默认入口）对应的整体动画。
enum MotionOperation {
  homeCardOpen(
    'homeCardOpen',
    '首页卡片打开（默认）',
    MotionClipScope.cardOpen,
    MotionEvent.homeCardOpen,
    'builtin-enter-pop',
  ),
  drawerToggle(
    'drawerToggle',
    '三横线侧边栏',
    MotionClipScope.drawer,
    MotionEvent.drawerOpen,
    'builtin-drawer-fold-x',
  ),
  parseLoading(
    'parseLoading',
    '解析中卡片',
    MotionClipScope.parsingCard,
    MotionEvent.contentSwap,
    'builtin-loading-breathe',
  ),
  recommendSourceTap(
    'recommendSourceTap',
    '推荐源点击',
    MotionClipScope.tapFeedback,
    MotionEvent.screenTap,
    'builtin-tap-snow',
  );

  const MotionOperation(
    this.key,
    this.label,
    this.scope,
    this.event,
    this.defaultClipId,
  );

  final String key;
  final String label;
  final MotionClipScope scope;

  /// 未显式选择成品动画时用于回落的传统事件配方。
  final MotionEvent event;
  final String defaultClipId;

  static MotionOperation? parse(String key) {
    final text = key.trim();
    for (final operation in values) {
      if (operation.key == text) return operation;
    }
    return null;
  }
}

/// 具名按钮：设置专属按下动画时只影响对应控件（通用按钮作为兜底）。
class MotionControlAnchor {
  const MotionControlAnchor(this.id, this.label);

  final String id;
  final String label;
}

const anyButtonMotionAnchorId = 'any.button';

const List<MotionControlAnchor> motionControlAnchors = [
  MotionControlAnchor(anyButtonMotionAnchorId, '通用按钮'),
  MotionControlAnchor('parse.submit', '解析页 · 解析按钮'),
];

/// 「应用位置」的保存位置：操作与卡片写 `assignments`，按钮写 `bindings`。
enum MotionTargetStorage { assignments, bindings }

/// 统一「应用位置」条目：操作、卡片、按钮在界面上共用同一套选择和编辑交互。
class MotionApplicationTarget {
  const MotionApplicationTarget({
    required this.key,
    required this.label,
    required this.roleLabel,
    required this.scope,
    required this.storage,
    this.tileId,
    this.anchorId,
    this.fallbackOperation,
    this.canInheritDefault = false,
  });

  final String key;
  final String label;

  /// 位置说明：打开页面 / 打开与关闭 / 按钮按下。
  final String roleLabel;
  final MotionClipScope scope;
  final MotionTargetStorage storage;

  /// 首页卡片对应的模块 id（仅卡片行）。
  final String? tileId;

  /// 按钮锚点 id（仅按钮行）。
  final String? anchorId;

  /// 未显式选择时用于回落的默认操作。
  final MotionOperation? fallbackOperation;

  /// 是否可以清除选择、跟随默认（卡片行跟随默认卡片动画，按钮跟随默认）。
  final bool canInheritDefault;

  bool get usesBindings => storage == MotionTargetStorage.bindings;
}

const Map<String, String> _homeTileLabels = {
  'parse': '解析',
  'music': '音乐',
  'ledger': '记账',
  'notes': '笔记',
};

const List<String> homeCardTargetTileIds = [
  'parse',
  'music',
  'ledger',
  'notes',
];

/// 统一「应用位置」列表顺序：默认卡片打开 → 四张首页卡片 → 侧边栏 → 按钮。
final List<MotionApplicationTarget> motionApplicationTargets =
    List.unmodifiable([
      const MotionApplicationTarget(
        key: 'homeCardOpen',
        label: '首页卡片打开（默认）',
        roleLabel: '打开页面',
        scope: MotionClipScope.cardOpen,
        storage: MotionTargetStorage.assignments,
        fallbackOperation: MotionOperation.homeCardOpen,
      ),
      for (final id in homeCardTargetTileIds)
        MotionApplicationTarget(
          key: 'homeCardOpen.$id',
          label: '首页卡片 · ${_homeTileLabels[id] ?? id}',
          roleLabel: '打开页面',
          scope: MotionClipScope.cardOpen,
          storage: MotionTargetStorage.assignments,
          tileId: id,
          fallbackOperation: MotionOperation.homeCardOpen,
          canInheritDefault: true,
        ),
      const MotionApplicationTarget(
        key: 'drawerToggle',
        label: '三横线侧边栏',
        roleLabel: '打开 / 关闭',
        scope: MotionClipScope.drawer,
        storage: MotionTargetStorage.assignments,
        fallbackOperation: MotionOperation.drawerToggle,
      ),
      const MotionApplicationTarget(
        key: 'parseLoading',
        label: '解析中卡片',
        roleLabel: '解析中',
        scope: MotionClipScope.parsingCard,
        storage: MotionTargetStorage.assignments,
        fallbackOperation: MotionOperation.parseLoading,
      ),
      const MotionApplicationTarget(
        key: 'recommendSourceTap',
        label: '推荐源点击',
        roleLabel: '点击反馈',
        scope: MotionClipScope.tapFeedback,
        storage: MotionTargetStorage.assignments,
        fallbackOperation: MotionOperation.recommendSourceTap,
      ),
      const MotionApplicationTarget(
        key: 'parse.submit',
        label: '解析页 · 解析按钮',
        roleLabel: '按钮按下',
        scope: MotionClipScope.control,
        storage: MotionTargetStorage.bindings,
        anchorId: 'parse.submit',
        canInheritDefault: true,
      ),
      const MotionApplicationTarget(
        key: anyButtonMotionAnchorId,
        label: '通用按钮',
        roleLabel: '按钮按下',
        scope: MotionClipScope.control,
        storage: MotionTargetStorage.bindings,
        anchorId: anyButtonMotionAnchorId,
        canInheritDefault: true,
      ),
    ]);

MotionApplicationTarget? motionApplicationTargetByKey(String key) {
  for (final target in motionApplicationTargets) {
    if (target.key == key) return target;
  }
  return null;
}

MotionApplicationTarget? motionApplicationTargetForTile(String tileId) {
  for (final target in motionApplicationTargets) {
    if (target.tileId == tileId) return target;
  }
  return null;
}
