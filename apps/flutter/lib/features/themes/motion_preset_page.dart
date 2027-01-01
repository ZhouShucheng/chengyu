import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'motion_preset_controller.dart';
import 'motion_preview_shared.dart';
import 'motion_program_editor_page.dart';
import 'motion_targets_page.dart';
import 'preset_save_prompt.dart';

/// 自定义动画：多套全局动画方案预设 + 全局触发器绑定编辑。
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
  MotionTriggerEntry _previewEntry = motionGlobalTriggerEntries.first;
  MotionPreset? _draft;
  bool _editing = false;
  bool _draftDirty = false;
  bool _confirmingSave = false;
  bool _leaving = false;
  bool _slow = false;
  bool _active = false;
  Timer? _resetTimer;
  final Map<String, GlobalKey> _selectAnchors = {};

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

  MotionProfile _profileFor(ThemeTokens t) {
    if (_editing && _draft != null) return _draft!.profile;
    return effectiveMotionProfile(t.motion, preset: widget.store.activePreset);
  }

  ResolvedMotion? _resolveEntry(ThemeTokens t, MotionTriggerEntry entry) {
    return resolveMotionFromProfile(
      profile: _profileFor(t),
      base: t.motion,
      trigger: entry.trigger,
      match: entry.match,
    );
  }

  void _playMotion(ResolvedMotion? motion) {
    if (motion == null) return;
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
    setState(() => _active = false);
    await widget.store.select(id);
  }

  Future<void> _openTargets() async {
    if (!_editing && widget.store.selectedCustomPreset != null) {
      _startEditing();
    }
    final editing = _editing && _draft != null;
    final base = context.tokens.motion;
    final profile = editing
        ? _draft!.profile
        : effectiveMotionProfile(base, preset: widget.store.activePreset);
    _resetPreview();
    setState(() => _active = false);
    await Navigator.of(context).push<void>(
      pixelRoute<void>(
        context,
        (_) => MotionTargetsPage(
          initialProfile: profile,
          editable: editing,
          onChanged: (next) {
            if (!mounted || !editing || _draft == null) return;
            setState(() {
              _draft = _draft!.copyWith(profile: next);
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
      subtitle: '复制当前方案的动画程序与绑定',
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
      _previewEntry = motionGlobalTriggerEntries.first;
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
    });
  }

  void _discardEditing() {
    _resetPreview();
    setState(() {
      _editing = false;
      _draft = null;
      _draftDirty = false;
      _active = false;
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
    });
  }

  GlobalKey _selectAnchorFor(String key) =>
      _selectAnchors.putIfAbsent(key, GlobalKey.new);

  List<MotionProgram> _programsFor(MotionTriggerEntry entry) {
    final profile = _profileFor(context.tokens);
    final programs = profile.programs.values
        .where(
          (program) =>
              motionProgramCompatibleWithTrigger(program, entry.trigger),
        )
        .toList();
    programs.sort((a, b) {
      final builtinA = isBuiltinMotionProgram(a.id) ? 0 : 1;
      final builtinB = isBuiltinMotionProgram(b.id) ? 0 : 1;
      if (builtinA != builtinB) return builtinA - builtinB;
      return a.name.compareTo(b.name);
    });
    return programs;
  }

  String? _currentProgramId(MotionTriggerEntry entry) {
    final profile = _profileFor(context.tokens);
    final binding =
        profile.bindings[bindingKey(
          trigger: entry.trigger,
          scope: const MotionTargetScope.global(),
          match: entry.match,
        )] ??
        profile.bindings[bindingKey(
          trigger: entry.trigger,
          scope: const MotionTargetScope.global(),
        )];
    return binding?.programId;
  }

  String _nextProgramId(MotionProfile profile) {
    var index = 1;
    while (profile.programs.containsKey('custom-$index') ||
        builtinMotionProfile.programs.containsKey('custom-$index')) {
      index += 1;
    }
    return 'custom-$index';
  }

  String _nextProgramName(MotionProfile profile) {
    final used = <String>{
      for (final program in profile.programs.values)
        program.name.trim().toLowerCase(),
      for (final program in builtinMotionProfile.programs.values)
        program.name.trim().toLowerCase(),
    };
    var index = 1;
    while (used.contains('自定义动画 $index')) {
      index += 1;
    }
    return '自定义动画 $index';
  }

  String? _programNameError(
    MotionProfile profile,
    String name, {
    String? exceptId,
  }) {
    final normalized = name.trim().toLowerCase();
    if (normalized.isEmpty) return '名称不能为空';
    for (final program in builtinMotionProfile.programs.values) {
      if (program.name.trim().toLowerCase() == normalized) {
        return '「${program.name}」是内置动画名称';
      }
    }
    for (final program in profile.programs.values) {
      if (program.id == exceptId) continue;
      if (program.name.trim().toLowerCase() == normalized) return '已有同名动画';
    }
    return null;
  }

  Future<void> _createProgramForEntry(MotionTriggerEntry entry) async {
    final draft = _draft;
    if (!_editing || draft == null) return;
    final tokens = context.tokens;
    final resolved =
        resolveMotionFromProfile(
          profile: draft.profile,
          base: tokens.motion,
          trigger: entry.trigger,
          match: entry.match,
        ) ??
        resolveMotionFromProfile(
          profile: builtinMotionProfile,
          base: tokens.motion,
          trigger: entry.trigger,
          match: entry.match,
        );
    final current = resolved?.program;
    final allowed = motionTemplatesForTrigger(entry.trigger).toList()
      ..remove(MotionEffectKind.none);
    for (final layer in current?.layers ?? const <MotionLayer>[]) {
      if (layer.effect != MotionEffectKind.none &&
          !allowed.contains(layer.effect)) {
        allowed.add(layer.effect);
      }
    }
    final fallbackDuration = entry.trigger.usesFastFor(entry.match)
        ? tokens.motion.fast.inMilliseconds
        : tokens.motion.base.inMilliseconds;
    final initial = MotionProgram(
      id: _nextProgramId(draft.profile),
      name: _nextProgramName(draft.profile),
      layers: current?.layers ?? const <MotionLayer>[],
      tier: current?.tier ?? MotionTier.standard,
      durationMs: resolved?.baseDuration.inMilliseconds ?? fallbackDuration,
      curveKey:
          current?.curveKey ??
          (resolved != null ? motionCurveKey(resolved.curve) : 'easeOutCubic'),
      steps: current?.steps,
      strength: current?.strength ?? 1,
    );
    final result = await Navigator.of(context).push<MotionProgram>(
      pixelRoute<MotionProgram>(
        context,
        (_) => MotionProgramEditorPage(
          initial: initial,
          title: '新建成品',
          allowedEffects: allowed,
          trigger: entry.trigger,
          match: entry.match,
          fallbackDurationMs: fallbackDuration,
          nameValidator: (name) =>
              _programNameError(draft.profile, name, exceptId: initial.id),
        ),
      ),
    );
    if (!mounted || result == null) return;
    final binding = MotionBinding(
      trigger: entry.trigger,
      scope: const MotionTargetScope.global(),
      match: entry.match,
      programId: result.id,
    );
    final next = draft.copyWith(
      profile: draft.profile.withProgram(result).withBinding(binding),
    );
    setState(() {
      _draft = next;
      _draftDirty = true;
    });
    _playMotion(
      resolveMotionFromProfile(
        profile: next.profile,
        base: context.tokens.motion,
        trigger: entry.trigger,
        match: entry.match,
      ),
    );
  }

  void _setEntryProgram(MotionTriggerEntry entry, String programId) {
    final draft = _draft;
    if (!_editing || draft == null) return;
    final binding = MotionBinding(
      trigger: entry.trigger,
      scope: const MotionTargetScope.global(),
      match: entry.match,
      programId: programId,
    );
    final next = draft.copyWith(profile: draft.profile.withBinding(binding));
    setState(() {
      _draft = next;
      _draftDirty = true;
    });
    _playMotion(
      resolveMotionFromProfile(
        profile: next.profile,
        base: context.tokens.motion,
        trigger: entry.trigger,
        match: entry.match,
      ),
    );
  }

  Future<void> _pickProgram(MotionTriggerEntry entry) async {
    if (!_editing) return;
    final create = await showPixelPopover<bool>(
      context: context,
      anchorKey: _selectAnchorFor(entry.key),
      barrierLabel: entry.label,
      builder: (popoverContext) => _GlobalProgramPicker(
        entry: entry,
        programs: _programsFor(entry),
        initialProgramId: _currentProgramId(entry),
        onSelected: (programId) => _setEntryProgram(entry, programId),
        onCreate: () => Navigator.of(popoverContext).pop(true),
      ),
    );
    if (!mounted || create != true) return;
    await _createProgramForEntry(entry);
  }

  void _playEntry(MotionTriggerEntry entry) {
    setState(() => _previewEntry = entry);
    _playMotion(_resolveEntry(context.tokens, entry));
  }

  Widget _entryRow(ThemeTokens t, MotionTriggerEntry entry, bool last) {
    final profile = _profileFor(t);
    final resolved = resolveMotionFromProfile(
      profile: profile,
      base: t.motion,
      trigger: entry.trigger,
      match: entry.match,
    );
    final overridden =
        !_editing &&
        (() {
          final theme = AppThemeScope.of(context);
          return theme is PaletteTheme &&
              theme.palette.motionProfile.resolve(
                    entry.trigger,
                    match: entry.match,
                  ) !=
                  null;
        })();
    final summary = resolved == null
        ? '未绑定'
        : '${motionProgramLayerSummary(resolved)} · ${resolved.program.name}';
    return PixelListTile(
      last: last,
      padding: EdgeInsets.symmetric(
        horizontal: t.metrics.md,
        vertical: t.metrics.md - 2,
      ),
      child: PixelListRow(
        key: ValueKey('motion-preset-row-${entry.key}'),
        title: entry.label,
        subtitle: '${entry.key} · $summary',
        trailing: _editing
            ? KeyedSubtree(
                key: _selectAnchorFor(entry.key),
                child: PixelButton(
                  key: ValueKey('motion-preset-select-${entry.key}'),
                  label: '选择',
                  onTap: () => _pickProgram(entry),
                ),
              )
            : overridden
            ? PixelChip(label: '主题覆盖')
            : null,
        onTap: () => _playEntry(entry),
      ),
    );
  }

  Widget _presetChips(ThemeTokens t) {
    final items = <(String, String, bool)>[
      (MotionPresetStore.themePresetId, '主题默认', false),
      for (final preset in widget.store.builtInPresets)
        (preset.id, preset.name, false),
      for (final preset in widget.store.presets)
        (preset.id, preset.name, false),
    ];
    return Wrap(
      spacing: t.metrics.xs,
      runSpacing: t.metrics.xs,
      children: [
        for (final item in items)
          PixelButton(
            key: ValueKey('motion-preset-chip-${item.$1}'),
            label: item.$2,
            primary: widget.store.selectedId == item.$1,
            compact: true,
            onTap: () => _selectPreset(item.$1),
          ),
      ],
    );
  }

  Widget _editActions(ThemeTokens t) {
    return Row(
      key: _editActionsKey,
      children: [
        Expanded(
          child: PixelButton(
            key: const ValueKey('motion-preset-rename'),
            label: '重命名',
            onTap: _renamePreset,
          ),
        ),
        SizedBox(width: t.metrics.xs),
        Expanded(
          child: PixelButton(
            key: const ValueKey('motion-preset-delete'),
            label: '删除',
            danger: true,
            onTap: _deletePreset,
          ),
        ),
        SizedBox(width: t.metrics.xs),
        Expanded(
          child: PixelButton(
            key: const ValueKey('motion-preset-save'),
            label: '保存',
            primary: true,
            onTap: _saveEditing,
          ),
        ),
        SizedBox(width: t.metrics.xs),
        Expanded(
          child: PixelButton(
            key: const ValueKey('motion-preset-cancel'),
            label: '取消',
            onTap: _cancelEditing,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final selectedPreset = widget.store.selectedCustomPreset;
    final motion = _resolveEntry(t, _previewEntry);
    final reduced = MotionScope.maybeOf(context)?.reduceMotion ?? false;
    final summary = motion == null
        ? null
        : '${_previewEntry.key} · ${motionProgramSummary(motion)}';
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
                        label: '位置与控件',
                        onTap: _openTargets,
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
                    motion,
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
                  for (final category in MotionTriggerCategory.values) ...[
                    if (motionGlobalTriggerEntries
                        .where((entry) => entry.trigger.category == category)
                        .isNotEmpty) ...[
                      Text(category.label, style: t.type.label),
                      SizedBox(height: t.metrics.xs),
                      PixelPanel(
                        padding: EdgeInsets.zero,
                        child: Builder(
                          builder: (context) {
                            final entries = motionGlobalTriggerEntries
                                .where(
                                  (entry) => entry.trigger.category == category,
                                )
                                .toList(growable: false);
                            return Column(
                              children: [
                                for (var i = 0; i < entries.length; i += 1)
                                  _entryRow(
                                    t,
                                    entries[i],
                                    i == entries.length - 1,
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                      SizedBox(height: t.metrics.lg),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlobalProgramPicker extends StatefulWidget {
  const _GlobalProgramPicker({
    required this.entry,
    required this.programs,
    required this.initialProgramId,
    required this.onSelected,
    required this.onCreate,
  });

  final MotionTriggerEntry entry;
  final List<MotionProgram> programs;
  final String? initialProgramId;
  final ValueChanged<String> onSelected;
  final VoidCallback onCreate;

  @override
  State<_GlobalProgramPicker> createState() => _GlobalProgramPickerState();
}

class _GlobalProgramPickerState extends State<_GlobalProgramPicker> {
  late String? _selectedId;

  @override
  void initState() {
    super.initState();
    _selectedId = widget.initialProgramId;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final entry = widget.entry;
    return PixelPanel(
      key: ValueKey('motion-global-popover-${entry.key}'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(entry.label, style: t.type.label),
          SizedBox(height: t.metrics.xs),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final program in widget.programs) ...[
                    SizedBox(height: t.metrics.xs),
                    PixelButton(
                      key: ValueKey('motion-global-${entry.key}-${program.id}'),
                      label: program.name,
                      primary: _selectedId == program.id,
                      expanded: true,
                      onTap: () {
                        setState(() => _selectedId = program.id);
                        widget.onSelected(program.id);
                      },
                    ),
                  ],
                  SizedBox(height: t.metrics.sm),
                  PixelButton(
                    key: ValueKey('motion-global-new-${entry.key}'),
                    label: '新建成品',
                    expanded: true,
                    onTap: widget.onCreate,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
