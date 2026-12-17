import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:toolbox_app/capabilities/files/app_files.dart';
import 'package:toolbox_app/features/themes/motion_preset_controller.dart';
import 'package:toolbox_app/ui/ui.dart';

void main() {
  const theme = DeepseekLightTheme();
  final base = theme.tokens.motion;

  test('内置动画成品覆盖操作、结果卡与控件', () {
    final enter = builtinMotionClips
        .where((clip) => clip.scope == MotionClipScope.cardOpen)
        .toList();
    final drawer = builtinMotionClips
        .where((clip) => clip.scope == MotionClipScope.drawer)
        .toList();
    final result = builtinMotionClips
        .where((clip) => clip.scope == MotionClipScope.resultCard)
        .toList();
    expect(enter.map((clip) => clip.id), [
      'builtin-enter-pop',
      'builtin-enter-slide',
    ]);
    for (final clip in enter) {
      expect(clip.scope.label, '卡片打开');
      expect(clip.cardLayers.single.effect, MotionEffectKind.press);
    }
    expect(drawer.map((clip) => clip.id), [
      'builtin-drawer-fold-x',
      'builtin-drawer-stagger',
    ]);
    expect(drawer.map((clip) => clip.menuMorph), [
      MotionMenuMorph.foldX,
      MotionMenuMorph.staggerFold,
    ]);
    expect(result.map((clip) => clip.id), [
      'builtin-result-rise',
      'builtin-result-pop',
    ]);
    expect(result.map((clip) => clip.name), ['上浮显现', '弹入显现']);
    expect(result.map((clip) => clip.scope.label), ['结果卡出现', '结果卡出现']);
    expect(result.map((clip) => clip.layers.single.effect), [
      MotionEffectKind.slideFade,
      MotionEffectKind.scaleFade,
    ]);
    for (final clip in result) {
      expect(clip.cardLayers, isEmpty);
      expect(clip.menuMorph, isNull);
    }
    expect(
      builtinMotionClips
          .where((clip) => clip.scope == MotionClipScope.control)
          .length,
      3,
    );
    expect(builtinMotionClipById('builtin-enter-slide')?.name, '上滑淡入');
    expect(builtinMotionClipById('missing'), isNull);
    expect(isBuiltinMotionClip('builtin-drawer-stagger'), isTrue);
    expect(isBuiltinMotionClip('custom-clip-1'), isFalse);
    for (final operation in MotionOperation.values) {
      expect(builtinMotionClipById(operation.defaultClipId), isNotNull);
    }
  });

  test('动画成品 JSON 往返、白名单校验与参数夹取', () {
    const clip = MotionClip(
      id: 'custom-clip-1',
      name: '弹起并上滑',
      scope: MotionClipScope.cardOpen,
      tier: MotionTier.strong,
      durationMs: 320,
      curveKey: 'easeOutBack',
      strength: 1.25,
      cardLayers: [MotionClipLayer(effect: MotionEffectKind.squish)],
      layers: [
        MotionClipLayer(
          effect: MotionEffectKind.scaleFade,
          params: {'scale': 0.85},
        ),
        MotionClipLayer(
          effect: MotionEffectKind.slideFade,
          params: {'dy': 0.16},
        ),
      ],
    );
    final json = clip.toJson();
    final restored = MotionClip.fromJson(json);
    expect(restored, isNotNull);
    expect(restored!.id, clip.id);
    expect(restored.name, clip.name);
    expect(restored.scope, MotionClipScope.cardOpen);
    expect(restored.tier, MotionTier.strong);
    expect(restored.durationMs, 320);
    expect(restored.curveKey, 'easeOutBack');
    expect(restored.strength, 1.25);
    expect(restored.cardLayers.single.effect, MotionEffectKind.squish);
    expect(restored.layers.length, 2);
    expect(restored.layers.first.params['scale'], 0.85);
    expect(restored.layers.last.params['dy'], 0.16);

    final drawer = MotionClip.fromJson({
      'id': 'd',
      'name': '抽屉',
      'scope': 'drawer',
      'tier': 'default',
      'duration': 9999,
      'curve': 'not-a-curve',
      'strength': 9,
      'menuMorph': 'staggerFold',
      'layers': [
        {
          'effect': 'slideFade',
          'params': {'dx': -1, 'dy': 0, 'unknown': 3},
        },
        {'effect': 'split'},
        {'effect': 'slideFade'},
      ],
    })!;
    expect(drawer.durationMs, 2000);
    expect(drawer.curveKey, isNull);
    expect(drawer.strength, 1.5);
    expect(drawer.menuMorph, MotionMenuMorph.staggerFold);
    expect(drawer.layers.length, 1);
    expect(drawer.layers.single.params, {'dx': -1.0, 'dy': 0.0});

    expect(
      MotionClip.fromJson({
        'id': 'x',
        'name': '空',
        'scope': 'enter',
        'layers': [
          {'effect': 'split'},
        ],
      }),
      isNull,
    );
    expect(
      MotionClip.fromJson({
        'id': '',
        'name': '空',
        'scope': 'enter',
        'layers': [
          {'effect': 'fade'},
        ],
      }),
      isNull,
    );
    final capped = MotionClip.fromJson({
      'id': 'many',
      'name': '多层',
      'scope': 'enter',
      'layers': [
        {'effect': 'fade'},
        {'effect': 'slideFade'},
        {'effect': 'scaleFade'},
        {'effect': 'sizeFade'},
        {'effect': 'dissolve'},
      ],
    })!;
    expect(capped.layers.length, maxMotionClipLayers);

    final legacy = MotionClip.fromJson({
      'id': 'legacy',
      'name': '旧版进入',
      'scope': 'enter',
      'layers': [
        {'effect': 'scaleFade'},
      ],
    })!;
    expect(legacy.scope, MotionClipScope.cardOpen);
    expect(legacy.cardLayers, isEmpty);
    final cardCapped = MotionClip.fromJson({
      'id': 'card',
      'name': '卡片',
      'scope': 'cardOpen',
      'cardLayers': [
        {'effect': 'press'},
        {'effect': 'squish'},
        {'effect': 'sink'},
      ],
      'layers': [
        {'effect': 'fade'},
      ],
    })!;
    expect(cardCapped.cardLayers.length, maxMotionClipCardLayers);
    expect(cardCapped.cardLayers.map((layer) => layer.effect), [
      MotionEffectKind.press,
      MotionEffectKind.squish,
    ]);

    final result = MotionClip.fromJson({
      'id': 'result',
      'name': '结果卡',
      'scope': 'resultCard',
      'cardLayers': [
        {'effect': 'press'},
      ],
      'layers': [
        {'effect': 'slideFade'},
        {'effect': 'scaleFade'},
        {'effect': 'fade'},
        {'effect': 'sizeFade'},
        {'effect': 'dissolve'},
      ],
    })!;
    expect(result.scope, MotionClipScope.resultCard);
    expect(result.cardLayers, isEmpty);
    expect(result.menuMorph, isNull);
    expect(result.layers.length, maxMotionClipLayers);
    expect(result.toJson()['scope'], 'resultCard');
    expect(result.toJson().containsKey('cardLayers'), isFalse);

    final materialized =
        const MotionClip(
          id: 'm',
          name: '补全',
          scope: MotionClipScope.cardOpen,
          layers: [MotionClipLayer(effect: MotionEffectKind.fade)],
        ).materialize(
          controlFallback: base.fast,
          baseFallback: base.base,
          standard: base.standard,
        );
    expect(materialized.durationMs, base.base.inMilliseconds);
    expect(materialized.curveKey, motionCurveKey(base.standard));
  });

  test('整体动画按档位与强度解析效果层', () {
    const clip = MotionClip(
      id: 'c',
      name: '缩放',
      scope: MotionClipScope.cardOpen,
      tier: MotionTier.standard,
      strength: 1.25,
      layers: [MotionClipLayer(effect: MotionEffectKind.scaleFade)],
    );
    final recipe = motionClipLayerRecipe(clip, clip.layers.first, base);
    expect(recipe.effect, MotionEffectKind.scaleFade);
    expect(recipe.tier, MotionTier.standard);
    expect(recipe.param('scale', 0), closeTo(0.875, 0.0001));
    final soft = motionClipLayerRecipe(
      clip.copyWith(tier: MotionTier.soft, strength: 1),
      clip.layers.first,
      base,
    );
    expect(soft.param('scale', 0), closeTo(0.96, 0.0001));
    final drawer = const MotionClip(
      id: 'd',
      name: '抽屉',
      scope: MotionClipScope.drawer,
      menuMorph: MotionMenuMorph.staggerFold,
      layers: [
        MotionClipLayer(
          effect: MotionEffectKind.slideFade,
          params: {'dx': -1, 'dy': 0},
        ),
      ],
    );
    final drawerRecipe = motionClipLayerRecipe(
      drawer.copyWith(strength: 0.5),
      drawer.layers.first,
      base,
    );
    expect(drawerRecipe.param('dx', 0), closeTo(-0.5, 0.0001));
    expect(drawerRecipe.param('dy', 1), closeTo(0, 0.0001));
    expect(drawer.menuMorph, MotionMenuMorph.staggerFold);
  });

  test('主题包可声明动画成品、操作选择与控件绑定并导出', () {
    const clip = MotionClip(
      id: 'theme-clip',
      name: '主题弹起',
      scope: MotionClipScope.cardOpen,
      layers: [MotionClipLayer(effect: MotionEffectKind.scaleFade)],
    );
    final palette = ThemePalette.fromJson({
      ...theme.palette.toJson(),
      'motionEffects': <String, Object>{},
      'motionClips': [
        clip.toJson(),
        {'id': 'bad'},
      ],
      'motionAssignments': {'homeCardOpen': 'theme-clip'},
      'motionBindings': {'parse.submit': 'theme-clip'},
    })!;
    final motion = buildTokens(palette).motion;
    expect(motion.clips.single.id, 'theme-clip');
    expect(motion.assignments['homeCardOpen'], 'theme-clip');
    expect(motion.bindings['parse.submit'], 'theme-clip');
    final exported = palette.toJson();
    expect((exported['motionClips'] as List).length, 1);
    expect(exported['motionAssignments'], {'homeCardOpen': 'theme-clip'});
    expect(exported['motionBindings'], {'parse.submit': 'theme-clip'});

    final child = ThemePalette.fromJson({
      ...theme.palette.toJson(),
      'id': 'child-theme',
      'name': '子主题',
      'motionClips': [
        clip.copyWith(name: '覆盖后的弹起').toJson(),
        const MotionClip(
          id: 'second',
          name: '第二个',
          scope: MotionClipScope.control,
          layers: [MotionClipLayer(effect: MotionEffectKind.press)],
        ).toJson(),
      ],
      'motionAssignments': {'homeCardOpen': 'second'},
    }, base: palette)!;
    expect(child.motionClips.length, 2);
    expect(child.motionClips.first.name, '覆盖后的弹起');
    expect(child.motionAssignments['homeCardOpen'], 'second');
    expect(child.motionBindings['parse.submit'], 'theme-clip');
  });

  test('自定义预设持久化动画成品、操作选择与控件绑定并随复制继承', () async {
    final files = _MemoryFiles();
    final store = MotionPresetStore(files: files);
    await store.init();
    final created = await store.createCopy(name: '成品方案', themeMotion: base);
    const controlClip = MotionClip(
      id: 'custom-clip-1',
      name: '三重按压',
      scope: MotionClipScope.control,
      tier: MotionTier.strong,
      durationMs: 260,
      curveKey: 'linear',
      strength: 1.25,
      layers: [
        MotionClipLayer(effect: MotionEffectKind.press),
        MotionClipLayer(effect: MotionEffectKind.squish),
        MotionClipLayer(effect: MotionEffectKind.sink),
      ],
    );
    final next = created!.copyWith(
      clips: [controlClip],
      assignments: const {'homeCardOpen': 'builtin-enter-slide'},
      bindings: const {'parse.submit': 'custom-clip-1'},
    );
    expect(await store.savePreset(next), isTrue);
    final reloaded = MotionPresetStore(files: files);
    await reloaded.init();
    final active = reloaded.activePreset!;
    expect(active.id, created.id);
    expect(active.clips.length, 1);
    expect(active.clips.single.layers.map((layer) => layer.effect), [
      MotionEffectKind.press,
      MotionEffectKind.squish,
      MotionEffectKind.sink,
    ]);
    expect(active.assignments['homeCardOpen'], 'builtin-enter-slide');
    expect(active.bindings['parse.submit'], 'custom-clip-1');
    final raw = jsonDecode(
      files.files['/tmp/clip-presets/motion-presets/${created.id}.json']!,
    ) as Map;
    expect((raw['clips'] as List).length, 1);
    expect(raw['assignments'], {'homeCardOpen': 'builtin-enter-slide'});
    expect(raw['bindings'], {'parse.submit': 'custom-clip-1'});

    final copy = await reloaded.createCopy(name: '继承方案', themeMotion: base);
    expect(copy!.clips.single.id, 'custom-clip-1');
    expect(copy.assignments['homeCardOpen'], 'builtin-enter-slide');
    expect(copy.bindings['parse.submit'], 'custom-clip-1');
    reloaded.dispose();
  });

  test('旧预设缺少动画成品字段时按空配置加载', () {
    final old = MotionPreset.fromJson({
      'id': 'old',
      'name': '旧预设',
      'color': 1,
      'events': {
        'pageEnter': {'effect': 'fade'},
      },
    })!;
    expect(old.clips, isEmpty);
    expect(old.assignments, isEmpty);
    expect(old.bindings, isEmpty);
    final json = old.toJson();
    expect(json.containsKey('clips'), isFalse);
    expect(json.containsKey('assignments'), isFalse);
    expect(json.containsKey('bindings'), isFalse);
  });
}

class _MemoryFiles implements AppFiles, BinaryAppFiles {
  final Map<String, String> files = {};

  @override
  Future<String> supportDir() async => '/tmp/clip-presets';

  @override
  Future<String> downloadsDir() async => '/tmp/clip-presets/downloads';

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
