import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../motion/model/motion_target.dart';
import '../motion/model/motion_trigger.dart';
import '../motion/runtime/motion_replay.dart';
import '../theme/app_theme.dart';

/// 顶部模块标题栏：横向可滑动、点击切换，选中项带主题色下划线。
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

class _PixelTopTabsState extends State<PixelTopTabs> {
  final ScrollController _controller = ScrollController();
  List<GlobalKey> _keys = [];

  @override
  void initState() {
    super.initState();
    _keys = List.generate(widget.labels.length, (_) => GlobalKey());
    _scheduleEnsureVisible();
  }

  @override
  void didUpdateWidget(PixelTopTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.labels.length != widget.labels.length) {
      _keys = List.generate(widget.labels.length, (_) => GlobalKey());
    }
    if (oldWidget.selected != widget.selected ||
        oldWidget.labels.length != widget.labels.length) {
      _scheduleEnsureVisible();
    }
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

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SizedBox(
      height: t.metrics.homeHeaderHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (!widget.centered) {
            return SingleChildScrollView(
              controller: _controller,
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var index = 0; index < widget.labels.length; index += 1)
                    KeyedSubtree(
                      key: _keys[index],
                      child: _tab(context, index),
                    ),
                ],
              ),
            );
          }
          final count = widget.labels.length;
          final minTabWidth = t.metrics.buttonHeight + t.metrics.lg;
          final tabWidth = math.max(constraints.maxWidth / count, minTabWidth);
          return SingleChildScrollView(
            controller: _controller,
            scrollDirection: Axis.horizontal,
            child: SizedBox(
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
            ),
          );
        },
      ),
    );
  }

  Widget _tab(BuildContext context, int index) {
    final t = context.tokens;
    final selected = index == widget.selected;
    final horizontal = widget.dense ? t.metrics.xs : t.metrics.md;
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
                  AnimatedContainer(
                    duration: t.motion.fast,
                    curve: t.motion.standard,
                    width: selected ? t.metrics.homeTabIndicatorWidth : 0,
                    height: t.metrics.homeTabIndicatorHeight,
                    decoration: BoxDecoration(
                      color: t.colors.accent,
                      borderRadius: t.metrics.badgeRadius,
                    ),
                  ),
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
                  child: Center(
                    child: AnimatedContainer(
                      duration: t.motion.fast,
                      curve: t.motion.standard,
                      width: selected ? t.metrics.homeTabIndicatorWidth : 0,
                      height: t.metrics.homeTabIndicatorHeight,
                      decoration: BoxDecoration(
                        color: t.colors.accent,
                        borderRadius: t.metrics.badgeRadius,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
