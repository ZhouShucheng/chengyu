import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';

/// 用当前主题节奏把单个程序解析成可渲染方案。
ResolvedMotion previewResolvedMotion(
  ThemeTokens t,
  MotionProgram program, {
  required MotionTriggerKind trigger,
  Map<String, String> match = const <String, String>{},
}) => resolvedMotionFrom(
  program: program,
  trigger: trigger,
  match: match,
  fast: t.motion.fast,
  base: t.motion.base,
  standard: t.motion.standard,
);

Widget _genericStage(ThemeTokens t, ResolvedMotion motion) {
  return PixelPanel(
    child: PixelListRow(
      icon: t.icons.animation,
      iconColor: t.colors.accent,
      title: '示例条目',
      subtitle:
          '${motion.trigger.label} · ${motionProgramLayerSummary(motion)} · '
          '${motion.program.tier.label}',
    ),
  );
}

Widget _progressStage(ThemeTokens t, ResolvedMotion motion, double raw) {
  return PixelPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('示例条目', style: t.type.body),
        SizedBox(height: t.metrics.sm),
        PixelProgressTrack(
          child: motion.build(raw, ColoredBox(color: t.colors.accent)),
        ),
      ],
    ),
  );
}

Widget _ambientStage(ThemeTokens t, ResolvedMotion motion) {
  MotionEffectKind? effect;
  for (final layer in motion.layers) {
    if (isMotionAmbientEffect(layer.recipe.effect)) {
      effect = layer.recipe.effect;
      break;
    }
  }
  final backdrop = t.backgroundMotion ?? fallbackBackdropMotion(t);
  return PixelPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PixelListRow(
          icon: t.icons.animation,
          iconColor: t.colors.accent,
          title: '示例条目',
          subtitle:
              '${motion.trigger.label} · ${motionProgramLayerSummary(motion)}',
        ),
        if (effect != null) ...[
          SizedBox(height: t.metrics.sm),
          SizedBox(
            height: t.metrics.historyThumb,
            child: ClipRect(
              child: PixelAmbientBackdrop(
                key: ValueKey<int>(backdrop.seed),
                effect: effect,
                motion: backdrop,
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

Widget _emptySample(ThemeTokens t, ResolvedMotion motion, double raw) {
  final sample = Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      PixelIcon(t.icons.inbox, size: t.metrics.icon + 8, color: t.colors.icon),
      SizedBox(height: t.metrics.md),
      Text('还没有内容', style: t.type.caption),
    ],
  );
  if (!motion.hasLayerMotion) return sample;
  return motion.build(raw, sample);
}

Widget _emptyStage(
  ThemeTokens t,
  ResolvedMotion motion, {
  required Animation<double> animation,
  required bool active,
}) {
  final visual = motion.program.visual;
  Widget body;
  if (visual != null) {
    Widget visualBody = Center(
      child: PixelMotionVisual(
        visual: visual,
        size: t.metrics.historyThumb * 2,
        fallbackIcon: t.icons.inbox,
        loop: true,
      ),
    );
    if (motion.hasLayerMotion && active) {
      body = AnimatedBuilder(
        animation: animation,
        child: visualBody,
        builder: (context, child) => motion.build(animation.value, child!),
      );
    } else if (motion.hasLayerMotion) {
      body = motion.build(1, visualBody);
    } else {
      body = visualBody;
    }
  } else if (motion.hasLayerMotion && active) {
    body = AnimatedBuilder(
      animation: animation,
      builder: (context, _) => _emptySample(t, motion, animation.value),
    );
  } else {
    body = _emptySample(t, motion, 1);
  }
  return PixelPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PixelListRow(
          icon: t.icons.animation,
          iconColor: t.colors.accent,
          title: '空状态预览',
          subtitle:
              '${motion.trigger.label} · ${motionProgramLayerSummary(motion)}',
        ),
        SizedBox(height: t.metrics.sm),
        body,
      ],
    ),
  );
}

Widget _drawerStage(ThemeTokens t, ResolvedMotion motion, double raw) {
  final progress = motion.ease(raw);
  final panel = Container(
    width: t.metrics.drawerWidth * 0.72,
    height: double.infinity,
    decoration: BoxDecoration(
      color: t.colors.panel,
      border: Border(
        right: BorderSide(color: t.colors.frame, width: t.metrics.border),
      ),
    ),
    padding: EdgeInsets.all(t.metrics.md),
    child: Text('侧边栏示例', style: t.type.label),
  );
  return ClipRect(
    child: SizedBox(
      height: t.metrics.historyThumb * 2,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: t.colors.page),
          Opacity(
            opacity: progress.clamp(0.0, 1.0),
            child: ColoredBox(color: t.colors.overlay),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: motion.build(raw, panel),
          ),
          Positioned(
            left: t.metrics.md,
            top: t.metrics.md,
            child: PixelMenuButton(
              label: '菜单示例',
              progress: progress,
              morph: motion.program.menuMorph ?? MotionMenuMorph.foldX,
            ),
          ),
        ],
      ),
    ),
  );
}

Widget _tapStage(ThemeTokens t, ResolvedMotion motion, double raw) {
  final label = Container(
    padding: EdgeInsets.symmetric(
      horizontal: t.metrics.md,
      vertical: t.metrics.sm,
    ),
    child: Text('本地', style: t.type.heading.copyWith(color: t.colors.accent)),
  );
  return PixelPanel(
    child: SizedBox(
      height: t.metrics.historyThumb * 2,
      child: Center(child: motion.build(raw, label)),
    ),
  );
}

/// 预览页、预设页、目标页与编辑器共用的示例舞台。
///
/// 根据触发器和目标自动选择普通卡片 / 进度条 / 环境背景 / 抽屉 / 点击文字舞台。
Widget buildMotionPreviewStage(
  ThemeTokens t,
  ResolvedMotion? motion, {
  required Animation<double> animation,
  required bool active,
  String emptySubtitle = '点击下方触发器选择动画',
  MotionTargetEntry? targetEntry,
}) {
  if (motion == null) {
    return PixelPanel(
      child: PixelListRow(
        icon: t.icons.animation,
        iconColor: t.colors.accent,
        title: '示例条目',
        subtitle: emptySubtitle,
      ),
    );
  }
  final trigger = motion.trigger;
  if (trigger == MotionTriggerKind.emptyReveal) {
    return _emptyStage(t, motion, animation: animation, active: active);
  }
  if (trigger.driver == MotionDriver.progress) {
    final raw = !active ? 0.55 : animation.value;
    if (!active) return _progressStage(t, motion, raw);
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) => _progressStage(t, motion, animation.value),
    );
  }
  if (trigger.driver == MotionDriver.ambient) {
    return _ambientStage(t, motion);
  }
  final isDrawer =
      targetEntry?.scope.level == MotionScopeLevel.anchor &&
      targetEntry?.scope.id == MotionAnchorIds.drawer;
  if (isDrawer) {
    if (!active || motion.isNone) {
      return _drawerStage(t, motion, active ? 0.0 : 1.0);
    }
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) => _drawerStage(t, motion, animation.value),
    );
  }
  if (trigger == MotionTriggerKind.tap) {
    if (!active || motion.isNone) return _tapStage(t, motion, 0.0);
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) => _tapStage(t, motion, animation.value),
    );
  }
  Widget stageAt(double raw) {
    if (trigger.driver == MotionDriver.loop) {
      return motion.build(raw, _genericStage(t, motion));
    }
    return motion.build(raw, _genericStage(t, motion));
  }

  if (!active || motion.isNone) {
    if (trigger.driver == MotionDriver.loop) return _genericStage(t, motion);
    // 空闲 / 减少动画时保持完整可见的静态示例；播放时再从起点演到终点。
    return stageAt(1.0);
  }
  return AnimatedBuilder(
    animation: animation,
    builder: (context, _) {
      final raw = trigger.isExit ? 1 - animation.value : animation.value;
      return stageAt(raw);
    },
  );
}
