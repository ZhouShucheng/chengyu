import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';

/// 动画预览的两个选项。
enum _PreviewMode { theme, library }

/// 动画预览：
///
/// - 顶部（标题、选项、示例、摘要、慢速）固定不随列表滚动；
/// - 当前主题：列出全部事件，按当前主题解析出的实际配方播放；
/// - 动画库：同样列出全部事件，点击事件展开该事件白名单内的档位与效果，
///   逐个试播；白名单外的效果不出现。
class MotionPreviewPage extends StatefulWidget {
  const MotionPreviewPage({super.key});

  @override
  State<MotionPreviewPage> createState() => _MotionPreviewPageState();
}

class _MotionPreviewPageState extends State<MotionPreviewPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  _PreviewMode _mode = _PreviewMode.theme;
  MotionEvent _themeEvent = MotionEvent.pageEnter;
  MotionEvent? _libraryEvent;
  MotionEffectKind _libraryEffect = MotionEffectKind.fade;
  MotionTier _libraryTier = MotionTier.standard;
  bool _slow = false;
  bool _active = false;
  Timer? _resetTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: Duration.zero);
  }

  @override
  void dispose() {
    _resetTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  List<MotionEffectKind> _libraryEffectsFor(MotionEvent event) {
    return MotionEffectKind.values
        .where(
          (effect) =>
              effect != MotionEffectKind.none &&
              event.allowedEffects.contains(effect),
        )
        .toList(growable: false);
  }

  MotionRecipe _libraryRecipe(
    BuildContext context,
    MotionEvent event,
    MotionEffectKind effect,
    MotionTier tier,
  ) {
    final t = context.tokens;
    return resolveMotionRecipe(
      event,
      {'effect': effect.key, 'tier': tier.key},
      fast: t.motion.fast,
      base: t.motion.base,
      standard: t.motion.standard,
    );
  }

  void _playRecipe(MotionRecipe recipe) {
    final t = context.tokens;
    final settings = readMotionSettings(context);
    final rate = _slow ? 0.5 : 1.0;
    final duration = scaleMotionDuration(
      recipe.duration,
      reduceMotion: settings.reduceMotion,
      rate: rate,
    );
    _resetTimer?.cancel();
    if (recipe.effect == MotionEffectKind.none || duration == Duration.zero) {
      _controller
        ..stop()
        ..value = 0;
      setState(() => _active = false);
      return;
    }
    setState(() => _active = true);
    _controller
      ..stop()
      ..duration = duration
      ..value = 0;
    _controller.forward().whenComplete(() {
      if (!mounted || !_active) return;
      // 播完停留片刻后回到完整示例卡片：退出型效果以及把撕开 / 溶解类效果
      // 配到进入型事件时，末帧不是完整卡片，需要复位才能继续试播。
      _resetTimer = Timer(t.motion.slow, () {
        if (!mounted) return;
        setState(() => _active = false);
        _controller.value = 0;
      });
    });
  }

  void _switchMode(_PreviewMode mode) {
    if (_mode == mode) return;
    _resetTimer?.cancel();
    _controller
      ..stop()
      ..value = 0;
    setState(() {
      _mode = mode;
      _active = false;
    });
  }

  void _playThemeEvent(MotionEvent event) {
    setState(() => _themeEvent = event);
    _playRecipe(context.tokens.motion.recipeFor(event));
  }

  void _toggleLibraryEvent(MotionEvent event) {
    if (_libraryEvent == event) {
      _resetTimer?.cancel();
      _controller
        ..stop()
        ..value = 0;
      setState(() {
        _libraryEvent = null;
        _active = false;
      });
      return;
    }
    final current = context.tokens.motion.recipeFor(event);
    final allowed = _libraryEffectsFor(event);
    final effect = allowed.contains(current.effect)
        ? current.effect
        : allowed.isEmpty
        ? current.effect
        : allowed.first;
    final tier = current.tier;
    final recipe = _libraryRecipe(context, event, effect, tier);
    setState(() {
      _libraryEvent = event;
      _libraryEffect = effect;
      _libraryTier = tier;
    });
    _playRecipe(recipe);
  }

  void _selectLibraryEffect(MotionEffectKind effect) {
    final event = _libraryEvent;
    if (event == null) return;
    setState(() => _libraryEffect = effect);
    _playRecipe(_libraryRecipe(context, event, effect, _libraryTier));
  }

  void _selectLibraryTier(MotionTier tier) {
    final event = _libraryEvent;
    if (event == null) return;
    setState(() => _libraryTier = tier);
    _playRecipe(_libraryRecipe(context, event, _libraryEffect, tier));
  }

  bool _isThemeOverridden(BuildContext context, MotionEvent event) {
    final theme = AppThemeScope.of(context);
    return theme is PaletteTheme &&
        theme.palette.motionEffects.containsKey(event.key);
  }

  MotionRecipe? _currentRecipe(ThemeTokens t) {
    if (_mode == _PreviewMode.theme) return t.motion.recipeFor(_themeEvent);
    final event = _libraryEvent;
    if (event == null) return null;
    return _libraryRecipe(context, event, _libraryEffect, _libraryTier);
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
      MotionEffectKind.slideFade => 'dx ${n('dx')} · dy ${n('dy', 0.02)}',
      MotionEffectKind.scaleFade => 'scale ${n('scale', 0.98)}',
      MotionEffectKind.split =>
        'gap ${n('gap', 0.12)} · spin ${n('spin', 0.04)}',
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
    };
  }

  String _formatNumber(double value) {
    if (value == value.roundToDouble()) return '${value.round()}';
    return value
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  String _summary(MotionRecipe recipe) {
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
      child: SizedBox(
        height: t.metrics.buttonHeight * 2,
        child: Align(
          alignment: Alignment.centerLeft,
          child: PixelListRow(
            icon: t.icons.animation,
            iconColor: t.colors.accent,
            title: '示例条目',
            subtitle:
                '${recipe.event.label} · ${recipe.effect.label} · '
                '${recipe.tier.label}',
          ),
        ),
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
    final motion =
        t.backgroundMotion ??
        AppBackdropMotion(
          stars: 28,
          twinkle: 0.6,
          speed: 1,
          drift: 0.04,
          minSize: 0.8,
          maxSize: 2.4,
          colors: [t.colors.text, t.colors.accent],
          glow: 0.35,
          seed: 1,
        );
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

  Widget _buildStage(ThemeTokens t, MotionRecipe? recipe) {
    if (recipe == null) {
      return PixelPanel(
        child: PixelListRow(
          icon: t.icons.animation,
          iconColor: t.colors.accent,
          title: '示例条目',
          subtitle: '点击下方事件选择动画效果',
        ),
      );
    }
    if (recipe.event.driver == MotionDriver.progress) {
      if (!_active) {
        return _progressStage(t, recipe, recipe.progress(0.55));
      }
      return AnimatedBuilder(
        animation: _controller,
        child: null,
        builder: (context, _) =>
            _progressStage(t, recipe, recipe.progress(_controller.value)),
      );
    }
    final stage = recipe.event.driver == MotionDriver.ambient
        ? _ambientStage(t, recipe)
        : _genericStage(t, recipe);
    if (!_active || recipe.effect == MotionEffectKind.none) return stage;
    return AnimatedBuilder(
      animation: _controller,
      child: stage,
      builder: (context, child) {
        final raw = recipe.event.isExit
            ? 1 - _controller.value
            : _controller.value;
        return buildMotionEffect(recipe, recipe.progress(raw), child!);
      },
    );
  }

  Widget _tierButtons(ThemeTokens t) {
    final tiers = MotionTier.values;
    return Row(
      children: [
        for (var index = 0; index < tiers.length; index += 1) ...[
          if (index > 0) SizedBox(width: t.metrics.xs),
          Expanded(
            child: PixelButton(
              key: ValueKey('motion-tier-${tiers[index].key}'),
              label: tiers[index].label,
              primary: tiers[index] == _libraryTier,
              expanded: true,
              onTap: () => _selectLibraryTier(tiers[index]),
            ),
          ),
        ],
      ],
    );
  }

  Widget _effectButtons(ThemeTokens t, List<MotionEffectKind> effects) {
    final rows = <Widget>[];
    for (var index = 0; index < effects.length; index += 2) {
      final left = effects[index];
      final right = index + 1 < effects.length ? effects[index + 1] : null;
      if (rows.isNotEmpty) rows.add(SizedBox(height: t.metrics.xs));
      rows.add(
        Row(
          children: [
            Expanded(
              child: PixelButton(
                key: ValueKey('motion-effect-${left.key}'),
                label: left.label,
                primary: left == _libraryEffect,
                expanded: true,
                onTap: () => _selectLibraryEffect(left),
              ),
            ),
            SizedBox(width: t.metrics.xs),
            Expanded(
              child: right == null
                  ? const SizedBox.shrink()
                  : PixelButton(
                      key: ValueKey('motion-effect-${right.key}'),
                      label: right.label,
                      primary: right == _libraryEffect,
                      expanded: true,
                      onTap: () => _selectLibraryEffect(right),
                    ),
            ),
          ],
        ),
      );
    }
    return Column(children: rows);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final recipe = _currentRecipe(t);
    final reduced = MotionScope.maybeOf(context)?.reduceMotion ?? false;
    final summary = recipe == null ? null : _summary(recipe);
    final stage = _buildStage(t, recipe);
    final subtitle = reduced
        ? '已开启减少动画，预览不播放动效。'
        : _mode == _PreviewMode.theme
        ? '点击事件，按当前主题播放一次。'
        : null;
    return PixelPage(
      child: Column(
        children: [
          Padding(
            padding: t.metrics.pagePadding.copyWith(bottom: 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PixelPageHeader(
                  title: '动画预览',
                  showBack: true,
                  subtitle: subtitle,
                ),
                SizedBox(height: t.metrics.lg),
                PixelSegmented(
                  options: [
                    (icon: t.icons.palette, label: '当前主题'),
                    (icon: t.icons.extension, label: '动画库'),
                  ],
                  selected: _mode.index,
                  onChanged: (index) => _switchMode(_PreviewMode.values[index]),
                ),
                SizedBox(height: t.metrics.lg),
                stage,
                if (summary != null) ...[
                  SizedBox(height: t.metrics.sm),
                  Text(summary, style: t.type.caption),
                ],
                SizedBox(height: t.metrics.md),
                PixelCheckbox(
                  checked: _slow,
                  label: '慢速 0.5×',
                  labelStyle: t.type.label,
                  onChanged: (value) => setState(() => _slow = value),
                ),
              ],
            ),
          ),
          Expanded(
            child: PixelPageList(
              padding: t.metrics.pagePadding.copyWith(top: t.metrics.sm),
              children: [
                PixelPanel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (
                        var index = 0;
                        index < MotionEvent.values.length;
                        index += 1
                      )
                        PixelListTile(
                          last: index == MotionEvent.values.length - 1,
                          padding: EdgeInsets.symmetric(
                            horizontal: t.metrics.md,
                            vertical: t.metrics.md - 2,
                          ),
                          child: _mode == _PreviewMode.theme
                              ? _themeRow(t, MotionEvent.values[index])
                              : _libraryRow(t, MotionEvent.values[index]),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _themeRow(ThemeTokens t, MotionEvent event) {
    final recipe = t.motion.recipeFor(event);
    final overridden = _isThemeOverridden(context, event);
    return PixelListRow(
      key: ValueKey('motion-theme-${event.key}'),
      title: event.label,
      subtitle:
          '${event.key} · ${recipe.effect.label} · ${recipe.tier.label}'
          '${recipe.steps != null ? ' · ${recipe.steps} 帧' : ''}',
      trailing: overridden ? PixelChip(label: '主题覆盖') : null,
      onTap: () => _playThemeEvent(event),
    );
  }

  Widget _libraryRow(ThemeTokens t, MotionEvent event) {
    final expanded = _libraryEvent == event;
    final effects = _libraryEffectsFor(event);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PixelListRow(
          key: ValueKey('motion-library-${event.key}'),
          title: event.label,
          subtitle: '${event.key} · ${event.driver.label}',
          trailing: PixelIcon(
            expanded ? t.icons.expandMore : t.icons.chevronRight,
            size: t.metrics.icon,
            color: expanded ? t.colors.accent : t.colors.icon,
          ),
          onTap: () => _toggleLibraryEvent(event),
        ),
        if (expanded) ...[
          SizedBox(height: t.metrics.sm),
          Text('档位', style: t.type.label),
          SizedBox(height: t.metrics.xs),
          _tierButtons(t),
          SizedBox(height: t.metrics.sm),
          Text('动画效果', style: t.type.label),
          SizedBox(height: t.metrics.xs),
          _effectButtons(t, effects),
        ],
      ],
    );
  }
}
