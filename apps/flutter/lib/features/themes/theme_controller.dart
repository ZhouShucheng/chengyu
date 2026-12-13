import 'dart:async';
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';

import '../../capabilities/files/app_files.dart';
import '../../ui/ui.dart';

class ThemeInstallResult {
  const ThemeInstallResult.ok(this.message, [this.theme]) : success = true;

  const ThemeInstallResult.error(this.message) : success = false, theme = null;

  final bool success;
  final String message;
  final AppTheme? theme;
}

/// 主题列表、当前选择与 `.tooltheme` 安装 / 导出。
///
/// 主题包只包含 [ThemePalette] 色板配置（`theme.json`），不执行任意样式。
class ThemeController extends ChangeNotifier {
  ThemeController({required this.files, List<AppTheme>? themes})
    : _builtIn = themes == null ? builtInThemes : List.unmodifiable(themes) {
    _themes.addAll(_builtIn);
  }

  static const maxPackageBytes = 32 * 1024 * 1024;
  static const pixelThemeId = 'pixel';

  final AppFiles files;
  final List<AppTheme> _builtIn;
  final List<AppTheme> _themes = [];
  final List<ThemePalette> _customPalettes = [];

  String _currentId = pixelThemeId;
  bool _disposed = false;

  List<AppTheme> get themes => List.unmodifiable(_themes);
  String get currentId => _currentId;
  AppTheme get current => _find(_currentId) ?? _themes.first;
  bool isBuiltIn(String id) => _builtIn.any((theme) => theme.id == id);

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
          final id = decoded['current'];
          if (id is String && id.isNotEmpty) _currentId = id;
        }
      }
    } catch (_) {
      // 主题状态损坏时回到默认主题
    }
    _rebuildThemes();
    if (_find(_currentId) == null) _currentId = pixelThemeId;
    if (!_disposed) notifyListeners();
  }

  Future<void> select(String id) async {
    if (_find(id) == null || _currentId == id) return;
    _currentId = id;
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
      return ThemeInstallResult.error('安装失败：$error');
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
      return ThemeInstallResult.error('安装失败：$error');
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
    _currentId = target.id;
    notifyListeners();
    unawaited(_persist());
    return ThemeInstallResult.ok(
      existing == null ? '已安装「${target.name}」' : '已覆盖「${target.name}」',
      current,
    );
  }

  Future<void> uninstall(String id) async {
    final index = _customPalettes.indexWhere((palette) => palette.id == id);
    if (index < 0) return;
    _customPalettes.removeAt(index);
    _rebuildThemes();
    if (_currentId == id) _currentId = pixelThemeId;
    notifyListeners();
    await _persist();
  }

  /// 导出当前主题为 `.tooltheme`（zip，只含 theme.json）。
  Future<List<int>> exportBytes() async {
    final palette = current is PaletteTheme
        ? (current as PaletteTheme).palette
        : pixelDarkPalette;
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
          'version': 1,
          'current': _currentId,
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
