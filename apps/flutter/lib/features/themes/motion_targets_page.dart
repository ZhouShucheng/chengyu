import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'motion_preview_shared.dart';

/// 位置与控件页：管理所有特殊位置的动画选择，白名单继承所属事件。
///
/// 位置只有「跟随默认」或从所属事件白名单里选一个目录成品，不管理程序库。
class MotionTargetsPage extends StatefulWidget {
  const MotionTargetsPage({
    super.key,
    required this.selections,
    this.profile,
    this.editable = false,
    this.onChanged,
  });

  /// 选择表（全局条目 key / 目标 key → 目录成品 id 或 inherit）。
  final Map<String, String> selections;

  /// 只读展示「主题默认」时可直接传入含主题高级程序的完整方案。
  final MotionProfile? profile;

  final bool editable;
  final ValueChanged<Map<String, String>>? onChanged;

  @override
  State<MotionTargetsPage> createState() => _MotionTargetsPageState();
}

class _MotionTargetsPageState extends State<MotionTargetsPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Map<String, String> _selections;
  late MotionProfile _profile;
  MotionTargetEntry _previewEntry = motionTargetEntries.first;
  bool _active = false;
  Timer? _resetTimer;
  final Map<String, GlobalKey> _selectAnchors = {};

  @override
  void initState() {
    super.initState();
    _selections = Map<String, String>.from(widget.selections);
    _profile = widget.profile ?? motionProfileFromSelections(_selections);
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

  List<MotionProgram> _programsFor(MotionTargetEntry entry) => [
    for (final id in motionWhitelistForTarget(entry))
      if (motionCatalogProgram(id) != null) motionCatalogProgram(id)!,
  ];

  void _applySelections(Map<String, String> next) {
    final nextProfile = motionProfileFromSelections(next);
    setState(() {
      _selections = Map.unmodifiable(next);
      _profile = nextProfile;
    });
    widget.onChanged?.call(_selections);
  }

  void _selectTargetProgram(MotionTargetEntry entry, String? programId) {
    if (!mounted || !widget.editable) return;
    if (programId == null && !entry.canInherit) return;
    final next = Map<String, String>.from(_selections);
    if (programId == null) {
      next[entry.key] = motionInheritSelection;
    } else {
      next[entry.key] = programId;
    }
    _applySelections(next);
    final motion = _resolveFor(entry);
    if (motion != null) _playMotion(motion, entry);
  }

  void _playMotion(ResolvedMotion motion, MotionTargetEntry entry) {
    _resetTimer?.cancel();
    final duration = resolvedMotionDuration(context, motion);
    if (!motion.hasLayerMotion || duration == Duration.zero) {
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
        onSelected: (programId) => _selectTargetProgram(entry, programId),
      ),
    );
  }

  String _targetCurrentLabel(MotionTargetEntry entry) {
    final direct = _explicitBinding(entry);
    final resolved = _resolveFor(entry);
    if (resolved == null) return '当前：未绑定';
    if (direct != null) {
      final program = _profile.programs[direct.programId];
      return '当前：${program?.name ?? direct.programId}';
    }
    return '当前：跟随默认（${resolved.program.name}）';
  }

  Widget _targetRow(ThemeTokens t, MotionTargetEntry entry, bool last) {
    final resolved = _resolveFor(entry);
    return PixelListTile(
      last: last,
      padding: EdgeInsets.symmetric(
        horizontal: t.metrics.md,
        vertical: t.metrics.md - 2,
      ),
      child: PixelListRow(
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final reduced = MotionScope.maybeOf(context)?.reduceMotion ?? false;
    final previewMotion = _resolveFor(_previewEntry);
    final summary = previewMotion == null
        ? null
        : '${_previewEntry.key} · ${previewMotion.program.name}';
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
    required this.onSelected,
  });

  final MotionTargetEntry entry;
  final List<MotionProgram> programs;
  final String? initialProgramId;
  final ValueChanged<String?> onSelected;

  @override
  State<_ProgramPicker> createState() => _ProgramPickerState();
}

class _ProgramPickerState extends State<_ProgramPicker> {
  late String? _selectedId;

  @override
  void initState() {
    super.initState();
    _selectedId = widget.initialProgramId;
  }

  void _select(String? programId) {
    setState(() => _selectedId = programId);
    widget.onSelected(programId);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final entry = widget.entry;
    return PixelPanel(
      key: ValueKey('motion-target-popover-${entry.key}'),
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
                  if (entry.canInherit)
                    PixelButton(
                      key: ValueKey('motion-target-none-${entry.key}'),
                      label: '跟随默认',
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
