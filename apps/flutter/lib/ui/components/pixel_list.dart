import 'package:material_ui/material_ui.dart';

import '../primitives/pixel_icon.dart';
import '../theme/app_theme.dart';
import '../theme/theme_icons.dart';

/// 列表行的通用骨架：前导（复选框 / 缩略图）、图标、标题 + 副标题、尾部。
///
/// 只负责一行内部的结构；外层卡片、分隔线和内边距由 [PixelListTile] 或页面决定。
class PixelListRow extends StatelessWidget {
  const PixelListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.detail,
    this.icon,
    this.iconColor,
    this.leading,
    this.avatar,
    this.trailing,
    this.onTap,
    this.enabled = true,
    this.titleMaxLines = 1,
  });

  final String title;
  final String? subtitle;

  /// 副标题下方的补充内容（例如历史记录的原始链接）。
  final Widget? detail;
  final ThemeIcon? icon;

  /// 不传时用强调色；历史记录按成功 / 失败区分。
  final Color? iconColor;

  /// 最左侧控件（例如多选复选框），按按钮宽度对齐。
  final Widget? leading;

  /// 比 [icon] 更重的内容（缩略图）。
  final Widget? avatar;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;
  final int titleMaxLines;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (leading != null) ...[
          SizedBox(width: t.metrics.buttonHeight, child: leading),
          SizedBox(width: t.metrics.xs),
        ],
        if (avatar != null) ...[avatar!, SizedBox(width: t.metrics.md)],
        if (avatar == null && icon != null) ...[
          PixelIcon(
            icon!,
            size: t.metrics.icon,
            color: iconColor ?? t.colors.accent,
          ),
          SizedBox(width: t.metrics.md),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: t.type.body,
                maxLines: titleMaxLines,
                overflow: TextOverflow.ellipsis,
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                SizedBox(height: t.metrics.xs / 2),
                Text(
                  subtitle!,
                  style: t.type.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (detail != null) ...[
                SizedBox(height: t.metrics.xs / 2),
                detail!,
              ],
            ],
          ),
        ),
        ?trailing,
      ],
    );
    if (onTap == null) {
      return Opacity(
        opacity: enabled ? 1 : t.metrics.disabledOpacity,
        child: row,
      );
    }
    return Opacity(
      opacity: enabled ? 1 : t.metrics.disabledOpacity,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: row,
      ),
    );
  }
}

/// 设置 / 工具页的导航行：图标 + 标题 + 右侧箭头。
///
/// 行本身带内边距，外层 [PixelPanel] 传 `EdgeInsets.zero` 即可让整行可点。
class PixelNavRow extends StatelessWidget {
  const PixelNavRow({
    super.key,
    required this.title,
    this.icon,
    this.accent = false,
    this.onTap,
    this.padding,
  });

  final String title;

  /// 与 `PixelSectionTitle` 一致的小节图标。
  final ThemeIcon? icon;

  /// 当前行图标是否使用强调色。
  final bool accent;
  final VoidCallback? onTap;

  /// 不传时用 `metrics.md` 的横纵内边距。
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final content = Padding(
      padding:
          padding ??
          EdgeInsets.symmetric(
            horizontal: t.metrics.md,
            vertical: t.metrics.md,
          ),
      child: Row(
        children: [
          if (icon != null) ...[
            PixelIcon(
              icon!,
              size: t.metrics.iconSmall + 2,
              color: accent ? t.colors.accent : t.colors.icon,
            ),
            SizedBox(width: t.metrics.sm),
          ],
          Expanded(child: Text(title, style: t.type.heading)),
          PixelIcon(
            t.icons.chevronRight,
            size: t.metrics.icon,
            color: t.colors.icon,
          ),
        ],
      ),
    );
    if (onTap == null) return content;
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: content,
      ),
    );
  }
}

/// 信息行：左侧图标 + 标签，右侧值 + 箭头，整行可点进入修改。
///
/// 账号名、绑定邮箱、绑定电话共用；值通常由页面遮罩后再传入。
class PixelInfoRow extends StatelessWidget {
  const PixelInfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
    this.padding,
  });

  final ThemeIcon icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  /// 不传时用 `metrics.md` 的横纵内边距；整行都可点。
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final labelStyle = t.type.label;
    // 值与标签之间空出 3 个中文字符的宽度；中文字宽通常等于字号。
    final valueGap = (labelStyle.fontSize ?? 0) * 3;
    final content = Padding(
      padding:
          padding ??
          EdgeInsets.symmetric(
            horizontal: t.metrics.md,
            vertical: t.metrics.md,
          ),
      child: Row(
        children: [
          PixelIcon(icon, size: t.metrics.icon + 4, color: t.colors.icon),
          SizedBox(width: t.metrics.md),
          Text(label, style: labelStyle),
          SizedBox(width: valueGap),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                value,
                style: t.type.body.copyWith(color: t.colors.muted),
                textAlign: TextAlign.left,
              ),
            ),
          ),
          SizedBox(width: t.metrics.xs),
          PixelIcon(
            t.icons.chevronRight,
            size: t.metrics.icon,
            color: t.colors.icon,
          ),
        ],
      ),
    );
    if (onTap == null) return content;
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: content,
      ),
    );
  }
}

/// 面板内连续多行：统一竖向内边距 + 行间分隔线。
class PixelListTile extends StatelessWidget {
  const PixelListTile({
    super.key,
    required this.child,
    this.last = false,
    this.padding,
  });

  final Widget child;
  final bool last;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: padding ?? EdgeInsets.symmetric(vertical: t.metrics.md - 2),
      decoration: last
          ? null
          : BoxDecoration(
              border: Border(bottom: BorderSide(color: t.colors.divider)),
            ),
      child: child,
    );
  }
}

/// 网络缩略图：统一占位、失败态与解码尺寸。
