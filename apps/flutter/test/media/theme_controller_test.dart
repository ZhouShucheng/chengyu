import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toolbox_app/capabilities/files/app_files.dart';
import 'package:toolbox_app/ui/theme/themes/palette_theme.dart';
import 'package:toolbox_app/features/themes/theme_controller.dart';

void main() {
  test('默认跟随系统：日间解析为浅色，夜间解析为深色', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    expect(controller.themes, hasLength(4));
    expect(controller.currentId, 'light');
    expect(controller.current.name, '浅色');
    expect(controller.themeFor(Brightness.dark).name, '深色');

    controller.dispose();
  });

  test('默认模式切换与快捷按钮开关会持久化', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.setMode(AppThemeMode.night);
    await controller.setQuickButtonVisible(false);
    expect(controller.currentId, 'dark');

    final reloaded = ThemeController(files: files);
    await reloaded.init();
    expect(reloaded.mode, AppThemeMode.night);
    expect(reloaded.quickButtonVisible, isFalse);
    expect(reloaded.currentId, 'dark');
    controller.dispose();
    reloaded.dispose();
  });

  test('显式选择主题后覆盖默认，可回到默认', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.select('pixel-light');
    expect(controller.current.name, '像素（浅）');
    expect(controller.selectedName, '像素（浅）');

    final reloaded = ThemeController(files: files);
    await reloaded.init();
    expect(reloaded.currentId, 'pixel-light');

    await reloaded.useDefault();
    expect(reloaded.selectedName, '未启用');
    expect(reloaded.currentId, 'light');
    controller.dispose();
    reloaded.dispose();
  });

  test('导出 .tooltheme 再导入，内置 id 自动变成自定义', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.select('pixel-light');
    final bytes = await controller.exportBytes();
    expect(bytes, isNotEmpty);

    final result = await controller.installBytes(bytes);
    expect(result.success, isTrue);
    expect(controller.currentId, 'pixel-light-custom');
    expect(controller.isBuiltIn(controller.currentId), isFalse);
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFFD97706);

    await controller.uninstall('pixel-light-custom');
    expect(controller.currentId, 'light');
    controller.dispose();
  });

  test('直接导入 JSON 主题并校验字段', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    final palette = ThemePalette.fromJson(jsonDecode(jsonEncode(_paletteJson)));
    expect(palette, isNotNull);
    expect(palette!.kind.label, '夜间');

    final result = await controller.installJson(jsonEncode(_paletteJson));
    expect(result.success, isTrue);
    expect(controller.current.name, '测试主题');
    expect(controller.currentId, 'test-theme');

    final bad = await controller.installJson('{"id":"x"}');
    expect(bad.success, isFalse);
    controller.dispose();
  });

  test('mode 缺省按日间，非法值拒绝导入', () async {
    final missing = Map<String, dynamic>.from(_paletteJson)
      ..remove('mode')
      ..['id'] = 'no-mode'
      ..['name'] = '无模式';
    final palette = ThemePalette.fromJson(jsonDecode(jsonEncode(missing)));
    expect(palette, isNotNull);
    expect(palette!.kind.label, '日间');

    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    final invalid = Map<String, dynamic>.from(_paletteJson)
      ..['id'] = 'bad-mode'
      ..['name'] = '坏模式'
      ..['mode'] = '黄昏';
    final result = await controller.installJson(jsonEncode(invalid));
    expect(result.success, isFalse);
    controller.dispose();
  });

  test('自定义主题重启后仍在列表并可选中', () async {
    final files = _MemoryFiles();
    final first = ThemeController(files: files);
    await first.init();
    final result = await first.installJson(jsonEncode(_paletteJson));
    expect(result.success, isTrue);
    first.dispose();

    final second = ThemeController(files: files);
    await second.init();
    expect(second.currentId, 'test-theme');
    expect(second.themes.any((theme) => theme.id == 'test-theme'), isTrue);
    second.dispose();
  });

  test('损坏的主题状态回到默认日间主题', () async {
    final files = _MemoryFiles();
    files.files['/tmp/themes/themes.json'] = 'not json';
    final controller = ThemeController(files: files);
    await controller.init();
    expect(controller.currentId, 'light');
    controller.dispose();
  });
}

const _colors = {
  'page': '#000000',
  'pageDot': '#111111',
  'panel': '#161616',
  'panelDot': '#1C1C1C',
  'sunk': '#0A0A0A',
  'sunkDot': '#121212',
  'frame': '#777777',
  'shade': '#222222',
  'accent': '#00FFAA',
  'accentDark': '#00DD99',
  'success': '#00FF00',
  'danger': '#FF5555',
  'text': '#EEEEEE',
  'muted': '#999999',
  'label': '#CCCCCC',
  'field': '#202020',
  'fieldDot': '#262626',
  'focus': '#00FFFF',
};

const _paletteJson = {
  'version': 1,
  'format': 'toolbox-theme',
  'id': 'test-theme',
  'name': '测试主题',
  'mode': '夜间',
  'colors': _colors,
};

class _MemoryFiles implements AppFiles {
  final Map<String, String> files = {};

  @override
  Future<String> supportDir() async => '/tmp/themes';

  @override
  Future<String> downloadsDir() async => '/tmp/themes/downloads';

  @override
  Future<String?> readText(String path) async => files[path];

  @override
  Future<void> writeText(String path, String content) async {
    files[path] = content;
  }

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {
    files[path] = utf8.decode(bytes, allowMalformed: true);
  }

  @override
  Future<List<int>?> pickFile() async => null;

  @override
  Future<String> saveToDownloads(String sourcePath, String fileName) async =>
      sourcePath;

  @override
  Future<void> deleteFile(String path) async {}

  @override
  Future<int?> fileSize(String path) async => null;

  @override
  Future<List<String>> listSubdirs(String path) async => const [];

  @override
  Future<void> deleteDir(String path) async {}

  @override
  Future<void> createZip(String zipPath, Map<String, String> entries) async {}
}
