import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'motion_preset_controller.dart';
import 'motion_preview_shared.dart';

/// 自定义动画：多套全局动画预设 + 动画库式事件编辑。
///
/// - 第一项「当前主题」只读，动态跟随当前主题动效；
/// - 自定义预设可新增（复制当前选中预设）、重命名、删除；
/// - 顶部预设固定，下面是示例预览与事件列表；选中「当前主题」时列表只读。
class MotionPresetPage extends StatefulWidget {
  const MotionPresetPage({super.key, required this.store});

  final MotionPresetStore store;

  @override
  State<MotionPresetPage> createState() => _MotionPresetPageState();
}

class _MotionPresetPageState extends State<MotionPresetPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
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
    widget.store.addListener(_onStoreChanged);
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _resetTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  void _resetPreview() {
    _resetTimer?.cancel();
    _controller
      ..stop()
      ..value = 0;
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
      _resetTimer = Timer(t.motion.slow, () {
        if (!mounted) return;
        setState(() => _active = false);
        _controller.value = 0;
      });
    });
  }

  MotionRecipe? _currentRecipe(ThemeTokens t) {
    final preset = widget.store.selectedCustomPreset;
    if (preset == null) return t.motion.recipeFor(_themeEvent);
    final event = _libraryEvent;
    if (event == null) return null;
    return preset.recipeFor(event, t.motion);
  }

  Future<void> _selectPreset(String id) async {
    if (widget.store.selectedId == id) return;
    _resetPreview();
    setState(() {
      _active = false;
      _libraryEvent = null;
    });
    await widget.store.select(id);
  }

  Future<void> _createPreset() async {
    final name = await showPixelTextInputDialog(
      context: context,
      title: '自定义动画',
      subtitle: '复制当前预设的全部事件动画效果',
      label: '名称',
      hint: '输入预设名称',
      initial: '自定义动画 ${widget.store.presets.length + 1}',
      confirmLabel: '创建',
    );
    if (!mounted || name == null || name.trim().isEmpty) return;
    final motion = context.tokens.motion;
    _resetPreview();
    final created = await widget.store.createCopy(
      name: name,
      themeMotion: motion,
    );
    if (!mounted || created == null) return;
    setState(() {
      _active = false;
      _libraryEvent = null;
      _libraryEffect = MotionEffectKind.fade;
      _libraryTier = MotionTier.standard;
    });
  }

  Future<void> _renamePreset() async {
    final preset = widget.store.selectedCustomPreset;
    if (preset == null) return;
    final name = await showPixelTextInputDialog(
      context: context,
      title: '重命名动画预设',
      label: '名称',
      hint: '输入新的预设名称',
      initial: preset.name,
      confirmLabel: '保存',
    );
    if (!mounted || name == null || name.trim().isEmpty) return;
    await widget.store.rename(preset.id, name);
  }

  Future<void> _deletePreset() async {
    final preset = widget.store.selectedCustomPreset;
    if (preset == null) return;
    final confirmed = await showPixelDialog<bool>(
      context: context,
      title: '删除动画预设',
      subtitle: '删除「${preset.name}」？',
      actions: const [
        PixelDialogAction<bool>(label: '取消'),
        PixelDialogAction<bool>(label: '删除', value: true, danger: true),
      ],
    );
    if (!mounted || confirmed != true) return;
    _resetPreview();
    await widget.store.delete(preset.id);
    if (!mounted) return;
    setState(() {
      _active = false;
      _libraryEvent = null;
    });
  }

  void _playThemeEvent(MotionEvent event) {
    final t = context.tokens;
    setState(() => _themeEvent = event);
    _playRecipe(t.motion.recipeFor(event));
  }

  void _toggleLibraryEvent(MotionEvent event) {
    final preset = widget.store.selectedCustomPreset;
    if (preset == null) return;
    if (_libraryEvent == event) {
      _resetPreview();
      setState(() {
        _libraryEvent = null;
        _active = false;
      });
      return;
    }
    final current = preset.recipeFor(event, context.tokens.motion);
    setState(() {
      _libraryEvent = event;
      _libraryEffect = current.effect;
      _libraryTier = current.tier;
    });
    _playRecipe(current);
  }

  Future<void> _selectLibraryEffect(MotionEffectKind effect) async {
    final preset = widget.store.selectedCustomPreset;
    final event = _libraryEvent;
    if (preset == null || event == null) return;
    final base = context.tokens.motion;
    setState(() => _libraryEffect = effect);
    final recipe = await widget.store.updateEvent(
      id: preset.id,
      event: event,
      effect: effect,
      tier: _libraryTier,
      themeMotion: base,
    );
    if (!mounted || recipe == null) return;
    _playRecipe(recipe);
  }

  Future<void> _selectLibraryTier(MotionTier tier) async {
    final preset = widget.store.selectedCustomPreset;
    final event = _libraryEvent;
    if (preset == null || event == null) return;
    final base = context.tokens.motion;
    setState(() => _libraryTier = tier);
    final recipe = await widget.store.updateEvent(
      id: preset.id,
      event: event,
      effect: _libraryEffect,
      tier: tier,
      themeMotion: base,
    );
    if (!mounted || recipe == null) return;
    _playRecipe(recipe);
  }

  Color _presetColor(ThemeTokens t, int colorIndex) {
    if (colorIndex <= 0) return t.colors.accent;
    final base = HSLColor.fromColor(t.colors.accent);
    final hue = (base.hue + colorIndex * 73.0) % 360.0;
    final saturation = base.saturation.clamp(0.35, 0.80).toDouble();
    final lightness = base.lightness.clamp(0.38, 0.62).toDouble();
    return HSLColor.fromAHSL(1, hue, saturation, lightness).toColor();
  }

  Widget _chip({
    required ThemeTokens t,
    required Key key,
    required Color dotColor,
    required String label,
    required bool selected,
    required VoidCallback onTap,
    bool showCheck = true,
    ThemeIcon? leadingIcon,
  }) {
    final radius = t.metrics.radius > 0
        ? t.metrics.borderRadiusScaled(2)
        : BorderRadius.zero;
    return GestureDetector(
      key: key,
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: t.metrics.md,
          vertical: t.metrics.sm,
        ),
        decoration: BoxDecoration(
          color: selected ? t.colors.shade : t.colors.panel,
          borderRadius: radius,
          border: Border.all(
            color: selected ? t.colors.accent : t.colors.frame,
            width: selected ? t.metrics.border : t.metrics.border / 2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leadingIcon != null)
              PixelIcon(
                leadingIcon,
                size: t.metrics.iconSmall,
                color: t.colors.icon,
              )
            else
              Container(
                width: t.metrics.iconSmall,
                height: t.metrics.iconSmall,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
            SizedBox(width: t.metrics.sm),
            Text(
              label,
              style: t.type.body.copyWith(
                color: selected ? t.colors.text : t.colors.label,
              ),
            ),
            if (selected && showCheck) ...[
              SizedBox(width: t.metrics.xs),
              PixelIcon(
                t.icons.check,
                size: t.metrics.iconSmall,
                color: t.colors.accent,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _presetChips(ThemeTokens t) {
    final store = widget.store;
    return Wrap(
      spacing: t.metrics.sm,
      runSpacing: t.metrics.sm,
      children: [
        _chip(
          t: t,
          key: const ValueKey('motion-preset-theme'),
          dotColor: _presetColor(t, 0),
          label: '当前主题',
          selected: store.followsTheme,
          onTap: () => _selectPreset(MotionPresetStore.themePresetId),
        ),
        for (final preset in store.presets)
          _chip(
            t: t,
            key: ValueKey('motion-preset-${preset.id}'),
            dotColor: _presetColor(t, preset.colorIndex),
            label: preset.name,
            selected: store.selectedId == preset.id,
            onTap: () => _selectPreset(preset.id),
          ),
        _chip(
          t: t,
          key: const ValueKey('motion-preset-create'),
          dotColor: t.colors.frame,
          leadingIcon: t.icons.add,
          label: '自定义...',
          selected: false,
          showCheck: false,
          onTap: _createPreset,
        ),
      ],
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

  Widget _themeRow(ThemeTokens t, MotionEvent event) {
    final recipe = t.motion.recipeFor(event);
    return PixelListRow(
      key: ValueKey('motion-preset-row-${event.key}'),
      title: event.label,
      subtitle:
          '${event.key} · ${recipe.effect.label} · ${recipe.tier.label}'
          '${recipe.steps != null ? ' · ${recipe.steps} 帧' : ''}',
      onTap: () => _playThemeEvent(event),
    );
  }

  Widget _libraryRow(ThemeTokens t, MotionEvent event) {
    final expanded = _libraryEvent == event;
    final effects = motionLibraryEffectsFor(event);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PixelListRow(
          key: ValueKey('motion-preset-row-${event.key}'),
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

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final custom = widget.store.selectedCustomPreset;
    final recipe = _currentRecipe(t);
    final reduced = MotionScope.maybeOf(context)?.reduceMotion ?? false;
    final summary = recipe == null ? null : motionRecipeSummary(recipe);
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
                  title: '自定义动画',
                  showBack: true,
                  subtitle: subtitle,
                ),
                SizedBox(height: t.metrics.lg),
                _presetChips(t),
                if (custom != null) ...[
                  SizedBox(height: t.metrics.sm),
                  Row(
                    children: [
                      Expanded(
                        child: PixelButton(label: '重命名', onTap: _renamePreset),
                      ),
                      SizedBox(width: t.metrics.sm),
                      Expanded(
                        child: PixelButton(
                          label: '删除',
                          danger: true,
                          onTap: _deletePreset,
                        ),
                      ),
                    ],
                  ),
                ],
                SizedBox(height: t.metrics.lg),
                buildMotionPreviewStage(
                  t,
                  recipe,
                  animation: _controller,
                  active: _active,
                ),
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
                        index < MotionEvent.values.length;
                        index += 1
                      )
                        PixelListTile(
                          last: index == MotionEvent.values.length - 1,
                          padding: EdgeInsets.symmetric(
                            horizontal: t.metrics.md,
                            vertical: t.metrics.md - 2,
                          ),
                          child: custom == null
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
}
