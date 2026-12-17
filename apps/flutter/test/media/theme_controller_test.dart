import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toolbox_app/capabilities/files/app_files.dart';
import 'package:toolbox_app/ui/motion/effects/motion_effect_kind.dart';
import 'package:toolbox_app/ui/motion/events/motion_event.dart';
import 'package:toolbox_app/ui/theme/color_overrides.dart';
import 'package:toolbox_app/ui/theme/theme_color_role.dart';
import 'package:toolbox_app/ui/theme/themes/palette_theme.dart';
import 'package:toolbox_app/ui/theme/themes/registry.dart';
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
    expect(controller.dayThemeId, ThemeController.defaultDayThemeId);
    expect(controller.nightThemeId, ThemeController.defaultNightThemeId);

    controller.dispose();
  });

  test('日间 / 夜间主题绑定默认浅色与深色，修改后按模式与明暗解析并持久化', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    expect(controller.dayTheme.name, '浅色');
    expect(controller.nightTheme.name, '深色');

    await controller.setDayTheme('pixel-light');
    await controller.setNightTheme('pixel');
    expect(controller.dayThemeId, 'pixel-light');
    expect(controller.nightThemeId, 'pixel');

    expect(controller.themeFor(Brightness.light).id, 'pixel-light');
    expect(controller.themeFor(Brightness.dark).id, 'pixel');

    await controller.setMode(AppThemeMode.day);
    expect(controller.themeFor(Brightness.dark).id, 'pixel-light');
    await controller.setMode(AppThemeMode.night);
    expect(controller.themeFor(Brightness.light).id, 'pixel');
    await controller.setMode(AppThemeMode.system);
    expect(controller.themeFor(Brightness.light).id, 'pixel-light');
    expect(controller.themeFor(Brightness.dark).id, 'pixel');

    // 显式选择的当前主题仍优先于默认日 / 夜绑定。
    await controller.select('dark');
    expect(controller.themeFor(Brightness.light).id, 'dark');
    expect(controller.dayThemeId, 'pixel-light');
    expect(controller.nightThemeId, 'pixel');

    final raw = jsonDecode(files.files['/tmp/themes/themes.json']!) as Map;
    expect(raw['version'], 10);
    expect(raw['dayTheme'], 'pixel-light');
    expect(raw['nightTheme'], 'pixel');

    final reloaded = ThemeController(files: files);
    await reloaded.init();
    expect(reloaded.dayThemeId, 'pixel-light');
    expect(reloaded.nightThemeId, 'pixel');
    expect(reloaded.selectedId, 'dark');
    controller.dispose();
    reloaded.dispose();
  });

  test('无效日间 / 夜间主题回落到默认，删除自定义主题会清理绑定', () async {
    final files = _MemoryFiles();
    files.files['/tmp/themes/themes.json'] = jsonEncode({
      'version': 9,
      'mode': 'system',
      'dayTheme': 'missing',
      'nightTheme': 'also-missing',
    });
    final controller = ThemeController(files: files);
    await controller.init();
    expect(controller.dayThemeId, ThemeController.defaultDayThemeId);
    expect(controller.nightThemeId, ThemeController.defaultNightThemeId);

    final result = await controller.installJson(jsonEncode(_paletteJson));
    expect(result.success, isTrue);
    await controller.setDayTheme('test-theme');
    await controller.setNightTheme('test-theme');
    await controller.setMode(AppThemeMode.day);
    expect(controller.themeFor(Brightness.light).id, 'test-theme');

    await controller.uninstall('test-theme');
    expect(controller.dayThemeId, ThemeController.defaultDayThemeId);
    expect(controller.nightThemeId, ThemeController.defaultNightThemeId);
    await controller.setMode(AppThemeMode.system);
    expect(controller.themeFor(Brightness.light).id, 'light');
    expect(controller.themeFor(Brightness.dark).id, 'dark');
    controller.dispose();
  });

  test('旧版 themes.json 缺少日间 / 夜间主题时默认使用浅色与深色', () async {
    final files = _MemoryFiles();
    files.files['/tmp/themes/themes.json'] = jsonEncode({
      'version': 8,
      'mode': 'system',
      'selected': null,
    });
    final controller = ThemeController(files: files);
    await controller.init();
    expect(controller.dayThemeId, 'light');
    expect(controller.nightThemeId, 'dark');
    expect(controller.themeFor(Brightness.light).id, 'light');
    expect(controller.themeFor(Brightness.dark).id, 'dark');
    controller.dispose();
  });

  test('默认模式切换与快捷按钮开关会持久化', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.setMode(AppThemeMode.night);
    await controller.setQuickButtonVisible(false);
    await controller.setQuickButtonPosition(const Offset(0.25, 0.75));
    expect(controller.currentId, 'dark');
    expect(controller.quickButtonPosition, const Offset(0.25, 0.75));

    final reloaded = ThemeController(files: files);
    await reloaded.init();
    expect(reloaded.mode, AppThemeMode.night);
    expect(reloaded.quickButtonVisible, isFalse);
    expect(reloaded.quickButtonPosition, const Offset(0.25, 0.75));
    expect(reloaded.currentId, 'dark');
    controller.dispose();
    reloaded.dispose();
  });

  test('减少动画设置持久化，可恢复跟随系统', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    expect(controller.reduceMotionOverride, isNull);

    await controller.setReduceMotion(true);
    expect(controller.reduceMotionOverride, isTrue);
    final raw = jsonDecode(
      files.files['/tmp/themes/themes.json']!,
    ) as Map<String, dynamic>;
    expect(raw['reduceMotion'], isTrue);

    final reloaded = ThemeController(files: files);
    await reloaded.init();
    expect(reloaded.reduceMotionOverride, isTrue);

    await reloaded.setReduceMotion(null);
    expect(reloaded.reduceMotionOverride, isNull);
    final cleared = ThemeController(files: files);
    await cleared.init();
    expect(cleared.reduceMotionOverride, isNull);
    controller.dispose();
    reloaded.dispose();
    cleared.dispose();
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

  test('自定义主题按一个主题一个 .tooltheme 文件保存，导入文件即可恢复', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    final result = await controller.installJson(jsonEncode(_paletteJson));
    expect(result.success, isTrue);

    const storedPath = '/tmp/themes/themes/test-theme.tooltheme';
    expect(files.byteFiles.containsKey(storedPath), isTrue);
    final stored = files.byteFiles[storedPath]!;
    final archive = ZipDecoder().decodeBytes(stored);
    expect(archive.files.map((file) => file.name).toList(), ['theme.json']);
    final themeJson = jsonDecode(
      utf8.decode(archive.files.first.content as List<int>),
    ) as Map;
    expect(themeJson['id'], 'test-theme');

    // 主题状态文件不再内嵌自定义色板，只保存应用状态。
    final state = jsonDecode(files.files['/tmp/themes/themes.json']!) as Map;
    expect(state['version'], 10);
    expect(state.containsKey('custom'), isFalse);

    // 把这个独立文件直接导入到另一台设备（空文件系统）即可还原主题。
    final otherFiles = _MemoryFiles();
    final other = ThemeController(files: otherFiles);
    await other.init();
    final imported = await other.installBytes(stored);
    expect(imported.success, isTrue);
    expect(other.currentId, 'test-theme');
    controller.dispose();
    other.dispose();
  });

  test('旧版 themes.json 内嵌 custom 会迁移成独立 .tooltheme 文件', () async {
    final files = _MemoryFiles();
    final legacyPalette = Map<String, dynamic>.from(_paletteJson)
      ..['id'] = 'legacy-theme'
      ..['name'] = '旧主题';
    files.files['/tmp/themes/themes.json'] = jsonEncode({
      'version': 7,
      'mode': 'system',
      'selected': 'legacy-theme',
      'custom': [
        {'palette': legacyPalette, 'resources': <String, Object>{}},
      ],
    });
    final controller = ThemeController(files: files);
    await controller.init();
    expect(controller.currentId, 'legacy-theme');
    expect(controller.current.name, '旧主题');
    expect(
      files.byteFiles.containsKey('/tmp/themes/themes/legacy-theme.tooltheme'),
      isTrue,
    );
    final state = jsonDecode(files.files['/tmp/themes/themes.json']!) as Map;
    expect(state['version'], 10);
    expect(state.containsKey('custom'), isFalse);
    controller.dispose();
  });

  test('仓库 themes 目录为每个内置主题提供独立主题包文件', () async {
    for (final theme in builtInThemes) {
      final file = File('themes/${theme.name}.tooltheme');
      expect(file.existsSync(), isTrue, reason: '${theme.name}.tooltheme');
      final archive = ZipDecoder().decodeBytes(await file.readAsBytes());
      expect(archive.files.map((item) => item.name).toList(), ['theme.json']);
      final json = jsonDecode(
        utf8.decode(archive.files.first.content as List<int>),
      ) as Map;
      expect(json['id'], theme.id);
      expect(json['name'], theme.name);
      expect(json['format'], 'toolbox-theme');
      expect(json['colors'], isA<Map>());
      expect((json['motionEffects'] as Map).isNotEmpty, isTrue);
    }
    final svgFile = File('themes/SVG 测试.tooltheme');
    expect(svgFile.existsSync(), isTrue);
    final svgArchive = ZipDecoder().decodeBytes(await svgFile.readAsBytes());
    final svgJson = jsonDecode(
      utf8.decode(
        svgArchive.files.firstWhere((file) => file.name == 'theme.json').content
            as List<int>,
      ),
    ) as Map;
    expect(
      (svgJson['motionEffects'] as Map)['backgroundAmbient'] as Map,
      containsPair('effect', 'starfield'),
    );
  });

  test('SVG 测试主题包保留高清背景资源与预览图', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    final file = File('themes/SVG 测试.tooltheme');
    final result = await controller.installBytes(await file.readAsBytes());
    expect(result.success, isTrue, reason: result.message);
    final theme = controller.current as PaletteTheme;
    expect(theme.id, 'svg-test');
    expect(theme.resources.backgroundBytes, isNotNull);
    expect(theme.resources.backgroundBytes!.length, greaterThan(50000));
    expect(theme.tokens.patterns.page.image, isNotNull);
    expect(theme.resources.previewBytes, isNotNull);
    expect(
      theme.tokens.motion.recipeFor(MotionEvent.backgroundAmbient).effect,
      MotionEffectKind.starfield,
    );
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

  test('installJson 兼容 AI 回复中的 json 代码块与说明文字', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    final json = jsonEncode(_paletteJson);

    final fenced = await controller.installJson(
      '推荐方案如下：\n\n```json\n$json\n```\n',
    );
    expect(fenced.success, isTrue, reason: fenced.message);
    expect(controller.currentId, 'test-theme');

    final prose = await controller.installJson('这是修改后的完整主题：\n$json\n希望你喜欢。');
    expect(prose.success, isTrue, reason: prose.message);

    final invalid = await controller.installJson('```json\n{broken\n```');
    expect(invalid.success, isFalse);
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

  test('extends 只覆盖部分字段，其余继承基础主题', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    final result = await controller.installJson(
      jsonEncode({
        'format': 'toolbox-theme',
        'id': 'child',
        'name': '子主题',
        'extends': 'light',
        'colors': {'accent': '#FF0000'},
      }),
    );
    expect(result.success, isTrue);
    final tokens = controller.themeFor(Brightness.light).tokens;
    expect(tokens.colors.accent.toARGB32(), 0xFFFF0000);
    expect(tokens.colors.page.toARGB32(), 0xFFFFFFFF);
    controller.dispose();
  });

  test('metrics / radii / motion / icons 可以被主题覆盖', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    final result = await controller.installJson(
      jsonEncode({
        'format': 'toolbox-theme',
        'id': 'tweak',
        'name': '微调',
        'extends': 'dark',
        'metrics': {
          'buttonHeight': 44,
          'pagePadding': [10, 12, 14, 16],
        },
        'radii': {'panel': 6, 'chip': 2},
        'motion': {'fast': 90, 'standard': 'linear'},
        'icons': {'check': 'done'},
        'colors': {'disabled': '#112233'},
      }),
    );
    expect(result.success, isTrue);
    final tokens = controller.themeFor(Brightness.dark).tokens;
    expect(tokens.metrics.buttonHeight, 44);
    expect(
      tokens.metrics.pagePadding,
      const EdgeInsets.fromLTRB(10, 12, 14, 16),
    );
    expect(tokens.metrics.radiusPanel, 6);
    expect(tokens.metrics.radiusChip, 2);
    expect(tokens.motion.fast, const Duration(milliseconds: 90));
    expect(tokens.motion.standard, Curves.linear);
    expect(tokens.icons.check.data, Icons.done);
    expect(tokens.colors.disabled.toARGB32(), 0xFF112233);
    controller.dispose();
  });

  test('backgroundMotion 生成星点 token', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    final result = await controller.installJson(
      jsonEncode({
        'format': 'toolbox-theme',
        'id': 'starfield',
        'name': '星空',
        'extends': 'dark',
        'motionEffects': {
          'backgroundAmbient': {'effect': 'starfield'},
        },
        'backgroundMotion': {
          'stars': 80,
          'twinkle': 0.7,
          'speed': 0.8,
          'drift': 0.04,
          'minSize': 0.7,
          'maxSize': 2,
          'colors': ['#FFFFFF', '#5CF8FF', '#FF4FD8'],
          'glow': 0.4,
        },
      }),
    );
    expect(result.success, isTrue);
    final motion = controller.themeFor(Brightness.dark).tokens.backgroundMotion;
    expect(motion, isNotNull);
    expect(motion!.stars, 80);
    expect(motion.twinkle, 0.7);
    expect(motion.speed, 0.8);
    expect(motion.drift, 0.04);
    expect(motion.minSize, 0.7);
    expect(motion.maxSize, 2);
    expect(motion.colors.length, 3);
    expect(motion.colors[1].toARGB32(), 0xFF5CF8FF);
    expect(motion.glow, 0.4);
    expect(motion.seed, isNot(0));
    controller.dispose();
  });

  test('没有 backgroundMotion 时星点动效关闭', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.installJson(
      jsonEncode({
        'format': 'toolbox-theme',
        'id': 'static',
        'name': '静态',
        'extends': 'dark',
      }),
    );
    expect(
      controller.themeFor(Brightness.dark).tokens.backgroundMotion,
      isNull,
    );
    controller.dispose();
  });

  test('主题包资源（图标 / 背景 / 预览）导入后可读并可重启恢复', () async {
    final files = _MemoryFiles();
    final first = ThemeController(files: files);
    await first.init();
    final iconBytes = Uint8List.fromList([1, 2, 3, 4]);
    final previewBytes = Uint8List.fromList([9, 8, 7]);
    final bgBytes = Uint8List.fromList([5, 6]);
    final zip = _zip({
      'theme.json': utf8.encode(
        jsonEncode({
          'format': 'toolbox-theme',
          'id': 'resource-theme',
          'name': '资源主题',
          'extends': 'light',
          'preview': 'preview.png',
          'background': 'backgrounds/bg.png',
          'iconFiles': {'check': 'icons/check.png'},
        }),
      ),
      'preview.png': previewBytes,
      'backgrounds/bg.png': bgBytes,
      'icons/check.png': iconBytes,
    });
    final result = await first.installBytes(zip);
    expect(result.success, isTrue);
    final theme = first.current as PaletteTheme;
    expect(theme.resources.previewBytes, previewBytes);
    expect(theme.resources.backgroundBytes, bgBytes);
    expect(theme.tokens.icons.check.bytes, iconBytes);
    expect(theme.tokens.patterns.page.image, bgBytes);
    first.dispose();

    final second = ThemeController(files: files);
    await second.init();
    final restored = second.current as PaletteTheme;
    expect(restored.resources.previewBytes, previewBytes);
    expect(restored.tokens.icons.check.bytes, iconBytes);
    second.dispose();
  });

  test('SVG 图标可以导入、导出并重启恢复', () async {
    final files = _MemoryFiles();
    final first = ThemeController(files: files);
    await first.init();
    final svg = Uint8List.fromList(
      utf8.encode(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
        '<path d="M4 4h16v16H4z"/></svg>',
      ),
    );
    final result = await first.installBytes(
      _zip({
        'theme.json': utf8.encode(
          jsonEncode({
            'format': 'toolbox-theme',
            'id': 'svg-theme',
            'name': 'SVG 主题',
            'extends': 'light',
            'iconFiles': {'check': 'icons/check.svg'},
            'iconTint': {'check': false},
          }),
        ),
        'icons/check.svg': svg,
      }),
    );
    expect(result.success, isTrue);
    final theme = first.current as PaletteTheme;
    expect(theme.tokens.icons.check.svgBytes, svg);
    expect(theme.tokens.icons.check.tint, isFalse);

    final bytes = await first.exportBytes(theme: theme);
    final names = ZipDecoder()
        .decodeBytes(bytes)
        .files
        .map((file) => file.name)
        .toSet();
    expect(names, contains('icons/check.svg'));
    first.dispose();

    final second = ThemeController(files: files);
    await second.init();
    final restored = second.current as PaletteTheme;
    expect(restored.tokens.icons.check.svgBytes, svg);
    second.dispose();
  });

  test('SVG 图标拒绝脚本、外部引用与 DOCTYPE', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    for (final svg in [
      '<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>',
      '<svg xmlns="http://www.w3.org/2000/svg"><use href="https://example.com/x.svg#a"/></svg>',
      '<!DOCTYPE svg><svg xmlns="http://www.w3.org/2000/svg"/>',
      '<svg xmlns="http://www.w3.org/2000/svg"><image href="data:image/png;base64,AA"/></svg>',
    ]) {
      final result = await controller.installBytes(
        _zip({
          'theme.json': utf8.encode(
            jsonEncode({
              'format': 'toolbox-theme',
              'id': 'bad-svg',
              'name': '坏 SVG',
              'extends': 'light',
              'iconFiles': {'check': 'icons/check.svg'},
            }),
          ),
          'icons/check.svg': utf8.encode(svg),
        }),
      );
      expect(result.success, isFalse, reason: svg);
      expect(result.message, contains('SVG'));
    }
    controller.dispose();
  });

  test('SVG 背景与预览图可以导入、导出并重启恢复', () async {
    final files = _MemoryFiles();
    final first = ThemeController(files: files);
    await first.init();
    final background = Uint8List.fromList(
      utf8.encode(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 16">'
        '<defs><linearGradient id="g"><stop offset="0" stop-color="#0f0"/>'
        '</linearGradient></defs><rect width="8" height="16" fill="url(#g)"/>'
        '</svg>',
      ),
    );
    final preview = Uint8List.fromList(
      utf8.encode(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 9 12">'
        '<circle cx="4.5" cy="6" r="4"/></svg>',
      ),
    );
    final result = await first.installBytes(
      _zip({
        'theme.json': utf8.encode(
          jsonEncode({
            'format': 'toolbox-theme',
            'id': 'svg-art',
            'name': 'SVG 背景',
            'extends': 'dark',
            'background': 'backgrounds/aurora.svg',
            'preview': 'preview.svg',
          }),
        ),
        'backgrounds/aurora.svg': background,
        'preview.svg': preview,
      }),
    );
    expect(result.success, isTrue, reason: result.message);
    final theme = first.current as PaletteTheme;
    expect(theme.tokens.patterns.page.svg, background);
    expect(theme.resources.previewSvgBytes, preview);

    final bytes = await first.exportBytes(theme: theme);
    final names = ZipDecoder()
        .decodeBytes(bytes)
        .files
        .map((file) => file.name)
        .toSet();
    expect(names, containsAll(['backgrounds/aurora.svg', 'preview.svg']));
    first.dispose();

    final second = ThemeController(files: files);
    await second.init();
    final restored = second.current as PaletteTheme;
    expect(restored.tokens.patterns.page.svg, background);
    expect(restored.resources.previewSvgBytes, preview);
    second.dispose();
  });

  test('不安全的 SVG 背景与预览图整包拒绝', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    for (final entry in const {
      'backgrounds/bad.svg': 'background',
      'preview.svg': 'preview',
    }.entries) {
      final result = await controller.installBytes(
        _zip({
          'theme.json': utf8.encode(
            jsonEncode({
              'format': 'toolbox-theme',
              'id': 'bad-art',
              'name': '坏背景',
              'extends': 'dark',
              entry.value: entry.key,
            }),
          ),
          entry.key: utf8.encode(
            '<svg xmlns="http://www.w3.org/2000/svg">'
            '<image href="https://example.com/a.png"/></svg>',
          ),
        }),
      );
      expect(result.success, isFalse, reason: entry.key);
      expect(result.message, contains('SVG'));
    }
    controller.dispose();
  });

  test('导出主题包会带上前提资源文件', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.installBytes(
      _zip({
        'theme.json': utf8.encode(
          jsonEncode({
            'format': 'toolbox-theme',
            'id': 'export-theme',
            'name': '导出资源',
            'extends': 'light',
            'preview': 'preview.png',
            'iconFiles': {'check': 'icons/check.png'},
          }),
        ),
        'preview.png': Uint8List.fromList([1]),
        'icons/check.png': Uint8List.fromList([2]),
      }),
    );
    final bytes = await controller.exportBytes();
    final archive = ZipDecoder().decodeBytes(bytes);
    final names = archive.files.map((file) => file.name).toSet();
    expect(
      names,
      containsAll(['theme.json', 'preview.png', 'icons/check.png']),
    );
    controller.dispose();
  });
  test('主题色按主题独立保存并在重启后恢复', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.setAccentColor('light', const Color(0xFFD97757));

    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFFD97757);
    expect(
      controller.current.tokens.colors.accentDark.toARGB32(),
      isNot(0xFFD97757),
    );
    // 夜间主题不受影响。
    expect(
      controller.themeFor(Brightness.dark).tokens.colors.accent.toARGB32(),
      0xFF5B7BFF,
    );

    final reloaded = ThemeController(files: files);
    await reloaded.init();
    expect(
      reloaded.themeFor(Brightness.light).tokens.colors.accent.toARGB32(),
      0xFFD97757,
    );
    expect(reloaded.accentStateFor('light').enabled, isTrue);
    expect(reloaded.accentStateFor('dark').enabled, isFalse);

    controller.dispose();
    reloaded.dispose();
  });

  test('关闭主题色回到原色，但仍记住已选颜色', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.setAccentColor('light', const Color(0xFFD97757));
    await controller.setAccentEnabled('light', false);

    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFF4D6BFE);
    expect(controller.accentStateFor('light').color?.toARGB32(), 0xFFD97757);

    await controller.setAccentEnabled('light', true);
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFFD97757);
    controller.dispose();
  });

  test('恢复默认会清除主题色状态', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.setAccentColor('light', const Color(0xFFD97757));
    await controller.resetAccent('light');

    expect(controller.accentStateFor('light').enabled, isFalse);
    expect(controller.accentStateFor('light').color, isNull);
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFF4D6BFE);
    controller.dispose();
  });

  test('导出主题包保持作者原色，不写本地主题色', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.setAccentColor('light', const Color(0xFFD97757));
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFFD97757);

    final archive = ZipDecoder().decodeBytes(await controller.exportBytes());
    final themeFile = archive.files.firstWhere(
      (file) => file.name == 'theme.json',
    );
    final json = jsonDecode(utf8.decode(themeFile.content as List<int>)) as Map;
    expect(json['colors']['accent'], '#4D6BFE');
    controller.dispose();
  });

  test('删除自定义主题时清理主题色状态', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.installJson(jsonEncode(_paletteJson));
    await controller.setAccentColor('test-theme', const Color(0xFFD97757));
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFFD97757);

    await controller.uninstall('test-theme');
    expect(controller.accentStateFor('test-theme').enabled, isFalse);
    expect(controller.accentStateFor('test-theme').color, isNull);
    controller.dispose();
  });

  test('焦点框只在原本跟随强调色时才被主题色覆盖', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();

    await controller.setAccentColor('light', const Color(0xFFD97757));
    expect(controller.current.tokens.colors.focus.toARGB32(), 0xFFD97757);

    await controller.select('pixel');
    await controller.setAccentColor('pixel', const Color(0xFFD97757));
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFFD97757);
    expect(controller.current.tokens.colors.focus.toARGB32(), 0xFF38E8FF);
    controller.dispose();
  });
  test('字体色按主题独立保存并派生文字角色', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    final before = controller.current.tokens.colors;
    await controller.setTextColor('light', const Color(0xFF1B5E20));

    final tokens = controller.current.tokens;
    expect(tokens.colors.text.toARGB32(), 0xFF1B5E20);
    expect(tokens.colors.label.toARGB32(), isNot(0xFF1B5E20));
    expect(tokens.colors.muted.toARGB32(), isNot(0xFF1B5E20));
    expect(tokens.colors.disabled.toARGB32(), isNot(0xFF1B5E20));
    // 浅色主题：衍生角色仍保持「正文深于标签、标签深于次要文字」。
    expect(
      tokens.colors.text.computeLuminance(),
      lessThan(tokens.colors.label.computeLuminance()),
    );
    expect(
      tokens.colors.label.computeLuminance(),
      lessThan(tokens.colors.muted.computeLuminance()),
    );
    // 强调色与语义色不被字体色影响。
    expect(tokens.colors.accent.toARGB32(), before.accent.toARGB32());
    expect(tokens.colors.danger.toARGB32(), before.danger.toARGB32());
    expect(tokens.colors.success.toARGB32(), before.success.toARGB32());

    final reloaded = ThemeController(files: files);
    await reloaded.init();
    expect(
      reloaded.themeFor(Brightness.light).tokens.colors.text.toARGB32(),
      0xFF1B5E20,
    );
    expect(reloaded.textStateFor('light').enabled, isTrue);
    expect(reloaded.textStateFor('dark').enabled, isFalse);
    controller.dispose();
    reloaded.dispose();
  });

  test('关闭字体色回到原色，但仍记住已选颜色', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.setTextColor('light', const Color(0xFF1B5E20));
    await controller.setTextEnabled('light', false);

    expect(controller.current.tokens.colors.text.toARGB32(), 0xFF1B1C1E);
    expect(controller.textStateFor('light').color?.toARGB32(), 0xFF1B5E20);

    await controller.setTextEnabled('light', true);
    expect(controller.current.tokens.colors.text.toARGB32(), 0xFF1B5E20);
    controller.dispose();
  });

  test('恢复默认会清除字体色状态', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.setTextColor('light', const Color(0xFF1B5E20));
    await controller.resetText('light');

    expect(controller.textStateFor('light').enabled, isFalse);
    expect(controller.textStateFor('light').color, isNull);
    expect(controller.current.tokens.colors.text.toARGB32(), 0xFF1B1C1E);
    controller.dispose();
  });

  test('v4 accents 会迁移到 v6 overrides', () async {
    final files = _MemoryFiles();
    files.files['/tmp/themes/themes.json'] = jsonEncode({
      'version': 4,
      'mode': 'system',
      'accents': {
        'light': {'enabled': true, 'color': '#D97757'},
      },
    });
    final controller = ThemeController(files: files);
    await controller.init();
    expect(controller.accentStateFor('light').enabled, isTrue);
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFFD97757);
    expect(controller.textStateFor('light').enabled, isFalse);

    await controller.setQuickButtonVisible(false);
    final raw = jsonDecode(files.files['/tmp/themes/themes.json']!) as Map;
    expect(raw['version'], 10);
    expect(raw['overrides']['light']['accent']['color'], '#D97757');
    expect(raw['overrides']['light']['text'], isNull);
    controller.dispose();
  });

  test('导出主题包保持作者的字体色', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.setTextColor('light', const Color(0xFF1B5E20));

    final archive = ZipDecoder().decodeBytes(await controller.exportBytes());
    final themeFile = archive.files.firstWhere(
      (file) => file.name == 'theme.json',
    );
    final json = jsonDecode(utf8.decode(themeFile.content as List<int>)) as Map;
    expect(json['colors']['text'], '#1B1C1E');
    controller.dispose();
  });

  test('删除自定义主题时清理字体色状态', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.installJson(jsonEncode(_paletteJson));
    await controller.setTextColor('test-theme', const Color(0xFF1B5E20));
    expect(controller.current.tokens.colors.text.toARGB32(), 0xFF1B5E20);

    await controller.uninstall('test-theme');
    expect(controller.textStateFor('test-theme').enabled, isFalse);
    expect(controller.textStateFor('test-theme').color, isNull);
    controller.dispose();
  });

  test('分级颜色按角色独立覆盖并在重启后恢复', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.setAccentColor('light', const Color(0xFFD97757));
    await controller.setTextColor('light', const Color(0xFF1B5E20));
    await controller.setTextRoleColor(
      'light',
      TextColorRole.heading,
      const Color(0xFFB71C1C),
    );
    await controller.setTextRoleColor(
      'light',
      TextColorRole.icon,
      const Color(0xFF1565C0),
    );
    await controller.setTextRoleColor(
      'light',
      TextColorRole.micro,
      const Color(0xFF6A1B9A),
    );

    final tokens = controller.themeFor(Brightness.light).tokens;
    expect(tokens.type.heading.color?.toARGB32(), 0xFFB71C1C);
    expect(tokens.type.body.color?.toARGB32(), 0xFF1B5E20);
    expect(tokens.type.caption.color, isNot(const Color(0xFFB71C1C)));
    expect(tokens.colors.icon.toARGB32(), 0xFF1565C0);
    expect(tokens.type.micro.color?.toARGB32(), 0xFF6A1B9A);
    // 深色主题不受影响。
    expect(
      controller.themeFor(Brightness.dark).tokens.colors.icon.toARGB32(),
      isNot(0xFF1565C0),
    );

    final reloaded = ThemeController(files: files);
    await reloaded.init();
    final restored = reloaded.themeFor(Brightness.light).tokens;
    expect(restored.type.heading.color?.toARGB32(), 0xFFB71C1C);
    expect(restored.colors.icon.toARGB32(), 0xFF1565C0);
    expect(restored.type.micro.color?.toARGB32(), 0xFF6A1B9A);
    expect(reloaded.textRoleOverridesFor('light').length, 3);

    final raw = jsonDecode(files.files['/tmp/themes/themes.json']!) as Map;
    expect(raw['version'], 10);
    expect((raw['overrides']['light']['roles'] as Map)['heading'], '#B71C1C');

    controller.dispose();
    reloaded.dispose();
  });

  test('字体色总开关关闭时分级颜色失效但保留，单级恢复不影响其他级', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.setTextRoleColor(
      'light',
      TextColorRole.heading,
      const Color(0xFFB71C1C),
    );
    await controller.setTextRoleColor(
      'light',
      TextColorRole.body,
      const Color(0xFF1B5E20),
    );

    await controller.setTextEnabled('light', false);
    expect(
      controller.themeFor(Brightness.light).tokens.type.heading.color,
      deepseekLightPalette.text,
    );
    expect(controller.textRoleOverridesFor('light').length, 2);

    await controller.setTextEnabled('light', true);
    expect(
      controller.themeFor(Brightness.light).tokens.type.heading.color,
      const Color(0xFFB71C1C),
    );

    await controller.resetTextRole('light', TextColorRole.heading);
    expect(controller.textRoleOverridesFor('light').length, 1);
    expect(
      controller.themeFor(Brightness.light).tokens.type.heading.color,
      deepseekLightPalette.text,
    );
    expect(
      controller.themeFor(Brightness.light).tokens.type.body.color,
      const Color(0xFF1B5E20),
    );

    await controller.resetText('light');
    expect(controller.textRoleOverridesFor('light'), isEmpty);
    expect(controller.textStateFor('light').enabled, isFalse);
    controller.dispose();
  });

  test('实时预览只在 commit 后落盘', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    final path = '/tmp/themes/themes.json';

    controller.previewTextRoleColor(
      'light',
      TextColorRole.display,
      const Color(0xFF9C27B0),
    );
    expect(files.files[path], isNull);
    expect(
      controller.themeFor(Brightness.light).tokens.type.display.color,
      const Color(0xFF9C27B0),
    );

    await controller.commitColorPreview();
    expect(files.files[path], isNotNull);
    final raw = jsonDecode(files.files[path]!) as Map;
    expect((raw['overrides']['light']['roles'] as Map)['display'], '#9C27B0');
    controller.dispose();
  });

  test('恶意主题 id 不会逃出主题目录，也不能删除应用数据', () async {
    final files = _MemoryFiles();
    files.files['/tmp/themes/bookmarks.json'] = 'keep';
    final controller = ThemeController(files: files);
    await controller.init();
    for (final badId in ['.', '..']) {
      final result = await controller.installJson(
        jsonEncode({..._paletteJson, 'id': badId, 'name': '恶意主题'}),
      );
      expect(result.success, isFalse, reason: 'id=$badId');
    }
    expect(files.files['/tmp/themes/bookmarks.json'], 'keep');
    expect(controller.themes, hasLength(4));

    final badPalette = {..._paletteJson, 'id': '..', 'name': '恶意主题包'};
    files.byteFiles['/tmp/themes/themes/...tooltheme'] = _zip({
      'theme.json': utf8.encode(jsonEncode(badPalette)),
    });
    final reloaded = ThemeController(files: files);
    await reloaded.init();
    expect(reloaded.themes, hasLength(4));
    expect(files.files['/tmp/themes/bookmarks.json'], 'keep');
    controller.dispose();
    reloaded.dispose();
  });

  test('主题包条目数超过上限会被拒绝', () async {
    final files = _MemoryFiles();
    final archive = Archive()
      ..addFile(
        ArchiveFile(
          'theme.json',
          utf8.encode(jsonEncode(_paletteJson)).length,
          utf8.encode(jsonEncode(_paletteJson)),
        ),
      );
    for (var i = 0; i < 64; i += 1) {
      archive.addFile(ArchiveFile('extra/$i.txt', 1, [0x61]));
    }
    final controller = ThemeController(files: files);
    await controller.init();
    final result = await controller.installBytes(
      ZipEncoder().encode(archive) ?? const [],
    );
    expect(result.success, isFalse);
    expect(controller.themes, hasLength(4));
    controller.dispose();
  });

  test('主题包可选 colors.icon 可导入导出', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    final palette = Map<String, dynamic>.from(_paletteJson)
      ..['id'] = 'icon-theme'
      ..['name'] = '图标色主题'
      ..['colors'] = {...(_paletteJson['colors'] as Map), 'icon': '#123456'};
    final result = await controller.installJson(jsonEncode(palette));
    expect(result.success, isTrue);
    expect(controller.current.tokens.colors.icon.toARGB32(), 0xFF123456);

    final archive = ZipDecoder().decodeBytes(await controller.exportBytes());
    final themeFile = archive.files.firstWhere(
      (file) => file.name == 'theme.json',
    );
    final json = jsonDecode(utf8.decode(themeFile.content as List<int>)) as Map;
    expect(json['colors']['icon'], '#123456');
    controller.dispose();
  });
  test('内置主题色预设为两套强调色与字体色组合，按当前主题动态解析', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();

    expect(controller.builtInColorPresets.map((preset) => preset.name), [
      '晴空',
      '暖霞',
    ]);
    expect(controller.selectedColorPresetIdFor('light'), 'theme');
    expect(controller.followsThemeColorPreset('light'), isTrue);

    await controller.selectColorPreset('light', 'builtin-color-clear');
    expect(controller.selectedColorPresetIdFor('light'), 'builtin-color-clear');
    final clearLight = controller.effectiveColorOverridesFor('light');
    expect(clearLight.accent.enabled, isTrue);
    expect(clearLight.accent.color?.toARGB32(), 0xFF4D6BFE);
    expect(clearLight.text.enabled, isTrue);
    expect(clearLight.text.color?.toARGB32(), 0xFF000000);
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFF4D6BFE);
    expect(controller.current.tokens.colors.text.toARGB32(), 0xFF000000);
    // 其他主题不跟随绑定，仍使用自己的「主题默认」。
    expect(controller.selectedColorPresetIdFor('dark'), 'theme');
    expect(
      controller.themeFor(Brightness.dark).tokens.colors.accent.toARGB32(),
      isNot(0xFF4D6BFE),
    );

    // 同一组合预设在不同明暗主题下同时覆盖强调色与动态字体色。
    await controller.selectColorPreset('dark', 'builtin-color-clear');
    final darkClear = controller.themeFor(Brightness.dark);
    expect(darkClear.tokens.colors.accent.toARGB32(), 0xFF4D6BFE);
    expect(darkClear.tokens.colors.text.toARGB32(), 0xFFFFFFFF);

    await controller.selectColorPreset('light', 'builtin-color-warm');
    final warmLight = controller.current.tokens.colors;
    expect(warmLight.accent.toARGB32(), 0xFFD97757);
    final warmOverrides = controller.effectiveColorOverridesFor('light');
    expect(warmOverrides.accent.color?.toARGB32(), 0xFFD97757);
    expect(warmOverrides.text.enabled, isTrue);
    expect(warmOverrides.text.color?.toARGB32(), isNot(0xFF000000));
    expect(
      contrastRatio(warmLight.text, warmLight.page),
      greaterThanOrEqualTo(4.5),
    );

    await controller.selectColorPreset('dark', 'builtin-color-warm');
    final warmDark = controller.themeFor(Brightness.dark).tokens.colors;
    expect(warmDark.accent.toARGB32(), 0xFFD97757);
    expect(warmDark.text.toARGB32(), isNot(warmLight.text.toARGB32()));
    expect(
      contrastRatio(warmDark.text, warmDark.page),
      greaterThanOrEqualTo(4.5),
    );

    await controller.selectColorPreset('light', 'missing');
    expect(controller.selectedColorPresetIdFor('light'), 'builtin-color-warm');
    controller.dispose();
  });

  test('自定义主题色预设保存 / 绑定 / 切换恢复 / 删除与重启恢复', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    await controller.setAccentColor('light', const Color(0xFFD97757));

    final draft = controller.newColorPresetDraft(
      name: '我的配色',
      overrides: const ThemeOverrides(
        accent: ThemeColorState(enabled: true, color: Color(0xFF112233)),
        text: ThemeColorState(enabled: true, color: Color(0xFF445566)),
        roles: {TextColorRole.heading: Color(0xFF778899)},
      ),
    );
    expect(
      await controller.saveColorPreset(draft, bindThemeId: 'light'),
      isTrue,
    );
    expect(controller.customColorPresets.single.name, '我的配色');
    expect(controller.selectedColorPresetIdFor('light'), draft.id);
    final lightTokens = controller.current.tokens;
    expect(lightTokens.colors.accent.toARGB32(), 0xFF112233);
    expect(lightTokens.colors.text.toARGB32(), 0xFF445566);
    expect(lightTokens.type.heading.color?.toARGB32(), 0xFF778899);
    expect(
      files.files.containsKey(
        '/tmp/themes/theme-color-presets/${draft.id}.json',
      ),
      isTrue,
    );
    expect(
      files.files['/tmp/themes/theme-color-presets.json'],
      contains(draft.id),
    );

    // 切回主题默认恢复该主题自己的本地配置，全局预设不影响其他主题。
    await controller.selectColorPreset('light', 'theme');
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFFD97757);
    expect(controller.accentStateFor('light').enabled, isTrue);
    expect(controller.selectedColorPresetIdFor('dark'), 'theme');

    await controller.selectColorPreset('light', draft.id);
    await controller.selectColorPreset('dark', 'builtin-color-clear');
    final reloaded = ThemeController(files: files);
    await reloaded.init();
    expect(reloaded.customColorPresets.single.name, '我的配色');
    expect(reloaded.selectedColorPresetIdFor('light'), draft.id);
    expect(reloaded.selectedColorPresetIdFor('dark'), 'builtin-color-clear');
    expect(
      reloaded.themeFor(Brightness.light).tokens.colors.accent.toARGB32(),
      0xFF112233,
    );
    expect(
      reloaded.themeDefaultOverridesFor('light').accent.color?.toARGB32(),
      0xFFD97757,
    );

    // 名称校验与编辑保存。
    expect(reloaded.colorPresetNameError('主题默认'), isNotNull);
    expect(reloaded.colorPresetNameError('晴空'), isNotNull);
    expect(reloaded.colorPresetNameError('暖霞'), isNotNull);
    expect(reloaded.colorPresetNameError('我的配色', exceptId: draft.id), isNull);
    expect(reloaded.colorPresetNameError('我的配色', exceptId: 'other'), '已有同名预设');
    final renamed = draft.copyWith(
      name: '改名配色',
      overrides: const ThemeOverrides(
        accent: ThemeColorState(enabled: true, color: Color(0xFF223344)),
      ),
    );
    expect(
      await reloaded.saveColorPreset(renamed, bindThemeId: 'light'),
      isTrue,
    );
    expect(reloaded.customColorPresets.single.name, '改名配色');
    expect(reloaded.customColorPresets.length, 1);
    expect(reloaded.current.tokens.colors.accent.toARGB32(), 0xFF223344);
    expect(reloaded.current.tokens.colors.text.toARGB32(), isNot(0xFF445566));

    await reloaded.deleteColorPreset(draft.id);
    expect(reloaded.customColorPresets, isEmpty);
    expect(reloaded.selectedColorPresetIdFor('light'), 'theme');
    expect(reloaded.current.tokens.colors.accent.toARGB32(), 0xFFD97757);
    expect(
      files.files.containsKey(
        '/tmp/themes/theme-color-presets/${draft.id}.json',
      ),
      isFalse,
    );

    controller.dispose();
    reloaded.dispose();
  });

  test('主题色预设文件损坏或绑定失效时安全回落', () async {
    final files = _MemoryFiles();
    files.files['/tmp/themes/theme-color-presets.json'] = jsonEncode({
      'version': 1,
      'bindings': {
        'light': 'color-missing',
        'dark': 'color-1',
        'pixel': 'builtin-color-accent-0',
      },
    });
    files.files['/tmp/themes/theme-color-presets/color-1.json'] = jsonEncode({
      'id': 'color-1',
      'name': '有效预设',
      'accent': {'enabled': true, 'color': '#123456'},
    });
    files.files['/tmp/themes/theme-color-presets/color-2.json'] = 'not json';
    final controller = ThemeController(files: files);
    await controller.init();
    expect(controller.customColorPresets.single.id, 'color-1');
    expect(controller.selectedColorPresetIdFor('light'), 'theme');
    expect(controller.selectedColorPresetIdFor('dark'), 'color-1');
    expect(controller.selectedColorPresetIdFor('pixel'), 'theme');
    expect(
      controller.themeFor(Brightness.dark).tokens.colors.accent.toARGB32(),
      0xFF123456,
    );
    controller.dispose();
  });

  test('导入 / 覆盖 / 删除主题时清理该主题色预设绑定', () async {
    final files = _MemoryFiles();
    final controller = ThemeController(files: files);
    await controller.init();
    final draft = controller.newColorPresetDraft(
      name: '全局配色',
      overrides: const ThemeOverrides(
        accent: ThemeColorState(enabled: true, color: Color(0xFF112233)),
      ),
    );
    expect(
      await controller.saveColorPreset(draft, bindThemeId: 'light'),
      isTrue,
    );

    final installed = await controller.installJson(jsonEncode(_paletteJson));
    expect(installed.success, isTrue);
    expect(controller.currentId, 'test-theme');
    expect(controller.selectedColorPresetIdFor('test-theme'), 'theme');
    await controller.selectColorPreset('test-theme', draft.id);
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFF112233);

    final overwritten = await controller.installJson(jsonEncode(_paletteJson));
    expect(overwritten.success, isTrue);
    expect(controller.selectedColorPresetIdFor('test-theme'), 'theme');
    expect(controller.current.tokens.colors.accent.toARGB32(), 0xFF00FFAA);

    await controller.selectColorPreset('test-theme', draft.id);
    await controller.uninstall('test-theme');
    expect(controller.selectedColorPresetIdFor('test-theme'), 'theme');
    // 其他主题的绑定不受删除主题影响。
    expect(controller.selectedColorPresetIdFor('light'), draft.id);
    controller.dispose();
  });
}

List<int> _zip(Map<String, List<int>> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    archive.addFile(ArchiveFile(entry.key, entry.value.length, entry.value));
  }
  return ZipEncoder().encode(archive) ?? const [];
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

class _MemoryFiles implements AppFiles, BinaryAppFiles {
  final Map<String, String> files = {};
  final Map<String, List<int>> byteFiles = {};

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
    byteFiles[path] = bytes;
  }

  @override
  Future<List<int>?> readBytes(String path) async =>
      byteFiles[path] ??
      (files[path] == null ? null : utf8.encode(files[path]!));

  @override
  Future<List<int>?> pickFile() async => null;

  @override
  Future<String> saveToDownloads(String sourcePath, String fileName) async =>
      sourcePath;

  @override
  Future<void> deleteFile(String path) async {
    files.remove(path);
    byteFiles.remove(path);
  }

  @override
  Future<int?> fileSize(String path) async => null;

  @override
  Future<List<String>> listFiles(String path) async {
    final prefix = '$path/';
    final names = <String>{};
    for (final key in [...files.keys, ...byteFiles.keys]) {
      if (!key.startsWith(prefix)) continue;
      final rest = key.substring(prefix.length);
      if (rest.contains('/')) continue;
      names.add(rest);
    }
    return names.toList()..sort();
  }

  @override
  Future<List<String>> listSubdirs(String path) async => const [];

  @override
  Future<void> deleteDir(String path) async {
    final prefix = '$path/';
    files.removeWhere((key, _) => key.startsWith(prefix));
    byteFiles.removeWhere((key, _) => key.startsWith(prefix));
  }

  @override
  Future<void> createZip(String zipPath, Map<String, String> entries) async {}
}
