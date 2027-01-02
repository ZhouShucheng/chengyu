import 'motion_trigger.dart';

/// 作用域层级：越大越具体，解析绑定优先级越高。
enum MotionScopeLevel {
  global('global', '全局', 0),
  surface('surface', '容器', 1),
  role('role', '控件类型', 2),
  anchor('anchor', '具名位置', 3),
  instance('instance', '单个实例', 4);

  const MotionScopeLevel(this.key, this.label, this.rank);

  final String key;
  final String label;
  final int rank;
}

/// 可序列化的作用域描述，例如 `anchor:recommendSource`。
class MotionTargetScope {
  const MotionTargetScope(this.level, [this.id]);

  const MotionTargetScope.global() : level = MotionScopeLevel.global, id = null;

  final MotionScopeLevel level;
  final String? id;

  String get key => id == null ? level.key : '${level.key}:$id';

  String get label => id == null ? level.label : '${level.label} · $id';

  static MotionTargetScope? parse(String value) {
    final text = value.trim();
    if (text.isEmpty) return null;
    final index = text.indexOf(':');
    final levelKey = index < 0 ? text : text.substring(0, index);
    final id = index < 0 ? null : text.substring(index + 1).trim();
    MotionScopeLevel? level;
    for (final item in MotionScopeLevel.values) {
      if (item.key == levelKey) {
        level = item;
        break;
      }
    }
    if (level == null) return null;
    if (level == MotionScopeLevel.global) {
      return const MotionTargetScope.global();
    }
    if (id == null || id.isEmpty) return null;
    return MotionTargetScope(level, id);
  }

  @override
  bool operator ==(Object other) =>
      other is MotionTargetScope && other.level == level && other.id == id;

  @override
  int get hashCode => Object.hash(level, id);

  @override
  String toString() => key;
}

/// 运行时的目标上下文：一次交互命中的具体位置、控件类型与容器。
///
/// 解析器按 instance → anchor → role → surface → global 依次查找绑定，
/// 因此具体位置天然覆盖全局事件，无需额外的指针消费逻辑。
class MotionTarget {
  const MotionTarget({
    this.instanceId,
    this.anchorId,
    this.roleId,
    this.surfaceId,
  });

  const MotionTarget.screen()
    : instanceId = null,
      anchorId = null,
      roleId = null,
      surfaceId = null;

  final String? instanceId;
  final String? anchorId;
  final String? roleId;
  final String? surfaceId;

  /// 从具体到宽泛的作用域候选。
  List<MotionTargetScope> get scopes => [
    if (instanceId != null)
      MotionTargetScope(MotionScopeLevel.instance, instanceId),
    if (anchorId != null) MotionTargetScope(MotionScopeLevel.anchor, anchorId),
    if (roleId != null) MotionTargetScope(MotionScopeLevel.role, roleId),
    if (surfaceId != null)
      MotionTargetScope(MotionScopeLevel.surface, surfaceId),
    const MotionTargetScope.global(),
  ];
}

/// 页面与角色里使用的具名目标 id。
class MotionAnchorIds {
  static const homeCard = 'homeCard';
  static const drawer = 'drawer';
  static const parsingCard = 'parsingCard';
  static const musicEmpty = 'musicEmpty';
  static const musicEmptyTarget = MotionTarget(anchorId: musicEmpty);
  static const recommendSource = 'recommendSource';
  static const parseSubmit = 'parse.submit';

  static const buttonRole = 'button';
  static const listItemRole = 'listItem';
  static const imageRole = 'image';
  static const selectionRole = 'selection';
}

/// 「位置与控件」页里的一个目标条目。
class MotionTargetEntry {
  const MotionTargetEntry({
    required this.key,
    required this.label,
    required this.roleLabel,
    required this.trigger,
    required this.scope,
    required this.target,
    this.match = const <String, String>{},
    this.canInherit = false,
  });

  final String key;
  final String label;
  final String roleLabel;
  final MotionTriggerKind trigger;
  final MotionTargetScope scope;

  /// 解析时使用的完整目标上下文（用于预览与读取生效程序）。
  final MotionTarget target;
  final Map<String, String> match;

  /// 是否可以在编辑时清除本位置绑定、回落到更宽泛的作用域。
  final bool canInherit;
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

/// 「位置与控件」统一列表顺序：卡片 → 侧边栏 → 解析 → 推荐源 → 按钮 / 列表 / 图片 / 选项。
final List<MotionTargetEntry> motionTargetEntries = List.unmodifiable([
  const MotionTargetEntry(
    key: 'homeCardOpen',
    label: '首页卡片打开（默认）',
    roleLabel: '打开页面',
    trigger: MotionTriggerKind.routeEnter,
    scope: MotionTargetScope(MotionScopeLevel.anchor, MotionAnchorIds.homeCard),
    target: MotionTarget(anchorId: MotionAnchorIds.homeCard),
  ),
  for (final id in homeCardTargetTileIds)
    MotionTargetEntry(
      key: 'homeCardOpen.$id',
      label: '首页卡片 · ${_homeTileLabels[id] ?? id}',
      roleLabel: '打开页面',
      trigger: MotionTriggerKind.routeEnter,
      scope: MotionTargetScope(MotionScopeLevel.instance, 'homeCard.$id'),
      target: MotionTarget(
        instanceId: 'homeCard.$id',
        anchorId: MotionAnchorIds.homeCard,
      ),
      canInherit: true,
    ),
  const MotionTargetEntry(
    key: 'drawerToggle',
    label: '三横线侧边栏 · 打开',
    roleLabel: '打开侧边栏',
    trigger: MotionTriggerKind.surfaceOpen,
    scope: MotionTargetScope(MotionScopeLevel.anchor, MotionAnchorIds.drawer),
    target: MotionTarget(anchorId: MotionAnchorIds.drawer, surfaceId: 'drawer'),
    match: {'surface': 'drawer'},
  ),
  const MotionTargetEntry(
    key: 'drawerToggle.close',
    label: '三横线侧边栏 · 关闭',
    roleLabel: '关闭侧边栏',
    trigger: MotionTriggerKind.surfaceClose,
    scope: MotionTargetScope(MotionScopeLevel.anchor, MotionAnchorIds.drawer),
    target: MotionTarget(anchorId: MotionAnchorIds.drawer, surfaceId: 'drawer'),
    match: {'surface': 'drawer'},
  ),
  const MotionTargetEntry(
    key: 'parseLoading',
    label: '解析中卡片',
    roleLabel: '等待循环',
    trigger: MotionTriggerKind.loadingLoop,
    scope: MotionTargetScope(
      MotionScopeLevel.anchor,
      MotionAnchorIds.parsingCard,
    ),
    target: MotionTarget(anchorId: MotionAnchorIds.parsingCard),
  ),
  const MotionTargetEntry(
    key: 'emptyMusic',
    label: '音乐空状态',
    roleLabel: '空状态出现',
    trigger: MotionTriggerKind.emptyReveal,
    scope: MotionTargetScope(
      MotionScopeLevel.anchor,
      MotionAnchorIds.musicEmpty,
    ),
    target: MotionTarget(anchorId: MotionAnchorIds.musicEmpty),
    canInherit: true,
  ),
  const MotionTargetEntry(
    key: 'recommendSourceTap',
    label: '推荐源点击',
    roleLabel: '点击反馈',
    trigger: MotionTriggerKind.tap,
    scope: MotionTargetScope(
      MotionScopeLevel.anchor,
      MotionAnchorIds.recommendSource,
    ),
    target: MotionTarget(anchorId: MotionAnchorIds.recommendSource),
  ),
  const MotionTargetEntry(
    key: 'parse.submit',
    label: '解析页 · 解析按钮',
    roleLabel: '按钮按下',
    trigger: MotionTriggerKind.press,
    scope: MotionTargetScope(
      MotionScopeLevel.anchor,
      MotionAnchorIds.parseSubmit,
    ),
    target: MotionTarget(
      anchorId: MotionAnchorIds.parseSubmit,
      roleId: MotionAnchorIds.buttonRole,
    ),
    canInherit: true,
  ),
  const MotionTargetEntry(
    key: 'any.button',
    label: '通用按钮',
    roleLabel: '按钮按下',
    trigger: MotionTriggerKind.press,
    scope: MotionTargetScope(MotionScopeLevel.role, MotionAnchorIds.buttonRole),
    target: MotionTarget(roleId: MotionAnchorIds.buttonRole),
    canInherit: true,
  ),
  const MotionTargetEntry(
    key: 'role.listItem.remove',
    label: '列表项删除',
    roleLabel: '列表项删除',
    trigger: MotionTriggerKind.itemRemove,
    scope: MotionTargetScope(
      MotionScopeLevel.role,
      MotionAnchorIds.listItemRole,
    ),
    target: MotionTarget(roleId: MotionAnchorIds.listItemRole),
    canInherit: true,
  ),
  const MotionTargetEntry(
    key: 'role.image.reveal',
    label: '图片出现',
    roleLabel: '图片出现',
    trigger: MotionTriggerKind.imageReveal,
    scope: MotionTargetScope(MotionScopeLevel.role, MotionAnchorIds.imageRole),
    target: MotionTarget(roleId: MotionAnchorIds.imageRole),
    canInherit: true,
  ),
  const MotionTargetEntry(
    key: 'role.selection.change',
    label: '选项切换',
    roleLabel: '控件状态',
    trigger: MotionTriggerKind.selectionChange,
    scope: MotionTargetScope(
      MotionScopeLevel.role,
      MotionAnchorIds.selectionRole,
    ),
    target: MotionTarget(roleId: MotionAnchorIds.selectionRole),
    canInherit: true,
  ),
]);

MotionTargetEntry? motionTargetEntryByKey(String key) {
  for (final entry in motionTargetEntries) {
    if (entry.key == key) return entry;
  }
  return null;
}
