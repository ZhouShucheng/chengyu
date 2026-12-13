import 'package:material_ui/material_ui.dart';

import '../primitives/pixel_panel.dart';
import '../slots/app_slots.dart';
import '../theme/app_theme.dart';

/// 空状态：图标 + 文案 + 可选动作 / 插件插槽。
class PixelEmptyState extends StatelessWidget {
  const PixelEmptyState({
    super.key,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.action,
    this.slot,
  });

  final String message;
  final IconData icon;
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
            Icon(icon, size: t.metrics.icon + 8, color: t.colors.muted),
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
      PixelMessageKind.info => Icons.info_outline,
      PixelMessageKind.success => Icons.check_circle_outline,
      PixelMessageKind.danger => Icons.error_outline,
    };
    return PixelPanel(
      bracket: kind == PixelMessageKind.danger ? t.colors.danger : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: t.metrics.icon, color: color),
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

/// 统一样式的轻提示；页面不要自己拼 SnackBar。
void showPixelToast(BuildContext context, String message) {
  final t = context.tokens;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(
      content: Text(
        message,
        style: t.type.body.copyWith(color: t.colors.onAccent),
      ),
      backgroundColor: t.colors.accentDark,
      duration: t.motion.toast,
    ),
  );
}
