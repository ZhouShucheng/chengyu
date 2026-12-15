import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:toolbox_app/capabilities/files/app_files.dart';
import 'package:toolbox_app/features/themes/motion_preset_controller.dart';
import 'package:toolbox_app/ui/ui.dart';

void main() {
  const theme = DeepseekLightTheme();
  final base = theme.tokens.motion;

  test('默认跟随当前主题，没有自定义预设', () async {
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
    expect(raw['version'], 2);
    expect(raw['selected'], created.id);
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
        {'id': 'custom-3', 'name': '当前主题', 'color': 3, 'events': {}},
        {'id': 'custom-4', 'name': 'Same', 'color': 4, 'events': {}},
        {'id': 'custom-5', 'name': 'same', 'color': 5, 'events': {}},
      ],
    });
    final store = MotionPresetStore(files: files);
    await store.init();
    expect(store.presets.map((item) => item.name), [
      '同名',
      '同名 2',
      '当前主题 2',
      'Same',
      'same 2',
    ]);
    expect(store.nameError('同名'), '已有同名预设');
    expect(store.nameError(' 同名 '), '已有同名预设');
    expect(store.nameError('当前主题'), isNotNull);
    expect(store.nameError('SAME'), '已有同名预设');
    expect(store.nameError('新名称'), isNull);
    expect(store.nextDefaultName(), '自定义动画 6');

    final duplicate = store.newDraft(name: '同名', themeMotion: base);
    expect(await store.savePreset(duplicate), isFalse);

    final state =
        jsonDecode(files.files['/tmp/presets/motion-presets.json']!) as Map;
    expect(state['version'], 2);
    expect(state.containsKey('presets'), isFalse);
    final names = <String>[];
    for (var index = 1; index <= 5; index += 1) {
      final raw = jsonDecode(
        files.files['/tmp/presets/motion-presets/custom-$index.json']!,
      ) as Map;
      names.add(raw['name'] as String);
    }
    expect(names, ['同名', '同名 2', '当前主题 2', 'Same', 'same 2']);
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

  test('预设缺少事件时回落到当前主题，损坏文件回到当前主题', () async {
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
}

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
