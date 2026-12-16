import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// 三横线菜单按钮：三条横线自上而下长度递减，尺寸与颜色全部来自 token。
class PixelMenuButton extends StatelessWidget {
  const PixelMenuButton({
    super.key,
    required this.label,
    this.onTap,
    this.active = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool active;

  static const _barFactors = <double>[1, 0.68, 0.42];

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final width = t.metrics.menuWidth;
    final lineHeight = t.metrics.menuLineHeight;
    final totalHeight =
        lineHeight * _barFactors.length +
        t.metrics.menuLineGap * (_barFactors.length - 1);
    final color = active ? t.colors.accent : t.colors.icon;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: t.metrics.buttonHeight,
          height: t.metrics.buttonHeight,
          child: Center(
            child: SizedBox(
              width: width,
              height: totalHeight,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final factor in _barFactors)
                    Container(
                      width: width * factor,
                      height: lineHeight,
                      color: color,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
