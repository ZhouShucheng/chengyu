import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/model/motion_target.dart';
import '../motion/model/motion_trigger.dart';
import '../motion/runtime/motion_replay.dart';
import '../motion/runtime/motion_scope.dart';
import '../theme/app_theme.dart';

/// 顶部模块标题栏：横向可滑动、点击切换，选中项带主题色滑动下划线。
///
/// 下划线是一条共享指示器：切换时用弹簧从旧 tab 滑到新 tab，并在滚动容器里
/// 跟着内容一起移动；减少动画时直接跳位。
class PixelTopTabs extends StatefulWidget {
  const PixelTopTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.keyPrefix = 'top-tab',
    this.centered = false,
    this.dense = false,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  /// 每个 tab 的 ValueKey 前缀：`<keyPrefix>-<index>`。
  final String keyPrefix;

  /// true 时在可用宽度内居中；内容超出宽度时保持横向滚动。
  final bool centered;

  /// true 时收窄 tab 左右内边距，给两侧动作按钮留出更多空间。
  final bool dense;

  @override
  State<PixelTopTabs> createState() => _PixelTopTabsState();
}

class _PixelTopTabsState extends State<PixelTopTabs>
    with SingleTickerProviderStateMixin {
  final ScrollController _controller = ScrollController();
  final GlobalKey _contentKey = GlobalKey();

  /// tab 本体与下划线占位；占位用于测量实际位置，保证外观在静止时不变。
  List<GlobalKey> _keys = [];
  List<GlobalKey> _indicatorKeys = [];

  /// 下划线横向位置（滚动内容坐标系），弹簧驱动，允许中途反向。
  late final AnimationController _indicatorX;

  bool _indicatorReady = false;
  double _indicatorTop = 0;
  bool _syncScheduled = false;
  bool _pendingAnimate = false;

  @override
  void initState() {
    super.initState();
    _indicatorX = AnimationController.unbounded(vsync: this);
    _resetKeys();
    _scheduleEnsureVisible();
    _scheduleIndicatorSync(animate: false);
  }

  @override
  void didUpdateWidget(PixelTopTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    final lengthChanged = oldWidget.labels.length != widget.labels.length;
    final labelsChanged = !listEquals(oldWidget.labels, widget.labels);
    if (lengthChanged) _resetKeys();
    if (lengthChanged ||
        labelsChanged ||
        oldWidget.centered != widget.centered ||
        oldWidget.dense != widget.dense) {
      _scheduleIndicatorSync(animate: false);
    }
    if (oldWidget.selected != widget.selected) {
      _scheduleIndicatorSync(animate: true);
    }
    if (oldWidget.selected != widget.selected || lengthChanged) {
      _scheduleEnsureVisible();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 主题 token / 文字缩放变化后下划线尺寸会变，重新测量但不播动画。
    _scheduleIndicatorSync(animate: false);
  }

  @override
  void dispose() {
    _indicatorX.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _resetKeys() {
    _keys = List.generate(widget.labels.length, (_) => GlobalKey());
    _indicatorKeys = List.generate(widget.labels.length, (_) => GlobalKey());
    _indicatorReady = false;
  }

  void _scheduleEnsureVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.selected < 0 || widget.selected >= _keys.length) return;
      final target = _keys[widget.selected].currentContext;
      if (target == null) return;
      final t = context.tokens;
      Scrollable.ensureVisible(
        target,
        alignment: 0.5,
        duration: t.motion.fast,
        curve: t.motion.standard,
      );
    });
  }

  void _scheduleIndicatorSync({required bool animate}) {
    _pendingAnimate = _pendingAnimate || animate;
    if (_syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      final animate = _pendingAnimate;
      _pendingAnimate = false;
      _syncIndicator(animate: animate);
    });
  }

  void _syncIndicator({required bool animate}) {
    if (!mounted) return;
    final host = _contentKey.currentContext?.findRenderObject();
    final index = widget.selected;
    if (host is! RenderBox || !host.hasSize) return;
    if (index < 0 || index >= _indicatorKeys.length) return;
    final box = _indicatorKeys[index].currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final offset = box.localToGlobal(Offset.zero, ancestor: host);
    final ready = _indicatorReady;
    final topChanged = (_indicatorTop - offset.dy).abs() > 0.01;
    _indicatorTop = offset.dy;
    if (!ready) {
      _indicatorX
        ..stop()
        ..value = offset.dx;
      setState(() => _indicatorReady = true);
      return;
    }
    if (topChanged) setState(() {});
    final reduceMotion = readMotionSettings(context).reduceMotion;
    if (!animate || reduceMotion) {
      _indicatorX
        ..stop()
        ..value = offset.dx;
      return;
    }
    if ((_indicatorX.value - offset.dx).abs() < 0.5) {
      _indicatorX.value = offset.dx;
      return;
    }
    _indicatorX.animateWith(
      SpringSimulation(
        Springs.standardFastSpatial,
        _indicatorX.value,
        offset.dx,
        _indicatorX.velocity,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SizedBox(
      height: t.metrics.homeHeaderHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final content = widget.centered
              ? _centeredContent(context, constraints)
              : _scrollContent(context);
          return SingleChildScrollView(
            controller: _controller,
            scrollDirection: Axis.horizontal,
            child: Stack(
              key: _contentKey,
              clipBehavior: Clip.none,
              children: [
                content,
                AnimatedBuilder(
                  animation: _indicatorX,
                  builder: (context, _) {
                    if (!_indicatorReady) return const SizedBox.shrink();
                    return Positioned(
                      left: _indicatorX.value,
                      top: _indicatorTop,
                      width: t.metrics.homeTabIndicatorWidth,
                      height: t.metrics.homeTabIndicatorHeight,
                      child: IgnorePointer(
                        child: Container(
                          key: const ValueKey('top-tab-indicator'),
                          decoration: BoxDecoration(
                            color: t.colors.accent,
                            borderRadius: t.metrics.badgeRadius,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _scrollContent(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < widget.labels.length; index += 1)
          KeyedSubtree(key: _keys[index], child: _tab(context, index)),
      ],
    );
  }

  Widget _centeredContent(BuildContext context, BoxConstraints constraints) {
    final t = context.tokens;
    final count = widget.labels.length;
    final minTabWidth = t.metrics.buttonHeight + t.metrics.lg;
    final tabWidth = math.max(constraints.maxWidth / count, minTabWidth);
    return SizedBox(
      width: tabWidth * count,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < widget.labels.length; index += 1)
            SizedBox(
              width: tabWidth,
              child: KeyedSubtree(
                key: _keys[index],
                child: _tab(context, index),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tab(BuildContext context, int index) {
    final t = context.tokens;
    final selected = index == widget.selected;
    final horizontal = widget.dense ? t.metrics.xs : t.metrics.md;
    // 选中项保留指示器宽度，未选中项收起：与旧版逐 tab 下划线占位一致，
    // 静止外观不变；实际颜色由外层共享指示器绘制。
    final indicatorSlot = SizedBox(
      key: _indicatorKeys.length > index ? _indicatorKeys[index] : null,
      width: selected ? t.metrics.homeTabIndicatorWidth : 0,
      height: t.metrics.homeTabIndicatorHeight,
    );
    if (!widget.centered) {
      return Semantics(
        button: true,
        selected: selected,
        label: widget.labels[index],
        child: MotionReplay(
          trigger: MotionTriggerKind.selectionChange,
          signal: selected,
          target: const MotionTarget(roleId: MotionAnchorIds.selectionRole),
          child: GestureDetector(
            key: ValueKey('${widget.keyPrefix}-$index'),
            behavior: HitTestBehavior.opaque,
            onTap: () => widget.onChanged(index),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: horizontal),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    widget.labels[index],
                    maxLines: 1,
                    style: selected ? t.type.heading : t.type.label,
                  ),
                  SizedBox(height: t.metrics.xs),
                  indicatorSlot,
                ],
              ),
            ),
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      selected: selected,
      label: widget.labels[index],
      child: MotionReplay(
        trigger: MotionTriggerKind.selectionChange,
        signal: selected,
        target: const MotionTarget(roleId: MotionAnchorIds.selectionRole),
        child: GestureDetector(
          key: ValueKey('${widget.keyPrefix}-$index'),
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onChanged(index),
          child: SizedBox.expand(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: horizontal),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      widget.labels[index],
                      maxLines: 1,
                      softWrap: false,
                      style: selected
                          ? t.type.heading
                          : t.type.label.copyWith(color: t.colors.muted),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: t.metrics.sm,
                  child: Center(child: indicatorSlot),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
