import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ui/ui.dart';
import 'motion_preview_shared.dart';

class _StrengthOption {
  const _StrengthOption(this.value, this.key, this.label);

  final double value;
  final String key;
  final String label;
}

const _strengthOptions = [
  _StrengthOption(0.75, 'low', '0.75×'),
  _StrengthOption(1.0, 'normal', '1.0×'),
  _StrengthOption(1.25, 'high', '1.25×'),
];

const _curveOptions = [
  ('easeOutCubic', '标准'),
  ('fastOutSlowIn', '平滑'),
  ('easeOutBack', '回弹'),
  ('linear', '线性'),
];

String _curveLabel(String key) {
  for (final option in _curveOptions) {
    if (option.$1 == key) return option.$2;
  }
  return key;
}

/// 编辑一个可复用的动画程序：多个模板层 + 档位、强度、时长、曲线、步进。
class MotionProgramEditorPage extends StatefulWidget {
  const MotionProgramEditorPage({
    super.key,
    required this.initial,
    required this.title,
    required this.allowedEffects,
    required this.trigger,
    this.match = const <String, String>{},
    this.fallbackDurationMs = 200,
    this.allowMenuMorph = false,
    this.nameValidator,
  });

  final MotionProgram initial;
  final String title;
  final List<MotionEffectKind> allowedEffects;
  final MotionTriggerKind trigger;
  final Map<String, String> match;
  final int fallbackDurationMs;
  final bool allowMenuMorph;
  final String? Function(String name)? nameValidator;

  @override
  State<MotionProgramEditorPage> createState() =>
      _MotionProgramEditorPageState();
}

class _MotionProgramEditorPageState extends State<MotionProgramEditorPage>
    with SingleTickerProviderStateMixin {
  late final TextEditingController _name;
  late final TextEditingController _duration;
  late final AnimationController _previewController;
  Timer? _previewResetTimer;
  bool _previewActive = false;
  late final int _fallbackDurationMs;
  late final List<MotionEffectKind> _effects;
  late final Map<MotionEffectKind, MotionLayer> _layers;
  late MotionTier _tier;
  late String _curveKey;
  late double _strength;
  int? _steps;
  late MotionMenuMorph _menuMorph;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _name = TextEditingController(text: initial.name);
    _fallbackDurationMs = initial.durationMs ?? widget.fallbackDurationMs;
    _duration = TextEditingController(text: '$_fallbackDurationMs');
    _previewController = AnimationController(
      vsync: this,
      duration: Duration.zero,
    );
    _effects = [for (final layer in initial.layers) layer.effect];
    _layers = {for (final layer in initial.layers) layer.effect: layer};
    if (_effects.isEmpty && widget.allowedEffects.isNotEmpty) {
      final effect = widget.allowedEffects.first;
      _effects.add(effect);
      _layers[effect] = MotionLayer(effect: effect);
    }
    _tier = initial.tier;
    final initialCurve = initial.curveKey;
    _curveKey = initialCurve != null && parseMotionCurve(initialCurve) != null
        ? initialCurve
        : 'easeOutCubic';
    _strength =
        _strengthOptions.any(
          (option) => (option.value - initial.strength).abs() < 0.001,
        )
        ? initial.strength
        : _nearestStrength(initial.strength);
    _steps = initial.steps;
    _menuMorph = initial.menuMorph ?? MotionMenuMorph.foldX;
  }

  double _nearestStrength(double value) {
    var best = _strengthOptions.first;
    for (final option in _strengthOptions) {
      if ((option.value - value).abs() < (best.value - value).abs()) {
        best = option;
      }
    }
    return best.value;
  }

  @override
  void dispose() {
    _previewResetTimer?.cancel();
    _previewController.dispose();
    _name.dispose();
    _duration.dispose();
    super.dispose();
  }

  MotionProgram? _draftProgram() {
    if (_effects.isEmpty) return null;
    final parsedDuration = int.tryParse(_duration.value.text.trim());
    final durationMs =
        parsedDuration != null &&
            parsedDuration >= 0 &&
            parsedDuration <= maxMotionProgramDurationMs
        ? parsedDuration
        : _fallbackDurationMs;
    final name = _name.value.text.trim();
    return MotionProgram(
      id: widget.initial.id,
      name: name.isEmpty ? widget.initial.name : name,
      layers: List.unmodifiable([
        for (final effect in _effects)
          (_layers[effect] ?? MotionLayer(effect: effect)),
      ]),
      tier: _tier,
      durationMs: durationMs,
      curveKey: _curveKey,
      steps: _steps,
      strength: _strength,
      menuMorph: widget.allowMenuMorph ? _menuMorph : widget.initial.menuMorph,
    );
  }

  ResolvedMotion? _draftMotion() {
    final program = _draftProgram();
    if (program == null) return null;
    return previewResolvedMotion(
      context.tokens,
      program,
      trigger: widget.trigger,
      match: widget.match,
    );
  }

  void _playPreview() {
    final motion = _draftMotion();
    _previewResetTimer?.cancel();
    if (motion == null || motion.isNone) {
      _previewController
        ..stop()
        ..value = 0;
      if (_previewActive) setState(() => _previewActive = false);
      return;
    }
    final duration = resolvedMotionDuration(context, motion);
    if (duration == Duration.zero) {
      _previewController
        ..stop()
        ..value = 0;
      setState(() => _previewActive = false);
      return;
    }
    setState(() => _previewActive = true);
    _previewController
      ..stop()
      ..duration = duration
      ..value = 0
      ..forward().whenComplete(() {
        if (!mounted) return;
        _previewResetTimer = Timer(context.tokens.motion.slow, () {
          if (!mounted) return;
          setState(() => _previewActive = false);
          _previewController.value = 0;
        });
      });
  }

  void _toggleEffect(MotionEffectKind effect) {
    if (_effects.contains(effect)) {
      if (_effects.length <= 1) return;
      setState(() {
        _effects.remove(effect);
        _error = null;
      });
    } else {
      if (_effects.length >= maxMotionProgramLayers) {
        setState(() => _error = '最多组合 $maxMotionProgramLayers 个效果层');
        return;
      }
      setState(() {
        _effects.add(effect);
        _layers.putIfAbsent(effect, () => MotionLayer(effect: effect));
        _error = null;
      });
    }
    _playPreview();
  }

  int _decimalsFor(double value) {
    final text = value.toString();
    final dot = text.indexOf('.');
    return dot < 0 ? 0 : text.length - dot - 1;
  }

  double _roundParam(double value, MotionParamSpec spec) {
    if (spec.integer) return value.roundToDouble();
    final decimals = _decimalsFor(spec.step);
    final rounded = double.parse(value.toStringAsFixed(decimals));
    return spec.clampValue(rounded);
  }

  double _effectiveParam(MotionLayer layer, String key) {
    final spec = motionParamSpecs[layer.effect]?[key];
    if (spec == null) return 0;
    final params = <String, double>{
      ...motionTierParams(layer.effect, _tier),
      ...layer.params,
    };
    clampMotionParams(layer.effect, params);
    return spec.clampValue(params[key] ?? spec.min);
  }

  String _formatNumber(double value, MotionParamSpec spec) {
    if (spec.integer) return value.round().toString();
    final decimals = _decimalsFor(spec.step);
    final text = value.toStringAsFixed(decimals);
    if (!text.contains('.')) return text;
    return text
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  void _setLayer(MotionLayer layer, {bool preview = true}) {
    setState(() => _layers[layer.effect] = layer);
    if (preview) _playPreview();
  }

  void _nudgeParam(MotionLayer layer, String key, double delta) {
    final spec = motionParamSpecs[layer.effect]?[key];
    if (spec == null) return;
    final next = _roundParam(_effectiveParam(layer, key) + delta, spec);
    final nextParams = <String, double>{...layer.params, key: next};
    _setLayer(layer.copyWith(params: Map.unmodifiable(nextParams)));
  }

  void _moveLayer(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _effects.length) return;
    setState(() {
      final item = _effects.removeAt(index);
      _effects.insert(target, item);
    });
    _playPreview();
  }

  void _setLayerStart(MotionLayer layer, double slider) {
    final end = layer.end;
    final maxStart = (end - 0.05).clamp(0.0, 0.95).toDouble();
    final start = (slider * 0.95).clamp(0.0, maxStart).toDouble();
    _setLayer(layer.copyWith(start: start), preview: false);
  }

  void _setLayerEnd(MotionLayer layer, double slider) {
    final start = layer.start;
    final minEnd = (start + 0.05).clamp(0.05, 1.0).toDouble();
    final end = (0.05 + slider * 0.95).clamp(minEnd, 1.0).toDouble();
    _setLayer(layer.copyWith(end: end), preview: false);
  }

  void _setSteps(int? steps) {
    setState(() => _steps = steps?.clamp(2, maxMotionProgramSteps));
    _playPreview();
  }

  Widget _paramRow(
    ThemeTokens t, {
    required MotionLayer layer,
    required int layerIndex,
    required String key,
    required MotionParamSpec spec,
  }) {
    final value = _effectiveParam(layer, key);
    final atMin = value <= spec.min + 1e-9;
    final atMax = value >= spec.max - 1e-9;
    return Padding(
      padding: EdgeInsets.only(top: t.metrics.xs),
      child: Row(
        children: [
          Expanded(child: Text(spec.label, style: t.type.caption)),
          PixelButton(
            key: ValueKey('motion-program-layer-$layerIndex-param-$key-minus'),
            label: '-',
            compact: true,
            onTap: atMin ? null : () => _nudgeParam(layer, key, -spec.step),
          ),
          SizedBox(width: t.metrics.xs),
          SizedBox(
            width: t.metrics.actionButtonHeight * 1.25,
            child: Text(
              _formatNumber(value, spec),
              key: ValueKey(
                'motion-program-layer-$layerIndex-param-$key-value',
              ),
              textAlign: TextAlign.center,
              style: t.type.label,
            ),
          ),
          SizedBox(width: t.metrics.xs),
          PixelButton(
            key: ValueKey('motion-program-layer-$layerIndex-param-$key-plus'),
            label: '+',
            compact: true,
            onTap: atMax ? null : () => _nudgeParam(layer, key, spec.step),
          ),
        ],
      ),
    );
  }

  Widget _layerCard(ThemeTokens t, MotionEffectKind effect, int index) {
    final layer = _layers[effect] ?? MotionLayer(effect: effect);
    final specs = motionParamSpecs[effect] ?? const <String, MotionParamSpec>{};
    final startLabel = '开始 ${(layer.start * 100).round()}%';
    final endLabel = '结束 ${(layer.end * 100).round()}%';
    return PixelPanel(
      key: ValueKey('motion-program-layer-$index'),
      padding: EdgeInsets.all(t.metrics.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(effect.label, style: t.type.label)),
              PixelButton(
                key: ValueKey('motion-program-layer-$index-up'),
                label: '上移',
                compact: true,
                onTap: index == 0 ? null : () => _moveLayer(index, -1),
              ),
              SizedBox(width: t.metrics.xs),
              PixelButton(
                key: ValueKey('motion-program-layer-$index-down'),
                label: '下移',
                compact: true,
                onTap: index == _effects.length - 1
                    ? null
                    : () => _moveLayer(index, 1),
              ),
            ],
          ),
          for (final entry in specs.entries)
            _paramRow(
              t,
              layer: layer,
              layerIndex: index,
              key: entry.key,
              spec: entry.value,
            ),
          SizedBox(height: t.metrics.xs),
          Text(startLabel, style: t.type.caption),
          PixelSlider(
            key: ValueKey('motion-program-layer-$index-start'),
            value: (layer.start / 0.95).clamp(0.0, 1.0).toDouble(),
            semanticLabel: startLabel,
            onChanged: (value) => _setLayerStart(layer, value),
            onChangeEnd: _playPreview,
          ),
          Text(endLabel, style: t.type.caption),
          PixelSlider(
            key: ValueKey('motion-program-layer-$index-end'),
            value: ((layer.end - 0.05) / 0.95).clamp(0.0, 1.0).toDouble(),
            semanticLabel: endLabel,
            onChanged: (value) => _setLayerEnd(layer, value),
            onChangeEnd: _playPreview,
          ),
        ],
      ),
    );
  }

  Widget _stepsRow(ThemeTokens t) {
    return Row(
      children: [
        Expanded(child: Text('步进', style: t.type.caption)),
        PixelButton(
          key: const ValueKey('motion-program-steps-smooth'),
          label: '平滑',
          compact: true,
          primary: _steps == null,
          onTap: () => _setSteps(null),
        ),
        SizedBox(width: t.metrics.xs),
        PixelButton(
          key: const ValueKey('motion-program-steps-minus'),
          label: '-',
          compact: true,
          onTap: _steps == null || _steps! <= 2
              ? null
              : () => _setSteps(_steps! - 1),
        ),
        SizedBox(width: t.metrics.xs),
        SizedBox(
          width: t.metrics.actionButtonHeight * 1.25,
          child: Text(
            _steps == null ? '无' : '$_steps 帧',
            key: const ValueKey('motion-program-steps-value'),
            textAlign: TextAlign.center,
            style: t.type.label,
          ),
        ),
        SizedBox(width: t.metrics.xs),
        PixelButton(
          key: const ValueKey('motion-program-steps-plus'),
          label: '+',
          compact: true,
          onTap: () => _setSteps(
            _steps == null ? 6 : (_steps! + 1).clamp(2, maxMotionProgramSteps),
          ),
        ),
      ],
    );
  }

  void _save() {
    final name = _name.value.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '名称不能为空');
      return;
    }
    final nameError = widget.nameValidator?.call(name);
    if (nameError != null) {
      setState(() => _error = nameError);
      return;
    }
    final duration = int.tryParse(_duration.value.text.trim());
    if (duration == null ||
        duration < 0 ||
        duration > maxMotionProgramDurationMs) {
      setState(() => _error = '时长请输入 0–$maxMotionProgramDurationMs 毫秒');
      return;
    }
    if (_effects.isEmpty) {
      setState(() => _error = '请至少保留一个效果');
      return;
    }
    final program = _draftProgram();
    if (program == null) {
      setState(() => _error = '请至少保留一个效果');
      return;
    }
    Navigator.of(context).pop(program);
  }

  Widget _label(ThemeTokens t, String text) => Padding(
    padding: EdgeInsets.only(bottom: t.metrics.xs),
    child: Text(text, style: t.type.label),
  );

  Widget _choiceRow({
    required ThemeTokens t,
    required List<
      ({String key, String label, bool selected, VoidCallback? onTap})
    >
    options,
  }) {
    return Wrap(
      spacing: t.metrics.sm,
      runSpacing: t.metrics.sm,
      children: [
        for (final option in options)
          PixelButton(
            key: ValueKey(option.key),
            label: option.label,
            primary: option.selected,
            onTap: option.onTap,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final reduced = MotionScope.maybeOf(context)?.reduceMotion ?? false;
    final motion = _draftMotion();
    final summary = motion == null ? null : motionProgramSummary(motion);
    final curves = <(String, String)>[..._curveOptions];
    if (!curves.any((option) => option.$1 == _curveKey)) {
      curves.add((_curveKey, _curveLabel(_curveKey)));
    }
    return PixelPage(
      child: Column(
        children: [
          Padding(
            padding: t.metrics.pagePadding.copyWith(bottom: 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PixelPageHeader(
                  title: widget.title,
                  showBack: true,
                  subtitle: reduced ? '已开启减少动画，预览不播放动效。' : null,
                  actions: [
                    PixelHeaderAction(
                      icon: t.icons.play,
                      label: '预览',
                      onTap: motion == null ? null : _playPreview,
                    ),
                  ],
                ),
                SizedBox(height: t.metrics.lg),
                KeyedSubtree(
                  key: const ValueKey('motion-program-editor-preview'),
                  child: buildMotionPreviewStage(
                    t,
                    motion,
                    animation: _previewController,
                    active: _previewActive,
                    emptySubtitle: '请至少保留一个效果',
                  ),
                ),
                if (summary != null) ...[
                  SizedBox(height: t.metrics.sm),
                  Text(summary, style: t.type.caption),
                ],
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: t.metrics.pagePadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PixelPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _label(t, '名称'),
                        PixelTextField(
                          key: const ValueKey('motion-program-editor-name'),
                          controller: _name,
                          hint: '输入动画名称',
                          onChanged: (_) => setState(() {}),
                        ),
                        SizedBox(height: t.metrics.md),
                        _label(t, '效果层（可组合）'),
                        _choiceRow(
                          t: t,
                          options: [
                            for (final effect in widget.allowedEffects)
                              (
                                key: 'motion-program-effect-${effect.key}',
                                label: effect.label,
                                selected: _effects.contains(effect),
                                onTap: () => _toggleEffect(effect),
                              ),
                          ],
                        ),
                        if (_effects.isNotEmpty) ...[
                          SizedBox(height: t.metrics.md),
                          _label(t, '分层设置'),
                          for (
                            var index = 0;
                            index < _effects.length;
                            index += 1
                          ) ...[
                            if (index > 0) SizedBox(height: t.metrics.sm),
                            _layerCard(t, _effects[index], index),
                          ],
                        ],
                        SizedBox(height: t.metrics.md),
                        _label(t, '档位'),
                        _choiceRow(
                          t: t,
                          options: [
                            for (final tier in MotionTier.values)
                              (
                                key: 'motion-program-tier-${tier.key}',
                                label: tier.label,
                                selected: tier == _tier,
                                onTap: () {
                                  setState(() => _tier = tier);
                                  _playPreview();
                                },
                              ),
                          ],
                        ),
                        SizedBox(height: t.metrics.md),
                        _label(t, '强度'),
                        _choiceRow(
                          t: t,
                          options: [
                            for (final option in _strengthOptions)
                              (
                                key: 'motion-program-strength-${option.key}',
                                label: option.label,
                                selected:
                                    (_strength - option.value).abs() < 0.001,
                                onTap: () {
                                  setState(() => _strength = option.value);
                                  _playPreview();
                                },
                              ),
                          ],
                        ),
                        SizedBox(height: t.metrics.md),
                        _stepsRow(t),
                        SizedBox(height: t.metrics.md),
                        _label(t, '时长（毫秒）'),
                        PixelTextField(
                          key: const ValueKey('motion-program-editor-duration'),
                          controller: _duration,
                          hint: '200',
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          onSubmitted: (_) => _playPreview(),
                        ),
                        SizedBox(height: t.metrics.md),
                        _label(t, '曲线'),
                        _choiceRow(
                          t: t,
                          options: [
                            for (final option in curves)
                              (
                                key: 'motion-program-curve-${option.$1}',
                                label: option.$2,
                                selected: option.$1 == _curveKey,
                                onTap: () {
                                  setState(() => _curveKey = option.$1);
                                  _playPreview();
                                },
                              ),
                          ],
                        ),
                        if (widget.allowMenuMorph) ...[
                          SizedBox(height: t.metrics.md),
                          _label(t, '菜单形态'),
                          _choiceRow(
                            t: t,
                            options: [
                              for (final morph in MotionMenuMorph.values)
                                (
                                  key: 'motion-program-morph-${morph.key}',
                                  label: morph.label,
                                  selected: morph == _menuMorph,
                                  onTap: () {
                                    setState(() => _menuMorph = morph);
                                    _playPreview();
                                  },
                                ),
                            ],
                          ),
                        ],
                        if (_error != null) ...[
                          SizedBox(height: t.metrics.md),
                          Text(
                            _error!,
                            key: const ValueKey('motion-program-editor-error'),
                            style: t.type.caption.copyWith(
                              color: t.colors.danger,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  SizedBox(height: t.metrics.md),
                ],
              ),
            ),
          ),
          Padding(
            padding: t.metrics.pagePadding.copyWith(
              top: t.metrics.sm,
              bottom: t.metrics.md,
            ),
            child: Row(
              children: [
                Expanded(
                  child: PixelButton(
                    key: const ValueKey('motion-program-cancel'),
                    label: '取消',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                SizedBox(width: t.metrics.xs),
                Expanded(
                  child: PixelButton(
                    key: const ValueKey('motion-program-save'),
                    label: '保存',
                    primary: true,
                    onTap: _save,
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
