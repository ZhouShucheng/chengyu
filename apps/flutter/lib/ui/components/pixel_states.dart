import 'package:material_ui/material_ui.dart';

import '../motion/model/motion_target.dart';
import '../motion/model/motion_trigger.dart';
import '../motion/runtime/motion_replay.dart';
import '../motion/runtime/motion_scope.dart';
import '../primitives/pixel_icon.dart';
import '../primitives/pixel_panel.dart';
import '../slots/app_slots.dart';
import '../theme/app_theme.dart';
import '../theme/theme_icons.dart';
import 'pixel_motion_visual.dart';

/// 空状态：按「空状态出现」事件解析当前动效 / 视觉成品，再显示图标或内置视觉动画。
///
/// 音乐空状态等特殊位置通过 [motionTarget] 传入具名目标，可覆盖或跟随全局事件；
/// 未传目标时直接跟随全局「空状态出现」。
class PixelEmptyState extends StatelessWidget {
  const PixelEmptyState({
    super.key,
    required this.message,
    this.icon,
    this.motionTarget,
    this.action,
    this.slot,
  });

  final String message;
  final ThemeIcon? icon;

  /// 所属特殊位置（例如 `MotionAnchorIds.musicEmpty`）；为空时跟随全局事件。
  final MotionTarget? motionTarget;
  final Widget? action;
  final AppSlot? slot;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final resolvedIcon = icon ?? t.icons.inbox;
    final motion = resolveOrDefaultMotion(
      context,
      MotionTriggerKind.emptyReveal,
      target: motionTarget,
    );
    final visual = motion.program.visual;
    final content = Center(
      child: Padding(
        padding: EdgeInsets.all(t.metrics.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (visual != null)
              PixelMotionVisual(
                key: const ValueKey('pixel-empty-visual'),
                visual: visual,
                size: t.metrics.historyThumb * 2,
                fallbackIcon: resolvedIcon,
                loop: false,
              )
            else
              PixelIcon(
                resolvedIcon,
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
    return MotionReplay(
      trigger: MotionTriggerKind.emptyReveal,
      target: motionTarget,
      playOnMount: true,
      signal: '${motion.program.id}|$message',
      child: content,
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
    final trigger = switch (kind) {
      PixelMessageKind.info => MotionTriggerKind.contentSwap,
      PixelMessageKind.success => MotionTriggerKind.actionSuccess,
      PixelMessageKind.danger => MotionTriggerKind.actionFail,
    };
    return MotionReplay(
      playOnMount: true,
      trigger: trigger,
      signal: '${kind.name}|$message',
      child: PixelPanel(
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
      ),
    );
  }
}
