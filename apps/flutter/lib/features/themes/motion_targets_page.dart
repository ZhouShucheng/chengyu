import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'motion_preview_shared.dart';
import 'motion_program_editor_page.dart';

/// 位置与控件页：管理所有作用域（具名位置 / 控件类型 / 单个实例）的绑定，
/// 以及可复用的自定义动画程序库。
class MotionTargetsPage extends StatefulWidget {
  const MotionTargetsPage({
    super.key,
    required this.initialProfile,
    this.editable = false,
    this.onChanged,
  });

  final MotionProfile initialProfile;
  final bool editable;
  final ValueChanged<MotionProfile>? onChanged;

  @override
  State<MotionTargetsPage> createState() => _MotionTargetsPageState();
}

class _MotionTargetsPageState extends State<MotionTargetsPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late MotionProfile _profile;
  MotionTargetEntry _previewEntry = motionTargetEntries.first;
  bool _active = false;
  Timer? _resetTimer;
  final Map<String, GlobalKey> _selectAnchors = {};

  @override
  void initState() {
    super.initState();
    _profile = widget.initialProfile;
    _controller = AnimationController(vsync: this, duration: Duration.zero);
  }

  @override
  void dispose() {
    _resetTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  AppMotion get _base => context.tokens.motion;

  GlobalKey _selectAnchorFor(String key) =>
      _selectAnchors.putIfAbsent(key, GlobalKey.new);

  ResolvedMotion? _resolveFor(MotionTargetEntry entry) =>
      resolveMotionFromProfile(
        profile: _profile,
        base: _base,
        trigger: entry.trigger,
        target: entry.target,
        match: entry.match,
      ) ??
      resolveMotionFromProfile(
        profile: builtinMotionProfile,
        base: _base,
        trigger: entry.trigger,
        target: entry.target,
        match: entry.match,
      );

  MotionBinding? _explicitBinding(MotionTargetEntry entry) {
    final key = bindingKey(
      trigger: entry.trigger,
      scope: entry.scope,
      match: entry.match,
    );
    return _profile.bindings[key] ??
        _profile.bindings[bindingKey(
          trigger: entry.trigger,
          scope: entry.scope,
        )];
  }

  bool _isCustomProgram(String id) => id.startsWith('custom-');

  List<MotionProgram> _programsFor(MotionTargetEntry entry) {
    final list = _profile.programs.values
        .where(
          (program) =>
              motionProgramCompatibleWithTrigger(program, entry.trigger),
        )
        .toList();
    list.sort((a, b) {
      final builtinA = isBuiltinMotionProgram(a.id) ? 0 : 1;
      final builtinB = isBuiltinMotionProgram(b.id) ? 0 : 1;
      if (builtinA != builtinB) return builtinA - builtinB;
      return a.name.compareTo(b.name);
    });
    return list;
  }

  void _updateProfile(MotionProfile next) {
    setState(() => _profile = next);
    widget.onChanged?.call(next);
  }

  void _setBinding(
    MotionTargetEntry entry,
    String? programId, {
    MotionBindingMode mode = MotionBindingMode.replace,
  }) {
    final key = bindingKey(
      trigger: entry.trigger,
      scope: entry.scope,
      match: entry.match,
    );
    if (programId == null) {
      _updateProfile(_profile.withoutBinding(key));
    } else {
      final binding = MotionBinding(
        trigger: entry.trigger,
        scope: entry.scope,
        match: entry.match,
        programId: programId,
        mode: mode,
      );
      _updateProfile(_profile.withBinding(binding));
    }
  }

  String _nextProgramId() {
    var index = 1;
    while (_profile.programs.containsKey('custom-$index')) {
      index += 1;
    }
    return 'custom-$index';
  }

  String _nextProgramName() {
    final used = {
      for (final program in [..._profile.programs.values])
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

  String? _nameError(String name, {String? exceptId}) {
    final normalized = name.trim().toLowerCase();
    if (normalized.isEmpty) return '名称不能为空';
    for (final program in builtinMotionProfile.programs.values) {
      if (program.name.trim().toLowerCase() == normalized) {
        return '「${program.name}」是内置动画名称';
      }
    }
    for (final program in _profile.programs.values) {
      if (program.id == exceptId) continue;
      if (program.name.trim().toLowerCase() == normalized) return '已有同名动画';
    }
    return null;
  }

  void _playMotion(ResolvedMotion motion, MotionTargetEntry entry) {
    _resetTimer?.cancel();
    final duration = resolvedMotionDuration(context, motion);
    if (motion.isNone || duration == Duration.zero) {
      _controller
        ..stop()
        ..value = 0;
      setState(() {
        _previewEntry = entry;
        _active = false;
      });
      return;
    }
    setState(() {
      _previewEntry = entry;
      _active = true;
    });
    _controller
      ..stop()
      ..duration = duration
      ..value = 0;
    _controller.forward().whenComplete(() {
      if (!mounted) return;
      _resetTimer = Timer(context.tokens.motion.slow, () {
        if (!mounted) return;
        setState(() => _active = false);
        _controller.value = 0;
      });
    });
  }

  List<MotionEffectKind> _allowedFor(
    MotionTargetEntry entry,
    MotionProgram initial,
  ) {
    final allowed = motionTemplatesForTrigger(entry.trigger).toList()
      ..remove(MotionEffectKind.none);
    for (final layer in initial.layers) {
      if (!allowed.contains(layer.effect)) allowed.add(layer.effect);
    }
    return allowed;
  }

  int _fallbackDuration(MotionTargetEntry entry) =>
      entry.trigger.usesFastFor(entry.match)
      ? _base.fast.inMilliseconds
      : _base.base.inMilliseconds;

  Future<void> _openEditor(
    MotionProgram initial, {
    required MotionTargetEntry entry,
    required String title,
    bool assign = false,
  }) async {
    final allowMenuMorph =
        entry.scope.level == MotionScopeLevel.anchor &&
            entry.scope.id == MotionAnchorIds.drawer ||
        initial.menuMorph != null;
    final result = await Navigator.of(context).push<MotionProgram>(
      pixelRoute<MotionProgram>(
        context,
        (_) => MotionProgramEditorPage(
          initial: initial,
          title: title,
          allowedEffects: _allowedFor(entry, initial),
          trigger: entry.trigger,
          match: entry.match,
          fallbackDurationMs: _fallbackDuration(entry),
          allowMenuMorph: allowMenuMorph,
          nameValidator: (name) => _nameError(name, exceptId: initial.id),
        ),
      ),
    );
    if (!mounted || result == null) return;
    var next = _profile.withProgram(result);
    if (assign) {
      final binding = MotionBinding(
        trigger: entry.trigger,
        scope: entry.scope,
        match: entry.match,
        programId: result.id,
      );
      next = next.withBinding(binding);
    }
    _updateProfile(next);
    final motion = resolveMotionFromProfile(
      profile: next,
      base: _base,
      trigger: entry.trigger,
      target: entry.target,
      match: entry.match,
    );
    if (motion != null) _playMotion(motion, entry);
  }

  Future<void> _copyForTarget(MotionTargetEntry entry) async {
    final resolved = _resolveFor(entry);
    final base = _base;
    final source = resolved?.program;
    final initial = source == null
        ? MotionProgram(
            id: _nextProgramId(),
            name: _nextProgramName(),
            layers: [MotionLayer(effect: entry.trigger.defaultEffect)],
            durationMs: _fallbackDuration(entry),
            curveKey: motionCurveKey(base.standard),
          )
        : source.copyWith(
            id: _nextProgramId(),
            name: _nextProgramName(),
            durationMs: resolved!.baseDuration.inMilliseconds,
            curveKey: source.curveKey ?? motionCurveKey(resolved.curve),
          );
    await _openEditor(
      await _ensureUniqueName(initial),
      entry: entry,
      title: '新建成品',
      assign: true,
    );
  }

  Future<MotionProgram> _ensureUniqueName(MotionProgram program) async {
    var name = program.name;
    if (_nameError(name, exceptId: program.id) != null) {
      name = _nextProgramName();
    }
    return program.copyWith(name: name);
  }

  Future<void> _copyProgram(MotionProgram source) async {
    final entry = motionTargetEntries.firstWhere(
      (item) => motionProgramCompatibleWithTrigger(source, item.trigger),
      orElse: () => motionTargetEntries.first,
    );
    final copy = source.copyWith(
      id: _nextProgramId(),
      name: _nextProgramName(),
    );
    await _openEditor(
      await _ensureUniqueName(copy),
      entry: entry,
      title: '复制动画',
    );
  }

  Future<void> _editProgram(
    MotionProgram program,
    MotionTargetEntry entry,
  ) async {
    await _openEditor(program, entry: entry, title: '编辑动画');
  }

  Future<void> _deleteProgram(MotionProgram program) async {
    final confirmed = await showPixelDialog<bool>(
      context: context,
      title: '删除动画',
      subtitle: '删除「${program.name}」？使用它的位置会回落到默认动画。',
      actions: const [
        PixelDialogAction<bool>(label: '取消'),
        PixelDialogAction<bool>(label: '删除', value: true, danger: true),
      ],
    );
    if (!mounted || confirmed != true) return;
    final next = _profile.withoutProgram(program.id);
    _updateProfile(next);
    final resolved = _resolveFor(_previewEntry);
    if (resolved != null) _playMotion(resolved, _previewEntry);
  }

  void _selectTargetProgram(
    MotionTargetEntry entry,
    String? programId,
    MotionBindingMode mode,
  ) {
    if (!mounted) return;
    _setBinding(entry, programId, mode: mode);
    final motion = _resolveFor(entry);
    if (motion != null) _playMotion(motion, entry);
  }

  Future<void> _pickTargetProgram(MotionTargetEntry entry) async {
    if (!widget.editable) return;
    final direct = _explicitBinding(entry);
    await showPixelPopover<void>(
      context: context,
      anchorKey: _selectAnchorFor(entry.key),
      barrierLabel: entry.label,
      builder: (_) => _ProgramPicker(
        entry: entry,
        programs: _programsFor(entry),
        initialProgramId: direct?.programId,
        initialMode: direct?.mode ?? MotionBindingMode.replace,
        canReset: direct != null,
        onSelected: (programId, mode) =>
            _selectTargetProgram(entry, programId, mode),
      ),
    );
  }

  String _targetCurrentLabel(MotionTargetEntry entry) {
    final direct = _explicitBinding(entry);
    final resolved = _resolveFor(entry);
    if (resolved == null) return '当前：未绑定';
    if (direct != null) {
      final program = _profile.programs[direct.programId];
      final prefix = direct.mode == MotionBindingMode.add ? '当前（叠加）：' : '当前：';
      return '$prefix${program?.name ?? direct.programId}';
    }
    return '当前：跟随默认（${resolved.program.name}）';
  }

  Widget _targetRow(ThemeTokens t, MotionTargetEntry entry, bool last) {
    final direct = _explicitBinding(entry);
    final directProgram = direct == null
        ? null
        : _profile.programs[direct.programId];
    final resolved = _resolveFor(entry);
    final directIsCustom =
        directProgram != null && _isCustomProgram(directProgram.id);
    return PixelListTile(
      last: last,
      padding: EdgeInsets.symmetric(
        horizontal: t.metrics.md,
        vertical: t.metrics.md - 2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PixelListRow(
            key: ValueKey('motion-target-row-${entry.key}'),
            title: entry.label,
            subtitle: '${entry.roleLabel} · ${_targetCurrentLabel(entry)}',
            onTap: resolved == null ? null : () => _playMotion(resolved, entry),
            trailing: widget.editable
                ? KeyedSubtree(
                    key: _selectAnchorFor(entry.key),
                    child: PixelButton(
                      key: ValueKey('motion-target-select-${entry.key}'),
                      label: '选择',
                      onTap: () => _pickTargetProgram(entry),
                    ),
                  )
                : null,
          ),
          if (widget.editable) ...[
            SizedBox(height: t.metrics.xs),
            Wrap(
              spacing: t.metrics.sm,
              runSpacing: t.metrics.sm,
              children: [
                if (directIsCustom) ...[
                  PixelButton(
                    key: ValueKey('motion-target-edit-${entry.key}'),
                    label: '编辑当前',
                    onTap: () => _editProgram(directProgram, entry),
                  ),
                  PixelButton(
                    key: ValueKey('motion-target-delete-${entry.key}'),
                    label: '删除当前',
                    danger: true,
                    onTap: () => _deleteProgram(directProgram),
                  ),
                ],
                PixelButton(
                  key: ValueKey('motion-target-new-${entry.key}'),
                  label: '新建成品',
                  onTap: () => _copyForTarget(entry),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _programRow(ThemeTokens t, MotionProgram program, bool last) {
    final resolved = resolvedMotionFrom(
      program: program,
      trigger: MotionTriggerKind.routeEnter,
      fast: _base.fast,
      base: _base.base,
      standard: _base.standard,
    );
    return PixelListTile(
      last: last,
      padding: EdgeInsets.symmetric(
        horizontal: t.metrics.md,
        vertical: t.metrics.md - 2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PixelListRow(
            key: ValueKey('motion-program-row-${program.id}'),
            title: program.name,
            subtitle: motionProgramSummary(
              resolvedMotionFrom(
                program: program,
                trigger: _compatibleTriggerFor(program),
                fast: _base.fast,
                base: _base.base,
                standard: _base.standard,
              ),
              name: null,
            ),
            onTap: () {
              final entry = _previewEntry;
              _playMotion(_resolveFor(entry) ?? resolved, entry);
            },
          ),
          if (widget.editable) ...[
            SizedBox(height: t.metrics.xs),
            Wrap(
              spacing: t.metrics.sm,
              runSpacing: t.metrics.sm,
              children: [
                PixelButton(
                  key: ValueKey('motion-program-row-edit-${program.id}'),
                  label: '编辑',
                  onTap: () => _editProgram(
                    program,
                    motionTargetEntries.firstWhere(
                      (item) => motionProgramCompatibleWithTrigger(
                        program,
                        item.trigger,
                      ),
                      orElse: () => motionTargetEntries.first,
                    ),
                  ),
                ),
                PixelButton(
                  key: ValueKey('motion-program-row-copy-${program.id}'),
                  label: '复制',
                  onTap: () => _copyProgram(program),
                ),
                PixelButton(
                  key: ValueKey('motion-program-row-delete-${program.id}'),
                  label: '删除',
                  danger: true,
                  onTap: () => _deleteProgram(program),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  MotionTriggerKind _compatibleTriggerFor(MotionProgram program) {
    for (final entry in motionTargetEntries) {
      if (motionProgramCompatibleWithTrigger(program, entry.trigger)) {
        return entry.trigger;
      }
    }
    return MotionTriggerKind.routeEnter;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final reduced = MotionScope.maybeOf(context)?.reduceMotion ?? false;
    final previewMotion = _resolveFor(_previewEntry);
    final summary = previewMotion == null
        ? null
        : motionProgramSummary(previewMotion, name: previewMotion.program.name);
    final customPrograms = _profile.programs.values
        .where((program) => _isCustomProgram(program.id))
        .toList(growable: false);
    return PixelPage(
      child: Column(
        children: [
          Padding(
            padding: t.metrics.pagePadding.copyWith(bottom: 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PixelPageHeader(
                  title: '位置与控件',
                  showBack: true,
                  subtitle: reduced
                      ? '已开启减少动画，预览不播放动效。'
                      : widget.editable
                      ? null
                      : '当前预设只读，选择自定义预设并进入编辑后可调整。',
                ),
                SizedBox(height: t.metrics.lg),
                buildMotionPreviewStage(
                  t,
                  previewMotion,
                  animation: _controller,
                  active: _active,
                  targetEntry: _previewEntry,
                ),
                if (summary != null) ...[
                  SizedBox(height: t.metrics.sm),
                  Text(summary, style: t.type.caption),
                ],
                SizedBox(height: t.metrics.md),
              ],
            ),
          ),
          Expanded(
            child: PixelPageList(
              padding: t.metrics.pagePadding.copyWith(top: t.metrics.sm),
              children: [
                Text('目标位置', style: t.type.label),
                SizedBox(height: t.metrics.xs),
                PixelPanel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (
                        var index = 0;
                        index < motionTargetEntries.length;
                        index += 1
                      )
                        _targetRow(
                          t,
                          motionTargetEntries[index],
                          index == motionTargetEntries.length - 1,
                        ),
                    ],
                  ),
                ),
                SizedBox(height: t.metrics.lg),
                Text('我的动画', style: t.type.label),
                SizedBox(height: t.metrics.xs),
                if (customPrograms.isEmpty)
                  PixelPanel(
                    child: Text(
                      widget.editable
                          ? '还没有自定义动画，可以在目标位置点「新建成品」复制并调整。'
                          : '还没有自定义动画。',
                      style: t.type.caption,
                    ),
                  )
                else
                  PixelPanel(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (
                          var index = 0;
                          index < customPrograms.length;
                          index += 1
                        )
                          _programRow(
                            t,
                            customPrograms[index],
                            index == customPrograms.length - 1,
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

class _ProgramPicker extends StatefulWidget {
  const _ProgramPicker({
    required this.entry,
    required this.programs,
    required this.initialProgramId,
    required this.initialMode,
    required this.canReset,
    required this.onSelected,
  });

  final MotionTargetEntry entry;
  final List<MotionProgram> programs;
  final String? initialProgramId;
  final MotionBindingMode initialMode;
  final bool canReset;
  final void Function(String? programId, MotionBindingMode mode) onSelected;

  @override
  State<_ProgramPicker> createState() => _ProgramPickerState();
}

class _ProgramPickerState extends State<_ProgramPicker> {
  late String? _selectedId;
  late MotionBindingMode _mode;

  @override
  void initState() {
    super.initState();
    _selectedId = widget.initialProgramId;
    _mode = widget.initialMode;
  }

  void _select(String? programId) {
    setState(() => _selectedId = programId);
    widget.onSelected(programId, _mode);
  }

  void _setMode(MotionBindingMode mode) {
    if (_mode == mode) return;
    setState(() => _mode = mode);
    if (_selectedId != null) widget.onSelected(_selectedId, mode);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final entry = widget.entry;
    final localScoped = entry.scope.level.rank > 0;
    return PixelPanel(
      key: ValueKey('motion-target-popover-${entry.key}'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(entry.label, style: t.type.label),
          if (localScoped) ...[
            SizedBox(height: t.metrics.sm),
            Text('绑定方式', style: t.type.caption),
            SizedBox(height: t.metrics.xs),
            Row(
              children: [
                Expanded(
                  child: PixelButton(
                    key: ValueKey('motion-target-mode-replace-${entry.key}'),
                    label: MotionBindingMode.replace.label,
                    primary: _mode == MotionBindingMode.replace,
                    expanded: true,
                    onTap: () => _setMode(MotionBindingMode.replace),
                  ),
                ),
                SizedBox(width: t.metrics.xs),
                Expanded(
                  child: PixelButton(
                    key: ValueKey('motion-target-mode-add-${entry.key}'),
                    label: MotionBindingMode.add.label,
                    primary: _mode == MotionBindingMode.add,
                    expanded: true,
                    onTap: () => _setMode(MotionBindingMode.add),
                  ),
                ),
              ],
            ),
          ],
          SizedBox(height: t.metrics.xs),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (entry.canInherit || widget.canReset)
                    PixelButton(
                      key: ValueKey('motion-target-none-${entry.key}'),
                      label: entry.canInherit ? '跟随默认' : '恢复默认',
                      primary: _selectedId == null,
                      expanded: true,
                      onTap: () => _select(null),
                    ),
                  for (final program in widget.programs) ...[
                    SizedBox(height: t.metrics.xs),
                    PixelButton(
                      key: ValueKey('motion-target-${entry.key}-${program.id}'),
                      label: program.name,
                      primary: _selectedId == program.id,
                      expanded: true,
                      onTap: () => _select(program.id),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
