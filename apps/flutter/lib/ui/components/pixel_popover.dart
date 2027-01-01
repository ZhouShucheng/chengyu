import 'package:material_ui/material_ui.dart';

import '../motion/model/motion_trigger.dart';
import '../motion/runtime/motion_transition.dart';
import '../primitives/pixel_icon.dart';
import '../primitives/pixel_panel.dart';
import '../theme/app_theme.dart';
import '../theme/theme_icons.dart';

/// 贴着某个控件弹出的浮层。
///
/// 遮罩透明：当前页完整可见，只弹出一个小面板，方便边调边预览。
/// 位置由锚点控件的 RenderBox 决定，上下自动翻转并夹在屏幕安全区内。
Future<T?> showPixelPopover<T>({
  required BuildContext context,
  required GlobalKey anchorKey,
  required WidgetBuilder builder,
  String? barrierLabel,
}) {
  final render = anchorKey.currentContext?.findRenderObject();
  if (render is! RenderBox || !render.attached || !render.hasSize) {
    return Future<T?>.value(null);
  }
  final anchor = render.localToGlobal(Offset.zero) & render.size;
  const surfaceMatch = <String, String>{'surface': 'popover'};
  final openDuration = motionTransitionDuration(
    context,
    MotionTriggerKind.surfaceOpen,
    match: surfaceMatch,
  );
  final closeDuration = motionTransitionDuration(
    context,
    MotionTriggerKind.surfaceClose,
    match: surfaceMatch,
  );
  return Navigator.of(context, rootNavigator: true).push<T>(
    _PixelPopoverRoute<T>(
      barrierDismissible: true,
      barrierLabel: barrierLabel ?? '关闭浮层',
      barrierColor: Colors.transparent,
      transitionDuration: openDuration,
      reverseDuration: closeDuration,
      pageBuilder: (routeContext, _, _) => _PopoverHost(
        anchor: anchor,
        maxWidth: routeContext.tokens.metrics.popoverWidth,
        maxHeight: routeContext.tokens.metrics.popoverMaxHeight,
        gap: routeContext.tokens.metrics.sm,
        margin: routeContext.tokens.metrics.lg,
        builder: builder,
      ),
      transitionBuilder: (routeContext, animation, _, child) {
        return buildMotionTransition(
          routeContext,
          enterTrigger: MotionTriggerKind.surfaceOpen,
          exitTrigger: MotionTriggerKind.surfaceClose,
          match: surfaceMatch,
          animation: animation,
          child: child,
        );
      },
    ),
  );
}

/// 锚定菜单的一行；选择后关闭浮层并返回 [value]。
class PixelPopoverAction<T> {
  const PixelPopoverAction({
    required this.icon,
    required this.label,
    required this.value,
    this.danger = false,
  });

  final ThemeIcon icon;
  final String label;
  final T value;
  final bool danger;
}

/// 统一样式的锚定菜单：贴着触发按钮弹出，点外部 / 返回关闭。
Future<T?> showPixelPopoverMenu<T>({
  required BuildContext context,
  required GlobalKey anchorKey,
  required List<PixelPopoverAction<T>> actions,
  String? barrierLabel,
}) {
  return showPixelPopover<T>(
    context: context,
    anchorKey: anchorKey,
    barrierLabel: barrierLabel,
    builder: (popoverContext) {
      final t = popoverContext.tokens;
      return PixelPanel(
        key: const ValueKey('pixel-popover-menu'),
        padding: EdgeInsets.symmetric(vertical: t.metrics.xs),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final action in actions)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(popoverContext).pop(action.value),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: t.metrics.lg,
                      vertical: t.metrics.md - 2,
                    ),
                    child: Row(
                      children: [
                        PixelIcon(
                          action.icon,
                          size: t.metrics.icon,
                          color: action.danger
                              ? t.colors.danger
                              : t.colors.icon,
                        ),
                        SizedBox(width: t.metrics.md),
                        Expanded(
                          child: Text(
                            action.label,
                            style: action.danger
                                ? t.type.body.copyWith(color: t.colors.danger)
                                : t.type.body,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// 支持分别设置进入 / 退出时长的浮层路由。
class _PixelPopoverRoute<T> extends RawDialogRoute<T> {
  _PixelPopoverRoute({
    required super.pageBuilder,
    required super.barrierDismissible,
    required super.barrierLabel,
    required super.barrierColor,
    required super.transitionDuration,
    required this.reverseDuration,
    super.transitionBuilder,
  });

  final Duration reverseDuration;

  @override
  Duration get reverseTransitionDuration => reverseDuration;
}

class _PopoverHost extends StatelessWidget {
  const _PopoverHost({
    required this.anchor,
    required this.maxWidth,
    required this.maxHeight,
    required this.gap,
    required this.margin,
    required this.builder,
  });

  final Rect anchor;
  final double maxWidth;
  final double maxHeight;
  final double gap;
  final double margin;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context);
    return CustomSingleChildLayout(
      delegate: _PopoverLayout(
        anchor: anchor,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
        gap: gap,
        left: margin > safe.left ? margin : safe.left,
        right: margin > safe.right ? margin : safe.right,
        top: margin > safe.top ? margin : safe.top,
        bottom: margin > safe.bottom ? margin : safe.bottom,
        keyboard: keyboard.bottom,
      ),
      // 取色器里有 TextField，需要 Material 祖先；透明材质不改浮层外观。
      child: Material(
        type: MaterialType.transparency,
        child: Builder(builder: builder),
      ),
    );
  }
}

class _PopoverLayout extends SingleChildLayoutDelegate {
  const _PopoverLayout({
    required this.anchor,
    required this.maxWidth,
    required this.maxHeight,
    required this.gap,
    required this.left,
    required this.right,
    required this.top,
    required this.bottom,
    required this.keyboard,
  });

  final Rect anchor;
  final double maxWidth;
  final double maxHeight;
  final double gap;
  final double left;
  final double right;
  final double top;
  final double bottom;
  final double keyboard;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final widthLimit = (constraints.maxWidth - left - right).clamp(
      0.0,
      maxWidth,
    );
    final topLimit = top;
    final bottomLimit = constraints.maxHeight - bottom - keyboard;
    final anchorTop = anchor.top.clamp(topLimit, bottomLimit);
    final anchorBottom = anchor.bottom.clamp(topLimit, bottomLimit);
    final below = bottomLimit - anchorBottom - gap;
    final above = anchorTop - topLimit - gap;
    final available = below > above ? below : above;
    return BoxConstraints(
      maxWidth: widthLimit,
      maxHeight: available.clamp(0.0, maxHeight),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final bottomLimit = size.height - bottom - keyboard;
    final anchorTop = anchor.top.clamp(top, bottomLimit);
    final anchorBottom = anchor.bottom.clamp(top, bottomLimit);

    final belowTop = anchorBottom + gap;
    final aboveTop = anchorTop - gap - childSize.height;
    final fitsBelow = belowTop + childSize.height <= bottomLimit;
    final fitsAbove = aboveTop >= top;
    // 像素主题的底纹对子像素敏感：浮层统一落到整数坐标，跨机器 golden 才稳定。
    final preferredTop = fitsBelow
        ? belowTop
        : fitsAbove
        ? aboveTop
        : bottomLimit - childSize.height;
    final minTop = top.ceilToDouble();
    final maxTop = bottomLimit.floorToDouble();
    final dy = preferredTop.roundToDouble().clamp(minTop, maxTop);

    final maxLeft = (size.width - right - childSize.width).clamp(
      left,
      size.width,
    );
    final preferredLeft = anchor.right - childSize.width;
    final leftLimit = left.ceilToDouble();
    final rightLimit = maxLeft.floorToDouble();
    final dx = preferredLeft.roundToDouble().clamp(leftLimit, rightLimit);
    return Offset(dx, dy);
  }

  @override
  bool shouldRelayout(covariant _PopoverLayout old) =>
      old.anchor != anchor ||
      old.maxWidth != maxWidth ||
      old.maxHeight != maxHeight ||
      old.gap != gap ||
      old.left != left ||
      old.right != right ||
      old.top != top ||
      old.bottom != bottom ||
      old.keyboard != keyboard;
}
