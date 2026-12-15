import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../capabilities/files/app_files.dart';
import '../../ui/ui.dart';

/// 全局自定义动画预设：保存多套与主题无关的动画方案。
///
/// 第一套虚拟预设「当前主题」不落盘，动态读取当前主题的动效；其余预设各自
/// 保存全部事件的配方快照，写 `<support>/motion-presets.json`。
class MotionPresetStore extends ChangeNotifier {
  MotionPresetStore({required this.files});

  static const themePresetId = 'theme';
  static const reservedPresetName = '当前主题';

  final AppFiles files;

  final List<MotionPreset> _presets = [];
  String _selectedId = themePresetId;
  bool _disposed = false;

  List<MotionPreset> get presets => List.unmodifiable(_presets);

  String get selectedId => _selectedId;

  bool get followsTheme => _selectedId == themePresetId;

  /// 当前选中的自定义预设；选「当前主题」时为 null。
  MotionPreset? get selectedCustomPreset {
    if (followsTheme) return null;
    for (final preset in _presets) {
      if (preset.id == _selectedId) return preset;
    }
    return null;
  }

  /// 全局生效的自定义预设；null 表示跟随当前主题。
  MotionPreset? get activePreset => selectedCustomPreset;

  MotionPreset? presetById(String id) {
    if (id == themePresetId) return null;
    for (final preset in _presets) {
      if (preset.id == id) return preset;
    }
    return null;
  }

  String _normalizeName(String value) => value.trim().toLowerCase();

  /// 校验预设名称；返回错误文案，null 表示可用。
  String? nameError(String name, {String? exceptId}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '名称不能为空';
    final normalized = _normalizeName(trimmed);
    if (normalized == _normalizeName(reservedPresetName)) {
      return '「$reservedPresetName」是内置预设名称';
    }
    for (final preset in _presets) {
      if (preset.id == exceptId) continue;
      if (_normalizeName(preset.name) == normalized) return '已有同名预设';
    }
    return null;
  }

  /// 新建时的默认名称，自动跳过已占用的编号。
  String nextDefaultName() {
    var index = _presets.length + 1;
    while (nameError('自定义动画 $index') != null) {
      index += 1;
    }
    return '自定义动画 $index';
  }

  Future<String> _statePath() async =>
      '${await files.supportDir()}/motion-presets.json';

  Future<void> init() async {
    var renamed = false;
    try {
      final raw = await files.readText(await _statePath());
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _presets.clear();
          final list = decoded['presets'];
          if (list is List) {
            final seen = <String>{};
            for (final item in list) {
              final preset = MotionPreset.fromJson(item);
              if (preset == null || !seen.add(preset.id)) continue;
              _presets.add(preset);
            }
          }
          final selected = decoded['selected'];
          _selectedId = selected is String && selected.isNotEmpty
              ? selected
              : themePresetId;
          if (_selectedId != themePresetId && presetById(_selectedId) == null) {
            _selectedId = themePresetId;
          }
          // 旧版本允许同名；加载时自动加后缀并持久化一次。
          final used = <String>{_normalizeName(reservedPresetName)};
          for (var index = 0; index < _presets.length; index += 1) {
            final preset = _presets[index];
            final base = preset.name.trim();
            var candidate = base;
            var suffix = 2;
            while (used.contains(_normalizeName(candidate))) {
              candidate = '$base $suffix';
              suffix += 1;
            }
            used.add(_normalizeName(candidate));
            if (candidate != preset.name) {
              _presets[index] = preset.copyWith(name: candidate);
              renamed = true;
            }
          }
        }
      }
    } catch (_) {
      // 预设文件损坏时回到「当前主题」
      _presets.clear();
      _selectedId = themePresetId;
    }
    if (!_disposed) notifyListeners();
    if (renamed) await _persist();
  }

  Future<void> select(String id) async {
    if (id != themePresetId && presetById(id) == null) return;
    if (_selectedId == id) return;
    _selectedId = id;
    if (!_disposed) notifyListeners();
    await _persist();
  }

  /// 生成一份未保存的草稿：复制当前选中预设的全部事件动画效果。
  ///
  /// 草稿不写入文件、不改变全局选中预设；保存时再调用 [savePreset]。
  MotionPreset newDraft({
    required String name,
    required AppMotion themeMotion,
  }) {
    final source = selectedCustomPreset;
    return MotionPreset(
      id: _nextId(),
      name: name.trim(),
      colorIndex: _nextColorIndex(),
      events: snapshotMotionEvents(themeMotion, source: source),
    );
  }

  /// 保存草稿：已存在同 id 时覆盖，否则新增，并设为全局选中预设。
  Future<bool> savePreset(MotionPreset preset) async {
    if (nameError(preset.name, exceptId: preset.id) != null) return false;
    final index = _presets.indexWhere((item) => item.id == preset.id);
    if (index >= 0) {
      _presets[index] = preset;
    } else {
      _presets.add(preset);
    }
    _selectedId = preset.id;
    if (!_disposed) notifyListeners();
    await _persist();
    return true;
  }

  /// 复制当前选中预设的全部事件动画效果，新增一个自定义预设并选中。
  Future<MotionPreset?> createCopy({
    required String name,
    required AppMotion themeMotion,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    final source = selectedCustomPreset;
    final preset = MotionPreset(
      id: _nextId(),
      name: trimmed,
      colorIndex: _nextColorIndex(),
      events: snapshotMotionEvents(themeMotion, source: source),
    );
    _presets.add(preset);
    _selectedId = preset.id;
    if (!_disposed) notifyListeners();
    await _persist();
    return preset;
  }

  Future<bool> rename(String id, String name) async {
    final trimmed = name.trim();
    if (nameError(trimmed, exceptId: id) != null) return false;
    final index = _presets.indexWhere((preset) => preset.id == id);
    if (index < 0) return false;
    if (_presets[index].name == trimmed) return true;
    _presets[index] = _presets[index].copyWith(name: trimmed);
    if (!_disposed) notifyListeners();
    await _persist();
    return true;
  }

  Future<void> delete(String id) async {
    final index = _presets.indexWhere((preset) => preset.id == id);
    if (index < 0) return;
    _presets.removeAt(index);
    if (_selectedId == id) _selectedId = themePresetId;
    if (!_disposed) notifyListeners();
    await _persist();
  }

  /// 修改某个预设里单个事件的档位或效果，返回更新后的配方。
  Future<MotionRecipe?> updateEvent({
    required String id,
    required MotionEvent event,
    required MotionEffectKind effect,
    required MotionTier tier,
    required AppMotion themeMotion,
  }) async {
    if (effect == MotionEffectKind.none) {
      if (!event.allowsNone) return null;
    } else if (!event.allowedEffects.contains(effect)) {
      return null;
    }
    final index = _presets.indexWhere((preset) => preset.id == id);
    if (index < 0) return null;
    final preset = _presets[index];
    final current = preset.recipeFor(event, themeMotion);
    final raw = editedMotionEventRaw(
      event,
      current: current,
      effect: effect,
      tier: tier,
    );
    final next = preset.copyWith(
      events: Map.unmodifiable({...preset.events, event.key: raw}),
    );
    _presets[index] = next;
    if (!_disposed) notifyListeners();
    await _persist();
    return next.recipeFor(event, themeMotion);
  }

  String _nextId() {
    var index = _presets.length + 1;
    while (_presets.any((preset) => preset.id == 'custom-$index')) {
      index += 1;
    }
    return 'custom-$index';
  }

  int _nextColorIndex() {
    var maxIndex = 0;
    for (final preset in _presets) {
      if (preset.colorIndex > maxIndex) maxIndex = preset.colorIndex;
    }
    return maxIndex + 1;
  }

  Future<void> _persist() async {
    try {
      await files.writeText(
        await _statePath(),
        jsonEncode({
          'version': 1,
          'selected': _selectedId,
          'presets': [for (final preset in _presets) preset.toJson()],
        }),
      );
    } catch (_) {
      // 保存失败不影响当前会话
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
