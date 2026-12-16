import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'motion_clip_editor_page.dart';
import 'motion_preview_shared.dart';

/// 动画成品配置：自定义成品 + 操作选择 + 控件绑定。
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

/// 动画成品页：每个操作与控件只选择一个完整动画，不暴露内部轨道。
///
/// 自定义预设编辑态可复制内置动画调参，也可从白名单效果拼装新的成品；
/// 当前主题 / 通用内置预设只读预览。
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

  @override
  void initState() {
    super.initState();
    _config = widget.initialConfig;
    _controller = AnimationController(vsync: this, duration: Duration.zero);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _previewClip ??= _currentOperationClip(MotionOperation.homeCardOpen);
  }

  @override
  void dispose() {
    _resetTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  AppMotion get _base => context.tokens.motion;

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

  MotionClip _currentOperationClip(MotionOperation operation) =>
      effectiveOperationClipFromConfig(
        _base,
        widget.sourcePreset,
        operation,
        customClips: _config.clips,
        assignments: _config.assignments,
      );

  MotionClip? _currentBinding(String anchorId) => bindingClipFor(
    context,
    anchorId,
    customClips: _config.clips,
    bindings: _config.bindings,
  );

  void _updateConfig(MotionClipConfig next) {
    setState(() => _config = next);
    widget.onChanged?.call(next);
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
    MotionOperation? assignOperation,
    String? assignAnchor,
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
    final assignments = {..._config.assignments};
    final bindings = {..._config.bindings};
    if (assignOperation != null) assignments[assignOperation.key] = result.id;
    if (assignAnchor != null) bindings[assignAnchor] = result.id;
    _updateConfig(
      _config.copyWith(
        clips: List.unmodifiable(clips),
        assignments: Map.unmodifiable(assignments),
        bindings: Map.unmodifiable(bindings),
      ),
    );
    _playClip(result);
  }

  Future<void> _copyClip(
    MotionClip source, {
    MotionOperation? assignOperation,
    String? assignAnchor,
  }) async {
    final base = _base;
    final copy = source
        .materialize(
          controlFallback: base.fast,
          baseFallback: base.base,
          standard: base.standard,
        )
        .copyWith(id: _nextClipId(), name: _nextClipName());
    await _openEditor(
      copy,
      title: '复制并调整',
      assignOperation: assignOperation,
      assignAnchor: assignAnchor,
    );
  }

  Future<void> _createClip({
    required MotionClipScope scope,
    required bool allowScopeChange,
    MotionOperation? assignOperation,
    String? assignAnchor,
  }) async {
    final base = _base;
    final effects = motionClipEffectsFor(scope);
    final initial = MotionClip(
      id: _nextClipId(),
      name: _nextClipName(),
      scope: scope,
      layers: [MotionClipLayer(effect: effects.first)],
      menuMorph: scope == MotionClipScope.drawer ? MotionMenuMorph.foldX : null,
      durationMs: (scope == MotionClipScope.control ? base.fast : base.base)
          .inMilliseconds,
      curveKey: motionCurveKey(base.standard),
      tier: MotionTier.standard,
      strength: 1,
    );
    await _openEditor(
      initial,
      title: allowScopeChange ? '新建动画' : '新建拼装',
      allowScopeChange: allowScopeChange,
      assignOperation: assignOperation,
      assignAnchor: assignAnchor,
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
      title: '删除动画成品',
      subtitle: '删除「${clip.name}」？已使用它的操作和控件会回落到默认动画。',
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
      final next = _currentOperationClip(MotionOperation.homeCardOpen);
      setState(() => _previewClip = next);
    }
  }

  void _assignOperation(MotionOperation operation, MotionClip clip) {
    if (!widget.editable) {
      _playClip(clip);
      return;
    }
    final assignments = {..._config.assignments, operation.key: clip.id};
    _updateConfig(_config.copyWith(assignments: Map.unmodifiable(assignments)));
    _playClip(clip);
  }

  Future<void> _pickBinding(MotionControlAnchor anchor) async {
    if (!widget.editable) return;
    final clips = _clipsForScope(MotionClipScope.control);
    final currentId = _config.bindings[anchor.id];
    final picked = await showPixelDialog<String>(
      context: context,
      title: anchor.label,
      subtitle: '只影响这个控件，其他按钮不受影响。',
      body: (dialogContext) => SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PixelButton(
              key: ValueKey('motion-bind-none-${anchor.id}'),
              label: '跟随默认',
              primary: currentId == null,
              expanded: true,
              onTap: () => Navigator.of(dialogContext).pop(''),
            ),
            for (final clip in clips) ...[
              SizedBox(height: dialogContext.tokens.metrics.xs),
              PixelButton(
                key: ValueKey('motion-bind-${anchor.id}-${clip.id}'),
                label: clip.name,
                primary: currentId == clip.id,
                expanded: true,
                onTap: () => Navigator.of(dialogContext).pop(clip.id),
              ),
            ],
          ],
        ),
      ),
      actions: const [PixelDialogAction<String>(label: '取消')],
    );
    if (!mounted || picked == null) return;
    final bindings = {..._config.bindings};
    if (picked.isEmpty) {
      bindings.remove(anchor.id);
    } else {
      bindings[anchor.id] = picked;
    }
    _updateConfig(_config.copyWith(bindings: Map.unmodifiable(bindings)));
    if (picked.isNotEmpty) {
      for (final clip in _allClips()) {
        if (clip.id == picked) {
          _playClip(clip);
          break;
        }
      }
    }
  }

  Widget _operationBlock(ThemeTokens t, MotionOperation operation) {
    final current = _currentOperationClip(operation);
    final clips = _clipsForScope(operation.scope);
    final currentIsCustom = _config.clips.any((clip) => clip.id == current.id);
    return Column(
      key: ValueKey('motion-operation-${operation.key}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(operation.label, style: t.type.body),
        SizedBox(height: t.metrics.xs),
        Text(
          '当前：${current.name}',
          key: ValueKey('motion-operation-current-${operation.key}'),
          style: t.type.caption,
        ),
        SizedBox(height: t.metrics.sm),
        Wrap(
          spacing: t.metrics.sm,
          runSpacing: t.metrics.sm,
          children: [
            for (final clip in clips)
              PixelButton(
                key: ValueKey('motion-clip-${operation.key}-${clip.id}'),
                label: clip.name,
                primary: current.id == clip.id,
                onTap: () => _assignOperation(operation, clip),
              ),
          ],
        ),
        if (widget.editable) ...[
          SizedBox(height: t.metrics.sm),
          Wrap(
            spacing: t.metrics.sm,
            runSpacing: t.metrics.sm,
            children: [
              if (currentIsCustom)
                PixelButton(
                  key: ValueKey('motion-clip-edit-${operation.key}'),
                  label: '编辑当前',
                  onTap: () => _editClip(current),
                ),
              if (currentIsCustom)
                PixelButton(
                  key: ValueKey('motion-clip-delete-${operation.key}'),
                  label: '删除当前',
                  danger: true,
                  onTap: () => _deleteClip(current),
                ),
              PixelButton(
                key: ValueKey('motion-clip-copy-${operation.key}'),
                label: '复制并调整',
                onTap: () => _copyClip(current, assignOperation: operation),
              ),
              PixelButton(
                key: ValueKey('motion-clip-new-${operation.key}'),
                label: '新建拼装',
                onTap: () => _createClip(
                  scope: operation.scope,
                  allowScopeChange: false,
                  assignOperation: operation,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _controlRow(ThemeTokens t, MotionControlAnchor anchor, bool last) {
    final current = _currentBinding(anchor.id);
    final directId = _config.bindings[anchor.id];
    final directCustom =
        directId != null && _config.clips.any((clip) => clip.id == directId);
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
            key: ValueKey('motion-binding-row-${anchor.id}'),
            title: anchor.label,
            subtitle: '当前：${current == null ? '跟随通用按钮按压' : current.name}',
            onTap: current == null ? null : () => _playClip(current),
            trailing: widget.editable
                ? PixelButton(
                    key: ValueKey('motion-binding-${anchor.id}'),
                    label: '选择',
                    onTap: () => _pickBinding(anchor),
                  )
                : null,
          ),
          if (widget.editable &&
              current != null &&
              anchor.id != anyButtonMotionAnchorId) ...[
            SizedBox(height: t.metrics.xs),
            Wrap(
              spacing: t.metrics.sm,
              runSpacing: t.metrics.sm,
              children: [
                if (directCustom) ...[
                  PixelButton(
                    key: ValueKey('motion-binding-edit-${anchor.id}'),
                    label: '编辑当前',
                    onTap: () => _editClip(current),
                  ),
                  PixelButton(
                    key: ValueKey('motion-binding-delete-${anchor.id}'),
                    label: '删除当前',
                    danger: true,
                    onTap: () => _deleteClip(current),
                  ),
                ] else
                  PixelButton(
                    key: ValueKey('motion-binding-copy-${anchor.id}'),
                    label: '复制并调整',
                    onTap: () => _copyClip(current, assignAnchor: anchor.id),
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
                  title: '动画成品',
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
                        label: '新建动画',
                        onTap: () => _createClip(
                          scope: MotionClipScope.enter,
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
                Text('操作动画', style: t.type.label),
                SizedBox(height: t.metrics.xs),
                PixelPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (
                        var index = 0;
                        index < MotionOperation.values.length;
                        index += 1
                      ) ...[
                        if (index > 0) SizedBox(height: t.metrics.lg),
                        _operationBlock(t, MotionOperation.values[index]),
                      ],
                    ],
                  ),
                ),
                SizedBox(height: t.metrics.lg),
                Text('控件专属', style: t.type.label),
                SizedBox(height: t.metrics.xs),
                PixelPanel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (
                        var index = 0;
                        index < motionControlAnchors.length;
                        index += 1
                      )
                        _controlRow(
                          t,
                          motionControlAnchors[index],
                          index == motionControlAnchors.length - 1,
                        ),
                    ],
                  ),
                ),
                SizedBox(height: t.metrics.lg),
                Text('我的动画成品', style: t.type.label),
                SizedBox(height: t.metrics.xs),
                if (_config.clips.isEmpty)
                  PixelPanel(
                    child: Text(
                      widget.editable
                          ? '还没有自定义成品，可以复制内置动画调整，或用右上角「新建动画」拼装。'
                          : '还没有自定义成品。',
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
