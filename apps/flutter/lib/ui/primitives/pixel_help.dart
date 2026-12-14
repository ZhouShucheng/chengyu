import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'pixel_icon.dart';

/// 控件旁的「?」帮助：点击后在原位展开，不弹到页面中心。
///
/// 只放功能 / 用法 / 风险说明；实现原理写进代码注释或文档，不作为界面文案。
class PixelHelp extends StatelessWidget {
  const PixelHelp({super.key, required this.message, this.label = '帮助'});

  final String message;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: message,
        triggerMode: TooltipTriggerMode.tap,
        preferBelow: true,
        textAlign: TextAlign.start,
        textStyle: t.type.caption.copyWith(color: t.colors.label),
        decoration: BoxDecoration(
          color: t.colors.panel,
          borderRadius: t.metrics.panelRadius,
          border: Border.all(color: t.colors.frame, width: t.metrics.border),
        ),
        padding: t.metrics.wellPadding,
        margin: EdgeInsets.symmetric(horizontal: t.metrics.md),
        verticalOffset: t.metrics.sm,
        showDuration: t.motion.toast,
        child: SizedBox(
          width: t.metrics.icon + t.metrics.sm * 2,
          height: t.metrics.buttonHeight,
          child: Center(
            child: PixelIcon(
              t.icons.help,
              size: t.metrics.iconSmall + 2,
              color: t.colors.label,
            ),
          ),
        ),
      ),
    );
  }
}
