import 'package:material_ui/material_ui.dart';

import '../motion/runtime/motion_replay.dart';
import '../motion/model/motion_target.dart';
import '../motion/model/motion_trigger.dart';
import '../theme/app_theme.dart';
import 'pixel_icon.dart';

/// 主题色预设 / 当前色块：圆形色块 + 名称，选中时右下角出现勾选标记。
class PixelColorOption extends StatelessWidget {
  const PixelColorOption({
    super.key,
    required this.color,
    required this.label,
    this.selected = false,
    this.onTap,
  });

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MotionReplay(
              trigger: MotionTriggerKind.selectionChange,
              signal: selected,
              target: const MotionTarget(roleId: MotionAnchorIds.selectionRole),
              child: SizedBox(
                width: t.metrics.buttonHeight,
                height: t.metrics.buttonHeight,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected ? t.colors.text : t.colors.frame,
                            width: selected
                                ? t.metrics.border + 1
                                : t.metrics.border,
                          ),
                        ),
                      ),
                    ),
                    if (selected)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: EdgeInsets.all(t.metrics.xs / 2),
                          decoration: BoxDecoration(
                            color: t.colors.panel,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: t.colors.frame,
                              width: t.metrics.border,
                            ),
                          ),
                          child: PixelIcon(
                            t.icons.check,
                            size: t.metrics.iconSmall - 2,
                            color: t.colors.text,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SizedBox(height: t.metrics.xs),
            Text(label, style: t.type.micro),
          ],
        ),
      ),
    );
  }
}
