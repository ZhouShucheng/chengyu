import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:toolbox_app/capabilities/files/app_files.dart';
import 'package:toolbox_app/core/theme/themes/palette_theme.dart';
import 'package:toolbox_app/features/themes/theme_controller.dart';

void main() {
  test('默认像素主题，切换后持久化', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    expect(controller.currentId, 'pixel');
    expect(controller.themes, hasLength(2));

    await controller.select('pixel-light');
    expect(controller.current.name, '像素（浅）');

    final reloaded = ThemeController(files: files);
    await reloaded.init();
    expect(reloaded.currentId, 'pixel-light');
    controller.dispose();
    reloaded.dispose();
  });

  test('导出 .tooltheme 再安装，内置 id 自动变成自定义', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    final bytes = await controller.exportBytes();
    expect(bytes, isNotEmpty);

    final result = await controller.installBytes(bytes);
    expect(result.success, isTrue);
    expect(controller.currentId, 'pixel-custom');
    expect(controller.isBuiltIn(controller.currentId), isFalse);
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFFFFD23F);

    await controller.uninstall('pixel-custom');
    expect(controller.currentId, 'pixel');
    controller.dispose();
  });

  test('直接安装 JSON 主题并校验字段', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    final palette = ThemePalette.fromJson(jsonDecode(jsonEncode(_paletteJson)));
    expect(palette, isNotNull);

    final result = await controller.installJson(jsonEncode(_paletteJson));
    expect(result.success, isTrue);
    expect(controller.current.name, '测试主题');
    expect(controller.currentId, 'test-theme');

    final bad = await controller.installJson('{"id":"x"}');
    expect(bad.success, isFalse);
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

  test('损坏的主题状态回到像素主题', () async {
    final files = _MemoryFiles();
    files.files['/tmp/themes/themes.json'] = 'not json';
    final controller = ThemeController(files: files);
    await controller.init();
    expect(controller.currentId, 'pixel');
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
