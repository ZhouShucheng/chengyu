import 'package:material_ui/material_ui.dart';

import '../primitives/pixel_icon.dart';
import '../theme/app_theme.dart';
import '../theme/theme_icons.dart';

/// 底部标签项：汽水式纯文字标签，可带一个小封面（「音乐」tab）。
class PixelTabItem {
  const PixelTabItem({required this.label, this.leading});

  final String label;

  /// 可选前置小图（例如「音乐」tab 的圆角封面缩略图）。
  final Widget? leading;
}

/// 底部标签栏：5 列等宽纯文字；选中项字号更大、加粗并用主文字色，
/// 未选中用次级文字色；整条底栏透明，直接透出页面背景（棋盘格 / 背景图 /
/// 环境动效连续延伸），不铺面板底色、不画顶边与阴影。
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
  });

  final List<PixelTabItem> items;
  final int index;
  final ValueChanged<int> onChanged;

  /// 按下标替换某个标签的渲染（例如选中视频 / 仿汽水音乐时显示播放圆键）。
  final Map<int, Widget> overrides;

  /// 叠在非页面背景内容（视频 / 仿汽水沉浸态）上时使用传入颜色；
  /// 未传时沿用仿汽水配色。透明悬浮本身不再影响底栏装饰。
  final bool overlay;

  /// 悬浮模式下的选中 / 未选中颜色；为空时沿用仿汽水配色。
  final Color? overlaySelectedColor;
  final Color? overlayUnselectedColor;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final selectedColor = overlay
        ? (overlaySelectedColor ?? t.soda.foreground)
        : t.colors.text;
    final unselectedColor = overlay
        ? (overlayUnselectedColor ?? t.soda.muted)
        : t.colors.muted;
    final selectedStyle = t.tabBar.selectedLabel.copyWith(color: selectedColor);
    final unselectedStyle = t.tabBar.label.copyWith(color: unselectedColor);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      child: SizedBox(
        height: t.metrics.tabBarHeight,
        child: Row(
          children: [
            for (var i = 0; i < items.length; i += 1)
              Expanded(
                child: overrides[i] != null
                    ? Center(child: overrides[i])
                    : Semantics(
                        button: true,
                        selected: i == index,
                        child: GestureDetector(
                          onTap: () => onChanged(i),
                          behavior: HitTestBehavior.opaque,
                          child: Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (items[i].leading != null) ...[
                                  items[i].leading!,
                                  SizedBox(width: t.metrics.tabBarCoverGap),
                                ],
                                Text(
                                  items[i].label,
                                  maxLines: 1,
                                  style: i == index
                                      ? selectedStyle
                                      : unselectedStyle,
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
