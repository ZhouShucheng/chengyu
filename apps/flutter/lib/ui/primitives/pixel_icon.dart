import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/theme_icons.dart';

/// 统一图标：优先渲染主题包里的 SVG，其次位图，最后 Material 字形。
///
/// 页面与组件不要直接写 `Icon(Icons.x)`；用 `context.tokens.icons.x`。
class PixelIcon extends StatelessWidget {
  const PixelIcon(this.icon, {super.key, this.size, this.color, this.shadows});

  final ThemeIcon icon;
  final double? size;
  final Color? color;

  /// 字形图标的阴影（自定义位图 / SVG 图标忽略）。
  final List<Shadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final tint = icon.tint && color != null;
    final svg = icon.svgBytes;
    if (svg != null) {
      return SvgPicture.memory(
        svg,
        width: size,
        height: size,
        fit: BoxFit.contain,
        colorFilter: tint ? ColorFilter.mode(color!, BlendMode.srcIn) : null,
        placeholderBuilder: (_) => _fallback(tint),
        errorBuilder: (_, _, _) => _fallback(tint),
      );
    }
    final bytes = icon.bytes;
    if (bytes == null) return _fallback(tint);
    return Image.memory(
      bytes,
      width: size,
      height: size,
      color: tint ? color : null,
      colorBlendMode: tint ? BlendMode.srcIn : null,
      filterQuality: FilterQuality.none,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => _fallback(tint),
    );
  }

  Widget _fallback(bool tint) => Icon(
    icon.data,
    size: size,
    color: icon.isImage ? (tint ? color : null) : color,
    shadows: shadows,
  );
}
