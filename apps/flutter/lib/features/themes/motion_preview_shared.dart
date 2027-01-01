import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';

/// 某个事件在动画库里可用的效果（白名单内，不含 none）。
List<MotionEffectKind> motionLibraryEffectsFor(MotionEvent event) {
  return MotionEffectKind.values
      .where(
        (effect) =>
            effect != MotionEffectKind.none &&
            event.allowedEffects.contains(effect),
      )
      .toList(growable: false);
}

String _formatNumber(double value) {
  if (value == value.roundToDouble()) return '${value.round()}';
  return value
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

String _paramsLabel(MotionRecipe recipe) {
  String n(String key, [double fallback = 0]) =>
      _formatNumber(recipe.param(key, fallback));
  return switch (recipe.effect) {
    MotionEffectKind.none ||
    MotionEffectKind.fade ||
    MotionEffectKind.sizeFade ||
    MotionEffectKind.fill ||
    MotionEffectKind.starfield ||
    MotionEffectKind.rain ||
    MotionEffectKind.bubbles => '',
    MotionEffectKind.fireworks =>
      'count ${recipe.param('count', 12).round()} · '
          'spread ${n('spread', 1)}',
    MotionEffectKind.snow =>
      'count ${recipe.param('count', 16).round()} · '
          'spread ${n('spread', 1.1)}',
    MotionEffectKind.slideFade => 'dx ${n('dx')} · dy ${n('dy', 0.02)}',
    MotionEffectKind.scaleFade => 'scale ${n('scale', 0.98)}',
    MotionEffectKind.split => 'gap ${n('gap', 0.12)} · spin ${n('spin', 0.04)}',
    MotionEffectKind.shatter =>
      '${recipe.param('cols', 5).round()}×${recipe.param('rows', 3).round()}'
          ' · spread ${n('spread', 1)}',
    MotionEffectKind.dissolve =>
      '${recipe.param('cols', 8).round()}×${recipe.param('rows', 6).round()}',
    MotionEffectKind.shake => 'amplitude ${n('amplitude', 0.035)}',
    MotionEffectKind.press => 'scale ${n('scale', 0.97)}',
    MotionEffectKind.lift => 'scale ${n('scale', 1.04)}',
    MotionEffectKind.runner => 'bounce ${n('bounce', 0.7)}',
    MotionEffectKind.blocks => 'cols ${recipe.param('cols', 12).round()}',
    MotionEffectKind.squish => 'stretch ${n('stretch', 0.12)}',
    MotionEffectKind.sink => 'depth ${n('depth', 0.05)}',
    MotionEffectKind.tilt =>
      'angle ${n('angle', 4)} · scale ${n('scale', 1.04)}',
    MotionEffectKind.hover =>
      'rise ${n('rise', 0.05)} · scale ${n('scale', 1.04)}',
    MotionEffectKind.pop => 'scale ${n('scale', 0.08)}',
    MotionEffectKind.breathe => 'depth ${n('depth', 0.55)}',
    MotionEffectKind.shimmer => 'width ${n('width', 0.3)}',
    MotionEffectKind.scan => 'thickness ${n('thickness', 0.06)}',
    MotionEffectKind.borderPulse =>
      'length ${n('length', 0.32)} · thickness ${n('thickness', 3.8)}',
  };
}

String motionRecipeSummary(MotionRecipe recipe) {
  final params = _paramsLabel(recipe);
  return [
    recipe.event.key,
    recipe.effect.key,
    recipe.tier.key,
    '${recipe.duration.inMilliseconds} ms',
    if (recipe.steps != null) '${recipe.steps} 帧',
    if (params.isNotEmpty) params,
  ].join(' · ');
}

Widget _genericStage(ThemeTokens t, MotionRecipe recipe) {
  return PixelPanel(
    child: PixelListRow(
      icon: t.icons.animation,
      iconColor: t.colors.accent,
      title: '示例条目',
      subtitle:
          '${recipe.event.label} · ${recipe.effect.label} · '
          '${recipe.tier.label}',
    ),
  );
}

Widget _progressStage(ThemeTokens t, MotionRecipe recipe, double progress) {
  return PixelPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('示例条目', style: t.type.body),
        SizedBox(height: t.metrics.sm),
        PixelProgressTrack(
          child: buildMotionEffect(
            recipe,
            progress,
            ColoredBox(color: t.colors.accent),
          ),
        ),
      ],
    ),
  );
}

Widget _ambientStage(ThemeTokens t, MotionRecipe recipe) {
  final enabled =
      recipe.effect != MotionEffectKind.none &&
      (motionEffectDrivers[recipe.effect]?.contains(MotionDriver.ambient) ??
          false);
  final motion = t.backgroundMotion ?? fallbackBackdropMotion(t);
  return PixelPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PixelListRow(
          icon: t.icons.animation,
          iconColor: t.colors.accent,
          title: '示例条目',
          subtitle:
              '${recipe.event.label} · ${recipe.effect.label} · '
              '${recipe.tier.label}',
        ),
        if (enabled) ...[
          SizedBox(height: t.metrics.sm),
          SizedBox(
            height: t.metrics.historyThumb,
            child: ClipRect(
              child: PixelAmbientBackdrop(
                key: ValueKey<int>(motion.seed),
                effect: recipe.effect,
                motion: motion,
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

/// 预览页与自定义动画页共用的示例舞台。
Widget buildMotionPreviewStage(
  ThemeTokens t,
  MotionRecipe? recipe, {
  required Animation<double> animation,
  required bool active,
  String emptySubtitle = '点击下方事件选择动画效果',
}) {
  if (recipe == null) {
    return PixelPanel(
      child: PixelListRow(
        icon: t.icons.animation,
        iconColor: t.colors.accent,
        title: '示例条目',
        subtitle: emptySubtitle,
      ),
    );
  }
  if (recipe.event.driver == MotionDriver.progress) {
    if (!active) return _progressStage(t, recipe, recipe.progress(0.55));
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) =>
          _progressStage(t, recipe, recipe.progress(animation.value)),
    );
  }
  final stage = recipe.event.driver == MotionDriver.ambient
      ? _ambientStage(t, recipe)
      : _genericStage(t, recipe);
  if (!active || recipe.effect == MotionEffectKind.none) return stage;
  return AnimatedBuilder(
    animation: animation,
    child: stage,
    builder: (context, child) {
      final raw = recipe.event.isExit ? 1 - animation.value : animation.value;
      return buildMotionEffect(recipe, recipe.progress(raw), child!);
    },
  );
}

Widget _clipPreviewCard(ThemeTokens t, MotionClip clip) {
  return PixelPanel(
    child: PixelListRow(
      icon: t.icons.animation,
      iconColor: t.colors.accent,
      title: switch (clip.scope) {
        MotionClipScope.control => '示例按钮',
        MotionClipScope.tapFeedback => '示例文字',
        MotionClipScope.parsingCard => '示例结果卡',
        _ => '示例条目',
      },
      subtitle: motionClipSummary(clip, t.motion),
    ),
  );
}

Widget _drawerClipStage(ThemeTokens t, MotionClip clip, double raw) {
  final base = t.motion;
  final progress = motionClipProgress(clip, base, raw);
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
            child: buildMotionClipEffect(clip, base, raw, panel),
          ),
          Positioned(
            left: t.metrics.md,
            top: t.metrics.md,
            child: PixelMenuButton(
              label: '菜单示例',
              progress: progress,
              morph: clip.menuMorph ?? MotionMenuMorph.foldX,
            ),
          ),
        ],
      ),
    ),
  );
}

Widget _tapFeedbackClipStage(ThemeTokens t, MotionClip clip, double raw) {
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
      child: Center(child: buildMotionClipEffect(clip, t.motion, raw, label)),
    ),
  );
}

/// 整体动画成品的预览舞台：控件 / 进入用示例卡片，侧边栏用迷你抽屉场景。
Widget buildMotionClipPreviewStage(
  ThemeTokens t,
  MotionClip? clip, {
  required Animation<double> animation,
  required bool active,
  String emptySubtitle = '选择一个拼装动画',
}) {
  if (clip == null) {
    return PixelPanel(
      child: PixelListRow(
        icon: t.icons.animation,
        iconColor: t.colors.accent,
        title: '示例条目',
        subtitle: emptySubtitle,
      ),
    );
  }
  Widget stageAt(double raw) {
    if (clip.scope == MotionClipScope.drawer) {
      return _drawerClipStage(t, clip, raw);
    }
    if (clip.scope == MotionClipScope.tapFeedback) {
      return _tapFeedbackClipStage(t, clip, raw);
    }
    final card = _clipPreviewCard(t, clip);
    if (clip.scope == MotionClipScope.cardOpen && clip.cardLayers.isNotEmpty) {
      final pressed = buildMotionClipLayersEffect(
        clip,
        clip.cardLayers,
        t.motion,
        math.sin(raw * math.pi),
        card,
      );
      return buildMotionClipEffect(clip, t.motion, raw, pressed);
    }
    return buildMotionClipEffect(clip, t.motion, raw, card);
  }

  if (!active) {
    if (clip.scope.isLoop) return _clipPreviewCard(t, clip);
    return stageAt(clip.scope == MotionClipScope.cardOpen ? 1.0 : 0.0);
  }
  return AnimatedBuilder(
    animation: animation,
    builder: (context, _) => stageAt(animation.value),
  );
}
