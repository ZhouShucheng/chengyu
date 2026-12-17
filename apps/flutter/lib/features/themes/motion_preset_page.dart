import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'motion_clip_page.dart';
import 'motion_preset_controller.dart';
import 'motion_preview_shared.dart';
import 'preset_save_prompt.dart';

/// 自定义动画：多套全局动画预设 + 动画库式事件编辑。
///
/// - 第一项「主题默认」只读，动态跟随当前主题动效；
/// - 非编辑状态切换预设立即全局生效，事件列表只读；
/// - 编辑按钮进入草稿编辑：动画库式改档位 / 效果，保存后才落盘，取消 / 退出先确认保存；
/// - 预设胶囊最多两行，超出时最后一项变成「更多」。
class MotionPresetPage extends StatefulWidget {
  const MotionPresetPage({super.key, required this.store});

  final MotionPresetStore store;

  @override
  State<MotionPresetPage> createState() => _MotionPresetPageState();
}

class _MotionPresetPageState extends State<MotionPresetPage>
    with SingleTickerProviderStateMixin {
  final GlobalKey _editActionsKey = GlobalKey();
  late final AnimationController _controller;
  MotionEvent _previewEvent = MotionEvent.pageEnter;
  MotionEvent? _libraryEvent;
  MotionEffectKind _libraryEffect = MotionEffectKind.fade;
  MotionTier _libraryTier = MotionTier.standard;
  MotionPreset? _draft;
  bool _editing = false;
  bool _draftDirty = false;
  bool _confirmingSave = false;
  bool _leaving = false;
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

  MotionPreset? get _editingPreset =>
      _editing ? _draft : widget.store.activePreset;

  MotionRecipe _recipeFor(
    ThemeTokens t,
    MotionPreset? preset,
    MotionEvent event,
  ) => preset == null
      ? t.motion.recipeFor(event)
      : preset.recipeFor(event, t.motion);

  MotionRecipe? _currentRecipe(ThemeTokens t) {
    final preset = _editingPreset;
    final event = _editing ? (_libraryEvent ?? _previewEvent) : _previewEvent;
    return _recipeFor(t, preset, event);
  }

  bool get _hasUnsavedDraft => _editing && _draft != null && _draftDirty;

  bool get _isNewDraft {
    final draft = _draft;
    return _editing &&
        draft != null &&
        widget.store.presetById(draft.id) == null;
  }

  Future<bool> _confirmDiscardDraft() async {
    if (!_editing || !_draftDirty) return true;
    final discard = await showPixelDialog<bool>(
      context: context,
      title: '放弃未保存的修改？',
      subtitle: '切换后当前草稿的修改会丢失。',
      actions: const [
        PixelDialogAction<bool>(label: '继续编辑'),
        PixelDialogAction<bool>(label: '放弃', value: true, danger: true),
      ],
    );
    return mounted && discard == true;
  }

  Future<void> _switchEditingPreset(MotionPreset target) async {
    if (!_editing || _draft?.id == target.id) return;
    if (!await _confirmDiscardDraft()) return;
    if (!mounted) return;
    _resetPreview();
    setState(() {
      _draft = target;
      _draftDirty = false;
      _active = false;
      _libraryEvent = null;
    });
    await widget.store.select(target.id);
  }

  Future<void> _selectPreset(String id) async {
    if (id == MotionPresetStore.themePresetId) {
      if (_editing) return;
    } else if (_editing) {
      if (widget.store.isBuiltInPreset(id)) return;
      final target = widget.store.presetById(id);
      if (target != null) await _switchEditingPreset(target);
      return;
    }
    if (widget.store.selectedId == id) return;
    _resetPreview();
    setState(() {
      _active = false;
      _libraryEvent = null;
    });
    await widget.store.select(id);
  }

  Future<void> _openMotionClips() async {
    if (!_editing) {
      final selected = widget.store.selectedCustomPreset;
      if (selected != null) {
        _startEditing();
      }
    }
    final editing = _editing && _draft != null;
    final base = context.tokens.motion;
    final sourcePreset = editing ? _draft : widget.store.activePreset;
    final initial = editing
        ? MotionClipConfig(
            clips: _draft!.clips,
            assignments: _draft!.assignments,
            bindings: _draft!.bindings,
          )
        : MotionClipConfig(
            clips: sourcePreset?.clips ?? base.clips,
            assignments: sourcePreset?.assignments ?? base.assignments,
            bindings: sourcePreset?.bindings ?? base.bindings,
          );
    _resetPreview();
    setState(() => _active = false);
    await Navigator.of(context).push<void>(
      pixelRoute<void>(
        context,
        (_) => MotionClipPage(
          initialConfig: initial,
          sourcePreset: sourcePreset,
          editable: editing,
          onChanged: (next) {
            if (!mounted || !editing || _draft == null) return;
            setState(() {
              _draft = _draft!.copyWith(
                clips: next.clips,
                assignments: next.assignments,
                bindings: next.bindings,
              );
              _draftDirty = true;
            });
          },
        ),
      ),
    );
  }

  Future<void> _createPreset() async {
    final name = await showPixelTextInputDialog(
      context: context,
      title: '新建动画预设',
      subtitle: '复制当前预设的全部事件动画效果',
      label: '名称',
      hint: '输入预设名称',
      initial: widget.store.nextDefaultName(),
      confirmLabel: '创建',
      validator: widget.store.nameError,
    );
    if (!mounted || name == null) return;
    if (!await _confirmDiscardDraft()) return;
    if (!mounted) return;
    final motion = context.tokens.motion;
    final draft = widget.store.newDraft(name: name, themeMotion: motion);
    _resetPreview();
    setState(() {
      _editing = true;
      _draft = draft;
      _draftDirty = true;
      _active = false;
      _libraryEvent = null;
      _previewEvent = MotionEvent.pageEnter;
      _libraryEffect = MotionEffectKind.fade;
      _libraryTier = MotionTier.standard;
    });
  }

  void _startEditing() {
    final preset = widget.store.selectedCustomPreset;
    if (preset == null || _editing) return;
    _resetPreview();
    setState(() {
      _editing = true;
      _draft = preset;
      _draftDirty = false;
      _active = false;
      _libraryEvent = null;
    });
  }

  void _discardEditing() {
    _resetPreview();
    setState(() {
      _editing = false;
      _draft = null;
      _draftDirty = false;
      _active = false;
      _libraryEvent = null;
    });
  }

  Future<void> _cancelEditing() async {
    if (!_editing) return;
    if (!_hasUnsavedDraft) {
      _discardEditing();
      return;
    }
    if (!await _confirmSaveBeforeLeave()) return;
    if (!mounted || !_editing) return;
    _discardEditing();
  }

  Future<bool> _confirmSaveBeforeLeave() async {
    if (!_hasUnsavedDraft) return true;
    if (_confirmingSave) return false;
    _confirmingSave = true;
    final choice = await showPresetSavePrompt(context, isNew: _isNewDraft);
    _confirmingSave = false;
    if (!mounted) return false;
    return switch (choice) {
      PresetSaveChoice.stay => false,
      PresetSaveChoice.discard => () {
        _discardEditing();
        return true;
      }(),
      PresetSaveChoice.save => await _saveEditing(),
    };
  }

  Future<void> _handleLeaveRequested() async {
    if (_leaving || !mounted) return;
    if (!Navigator.of(context).canPop()) return;
    final proceed = await _confirmSaveBeforeLeave();
    if (!proceed || !mounted) return;
    if (_editing) _discardEditing();
    if (!mounted) return;
    _leaving = true;
    Navigator.of(context).pop();
  }

  Future<bool> _saveEditing() async {
    final draft = _draft;
    if (!_editing || draft == null) return false;
    _resetPreview();
    final saved = await widget.store.savePreset(draft);
    if (!mounted) return false;
    if (!saved) {
      showPixelToast(
        context,
        widget.store.nameError(draft.name, exceptId: draft.id) ?? '保存失败',
        anchorKey: _editActionsKey,
      );
      return false;
    }
    setState(() {
      _editing = false;
      _draft = null;
      _draftDirty = false;
      _active = false;
      _libraryEvent = null;
    });
    return true;
  }

  Future<void> _renamePreset() async {
    final draft = _draft;
    if (!_editing || draft == null) return;
    final name = await showPixelTextInputDialog(
      context: context,
      title: '重命名动画预设',
      label: '名称',
      hint: '输入新的预设名称',
      initial: draft.name,
      confirmLabel: '确定',
      validator: (value) => widget.store.nameError(value, exceptId: draft.id),
    );
    if (!mounted || name == null) return;
    setState(() {
      _draft = draft.copyWith(name: name.trim());
      _draftDirty = true;
    });
  }

  Future<void> _deletePreset() async {
    final draft = _draft;
    if (!_editing || draft == null) return;
    final confirmed = await showPixelDialog<bool>(
      context: context,
      title: '删除动画预设',
      subtitle: '删除「${draft.name}」？',
      actions: const [
        PixelDialogAction<bool>(label: '取消'),
        PixelDialogAction<bool>(label: '删除', value: true, danger: true),
      ],
    );
    if (!mounted || confirmed != true) return;
    _resetPreview();
    final persisted = widget.store.presetById(draft.id) != null;
    if (persisted) await widget.store.delete(draft.id);
    if (!mounted) return;
    setState(() {
      _editing = false;
      _draft = null;
      _draftDirty = false;
      _active = false;
      _libraryEvent = null;
    });
  }

  void _playPreviewEvent(MotionPreset? preset, MotionEvent event) {
    final t = context.tokens;
    setState(() => _previewEvent = event);
    _playRecipe(_recipeFor(t, preset, event));
  }

  void _toggleLibraryEvent(MotionEvent event) {
    final draft = _draft;
    if (!_editing || draft == null) return;
    if (_libraryEvent == event) {
      _resetPreview();
      setState(() {
        _libraryEvent = null;
        _active = false;
      });
      return;
    }
    final current = draft.recipeFor(event, context.tokens.motion);
    setState(() {
      _libraryEvent = event;
      _previewEvent = event;
      _libraryEffect = current.effect;
      _libraryTier = current.tier;
    });
    _playRecipe(current);
  }

  void _updateDraftEvent({
    required MotionEvent event,
    required MotionEffectKind effect,
    required MotionTier tier,
  }) {
    final draft = _draft;
    if (!_editing || draft == null) return;
    if (effect == MotionEffectKind.none) {
      if (!event.allowsNone) return;
    } else if (!event.allowedEffects.contains(effect)) {
      return;
    }
    final base = context.tokens.motion;
    final current = draft.recipeFor(event, base);
    final raw = editedMotionEventRaw(
      event,
      current: current,
      effect: effect,
      tier: tier,
    );
    final next = draft.copyWith(
      events: Map.unmodifiable({...draft.events, event.key: raw}),
    );
    final recipe = next.recipeFor(event, base);
    setState(() {
      _draft = next;
      _draftDirty = true;
    });
    _playRecipe(recipe);
  }

  void _selectLibraryEffect(MotionEffectKind effect) {
    final event = _libraryEvent;
    if (event == null) return;
    setState(() => _libraryEffect = effect);
    _updateDraftEvent(event: event, effect: effect, tier: _libraryTier);
  }

  void _selectLibraryTier(MotionTier tier) {
    final event = _libraryEvent;
    if (event == null) return;
    setState(() => _libraryTier = tier);
    _updateDraftEvent(event: event, effect: _libraryEffect, tier: tier);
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
    required String label,
    required bool selected,
    required VoidCallback? onTap,
    Color? dotColor,
    bool showCheck = true,
    ThemeIcon? leadingIcon,
  }) {
    final radius = t.metrics.radius > 0
        ? t.metrics.borderRadiusScaled(2)
        : BorderRadius.zero;
    final chip = Container(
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
                color: dotColor ?? t.colors.frame,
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
    );
    if (onTap == null) {
      return Opacity(
        opacity: t.metrics.disabledOpacity,
        child: GestureDetector(
          key: key,
          behavior: HitTestBehavior.opaque,
          child: chip,
        ),
      );
    }
    return GestureDetector(
      key: key,
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: chip,
    );
  }

  List<MotionPreset> _visibleCustomPresets(MotionPreset? selected) {
    final all = [...widget.store.presets];
    final draft = _editing ? _draft : null;
    if (draft != null) {
      final index = all.indexWhere((preset) => preset.id == draft.id);
      if (index >= 0) {
        all[index] = draft;
      } else {
        all.insert(0, draft);
      }
    }
    if (selected == null) return all;
    final selectedIndex = all.indexWhere((preset) => preset.id == selected.id);
    if (selectedIndex <= 0) return all;
    final picked = all.removeAt(selectedIndex);
    return [picked, ...all];
  }

  double _chipWidth(
    ThemeTokens t,
    _PresetItem item,
    String? selectedId,
    TextScaler textScaler,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: item.label, style: t.type.body),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    final check = item.id != null && item.id == selectedId;
    return t.metrics.md * 2 +
        t.metrics.iconSmall +
        t.metrics.sm +
        painter.width +
        t.metrics.border * 2 +
        (check ? t.metrics.xs + t.metrics.iconSmall : 0);
  }

  bool _fitsTwoRows(
    ThemeTokens t,
    List<_PresetItem> items,
    String? selectedId,
    double maxWidth,
    TextScaler textScaler,
  ) {
    var row = 1;
    var x = 0.0;
    for (final item in items) {
      final width = _chipWidth(t, item, selectedId, textScaler);
      if (x > 0 && x + t.metrics.sm + width > maxWidth) {
        row += 1;
        x = width;
      } else {
        x += (x > 0 ? t.metrics.sm : 0) + width;
      }
      if (row > 2) return false;
    }
    return true;
  }

  Widget _presetChips(ThemeTokens t) {
    final selectedCustom = _editing
        ? _draft
        : widget.store.selectedCustomPreset;
    final selectedId = _editing ? _draft?.id : widget.store.selectedId;
    final presets = _visibleCustomPresets(selectedCustom);
    final items = <_PresetItem>[
      const _PresetItem(
        id: MotionPresetStore.themePresetId,
        label: '主题默认',
        colorIndex: 0,
      ),
      for (final preset in widget.store.builtInPresets)
        _PresetItem(
          id: preset.id,
          label: preset.name,
          colorIndex: preset.colorIndex,
        ),
      for (final preset in presets)
        _PresetItem(
          id: preset.id,
          label: preset.name,
          colorIndex: preset.colorIndex,
        ),
      const _PresetItem(
        id: null,
        label: '自定义...',
        colorIndex: 0,
        isCreate: true,
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        // 留一点余量，避免字体缩放 / 字体回退造成的 1–2 像素误差把「更多」
        // 挤到第三行。
        final width = constraints.maxWidth - t.metrics.sm;
        final textScaler = MediaQuery.textScalerOf(context);
        var visible = items;
        var hidden = <_PresetItem>[];
        if (!_fitsTwoRows(t, items, selectedId, width, textScaler)) {
          final more = const _PresetItem(
            id: null,
            label: '更多',
            colorIndex: 0,
            isMore: true,
          );
          var prefix = items.length - 1;
          while (prefix > 1 &&
              !_fitsTwoRows(
                t,
                [...items.take(prefix), more],
                selectedId,
                width,
                textScaler,
              )) {
            prefix -= 1;
          }
          visible = [...items.take(prefix), more];
          hidden = items.sublist(prefix);
        }
        return Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            for (final item in visible)
              if (item.isMore)
                _chip(
                  t: t,
                  key: const ValueKey('motion-preset-more'),
                  label: '更多',
                  selected: false,
                  showCheck: false,
                  leadingIcon: t.icons.moreHorizontal,
                  onTap: () => _showMore(hidden),
                )
              else if (item.isCreate)
                _chip(
                  t: t,
                  key: const ValueKey('motion-preset-create'),
                  label: '自定义...',
                  selected: false,
                  showCheck: false,
                  leadingIcon: t.icons.add,
                  onTap: _createPreset,
                )
              else
                _chip(
                  t: t,
                  key: ValueKey('motion-preset-${item.id}'),
                  label: item.label,
                  dotColor: _presetColor(t, item.colorIndex),
                  selected: item.id == selectedId,
                  onTap:
                      _editing &&
                          (item.id == MotionPresetStore.themePresetId ||
                              widget.store.isBuiltInPreset(item.id!))
                      ? null
                      : () => _selectPreset(item.id!),
                ),
          ],
        );
      },
    );
  }

  Future<void> _showMore(List<_PresetItem> hidden) async {
    final t = context.tokens;
    final createHidden = hidden.any((item) => item.isCreate);
    final presets = hidden
        .where((item) => !item.isCreate && !item.isMore)
        .toList(growable: false);
    final selectedId = _editing ? _draft?.id : widget.store.selectedId;
    final picked = await showPixelDialog<String>(
      context: context,
      title: '更多动画预设',
      body: (dialogContext) => SingleChildScrollView(
        child: Align(
          alignment: Alignment.centerLeft,
          child: Wrap(
            spacing: t.metrics.sm,
            runSpacing: t.metrics.sm,
            children: [
              for (final item in presets)
                _chip(
                  t: t,
                  key: ValueKey('motion-more-preset-${item.id}'),
                  label: item.label,
                  dotColor: _presetColor(t, item.colorIndex),
                  selected: item.id == selectedId,
                  onTap: _editing && widget.store.isBuiltInPreset(item.id!)
                      ? null
                      : () => Navigator.of(dialogContext).pop(item.id),
                ),
              if (createHidden)
                _chip(
                  t: t,
                  key: const ValueKey('motion-more-create'),
                  label: '自定义...',
                  selected: false,
                  showCheck: false,
                  leadingIcon: t.icons.add,
                  onTap: () => Navigator.of(dialogContext).pop('__create__'),
                ),
            ],
          ),
        ),
      ),
      actions: const [PixelDialogAction<String>(label: '取消')],
    );
    if (!mounted || picked == null) return;
    if (picked == '__create__') {
      await _createPreset();
    } else {
      await _selectPreset(picked);
    }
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

  Widget _readOnlyRow(ThemeTokens t, MotionEvent event) {
    final preset = widget.store.activePreset;
    final recipe = _recipeFor(t, preset, event);
    return PixelListRow(
      key: ValueKey('motion-preset-row-${event.key}'),
      title: event.label,
      subtitle:
          '${event.key} · ${recipe.effect.label} · ${recipe.tier.label}'
          '${recipe.steps != null ? ' · ${recipe.steps} 帧' : ''}',
      onTap: () => _playPreviewEvent(preset, event),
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

  Widget _editActions(ThemeTokens t) {
    return Row(
      key: _editActionsKey,
      children: [
        Expanded(
          child: PixelButton(label: '重命名', onTap: _renamePreset),
        ),
        SizedBox(width: t.metrics.xs),
        Expanded(
          child: PixelButton(label: '删除', danger: true, onTap: _deletePreset),
        ),
        SizedBox(width: t.metrics.xs),
        Expanded(
          child: PixelButton(label: '保存', primary: true, onTap: _saveEditing),
        ),
        SizedBox(width: t.metrics.xs),
        Expanded(
          child: PixelButton(label: '取消', onTap: _cancelEditing),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final selectedPreset = widget.store.selectedCustomPreset;
    final recipe = _currentRecipe(t);
    final reduced = MotionScope.maybeOf(context)?.reduceMotion ?? false;
    final summary = recipe == null ? null : motionRecipeSummary(recipe);
    final subtitle = reduced ? '已开启减少动画，预览不播放动效。' : null;
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        unawaited(_handleLeaveRequested());
      },
      child: PixelPage(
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
                    actions: [
                      PixelHeaderAction(
                        icon: t.icons.extension,
                        label: '特殊位置动画',
                        onTap: _openMotionClips,
                      ),
                      if (!_editing)
                        PixelHeaderAction(
                          icon: t.icons.add,
                          label: '自定义动画',
                          onTap: _createPreset,
                        ),
                      if (selectedPreset != null && !_editing)
                        PixelHeaderAction(
                          icon: t.icons.edit,
                          label: '编辑',
                          onTap: _startEditing,
                        ),
                    ],
                  ),
                  SizedBox(height: t.metrics.lg),
                  _presetChips(t),
                  if (_editing) ...[
                    SizedBox(height: t.metrics.sm),
                    _editActions(t),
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
                            child: _editing
                                ? _libraryRow(t, MotionEvent.values[index])
                                : _readOnlyRow(t, MotionEvent.values[index]),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PresetItem {
  const _PresetItem({
    required this.id,
    required this.label,
    required this.colorIndex,
    this.isCreate = false,
    this.isMore = false,
  });

  final String? id;
  final String label;
  final int colorIndex;
  final bool isCreate;
  final bool isMore;
}
