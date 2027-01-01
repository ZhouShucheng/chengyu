import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/runtime/motion_replay.dart';
import '../motion/model/motion_target.dart';
import '../motion/model/motion_trigger.dart';
import '../theme/app_theme.dart';
import '../theme/theme_icons.dart';
import 'pixel_controls.dart';

/// 可横向滚动的独立标签条。
///
/// 与 [PixelSegmented] 的分工：
/// - 2~4 个短选项 → [PixelSegmented]，连成一组、一眼看全；
/// - 选项多、文案长 → 这里，每项按内容宽度展开、互不相连，放不下就左右滑动，
///   不再为了塞进一屏去缩小文字。
///
/// 选中项在「程序化切换」（例如恢复上次 tab）时会滚进视野；用户点按不滚动，
/// 点得到就说明已经够用了。
class PixelChipTabs extends StatefulWidget {
  const PixelChipTabs({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.itemKeys,
    this.contentPadding = EdgeInsets.zero,
  });

  final List<({ThemeIcon icon, String label})> options;

  /// 选中项下标；传 -1 表示没有任何选中。
  final int selected;
  final ValueChanged<int> onChanged;

  /// 每项的稳定 key（测试定位用），长度与 [options] 一致时生效。
  final List<Key>? itemKeys;

  /// 滚动内容的内边距（首页留白 / 末项留白），会跟着内容一起滚动。
  ///
  /// 组件本身铺满可用宽度，右侧不额外留白时下一项会露在屏幕边缘，提示可以继续滑。
  final EdgeInsetsGeometry contentPadding;

  @override
  State<PixelChipTabs> createState() => _PixelChipTabsState();
}

class _PixelChipTabsState extends State<PixelChipTabs> {
  final ScrollController _scroll = ScrollController();
  late List<GlobalKey> _chipKeys = _buildKeys();

  /// 上一次点击的目标：由它引发的选中变化不滚动。
  int? _tapTarget;

  List<GlobalKey> _buildKeys() =>
      List<GlobalKey>.generate(widget.options.length, (_) => GlobalKey());

  @override
  void initState() {
    super.initState();
    // 恢复上次 tab 时，选中项可能在屏幕外。
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealSelected());
  }

  @override
  void didUpdateWidget(covariant PixelChipTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_chipKeys.length != widget.options.length) {
      _chipKeys = _buildKeys();
    }
    if (widget.selected == oldWidget.selected) return;
    final tapped = _tapTarget;
    _tapTarget = null;
    // 点按导致的切换不滚动：点得到就说明已经够用。
    if (tapped == widget.selected) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealSelected());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _select(int index) {
    if (index == widget.selected) return;
    _tapTarget = index;
    widget.onChanged(index);
  }

  Key? _itemKey(int index) {
    final keys = widget.itemKeys;
    if (keys == null || index >= keys.length) return null;
    return keys[index];
  }

  /// 只把选中项完整滚进视野：已可见时不动，避免页面一打开就自己滑一段。
  void _revealSelected() {
    if (!mounted || !_scroll.hasClients) return;
    final index = widget.selected;
    if (index < 0 || index >= _chipKeys.length) return;
    final box = _chipKeys[index].currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return;
    // 选中项完整可见时，当前偏移应落在 [trailing, leading] 区间内。
    final leading = viewport.getOffsetToReveal(box, 0).offset;
    final trailing = viewport.getOffsetToReveal(box, 1).offset;
    final position = _scroll.position;
    final double? target = position.pixels > leading
        ? leading
        : position.pixels < trailing
        ? trailing
        : null;
    if (target == null) return;
    _scroll.jumpTo(
      target.clamp(position.minScrollExtent, position.maxScrollExtent),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SingleChildScrollView(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      child: Padding(
        padding: widget.contentPadding,
        child: Row(
          children: [
            for (var index = 0; index < widget.options.length; index += 1)
              Padding(
                key: _chipKeys[index],
                padding: EdgeInsets.only(
                  right: index == widget.options.length - 1 ? 0 : t.metrics.xs,
                ),
                child: MotionReplay(
                  trigger: MotionTriggerKind.selectionChange,
                  signal: index == widget.selected,
                  target: const MotionTarget(
                    roleId: MotionAnchorIds.selectionRole,
                  ),
                  child: PixelChoiceChip(
                    key: _itemKey(index),
                    icon: widget.options[index].icon,
                    label: widget.options[index].label,
                    selected: index == widget.selected,
                    onTap: () => _select(index),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
