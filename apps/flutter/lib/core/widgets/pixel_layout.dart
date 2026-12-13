import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'app_slots.dart';
import 'pixel_panel.dart';
import 'pixel_pattern.dart';

/// 页面骨架：主题底色 + 棋盘背景 + SafeArea。
///
/// 页面不要自己拼 `Scaffold + Stack + CheckerBackground`，否则换肤时背景、
/// 状态栏留白会各写一份。需要滚动时直接放 [PixelPageList] 或自建 ListView。
class PixelPage extends StatelessWidget {
  const PixelPage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Scaffold(
      backgroundColor: t.colors.page,
      body: Stack(
        children: [
          const Positioned.fill(child: CheckerBackground()),
          SafeArea(child: child),
        ],
      ),
    );
  }
}

/// 带统一页面内边距的滚动列表。
class PixelPageList extends StatelessWidget {
  const PixelPageList({
    super.key,
    required this.children,
    this.padding,
    this.controller,
  });

  final List<Widget> children;
  final EdgeInsets? padding;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListView(
      padding: padding ?? t.metrics.pagePadding,
      controller: controller,
      children: children,
    );
  }
}

/// 标题栏右侧的图标动作。
class PixelHeaderAction {
  const PixelHeaderAction({
    required this.icon,
    required this.label,
    this.badge = 0,
    this.onTap,
  });

  final IconData icon;
  final String label;

  /// 大于 0 时在右上角显示计数角标（例如未完成下载数）。
  final int badge;
  final VoidCallback? onTap;
}

/// 方形图标按钮：标题栏动作、返回键共用。
class PixelIconButton extends StatelessWidget {
  const PixelIconButton({
    super.key,
    required this.icon,
    required this.label,
    this.badge = 0,
    this.onTap,
    this.accent = true,
    this.flat = false,
  });

  final IconData icon;
  final String label;
  final int badge;
  final VoidCallback? onTap;
  final bool accent;

  /// 不画底色与描边，只保留点击区域（列表行尾部的更多按钮）。
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: t.metrics.buttonHeight,
              height: t.metrics.buttonHeight,
              alignment: Alignment.center,
              decoration: flat
                  ? null
                  : BoxDecoration(
                      color: t.colors.sunk,
                      border: Border.all(
                        color: t.colors.frame,
                        width: t.metrics.border,
                      ),
                    ),
              child: Icon(
                icon,
                size: flat ? t.metrics.iconSmall + 2 : t.metrics.icon,
                color: accent ? t.colors.accent : t.colors.muted,
              ),
            ),
            if (badge > 0)
              Positioned(
                right: -3,
                top: -3,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: t.metrics.xs,
                    vertical: t.metrics.xs / 4,
                  ),
                  decoration: BoxDecoration(
                    color: t.colors.accent,
                    border: Border.all(
                      color: t.colors.page,
                      width: t.metrics.border / 2,
                    ),
                  ),
                  child: Text(
                    '$badge',
                    style: t.type.micro.copyWith(color: t.colors.page),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 页面标题栏：标题、说明、返回键与右侧动作。
///
/// - 根页面：`showBack: false, display: true`
/// - 二级页面：`showBack: true, display: false`
/// - 需要额外动作时用 [actions]，需要注入插件按钮时用 [slot]。
class PixelPageHeader extends StatelessWidget {
  const PixelPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.showBack = false,
    this.display = false,
    this.actions = const [],
    this.trailing,
    this.slot,
  });

  final String title;
  final String? subtitle;
  final bool showBack;

  /// 根页面用大号展示字；二级页面用 `heading`。
  final bool display;
  final List<PixelHeaderAction> actions;

  /// 自由尾部 widget，例如文字按钮。
  final Widget? trailing;

  /// 插件扩展点，排在内置动作之后。
  final AppSlot? slot;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final titleStyle = display ? t.type.display : t.type.heading;
    final slotWidgets = slot == null
        ? const <Widget>[]
        : context.uiSlots.build(context, slot!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (showBack) ...[
              PixelIconButton(
                icon: Icons.arrow_back,
                label: '返回',
                onTap: () => Navigator.of(context).maybePop(),
              ),
              SizedBox(width: t.metrics.md),
            ],
            Expanded(
              child: Text(
                title,
                style: titleStyle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            for (final widget in slotWidgets) ...[
              widget,
              SizedBox(width: t.metrics.sm),
            ],
            for (var index = 0; index < actions.length; index += 1) ...[
              if (index > 0) SizedBox(width: t.metrics.sm),
              PixelIconButton(
                icon: actions[index].icon,
                label: actions[index].label,
                badge: actions[index].badge,
                onTap: actions[index].onTap,
              ),
            ],
            if (trailing != null) ...[SizedBox(width: t.metrics.sm), trailing!],
          ],
        ),
        if (subtitle != null) ...[
          SizedBox(height: t.metrics.sm),
          Text(subtitle!, style: t.type.caption),
        ],
      ],
    );
  }
}

/// 面板小节标题：图标 + 标题。设置页与解析设置面板共用。
class PixelSectionTitle extends StatelessWidget {
  const PixelSectionTitle({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      children: [
        Icon(icon, size: t.metrics.iconSmall + 2, color: t.colors.label),
        SizedBox(width: t.metrics.sm),
        Expanded(child: Text(text, style: t.type.heading)),
      ],
    );
  }
}

/// 细分隔线，上下留出统一间距。
class PixelDivider extends StatelessWidget {
  const PixelDivider({super.key, this.spacing = true});

  final bool spacing;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final line = Container(height: t.metrics.border / 2, color: t.colors.shade);
    if (!spacing) return line;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.metrics.md),
      child: line,
    );
  }
}

/// 像素进度条：只读 token 的强调色与高度。
class PixelProgressBar extends StatelessWidget {
  const PixelProgressBar({super.key, required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fraction = value.clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, constraints) => Container(
        height: t.metrics.progressHeight,
        decoration: BoxDecoration(
          color: t.colors.sunk,
          border: Border.all(
            color: t.colors.frame,
            width: t.metrics.border / 2,
          ),
        ),
        child: Stack(
          children: [
            if (fraction > 0)
              AnimatedContainer(
                duration: t.motion.fast,
                curve: t.motion.standard,
                width: constraints.maxWidth * fraction,
                height: t.metrics.progressHeight,
                color: t.colors.accent,
              ),
          ],
        ),
      ),
    );
  }
}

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
  final IconData? icon;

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
          Icon(icon, size: t.metrics.icon, color: iconColor ?? t.colors.accent),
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
                  style: t.type.caption.copyWith(color: t.colors.muted),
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
      return Opacity(opacity: enabled ? 1 : 0.6, child: row);
    }
    return Opacity(
      opacity: enabled ? 1 : 0.6,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: row,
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
              border: Border(bottom: BorderSide(color: t.colors.shade)),
            ),
      child: child,
    );
  }
}

/// 网络缩略图：统一占位、失败态与解码尺寸。
class PixelThumb extends StatelessWidget {
  const PixelThumb({
    super.key,
    required this.url,
    required this.size,
    this.headers = const {},
    this.cacheWidth,
    this.placeholder = Icons.image_outlined,
    this.broken = Icons.broken_image_outlined,
  });

  final String? url;
  final double size;
  final Map<String, String> headers;
  final int? cacheWidth;
  final IconData placeholder;
  final IconData broken;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final image = url;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: t.colors.sunk,
        border: Border.all(color: t.colors.frame, width: t.metrics.border),
      ),
      child: image == null
          ? Icon(placeholder, color: t.colors.muted)
          : PixelImage(
              url: image,
              headers: headers,
              cacheWidth: cacheWidth,
              brokenIcon: broken,
            ),
    );
  }
}

/// 网络图片：统一 loading 占位、失败图标、解码宽度与无闪烁切换。
class PixelImage extends StatelessWidget {
  const PixelImage({
    super.key,
    required this.url,
    this.headers = const {},
    this.cacheWidth,
    this.fit = BoxFit.cover,
    this.placeholderIcon = Icons.image_outlined,
    this.brokenIcon = Icons.broken_image_outlined,
  });

  final String url;
  final Map<String, String> headers;
  final int? cacheWidth;
  final BoxFit fit;
  final IconData placeholderIcon;
  final IconData brokenIcon;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Image.network(
      url,
      headers: headers,
      fit: fit,
      cacheWidth: cacheWidth,
      gaplessPlayback: true,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Center(child: Icon(placeholderIcon, color: t.colors.muted));
      },
      errorBuilder: (_, _, _) => Icon(brokenIcon, color: t.colors.muted),
    );
  }
}

/// 小徽标：图标 + 说明文字。
class PixelBadge extends StatelessWidget {
  const PixelBadge({super.key, required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: t.metrics.iconSmall, color: t.colors.muted),
        SizedBox(width: t.metrics.xs / 2),
        Text(label, style: t.type.caption),
      ],
    );
  }
}

/// 方形图标框：工具入口、回收站等列表图标的统一容器。
class PixelIconBox extends StatelessWidget {
  const PixelIconBox({super.key, required this.icon, this.muted = false});

  final IconData icon;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      width: t.metrics.buttonHeight,
      height: t.metrics.buttonHeight,
      decoration: BoxDecoration(
        border: Border.all(color: t.colors.frame, width: t.metrics.border),
      ),
      child: Icon(
        icon,
        size: t.metrics.icon,
        color: muted ? t.colors.muted : t.colors.accent,
      ),
    );
  }
}

/// 可选中的方形瓦片：图片网格等。选中时强调色描边 + 右下角勾选块。
class PixelSelectableTile extends StatelessWidget {
  const PixelSelectableTile({
    super.key,
    required this.selected,
    required this.child,
    this.onTap,
  });

  final bool selected;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        decoration: BoxDecoration(
          color: t.colors.sunk,
          border: Border.all(
            color: selected ? t.colors.accent : t.colors.frame,
            width: selected ? t.metrics.border + 1 : t.metrics.border,
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            child,
            if (selected)
              Positioned(
                right: t.metrics.xs,
                bottom: t.metrics.xs,
                child: Container(
                  width: t.metrics.lg,
                  height: t.metrics.lg,
                  color: t.colors.accent,
                  child: Icon(
                    Icons.check,
                    size: t.metrics.iconSmall,
                    color: t.colors.page,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

enum PixelMessageKind { info, success, danger }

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
void showPixelToast(BuildContext context, String message) {
  final t = context.tokens;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(
      content: Text(message, style: t.type.body.copyWith(color: t.colors.page)),
      backgroundColor: t.colors.accentDark,
      duration: t.motion.toast,
    ),
  );
}
