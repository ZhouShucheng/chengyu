import 'package:material_ui/material_ui.dart';

import '../primitives/pixel_icon.dart';
import '../primitives/pixel_pattern.dart';
import '../theme/app_theme.dart';
import '../theme/theme_icons.dart';

/// 底部标签项。
class PixelTabItem {
  const PixelTabItem({required this.icon, required this.label});

  final ThemeIcon icon;
  final String label;
}

/// 底部标签栏：背景棋盘、未选 / 选中态都只读 token。
class PixelTabBar extends StatelessWidget {
  const PixelTabBar({
    super.key,
    required this.items,
    required this.index,
    required this.onChanged,
    this.overrides = const {},
    this.overlay = false,
    this.overlaySelectedColor,
    this.overlayUnselectedColor,
    this.labelStyle,
    this.iconSize,
  });

  final List<PixelTabItem> items;
  final int index;
  final ValueChanged<int> onChanged;

  /// 按下标替换某个标签的渲染（例如仿汽水音乐在音乐 tab 上把中间项换成播放键）。
  final Map<int, Widget> overrides;

  /// 透明悬浮在整屏封面背景上：无边框、无阴影、无面板底色与棋盘格，
  /// 选中态不加胶囊（仿汽水音乐「音乐」tab 使用）。
  final bool overlay;

  /// 悬浮模式下的选中 / 未选中颜色；为空时沿用仿汽水配色。
  final Color? overlaySelectedColor;
  final Color? overlayUnselectedColor;

  /// 可选的标签字体与图标尺寸（视频 tab 使用播放器的系统无衬线白字）。
  final TextStyle? labelStyle;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final pattern = t.patterns.panel;
    final selectedColor = overlay
        ? (overlaySelectedColor ?? t.soda.foreground)
        : t.colors.accent;
    final unselectedColor = overlay
        ? (overlayUnselectedColor ?? t.soda.muted)
        : t.colors.label;
    final baseLabelStyle =
        labelStyle ?? t.type.button.copyWith(fontSize: t.type.micro.fontSize);
    final tabIconSize = iconSize ?? t.metrics.icon + 2;
    final content = Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      child: SizedBox(
        height: t.metrics.tabBarHeight,
        child: Row(
          children: [
            for (var i = 0; i < items.length; i += 1)
              Expanded(
                child: overrides[i] != null
                    ? Center(child: overrides[i])
                    : GestureDetector(
                        onTap: () => onChanged(i),
                        behavior: HitTestBehavior.opaque,
                        child: Center(
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: t.metrics.md,
                              vertical: t.metrics.xs - 1,
                            ),
                            decoration: !overlay && i == index
                                ? (t.metrics.flat
                                      ? BoxDecoration(
                                          color: t.colors.shade,
                                          borderRadius:
                                              t.metrics.buttonRadius ??
                                              BorderRadius.circular(
                                                t.metrics.buttonHeight / 2,
                                              ),
                                        )
                                      : BoxDecoration(
                                          border: Border.all(
                                            color: t.colors.accent,
                                            width: t.metrics.border - 0.5,
                                          ),
                                        ))
                                : null,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                PixelIcon(
                                  items[i].icon,
                                  size: tabIconSize,
                                  color: i == index
                                      ? selectedColor
                                      : (overlay
                                            ? unselectedColor
                                            : t.colors.icon),
                                ),
                                SizedBox(height: t.metrics.xs / 2),
                                Text(
                                  items[i].label,
                                  style: baseLabelStyle.copyWith(
                                    color: i == index
                                        ? selectedColor
                                        : unselectedColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
              ),
          ],
        ),
      ),
    );
    if (overlay) return content;
    return Container(
      decoration: BoxDecoration(
        color: t.metrics.flat ? t.colors.panel : null,
        border: Border(
          top: BorderSide(color: t.colors.frame, width: t.metrics.border),
        ),
        boxShadow: t.metrics.flat
            ? null
            : [
                BoxShadow(
                  color: t.colors.page.withValues(alpha: 0.55),
                  offset: Offset(0, -t.metrics.border),
                ),
              ],
      ),
      child: t.metrics.flat
          ? content
          : CustomPaint(
              painter: CheckerPainter(
                base: pattern.base,
                dot: pattern.dot,
                cell: pattern.cell,
              ),
              child: content,
            ),
    );
  }
}

/// 悬浮圆形 / 方形按钮（当前用于快捷切换主题）。
class PixelFloatingButton extends StatelessWidget {
  const PixelFloatingButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.onLongPressStart,
    this.onLongPressMoveUpdate,
    this.onLongPressEnd,
  });

  final ThemeIcon icon;
  final String label;
  final VoidCallback onTap;

  /// 长按开始 / 移动 / 结束（用于拖动悬浮按钮位置）。
  final GestureLongPressStartCallback? onLongPressStart;
  final GestureLongPressMoveUpdateCallback? onLongPressMoveUpdate;
  final GestureLongPressEndCallback? onLongPressEnd;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        onLongPressStart: onLongPressStart,
        onLongPressMoveUpdate: onLongPressMoveUpdate,
        onLongPressEnd: onLongPressEnd,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: t.metrics.quickButton,
          height: t.metrics.quickButton,
          clipBehavior: t.metrics.flat ? Clip.antiAlias : Clip.none,
          decoration: BoxDecoration(
            color: t.colors.accent,
            borderRadius: t.metrics.flat
                ? BorderRadius.circular(t.metrics.quickButton / 2)
                : null,
            border: Border.all(color: t.colors.page, width: t.metrics.border),
          ),
          child: PixelIcon(
            icon,
            size: t.metrics.icon + 2,
            color: t.colors.onAccent,
          ),
        ),
      ),
    );
  }
}
