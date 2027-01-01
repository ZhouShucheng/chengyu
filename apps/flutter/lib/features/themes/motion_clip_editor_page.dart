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

/// 新建 / 复制 / 编辑一个整体动画成品。
///
/// 所有可调项都是白名单内的效果、档位、强度、时长与曲线，不写代码、不改布局。
class MotionClipEditorPage extends StatefulWidget {
  const MotionClipEditorPage({
    super.key,
    required this.initial,
    required this.title,
    this.allowScopeChange = false,
    this.nameValidator,
  });

  final MotionClip initial;
  final String title;
  final bool allowScopeChange;
  final String? Function(String name)? nameValidator;

  @override
  State<MotionClipEditorPage> createState() => _MotionClipEditorPageState();
}

class _MotionClipEditorPageState extends State<MotionClipEditorPage>
    with SingleTickerProviderStateMixin {
  late final TextEditingController _name;
  late final TextEditingController _duration;
  late final AnimationController _previewController;
  Timer? _previewResetTimer;
  bool _previewActive = false;
  late final int _fallbackDurationMs;
  late MotionClipScope _scope;
  late MotionMenuMorph _menuMorph;
  late final Set<MotionEffectKind> _selected;
  late final Map<MotionEffectKind, Map<String, double>> _layerParams;
  late final Set<MotionEffectKind> _selectedCard;
  late final Map<MotionEffectKind, Map<String, double>> _cardLayerParams;
  late MotionTier _tier;
  late String _curveKey;
  late double _strength;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _name = TextEditingController(text: initial.name);
    _fallbackDurationMs =
        initial.durationMs ??
        initial
            .effectiveDuration(
              controlFallback: const Duration(milliseconds: 120),
              baseFallback: const Duration(milliseconds: 200),
            )
            .inMilliseconds;
    _duration = TextEditingController(text: '$_fallbackDurationMs');
    _previewController = AnimationController(
      vsync: this,
      duration: Duration.zero,
    );
    _scope = initial.scope;
    _menuMorph = initial.menuMorph ?? MotionMenuMorph.foldX;
    _selected = initial.layers.map((layer) => layer.effect).toSet();
    _layerParams = {
      for (final layer in initial.layers)
        layer.effect: Map<String, double>.from(layer.params),
    };
    _selectedCard = initial.scope == MotionClipScope.cardOpen
        ? initial.cardLayers.map((layer) => layer.effect).toSet()
        : <MotionEffectKind>{};
    _cardLayerParams = {
      if (initial.scope == MotionClipScope.cardOpen)
        for (final layer in initial.cardLayers)
          layer.effect: Map<String, double>.from(layer.params),
    };
    if (_selected.isEmpty) {
      final allowed = motionClipEffectsFor(_scope);
      if (allowed.isNotEmpty) _selected.add(allowed.first);
    }
    if (initial.scope == MotionClipScope.cardOpen && _selectedCard.isEmpty) {
      _selectedCard.add(MotionEffectKind.press);
    }
    _tier = initial.tier;
    _curveKey = initial.effectiveCurveKey;
    _strength =
        _strengthOptions.any(
          (option) => (option.value - initial.strength).abs() < 0.001,
        )
        ? initial.strength
        : _nearestStrength(initial.strength);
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

  /// 按当前表单内容构造预览草稿；没选任何主体效果时返回 null。
  MotionClip? _draftClip() {
    final allowed = motionClipEffectsFor(_scope);
    final layers = <MotionClipLayer>[
      for (final effect in allowed)
        if (_selected.contains(effect))
          MotionClipLayer(
            effect: effect,
            params: Map.unmodifiable(
              _layerParams[effect] ?? const <String, double>{},
            ),
          ),
    ];
    if (layers.isEmpty) return null;
    final parsedDuration = int.tryParse(_duration.value.text.trim());
    final durationMs =
        parsedDuration != null &&
            parsedDuration >= 0 &&
            parsedDuration <= maxMotionClipDurationMs
        ? parsedDuration
        : _fallbackDurationMs;
    final name = _name.value.text.trim();
    return MotionClip(
      id: widget.initial.id,
      name: name.isEmpty ? widget.initial.name : name,
      scope: _scope,
      layers: List.unmodifiable(layers),
      cardLayers: List.unmodifiable([
        if (_scope == MotionClipScope.cardOpen)
          for (final effect in motionClipCardEffectsList())
            if (_selectedCard.contains(effect))
              MotionClipLayer(
                effect: effect,
                params: Map.unmodifiable(
                  _cardLayerParams[effect] ?? const <String, double>{},
                ),
              ),
      ]),
      menuMorph: _scope == MotionClipScope.drawer ? _menuMorph : null,
      tier: _tier,
      durationMs: durationMs,
      curveKey: _curveKey,
      steps: widget.initial.steps,
      strength: _strength,
    );
  }

  void _playPreview() {
    final clip = _draftClip();
    _previewResetTimer?.cancel();
    if (clip == null) {
      _previewController
        ..stop()
        ..value = 0;
      if (_previewActive) setState(() => _previewActive = false);
      return;
    }
    final duration = motionClipDurationFor(context, clip);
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
    final next = {..._selected};
    if (next.contains(effect)) {
      if (next.length <= 1) return;
      next.remove(effect);
    } else {
      if (next.length >= maxMotionClipLayers) {
        setState(() => _error = '最多组合 $maxMotionClipLayers 个效果');
        return;
      }
      next.add(effect);
      _layerParams.putIfAbsent(effect, () {
        if (_scope == MotionClipScope.drawer &&
            effect == MotionEffectKind.slideFade) {
          return {'dx': -1, 'dy': 0};
        }
        return <String, double>{};
      });
    }
    setState(() {
      _selected
        ..clear()
        ..addAll(next);
      _error = null;
    });
    _playPreview();
  }

  void _toggleCardEffect(MotionEffectKind effect) {
    final next = {..._selectedCard};
    if (next.contains(effect)) {
      if (next.length <= 1) return;
      next.remove(effect);
    } else {
      if (next.length >= maxMotionClipCardLayers) {
        setState(() => _error = '卡片动作最多叠加 $maxMotionClipCardLayers 个效果');
        return;
      }
      next.add(effect);
      _cardLayerParams.putIfAbsent(effect, () => <String, double>{});
    }
    setState(() {
      _selectedCard
        ..clear()
        ..addAll(next);
      _error = null;
    });
    _playPreview();
  }

  void _selectScope(MotionClipScope scope) {
    if (!widget.allowScopeChange || scope == _scope) return;
    final allowed = motionClipEffectsFor(scope);
    final next = _selected.where(allowed.contains).toSet();
    if (next.isEmpty && allowed.isNotEmpty) next.add(allowed.first);
    final nextCard = scope == MotionClipScope.cardOpen
        ? _selectedCard.where(motionClipCardEffects.contains).toSet()
        : <MotionEffectKind>{};
    if (scope == MotionClipScope.cardOpen && nextCard.isEmpty) {
      nextCard.add(MotionEffectKind.press);
    }
    setState(() {
      _scope = scope;
      _selected
        ..clear()
        ..addAll(next);
      _selectedCard
        ..clear()
        ..addAll(nextCard);
      _error = null;
    });
    _playPreview();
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
        duration > maxMotionClipDurationMs) {
      setState(() => _error = '时长请输入 0–$maxMotionClipDurationMs 毫秒');
      return;
    }
    if (_selected.isEmpty) {
      setState(() => _error = '请至少保留一个效果');
      return;
    }
    final allowed = motionClipEffectsFor(_scope);
    final layers = <MotionClipLayer>[
      for (final effect in allowed)
        if (_selected.contains(effect))
          MotionClipLayer(
            effect: effect,
            params: Map.unmodifiable(
              _layerParams[effect] ?? const <String, double>{},
            ),
          ),
    ];
    if (layers.isEmpty) {
      setState(() => _error = '请至少保留一个效果');
      return;
    }
    if (_scope == MotionClipScope.cardOpen && _selectedCard.isEmpty) {
      setState(() => _error = '请至少选择一个卡片按下效果');
      return;
    }
    final cardLayers = <MotionClipLayer>[
      if (_scope == MotionClipScope.cardOpen)
        for (final effect in motionClipCardEffectsList())
          if (_selectedCard.contains(effect))
            MotionClipLayer(
              effect: effect,
              params: Map.unmodifiable(
                _cardLayerParams[effect] ?? const <String, double>{},
              ),
            ),
    ];
    final clip = MotionClip(
      id: widget.initial.id,
      name: name,
      scope: _scope,
      layers: List.unmodifiable(layers),
      cardLayers: List.unmodifiable(cardLayers),
      menuMorph: _scope == MotionClipScope.drawer ? _menuMorph : null,
      tier: _tier,
      durationMs: duration,
      curveKey: _curveKey,
      steps: widget.initial.steps,
      strength: _strength,
    );
    Navigator.of(context).pop(clip);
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
    final allowed = motionClipEffectsFor(_scope);
    final previewClip = _draftClip();
    final summary = previewClip == null
        ? null
        : motionClipSummary(previewClip, t.motion);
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
                      onTap: previewClip == null ? null : _playPreview,
                    ),
                  ],
                ),
                SizedBox(height: t.metrics.lg),
                KeyedSubtree(
                  key: const ValueKey('motion-clip-editor-preview'),
                  child: buildMotionClipPreviewStage(
                    t,
                    previewClip,
                    animation: _previewController,
                    active: _previewActive,
                    emptySubtitle: '请至少保留一个效果',
                  ),
                ),
                if (summary != null) ...[
                  SizedBox(height: t.metrics.sm),
                  Text(
                    summary,
                    key: const ValueKey('motion-clip-editor-summary'),
                    style: t.type.caption,
                  ),
                ],
                SizedBox(height: t.metrics.md),
              ],
            ),
          ),
          Expanded(
            child: PixelPageList(
              padding: t.metrics.pagePadding.copyWith(top: 0),
              children: [
                PixelPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _label(t, '名称'),
                      PixelTextField(
                        key: const ValueKey('motion-clip-editor-name'),
                        controller: _name,
                        hint: '输入动画名称',
                        onChanged: (_) => setState(() {}),
                      ),
                      if (widget.allowScopeChange) ...[
                        SizedBox(height: t.metrics.md),
                        _label(t, '组件动画'),
                        _choiceRow(
                          t: t,
                          options: [
                            for (final scope in MotionClipScope.values)
                              (
                                key: 'motion-clip-scope-${scope.key}',
                                label: scope.label,
                                selected: scope == _scope,
                                onTap: () => _selectScope(scope),
                              ),
                          ],
                        ),
                      ],
                      if (_scope == MotionClipScope.drawer) ...[
                        SizedBox(height: t.metrics.md),
                        _label(t, '菜单变形'),
                        _choiceRow(
                          t: t,
                          options: [
                            for (final morph in MotionMenuMorph.values)
                              (
                                key: 'motion-clip-morph-${morph.key}',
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
                      if (_scope == MotionClipScope.cardOpen) ...[
                        SizedBox(height: t.metrics.md),
                        _label(t, '卡片按下'),
                        _choiceRow(
                          t: t,
                          options: [
                            for (final effect in motionClipCardEffectsList())
                              (
                                key: 'motion-clip-card-effect-${effect.key}',
                                label: effect.label,
                                selected: _selectedCard.contains(effect),
                                onTap: () => _toggleCardEffect(effect),
                              ),
                          ],
                        ),
                      ],
                      SizedBox(height: t.metrics.md),
                      _label(t, switch (_scope) {
                        MotionClipScope.control => '效果组合',
                        MotionClipScope.tapFeedback => '点击效果',
                        MotionClipScope.cardOpen => '页面进入效果',
                        MotionClipScope.drawer => '面板效果',
                        MotionClipScope.parsingCard => '循环效果',
                      }),
                      _choiceRow(
                        t: t,
                        options: [
                          for (final effect in allowed)
                            (
                              key: 'motion-clip-effect-${effect.key}',
                              label: effect.label,
                              selected: _selected.contains(effect),
                              onTap: () => _toggleEffect(effect),
                            ),
                        ],
                      ),
                      SizedBox(height: t.metrics.md),
                      _label(t, '档位'),
                      _choiceRow(
                        t: t,
                        options: [
                          for (final tier in MotionTier.values)
                            (
                              key: 'motion-clip-tier-${tier.key}',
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
                              key: 'motion-clip-strength-${option.key}',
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
                      _label(t, '时长（毫秒）'),
                      PixelTextField(
                        key: const ValueKey('motion-clip-editor-duration'),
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
                              key: 'motion-clip-curve-${option.$1}',
                              label: option.$2,
                              selected: option.$1 == _curveKey,
                              onTap: () {
                                setState(() => _curveKey = option.$1);
                                _playPreview();
                              },
                            ),
                        ],
                      ),
                      if (_error != null) ...[
                        SizedBox(height: t.metrics.md),
                        Text(
                          _error!,
                          key: const ValueKey('motion-clip-editor-error'),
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
          Padding(
            padding: t.metrics.pagePadding.copyWith(
              top: t.metrics.sm,
              bottom: t.metrics.md,
            ),
            child: Row(
              children: [
                Expanded(
                  child: PixelButton(
                    key: const ValueKey('motion-clip-cancel'),
                    label: '取消',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
                SizedBox(width: t.metrics.xs),
                Expanded(
                  child: PixelButton(
                    key: const ValueKey('motion-clip-save'),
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
