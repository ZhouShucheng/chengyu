import '../events/motion_event.dart';
import 'motion_clip.dart';

/// 可整体切换动画的操作。
enum MotionOperation {
  homeCardOpen(
    'homeCardOpen',
    '首页卡片打开',
    MotionClipScope.enter,
    MotionEvent.homeCardOpen,
    'builtin-enter-pop',
  ),
  drawerToggle(
    'drawerToggle',
    '三横线侧边栏',
    MotionClipScope.drawer,
    MotionEvent.drawerOpen,
    'builtin-drawer-fold-x',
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

/// 具名控件：设置专属动画时只影响对应控件（通用按钮作为兜底）。
class MotionControlAnchor {
  const MotionControlAnchor(this.id, this.label);

  final String id;
  final String label;
}

const anyButtonMotionAnchorId = 'any.button';

const List<MotionControlAnchor> motionControlAnchors = [
  MotionControlAnchor(anyButtonMotionAnchorId, '通用按钮（所有未单独设置的按钮）'),
  MotionControlAnchor('home.tile.parse', '首页卡片 · 解析'),
  MotionControlAnchor('home.tile.music', '首页卡片 · 音乐'),
  MotionControlAnchor('home.tile.ledger', '首页卡片 · 记账'),
  MotionControlAnchor('home.tile.notes', '首页卡片 · 笔记'),
  MotionControlAnchor('parse.submit', '解析页 · 解析按钮'),
];
