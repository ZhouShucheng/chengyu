import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../motion/recipe/motion_recipe.dart';
import '../primitives/pixel_pattern.dart';
import '../slots/app_slots.dart';
import '../theme/app_theme.dart';

/// 首页左侧滑出侧边栏：遮罩 + 滑入面板，打开 / 关闭各自读取
/// `surface.open/close` 在「三横线侧边栏」目标上的程序。
class PixelDrawer extends StatelessWidget {
  const PixelDrawer({
    super.key,
    required this.open,
    required this.animation,
    required this.openMotion,
    required this.closeMotion,
    required this.onClose,
    this.builtIn = const <Widget>[],
  });

  final bool open;
  final Animation<double> animation;
  final ResolvedMotion openMotion;
  final ResolvedMotion closeMotion;
  final VoidCallback onClose;

  /// 抽屉的内置内容（排在插件插槽之前）；插件仍通过插槽追加。
  final List<Widget> builtIn;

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
                    for (var index = 0; index < builtIn.length; index += 1) ...[
                      if (index > 0) SizedBox(height: t.metrics.sm),
                      builtIn[index],
                    ],
                    if (builtIn.isNotEmpty && body.isNotEmpty)
                      SizedBox(height: t.metrics.sm),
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
          final motion = !open && animation.status == AnimationStatus.reverse
              ? closeMotion
              : openMotion;
          final progress = motion.spring == null
              ? motion.ease(animation.value)
              : animation.status == AnimationStatus.reverse
              ? motion.springProgressReverse(animation.value)
              : motion.springProgress(animation.value);
          final animatedChild = motion.spring == null
              ? motion.build(animation.value, child!)
              : motion.buildSpring(progress, child!);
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
              Align(alignment: Alignment.centerLeft, child: animatedChild),
            ],
          );
        },
      ),
    );
  }
}
