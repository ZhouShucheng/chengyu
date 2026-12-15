import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';

/// 动画预览的两个选项。
enum _PreviewMode { theme, library }

/// 动画预览：
///
/// - 当前主题：列出全部事件，按当前主题解析出的实际配方播放；
/// - 动画库：同样列出全部事件，点击事件展开全部效果与三档预设，逐个试播。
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
  MotionPreset _libraryPreset = MotionPreset.standard;
  bool _slow = false;
  bool _active = false;
  Timer? _resetTimer;

  static final List<MotionEffectKind> _libraryEffects = MotionEffectKind.values
      .where((effect) => effect != MotionEffectKind.none)
      .toList(growable: false);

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

  MotionRecipe _libraryRecipe(
    BuildContext context,
    MotionEvent event,
    MotionEffectKind effect,
    MotionPreset preset,
  ) {
    final t = context.tokens;
    return resolveMotionRecipe(
      event,
      {'effect': effect.key, 'preset': preset.key},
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
    final effect = current.effect == MotionEffectKind.none
        ? MotionEffectKind.fade
        : current.effect;
    final preset = current.preset;
    final recipe = _libraryRecipe(context, event, effect, preset);
    setState(() {
      _libraryEvent = event;
      _libraryEffect = effect;
      _libraryPreset = preset;
    });
    _playRecipe(recipe);
  }

  void _selectLibraryEffect(MotionEffectKind effect) {
    final event = _libraryEvent;
    if (event == null) return;
    setState(() => _libraryEffect = effect);
    _playRecipe(_libraryRecipe(context, event, effect, _libraryPreset));
  }

  void _selectLibraryPreset(MotionPreset preset) {
    final event = _libraryEvent;
    if (event == null) return;
    setState(() => _libraryPreset = preset);
    _playRecipe(_libraryRecipe(context, event, _libraryEffect, preset));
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
    return _libraryRecipe(context, event, _libraryEffect, _libraryPreset);
  }

  String _paramsLabel(MotionRecipe recipe) {
    String n(String key, [double fallback = 0]) =>
        _formatNumber(recipe.param(key, fallback));
    return switch (recipe.effect) {
      MotionEffectKind.none ||
      MotionEffectKind.fade ||
      MotionEffectKind.sizeFade => '',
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
      recipe.preset.key,
      '${recipe.duration.inMilliseconds} ms',
      if (recipe.steps != null) '${recipe.steps} 帧',
      if (params.isNotEmpty) params,
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final recipe = _currentRecipe(t);
    final reduced = MotionScope.maybeOf(context)?.reduceMotion ?? false;
    final summary = recipe == null
        ? '点击下方事件展开动画选项，选择效果或预设即可试播。'
        : _summary(recipe);

    Widget stage = PixelPanel(
      child: PixelListRow(
        icon: t.icons.animation,
        iconColor: t.colors.accent,
        title: '示例条目',
        subtitle: recipe == null
            ? '点击下方事件选择动画效果'
            : '${recipe.event.label} · ${recipe.effect.label} · '
                  '${recipe.preset.label}',
      ),
    );
    if (_active && recipe != null && recipe.effect != MotionEffectKind.none) {
      stage = AnimatedBuilder(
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

    final subtitle = reduced
        ? '已开启减少动画，预览不播放动效。'
        : _mode == _PreviewMode.theme
        ? '点击事件，按当前主题播放一次。'
        : '点击事件展开全部动画效果，选择即可试播。';
    return PixelPage(
      child: PixelPageList(
        children: [
          PixelPageHeader(title: '动画预览', showBack: true, subtitle: subtitle),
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
          SizedBox(height: t.metrics.sm),
          Text(summary, style: t.type.caption),
          SizedBox(height: t.metrics.md),
          PixelCheckbox(
            checked: _slow,
            label: '慢速 0.5×',
            labelStyle: t.type.label,
            onChanged: (value) => setState(() => _slow = value),
          ),
          SizedBox(height: t.metrics.lg),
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
                    child: _mode == _PreviewMode.theme
                        ? _themeRow(t, MotionEvent.values[index])
                        : _libraryRow(t, MotionEvent.values[index]),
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
      icon: t.icons.play,
      iconColor: overridden ? t.colors.accent : t.colors.icon,
      title: event.label,
      subtitle:
          '${event.key} · ${recipe.effect.label} · ${recipe.preset.label}'
          '${recipe.steps != null ? ' · ${recipe.steps} 帧' : ''}',
      trailing: overridden ? PixelChip(label: '主题覆盖') : null,
      onTap: () => _playThemeEvent(event),
    );
  }

  Widget _libraryRow(ThemeTokens t, MotionEvent event) {
    final expanded = _libraryEvent == event;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PixelListRow(
          key: ValueKey('motion-library-${event.key}'),
          icon: t.icons.play,
          iconColor: expanded ? t.colors.accent : t.colors.icon,
          title: event.label,
          subtitle: event.key,
          trailing: PixelIcon(
            t.icons.expandMore,
            size: t.metrics.icon,
            color: expanded ? t.colors.accent : t.colors.icon,
          ),
          onTap: () => _toggleLibraryEvent(event),
        ),
        if (expanded) ...[
          SizedBox(height: t.metrics.sm),
          Text('动画效果', style: t.type.label),
          SizedBox(height: t.metrics.xs),
          Wrap(
            spacing: t.metrics.xs,
            runSpacing: t.metrics.xs,
            children: [
              for (final effect in _libraryEffects)
                PixelButton(
                  key: ValueKey('motion-effect-${effect.key}'),
                  label: effect.label,
                  primary: effect == _libraryEffect,
                  onTap: () => _selectLibraryEffect(effect),
                ),
            ],
          ),
          SizedBox(height: t.metrics.sm),
          Text('预设', style: t.type.label),
          SizedBox(height: t.metrics.xs),
          Wrap(
            spacing: t.metrics.xs,
            runSpacing: t.metrics.xs,
            children: [
              for (final preset in MotionPreset.values)
                PixelButton(
                  key: ValueKey('motion-preset-${preset.key}'),
                  label: preset.label,
                  primary: preset == _libraryPreset,
                  onTap: () => _selectLibraryPreset(preset),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
