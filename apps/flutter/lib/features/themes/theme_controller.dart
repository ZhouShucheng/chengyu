import 'dart:async';
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../capabilities/files/app_files.dart';
import '../../ui/ui.dart';

/// 默认主题模式：跟随系统 / 固定日间 / 固定夜间。
enum AppThemeMode {
  system,
  day,
  night;

  String get label => switch (this) {
    AppThemeMode.system => '跟随系统',
    AppThemeMode.day => '日间',
    AppThemeMode.night => '夜间',
  };

  static AppThemeMode parse(Object? raw) => switch ('${raw ?? ''}'.trim()) {
    'day' => AppThemeMode.day,
    'night' => AppThemeMode.night,
    _ => AppThemeMode.system,
  };
}

class ThemeInstallResult {
  const ThemeInstallResult.ok(
    this.message, [
    this.theme,
    this.warnings = const [],
  ]) : success = true;

  const ThemeInstallResult.error(this.message)
    : success = false,
      theme = null,
      warnings = const [];

  final bool success;
  final String message;
  final AppTheme? theme;
  final List<String> warnings;
}

class _ThemePackage {
  const _ThemePackage(this.palette, this.resources);

  final ThemePalette palette;
  final ThemeResources resources;
}

/// 单个颜色的覆盖状态：只影响对应的 token，不影响主题包本身。
class ThemeColorState {
  const ThemeColorState({required this.enabled, this.color});

  final bool enabled;

  /// 用户选的颜色；null 表示「跟随主题原色」。
  final Color? color;
}

/// 一个主题的强调色 / 字体色覆盖；没有条目表示关闭。
class ThemeOverrides {
  const ThemeOverrides({
    this.accent = const ThemeColorState(enabled: false),
    this.text = const ThemeColorState(enabled: false),
    this.roles = const {},
  });

  final ThemeColorState accent;
  final ThemeColorState text;

  /// 单独覆盖的颜色角色；未设置的角色跟随整体或主题原色。
  final Map<TextColorRole, Color> roles;

  bool get isEmpty =>
      !accent.enabled &&
      accent.color == null &&
      !text.enabled &&
      text.color == null &&
      roles.isEmpty;
}

/// 主题列表、默认模式、当前选择与 `.tooltheme` 导入 / 导出。
///
/// 主题包只包含 [ThemePalette] 与 [ThemeResources]：色板、尺寸、圆角、动效、
/// 图标映射，以及可选的字体 / 背景 / 预览图 / 图标位图；不执行任意样式。
class ThemeController extends ChangeNotifier {
  ThemeController({
    required this.files,
    List<AppTheme>? themes,
    this.onThemeInstalled,
    this.onThemeUninstalled,
  }) : _builtIn = themes == null ? builtInThemes : List.unmodifiable(themes) {
    _themes.addAll(_builtIn);
  }

  static const maxPackageBytes = 32 * 1024 * 1024;

  /// 默认日间 / 夜间主题 id。
  static const defaultDayThemeId = 'light';
  static const defaultNightThemeId = 'dark';

  /// 旧版本默认主题 id，仅用于迁移判断与兜底。
  static const legacyPixelThemeId = 'pixel';

  final AppFiles files;

  /// 导入 / 新建 / 覆盖主题成功后的通知（根节点用于清除该主题的动画预设绑定）。
  final FutureOr<void> Function(String themeId)? onThemeInstalled;

  /// 删除主题后的通知（根节点用于清理该主题的动画预设绑定）。
  final FutureOr<void> Function(String themeId)? onThemeUninstalled;

  final List<AppTheme> _builtIn;
  final List<AppTheme> _themes = [];
  final List<ThemePalette> _customPalettes = [];
  final Map<String, ThemeResources> _resources = {};

  /// 自定义主题 id → `<support>/themes/` 下的主题包文件名。
  final Map<String, String> _customFiles = {};
  final Set<String> _loadedFonts = {};

  /// 主题 id → 用户主题色覆盖；没有条目表示全部关闭。
  final Map<String, ThemeOverrides> _overrides = {};

  AppThemeMode _mode = AppThemeMode.system;
  String? _selectedId;
  String _dayThemeId = defaultDayThemeId;
  String _nightThemeId = defaultNightThemeId;
  bool _quickButtonVisible = true;
  Offset? _quickButtonPosition;

  /// 动画开关的显式设置：null 跟随系统，false 开启动画，true 关闭动画。
  bool? _reduceMotionOverride;
  bool _disposed = false;

  List<AppTheme> get themes => List.unmodifiable(_themes);

  List<AppTheme> get builtIns => List.unmodifiable(_builtIn);

  List<AppTheme> get customThemes =>
      _themes.where((theme) => !isBuiltIn(theme.id)).toList(growable: false);

  AppThemeMode get mode => _mode;

  /// 显式选中的主题 id；null 表示跟随「默认主题」模式。
  String? get selectedId => _selectedId;

  /// 默认解析时日间使用的主题 id，默认「浅色」。
  String get dayThemeId => _dayThemeId;

  /// 默认解析时夜间使用的主题 id，默认「深色」。
  String get nightThemeId => _nightThemeId;

  /// 日间主题（无效时回落到默认浅色）。
  AppTheme get dayTheme =>
      _find(_dayThemeId) ?? _find(defaultDayThemeId) ?? _themes.first;

  /// 夜间主题（无效时回落到默认深色）。
  AppTheme get nightTheme =>
      _find(_nightThemeId) ??
      _find(defaultNightThemeId) ??
      _find(defaultDayThemeId) ??
      _themes.first;

  bool get quickButtonVisible => _quickButtonVisible;

  /// 快捷主题按钮的归一化位置（0–1）；null 表示默认右下角。
  Offset? get quickButtonPosition => _quickButtonPosition;

  /// 动画开关的显式设置：null 跟随系统，false 开启动画，true 关闭动画。
  bool? get reduceMotionOverride => _reduceMotionOverride;

  /// 自定义主题行显示的名称；没有显式选择时为「未启用」。
  String get selectedName =>
      _selectedId == null ? '未启用' : (_find(_selectedId!)?.name ?? '未启用');

  bool isBuiltIn(String id) => _builtIn.any((theme) => theme.id == id);

  /// 当前生效主题：显式选择优先，否则按模式解析默认日 / 夜主题绑定。
  AppTheme themeFor(Brightness platformBrightness) {
    final selected = _selectedId == null ? null : _find(_selectedId!);
    if (selected != null) return selected;
    final useNight = switch (_mode) {
      AppThemeMode.system => platformBrightness == Brightness.dark,
      AppThemeMode.day => false,
      AppThemeMode.night => true,
    };
    if (useNight) {
      return _find(_nightThemeId) ??
          _find(defaultNightThemeId) ??
          _find(defaultDayThemeId) ??
          _themes.first;
    }
    return _find(_dayThemeId) ?? _find(defaultDayThemeId) ?? _themes.first;
  }

  /// 无平台上下文时的解析（默认日间）；主要用于导出与测试。
  AppTheme get current => themeFor(Brightness.light);

  String get currentId => current.id;

  Future<void> init() async {
    final legacyCustom = <({ThemePalette palette, ThemeResources stored})>[];
    try {
      final raw = await files.readText(await _statePath());
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final custom = decoded['custom'];
          if (custom is List) {
            for (final item in custom) {
              if (item is! Map) continue;
              final paletteRaw = item['palette'] is Map
                  ? item['palette']
                  : item;
              final palette = _paletteFromJson(paletteRaw);
              if (palette == null) continue;
              legacyCustom.add((
                palette: palette,
                stored: ThemeResources.fromJson(item['resources'] ?? item),
              ));
            }
          }
          _mode = AppThemeMode.parse(decoded['mode']);
          final dayTheme = decoded['dayTheme'];
          if (dayTheme is String && dayTheme.trim().isNotEmpty) {
            _dayThemeId = dayTheme.trim();
          }
          final nightTheme = decoded['nightTheme'];
          if (nightTheme is String && nightTheme.trim().isNotEmpty) {
            _nightThemeId = nightTheme.trim();
          }
          _quickButtonVisible = decoded['quickButton'] != false;
          final quickX = decoded['quickButtonX'];
          final quickY = decoded['quickButtonY'];
          if (quickX is num &&
              quickY is num &&
              quickX.isFinite &&
              quickY.isFinite) {
            _quickButtonPosition = Offset(
              quickX.toDouble().clamp(0.0, 1.0),
              quickY.toDouble().clamp(0.0, 1.0),
            );
          }
          _reduceMotionOverride = decoded['reduceMotion'] is bool
              ? decoded['reduceMotion'] as bool
              : null;
          ThemeColorState? parseState(Object? raw) {
            if (raw is! Map) return null;
            final enabled = raw['enabled'] == true;
            final color = raw['color'] is String
                ? parseHexColor(raw['color'] as String)
                : null;
            if (!enabled && color == null) return null;
            return ThemeColorState(enabled: enabled, color: color);
          }

          final overrides = decoded['overrides'];
          if (overrides is Map) {
            overrides.forEach((key, value) {
              if (value is! Map) return;
              final id = '$key'.trim();
              if (id.isEmpty) return;
              final accent = parseState(value['accent']);
              var text = parseState(value['text']);
              final roles = <TextColorRole, Color>{};
              final rawRoles = value['roles'];
              if (rawRoles is Map) {
                rawRoles.forEach((roleKey, roleValue) {
                  TextColorRole? role;
                  for (final item in TextColorRole.values) {
                    if (item.name == '$roleKey') {
                      role = item;
                      break;
                    }
                  }
                  if (role == null || roleValue is! String) return;
                  final color = parseHexColor(roleValue);
                  if (color != null) roles[role] = color;
                });
              }
              // 旧数据只有 text 时 roles 为空；只有分级颜色时自动打开字体色。
              text ??= roles.isEmpty
                  ? null
                  : const ThemeColorState(enabled: true);
              if (accent == null && text == null && roles.isEmpty) return;
              _overrides[id] = ThemeOverrides(
                accent: accent ?? const ThemeColorState(enabled: false),
                text: text ?? const ThemeColorState(enabled: false),
                roles: roles,
              );
            });
          } else {
            // v4 只有 accents；自动迁移到 overrides.<id>.accent。
            final accents = decoded['accents'];
            if (accents is Map) {
              accents.forEach((key, value) {
                final state = parseState(value);
                if (state == null) return;
                final id = '$key'.trim();
                if (id.isEmpty) return;
                _overrides[id] = ThemeOverrides(accent: state);
              });
            }
          }
          final selected = decoded['selected'];
          final legacy = decoded['current'];
          if (selected is String && selected.isNotEmpty) {
            _selectedId = selected;
          } else if (legacy is String &&
              legacy.isNotEmpty &&
              legacy != legacyPixelThemeId) {
            _selectedId = legacy;
          }
        }
      }
    } catch (_) {
      // 主题状态损坏时回到默认主题
    }

    // 自定义主题按「一个主题一个 .tooltheme 文件」存放在 themes/ 目录。
    await _loadThemeFiles();

    // 旧版 themes.json 的 custom 字段（内嵌色板 + 资源目录）迁移成独立文件。
    final hadLegacyCustom = legacyCustom.isNotEmpty;
    var migrated = false;
    for (final entry in legacyCustom) {
      if (_customPalettes.any((item) => item.id == entry.palette.id)) {
        continue;
      }
      try {
        final resources = await _readResources(entry.palette.id, entry.stored);
        await _writeThemeFile(entry.palette, resources);
        _addCustom(entry.palette);
        _resources[entry.palette.id] = resources;
        try {
          await files.deleteDir(
            '${await _themesRoot()}/${_safeId(entry.palette.id)}',
          );
        } catch (_) {
          // 旧资源目录清理失败不影响迁移后的主题文件
        }
        migrated = true;
      } catch (_) {
        // 单个旧主题迁移失败时跳过，保留其余主题
      }
    }

    _rebuildThemes();
    for (final palette in _customPalettes) {
      await _loadFont(
        palette,
        _resources[palette.id] ?? const ThemeResources(),
      );
    }
    var needsPersist = migrated || hadLegacyCustom;
    if (_selectedId != null && _find(_selectedId!) == null) {
      _selectedId = null;
      needsPersist = true;
    }
    if (_find(_dayThemeId) == null) {
      _dayThemeId = defaultDayThemeId;
      needsPersist = true;
    }
    if (_find(_nightThemeId) == null) {
      _nightThemeId = defaultNightThemeId;
      needsPersist = true;
    }
    if (!_disposed) notifyListeners();
    if (needsPersist) await _persist();
  }

  Future<void> _loadThemeFiles() async {
    final binary = files is BinaryAppFiles ? files as BinaryAppFiles : null;
    if (binary == null) return;
    final root = await _themesRoot();
    List<String> names;
    try {
      names = await binary.listFiles(root);
    } catch (_) {
      return;
    }
    names = names.where((name) => name.endsWith('.tooltheme')).toList()..sort();
    for (final name in names) {
      try {
        final bytes = await binary.readBytes('$root/$name');
        if (bytes == null || bytes.isEmpty) continue;
        final package = _readPackageBytes(bytes);
        if (package == null) continue;
        var palette = package.palette;
        if (isBuiltIn(palette.id)) {
          palette = _copyWithId(palette, '${palette.id}-custom');
        }
        _addCustom(palette);
        _resources[palette.id] = package.resources;
        _customFiles[palette.id] = name;
      } catch (_) {
        // 损坏或不合法的主题文件跳过，不影响其他主题
      }
    }
  }

  Future<void> setMode(AppThemeMode value) async {
    // 选择默认模式即取消显式主题选择，让「默认主题」重新生效。
    if (_mode == value && _selectedId == null) return;
    _mode = value;
    _selectedId = null;
    notifyListeners();
    await _persist();
  }

  /// 设置默认解析的日间主题；不会改变显式选择的当前主题。
  Future<void> setDayTheme(String id) async {
    if (_find(id) == null || _dayThemeId == id) return;
    _dayThemeId = id;
    notifyListeners();
    await _persist();
  }

  /// 设置默认解析的夜间主题；不会改变显式选择的当前主题。
  Future<void> setNightTheme(String id) async {
    if (_find(id) == null || _nightThemeId == id) return;
    _nightThemeId = id;
    notifyListeners();
    await _persist();
  }

  Future<void> setQuickButtonVisible(bool value) async {
    if (_quickButtonVisible == value) return;
    _quickButtonVisible = value;
    notifyListeners();
    await _persist();
  }

  /// 保存快捷主题按钮的归一化位置；再次传入相同位置不会重复落盘。
  Future<void> setQuickButtonPosition(Offset value) async {
    final normalized = Offset(
      value.dx.clamp(0.0, 1.0),
      value.dy.clamp(0.0, 1.0),
    );
    if (_quickButtonPosition == normalized) return;
    _quickButtonPosition = normalized;
    notifyListeners();
    await _persist();
  }

  /// 设置「减少动画」；传 null 恢复跟随系统。
  Future<void> setReduceMotion(bool? value) async {
    if (_reduceMotionOverride == value) return;
    _reduceMotionOverride = value;
    notifyListeners();
    await _persist();
  }

  static const _emptyOverrides = ThemeOverrides();

  /// 某个主题的强调色 / 字体色状态；没有配置时都返回关闭。
  ThemeColorState accentStateFor(String id) =>
      (_overrides[id] ?? _emptyOverrides).accent;

  ThemeColorState textStateFor(String id) =>
      (_overrides[id] ?? _emptyOverrides).text;

  /// 某个主题单独覆盖的颜色角色；总开关关闭时仍保留这些值。
  Map<TextColorRole, Color> textRoleOverridesFor(String id) =>
      Map.unmodifiable((_overrides[id] ?? _emptyOverrides).roles);

  /// 当前实际生效的分级颜色；总开关关闭或该角色未设置时返回 null。
  Color? textRoleOverrideFor(String id, TextColorRole role) {
    if (!textStateFor(id).enabled) return null;
    return (_overrides[id] ?? _emptyOverrides).roles[role];
  }

  /// 当前实际生效的覆盖色；null 表示使用主题原色。
  Color? accentOverrideFor(String id) {
    final state = accentStateFor(id);
    return state.enabled ? state.color : null;
  }

  Color? textOverrideFor(String id) {
    final state = textStateFor(id);
    return state.enabled ? state.color : null;
  }

  Future<void> setAccentEnabled(String id, bool enabled) async {
    final current = accentStateFor(id);
    if (current.enabled == enabled) return;
    await _applyOverride(
      id,
      accent: ThemeColorState(enabled: enabled, color: current.color),
    );
  }

  /// 选颜色即视为启用；颜色只存在本机，不写回主题包。
  Future<void> setAccentColor(String id, Color color) async {
    final current = accentStateFor(id);
    if (current.enabled && current.color?.toARGB32() == color.toARGB32()) {
      return;
    }
    await _applyOverride(
      id,
      accent: ThemeColorState(enabled: true, color: color),
    );
  }

  /// 回到主题原色：删除强调色覆盖并关闭开关。
  Future<void> resetAccent(String id) =>
      _applyOverride(id, accent: const ThemeColorState(enabled: false));

  Future<void> setTextEnabled(String id, bool enabled) async {
    final current = textStateFor(id);
    if (current.enabled == enabled) return;
    await _applyOverride(
      id,
      text: ThemeColorState(enabled: enabled, color: current.color),
    );
  }

  /// 整体字体色；label / muted / disabled 由 token 层派生。
  Future<void> setTextColor(String id, Color color) async {
    final current = textStateFor(id);
    if (current.enabled && current.color?.toARGB32() == color.toARGB32()) {
      return;
    }
    await _applyOverride(
      id,
      text: ThemeColorState(enabled: true, color: color),
    );
  }

  /// 恢复全部字体色：整体色、分级颜色与总开关一起清除。
  Future<void> resetText(String id) => _applyOverride(
    id,
    text: const ThemeColorState(enabled: false),
    textRoles: const {},
  );

  /// 单独覆盖某一级；选色即打开「字体色」总开关。
  Future<void> setTextRoleColor(
    String id,
    TextColorRole role,
    Color color,
  ) async {
    final current = _overrides[id] ?? _emptyOverrides;
    if (current.text.enabled &&
        current.roles[role]?.toARGB32() == color.toARGB32()) {
      return;
    }
    await _applyOverride(
      id,
      text: current.text.enabled
          ? current.text
          : ThemeColorState(enabled: true, color: current.text.color),
      textRoles: {...current.roles, role: color},
    );
  }

  /// 让某一级回到「跟随整体」，保留其他分级与整体色。
  Future<void> resetTextRole(String id, TextColorRole role) async {
    final current = _overrides[id] ?? _emptyOverrides;
    if (!current.roles.containsKey(role)) return;
    final roles = Map<TextColorRole, Color>.from(current.roles)..remove(role);
    await _applyOverride(id, textRoles: roles);
  }

  // 取色浮层实时预览：先只改内存并通知，关闭时由 commitColorPreview 一次性落盘。

  void previewAccentColor(String id, Color color) => unawaited(
    _applyOverride(
      id,
      accent: ThemeColorState(enabled: true, color: color),
      persist: false,
    ),
  );

  void previewTextColor(String id, Color color) => unawaited(
    _applyOverride(
      id,
      text: ThemeColorState(enabled: true, color: color),
      persist: false,
    ),
  );

  void previewTextRoleColor(String id, TextColorRole role, Color color) {
    final current = _overrides[id] ?? _emptyOverrides;
    unawaited(
      _applyOverride(
        id,
        text: current.text.enabled
            ? current.text
            : ThemeColorState(enabled: true, color: current.text.color),
        textRoles: {...current.roles, role: color},
        persist: false,
      ),
    );
  }

  void previewResetAccent(String id) => unawaited(
    _applyOverride(
      id,
      accent: const ThemeColorState(enabled: false),
      persist: false,
    ),
  );

  void previewResetText(String id) => unawaited(
    _applyOverride(
      id,
      text: const ThemeColorState(enabled: false),
      textRoles: const {},
      persist: false,
    ),
  );

  void previewResetTextRole(String id, TextColorRole role) {
    final current = _overrides[id] ?? _emptyOverrides;
    final roles = Map<TextColorRole, Color>.from(current.roles)..remove(role);
    unawaited(_applyOverride(id, textRoles: roles, persist: false));
  }

  Future<void> commitColorPreview() => _persist();

  Future<void> _applyOverride(
    String id, {
    ThemeColorState? accent,
    ThemeColorState? text,
    Map<TextColorRole, Color>? textRoles,
    bool persist = true,
  }) async {
    final current = _overrides[id] ?? _emptyOverrides;
    final next = ThemeOverrides(
      accent: accent ?? current.accent,
      text: text ?? current.text,
      roles: textRoles ?? current.roles,
    );
    if (next.isEmpty) {
      if (_overrides.remove(id) == null) return;
    } else {
      _overrides[id] = next;
    }
    _rebuildThemes();
    notifyListeners();
    if (persist) await _persist();
  }

  /// 显式选择一个主题（内置或自定义），覆盖默认日夜主题。
  Future<void> select(String id) async {
    if (_find(id) == null || _selectedId == id) return;
    _selectedId = id;
    final theme = _find(id);
    if (theme is PaletteTheme) {
      await _loadFont(theme.palette, theme.resources);
    }
    notifyListeners();
    await _persist();
  }

  /// 清除显式选择，回到「默认主题」的日夜解析。
  Future<void> useDefault() async {
    if (_selectedId == null) return;
    _selectedId = null;
    notifyListeners();
    await _persist();
  }

  Future<ThemeInstallResult> installBytes(List<int> bytes) async {
    if (bytes.length > maxPackageBytes) {
      return const ThemeInstallResult.error('主题包超过 32 MB');
    }
    try {
      final package = _readPackageBytes(bytes);
      if (package == null) {
        return const ThemeInstallResult.error('主题格式不正确：需要 theme.json 或合法 JSON');
      }
      return await _installPalette(package.palette, package.resources);
    } catch (error) {
      return ThemeInstallResult.error('导入失败：$error');
    }
  }

  _ThemePackage? _readPackageBytes(List<int> bytes) {
    if (bytes.length >= 4 && bytes[0] == 0x50 && bytes[1] == 0x4b) {
      return _readZip(bytes);
    }
    final text = utf8.decode(bytes, allowMalformed: true);
    final raw = jsonDecode(text);
    final palette = _paletteFromJson(raw);
    if (palette == null) return null;
    return _ThemePackage(
      palette,
      _baseResources(raw) ?? const ThemeResources(),
    );
  }

  Future<ThemeInstallResult> installJson(String raw) async {
    try {
      final decoded = _decodeThemeJson(raw);
      final palette = _paletteFromJson(decoded);
      if (palette == null) {
        return const ThemeInstallResult.error('主题 JSON 缺少 id / name / colors');
      }
      return await _installPalette(
        palette,
        _baseResources(decoded) ?? const ThemeResources(),
      );
    } catch (error) {
      return ThemeInstallResult.error('导入失败：$error');
    }
  }

  /// 兼容直接粘贴整段 AI 回复：优先读取 ```json 代码块，其次提取大括号对象。
  Object? _decodeThemeJson(String raw) {
    final text = raw.trim();
    final candidates = <String>[];
    final fence = RegExp(r'```(?:json)?\s*([\s\S]*?)```', caseSensitive: false);
    for (final match in fence.allMatches(text)) {
      final inner = match.group(1)?.trim();
      if (inner != null && inner.isNotEmpty) candidates.add(inner);
    }
    if (text.isNotEmpty) candidates.add(text);
    final open = text.indexOf('{');
    final close = text.lastIndexOf('}');
    if (open >= 0 && close > open) {
      candidates.add(text.substring(open, close + 1));
    }
    for (final candidate in candidates) {
      try {
        return jsonDecode(candidate);
      } catch (_) {
        // 尝试下一个候选片段
      }
    }
    throw const FormatException('不是合法的 JSON');
  }

  Future<ThemeInstallResult> _installPalette(
    ThemePalette palette,
    ThemeResources resources,
  ) async {
    final targetId = isBuiltIn(palette.id)
        ? '${palette.id}-custom'
        : palette.id;
    final target = targetId == palette.id
        ? palette
        : _copyWithId(palette, targetId);
    final index = _customPalettes.indexWhere((item) => item.id == targetId);
    final existing = index >= 0;
    if (existing) {
      _customPalettes[index] = target;
    } else {
      _customPalettes.add(target);
    }
    await _writeThemeFile(target, resources);
    _resources[target.id] = resources;
    await _loadFont(target, resources);
    _rebuildThemes();
    _selectedId = target.id;
    try {
      await Future.sync(() => onThemeInstalled?.call(target.id));
    } catch (_) {
      // 绑定清理失败不阻断主题导入
    }
    notifyListeners();
    await _persist();
    final warnings = _contrastWarnings(target);
    final baseMessage = existing
        ? '已覆盖「${target.name}」'
        : '已导入「${target.name}」';
    final withResources = '$baseMessage${_resourceSummary(resources)}';
    final message = warnings.isEmpty
        ? withResources
        : '$withResources（${warnings.join('、')}）';
    return ThemeInstallResult.ok(message, current, warnings);
  }

  /// 导入结果里显示识别到的资源，便于确认 SVG / 位图是否真的读进来了。
  String _resourceSummary(ThemeResources resources) {
    final parts = <String>[];
    if (resources.backgroundSvgBytes != null) {
      parts.add('背景 SVG');
    } else if (resources.backgroundBytes != null) {
      parts.add('背景图');
    }
    if (resources.previewSvgBytes != null) {
      parts.add('预览 SVG');
    } else if (resources.previewBytes != null) {
      parts.add('预览图');
    }
    final icons = resources.iconSvgBytes.length + resources.iconBytes.length;
    if (icons > 0) parts.add('图标 $icons');
    if (resources.fontBytes != null) parts.add('字体');
    return parts.isEmpty ? '' : '（${parts.join(' · ')}）';
  }

  Future<void> uninstall(String id) async {
    final index = _customPalettes.indexWhere((palette) => palette.id == id);
    if (index < 0) return;
    _customPalettes.removeAt(index);
    _resources.remove(id);
    _overrides.remove(id);
    final fileName = _customFiles.remove(id) ?? '${_safeId(id)}.tooltheme';
    try {
      final root = await _themesRoot();
      await files.deleteFile('$root/$fileName');
      await files.deleteDir('$root/${_safeId(id)}');
    } catch (_) {
      // 主题文件清理失败不影响删除主题
    }
    _rebuildThemes();
    if (_selectedId == id) _selectedId = null;
    if (_dayThemeId == id) _dayThemeId = defaultDayThemeId;
    if (_nightThemeId == id) _nightThemeId = defaultNightThemeId;
    try {
      await Future.sync(() => onThemeUninstalled?.call(id));
    } catch (_) {
      // 绑定清理失败不阻断主题删除
    }
    notifyListeners();
    await _persist();
  }

  /// 导出指定主题（默认当前生效主题）为 `.tooltheme`（zip，含资源）。
  Future<List<int>> exportBytes({AppTheme? theme}) async {
    final target = theme ?? current;
    final palette = target is PaletteTheme ? target.palette : pixelDarkPalette;
    final resources = target is PaletteTheme
        ? target.resources
        : const ThemeResources();
    return _encodePackage(palette, resources);
  }

  List<int> _encodePackage(ThemePalette palette, ThemeResources resources) {
    final json = palette.toJson()..addAll(resources.toJson());
    final payload = utf8.encode(jsonEncode(json));
    final archive = Archive()
      ..addFile(ArchiveFile('theme.json', payload.length, payload));
    void add(String? name, Uint8List? bytes) {
      if (name == null || bytes == null || bytes.isEmpty) return;
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }

    add(resources.fontFile, resources.fontBytes);
    add(resources.backgroundFile, resources.backgroundBytes);
    add(resources.backgroundFile, resources.backgroundSvgBytes);
    add(resources.previewFile, resources.previewBytes);
    add(resources.previewFile, resources.previewSvgBytes);
    for (final entry in resources.iconBytes.entries) {
      add(resources.iconFiles[entry.key], entry.value);
    }
    for (final entry in resources.iconSvgBytes.entries) {
      add(resources.iconFiles[entry.key], entry.value);
    }
    return ZipEncoder().encode(archive) ?? const [];
  }

  static const _maxThemeZipEntries = 64;
  static const _maxThemeUncompressedBytes = 48 * 1024 * 1024;
  static const _maxThemeJsonBytes = 2 * 1024 * 1024;

  int? _zipEntryCount(List<int> bytes) {
    if (bytes.length < 22) return null;
    final min = bytes.length - 22 - 65535 < 0 ? 0 : bytes.length - 22 - 65535;
    for (var index = bytes.length - 22; index >= min; index -= 1) {
      if (bytes[index] != 0x50 ||
          bytes[index + 1] != 0x4b ||
          bytes[index + 2] != 0x05 ||
          bytes[index + 3] != 0x06) {
        continue;
      }
      final disk = bytes[index + 4] | (bytes[index + 5] << 8);
      final cdDisk = bytes[index + 6] | (bytes[index + 7] << 8);
      final onDisk = bytes[index + 8] | (bytes[index + 9] << 8);
      final total = bytes[index + 10] | (bytes[index + 11] << 8);
      final cdSize =
          bytes[index + 12] |
          (bytes[index + 13] << 8) |
          (bytes[index + 14] << 16) |
          (bytes[index + 15] << 24);
      final cdOffset =
          bytes[index + 16] |
          (bytes[index + 17] << 8) |
          (bytes[index + 18] << 16) |
          (bytes[index + 19] << 24);
      if (disk != 0 ||
          cdDisk != 0 ||
          onDisk != total ||
          total == 0xffff ||
          cdSize == 0xffffffff ||
          cdOffset == 0xffffffff ||
          cdOffset + cdSize > bytes.length) {
        return null;
      }
      return total;
    }
    return null;
  }

  List<int>? _readZipEntry(ZipFile file, int declaredSize, int maxBytes) {
    if (declaredSize < 0 || declaredSize > maxBytes) return null;
    final raw = file.rawContent;
    if (raw == null) return null;
    final method = file.compressionMethod;
    if (method == ZipFile.zipCompressionStore) {
      final content = raw.toUint8List();
      return content.length == declaredSize ? content : null;
    }
    if (method != ZipFile.zipCompressionDeflate) return null;
    try {
      final output = _BoundedOutputStream(maxBytes);
      Inflate.stream(InputStream(raw.toUint8List()), output);
      final content = output.getBytes();
      return content.length == declaredSize ? content : null;
    } catch (_) {
      return null;
    }
  }

  _ThemePackage? _readZip(List<int> bytes) {
    final count = _zipEntryCount(bytes);
    if (count == null || count > _maxThemeZipEntries) return null;
    ZipDirectory directory;
    try {
      directory = ZipDirectory.read(InputStream(bytes));
    } catch (_) {
      return null;
    }
    if (directory.fileHeaders.length > _maxThemeZipEntries) return null;
    var remaining = _maxThemeUncompressedBytes;
    Map? theme;
    final entries = <String, List<int>>{};
    for (final header in directory.fileHeaders) {
      final file = header.file;
      if (file == null) return null;
      if ((header.generalPurposeBitFlag & 0x1) != 0) return null;
      final name = header.filename.replaceAll('\\', '/');
      var isFile = !name.endsWith('/');
      if ((header.versionMadeBy >> 8) == 3) {
        final mode = ((header.externalFileAttributes ?? 0) >> 16) & 0xf000;
        if (mode == 0xa000) return null;
        isFile = mode == 0x8000 || mode == 0;
      }
      if (!isFile) continue;
      final isTheme = name == 'theme.json';
      if (!isTheme && _safePath(name) == null) continue;
      final declared = header.uncompressedSize;
      if (declared == null || declared < 0 || declared > remaining) return null;
      if (isTheme && declared > _maxThemeJsonBytes) return null;
      if (!isTheme && entries.containsKey(name)) continue;
      final content = _readZipEntry(file, declared, remaining);
      if (content == null) return null;
      remaining -= content.length;
      if (isTheme) {
        try {
          final decoded = jsonDecode(utf8.decode(content));
          if (decoded is Map) theme = decoded;
        } catch (_) {
          return null;
        }
      } else {
        entries[name] = content;
      }
    }
    if (theme == null) return null;
    final palette = _paletteFromJson(theme);
    if (palette == null) return null;
    return _ThemePackage(
      palette,
      _resourcesFromEntries(theme, entries, _baseResources(theme)),
    );
  }

  ThemeResources _resourcesFromEntries(
    Map theme,
    Map<String, List<int>> entries,
    ThemeResources? base,
  ) {
    String? fileName(Object? value) {
      if (value is! String) return null;
      return _safePath(value.trim());
    }

    final fontFile = fileName(theme['font']) ?? base?.fontFile;
    final explicitBackground = fileName(theme['background']);
    final backgroundFile = explicitBackground ?? base?.backgroundFile;
    final previewFile =
        fileName(theme['preview']) ??
        base?.previewFile ??
        (entries.containsKey('preview.svg')
            ? 'preview.svg'
            : entries.containsKey('preview.png')
            ? 'preview.png'
            : entries.containsKey('preview.webp')
            ? 'preview.webp'
            : null);

    final iconFiles = <String, String>{...?base?.iconFiles};
    if (theme['iconFiles'] is Map) {
      (theme['iconFiles'] as Map).forEach((key, value) {
        final path = fileName(value);
        if (path != null) iconFiles['$key'] = path;
      });
    }
    for (final name in entries.keys) {
      final match = RegExp(
        r'^icons/([A-Za-z0-9_\-]+)\.(png|webp|jpg|jpeg|svg)$',
      ).firstMatch(name);
      if (match != null) iconFiles[match.group(1)!] = name;
    }

    Uint8List? bytes(String? name) {
      if (name == null) return null;
      final content = entries[name];
      return content == null ? null : Uint8List.fromList(content);
    }

    Uint8List? artBytes(String? name, {required bool svg}) {
      final content = bytes(name);
      if (content == null) return null;
      if (svg &&
          !isSafeThemeSvg(
            content,
            maxBytes: maxThemeSvgArtBytes,
            maxElements: maxThemeSvgArtElements,
          )) {
        throw FormatException('${name!} 不是安全的静态 SVG');
      }
      return content;
    }

    final fontBytes = bytes(fontFile) ?? base?.fontBytes;
    final backgroundIsSvg = (backgroundFile ?? '').toLowerCase().endsWith(
      '.svg',
    );
    final previewIsSvg = (previewFile ?? '').toLowerCase().endsWith('.svg');
    final explicitPreview = fileName(theme['preview']);
    final backgroundBytes = backgroundIsSvg
        ? null
        : bytes(backgroundFile) ?? base?.backgroundBytes;
    final backgroundSvgBytes = backgroundIsSvg
        ? artBytes(backgroundFile, svg: true) ?? base?.backgroundSvgBytes
        : explicitBackground != null
        ? null
        : base?.backgroundSvgBytes;
    final previewBytes = previewIsSvg
        ? null
        : bytes(previewFile) ?? base?.previewBytes;
    final previewSvgBytes = previewIsSvg
        ? artBytes(previewFile, svg: true) ?? base?.previewSvgBytes
        : explicitPreview != null
        ? null
        : base?.previewSvgBytes;
    final iconBytes = <String, Uint8List>{...?base?.iconBytes};
    final iconSvgBytes = <String, Uint8List>{...?base?.iconSvgBytes};
    for (final entry in iconFiles.entries) {
      final content = bytes(entry.value);
      if (content == null) continue;
      if (entry.value.toLowerCase().endsWith('.svg')) {
        if (!isSafeThemeSvg(content)) {
          throw FormatException('图标 ${entry.value} 不是安全的静态 SVG');
        }
        iconSvgBytes[entry.key] = content;
      } else {
        iconBytes[entry.key] = content;
      }
    }

    return ThemeResources(
      fontFile: fontFile,
      fontBytes: fontBytes,
      backgroundFile: backgroundFile,
      backgroundBytes: backgroundBytes,
      backgroundSvgBytes: backgroundSvgBytes,
      previewFile: previewFile,
      previewBytes: previewBytes,
      previewSvgBytes: previewSvgBytes,
      iconFiles: iconFiles,
      iconBytes: iconBytes,
      iconSvgBytes: iconSvgBytes,
    );
  }

  ThemePalette? _paletteFromJson(Object? raw) {
    if (raw is! Map) return null;
    final baseId = '${raw['extends'] ?? ''}'.trim();
    ThemePalette? base;
    if (baseId.isNotEmpty) {
      base = _paletteById(baseId);
      if (base == null) {
        throw FormatException('extends 指向不存在的主题「$baseId」');
      }
    }
    return ThemePalette.fromJson(raw, base: base);
  }

  ThemePalette? _paletteById(String id) {
    for (final theme in [..._builtIn, ..._customPalettes]) {
      if (theme is PaletteTheme && theme.palette.id == id) {
        return theme.palette;
      }
    }
    return null;
  }

  ThemeResources? _baseResources(Object? raw) {
    if (raw is! Map) return null;
    final baseId = '${raw['extends'] ?? ''}'.trim();
    if (baseId.isEmpty) return null;
    return _resources[baseId];
  }

  ThemePalette _copyWithId(ThemePalette palette, String id) => ThemePalette(
    id: id,
    name: palette.name,
    page: palette.page,
    pageDot: palette.pageDot,
    panel: palette.panel,
    panelDot: palette.panelDot,
    sunk: palette.sunk,
    sunkDot: palette.sunkDot,
    frame: palette.frame,
    shade: palette.shade,
    accent: palette.accent,
    accentDark: palette.accentDark,
    success: palette.success,
    danger: palette.danger,
    text: palette.text,
    muted: palette.muted,
    label: palette.label,
    icon: palette.icon,
    field: palette.field,
    fieldDot: palette.fieldDot,
    focus: palette.focus,
    family: palette.family,
    cell: palette.cell,
    border: palette.border,
    shadow: palette.shadow,
    dense: palette.dense,
    fontScale: palette.fontScale,
    kind: palette.kind,
    radius: palette.radius,
    flat: palette.flat,
    extraColors: palette.extraColors,
    radii: palette.radii,
    metrics: palette.metrics,
    motion: palette.motion,
    motionEffects: palette.motionEffects,
    backgroundMotion: palette.backgroundMotion,
    icons: palette.icons,
    iconTint: palette.iconTint,
    homeShapes: palette.homeShapes,
    author: palette.author,
    license: palette.license,
    source: palette.source,
  );

  /// 对比度只做提示，不阻止导入；用户仍可以选择低对比主题。
  List<String> _contrastWarnings(ThemePalette palette) {
    final tokens = buildTokens(palette);
    double ratio(Color a, Color b) {
      final la = a.computeLuminance();
      final lb = b.computeLuminance();
      final hi = la > lb ? la : lb;
      final lo = la > lb ? lb : la;
      return (hi + 0.05) / (lo + 0.05);
    }

    final checks = <String, (Color, Color)>{
      '正文 / 页面': (tokens.colors.text, tokens.colors.page),
      '次要文字 / 页面': (tokens.colors.muted, tokens.colors.page),
      '强调色前景': (tokens.colors.onAccent, tokens.colors.accent),
    };
    return [
      for (final entry in checks.entries)
        if (ratio(entry.value.$1, entry.value.$2) < 2.5) entry.key,
    ];
  }

  Future<String> _themesRoot() async => '${await files.supportDir()}/themes';

  String _safeId(String id) {
    final cleaned = id.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    if (cleaned.isEmpty) return '_';
    if (cleaned == '.' || cleaned == '..') {
      return cleaned.replaceAll('.', '_');
    }
    return cleaned;
  }

  String? _safePath(String value) {
    if (value.isEmpty || value.startsWith('/') || value.contains('\\')) {
      return null;
    }
    final segments = value.split('/');
    if (segments.any((segment) => segment.isEmpty || segment == '..')) {
      return null;
    }
    return value;
  }

  Future<void> _writeThemeFile(
    ThemePalette palette,
    ThemeResources resources,
  ) async {
    final root = await _themesRoot();
    final name = '${_safeId(palette.id)}.tooltheme';
    await files.writeBytes('$root/$name', _encodePackage(palette, resources));
    final previous = _customFiles[palette.id];
    if (previous != null && previous != name) {
      try {
        await files.deleteFile('$root/$previous');
      } catch (_) {
        // 旧文件名清理失败不影响新主题文件
      }
    }
    _customFiles[palette.id] = name;
  }

  Future<ThemeResources> _readResources(
    String id,
    ThemeResources stored,
  ) async {
    final binary = files is BinaryAppFiles ? files as BinaryAppFiles : null;
    if (binary == null) return stored;
    if (stored.fontFile == null &&
        stored.backgroundFile == null &&
        stored.previewFile == null &&
        stored.iconFiles.isEmpty) {
      return stored;
    }
    final root = '${await _themesRoot()}/${_safeId(id)}';
    Future<Uint8List?> read(String? name) async {
      if (name == null) return null;
      final bytes = await binary.readBytes('$root/$name');
      return bytes == null ? null : Uint8List.fromList(bytes);
    }

    Future<Uint8List?> artBytes(String? name, {required bool svg}) async {
      final bytes = await read(name);
      if (bytes == null) return null;
      if (svg &&
          !isSafeThemeSvg(
            bytes,
            maxBytes: maxThemeSvgArtBytes,
            maxElements: maxThemeSvgArtElements,
          )) {
        return null;
      }
      return bytes;
    }

    final backgroundIsSvg = (stored.backgroundFile ?? '')
        .toLowerCase()
        .endsWith('.svg');
    final previewIsSvg = (stored.previewFile ?? '').toLowerCase().endsWith(
      '.svg',
    );

    final icons = <String, Uint8List>{};
    final svgIcons = <String, Uint8List>{};
    for (final entry in stored.iconFiles.entries) {
      final bytes = await read(entry.value);
      if (bytes == null) continue;
      if (entry.value.toLowerCase().endsWith('.svg')) {
        if (!isSafeThemeSvg(bytes)) continue;
        svgIcons[entry.key] = bytes;
      } else {
        icons[entry.key] = bytes;
      }
    }
    return ThemeResources(
      fontFile: stored.fontFile,
      fontBytes: await read(stored.fontFile),
      backgroundFile: stored.backgroundFile,
      backgroundBytes: backgroundIsSvg
          ? null
          : await read(stored.backgroundFile),
      backgroundSvgBytes: backgroundIsSvg
          ? await artBytes(stored.backgroundFile, svg: true)
          : null,
      previewFile: stored.previewFile,
      previewBytes: previewIsSvg ? null : await read(stored.previewFile),
      previewSvgBytes: previewIsSvg
          ? await artBytes(stored.previewFile, svg: true)
          : null,
      iconFiles: stored.iconFiles,
      iconBytes: icons,
      iconSvgBytes: svgIcons,
    );
  }

  Future<void> _loadFont(ThemePalette palette, ThemeResources resources) async {
    final bytes = resources.fontBytes;
    if (bytes == null || bytes.isEmpty) return;
    if (!_loadedFonts.add(palette.family)) return;
    try {
      final loader = FontLoader(palette.family)
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
    } catch (_) {
      _loadedFonts.remove(palette.family);
    }
  }

  void _addCustom(ThemePalette palette) {
    _customPalettes.removeWhere((item) => item.id == palette.id);
    _customPalettes.add(palette);
  }

  void _rebuildThemes() {
    _themes
      ..clear()
      ..addAll(_builtIn.map(_withOverrides))
      ..addAll(
        _customPalettes.map(
          (palette) => _withOverrides(
            PaletteTheme(
              palette,
              resources: _resources[palette.id] ?? const ThemeResources(),
            ),
          ),
        ),
      );
  }

  /// 把本机主题色套到主题上；palette 本身保持不变，导出仍是作者原色。
  AppTheme _withOverrides(AppTheme theme) {
    if (theme is! PaletteTheme) return theme;
    final accent = accentOverrideFor(theme.id);
    final text = textOverrideFor(theme.id);
    final roles = textStateFor(theme.id).enabled
        ? textRoleOverridesFor(theme.id)
        : const <TextColorRole, Color>{};
    if (accent == null && text == null && roles.isEmpty) return theme;
    return PaletteTheme(
      theme.palette,
      resources: theme.resources,
      accentOverride: accent,
      textOverride: text,
      textRoleOverrides: roles,
    );
  }

  AppTheme? _find(String id) {
    for (final theme in _themes) {
      if (theme.id == id) return theme;
    }
    return null;
  }

  Future<String> _statePath() async =>
      '${await files.supportDir()}/themes.json';

  Future<void> _persist() async {
    try {
      await files.writeText(
        await _statePath(),
        jsonEncode({
          'version': 10,
          'mode': _mode.name,
          'selected': _selectedId,
          'dayTheme': _dayThemeId,
          'nightTheme': _nightThemeId,
          'quickButton': _quickButtonVisible,
          'quickButtonX': _quickButtonPosition?.dx,
          'quickButtonY': _quickButtonPosition?.dy,
          'reduceMotion': _reduceMotionOverride,
          'overrides': {
            for (final entry in _overrides.entries)
              if (!entry.value.isEmpty)
                entry.key: {
                  if (entry.value.accent.enabled ||
                      entry.value.accent.color != null)
                    'accent': {
                      'enabled': entry.value.accent.enabled,
                      if (entry.value.accent.color != null)
                        'color': colorHex(entry.value.accent.color!),
                    },
                  if (entry.value.text.enabled ||
                      entry.value.text.color != null)
                    'text': {
                      'enabled': entry.value.text.enabled,
                      if (entry.value.text.color != null)
                        'color': colorHex(entry.value.text.color!),
                    },
                  if (entry.value.roles.isNotEmpty)
                    'roles': {
                      for (final role in entry.value.roles.entries)
                        role.key.name: colorHex(role.value),
                    },
                },
          },
        }),
      );
    } catch (_) {
      // 主题状态保存失败不影响当前会话
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// 限制解压输出的流，遇到压缩炸弹时在超过上限处立刻抛异常。
class _BoundedOutputStream extends OutputStream {
  _BoundedOutputStream(this.maxBytes) : super(size: 0);

  final int maxBytes;

  void _ensureCapacity(int extra) {
    if (length + extra > maxBytes) {
      throw const FormatException('主题包解压后过大');
    }
  }

  @override
  void writeByte(int value) {
    _ensureCapacity(1);
    super.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, [int? len]) {
    _ensureCapacity(len ?? bytes.length);
    super.writeBytes(bytes, len);
  }

  @override
  void writeInputStream(InputStreamBase stream) {
    _ensureCapacity(stream.length);
    super.writeInputStream(stream);
  }

  @override
  void writeUint16(int value) {
    _ensureCapacity(2);
    super.writeUint16(value);
  }

  @override
  void writeUint32(int value) {
    _ensureCapacity(4);
    super.writeUint32(value);
  }

  @override
  void writeUint64(int value) {
    _ensureCapacity(8);
    super.writeUint64(value);
  }
}
