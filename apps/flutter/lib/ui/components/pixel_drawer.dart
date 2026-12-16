import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../primitives/pixel_display.dart';
import '../primitives/pixel_pattern.dart';
import '../slots/app_slots.dart';
import '../theme/app_theme.dart';

/// 首页左侧滑出侧边栏：遮罩 + 滑入面板，内容通过 `AppSlot.drawer*` 注入。
class PixelDrawer extends StatelessWidget {
  const PixelDrawer({super.key, required this.open, required this.onClose});

  final bool open;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final slots = context.uiSlots;
    final header = slots.build(context, AppSlot.drawerHeader);
    final body = slots.build(context, AppSlot.drawerBody);
    final footer = slots.build(context, AppSlot.drawerFooter);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final width = math.min(
      t.metrics.drawerWidth,
      math.max(0.0, screenWidth - t.metrics.pagePadding.horizontal),
    );
    final pattern = t.patterns.panel;
    final panel = SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          t.metrics.lg,
          t.metrics.md,
          t.metrics.lg,
          t.metrics.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: PixelIconButton(
                key: const ValueKey('drawer-close'),
                icon: t.icons.close,
                label: '关闭菜单',
                flat: true,
                onTap: onClose,
              ),
            ),
            for (var index = 0; index < header.length; index += 1) ...[
              SizedBox(height: t.metrics.sm),
              header[index],
            ],
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var index = 0; index < body.length; index += 1) ...[
                      if (index > 0) SizedBox(height: t.metrics.sm),
                      body[index],
                    ],
                  ],
                ),
              ),
            ),
            for (var index = 0; index < footer.length; index += 1) ...[
              if (index > 0) SizedBox(height: t.metrics.sm),
              footer[index],
            ],
          ],
        ),
      ),
    );
    final content = Container(
      width: width,
      height: double.infinity,
      decoration: BoxDecoration(
        color: t.colors.panel,
        border: Border(
          right: BorderSide(color: t.colors.frame, width: t.metrics.border),
        ),
      ),
      child: t.metrics.flat
          ? panel
          : CustomPaint(
              painter: CheckerPainter(
                base: pattern.base,
                dot: pattern.dot,
                cell: pattern.cell,
              ),
              child: panel,
            ),
    );
    return IgnorePointer(
      ignoring: !open,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedOpacity(
            opacity: open ? 1 : 0,
            duration: t.motion.base,
            curve: t.motion.standard,
            child: GestureDetector(
              onTap: open ? onClose : null,
              behavior: HitTestBehavior.opaque,
              child: ColoredBox(
                color: t.colors.overlay,
                child: Semantics(button: true, label: '关闭菜单'),
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: AnimatedSlide(
              offset: open ? Offset.zero : const Offset(-1, 0),
              duration: t.motion.base,
              curve: t.motion.standard,
              child: content,
            ),
          ),
        ],
      ),
    );
  }
}
