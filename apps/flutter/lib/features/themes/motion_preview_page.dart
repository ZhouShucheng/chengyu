import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'motion_preview_shared.dart';

/// 动画预览的两个选项。
enum _PreviewMode { theme, library }

/// 动画预览：
/// - 当前主题：列出全部全局触发器，按当前主题 / 预设解析出的实际程序播放；
/// - 动画库：点击触发器展开该驱动可用的模板、档位并逐个试播。
class MotionPreviewPage extends StatefulWidget {
  const MotionPreviewPage({super.key});

  @override
  State<MotionPreviewPage> createState() => _MotionPreviewPageState();
}

class _MotionPreviewPageState extends State<MotionPreviewPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  _PreviewMode _mode = _PreviewMode.theme;
  MotionTriggerEntry _themeEntry = motionGlobalTriggerEntries.first;
  MotionTriggerEntry? _libraryEntry;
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

  ResolvedMotion _libraryMotion(
    ThemeTokens t,
    MotionTriggerEntry entry,
    MotionEffectKind effect,
    MotionTier tier,
  ) {
    final program = MotionProgram(
      id: 'preview.library',
      name: effect.label,
      tier: tier,
      layers: [MotionLayer(effect: effect)],
    );
    return previewResolvedMotion(
      t,
      program,
      trigger: entry.trigger,
      match: entry.match,
    );
  }

  void _playMotion(ResolvedMotion motion) {
    final t = context.tokens;
    final settings = readMotionSettings(context);
    final rate = _slow ? 0.5 : settings.rate;
    final duration = scaleMotionDuration(
      motion.baseDuration,
      reduceMotion: settings.reduceMotion,
      rate: rate,
    );
    _resetTimer?.cancel();
    if (motion.isNone || duration == Duration.zero) {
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

  void _playThemeEntry(MotionTriggerEntry entry) {
    setState(() => _themeEntry = entry);
    final motion = resolveOrDefaultMotion(
      context,
      entry.trigger,
      match: entry.match,
    );
    _playMotion(motion);
  }

  void _toggleLibraryEntry(MotionTriggerEntry entry) {
    if (_libraryEntry?.key == entry.key) {
      _resetTimer?.cancel();
      _controller
        ..stop()
        ..value = 0;
      setState(() {
        _libraryEntry = null;
        _active = false;
      });
      return;
    }
    final allowed = motionLibraryEffectsForTrigger(entry.trigger);
    final motion = resolveOrDefaultMotion(
      context,
      entry.trigger,
      match: entry.match,
    );
    final currentEffect = motion.layers.isEmpty
        ? allowed.first
        : motion.layers.first.recipe.effect;
    final effect = allowed.contains(currentEffect)
        ? currentEffect
        : allowed.first;
    final tier = motion.program.tier;
    setState(() {
      _libraryEntry = entry;
      _libraryEffect = effect;
      _libraryTier = tier;
    });
    _playMotion(_libraryMotion(context.tokens, entry, effect, tier));
  }

  void _selectLibraryEffect(MotionEffectKind effect) {
    final entry = _libraryEntry;
    if (entry == null) return;
    setState(() => _libraryEffect = effect);
    _playMotion(_libraryMotion(context.tokens, entry, effect, _libraryTier));
  }

  void _selectLibraryTier(MotionTier tier) {
    final entry = _libraryEntry;
    if (entry == null) return;
    setState(() => _libraryTier = tier);
    _playMotion(_libraryMotion(context.tokens, entry, _libraryEffect, tier));
  }

  bool _isThemeOverridden(MotionTriggerEntry entry) {
    final theme = AppThemeScope.of(context);
    if (theme is! PaletteTheme) return false;
    return theme.palette.motionProfile.resolve(
          entry.trigger,
          match: entry.match,
        ) !=
        null;
  }

  ResolvedMotion? _currentMotion(ThemeTokens t) {
    if (_mode == _PreviewMode.theme) {
      return resolveOrDefaultMotion(
        context,
        _themeEntry.trigger,
        match: _themeEntry.match,
      );
    }
    final entry = _libraryEntry;
    if (entry == null) return null;
    return _libraryMotion(t, entry, _libraryEffect, _libraryTier);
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

  Widget _themeRow(ThemeTokens t, MotionTriggerEntry entry) {
    final motion = resolveOrDefaultMotion(
      context,
      entry.trigger,
      match: entry.match,
    );
    final overridden = _isThemeOverridden(entry);
    return PixelListRow(
      key: ValueKey('motion-theme-${entry.key}'),
      title: entry.label,
      subtitle:
          '${entry.key} · ${motionProgramLayerSummary(motion)} · '
          '${motion.program.tier.label}'
          '${motion.steps != null ? ' · ${motion.steps} 帧' : ''}',
      trailing: overridden ? PixelChip(label: '主题覆盖') : null,
      onTap: () => _playThemeEntry(entry),
    );
  }

  Widget _libraryRow(ThemeTokens t, MotionTriggerEntry entry) {
    final expanded = _libraryEntry?.key == entry.key;
    final effects = motionLibraryEffectsForTrigger(entry.trigger);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PixelListRow(
          key: ValueKey('motion-library-${entry.key}'),
          title: entry.label,
          subtitle: '${entry.key} · ${entry.trigger.driver.label}',
          trailing: PixelIcon(
            expanded ? t.icons.expandMore : t.icons.chevronRight,
            size: t.metrics.icon,
            color: expanded ? t.colors.accent : t.colors.icon,
          ),
          onTap: () => _toggleLibraryEntry(entry),
        ),
        if (expanded) ...[
          SizedBox(height: t.metrics.sm),
          Text('档位', style: t.type.label),
          SizedBox(height: t.metrics.xs),
          _tierButtons(t),
          SizedBox(height: t.metrics.sm),
          Text('动画模板', style: t.type.label),
          SizedBox(height: t.metrics.xs),
          _effectButtons(t, effects),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final motion = _currentMotion(t);
    final reduced = MotionScope.maybeOf(context)?.reduceMotion ?? false;
    final summary = motion == null
        ? null
        : '${_mode == _PreviewMode.theme ? _themeEntry.key : _libraryEntry!.key} · ${motionProgramSummary(motion)}';
    final stage = buildMotionPreviewStage(
      t,
      motion,
      animation: _controller,
      active: _active,
    );
    final subtitle = reduced ? '已开启减少动画，预览不播放动效。' : null;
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
                SizedBox(height: t.metrics.md),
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
                        index < motionGlobalTriggerEntries.length;
                        index += 1
                      )
                        PixelListTile(
                          last: index == motionGlobalTriggerEntries.length - 1,
                          padding: EdgeInsets.symmetric(
                            horizontal: t.metrics.md,
                            vertical: t.metrics.md - 2,
                          ),
                          child: _mode == _PreviewMode.theme
                              ? _themeRow(t, motionGlobalTriggerEntries[index])
                              : _libraryRow(
                                  t,
                                  motionGlobalTriggerEntries[index],
                                ),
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
}
