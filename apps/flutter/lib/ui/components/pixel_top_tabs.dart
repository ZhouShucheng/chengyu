import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// 顶部模块标题栏：横向可滑动、点击切换，选中项带主题色下划线。
class PixelTopTabs extends StatefulWidget {
  const PixelTopTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.keyPrefix = 'top-tab',
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  /// 每个 tab 的 ValueKey 前缀：`<keyPrefix>-<index>`。
  final String keyPrefix;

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
      child: SingleChildScrollView(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < widget.labels.length; index += 1)
              KeyedSubtree(key: _keys[index], child: _tab(context, index)),
          ],
        ),
      ),
    );
  }

  Widget _tab(BuildContext context, int index) {
    final t = context.tokens;
    final selected = index == widget.selected;
    return Semantics(
      button: true,
      selected: selected,
      label: widget.labels[index],
      child: GestureDetector(
        key: ValueKey('${widget.keyPrefix}-$index'),
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onChanged(index),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: t.metrics.md),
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
    );
  }
}
