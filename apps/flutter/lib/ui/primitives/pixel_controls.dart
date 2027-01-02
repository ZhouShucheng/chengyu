import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'pixel_icon.dart';

import '../motion/runtime/motion_replay.dart';
import '../motion/runtime/motion_scope.dart';
import '../motion/model/motion_target.dart';
import '../motion/model/motion_trigger.dart';
import '../motion/runtime/motion_press.dart';
import '../theme/app_theme.dart';
import '../theme/theme_icons.dart';
import 'pixel_panel.dart';
import 'pixel_pressable.dart';

/// 分段控件：带图标的选项，选中项底色与强调色描边落在一条滑动选中块上。
class PixelSegmented extends StatefulWidget {
  const PixelSegmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<({ThemeIcon icon, String label})> options;

  /// 选中项下标；传 -1 表示没有任何选中（例如被显式主题覆盖时）。
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  State<PixelSegmented> createState() => _PixelSegmentedState();
}

class _PixelSegmentedState extends State<PixelSegmented>
    with SingleTickerProviderStateMixin {
  /// 选中块所在的连续下标位置，弹簧驱动，可中途改目标。
  late final AnimationController _position;

  final GlobalKey _hostKey = GlobalKey();
  List<GlobalKey> _cellKeys = [];
  List<Rect>? _cellRects;
  double? _lastWidth;
  bool _measureScheduled = false;

  @override
  void initState() {
    super.initState();
    _position = AnimationController.unbounded(
      vsync: this,
      value: widget.selected < 0 ? 0 : widget.selected.toDouble(),
    );
    _resetCellKeys();
    _scheduleMeasure();
  }

  @override
  void didUpdateWidget(PixelSegmented oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.options.length != oldWidget.options.length) {
      _resetCellKeys();
      _cellRects = null;
      _lastWidth = null;
      _position
        ..stop()
        ..value = widget.selected < 0 ? 0 : widget.selected.toDouble();
      _scheduleMeasure();
    } else if (!listEquals(oldWidget.options, widget.options)) {
      _scheduleMeasure();
    }
    if (widget.selected != oldWidget.selected) _moveToSelected();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 主题 token / 文字缩放变化后格子尺寸会变，重新测量。
    _scheduleMeasure();
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  void _resetCellKeys() {
    _cellKeys = List<GlobalKey>.generate(
      widget.options.length,
      (_) => GlobalKey(),
    );
  }

  void _scheduleMeasure() {
    if (_measureScheduled) return;
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      _measureCells();
    });
  }

  void _measureCells() {
    if (!mounted) return;
    final host = _hostKey.currentContext?.findRenderObject();
    if (host is! RenderBox || !host.hasSize) return;
    final rects = <Rect>[];
    for (final key in _cellKeys) {
      final box = key.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return;
      final offset = box.localToGlobal(Offset.zero, ancestor: host);
      rects.add(offset & box.size);
    }
    if (_sameRects(rects, _cellRects)) return;
    setState(() => _cellRects = rects);
  }

  bool _sameRects(List<Rect> a, List<Rect>? b) {
    if (b == null || a.length != b.length) return false;
    for (var index = 0; index < a.length; index += 1) {
      if ((a[index].left - b[index].left).abs() > 0.01 ||
          (a[index].top - b[index].top).abs() > 0.01 ||
          (a[index].width - b[index].width).abs() > 0.01 ||
          (a[index].height - b[index].height).abs() > 0.01) {
        return false;
      }
    }
    return true;
  }

  void _moveToSelected() {
    final target = widget.selected;
    if (target < 0) {
      _position.stop();
      return;
    }
    if (readMotionSettings(context).reduceMotion) {
      _position
        ..stop()
        ..value = target.toDouble();
      return;
    }
    _position.animateWith(
      SpringSimulation(
        Springs.standardFastSpatial,
        _position.value,
        target.toDouble(),
        _position.velocity,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final outerRadius = t.metrics.borderRadius ?? BorderRadius.zero;
    final innerRadius = t.metrics.segmentRadius ?? BorderRadius.zero;
    // 外层边框会把内容内缩 border 宽度；端头格子要用内圈圆角才能贴合外框。
    final outerCorner = Radius.circular(
      (outerRadius.topLeft.x - t.metrics.border).clamp(0.0, double.infinity),
    );
    final count = widget.options.length;
    return Container(
      clipBehavior: t.metrics.borderRadius == null ? Clip.none : Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: t.metrics.borderRadius,
        border: Border.all(color: t.colors.frame, width: t.metrics.border),
      ),
      child: count == 0
          ? const SizedBox.shrink()
          : LayoutBuilder(
              builder: (context, constraints) {
                if (_lastWidth != constraints.maxWidth) {
                  _lastWidth = constraints.maxWidth;
                  _scheduleMeasure();
                }
                return Stack(
                  key: _hostKey,
                  children: [
                    if (widget.selected >= 0 && _cellRects != null)
                      AnimatedBuilder(
                        animation: _position,
                        builder: (context, _) {
                          final position = _displayPosition(count);
                          final rect = _plateRect(position);
                          return Positioned(
                            left: rect.left,
                            top: rect.top,
                            width: rect.width,
                            height: rect.height,
                            child: IgnorePointer(
                              child: DecoratedBox(
                                key: const ValueKey('segment-plate'),
                                decoration: BoxDecoration(
                                  color: t.colors.shade,
                                  borderRadius: _plateRadius(
                                    position,
                                    count,
                                    outerCorner,
                                    innerRadius,
                                  ),
                                  border: Border.all(
                                    color: t.colors.accent,
                                    width: t.metrics.border,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    Row(
                      children: [
                        for (var index = 0; index < count; index += 1) ...[
                          if (index > 0)
                            SizedBox(
                              width: t.metrics.border,
                              height: t.metrics.buttonHeight,
                              child: ColoredBox(color: t.colors.frame),
                            ),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => widget.onChanged(index),
                              behavior: HitTestBehavior.opaque,
                              child: KeyedSubtree(
                                key: index < _cellKeys.length
                                    ? _cellKeys[index]
                                    : null,
                                child: SizedBox(
                                  key: ValueKey('segment-$index'),
                                  height: t.metrics.buttonHeight,
                                  child: MotionReplay(
                                    trigger: MotionTriggerKind.selectionChange,
                                    signal: index == widget.selected,
                                    target: const MotionTarget(
                                      roleId: MotionAnchorIds.selectionRole,
                                    ),
                                    child: Center(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            PixelIcon(
                                              widget.options[index].icon,
                                              size: t.metrics.iconSmall,
                                              color: index == widget.selected
                                                  ? t.colors.text
                                                  : t.colors.icon,
                                            ),
                                            SizedBox(width: t.metrics.iconGap),
                                            Text(
                                              widget.options[index].label,
                                              style: index == widget.selected
                                                  ? t.type.body.copyWith(
                                                      color: t.colors.text,
                                                    )
                                                  : t.type.body.copyWith(
                                                      color: t.colors.label,
                                                    ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                );
              },
            ),
    );
  }

  /// 弹簧接近目标时吸附到整数下标，静止时与格子像素完全对齐。
  double _displayPosition(int count) {
    final raw = _position.value.clamp(0.0, (count - 1).toDouble()).toDouble();
    final nearest = raw.roundToDouble();
    return (raw - nearest).abs() < 0.01 ? nearest : raw;
  }

  /// 用相邻两格的实际布局矩形插值，静止时与格子像素对齐。
  Rect _plateRect(double position) {
    final rects = _cellRects!;
    final lower = position.floor().clamp(0, rects.length - 1);
    final upper = position.ceil().clamp(0, rects.length - 1);
    final local = position - lower;
    return Rect.lerp(rects[lower], rects[upper], local)!;
  }

  /// 选中块靠近两端时贴合外框圆角，其余位置用内圈圆角。
  BorderRadius _plateRadius(
    double position,
    int count,
    Radius outer,
    BorderRadius inner,
  ) {
    final atStart = position <= 0.001;
    final atEnd = position >= count - 1 - 0.001;
    return BorderRadius.only(
      topLeft: atStart ? outer : inner.topLeft,
      bottomLeft: atStart ? outer : inner.bottomLeft,
      topRight: atEnd ? outer : inner.topRight,
      bottomRight: atEnd ? outer : inner.bottomRight,
    );
  }
}

/// 外观卡片里那排方形操作键。
class PixelActionButton extends StatelessWidget {
  const PixelActionButton({
    super.key,
    required this.icon,
    required this.label,
    this.primary = false,
    this.enabled = true,
    this.onTap,
  });

  final ThemeIcon icon;
  final String label;
  final bool primary;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final foreground = enabled
        ? (primary ? t.colors.onAccent : t.colors.label)
        : t.colors.disabled;
    final iconForeground = enabled
        ? (primary ? t.colors.onAccent : t.colors.icon)
        : t.colors.disabled;
    return Opacity(
      opacity: enabled ? 1 : t.metrics.disabledOpacity,
      child: PixelPressable(
        onTap: enabled ? onTap : null,
        child: Container(
          height: t.metrics.actionButtonHeight,
          clipBehavior: t.metrics.borderRadius == null
              ? Clip.none
              : Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: t.metrics.borderRadius,
            color: primary ? t.colors.accent : t.colors.panel,
            border: Border.all(
              color: primary ? t.colors.accent : t.colors.frame,
              width: t.metrics.border,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              PixelIcon(icon, size: t.metrics.icon, color: iconForeground),
              SizedBox(height: t.metrics.xs),
              Text(label, style: t.type.button.copyWith(color: foreground)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 像素复选框：选中是强调色底。
class PixelCheckbox extends StatelessWidget {
  const PixelCheckbox({
    super.key,
    required this.checked,
    required this.onChanged,
    this.label,
    this.labelStyle,
    this.partial = false,
    this.enabled = true,
    this.labelMaxLines = 1,
    this.expandLabel = true,
  });

  final bool checked;

  /// 为空时只画方框，用作图片区 / 列表的多选控件。
  final String? label;

  /// 半选（例如图片只选了一部分）。
  final bool partial;
  final TextStyle? labelStyle;
  final bool enabled;
  final int labelMaxLines;

  /// 默认让标签占满剩余宽度；标题后要跟「?」等尾部控件时设为 false。
  final bool expandLabel;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final active = checked || partial;
    return GestureDetector(
      onTap: enabled ? () => onChanged(!checked) : null,
      behavior: HitTestBehavior.opaque,
      child: Row(
        mainAxisSize: expandLabel ? MainAxisSize.max : MainAxisSize.min,
        children: [
          MotionReplay(
            trigger: MotionTriggerKind.selectionChange,
            signal: (checked: checked, partial: partial),
            target: const MotionTarget(roleId: MotionAnchorIds.selectionRole),
            child: Container(
              width: t.metrics.icon,
              height: t.metrics.icon,
              decoration: BoxDecoration(
                borderRadius: t.metrics.borderRadiusScaled(0.3),
                color: active ? t.colors.accent : Colors.transparent,
                border: Border.all(
                  color: active ? t.colors.accent : t.colors.frame,
                  width: t.metrics.border,
                ),
              ),
              child: checked
                  ? PixelIcon(
                      t.icons.check,
                      size: t.metrics.iconSmall,
                      color: t.colors.onAccent,
                    )
                  : partial
                  ? PixelIcon(
                      t.icons.remove,
                      size: t.metrics.iconSmall,
                      color: t.colors.onAccent,
                    )
                  : null,
            ),
          ),
          if (label != null && label!.isNotEmpty) ...[
            SizedBox(width: t.metrics.md - 2),
            if (expandLabel)
              Expanded(child: Text(label!, style: labelStyle ?? t.type.body))
            else
              Text(label!, style: labelStyle ?? t.type.body),
          ],
        ],
      ),
    );
  }
}

/// 一行可勾选内容：复选框 + 单行说明，整行可点。
class PixelCheckRow extends StatelessWidget {
  const PixelCheckRow({
    super.key,
    required this.label,
    required this.checked,
    required this.onChanged,
    this.enabled = true,
  });

  final String label;
  final bool checked;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Opacity(
      opacity: enabled ? 1 : t.metrics.disabledOpacity,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: t.metrics.sm),
        child: PixelCheckbox(
          checked: checked,
          label: label,
          enabled: enabled,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

/// 下拉入口：只展示当前值，点击交给后续页面。
class PixelSelect extends StatelessWidget {
  const PixelSelect({
    super.key,
    required this.value,
    this.onTap,
    this.accent = false,
  });

  final String value;
  final VoidCallback? onTap;

  /// 当前有显式选择（例如已启用的自定义主题）时用强调色描边与箭头。
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelPressable(
      onTap: onTap,
      child: PixelWell(
        accent: accent,
        padding: EdgeInsets.symmetric(
          horizontal: t.metrics.md,
          vertical: t.metrics.sm + 2,
        ),
        child: Row(
          children: [
            Expanded(child: Text(value, style: t.type.body)),
            PixelIcon(
              t.icons.expandMore,
              size: t.metrics.icon,
              color: accent ? t.colors.accent : t.colors.icon,
            ),
          ],
        ),
      ),
    );
  }
}

/// 可编辑输入框：与 [PixelField] 同一套 token，用于设置页。
class PixelTextField extends StatelessWidget {
  const PixelTextField({
    super.key,
    required this.controller,
    this.hint,
    this.obscure = false,
    this.minLines = 1,
    this.maxLines = 1,
    this.keyboardType,
    this.onSubmitted,
    this.onChanged,
    this.readOnly = false,
    this.autofocus = false,
    this.verticalAlignTop = false,
    this.focusNode,
    this.textAlign,
    this.inputFormatters,
  });

  final TextEditingController controller;
  final String? hint;
  final bool obscure;
  final int minLines;
  final int maxLines;
  final TextInputType? keyboardType;
  final bool readOnly;
  final bool autofocus;

  /// 多行链接 / JSON 输入时让光标从顶部开始。
  final bool verticalAlignTop;
  final FocusNode? focusNode;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final TextAlign? textAlign;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelWell(
      padding: EdgeInsets.symmetric(
        horizontal: t.metrics.md - 2,
        vertical: t.metrics.xs,
      ),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        obscureText: obscure,
        minLines: minLines,
        maxLines: maxLines,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        textAlign: textAlign ?? TextAlign.start,
        // 键盘明暗跟随主题，避免深色主题弹出浅色键盘。
        keyboardAppearance: AppThemeScope.of(context).kind == ThemeKind.night
            ? Brightness.dark
            : Brightness.light,
        readOnly: readOnly,
        autofocus: autofocus,
        textAlignVertical: verticalAlignTop ? TextAlignVertical.top : null,
        textInputAction: maxLines == 1
            ? TextInputAction.done
            : TextInputAction.newline,
        onSubmitted: onSubmitted,
        onChanged: onChanged,
        style: t.type.body,
        cursorColor: t.colors.accent,
        decoration: InputDecoration(
          isDense: true,
          border: InputBorder.none,
          hintText: hint,
          hintStyle: t.type.caption,
        ),
      ),
    );
  }
}

/// 带标题的输入框占位。
class PixelField extends StatelessWidget {
  const PixelField({
    super.key,
    required this.label,
    required this.value,
    this.obscure = false,
  });

  final String label;
  final String value;
  final bool obscure;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.type.label),
        SizedBox(height: t.metrics.xs),
        PixelWell(
          padding: EdgeInsets.symmetric(horizontal: t.metrics.md - 2),
          child: SizedBox(
            height: t.metrics.fieldHeight,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                obscure ? '••••••••' : value,
                style: t.type.body.copyWith(
                  color: value.isEmpty
                      ? t.colors.muted
                      : t.type.body.color ?? t.colors.text,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 普通描边按钮。
class PixelButton extends StatefulWidget {
  const PixelButton({
    super.key,
    required this.label,
    this.primary = false,
    this.danger = false,
    this.expanded = false,
    this.compact = false,
    this.onTap,
    this.motionId,
  });

  final String label;
  final bool primary;

  /// 危险动作：描边与文字用 `colors.danger`，不填强调色底。
  final bool danger;
  final bool expanded;

  /// 紧凑按钮：水平内边距收窄，用于卡片底部的类型切换等短标签。
  final bool compact;
  final VoidCallback? onTap;

  /// 具名控件锚点：设置专属按压动画时只影响该按钮。
  final String? motionId;

  @override
  State<PixelButton> createState() => _PixelButtonState();
}

class _PixelButtonState extends State<PixelButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value || widget.onTap == null) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final primary = widget.primary;
    final danger = widget.danger;
    final background = primary
        ? (_pressed ? t.colors.accentDark : t.colors.accent)
        : (_pressed ? t.colors.shade : t.colors.sunk);
    final button = GestureDetector(
      onTap: widget.onTap,
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: t.metrics.buttonHeight,
        padding: EdgeInsets.symmetric(
          horizontal: widget.compact ? t.metrics.md : t.metrics.lg,
        ),
        decoration: BoxDecoration(
          borderRadius: t.metrics.buttonRadius,
          color: background,
          border: Border.all(
            color: primary
                ? t.colors.accent
                : danger
                ? t.colors.danger
                : t.colors.frame,
            width: t.metrics.border,
          ),
        ),
        child: Center(
          widthFactor: 1,
          child: Text(
            widget.label,
            style: t.type.button.copyWith(
              color: widget.onTap == null
                  ? t.colors.disabled
                  : primary
                  ? t.colors.onAccent
                  : danger
                  ? t.colors.danger
                  : t.colors.label,
            ),
          ),
        ),
      ),
    );
    final pressedButton = MotionPress(
      pressed: _pressed,
      target: MotionTarget(
        roleId: MotionAnchorIds.buttonRole,
        anchorId: widget.motionId,
      ),
      child: button,
    );
    final target = widget.expanded
        ? SizedBox(width: double.infinity, child: pressedButton)
        : pressedButton;
    // 没有回调即禁用：按钮变暗，也不响应点击。
    return widget.onTap == null
        ? Opacity(opacity: t.metrics.disabledOpacity, child: target)
        : target;
  }
}

/// 可拖动进度条：视频 / 音频拖动定位；数值范围 0–1。
///
/// 拖动过程只回调 [onChanged]，松手后回调 [onChangeEnd]；禁用时整体变暗且不响应。
class PixelSlider extends StatelessWidget {
  const PixelSlider({
    super.key,
    required this.value,
    this.onChanged,
    this.onChangeEnd,
    this.semanticLabel,
  });

  final double value;
  final ValueChanged<double>? onChanged;
  final VoidCallback? onChangeEnd;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final enabled = onChanged != null;
    final clamped = value.clamp(0.0, 1.0).toDouble();
    final thumb = t.metrics.md;
    return Semantics(
      slider: true,
      label: semanticLabel,
      value: '${(clamped * 100).round()}%',
      child: SizedBox(
        width: double.infinity,
        height: t.metrics.buttonHeight,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            void update(Offset local) {
              if (!enabled || width <= 0) return;
              onChanged?.call((local.dx / width).clamp(0.0, 1.0));
            }

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: enabled
                  ? (details) {
                      update(details.localPosition);
                      onChangeEnd?.call();
                    }
                  : null,
              onHorizontalDragStart: enabled
                  ? (details) => update(details.localPosition)
                  : null,
              onHorizontalDragUpdate: enabled
                  ? (details) => update(details.localPosition)
                  : null,
              onHorizontalDragEnd: enabled ? (_) => onChangeEnd?.call() : null,
              child: Opacity(
                opacity: enabled ? 1 : t.metrics.disabledOpacity,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Container(
                      height: t.metrics.progressHeight,
                      decoration: BoxDecoration(
                        color: t.colors.sunk,
                        borderRadius: t.metrics.borderRadiusScaled(0.35),
                        border: Border.all(
                          color: t.colors.frame,
                          width: t.metrics.border / 2,
                        ),
                      ),
                    ),
                    FractionallySizedBox(
                      widthFactor: clamped,
                      child: Container(
                        height: t.metrics.progressHeight,
                        decoration: BoxDecoration(
                          color: t.colors.accent,
                          borderRadius: t.metrics.borderRadiusScaled(0.35),
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment(clamped * 2 - 1, 0),
                      child: Container(
                        width: thumb,
                        height: thumb,
                        decoration: BoxDecoration(
                          color: t.colors.accent,
                          borderRadius: t.metrics.chipRadius,
                          border: Border.all(
                            color: t.colors.page,
                            width: t.metrics.border,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// 可选中的小标签：媒体查看器里的成品切换、下拉式的来源选择等。
class PixelChoiceChip extends StatelessWidget {
  const PixelChoiceChip({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    this.trailing,
    this.onTap,
  });

  final ThemeIcon icon;
  final String label;
  final bool selected;

  /// 尾部图标，例如下拉选择器的 `expandMore`；不传就只有前置图标。
  final ThemeIcon? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: PixelPressable(
        onTap: onTap,
        child: MotionReplay(
          trigger: MotionTriggerKind.selectionChange,
          signal: selected,
          target: const MotionTarget(roleId: MotionAnchorIds.selectionRole),
          child: Container(
            height: t.metrics.buttonHeight,
            padding: EdgeInsets.symmetric(horizontal: t.metrics.sm),
            decoration: BoxDecoration(
              color: selected ? t.colors.shade : t.colors.panel,
              borderRadius: t.metrics.chipRadius,
              border: Border.all(
                color: selected ? t.colors.accent : t.colors.frame,
                width: t.metrics.border,
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final text = Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.type.body.copyWith(
                    color: selected ? t.colors.text : t.colors.label,
                  ),
                );
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PixelIcon(
                      icon,
                      size: t.metrics.iconSmall,
                      color: selected ? t.colors.text : t.colors.icon,
                    ),
                    SizedBox(width: t.metrics.iconGap),
                    // 宽度被父级限住时才参与收窄；无限宽（靠内容撑开）时保持原样。
                    if (constraints.hasBoundedWidth)
                      Flexible(child: text)
                    else
                      text,
                    if (trailing != null) ...[
                      SizedBox(width: t.metrics.iconGap),
                      PixelIcon(
                        trailing!,
                        size: t.metrics.iconSmall,
                        color: selected ? t.colors.text : t.colors.icon,
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// 小标签：格式化 / 压缩 / 校验。
class PixelChip extends StatelessWidget {
  const PixelChip({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: t.metrics.sm,
        vertical: t.metrics.xs / 2,
      ),
      decoration: BoxDecoration(
        borderRadius: t.metrics.chipRadius,
        border: Border.all(color: t.colors.frame, width: t.metrics.border / 2),
      ),
      child: Text(label, style: t.type.caption.copyWith(color: t.colors.label)),
    );
  }
}
