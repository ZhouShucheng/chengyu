import 'package:material_ui/material_ui.dart';

import '../../../capabilities/music_artwork/music_artwork_image.dart';
import 'pixel_icon.dart';
import 'pixel_pressable.dart';

import '../motion/model/motion_target.dart';
import '../motion/model/motion_trigger.dart';
import '../motion/runtime/motion_progress.dart';
import '../motion/runtime/motion_replay.dart';
import '../theme/app_theme.dart';
import '../theme/theme_icons.dart';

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
    this.transparent = false,
    this.color,
    this.iconSize,
  });

  final ThemeIcon icon;
  final String label;
  final int badge;
  final VoidCallback? onTap;
  final bool accent;

  /// 不画底色与描边，只保留点击区域（列表行尾部的更多按钮）。
  final bool flat;

  /// 透明底：不画底色与描边，但保留标准图标尺寸，让页面底纹透出。
  final bool transparent;

  /// 覆盖图标颜色；缺省仍按 [accent] 取强调色或普通图标色。
  final Color? color;

  /// 覆盖图标尺寸；缺省按 [flat] 取列表小图标或标准图标尺寸。
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final undecorated = flat || transparent;
    return Semantics(
      button: true,
      label: label,
      child: PixelPressable(
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: t.metrics.buttonHeight,
              height: t.metrics.buttonHeight,
              alignment: Alignment.center,
              decoration: undecorated
                  ? null
                  : BoxDecoration(
                      color: t.colors.sunk,
                      borderRadius: t.metrics.buttonRadius,
                      border: Border.all(
                        color: t.colors.frame,
                        width: t.metrics.border,
                      ),
                    ),
              child: PixelIcon(
                icon,
                size:
                    iconSize ??
                    (flat ? t.metrics.iconSmall + 2 : t.metrics.icon),
                color: color ?? (accent ? t.colors.accent : t.colors.icon),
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
                    borderRadius: t.metrics.badgeRadius,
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
  const PixelSectionTitle({
    super.key,
    required this.icon,
    required this.text,
    this.accent = false,
    this.compact = false,
  });

  final ThemeIcon icon;
  final String text;

  /// 主面板 / 当前页面主题的小节图标用强调色；默认保持中性图标色。
  final bool accent;

  /// 二级页面的小节标题用 L3 标题字；设置页等根页面保持 L2。
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      children: [
        PixelIcon(
          icon,
          size: t.metrics.iconSmall + 2,
          color: accent ? t.colors.accent : t.colors.icon,
        ),
        SizedBox(width: t.metrics.sm),
        Expanded(
          child: Text(text, style: compact ? t.type.label : t.type.heading),
        ),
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
    final line = Container(
      height: t.metrics.border / 2,
      color: t.colors.divider,
    );
    if (!spacing) return line;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: t.metrics.md),
      child: line,
    );
  }
}

/// 像素进度条外壳：轨道底纹 + 填充层，填充动画由 [PixelProgressBar] 或预览页注入。

/// 像素进度条外壳：轨道底纹 + 填充层，填充动画由 [PixelProgressBar] 或预览页注入。
class PixelProgressTrack extends StatelessWidget {
  const PixelProgressTrack({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      height: t.metrics.progressHeight,
      clipBehavior: t.metrics.radiusThumb > 0 ? Clip.antiAlias : Clip.none,
      decoration: BoxDecoration(
        color: t.colors.sunk,
        borderRadius: t.metrics.borderRadiusScaled(0.35),
        border: Border.all(color: t.colors.frame, width: t.metrics.border / 2),
      ),
      child: Stack(fit: StackFit.expand, children: [child]),
    );
  }
}

/// 像素进度条：只读 token 的强调色与高度；填充动画读取 `progressUpdate` 配方。
class PixelProgressBar extends StatelessWidget {
  const PixelProgressBar({super.key, required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return PixelProgressTrack(
      child: MotionProgress(
        value: value.clamp(0.0, 1.0),
        builder: (context, progress, motion) =>
            motion.buildEased(progress, ColoredBox(color: t.colors.accent)),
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
    this.placeholder,
    this.broken,
    this.onTap,
    this.reveal = true,
  });

  final String? url;
  final double size;
  final Map<String, String> headers;
  final int? cacheWidth;
  final ThemeIcon? placeholder;
  final ThemeIcon? broken;
  final VoidCallback? onTap;

  /// 首帧出现时是否播放 `asset.reveal`；共享元素封面需要关闭，避免飞行结束后重播闪烁。
  final bool reveal;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final image = url;
    final thumb = Container(
      width: size,
      height: size,
      clipBehavior: t.metrics.radiusThumb > 0 ? Clip.antiAlias : Clip.none,
      decoration: BoxDecoration(
        color: t.colors.sunk,
        borderRadius: t.metrics.thumbRadius,
        border: Border.all(color: t.colors.frame, width: t.metrics.border),
      ),
      child: image == null
          ? PixelIcon(placeholder ?? t.icons.image, color: t.colors.icon)
          : PixelImage(
              url: image,
              headers: headers,
              cacheWidth: cacheWidth,
              brokenIcon: broken,
              reveal: reveal,
            ),
    );
    if (onTap == null) return thumb;
    return PixelPressable(onTap: onTap, child: thumb);
  }
}

/// 图片首帧出现时按 `asset.reveal` 播放一次；加载占位保持静态。
class PixelImageReveal extends StatelessWidget {
  const PixelImageReveal({super.key, required this.child, this.signal});

  final Widget child;
  final Object? signal;

  @override
  Widget build(BuildContext context) {
    return MotionReplay(
      trigger: MotionTriggerKind.imageReveal,
      playOnMount: true,
      signal: signal,
      target: const MotionTarget(roleId: MotionAnchorIds.imageRole),
      child: child,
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
    this.placeholderIcon,
    this.brokenIcon,
    this.reveal = true,
  });

  final String url;
  final Map<String, String> headers;
  final int? cacheWidth;
  final BoxFit fit;
  final ThemeIcon? placeholderIcon;
  final ThemeIcon? brokenIcon;

  /// 首帧出现时是否播放 `asset.reveal`；共享元素封面飞行期间与重挂时关闭。
  final bool reveal;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    // 用 headers.set 写入请求头的 provider：`Image.network` 对 user-agent
    // 使用 add，和 Dart 默认 UA 冲突会被网易云等封面 CDN 拒绝。
    final provider = ResizeImage.resizeIfNeeded(
      cacheWidth,
      null,
      musicArtworkImage(url, headers: headers),
    );
    return Image(
      image: provider,
      fit: fit,
      gaplessPlayback: true,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (frame == null) return child;
        if (!reveal) return child;
        return PixelImageReveal(signal: url, child: child);
      },
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Center(
          child: PixelIcon(
            placeholderIcon ?? t.icons.image,
            color: t.colors.icon,
          ),
        );
      },
      errorBuilder: (_, _, _) =>
          PixelIcon(brokenIcon ?? t.icons.brokenImage, color: t.colors.icon),
    );
  }
}

/// 小徽标：图标 + 说明文字。

/// 小徽标：图标 + 说明文字。
class PixelBadge extends StatelessWidget {
  const PixelBadge({super.key, required this.icon, required this.label});

  final ThemeIcon icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PixelIcon(icon, size: t.metrics.iconSmall, color: t.colors.icon),
        SizedBox(width: t.metrics.xs / 2),
        Text(label, style: t.type.micro),
      ],
    );
  }
}

/// 方形图标框：工具入口、回收站等列表图标的统一容器。

/// 方形图标框：工具入口、回收站等列表图标的统一容器。
class PixelIconBox extends StatelessWidget {
  const PixelIconBox({super.key, required this.icon, this.muted = false});

  final ThemeIcon icon;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      width: t.metrics.buttonHeight,
      height: t.metrics.buttonHeight,
      decoration: BoxDecoration(
        borderRadius: t.metrics.buttonRadius,
        border: Border.all(color: t.colors.frame, width: t.metrics.border),
      ),
      child: PixelIcon(
        icon,
        size: t.metrics.icon,
        color: muted ? t.colors.icon : t.colors.accent,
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
    this.onLongPress,
  });

  final bool selected;
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      behavior: HitTestBehavior.opaque,
      child: Container(
        clipBehavior: t.metrics.radius > 0 ? Clip.antiAlias : Clip.none,
        decoration: BoxDecoration(
          color: t.colors.sunk,
          borderRadius: t.metrics.thumbRadius,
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
                    borderRadius: t.metrics.badgeRadius,
                  ),
                  child: PixelIcon(
                    t.icons.check,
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
