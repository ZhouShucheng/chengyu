import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../motion/model/motion_target.dart';
import '../motion/model/motion_trigger.dart';
import '../motion/runtime/motion_auto_dismiss.dart';
import '../theme/app_theme.dart';

/// 轻提示的视觉样式；未填的字段全部回落到当前主题 token。
class PixelToastStyle {
  const PixelToastStyle({
    this.background,
    this.foreground,
    this.border,
    this.borderWidth,
    this.borderRadius,
    this.padding,
    this.textStyle,
    this.maxWidth,
    this.shadow,
  });

  final Color? background;
  final Color? foreground;
  final Color? border;
  final double? borderWidth;
  final BorderRadius? borderRadius;
  final EdgeInsets? padding;
  final TextStyle? textStyle;
  final double? maxWidth;

  /// 是否显示主题硬投影；null 时按主题 `metrics.flat` 推导。
  final bool? shadow;
}

/// 轻提示的出现 / 退出动画配置。
///
/// 默认读取 `surface.open` + `match: {surface: toast}` 的程序；
/// [trigger] / [match] 可指定其他动画，[holdDuration] 可覆盖停留时长。
class PixelToastAnimation {
  const PixelToastAnimation({
    this.trigger = MotionTriggerKind.surfaceOpen,
    this.closeTrigger = MotionTriggerKind.surfaceClose,
    this.match = const <String, String>{'surface': 'toast'},
    this.holdDuration,
  });

  final MotionTriggerKind trigger;
  final MotionTriggerKind closeTrigger;
  final Map<String, String> match;
  final Duration? holdDuration;
}

/// 无锚点轻提示的默认落点；显式居中优先于锚点。
enum PixelToastPlacement { bottom, center }

/// 通用轻提示原子组件：只负责气泡本身的外观与内容，不绑定浮层定位。
///
/// 默认样式来自主题 token，可通过 [style] 覆盖；需要自动消失和就近定位时
/// 使用 [showPixelToast]。
class PixelToast extends StatelessWidget {
  const PixelToast({
    super.key,
    this.message,
    this.child,
    this.leading,
    this.trailing,
    this.style,
    this.textAlign = TextAlign.center,
    this.onTap,
  }) : assert(message != null || child != null);

  final String? message;
  final Widget? child;
  final Widget? leading;
  final Widget? trailing;
  final PixelToastStyle? style;
  final TextAlign textAlign;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final background = style?.background ?? t.colors.accentDark;
    final foreground = style?.foreground ?? t.colors.onAccent;
    final borderColor = style?.border ?? t.colors.accent;
    final borderWidth = style?.borderWidth ?? t.metrics.border;
    final borderRadius = style?.borderRadius ?? t.metrics.panelRadius;
    final padding =
        style?.padding ??
        EdgeInsets.symmetric(
          horizontal: t.metrics.lg,
          vertical: t.metrics.sm + 2,
        );
    final baseTextStyle = style?.textStyle ?? t.type.body;
    final textStyle = baseTextStyle.copyWith(
      color: style?.textStyle?.color ?? foreground,
    );
    final showShadow = style?.shadow ?? !t.metrics.flat;
    final content =
        child ?? Text(message!, style: textStyle, textAlign: textAlign);
    final hasAccessory = leading != null || trailing != null;
    final row = hasAccessory
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[leading!, SizedBox(width: t.metrics.sm)],
              Flexible(child: content),
              if (trailing != null) ...[
                SizedBox(width: t.metrics.sm),
                trailing!,
              ],
            ],
          )
        : content;
    final bubble = Container(
      decoration: BoxDecoration(
        color: background,
        borderRadius: borderRadius,
        border: borderWidth > 0
            ? Border.all(color: borderColor, width: borderWidth)
            : null,
        boxShadow: showShadow && t.metrics.shadow > 0
            ? [
                BoxShadow(
                  color: t.colors.shade,
                  offset: Offset(t.metrics.shadow, t.metrics.shadow),
                ),
              ]
            : null,
      ),
      padding: padding,
      child: row,
    );
    final constrained = style?.maxWidth == null
        ? bubble
        : ConstrainedBox(
            constraints: BoxConstraints(maxWidth: style!.maxWidth!),
            child: bubble,
          );
    final tappable = onTap == null
        ? constrained
        : GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: constrained,
          );
    // 浮层插在 Navigator 的 Overlay 里，没有 Scaffold / Material 祖先；
    // 自带透明 Material，避免 Text 继承 MaterialApp 的调试文本样式（黄色双下划线）。
    return Semantics(
      liveRegion: true,
      child: Material(type: MaterialType.transparency, child: tappable),
    );
  }
}

/// 统一样式的轻提示；页面不要自己拼 SnackBar。
///
/// 有锚点时贴近锚点行显示：优先在下方居中，空间不足时翻到上方，并夹在安全区
/// 内；没有锚点或锚点失效时按 [placement] 回落到屏幕底部或屏幕中间。动画读取
/// `toastShow` 配方，停留时长、减少动画由 `MotionScope` 决定；同一时间只保留一条。
OverlayEntry? _activeToastEntry;

/// 立即收起当前轻提示（例如确认窗口已重置）。
void dismissPixelToast() {
  final entry = _activeToastEntry;
  _activeToastEntry = null;
  if (entry != null && entry.mounted) entry.remove();
}

void showPixelToast(
  BuildContext context,
  String message, {
  GlobalKey? anchorKey,
  BuildContext? anchorContext,
  PixelToastStyle? style,
  PixelToastAnimation? animation,
  PixelToastPlacement placement = PixelToastPlacement.bottom,
}) {
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return;
  final anchor = _resolveAnchor(
    overlay,
    anchorKey: anchorKey,
    anchorContext: anchorContext,
  );
  dismissPixelToast();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _PixelToastLayer(
      message: message,
      style: style,
      animation: animation ?? const PixelToastAnimation(),
      anchor: anchor,
      placement: placement,
      onDismiss: () {
        if (_activeToastEntry == entry) _activeToastEntry = null;
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _activeToastEntry = entry;
  overlay.insert(entry);
}

Rect? _resolveAnchor(
  OverlayState overlay, {
  GlobalKey? anchorKey,
  BuildContext? anchorContext,
}) {
  final keyContext = anchorKey?.currentContext;
  final context =
      keyContext ??
      (anchorContext != null && anchorContext.mounted ? anchorContext : null);
  if (context == null) return null;
  final render = context.findRenderObject();
  if (render is! RenderBox || !render.attached || !render.hasSize) return null;
  final overlayRender = overlay.context.findRenderObject();
  if (overlayRender is! RenderBox ||
      !overlayRender.attached ||
      !overlayRender.hasSize) {
    return null;
  }
  final topLeft = overlayRender.globalToLocal(
    render.localToGlobal(Offset.zero),
  );
  return topLeft & render.size;
}

class _PixelToastLayer extends StatelessWidget {
  const _PixelToastLayer({
    required this.message,
    required this.style,
    required this.animation,
    required this.anchor,
    required this.placement,
    required this.onDismiss,
  });

  final String message;
  final PixelToastStyle? style;
  final PixelToastAnimation animation;
  final Rect? anchor;
  final PixelToastPlacement placement;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final media = MediaQuery.maybeOf(context);
    final padding = media?.padding ?? EdgeInsets.zero;
    final keyboard = media?.viewInsets.bottom ?? 0.0;
    final margin = t.metrics.lg;
    final safe = EdgeInsets.fromLTRB(
      padding.left + margin,
      padding.top + margin,
      padding.right + margin,
      math.max(padding.bottom, keyboard) + margin,
    );
    return Positioned.fill(
      child: IgnorePointer(
        child: CustomSingleChildLayout(
          delegate: _PixelToastLayout(
            anchor: anchor,
            placement: placement,
            safe: safe,
            gap: t.metrics.sm,
          ),
          child: MotionAutoDismiss(
            trigger: animation.trigger,
            closeTrigger: animation.closeTrigger,
            target: const MotionTarget(surfaceId: 'toast'),
            match: animation.match,
            holdDuration: animation.holdDuration,
            onDismiss: onDismiss,
            child: PixelToast(message: message, style: style),
          ),
        ),
      ),
    );
  }
}

class _PixelToastLayout extends SingleChildLayoutDelegate {
  const _PixelToastLayout({
    required this.anchor,
    required this.placement,
    required this.safe,
    required this.gap,
  });

  final Rect? anchor;
  final PixelToastPlacement placement;
  final EdgeInsets safe;
  final double gap;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final maxWidth = math.max(0.0, constraints.maxWidth - safe.horizontal);
    return BoxConstraints(maxWidth: maxWidth);
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final left = safe.left;
    final top = safe.top;
    final right = math.max(left, size.width - safe.right);
    final bottom = math.max(top, size.height - safe.bottom);

    double clampX(double value) {
      final maxX = math.max(left, right - childSize.width);
      return _roundClamped(value, left, maxX);
    }

    double clampY(double value) {
      final maxY = math.max(top, bottom - childSize.height);
      return _roundClamped(value, top, maxY);
    }

    final fallbackX = clampX(left + (right - left - childSize.width) / 2);
    if (placement == PixelToastPlacement.center) {
      final centerY = clampY(top + (bottom - top - childSize.height) / 2);
      return Offset(fallbackX, centerY);
    }
    final fallbackY = clampY(bottom - childSize.height);
    final anchor = this.anchor;
    final screen = Offset.zero & size;
    if (anchor == null || anchor.isEmpty || !anchor.overlaps(screen)) {
      return Offset(fallbackX, fallbackY);
    }
    final x = clampX(anchor.center.dx - childSize.width / 2);
    final belowY = anchor.bottom + gap;
    if (belowY + childSize.height <= bottom) {
      return Offset(x, clampY(belowY));
    }
    final aboveY = anchor.top - gap - childSize.height;
    if (aboveY >= top) {
      return Offset(x, clampY(aboveY));
    }
    return Offset(fallbackX, fallbackY);
  }

  double _roundClamped(double value, double min, double max) {
    final low = min.ceilToDouble();
    final high = max.floorToDouble();
    if (high < low) return low;
    return value.roundToDouble().clamp(low, high).toDouble();
  }

  @override
  bool shouldRelayout(covariant _PixelToastLayout old) =>
      old.anchor != anchor ||
      old.placement != placement ||
      old.safe != safe ||
      old.gap != gap;
}
