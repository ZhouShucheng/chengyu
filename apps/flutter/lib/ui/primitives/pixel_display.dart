import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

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
                      borderRadius: t.metrics.borderRadiusScaled(0.55),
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
                    borderRadius: BorderRadius.circular(
                      t.metrics.borderRadiusScaled(0.35).topLeft.x,
                    ),
                    border: Border.all(
                      color: t.colors.page,
                      width: t.metrics.border / 2,
                    ),
                  ),
                  child: Text(
                    '$badge',
                    style: t.type.micro.copyWith(color: t.colors.onAccent),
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
        clipBehavior: t.metrics.radius > 0 ? Clip.antiAlias : Clip.none,
        decoration: BoxDecoration(
          color: t.colors.sunk,
          borderRadius: t.metrics.borderRadiusScaled(0.35),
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
      clipBehavior: t.metrics.radius > 0 ? Clip.antiAlias : Clip.none,
      decoration: BoxDecoration(
        color: t.colors.sunk,
        borderRadius: t.metrics.borderRadiusScaled(0.6),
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
        borderRadius: t.metrics.borderRadiusScaled(0.55),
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
        clipBehavior: t.metrics.radius > 0 ? Clip.antiAlias : Clip.none,
        decoration: BoxDecoration(
          color: t.colors.sunk,
          borderRadius: t.metrics.borderRadius,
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
                  decoration: BoxDecoration(
                    color: t.colors.accent,
                    borderRadius: t.metrics.borderRadiusScaled(0.3),
                  ),
                  child: Icon(
                    Icons.check,
                    size: t.metrics.iconSmall,
                    color: t.colors.onAccent,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
