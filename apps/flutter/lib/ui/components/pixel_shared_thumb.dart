import 'package:material_ui/material_ui.dart';

import '../motion/runtime/motion_scope.dart';
import '../primitives/pixel_display.dart';
import '../primitives/pixel_icon.dart';
import '../theme/app_theme.dart';
import '../theme/theme_icons.dart';

/// 共享元素缩略图：路由切换时让同一张封面在列表卡片与详情页之间飞行。
///
/// - 飞行样式全部取当前 [ThemeTokens]（底色 / 圆角 / 描边），图片沿用同一 URL、
///   headers 与解码宽度；
/// - Hero 飞行会移除并重新挂载两端封面，这里关闭图片 `asset.reveal` 入场，
///   飞行 shuttle 也使用静态图片，避免起飞 / 落地时封面淡入闪烁；
/// - 减少动画（[MotionScope.reduceMotion]）或没有封面时退化为普通 [PixelThumb]，
///   不参与 Hero 飞行；
/// - [tag] 必须在同一路由内唯一；对端没有同 tag 的 Hero 时 Flutter 会自动跳过飞行。
class PixelSharedThumb extends StatelessWidget {
  const PixelSharedThumb({
    super.key,
    required this.tag,
    required this.url,
    required this.size,
    this.headers = const {},
    this.cacheWidth,
    this.placeholder,
    this.broken,
  });

  final Object tag;
  final String? url;
  final double size;
  final Map<String, String> headers;
  final int? cacheWidth;
  final ThemeIcon? placeholder;
  final ThemeIcon? broken;

  @override
  Widget build(BuildContext context) {
    final image = url?.trim() ?? '';
    final thumb = PixelThumb(
      url: image.isEmpty ? null : image,
      size: size,
      headers: headers,
      cacheWidth: cacheWidth,
      placeholder: placeholder,
      broken: broken,
      reveal: false,
    );
    final reduceMotion = MotionScope.maybeOf(context)?.reduceMotion ?? false;
    if (reduceMotion || image.isEmpty) return thumb;
    return Hero(tag: tag, flightShuttleBuilder: _buildShuttle, child: thumb);
  }

  Widget _buildShuttle(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext fromHeroContext,
    BuildContext toHeroContext,
  ) {
    final t = toHeroContext.tokens;
    final image = url?.trim() ?? '';
    final corner = t.metrics.thumbRadius ?? BorderRadius.zero;
    final readable = Directionality.maybeOf(flightContext) ?? TextDirection.ltr;
    return Directionality(
      textDirection: readable,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: t.colors.sunk,
          borderRadius: corner,
          border: Border.all(color: t.colors.frame, width: t.metrics.border),
        ),
        child: ClipRRect(
          borderRadius: corner,
          child: image.isEmpty
              ? Center(
                  child: PixelIcon(
                    placeholder ?? t.icons.image,
                    color: t.colors.icon,
                  ),
                )
              : PixelImage(
                  url: image,
                  headers: headers,
                  cacheWidth: cacheWidth,
                  placeholderIcon: placeholder,
                  brokenIcon: broken,
                  reveal: false,
                ),
        ),
      ),
    );
  }
}
