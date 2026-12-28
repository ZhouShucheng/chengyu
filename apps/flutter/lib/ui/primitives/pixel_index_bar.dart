import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// 右侧字母索引条：竖排分组字母，点按或上下拖动跳到对应分组。
///
/// 只负责“落在哪一格”，跳转与滚动由页面处理；[active] 是当前列表所在的分组，
/// 拖动过程中临时高亮手指所在的字母。
class PixelIndexBar extends StatefulWidget {
  const PixelIndexBar({
    super.key,
    required this.labels,
    required this.active,
    required this.onSelected,
    this.onDragged,
    this.onInteractionEnd,
  });

  /// 有内容的分组字母，顺序与列表分组顺序一致（例如 `0-9`、`A`…`Z`、`#`）。
  final List<String> labels;

  /// 当前列表顶端所在分组；为空时不额外高亮。
  final String? active;

  /// 点按某个字母（页面用短动画跳过去）。
  final ValueChanged<String> onSelected;

  /// 拖动经过某个字母（页面直接跳，避免动画追不上手指）。
  final ValueChanged<String>? onDragged;

  /// 拖动 / 点按结束，页面可据此恢复被动高亮。
  final VoidCallback? onInteractionEnd;

  @override
  State<PixelIndexBar> createState() => _PixelIndexBarState();
}

class _PixelIndexBarState extends State<PixelIndexBar> {
  String? _pressed;

  void _report(Offset position, double height, {required bool dragging}) {
    if (widget.labels.isEmpty || height <= 0) return;
    final ratio = position.dy / height;
    final index = (ratio * widget.labels.length).floor().clamp(
      0,
      widget.labels.length - 1,
    );
    final label = widget.labels[index];
    if (label == _pressed) return;
    setState(() => _pressed = label);
    if (dragging) {
      (widget.onDragged ?? widget.onSelected)(label);
    } else {
      widget.onSelected(label);
    }
  }

  void _release() {
    if (_pressed == null) return;
    setState(() => _pressed = null);
    widget.onInteractionEnd?.call();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final highlight = _pressed ?? widget.active;
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        return Semantics(
          label: '字母索引',
          child: GestureDetector(
            key: const ValueKey('local-music-index'),
            behavior: HitTestBehavior.opaque,
            // 用 pan 而不是 tap + drag：`onPanDown` 在手指按下那一刻就回调，
            // 点按不会有「抬手才跳」的延迟；拖动再逐格跟手。
            onPanDown: (details) =>
                _report(details.localPosition, height, dragging: false),
            onPanUpdate: (details) =>
                _report(details.localPosition, height, dragging: true),
            onPanEnd: (_) => _release(),
            onPanCancel: _release,
            child: Container(
              width: t.metrics.indexBarWidth,
              alignment: Alignment.center,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final label in widget.labels)
                    Expanded(
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            maxLines: 1,
                            style: t.type.micro.copyWith(
                              color: label == highlight
                                  ? t.colors.accent
                                  : t.colors.label,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
