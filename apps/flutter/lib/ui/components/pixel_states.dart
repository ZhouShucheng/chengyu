import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../motion/motion_effect.dart';
import '../motion/motion_scope.dart';
import '../primitives/pixel_icon.dart';
import '../primitives/pixel_panel.dart';
import '../slots/app_slots.dart';
import '../theme/app_theme.dart';
import '../theme/motion_recipe.dart';
import '../theme/theme_icons.dart';

/// 空状态：图标 + 文案 + 可选动作 / 插件插槽。
class PixelEmptyState extends StatelessWidget {
  const PixelEmptyState({
    super.key,
    required this.message,
    this.icon,
    this.action,
    this.slot,
  });

  final String message;
  final ThemeIcon? icon;
  final Widget? action;
  final AppSlot? slot;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(t.metrics.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PixelIcon(
              icon ?? t.icons.inbox,
              size: t.metrics.icon + 8,
              color: t.colors.icon,
            ),
            SizedBox(height: t.metrics.md),
            Text(message, style: t.type.caption, textAlign: TextAlign.center),
            if (action != null) ...[SizedBox(height: t.metrics.md), action!],
            if (slot != null) ...[
              SizedBox(height: t.metrics.md),
              context.uiSlots.buildColumn(context, slot!),
            ],
          ],
        ),
      ),
    );
  }
}

/// 列表行的通用骨架：前导（复选框 / 缩略图）、图标、标题 + 副标题、尾部。
///
/// 只负责一行内部的结构；外层卡片、分隔线和内边距由 [PixelListTile] 或页面决定。

enum PixelMessageKind { info, success, danger }

/// 信息 / 成功 / 失败卡片：解析失败、JSON 校验结果共用。

/// 信息 / 成功 / 失败卡片：解析失败、JSON 校验结果共用。
class PixelMessageCard extends StatelessWidget {
  const PixelMessageCard({
    super.key,
    required this.message,
    this.kind = PixelMessageKind.info,
    this.title,
    this.detail,
    this.action,
  });

  final String message;
  final PixelMessageKind kind;
  final String? title;
  final String? detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = switch (kind) {
      PixelMessageKind.info => t.colors.label,
      PixelMessageKind.success => t.colors.success,
      PixelMessageKind.danger => t.colors.danger,
    };
    final icon = switch (kind) {
      PixelMessageKind.info => t.icons.info,
      PixelMessageKind.success => t.icons.checkCircle,
      PixelMessageKind.danger => t.icons.error,
    };
    return PixelPanel(
      bracket: kind == PixelMessageKind.danger ? t.colors.danger : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PixelIcon(icon, size: t.metrics.icon, color: color),
          SizedBox(width: t.metrics.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  Text(title!, style: t.type.heading),
                  SizedBox(height: t.metrics.xs),
                ],
                Text(
                  message,
                  style: t.type.body.copyWith(
                    color: kind == PixelMessageKind.danger
                        ? t.colors.danger
                        : t.colors.text,
                  ),
                ),
                if (detail != null) ...[
                  SizedBox(height: t.metrics.xs),
                  Text(detail!, style: t.type.caption),
                ],
                if (action != null) ...[
                  SizedBox(height: t.metrics.md),
                  action!,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 统一样式的轻提示；页面不要自己拼 SnackBar。
///
/// 走 Overlay + 主题的 `toastShow` 配方：进入 / 退出动画、停留时长与减少动画
/// 都由 `t.motion` 与 `MotionScope` 决定；同一时间只保留一条。
OverlayEntry? _activeToastEntry;

void showPixelToast(BuildContext context, String message) {
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return;
  final previous = _activeToastEntry;
  _activeToastEntry = null;
  if (previous != null && previous.mounted) previous.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _PixelToast(
      message: message,
      onDismiss: () {
        if (_activeToastEntry == entry) _activeToastEntry = null;
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _activeToastEntry = entry;
  overlay.insert(entry);
}

class _PixelToast extends StatefulWidget {
  const _PixelToast({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  State<_PixelToast> createState() => _PixelToastState();
}

class _PixelToastState extends State<_PixelToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  MotionRecipe? _recipe;
  Timer? _timer;
  bool _started = false;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: Duration.zero);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final t = context.tokens;
    final recipe = t.motion.recipeFor(MotionEvent.toastShow);
    final settings = readMotionSettings(context);
    final duration = scaleMotionDuration(
      recipe.duration,
      reduceMotion: settings.reduceMotion,
      rate: settings.rate,
    );
    _recipe = recipe;
    final canAnimate =
        recipe.effect != MotionEffectKind.none && duration != Duration.zero;
    if (canAnimate) {
      _controller
        ..duration = duration
        ..forward();
    }
    _timer = Timer(t.motion.toast, () => _close(animate: canAnimate));
  }

  void _close({required bool animate}) {
    if (_closing) return;
    _closing = true;
    _timer?.cancel();
    if (!animate) {
      widget.onDismiss();
      return;
    }
    _controller.reverse().whenComplete(() {
      if (mounted) widget.onDismiss();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final content = Container(
      decoration: BoxDecoration(
        color: t.colors.accentDark,
        borderRadius: t.metrics.panelRadius,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: t.metrics.lg,
        vertical: t.metrics.sm + 2,
      ),
      child: Text(
        widget.message,
        style: t.type.body.copyWith(color: t.colors.onAccent),
        textAlign: TextAlign.center,
      ),
    );
    final recipe = _recipe;
    final animated = recipe == null || recipe.effect == MotionEffectKind.none
        ? content
        : AnimatedBuilder(
            animation: _controller,
            child: content,
            builder: (context, child) => buildMotionEffect(
              recipe,
              recipe.progress(_controller.value),
              child!,
            ),
          );
    return Positioned.fill(
      child: IgnorePointer(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              t.metrics.lg,
              0,
              t.metrics.lg,
              MediaQuery.paddingOf(context).bottom + t.metrics.lg,
            ),
            child: animated,
          ),
        ),
      ),
    );
  }
}
