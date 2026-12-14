import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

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
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: barrierLabel ?? '关闭浮层',
    barrierColor: Colors.transparent,
    transitionDuration: context.tokens.motion.fast,
    pageBuilder: (routeContext, _, _) => _PopoverHost(
      anchor: anchor,
      maxWidth: routeContext.tokens.metrics.popoverWidth,
      maxHeight: routeContext.tokens.metrics.popoverMaxHeight,
      gap: routeContext.tokens.metrics.sm,
      margin: routeContext.tokens.metrics.lg,
      builder: builder,
    ),
    transitionBuilder: (routeContext, animation, _, child) {
      final t = routeContext.tokens;
      final curved = CurvedAnimation(
        parent: animation,
        curve: t.motion.standard,
        reverseCurve: t.motion.standard.flipped,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.97, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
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
