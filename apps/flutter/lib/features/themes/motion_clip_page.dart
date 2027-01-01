import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'motion_clip_editor_page.dart';
import 'motion_preview_shared.dart';

/// 动画成品配置：自定义成品 + 应用位置选择 + 按钮绑定。
class MotionClipConfig {
  const MotionClipConfig({
    this.clips = const <MotionClip>[],
    this.assignments = const <String, String>{},
    this.bindings = const <String, String>{},
  });

  final List<MotionClip> clips;
  final Map<String, String> assignments;
  final Map<String, String> bindings;

  MotionClipConfig copyWith({
    List<MotionClip>? clips,
    Map<String, String>? assignments,
    Map<String, String>? bindings,
  }) => MotionClipConfig(
    clips: clips ?? this.clips,
    assignments: assignments ?? this.assignments,
    bindings: bindings ?? this.bindings,
  );
}

/// 动画成品页：统一的「应用位置」列表，每个位置只选择一个完整动画。
///
/// 自定义预设编辑态可复制内置动画调参，也可从白名单效果拼装新的成品；
/// 主题默认 / 通用内置预设只读预览。
class MotionClipPage extends StatefulWidget {
  const MotionClipPage({
    super.key,
    required this.initialConfig,
    required this.sourcePreset,
    this.editable = false,
    this.onChanged,
  });

  final MotionClipConfig initialConfig;
  final MotionPreset? sourcePreset;
  final bool editable;
  final ValueChanged<MotionClipConfig>? onChanged;

  @override
  State<MotionClipPage> createState() => _MotionClipPageState();
}

class _MotionClipPageState extends State<MotionClipPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late MotionClipConfig _config;
  MotionClip? _previewClip;
  bool _active = false;
  Timer? _resetTimer;
  final Map<String, GlobalKey> _selectAnchors = {};

  @override
  void initState() {
    super.initState();
    _config = widget.initialConfig;
    _controller = AnimationController(vsync: this, duration: Duration.zero);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _previewClip ??= _defaultCardOpenClip();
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

  MotionClip? _findClipInConfig(String id) {
    for (final clip in [
      ..._config.clips,
      ..._base.clips,
      ...builtinMotionClips,
    ]) {
      if (clip.id == id) return clip;
    }
    return null;
  }

  List<MotionClip> _clipsForScope(MotionClipScope scope) {
    final result = <MotionClip>[];
    final seen = <String>{};
    final customIds = {for (final clip in _config.clips) clip.id};
    final ordered = <MotionClip>[
      ...builtinMotionClips.where((clip) => clip.scope == scope),
      ..._base.clips.where(
        (clip) => clip.scope == scope && !customIds.contains(clip.id),
      ),
      ..._config.clips.where((clip) => clip.scope == scope),
    ];
    for (final clip in ordered) {
      if (seen.add(clip.id)) result.add(clip);
    }
    return result;
  }

  List<MotionClip> _allClips() {
    final result = <MotionClip>[];
    final seen = <String>{};
    final customIds = {for (final clip in _config.clips) clip.id};
    for (final clip in [
      ..._config.clips,
      ..._base.clips.where((clip) => !customIds.contains(clip.id)),
      ...builtinMotionClips,
    ]) {
      if (seen.add(clip.id)) result.add(clip);
    }
    return result;
  }

  Map<String, String> get _effectiveAssignments => {
    ..._base.assignments,
    ..._config.assignments,
  };

  Map<String, String> get _effectiveBindings => {
    ..._base.bindings,
    ..._config.bindings,
  };

  MotionClip _defaultCardOpenClip() => effectiveOperationClipFromConfig(
    _base,
    widget.sourcePreset,
    MotionOperation.homeCardOpen,
    customClips: _config.clips,
    assignments: _effectiveAssignments,
  );

  String? _explicitClipId(MotionApplicationTarget target) => target.usesBindings
      ? _config.bindings[target.key]
      : _config.assignments[target.key];

  MotionClip? _directClip(MotionApplicationTarget target) {
    final id = _explicitClipId(target);
    if (id == null) return null;
    final clip = _findClipInConfig(id);
    if (clip == null || clip.scope != target.scope) return null;
    return clip;
  }

  MotionClip? _effectiveTargetClip(MotionApplicationTarget target) {
    switch (target.scope) {
      case MotionClipScope.cardOpen:
        if (target.tileId != null) {
          return effectiveCardOpenClipFromConfig(
            _base,
            widget.sourcePreset,
            customClips: _config.clips,
            assignments: _effectiveAssignments,
            tileId: target.tileId,
          );
        }
        return effectiveOperationClipFromConfig(
          _base,
          widget.sourcePreset,
          MotionOperation.homeCardOpen,
          customClips: _config.clips,
          assignments: _effectiveAssignments,
        );
      case MotionClipScope.drawer:
        return effectiveOperationClipFromConfig(
          _base,
          widget.sourcePreset,
          MotionOperation.drawerToggle,
          customClips: _config.clips,
          assignments: _effectiveAssignments,
        );
      case MotionClipScope.control:
        return bindingClipFor(
          context,
          target.anchorId,
          customClips: _config.clips,
          bindings: _effectiveBindings,
        );
      case MotionClipScope.tapFeedback:
      case MotionClipScope.parsingCard:
        return effectiveOperationClipFromConfig(
          _base,
          widget.sourcePreset,
          target.fallbackOperation ??
              (target.scope == MotionClipScope.tapFeedback
                  ? MotionOperation.recommendSourceTap
                  : MotionOperation.parseLoading),
          customClips: _config.clips,
          assignments: _effectiveAssignments,
        );
    }
  }

  void _updateConfig(MotionClipConfig next) {
    setState(() => _config = next);
    widget.onChanged?.call(next);
  }

  void _setTargetClip(MotionApplicationTarget target, String? clipId) {
    if (target.usesBindings) {
      final bindings = {..._config.bindings};
      if (clipId == null) {
        bindings.remove(target.key);
      } else {
        bindings[target.key] = clipId;
      }
      _updateConfig(_config.copyWith(bindings: Map.unmodifiable(bindings)));
    } else {
      final assignments = {..._config.assignments};
      if (clipId == null) {
        assignments.remove(target.key);
      } else {
        assignments[target.key] = clipId;
      }
      _updateConfig(
        _config.copyWith(assignments: Map.unmodifiable(assignments)),
      );
    }
  }

  String _nextClipId() {
    var index = 1;
    while (true) {
      final id = 'custom-clip-$index';
      if (!isBuiltinMotionClip(id) &&
          _base.clips.every((clip) => clip.id != id) &&
          _config.clips.every((clip) => clip.id != id)) {
        return id;
      }
      index += 1;
    }
  }

  String _nextClipName() {
    final used = <String>{
      for (final clip in [
        ...builtinMotionClips,
        ..._base.clips,
        ..._config.clips,
      ])
        clip.name.trim().toLowerCase(),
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
    for (final clip in builtinMotionClips) {
      if (clip.name.trim().toLowerCase() == normalized) {
        return '「${clip.name}」是内置动画名称';
      }
    }
    for (final clip in [..._base.clips, ..._config.clips]) {
      if (clip.id == exceptId) continue;
      if (clip.name.trim().toLowerCase() == normalized) return '已有同名动画';
    }
    return null;
  }

  void _playClip(MotionClip clip) {
    _resetTimer?.cancel();
    final duration = motionClipDurationFor(context, clip);
    if (duration == Duration.zero) {
      _controller
        ..stop()
        ..value = 0;
      setState(() {
        _previewClip = clip;
        _active = false;
      });
      return;
    }
    setState(() {
      _previewClip = clip;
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

  Future<void> _openEditor(
    MotionClip initial, {
    required String title,
    bool allowScopeChange = false,
    MotionApplicationTarget? assignTarget,
  }) async {
    final result = await Navigator.of(context).push<MotionClip>(
      pixelRoute<MotionClip>(
        context,
        (_) => MotionClipEditorPage(
          initial: initial,
          title: title,
          allowScopeChange: allowScopeChange,
          nameValidator: (name) => _nameError(name, exceptId: initial.id),
        ),
      ),
    );
    if (!mounted || result == null) return;
    final clips = [..._config.clips];
    final index = clips.indexWhere((clip) => clip.id == result.id);
    if (index >= 0) {
      clips[index] = result;
    } else {
      clips.add(result);
    }
    var next = _config.copyWith(clips: List.unmodifiable(clips));
    if (assignTarget != null) {
      if (assignTarget.usesBindings) {
        next = next.copyWith(
          bindings: Map.unmodifiable({
            ...next.bindings,
            assignTarget.key: result.id,
          }),
        );
      } else {
        next = next.copyWith(
          assignments: Map.unmodifiable({
            ...next.assignments,
            assignTarget.key: result.id,
          }),
        );
      }
    }
    _updateConfig(next);
    _playClip(result);
  }

  Future<void> _copyClip(
    MotionClip source, {
    MotionApplicationTarget? assignTarget,
  }) async {
    final base = _base;
    final copy = source
        .materialize(
          controlFallback: base.fast,
          baseFallback: base.base,
          standard: base.standard,
        )
        .copyWith(id: _nextClipId(), name: _nextClipName());
    await _openEditor(copy, title: '新建拼装', assignTarget: assignTarget);
  }

  Future<void> _newAssemblyForTarget(
    MotionApplicationTarget target,
    MotionClip? effective,
  ) async {
    if (effective != null) {
      await _copyClip(effective, assignTarget: target);
      return;
    }
    await _createClip(
      scope: target.scope,
      allowScopeChange: false,
      assignTarget: target,
    );
  }

  Future<void> _createClip({
    required MotionClipScope scope,
    required bool allowScopeChange,
    MotionApplicationTarget? assignTarget,
  }) async {
    final base = _base;
    final effects = motionClipEffectsFor(scope);
    final defaultEffect = switch (scope) {
      MotionClipScope.control => MotionEffectKind.press,
      MotionClipScope.tapFeedback => MotionEffectKind.snow,
      MotionClipScope.cardOpen => MotionEffectKind.scaleFade,
      MotionClipScope.drawer => MotionEffectKind.slideFade,
      MotionClipScope.parsingCard => MotionEffectKind.breathe,
    };
    final initial = MotionClip(
      id: _nextClipId(),
      name: _nextClipName(),
      scope: scope,
      layers: [
        MotionClipLayer(
          effect: effects.contains(defaultEffect)
              ? defaultEffect
              : effects.first,
          params:
              scope == MotionClipScope.drawer &&
                  defaultEffect == MotionEffectKind.slideFade
              ? const {'dx': -1, 'dy': 0}
              : const {},
        ),
      ],
      cardLayers: scope == MotionClipScope.cardOpen
          ? const [MotionClipLayer(effect: MotionEffectKind.press)]
          : const [],
      menuMorph: scope == MotionClipScope.drawer ? MotionMenuMorph.foldX : null,
      durationMs: switch (scope) {
        MotionClipScope.control => base.fast.inMilliseconds,
        MotionClipScope.tapFeedback => 900,
        _ => base.base.inMilliseconds,
      },
      curveKey: motionCurveKey(base.standard),
      tier: MotionTier.standard,
      strength: 1,
    );
    await _openEditor(
      initial,
      title: '新建拼装',
      allowScopeChange: allowScopeChange,
      assignTarget: assignTarget,
    );
  }

  Future<void> _editClip(MotionClip clip) async {
    final base = _base;
    final materialized = clip.materialize(
      controlFallback: base.fast,
      baseFallback: base.base,
      standard: base.standard,
    );
    await _openEditor(materialized, title: '编辑动画');
  }

  Future<void> _deleteClip(MotionClip clip) async {
    final confirmed = await showPixelDialog<bool>(
      context: context,
      title: '删除拼装',
      subtitle: '删除「${clip.name}」？已使用它的应用位置会回落默认动画。',
      actions: const [
        PixelDialogAction<bool>(label: '取消'),
        PixelDialogAction<bool>(label: '删除', value: true, danger: true),
      ],
    );
    if (!mounted || confirmed != true) return;
    final clips = _config.clips
        .where((item) => item.id != clip.id)
        .toList(growable: false);
    final assignments = {
      for (final entry in _config.assignments.entries)
        if (entry.value != clip.id) entry.key: entry.value,
    };
    final bindings = {
      for (final entry in _config.bindings.entries)
        if (entry.value != clip.id) entry.key: entry.value,
    };
    _updateConfig(
      _config.copyWith(
        clips: List.unmodifiable(clips),
        assignments: Map.unmodifiable(assignments),
        bindings: Map.unmodifiable(bindings),
      ),
    );
    if (_previewClip?.id == clip.id) {
      final next = _defaultCardOpenClip();
      setState(() => _previewClip = next);
    }
  }

  void _selectTargetClip(MotionApplicationTarget target, String? clipId) {
    if (!mounted) return;
    _setTargetClip(target, clipId);
    if (clipId == null) {
      final fallback = _effectiveTargetClip(target);
      if (fallback != null) _playClip(fallback);
      return;
    }
    for (final clip in _allClips()) {
      if (clip.id == clipId) {
        _playClip(clip);
        return;
      }
    }
  }

  Future<void> _pickTargetClip(
    MotionApplicationTarget target,
    MotionClip? directClip,
  ) async {
    if (!widget.editable) return;
    final clips = _clipsForScope(target.scope);
    await showPixelPopover<void>(
      context: context,
      anchorKey: _selectAnchorFor(target.key),
      barrierLabel: target.label,
      builder: (_) => _TargetClipPopover(
        target: target,
        clips: clips,
        initialClipId: directClip?.id,
        onSelected: (clipId) => _selectTargetClip(target, clipId),
      ),
    );
  }

  String _targetCurrentLabel(
    MotionApplicationTarget target,
    MotionClip? direct,
    MotionClip? effective,
  ) {
    if (direct != null) return '当前：${direct.name}';
    if (effective == null) return '当前：跟随默认';
    if (target.canInheritDefault) {
      if (target.scope == MotionClipScope.control &&
          target.anchorId != anyButtonMotionAnchorId &&
          _config.bindings[anyButtonMotionAnchorId] != null) {
        return '当前：跟随通用按钮（${effective.name}）';
      }
      return '当前：跟随默认（${effective.name}）';
    }
    return '当前：${effective.name}';
  }

  Widget _targetRow(ThemeTokens t, MotionApplicationTarget target, bool last) {
    final direct = _directClip(target);
    final effective = direct ?? _effectiveTargetClip(target);
    final directIsCustom =
        direct != null && _config.clips.any((clip) => clip.id == direct.id);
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
            key: ValueKey('motion-target-row-${target.key}'),
            title: target.label,
            subtitle:
                '${target.roleLabel} · ${_targetCurrentLabel(target, direct, effective)}',
            onTap: effective == null ? null : () => _playClip(effective),
            trailing: widget.editable
                ? KeyedSubtree(
                    key: _selectAnchorFor(target.key),
                    child: PixelButton(
                      key: ValueKey('motion-target-select-${target.key}'),
                      label: '选择',
                      onTap: () => _pickTargetClip(target, direct),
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
                    key: ValueKey('motion-target-edit-${target.key}'),
                    label: '编辑当前',
                    onTap: () => _editClip(direct),
                  ),
                  PixelButton(
                    key: ValueKey('motion-target-delete-${target.key}'),
                    label: '删除当前',
                    danger: true,
                    onTap: () => _deleteClip(direct),
                  ),
                ],
                PixelButton(
                  key: ValueKey('motion-target-new-${target.key}'),
                  label: '新建拼装',
                  onTap: () => _newAssemblyForTarget(target, effective),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _customClipRow(ThemeTokens t, MotionClip clip, bool last) {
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
            key: ValueKey('motion-clip-row-${clip.id}'),
            title: clip.name,
            subtitle: motionClipSummary(clip, t.motion),
            onTap: () => _playClip(clip),
          ),
          if (widget.editable) ...[
            SizedBox(height: t.metrics.xs),
            Wrap(
              spacing: t.metrics.sm,
              runSpacing: t.metrics.sm,
              children: [
                PixelButton(
                  key: ValueKey('motion-clip-row-edit-${clip.id}'),
                  label: '编辑',
                  onTap: () => _editClip(clip),
                ),
                PixelButton(
                  key: ValueKey('motion-clip-row-copy-${clip.id}'),
                  label: '复制',
                  onTap: () => _copyClip(clip),
                ),
                PixelButton(
                  key: ValueKey('motion-clip-row-delete-${clip.id}'),
                  label: '删除',
                  danger: true,
                  onTap: () => _deleteClip(clip),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final reduced = MotionScope.maybeOf(context)?.reduceMotion ?? false;
    final previewClip = _previewClip;
    final summary = previewClip == null
        ? null
        : motionClipSummary(previewClip, t.motion);
    return PixelPage(
      child: Column(
        children: [
          Padding(
            padding: t.metrics.pagePadding.copyWith(bottom: 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PixelPageHeader(
                  title: '特殊位置动画',
                  showBack: true,
                  subtitle: reduced
                      ? '已开启减少动画，预览不播放动效。'
                      : widget.editable
                      ? null
                      : '当前预设只读，选择自定义预设并进入编辑后可调整。',
                  actions: [
                    if (widget.editable)
                      PixelHeaderAction(
                        icon: t.icons.add,
                        label: '新建拼装',
                        onTap: () => _createClip(
                          scope: MotionClipScope.cardOpen,
                          allowScopeChange: true,
                        ),
                      ),
                  ],
                ),
                SizedBox(height: t.metrics.lg),
                buildMotionClipPreviewStage(
                  t,
                  previewClip,
                  animation: _controller,
                  active: _active,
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
                Text('应用位置', style: t.type.label),
                SizedBox(height: t.metrics.xs),
                PixelPanel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (
                        var index = 0;
                        index < motionApplicationTargets.length;
                        index += 1
                      )
                        _targetRow(
                          t,
                          motionApplicationTargets[index],
                          index == motionApplicationTargets.length - 1,
                        ),
                    ],
                  ),
                ),
                SizedBox(height: t.metrics.lg),
                Text('我的拼装', style: t.type.label),
                SizedBox(height: t.metrics.xs),
                if (_config.clips.isEmpty)
                  PixelPanel(
                    child: Text(
                      widget.editable
                          ? '还没有拼装，可以复制当前动画调整，或用右上角「新建拼装」创建。'
                          : '还没有拼装。',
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
                          index < _config.clips.length;
                          index += 1
                        )
                          _customClipRow(
                            t,
                            _config.clips[index],
                            index == _config.clips.length - 1,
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

class _TargetClipPopover extends StatefulWidget {
  const _TargetClipPopover({
    required this.target,
    required this.clips,
    required this.initialClipId,
    required this.onSelected,
  });

  final MotionApplicationTarget target;
  final List<MotionClip> clips;
  final String? initialClipId;
  final ValueChanged<String?> onSelected;

  @override
  State<_TargetClipPopover> createState() => _TargetClipPopoverState();
}

class _TargetClipPopoverState extends State<_TargetClipPopover> {
  late String? _selectedId;

  @override
  void initState() {
    super.initState();
    _selectedId = widget.initialClipId;
  }

  void _select(String? clipId) {
    setState(() => _selectedId = clipId);
    widget.onSelected(clipId);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final target = widget.target;
    return PixelPanel(
      key: ValueKey('motion-target-popover-${target.key}'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(target.label, style: t.type.label),
          SizedBox(height: t.metrics.xs),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PixelButton(
                    key: ValueKey('motion-target-none-${target.key}'),
                    label: '跟随默认',
                    primary: _selectedId == null,
                    expanded: true,
                    onTap: () => _select(null),
                  ),
                  for (final clip in widget.clips) ...[
                    SizedBox(height: t.metrics.xs),
                    PixelButton(
                      key: ValueKey('motion-target-${target.key}-${clip.id}'),
                      label: clip.name,
                      primary: _selectedId == clip.id,
                      expanded: true,
                      onTap: () => _select(clip.id),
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
