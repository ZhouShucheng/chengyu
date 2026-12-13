import 'package:material_ui/material_ui.dart';

import '../theme/theme_icons.dart';

/// 统一图标：优先渲染主题包里的位图，否则用 Material 字形。
///
/// 页面与组件不要直接写 `Icon(Icons.x)`；用 `context.tokens.icons.x`。
class PixelIcon extends StatelessWidget {
  const PixelIcon(this.icon, {super.key, this.size, this.color});

  final ThemeIcon icon;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final bytes = icon.bytes;
    if (bytes == null) return Icon(icon.data, size: size, color: color);
    return Image.memory(
      bytes,
      width: size,
      height: size,
      color: color,
      colorBlendMode: BlendMode.srcIn,
      filterQuality: FilterQuality.none,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => Icon(icon.data, size: size, color: color),
    );
  }
}
