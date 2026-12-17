import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../capabilities/files/app_files.dart';
import '../../ui/ui.dart';
import 'theme_controller.dart';

/// 全局自定义动画预设：保存多套与主题无关的动画方案。
///
/// 虚拟预设「当前主题」不落盘，动态读取当前主题的动效；两个通用内置预设
/// 由 [builtInMotionPresets] 提供，也不落盘；其余自定义预设一个预设一个
/// `<support>/motion-presets/<id>.json` 文件。
///
/// 每个主题单独记住自己绑定的预设：`<support>/motion-presets.json`（v3）
/// 保存 `bindings`（主题 id → 预设 id）；没有绑定的主题默认跟随「当前主题」。
class MotionPresetStore extends ChangeNotifier {
  MotionPresetStore({required this.files});

  static const themePresetId = 'theme';
  static const reservedPresetName = '当前主题';

  final AppFiles files;

  final List<MotionPreset> _presets = [];
  final Map<String, String> _customFiles = {};
  final Map<String, String> _bindings = {};
  String _activeThemeId = ThemeController.defaultDayThemeId;
  bool _disposed = false;

  /// 自定义预设。
  List<MotionPreset> get presets => List.unmodifiable(_presets);

  /// 两个通用内置预设（只读，不可编辑 / 删除）。
  List<MotionPreset> get builtInPresets => builtInMotionPresets;

  /// 当前生效主题 id；切换主题后由根节点同步到这里。
  String get activeThemeId => _activeThemeId;

  /// 主题 id → 预设 id；没有条目的主题跟随「当前主题」。
  Map<String, String> get bindings => Map.unmodifiable(_bindings);

  /// 某个主题绑定的预设 id；未绑定返回「当前主题」。
  String bindingFor(String themeId) => _bindings[themeId] ?? themePresetId;

  /// 当前生效主题对应的选中预设 id。
  String get selectedId {
    final bound = _bindings[_activeThemeId];
    if (bound == null || bound == themePresetId) return themePresetId;
    if (presetById(bound) == null) return themePresetId;
    return bound;
  }

  bool get followsTheme => selectedId == themePresetId;

  /// 切换当前生效主题；只改变查表键，不修改各主题各自的绑定。
  void activateTheme(String themeId) {
    if (themeId.isEmpty || themeId == _activeThemeId) return;
    _activeThemeId = themeId;
    if (!_disposed) notifyListeners();
  }

  /// 清除某个主题的绑定（导入 / 新建 / 覆盖或删除主题时调用）。
  Future<void> clearThemeBinding(String themeId) async {
    if (_bindings.remove(themeId) == null) return;
    if (!_disposed) notifyListeners();
    await _persistState();
  }

  bool isBuiltInPreset(String id) =>
      builtInMotionPresets.any((preset) => preset.id == id);

  MotionPreset? _findCustom(String id) {
    for (final preset in _presets) {
      if (preset.id == id) return preset;
    }
    return null;
  }

  MotionPreset? _findBuiltIn(String id) {
    for (final preset in builtInMotionPresets) {
      if (preset.id == id) return preset;
    }
    return null;
  }

  /// 当前选中的自定义预设；选「当前主题」或内置预设时为 null。
  MotionPreset? get selectedCustomPreset {
    final id = selectedId;
    if (id == themePresetId) return null;
    return _findCustom(id);
  }

  /// 当前选中的通用内置预设；不是内置预设时为 null。
  MotionPreset? get selectedBuiltInPreset {
    final id = selectedId;
    if (id == themePresetId) return null;
    return _findBuiltIn(id);
  }

  /// 全局生效的预设；null 表示跟随当前主题。
  MotionPreset? get activePreset =>
      selectedCustomPreset ?? selectedBuiltInPreset;

  /// 按 id 查找预设（内置或自定义）。
  MotionPreset? presetById(String id) {
    if (id == themePresetId) return null;
    return _findCustom(id) ?? _findBuiltIn(id);
  }

  String _normalizeName(String value) => value.trim().toLowerCase();

  /// 校验自定义预设名称；返回错误文案，null 表示可用。
  String? nameError(String name, {String? exceptId}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '名称不能为空';
    final normalized = _normalizeName(trimmed);
    if (normalized == _normalizeName(reservedPresetName)) {
      return '「$reservedPresetName」是内置预设名称';
    }
    for (final builtIn in builtInMotionPresets) {
      if (_normalizeName(builtIn.name) == normalized) {
        return '「${builtIn.name}」是内置预设名称';
      }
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

  Future<String> _presetDir() async =>
      '${await files.supportDir()}/motion-presets';

  String _safeId(String id) => id.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

  Future<void> _writePresetFile(
    MotionPreset preset, {
    bool updateMap = true,
  }) async {
    final dir = await _presetDir();
    final name = '${_safeId(preset.id)}.json';
    final path = '$dir/$name';
    await files.writeText(
      path,
      '${const JsonEncoder.withIndent('  ').convert(preset.toJson())}\n',
    );
    final previous = _customFiles[preset.id];
    if (previous != null && previous != name) {
      try {
        await files.deleteFile('$dir/$previous');
      } catch (_) {
        // 旧文件名清理失败不影响新文件
      }
    }
    if (updateMap) _customFiles[preset.id] = name;
  }

  Future<void> _loadPresetFiles() async {
    final binary = files is BinaryAppFiles ? files as BinaryAppFiles : null;
    if (binary == null) return;
    final dir = await _presetDir();
    List<String> names;
    try {
      names = await binary.listFiles(dir);
    } catch (_) {
      return;
    }
    names = names.where((name) => name.endsWith('.json')).toList()..sort();
    for (final name in names) {
      try {
        final text = await files.readText('$dir/$name');
        if (text == null || text.trim().isEmpty) continue;
        final preset = MotionPreset.fromJson(jsonDecode(text));
        if (preset == null || isBuiltInPreset(preset.id)) continue;
        if (_presets.any((item) => item.id == preset.id)) continue;
        _presets.add(preset);
        _customFiles[preset.id] = name;
      } catch (_) {
        // 损坏的预设文件跳过，不影响其他预设
      }
    }
  }

  Future<void> init({
    String activeThemeId = ThemeController.defaultDayThemeId,
  }) async {
    _activeThemeId = activeThemeId;
    var legacyPresets = <MotionPreset>[];
    var needsPersist = false;
    String? legacySelected;
    try {
      final raw = await files.readText(await _statePath());
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final version = decoded['version'];
          if (version == 3) {
            final rawBindings = decoded['bindings'];
            if (rawBindings is Map) {
              rawBindings.forEach((key, value) {
                if (key is! String || key.trim().isEmpty) return;
                if (value is! String || value.trim().isEmpty) return;
                _bindings[key.trim()] = value.trim();
              });
            }
          } else {
            final selected = decoded['selected'];
            if (selected is String && selected.isNotEmpty) {
              legacySelected = selected;
            }
          }
          final list = decoded['presets'];
          if (list is List) {
            // v1：所有预设内嵌在状态文件里，读取后拆成独立文件。
            final seen = <String>{};
            for (final item in list) {
              final preset = MotionPreset.fromJson(item);
              if (preset == null || !seen.add(preset.id)) continue;
              legacyPresets.add(preset);
            }
            needsPersist = true;
          }
          if (version != 3) needsPersist = true;
        }
      }
    } catch (_) {
      // 预设状态损坏时回到「当前主题」
      _bindings.clear();
      legacySelected = null;
    }

    await _loadPresetFiles();

    for (final preset in legacyPresets) {
      if (isBuiltInPreset(preset.id)) continue;
      if (_findCustom(preset.id) != null) continue;
      _presets.add(preset);
      try {
        await _writePresetFile(preset);
      } catch (_) {
        // 文件写入失败时仍保留内存预设
      }
    }

    // 旧版本允许同名；加载时自动加后缀、重写对应文件并持久化。
    final used = <String>{
      _normalizeName(reservedPresetName),
      for (final preset in builtInMotionPresets) _normalizeName(preset.name),
    };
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
        final renamed = preset.copyWith(name: candidate);
        _presets[index] = renamed;
        needsPersist = true;
        try {
          await _writePresetFile(renamed);
        } catch (_) {
          // 重写失败时仍保留新名称
        }
      }
    }

    final invalidBindings = _bindings.entries
        .where(
          (entry) =>
              entry.value == themePresetId || presetById(entry.value) == null,
        )
        .map((entry) => entry.key)
        .toList(growable: false);
    if (invalidBindings.isNotEmpty) {
      for (final themeId in invalidBindings) {
        _bindings.remove(themeId);
      }
      needsPersist = true;
    }
    if (legacySelected != null) {
      if (legacySelected != themePresetId &&
          presetById(legacySelected) != null) {
        _bindings[_activeThemeId] = legacySelected;
      }
      needsPersist = true;
    }
    if (!_disposed) notifyListeners();
    if (needsPersist) await _persistState();
  }

  Future<void> select(String id) async {
    if (id != themePresetId && presetById(id) == null) return;
    if (selectedId == id) return;
    if (id == themePresetId) {
      _bindings.remove(_activeThemeId);
    } else {
      _bindings[_activeThemeId] = id;
    }
    if (!_disposed) notifyListeners();
    await _persistState();
  }

  /// 生成一份未保存的草稿：复制当前选中预设的全部事件动画效果。
  ///
  /// 草稿不写入文件、不改变全局选中预设；保存时再调用 [savePreset]。
  MotionPreset newDraft({
    required String name,
    required AppMotion themeMotion,
  }) {
    final source = activePreset;
    final clips = snapshotMotionClipConfig(themeMotion, source: source);
    return MotionPreset(
      id: _nextId(),
      name: name.trim(),
      colorIndex: _nextColorIndex(),
      events: snapshotMotionEvents(themeMotion, source: source),
      clips: clips.clips,
      assignments: clips.assignments,
      bindings: clips.bindings,
    );
  }

  /// 保存草稿：写独立预设文件，已存在同 id 时覆盖，并设为全局选中预设。
  Future<bool> savePreset(MotionPreset preset) async {
    if (isBuiltInPreset(preset.id)) return false;
    if (nameError(preset.name, exceptId: preset.id) != null) return false;
    try {
      await _writePresetFile(preset);
    } catch (_) {
      return false;
    }
    final index = _presets.indexWhere((item) => item.id == preset.id);
    if (index >= 0) {
      _presets[index] = preset;
    } else {
      _presets.add(preset);
    }
    _bindings[_activeThemeId] = preset.id;
    if (!_disposed) notifyListeners();
    await _persistState();
    return true;
  }

  /// 复制当前选中预设的全部事件动画效果，新增一个自定义预设并选中。
  Future<MotionPreset?> createCopy({
    required String name,
    required AppMotion themeMotion,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    final preset = newDraft(name: trimmed, themeMotion: themeMotion);
    final saved = await savePreset(preset);
    return saved ? preset : null;
  }

  Future<bool> rename(String id, String name) async {
    final trimmed = name.trim();
    if (isBuiltInPreset(id)) return false;
    if (nameError(trimmed, exceptId: id) != null) return false;
    final index = _presets.indexWhere((preset) => preset.id == id);
    if (index < 0) return false;
    if (_presets[index].name == trimmed) return true;
    final next = _presets[index].copyWith(name: trimmed);
    try {
      await _writePresetFile(next);
    } catch (_) {
      return false;
    }
    _presets[index] = next;
    if (!_disposed) notifyListeners();
    return true;
  }

  Future<void> delete(String id) async {
    if (isBuiltInPreset(id)) return;
    final index = _presets.indexWhere((preset) => preset.id == id);
    if (index < 0) return;
    _presets.removeAt(index);
    final fileName = _customFiles.remove(id) ?? '${_safeId(id)}.json';
    try {
      await files.deleteFile('${await _presetDir()}/$fileName');
    } catch (_) {
      // 文件清理失败不影响删除预设
    }
    _bindings.removeWhere((_, presetId) => presetId == id);
    if (!_disposed) notifyListeners();
    await _persistState();
  }

  /// 修改某个预设里单个事件的档位或效果，返回更新后的配方。
  Future<MotionRecipe?> updateEvent({
    required String id,
    required MotionEvent event,
    required MotionEffectKind effect,
    required MotionTier tier,
    required AppMotion themeMotion,
  }) async {
    if (isBuiltInPreset(id)) return null;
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
    try {
      await _writePresetFile(next);
    } catch (_) {
      return null;
    }
    _presets[index] = next;
    if (!_disposed) notifyListeners();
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
    for (final preset in [...builtInMotionPresets, ..._presets]) {
      if (preset.colorIndex > maxIndex) maxIndex = preset.colorIndex;
    }
    return maxIndex + 1;
  }

  Future<void> _persistState() async {
    try {
      final bindings = <String, String>{
        for (final entry in _bindings.entries)
          if (entry.value != themePresetId) entry.key: entry.value,
      };
      await files.writeText(
        await _statePath(),
        jsonEncode({'version': 3, 'bindings': bindings}),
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
