import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/features/themes/motion_preset_controller.dart';
import 'package:chengyu_app/features/themes/theme_controller.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  const theme = DeepseekLightTheme();
  final base = theme.tokens.motion;

  test('默认跟随主题默认，没有自定义预设', () async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    expect(store.followsTheme, isTrue);
    expect(store.selectedCustomPreset, isNull);
    expect(store.activePreset, isNull);
    expect(store.presets, isEmpty);
    store.dispose();
  });

  test('自定义会复制当前主题全部事件，新增预设并全局选中', () async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    final created = await store.createCopy(
      name: 'Claude 经典',
      themeMotion: base,
    );
    expect(created, isNotNull);
    expect(store.presets, hasLength(1));
    expect(store.selectedId, created!.id);
    expect(store.followsTheme, isFalse);
    expect(store.activePreset?.id, created.id);
    expect(created.events.length, MotionEvent.values.length);

    for (final event in MotionEvent.values) {
      final source = base.recipeFor(event);
      final copied = created.recipeFor(event, base);
      expect(copied.effect, source.effect, reason: event.key);
      expect(copied.tier, source.tier, reason: event.key);
      expect(copied.duration, source.duration, reason: event.key);
      expect(copied.steps, source.steps, reason: event.key);
      expect(copied.params, source.params, reason: event.key);
      expect(motionCurveKey(copied.curve), motionCurveKey(source.curve));
    }

    final raw =
        jsonDecode(files.files['/tmp/presets/motion-presets.json']!) as Map;
    expect(raw['version'], 3);
    expect(raw['bindings'], {'light': created.id});
    expect(raw.containsKey('selected'), isFalse);
    expect(raw.containsKey('presets'), isFalse);
    final presetPath = '/tmp/presets/motion-presets/${created.id}.json';
    expect(files.files.containsKey(presetPath), isTrue);
    final savedPreset = jsonDecode(files.files[presetPath]!) as Map;
    expect(savedPreset['id'], created.id);
    expect(savedPreset['name'], 'Claude 经典');
    store.dispose();
  });

  test('newDraft 只生成内存草稿，savePreset 后才落盘并选中', () async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    final draft = store.newDraft(name: '草稿', themeMotion: base);
    expect(store.presets, isEmpty);
    expect(store.followsTheme, isTrue);
    expect(files.files['/tmp/presets/motion-presets.json'], isNull);
    expect(draft.events.length, MotionEvent.values.length);

    expect(await store.savePreset(draft), isTrue);
    expect(store.presets, hasLength(1));
    expect(store.selectedId, draft.id);
    expect(store.activePreset?.name, '草稿');
    expect(files.files['/tmp/presets/motion-presets.json'], isNotNull);
    expect(
      files.files.containsKey('/tmp/presets/motion-presets/${draft.id}.json'),
      isTrue,
    );
    store.dispose();
  });

  test('编辑事件遵守白名单、保留时长并按纯事件配置持久化', () async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    final created = await store.createCopy(name: '自定义', themeMotion: base);
    final id = created!.id;
    final before = created.recipeFor(MotionEvent.pageEnter, base);

    final updated = await store.updateEvent(
      id: id,
      event: MotionEvent.pageEnter,
      effect: MotionEffectKind.fade,
      tier: MotionTier.strong,
      themeMotion: base,
    );
    expect(updated, isNotNull);
    expect(updated!.effect, MotionEffectKind.fade);
    expect(updated.tier, MotionTier.strong);
    expect(updated.duration, before.duration);

    final invalid = await store.updateEvent(
      id: id,
      event: MotionEvent.pageEnter,
      effect: MotionEffectKind.split,
      tier: MotionTier.standard,
      themeMotion: base,
    );
    expect(invalid, isNull);
    expect(
      store.activePreset!.recipeFor(MotionEvent.pageEnter, base).effect,
      MotionEffectKind.fade,
    );

    final progress = await store.updateEvent(
      id: id,
      event: MotionEvent.progressUpdate,
      effect: MotionEffectKind.runner,
      tier: MotionTier.strong,
      themeMotion: base,
    );
    expect(progress, isNotNull);
    expect(progress!.effect, MotionEffectKind.runner);
    expect(progress.param('bounce', 0), 1.0);

    final copy = await store.createCopy(name: '副本', themeMotion: base);
    expect(
      copy!.recipeFor(MotionEvent.pageEnter, base).effect,
      MotionEffectKind.fade,
    );
    expect(
      copy.recipeFor(MotionEvent.progressUpdate, base).effect,
      MotionEffectKind.runner,
    );
    store.dispose();
  });

  test('重命名、删除、切换与重启恢复', () async {
    final files = _MemoryFiles();
    final first = MotionPresetStore(files: files);
    await first.init();
    final a = await first.createCopy(name: '预设 A', themeMotion: base);
    final b = await first.createCopy(name: '预设 B', themeMotion: base);
    await first.rename(a!.id, '迷雾蓝');
    await first.updateEvent(
      id: a.id,
      event: MotionEvent.pageEnter,
      effect: MotionEffectKind.scaleFade,
      tier: MotionTier.soft,
      themeMotion: base,
    );
    await first.select(a.id);
    first.dispose();

    final second = MotionPresetStore(files: files);
    await second.init();
    expect(second.presets.map((item) => item.name), ['迷雾蓝', '预设 B']);
    expect(second.selectedId, a.id);
    expect(
      second.activePreset!.recipeFor(MotionEvent.pageEnter, base).effect,
      MotionEffectKind.scaleFade,
    );

    await second.delete(a.id);
    expect(second.followsTheme, isTrue);
    expect(second.activePreset, isNull);
    expect(second.presets.map((item) => item.id), [b!.id]);
    second.dispose();

    final third = MotionPresetStore(files: files);
    await third.init();
    expect(third.followsTheme, isTrue);
    expect(third.presets.map((item) => item.name), ['预设 B']);
    third.dispose();
  });

  test('预设名称唯一：拒绝重名 / 内置名 / 大小写冲突，旧同名自动迁移', () async {
    final files = _MemoryFiles();
    files.files['/tmp/presets/motion-presets.json'] = jsonEncode({
      'version': 1,
      'selected': 'custom-1',
      'presets': [
        {'id': 'custom-1', 'name': '同名', 'color': 1, 'events': {}},
        {'id': 'custom-2', 'name': '同名', 'color': 2, 'events': {}},
        {'id': 'custom-3', 'name': '主题默认', 'color': 3, 'events': {}},
        {'id': 'custom-4', 'name': 'Same', 'color': 4, 'events': {}},
        {'id': 'custom-5', 'name': 'same', 'color': 5, 'events': {}},
      ],
    });
    final store = MotionPresetStore(files: files);
    await store.init();
    expect(store.presets.map((item) => item.name), [
      '同名',
      '同名 2',
      '主题默认 2',
      'Same',
      'same 2',
    ]);
    expect(store.nameError('同名'), '已有同名预设');
    expect(store.nameError(' 同名 '), '已有同名预设');
    expect(store.nameError('主题默认'), isNotNull);
    expect(store.nameError('SAME'), '已有同名预设');
    expect(store.nameError('新名称'), isNull);
    expect(store.nextDefaultName(), '自定义动画 6');

    final duplicate = store.newDraft(name: '同名', themeMotion: base);
    expect(await store.savePreset(duplicate), isFalse);

    final state =
        jsonDecode(files.files['/tmp/presets/motion-presets.json']!) as Map;
    expect(state['version'], 3);
    expect(state['bindings'], {'light': 'custom-1'});
    expect(state.containsKey('presets'), isFalse);
    final names = <String>[];
    for (var index = 1; index <= 5; index += 1) {
      final raw = jsonDecode(
        files.files['/tmp/presets/motion-presets/custom-$index.json']!,
      ) as Map;
      names.add(raw['name'] as String);
    }
    expect(names, ['同名', '同名 2', '主题默认 2', 'Same', 'same 2']);
    store.dispose();
  });

  test('两个通用内置预设不可编辑，选择可持久化，仓库有对应文件', () async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    expect(store.builtInPresets.map((item) => item.name), ['轻简', '灵动']);
    for (final preset in store.builtInPresets) {
      expect(preset.events.length, MotionEvent.values.length);
    }
    expect(store.nameError('轻简'), isNotNull);
    expect(store.nameError('灵动'), isNotNull);

    await store.select('builtin-lively');
    expect(store.activePreset?.id, 'builtin-lively');
    expect(store.selectedCustomPreset, isNull);
    expect(store.selectedBuiltInPreset?.name, '灵动');

    expect(
      await store.savePreset(store.builtInPresets.first.copyWith(name: '改名')),
      isFalse,
    );
    expect(await store.rename('builtin-lively', '改名'), isFalse);
    await store.delete('builtin-lively');
    expect(store.activePreset?.id, 'builtin-lively');
    expect(
      await store.updateEvent(
        id: 'builtin-brief',
        event: MotionEvent.pageEnter,
        effect: MotionEffectKind.fade,
        tier: MotionTier.soft,
        themeMotion: base,
      ),
      isNull,
    );
    store.dispose();

    final reloaded = MotionPresetStore(files: files);
    await reloaded.init();
    expect(reloaded.selectedId, 'builtin-lively');
    expect(reloaded.activePreset?.name, '灵动');
    reloaded.dispose();

    for (final preset in builtInMotionPresets) {
      final file = File('motion-presets/${preset.name}.json');
      expect(file.existsSync(), isTrue, reason: preset.name);
      final json = jsonDecode(await file.readAsString()) as Map;
      expect(json['id'], preset.id);
      expect(json['name'], preset.name);
      expect((json['events'] as Map).length, MotionEvent.values.length);
    }
  });

  test('预设缺少事件时回落到主题默认，损坏文件回到主题默认', () async {
    final files = _MemoryFiles();
    files.files['/tmp/presets/motion-presets.json'] = jsonEncode({
      'version': 1,
      'selected': 'custom-1',
      'presets': [
        {
          'id': 'custom-1',
          'name': '缺省事件',
          'color': 1,
          'events': {
            'pageEnter': {
              'effect': 'fade',
              'tier': 'strong',
              'duration': 180,
              'curve': 'linear',
            },
          },
        },
      ],
    });
    final store = MotionPresetStore(files: files);
    await store.init();
    expect(store.selectedId, 'custom-1');
    expect(
      store.activePreset!.recipeFor(MotionEvent.pageEnter, base).effect,
      MotionEffectKind.fade,
    );
    final fallback = store.activePreset!.recipeFor(
      MotionEvent.dialogOpen,
      base,
    );
    expect(fallback.effect, base.recipeFor(MotionEvent.dialogOpen).effect);
    expect(fallback.duration, base.recipeFor(MotionEvent.dialogOpen).duration);
    store.dispose();

    final corruptFiles = _MemoryFiles();
    corruptFiles.files['/tmp/presets/motion-presets.json'] = 'not json';
    final corrupted = MotionPresetStore(files: corruptFiles);
    await corrupted.init();
    expect(corrupted.followsTheme, isTrue);
    expect(corrupted.presets, isEmpty);
    corrupted.dispose();
  });
  test('每个主题分别绑定动画预设，切换主题恢复各自选择', () async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init(activeThemeId: 'light');
    expect(store.followsTheme, isTrue);
    expect(store.bindingFor('dark'), MotionPresetStore.themePresetId);

    final created = await store.createCopy(name: '浅色专属', themeMotion: base);
    expect(store.selectedId, created!.id);
    expect(store.bindingFor('light'), created.id);

    store.activateTheme('dark');
    expect(store.followsTheme, isTrue);
    expect(store.activePreset, isNull);

    store.activateTheme('light');
    expect(store.selectedId, created.id);
    expect(store.activePreset?.id, created.id);

    await store.select('builtin-lively');
    expect(store.bindingFor('light'), 'builtin-lively');
    store.activateTheme('dark');
    expect(store.followsTheme, isTrue);
    await store.select('builtin-brief');
    expect(store.bindingFor('dark'), 'builtin-brief');

    var raw =
        jsonDecode(files.files['/tmp/presets/motion-presets.json']!) as Map;
    expect(raw['version'], 3);
    expect(raw['bindings'], {
      'light': 'builtin-lively',
      'dark': 'builtin-brief',
    });
    store.dispose();

    final reloaded = MotionPresetStore(files: files);
    await reloaded.init(activeThemeId: 'light');
    expect(reloaded.selectedId, 'builtin-lively');
    reloaded.activateTheme('dark');
    expect(reloaded.selectedId, 'builtin-brief');
    reloaded.activateTheme('light');
    expect(reloaded.selectedId, 'builtin-lively');

    // 手动选回「主题默认」解除当前主题绑定，其他主题不受影响。
    await reloaded.select(MotionPresetStore.themePresetId);
    expect(reloaded.followsTheme, isTrue);
    expect(reloaded.bindingFor('dark'), 'builtin-brief');
    reloaded.activateTheme('dark');
    expect(reloaded.selectedId, 'builtin-brief');
    reloaded.activateTheme('light');
    expect(reloaded.followsTheme, isTrue);

    raw = jsonDecode(files.files['/tmp/presets/motion-presets.json']!) as Map;
    expect(raw['bindings'], {'dark': 'builtin-brief'});
    reloaded.dispose();
  });

  test('旧版 v2 selected 迁移为当前生效主题的绑定', () async {
    final files = _MemoryFiles();
    final first = MotionPresetStore(files: files);
    await first.init(activeThemeId: 'light');
    final created = await first.createCopy(name: '旧版选择', themeMotion: base);
    first.dispose();

    files.files['/tmp/presets/motion-presets.json'] = jsonEncode({
      'version': 2,
      'selected': created!.id,
    });
    final migrated = MotionPresetStore(files: files);
    await migrated.init(activeThemeId: 'dark');
    expect(migrated.selectedId, created.id);
    expect(migrated.bindingFor('dark'), created.id);
    expect(migrated.bindingFor('light'), MotionPresetStore.themePresetId);
    final raw =
        jsonDecode(files.files['/tmp/presets/motion-presets.json']!) as Map;
    expect(raw['version'], 3);
    expect(raw['bindings'], {'dark': created.id});
    migrated.activateTheme('light');
    expect(migrated.followsTheme, isTrue);
    migrated.dispose();
  });

  test('删除预设清理所有主题绑定，清除主题绑定只影响该主题', () async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init(activeThemeId: 'light');
    final created = await store.createCopy(name: '双主题绑定', themeMotion: base);
    await store.select('builtin-lively');
    store.activateTheme('dark');
    await store.select(created!.id);
    expect(store.bindings, {'light': 'builtin-lively', 'dark': created.id});

    await store.delete(created.id);
    expect(store.followsTheme, isTrue);
    expect(store.bindings, {'light': 'builtin-lively'});
    store.activateTheme('light');
    expect(store.selectedId, 'builtin-lively');

    await store.clearThemeBinding('light');
    expect(store.followsTheme, isTrue);
    expect(store.bindings, isEmpty);
    final raw =
        jsonDecode(files.files['/tmp/presets/motion-presets.json']!) as Map;
    expect(raw['bindings'], isEmpty);
    store.dispose();
  });

  test('新建 / 覆盖主题回到主题默认，切换回旧主题恢复绑定，删除主题清理绑定', () async {
    final files = _MemoryFiles();
    final motion = MotionPresetStore(files: files);
    final theme = ThemeController(
      files: files,
      onThemeInstalled: (themeId) => motion.clearThemeBinding(themeId),
      onThemeUninstalled: (themeId) => motion.clearThemeBinding(themeId),
    );
    await theme.init();
    await motion.init(activeThemeId: theme.currentId);
    theme.addListener(() => motion.activateTheme(theme.currentId));

    final created = await motion.createCopy(name: '浅色专属', themeMotion: base);
    expect(motion.selectedId, created!.id);

    final installed = await theme.installJson(jsonEncode(_testThemeJson));
    expect(installed.success, isTrue);
    expect(theme.currentId, 'test-theme');
    expect(motion.activeThemeId, 'test-theme');
    expect(motion.followsTheme, isTrue);

    await motion.select('builtin-lively');
    expect(motion.bindingFor('test-theme'), 'builtin-lively');

    await theme.select('light');
    expect(motion.selectedId, created.id);
    await theme.select('test-theme');
    expect(motion.selectedId, 'builtin-lively');

    // 覆盖同 id 主题也会清除旧绑定并回到当前主题。
    final overwritten = await theme.installJson(jsonEncode(_testThemeJson));
    expect(overwritten.success, isTrue);
    expect(motion.bindingFor('test-theme'), MotionPresetStore.themePresetId);
    expect(motion.followsTheme, isTrue);

    await theme.select('light');
    expect(motion.selectedId, created.id);

    await theme.select('test-theme');
    await motion.select('builtin-brief');
    expect(motion.bindingFor('test-theme'), 'builtin-brief');
    await theme.uninstall('test-theme');
    expect(motion.bindingFor('test-theme'), MotionPresetStore.themePresetId);
    expect(theme.currentId, 'light');
    expect(motion.activeThemeId, 'light');
    expect(motion.selectedId, created.id);

    theme.dispose();
    motion.dispose();
  });
}

const _testThemeJson = {
  'version': 1,
  'format': 'chengyu-theme',
  'id': 'test-theme',
  'name': '测试主题',
  'mode': '夜间',
  'colors': {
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
  },
};

class _MemoryFiles implements AppFiles, BinaryAppFiles {
  final Map<String, String> files = {};

  @override
  Future<String> supportDir() async => '/tmp/presets';

  @override
  Future<String> downloadsDir() async => '/tmp/presets/downloads';

  @override
  Future<String?> readText(String path) async => files[path];

  @override
  Future<void> writeText(String path, String content) async {
    files[path] = content;
  }

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {}

  @override
  Future<List<int>?> pickFile() async => null;

  @override
  Future<String> saveToDownloads(String sourcePath, String fileName) async =>
      sourcePath;

  @override
  Future<void> deleteFile(String path) async {
    files.remove(path);
  }

  @override
  Future<List<int>?> readBytes(String path) async => null;

  @override
  Future<List<String>> listFiles(String path) async {
    final prefix = '$path/';
    final names = <String>{};
    for (final key in files.keys) {
      if (!key.startsWith(prefix)) continue;
      final rest = key.substring(prefix.length);
      if (rest.contains('/')) continue;
      names.add(rest);
    }
    return names.toList()..sort();
  }

  @override
  Future<int?> fileSize(String path) async => null;

  @override
  Future<List<String>> listSubdirs(String path) async => const [];

  @override
  Future<void> deleteDir(String path) async {}

  @override
  Future<void> createZip(String zipPath, Map<String, String> entries) async {}
}
