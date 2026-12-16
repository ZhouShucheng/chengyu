import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../motion/effects/motion_effect.dart';
import '../motion/events/motion_event.dart';
import '../motion/runtime/motion_scope.dart';
import '../primitives/pixel_pattern.dart';
import '../slots/app_slots.dart';
import '../theme/app_theme.dart';

/// 首页左侧滑出侧边栏：遮罩 + 滑入面板，进入 / 退出效果走
/// `drawerOpen` / `drawerClose` 配方（默认从左侧滑入淡入）。
///
/// 菜单按钮由 AppShell 叠在侧边栏之上，打开后原位变成关闭 X；
/// 内容通过 `AppSlot.drawer*` 注入。
class PixelDrawer extends StatelessWidget {
  const PixelDrawer({
    super.key,
    required this.open,
    required this.animation,
    required this.onClose,
  });

  final bool open;
  final Animation<double> animation;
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
          t.metrics.homeHeaderHeight,
          t.metrics.lg,
          t.metrics.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < header.length; index += 1) ...[
              if (index > 0) SizedBox(height: t.metrics.sm),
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
      child: AnimatedBuilder(
        animation: animation,
        child: content,
        builder: (context, child) {
          final recipe = motionRecipeFor(
            context,
            animation.status == AnimationStatus.reverse
                ? MotionEvent.drawerClose
                : MotionEvent.drawerOpen,
          );
          final progress = recipe.progress(animation.value);
          return Stack(
            fit: StackFit.expand,
            children: [
              Opacity(
                opacity: progress.clamp(0.0, 1.0),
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
                child: buildMotionEffect(recipe, progress, child!),
              ),
            ],
          );
        },
      ),
    );
  }
}
