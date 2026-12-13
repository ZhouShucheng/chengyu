import 'dart:async';
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';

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
  const ThemeInstallResult.ok(this.message, [this.theme]) : success = true;

  const ThemeInstallResult.error(this.message) : success = false, theme = null;

  final bool success;
  final String message;
  final AppTheme? theme;
}

/// 主题列表、默认模式、当前选择与 `.tooltheme` 导入 / 导出。
///
/// 主题包只包含 [ThemePalette] 色板配置（`theme.json`），不执行任意样式。
class ThemeController extends ChangeNotifier {
  ThemeController({required this.files, List<AppTheme>? themes})
    : _builtIn = themes == null ? builtInThemes : List.unmodifiable(themes) {
    _themes.addAll(_builtIn);
  }

  static const maxPackageBytes = 32 * 1024 * 1024;

  /// 默认日间 / 夜间主题 id。
  static const defaultDayThemeId = 'light';
  static const defaultNightThemeId = 'dark';

  /// 旧版本默认主题 id，仅用于迁移判断与兜底。
  static const legacyPixelThemeId = 'pixel';

  final AppFiles files;
  final List<AppTheme> _builtIn;
  final List<AppTheme> _themes = [];
  final List<ThemePalette> _customPalettes = [];

  AppThemeMode _mode = AppThemeMode.system;
  String? _selectedId;
  bool _quickButtonVisible = true;
  bool _disposed = false;

  List<AppTheme> get themes => List.unmodifiable(_themes);

  List<AppTheme> get builtIns => List.unmodifiable(_builtIn);

  List<AppTheme> get customThemes =>
      _themes.where((theme) => !isBuiltIn(theme.id)).toList(growable: false);

  AppThemeMode get mode => _mode;

  /// 显式选中的主题 id；null 表示跟随「默认主题」模式。
  String? get selectedId => _selectedId;

  bool get quickButtonVisible => _quickButtonVisible;

  /// 自定义主题行显示的名称；没有显式选择时为「未启用」。
  String get selectedName =>
      _selectedId == null ? '未启用' : (_find(_selectedId!)?.name ?? '未启用');

  bool isBuiltIn(String id) => _builtIn.any((theme) => theme.id == id);

  /// 当前生效主题：显式选择优先，否则按模式解析默认日 / 夜主题。
  AppTheme themeFor(Brightness platformBrightness) {
    final selected = _selectedId == null ? null : _find(_selectedId!);
    if (selected != null) return selected;
    final useNight = switch (_mode) {
      AppThemeMode.system => platformBrightness == Brightness.dark,
      AppThemeMode.day => false,
      AppThemeMode.night => true,
    };
    return _find(useNight ? defaultNightThemeId : defaultDayThemeId) ??
        _find(defaultDayThemeId) ??
        _themes.first;
  }

  /// 无平台上下文时的解析（默认日间）；主要用于导出与测试。
  AppTheme get current => themeFor(Brightness.light);

  String get currentId => current.id;

  Future<void> init() async {
    try {
      final raw = await files.readText(await _statePath());
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final custom = decoded['custom'];
          if (custom is List) {
            for (final item in custom) {
              final palette = ThemePalette.fromJson(item);
              if (palette != null) _addCustom(palette);
            }
          }
          _mode = AppThemeMode.parse(decoded['mode']);
          _quickButtonVisible = decoded['quickButton'] != false;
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
    _rebuildThemes();
    if (_selectedId != null && _find(_selectedId!) == null) {
      _selectedId = null;
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> setMode(AppThemeMode value) async {
    // 选择默认模式即取消显式主题选择，让「默认主题」重新生效。
    if (_mode == value && _selectedId == null) return;
    _mode = value;
    _selectedId = null;
    notifyListeners();
    await _persist();
  }

  Future<void> setQuickButtonVisible(bool value) async {
    if (_quickButtonVisible == value) return;
    _quickButtonVisible = value;
    notifyListeners();
    await _persist();
  }

  /// 显式选择一个主题（内置或自定义），覆盖默认日夜主题。
  Future<void> select(String id) async {
    if (_find(id) == null || _selectedId == id) return;
    _selectedId = id;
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
      ThemePalette? palette;
      if (bytes.length >= 4 && bytes[0] == 0x50 && bytes[1] == 0x4b) {
        palette = _readZip(bytes);
      } else {
        final text = utf8.decode(bytes, allowMalformed: true);
        palette = ThemePalette.fromJson(jsonDecode(text));
      }
      if (palette == null) {
        return const ThemeInstallResult.error('主题格式不正确：需要 theme.json 或合法 JSON');
      }
      return _installPalette(palette);
    } catch (error) {
      return ThemeInstallResult.error('导入失败：$error');
    }
  }

  Future<ThemeInstallResult> installJson(String raw) async {
    try {
      final palette = ThemePalette.fromJson(jsonDecode(raw.trim()));
      if (palette == null) {
        return const ThemeInstallResult.error('主题 JSON 缺少 id / name / colors');
      }
      return _installPalette(palette);
    } catch (error) {
      return ThemeInstallResult.error('导入失败：$error');
    }
  }

  ThemeInstallResult _installPalette(ThemePalette palette) {
    final existing = _customPalettes
        .where((item) => item.id == palette.id)
        .firstOrNull;
    var target = palette;
    if (existing == null && isBuiltIn(palette.id)) {
      target = _copyWithId(palette, '${palette.id}-custom');
    }
    if (existing != null) {
      final index = _customPalettes.indexWhere((item) => item.id == palette.id);
      _customPalettes[index] = target;
    } else {
      _customPalettes.add(target);
    }
    _rebuildThemes();
    _selectedId = target.id;
    notifyListeners();
    unawaited(_persist());
    return ThemeInstallResult.ok(
      existing == null ? '已导入「${target.name}」' : '已覆盖「${target.name}」',
      current,
    );
  }

  Future<void> uninstall(String id) async {
    final index = _customPalettes.indexWhere((palette) => palette.id == id);
    if (index < 0) return;
    _customPalettes.removeAt(index);
    _rebuildThemes();
    if (_selectedId == id) _selectedId = null;
    notifyListeners();
    await _persist();
  }

  /// 导出指定主题（默认当前生效主题）为 `.tooltheme`（zip，只含 theme.json）。
  Future<List<int>> exportBytes({AppTheme? theme}) async {
    final target = theme ?? current;
    final palette = target is PaletteTheme ? target.palette : pixelDarkPalette;
    final payload = utf8.encode(jsonEncode(palette.toJson()));
    final archive = Archive()
      ..addFile(ArchiveFile('theme.json', payload.length, payload));
    return ZipEncoder().encode(archive) ?? const [];
  }

  ThemePalette? _readZip(List<int> bytes) {
    final archive = ZipDecoder().decodeBytes(bytes, verify: true);
    if (archive.length > 32) return null;
    for (final file in archive) {
      if (!file.isFile) continue;
      if (file.name != 'theme.json') continue;
      final content = file.content;
      if (content is! List<int> || content.length > 2 * 1024 * 1024) {
        return null;
      }
      final decoded = jsonDecode(utf8.decode(content));
      return ThemePalette.fromJson(decoded);
    }
    return null;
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
  );

  void _addCustom(ThemePalette palette) {
    _customPalettes.removeWhere((item) => item.id == palette.id);
    _customPalettes.add(palette);
  }

  void _rebuildThemes() {
    _themes
      ..clear()
      ..addAll(_builtIn)
      ..addAll(_customPalettes.map(PaletteTheme.new));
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
          'version': 2,
          'mode': _mode.name,
          'selected': _selectedId,
          'quickButton': _quickButtonVisible,
          'custom': _customPalettes.map((palette) => palette.toJson()).toList(),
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
