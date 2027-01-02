import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  test('触发器词表固定 21 项，分类、驱动与解析稳定', () {
    expect(MotionTriggerKind.values, hasLength(21));
    final keys = MotionTriggerKind.values.map((item) => item.key).toSet();
    expect(keys, hasLength(21));
    for (final trigger in MotionTriggerKind.values) {
      expect(MotionTriggerKind.parse(trigger.key), trigger);
      expect(trigger.label, isNotEmpty);
      expect(trigger.driver, isNotNull);
    }
    expect(MotionTriggerKind.parse('pageEnter'), isNull);
    expect(MotionTriggerKind.surfaceOpen.key, 'surface.open');
    expect(MotionTriggerKind.tap.driver, MotionDriver.replay);
    expect(MotionTriggerKind.emptyReveal.key, 'empty.reveal');
    expect(MotionTriggerKind.emptyReveal.label, '空状态出现');
    expect(MotionTriggerKind.emptyReveal.driver, MotionDriver.replay);
    expect(MotionTriggerKind.press.driver, MotionDriver.state);
    expect(MotionTriggerKind.progressChange.driver, MotionDriver.progress);
    expect(MotionTriggerKind.loadingLoop.driver, MotionDriver.loop);
    expect(MotionTriggerKind.ambient.driver, MotionDriver.ambient);
    expect(MotionTriggerKind.routeEnter.isExit, isFalse);
    expect(MotionTriggerKind.routeExit.isExit, isTrue);
    expect(
      MotionTriggerKind.surfaceOpen.usesFastFor({'surface': 'dialog'}),
      isTrue,
    );
    expect(
      MotionTriggerKind.surfaceOpen.usesFastFor({'surface': 'sheet'}),
      isFalse,
    );
    expect(
      MotionTriggerKind.surfaceOpen.usesFastFor({'surface': 'drawer'}),
      isFalse,
    );
  });

  test('全局触发器条目覆盖各分类，键唯一且不包含局部等待循环', () {
    final entries = motionGlobalTriggerEntries;
    expect(
      entries.map((entry) => entry.key).toSet(),
      hasLength(entries.length),
    );
    expect(
      entries.any((entry) => entry.trigger == MotionTriggerKind.loadingLoop),
      isFalse,
    );
    expect(
      entries
          .where((entry) => entry.trigger == MotionTriggerKind.surfaceOpen)
          .map((entry) => entry.match['surface']),
      containsAll(['dialog', 'popover', 'sheet', 'drawer', 'toast']),
    );
    expect(
      entries.map((entry) => entry.trigger.category).toSet(),
      containsAll(MotionTriggerCategory.values),
    );
  });

  test('Material 3 弹簧 token、内置手感成品与 JSON 往返', () {
    expect(motionSpringFor('standardFastSpatial'), Springs.standardFastSpatial);
    expect(motionSpringFor('expressiveSlowSpatial'), isNotNull);
    expect(motionSpringFor('not-a-spring'), isNull);
    expect(
      builtinMotionProfile.programs['builtin.press']!.springKey,
      'standardFastSpatial',
    );
    expect(
      builtinMotionProfile.programs['builtin.sheet.slide']!.springKey,
      'standardDefaultSpatial',
    );
    expect(
      builtinMotionProfile.programs['builtin.enter.sharedAxis']!.springKey,
      'standardDefaultSpatial',
    );
    expect(
      builtinMotionProfile.programs['builtin.exit.sharedAxis']!.springKey,
      'standardDefaultSpatial',
    );
    final restored = MotionProgram.fromJson({
      'id': 'spring',
      'name': '弹簧',
      'spring': 'expressiveDefaultSpatial',
      'layers': [
        {'effect': 'scaleFade'},
      ],
    })!;
    expect(restored.springKey, 'expressiveDefaultSpatial');
    expect(restored.spring, Springs.expressiveDefaultSpatial);
    expect(restored.toJson()['spring'], 'expressiveDefaultSpatial');
    final invalid = MotionProgram.fromJson({
      'id': 'bad-spring',
      'name': '无弹簧',
      'spring': 'nope',
      'layers': [
        {'effect': 'fade'},
      ],
    })!;
    expect(invalid.springKey, isNull);
    final resolved = resolvedMotionFrom(
      program: restored,
      trigger: MotionTriggerKind.press,
      fast: const Duration(milliseconds: 90),
      base: const Duration(milliseconds: 150),
      standard: Curves.easeOutCubic,
    );
    expect(resolved.spring, Springs.expressiveDefaultSpatial);
    expect(resolved.springProgress(0.5), greaterThan(0.8));

    ResolvedMotion resolveBuiltin(String id, MotionTriggerKind trigger) =>
        resolvedMotionFrom(
          program: builtinMotionProfile.programs[id]!,
          trigger: trigger,
          fast: const Duration(milliseconds: 90),
          base: const Duration(milliseconds: 150),
          standard: Curves.easeOutCubic,
        );
    final sharedAxis = resolveBuiltin(
      'builtin.enter.sharedAxis',
      MotionTriggerKind.routeEnter,
    );
    expect(sharedAxis.sharedAxisDx, closeTo(0.08, 1e-9));
    expect(
      resolveBuiltin(
        'builtin.enter.slideUp',
        MotionTriggerKind.routeEnter,
      ).sharedAxisDx,
      isNull,
    );
    expect(
      resolveBuiltin('builtin.fade', MotionTriggerKind.routeEnter).sharedAxisDx,
      isNull,
    );
    expect(
      resolveBuiltin(
        'builtin.scale',
        MotionTriggerKind.routeEnter,
      ).sharedAxisDx,
      isNull,
    );
    final patched = motionProfilePatchFromTemplates({
      'route.enter': {
        'effect': 'slideFade',
        'params': {'dx': 0.07, 'dy': 0},
        'spring': 'standardFastSpatial',
      },
    });
    final patchedMotion = patched.resolve(MotionTriggerKind.routeEnter)!;
    expect(patchedMotion.program.springKey, 'standardFastSpatial');
    final patchedResolved = resolvedMotionFrom(
      program: patchedMotion.program,
      trigger: MotionTriggerKind.routeEnter,
      fast: const Duration(milliseconds: 90),
      base: const Duration(milliseconds: 150),
      standard: Curves.easeOutCubic,
    );
    expect(patchedResolved.spring, Springs.standardFastSpatial);
    expect(patchedResolved.sharedAxisDx, closeTo(0.07, 1e-9));
  });

  test('模板按驱动能力过滤；press / tap / loading 各有限定', () {
    expect(
      motionTemplateAllowedForTrigger(
        MotionEffectKind.press,
        MotionTriggerKind.press,
      ),
      isTrue,
    );
    expect(
      motionTemplateAllowedForTrigger(
        MotionEffectKind.press,
        MotionTriggerKind.tap,
      ),
      isFalse,
    );
    expect(
      motionTemplateAllowedForTrigger(
        MotionEffectKind.fireworks,
        MotionTriggerKind.tap,
      ),
      isTrue,
    );
    expect(
      motionTemplateAllowedForTrigger(
        MotionEffectKind.fill,
        MotionTriggerKind.progressChange,
      ),
      isTrue,
    );
    expect(
      motionTemplateAllowedForTrigger(
        MotionEffectKind.breathe,
        MotionTriggerKind.loadingLoop,
      ),
      isTrue,
    );
    expect(
      motionTemplateAllowedForTrigger(
        MotionEffectKind.rain,
        MotionTriggerKind.ambient,
      ),
      isTrue,
    );
    expect(
      motionTemplateAllowedForTrigger(
        MotionEffectKind.rain,
        MotionTriggerKind.tap,
      ),
      isFalse,
    );
    expect(
      motionTemplatesForTrigger(MotionTriggerKind.press),
      containsAll([
        MotionEffectKind.press,
        MotionEffectKind.squish,
        MotionEffectKind.sink,
        MotionEffectKind.none,
      ]),
    );
  });

  test('作用域解析与匹配键', () {
    expect(const MotionTargetScope.global().key, 'global');
    expect(
      const MotionTargetScope(MotionScopeLevel.anchor, 'recommendSource').key,
      'anchor:recommendSource',
    );
    expect(
      MotionTargetScope.parse('anchor:recommendSource'),
      const MotionTargetScope(MotionScopeLevel.anchor, 'recommendSource'),
    );
    expect(MotionTargetScope.parse('global'), const MotionTargetScope.global());
    expect(MotionTargetScope.parse('nope'), isNull);
    expect(
      bindingKey(
        trigger: MotionTriggerKind.surfaceOpen,
        scope: const MotionTargetScope.global(),
        match: {'b': '2', 'a': '1'},
      ),
      bindingKey(
        trigger: MotionTriggerKind.surfaceOpen,
        scope: const MotionTargetScope.global(),
        match: {'a': '1', 'b': '2'},
      ),
    );
  });

  test('程序 JSON 往返、层数上限、字段夹取与默认值', () {
    const program = MotionProgram(
      id: 'custom-1',
      name: '组合',
      tier: MotionTier.strong,
      durationMs: 320,
      curveKey: 'easeOutBack',
      steps: 8,
      strength: 1.25,
      menuMorph: MotionMenuMorph.staggerFold,
      layers: [
        MotionLayer(
          effect: MotionEffectKind.scaleFade,
          params: {'scale': 0.85},
        ),
        MotionLayer(
          effect: MotionEffectKind.slideFade,
          params: {'dy': 0.16},
          start: 0.2,
          end: 0.9,
        ),
      ],
    );
    final restored = MotionProgram.fromJson(
      jsonDecode(jsonEncode(program.toJson())),
    )!;
    expect(restored.id, program.id);
    expect(restored.name, program.name);
    expect(restored.tier, MotionTier.strong);
    expect(restored.durationMs, 320);
    expect(restored.curveKey, 'easeOutBack');
    expect(restored.steps, 8);
    expect(restored.strength, 1.25);
    expect(restored.menuMorph, MotionMenuMorph.staggerFold);
    expect(restored.layers, hasLength(2));
    expect(restored.layers.last.start, 0.2);
    expect(restored.layers.last.end, 0.9);
    expect(restored.layers.last.params['dy'], 0.16);

    final dirty = MotionProgram.fromJson({
      'id': 'dirty',
      'name': '夹取',
      'tier': 'strong',
      'duration': 99999,
      'curve': 'unknown',
      'steps': 99,
      'strength': 9,
      'layers': [
        {
          'effect': 'fireworks',
          'params': {'count': 999, 'spread': -1, 'bogus': 3},
        },
        for (var i = 0; i < 8; i += 1) {'effect': 'fade'},
      ],
    })!;
    expect(dirty.durationMs, maxMotionProgramDurationMs);
    expect(dirty.curveKey, isNull);
    expect(dirty.steps, isNull);
    expect(dirty.strength, 1.5);
    expect(dirty.layers, hasLength(maxMotionProgramLayers));

    final resolved = resolvedMotionFrom(
      program: dirty,
      trigger: MotionTriggerKind.tap,
      fast: const Duration(milliseconds: 90),
      base: const Duration(milliseconds: 150),
      standard: Curves.easeOutCubic,
    );
    final first = resolved.layers.first.recipe;
    expect(first.param('count', 0), 32);
    expect(first.param('spread', 0), closeTo(0.6, 1e-9));
    expect(first.params.containsKey('bogus'), isFalse);

    final empty = MotionProgram.fromJson({
      'id': 'none',
      'name': '无',
      'layers': <Object>[],
    })!;
    expect(empty.isNone, isTrue);
    expect(
      MotionProgram.fromJson({'id': '', 'name': 'x', 'layers': []}),
      isNull,
    );
    expect(
      MotionProgram.fromJson({
        'id': 'bad',
        'name': 'x',
        'layers': [
          {'effect': 'unknown'},
        ],
      }),
      isNull,
    );
  });

  test('视觉成品 JSON 往返、白名单校验与触发器限制', () {
    final restored = MotionProgram.fromJson({
      'id': 'builtin.empty.musicRecord',
      'name': '唱片声波',
      'duration': 3000,
      'visual': 'musicRecord',
      'layers': <Object>[],
    })!;
    expect(restored.visual, MotionVisualKind.musicRecord);
    expect(restored.durationMs, 3000);
    expect(restored.toJson()['visual'], 'musicRecord');
    expect(
      MotionProgram.fromJson({
        'id': 'bad-visual',
        'name': '非法素材',
        'visual': 'assets/evil.json',
        'layers': <Object>[],
      })!.visual,
      isNull,
    );
    expect(
      motionProgramCompatibleWithTrigger(
        restored,
        MotionTriggerKind.emptyReveal,
      ),
      isTrue,
    );
    expect(
      motionProgramCompatibleWithTrigger(restored, MotionTriggerKind.tap),
      isFalse,
    );
    final catalog = builtinMotionPrograms['builtin.empty.musicRecord']!;
    expect(catalog.name, '唱片声波');
    expect(catalog.visual, MotionVisualKind.musicRecord);
    expect(catalog.isNone, isFalse);
    expect(catalog.hasLayerMotion, isFalse);
    expect(
      MotionVisualKind.parse('assets/motion/empty_music_record.json'),
      isNull,
    );
    expect(
      MotionVisualKind.musicRecord.asset,
      'assets/motion/empty_music_record.json',
    );
    expect(
      MotionProgram.fromJson({
        'id': 'none-visual',
        'name': '无视觉',
        'layers': <Object>[],
      })!.toJson().containsKey('visual'),
      isFalse,
    );
    expect(
      MotionProgram.fromJson({
        'id': 'bad-visual-type',
        'name': '错误类型',
        'visual': 42,
        'layers': <Object>[],
      })!.visual,
      isNull,
    );
    final resolved = resolvedMotionFrom(
      program: catalog,
      trigger: MotionTriggerKind.emptyReveal,
      fast: const Duration(milliseconds: 90),
      base: const Duration(milliseconds: 150),
      standard: Curves.easeOutCubic,
    );
    expect(resolved.isNone, isFalse);
    expect(resolved.hasLayerMotion, isFalse);
    expect(motionProgramLayerSummary(resolved), '唱片声波');
    expect(motionProgramShortLabel(resolved), '唱片声波');
  });

  test('主题高级 motionProfile 支持受控视觉字段并随导出往返', () {
    final clean = ThemePalette.fromJson({
      ...DeepseekLightTheme().palette.toJson(),
      'motionProfile': <String, Object>{},
    })!;
    final custom = ThemePalette.fromJson({
      'id': 'visual-motion',
      'name': '空状态主题',
      'format': 'chengyu-theme',
      'motionProfile': {
        'programs': [
          {
            'id': 'theme.music.empty',
            'name': '唱片声波',
            'duration': 3000,
            'visual': 'musicRecord',
            'layers': <Object>[],
          },
          {
            'id': 'theme.evil',
            'name': '非法路径',
            'visual': 'assets/motion/evil.json',
            'layers': [
              {'effect': 'fade'},
            ],
          },
        ],
        'bindings': [
          {
            'trigger': 'empty.reveal',
            'scope': 'anchor:musicEmpty',
            'program': 'theme.music.empty',
          },
          {
            'trigger': 'empty.reveal',
            'scope': 'global',
            'program': 'theme.evil',
          },
        ],
      },
    }, base: clean)!;
    expect(
      custom.motionProfile.programs['theme.music.empty']!.visual,
      MotionVisualKind.musicRecord,
    );
    expect(custom.motionProfile.programs['theme.evil']!.visual, isNull);
    final exported = custom.toJson()['motionProfile'] as Map;
    final programs = exported['programs'] as List;
    expect(programs.first['visual'], 'musicRecord');
    expect((programs.last as Map).containsKey('visual'), isFalse);
    final restored = ThemePalette.fromJson(custom.toJson(), base: clean)!;
    expect(restored.motionProfile, custom.motionProfile);
    final effective = effectiveMotionProfile(buildTokens(restored).motion);
    final music = effective.resolve(
      MotionTriggerKind.emptyReveal,
      target: MotionAnchorIds.musicEmptyTarget,
    )!;
    expect(music.program.visual, MotionVisualKind.musicRecord);
    expect(music.program.isNone, isFalse);
    expect(
      effective.resolve(MotionTriggerKind.emptyReveal)!.program.visual,
      isNull,
    );
  });

  test('程序解析：档位、参数覆盖、强度、曲线步进与层时间窗口', () {
    const program = MotionProgram(
      id: 'p',
      name: 'p',
      tier: MotionTier.strong,
      strength: 0.75,
      steps: 4,
      curveKey: 'linear',
      layers: [
        MotionLayer(effect: MotionEffectKind.fireworks),
        MotionLayer(
          effect: MotionEffectKind.slideFade,
          params: {'dx': 0.5, 'dy': 0.2},
          start: 0.5,
          end: 1.0,
        ),
      ],
    );
    final motion = resolvedMotionFrom(
      program: program,
      trigger: MotionTriggerKind.tap,
      fast: const Duration(milliseconds: 90),
      base: const Duration(milliseconds: 150),
      standard: Curves.easeOutCubic,
    );
    expect(motion.baseDuration, const Duration(milliseconds: 90));
    expect(motion.program.strength, 0.75);
    expect(motion.layers.first.recipe.param('count', 0), 14); // (18*0.75).round
    expect(motion.layers.first.recipe.param('spread', 0), 1.25 * 0.75);
    expect(motion.layers.last.recipe.param('dx', 0), 0.5 * 0.75);
    expect(motion.layers.last.recipe.param('dy', 0), 0.2 * 0.75);
    expect(motion.layerProgress(motion.layers.last, 0.2), 0);
    expect(motion.layerProgress(motion.layers.last, 0.5), 0);
    expect(motion.layerProgress(motion.layers.last, 0.75), 0.5);
    expect(motion.layerProgress(motion.layers.last, 1.0), 1);
    // linear + 4 帧步进：0.6 -> 0.5
    expect(motion.ease(0.6), closeTo(0.5, 1e-9));
  });

  test('内置方案完整：所有全局触发器与特殊目标都有默认绑定', () {
    final profile = builtinMotionProfile;
    for (final binding in profile.bindings.values) {
      expect(
        profile.programs.containsKey(binding.programId),
        isTrue,
        reason: binding.key,
      );
    }
    for (final entry in motionGlobalTriggerEntries) {
      final resolution = profile.resolve(entry.trigger, match: entry.match);
      expect(resolution, isNotNull, reason: entry.key);
      if (entry.trigger != MotionTriggerKind.ambient &&
          entry.trigger != MotionTriggerKind.emptyReveal) {
        expect(resolution!.program.isNone, isFalse, reason: entry.key);
      }
    }
    for (final entry in motionTargetEntries) {
      final resolution = profile.resolve(
        entry.trigger,
        target: entry.target,
        match: entry.match,
      );
      expect(resolution, isNotNull, reason: entry.key);
    }
    final recommend = profile.resolve(
      MotionTriggerKind.tap,
      target: const MotionTarget(anchorId: MotionAnchorIds.recommendSource),
    )!;
    expect(recommend.program.id, 'builtin.tap.snow');
    expect(recommend.scope.level, MotionScopeLevel.anchor);

    final musicEmpty = profile.resolve(
      MotionTriggerKind.emptyReveal,
      target: MotionAnchorIds.musicEmptyTarget,
    )!;
    expect(musicEmpty.program.id, 'builtin.empty.musicRecord');
    expect(musicEmpty.program.visual, MotionVisualKind.musicRecord);
    expect(musicEmpty.scope.level, MotionScopeLevel.anchor);
    final globalEmpty = profile.resolve(MotionTriggerKind.emptyReveal)!;
    expect(globalEmpty.program.id, builtinNoneProgramId);

    final homeCard = profile.resolve(
      MotionTriggerKind.routeEnter,
      target: const MotionTarget(
        instanceId: 'homeCard.parse',
        anchorId: MotionAnchorIds.homeCard,
      ),
    )!;
    expect(homeCard.program.id, 'builtin.scale');
    expect(homeCard.scope.level, MotionScopeLevel.anchor);

    final drawerOpen = profile.resolve(
      MotionTriggerKind.surfaceOpen,
      target: const MotionTarget(
        anchorId: MotionAnchorIds.drawer,
        surfaceId: 'drawer',
      ),
      match: {'surface': 'drawer'},
    )!;
    expect(drawerOpen.program.id, 'builtin.drawer.slide');
    final dialogOpen = profile.resolve(
      MotionTriggerKind.surfaceOpen,
      match: {'surface': 'dialog'},
    )!;
    expect(dialogOpen.program.id, 'builtin.scale');
  });

  test('动画目录与事件白名单完整，默认值都在白名单内且语义匹配', () {
    final entryKeys = {
      for (final entry in motionGlobalTriggerEntries) entry.key,
    };
    expect(motionGlobalWhitelists.keys.toSet(), {...entryKeys, 'loading.loop'});
    for (final program in builtinMotionPrograms.values) {
      expect(program.id, isNotEmpty);
      expect(program.name, isNotEmpty);
    }
    for (final entry in motionGlobalTriggerEntries) {
      final whitelist = motionWhitelistForGlobalEntry(entry);
      expect(whitelist, isNotEmpty, reason: entry.key);
      expect(whitelist.toSet(), hasLength(whitelist.length), reason: entry.key);
      expect(whitelist, contains(builtinNoneProgramId), reason: entry.key);
      for (final id in whitelist) {
        final program = motionCatalogProgram(id);
        expect(program, isNotNull, reason: '${entry.key}: $id');
        expect(
          motionProgramCompatibleWithTrigger(program!, entry.trigger),
          isTrue,
          reason: '${entry.key}: $id',
        );
      }
      expect(
        whitelist,
        contains(motionGlobalDefaultSelections[entry.key]),
        reason: entry.key,
      );
    }
    for (final entry in motionTargetEntries) {
      final whitelist = motionWhitelistForTarget(entry);
      expect(whitelist, isNotEmpty, reason: entry.key);
      final fallback = motionTargetDefaultSelections[entry.key];
      if (!entry.canInherit) {
        expect(fallback, isNotNull, reason: entry.key);
      }
      if (fallback != null && fallback != motionInheritSelection) {
        expect(whitelist, contains(fallback), reason: entry.key);
      }
    }
    final defaults = defaultMotionSelections();
    expect(defaults.keys, containsAll(entryKeys));
    expect(defaults.keys, containsAll(motionTargetEntries.map((e) => e.key)));
    for (final entry in motionGlobalTriggerEntries) {
      expect(
        motionProgramAllowedForEvent(entry.key, defaults[entry.key]!),
        isTrue,
      );
      expect(
        motionSelectionsFromProfile(motionProfileFromSelections(defaults)),
        defaults,
      );
    }
    // 语义白名单排除明显不合适的效果组合。
    expect(
      motionWhitelistForGlobalEntry(
        motionGlobalTriggerEntries.firstWhere((e) => e.key == 'item.add'),
      ),
      isNot(contains('builtin.shatter')),
    );
    expect(
      motionWhitelistForEvent('tab.switch'),
      isNot(contains('builtin.fireworks')),
    );
    expect(motionWhitelistForEvent('action.fail'), [
      'builtin.shake',
      builtinNoneProgramId,
    ]);
    expect(motionWhitelistForEvent('empty.reveal'), [
      'builtin.empty.musicRecord',
      'builtin.fade',
      'builtin.scale',
      'builtin.enter.slideUp',
      builtinNoneProgramId,
    ]);
    expect(motionGlobalDefaultSelections['empty.reveal'], builtinNoneProgramId);
    expect(
      motionTargetDefaultSelections['emptyMusic'],
      'builtin.empty.musicRecord',
    );
    expect(motionTargetEntryByKey('emptyMusic')!.canInherit, isTrue);
    expect(
      motionWhitelistForEvent('progress.change').every(
        (id) =>
            id == builtinNoneProgramId || id.startsWith('builtin.progress.'),
      ),
      isTrue,
    );
    expect(
      motionWhitelistForEvent('loading.loop').every(
        (id) => id == builtinNoneProgramId || id.startsWith('builtin.loading.'),
      ),
      isTrue,
    );
  });

  test('选择表解析：全局选择、目标覆盖、跟随默认与非法值回落', () {
    final selections = Map<String, String>.from(defaultMotionSelections());
    selections['route.enter'] = 'builtin.scale';
    selections['tap'] = 'builtin.tap.snow';
    selections['recommendSourceTap'] = motionInheritSelection;
    selections['homeCardOpen.parse'] = 'builtin.fade';
    selections['any.button'] = 'builtin.press.sink';
    final profile = motionProfileFromSelections(selections);
    expect(
      profile.resolve(MotionTriggerKind.tap)!.program.id,
      'builtin.tap.snow',
    );
    expect(
      profile
          .resolve(
            MotionTriggerKind.tap,
            target: const MotionTarget(
              anchorId: MotionAnchorIds.recommendSource,
            ),
          )!
          .program
          .id,
      'builtin.tap.snow',
    );
    expect(
      profile
          .resolve(
            MotionTriggerKind.routeEnter,
            target: const MotionTarget(
              instanceId: 'homeCard.parse',
              anchorId: MotionAnchorIds.homeCard,
            ),
          )!
          .program
          .id,
      'builtin.fade',
    );
    expect(
      profile
          .resolve(
            MotionTriggerKind.routeEnter,
            target: const MotionTarget(
              instanceId: 'homeCard.music',
              anchorId: MotionAnchorIds.homeCard,
            ),
          )!
          .program
          .id,
      'builtin.scale',
    );
    expect(
      profile
          .resolve(
            MotionTriggerKind.press,
            target: const MotionTarget(roleId: MotionAnchorIds.buttonRole),
          )!
          .program
          .id,
      'builtin.press.sink',
    );
    expect(
      profile
          .resolve(
            MotionTriggerKind.press,
            target: const MotionTarget(
              anchorId: MotionAnchorIds.parseSubmit,
              roleId: MotionAnchorIds.buttonRole,
            ),
          )!
          .program
          .id,
      'builtin.press.sink',
    );

    final invalid = motionProfileFromSelections({'tap': 'builtin.fill'});
    expect(
      invalid.resolve(MotionTriggerKind.tap)!.program.id,
      'builtin.tap.fireworks',
    );
    final sanitized = sanitizeMotionSelections({
      'tap': 'builtin.tap.snow',
      'route.enter': 'builtin.tap.snow',
      'empty.reveal': 'builtin.empty.musicRecord',
      'emptyMusic': motionInheritSelection,
      'any.button': motionInheritSelection,
      'parseLoading': motionInheritSelection,
      'unknown': 'builtin.fade',
    });
    expect(sanitized['tap'], 'builtin.tap.snow');
    expect(sanitized.containsKey('route.enter'), isFalse);
    expect(sanitized['empty.reveal'], 'builtin.empty.musicRecord');
    expect(sanitized['emptyMusic'], motionInheritSelection);
    expect(sanitized['any.button'], motionInheritSelection);
    expect(sanitized.containsKey('parseLoading'), isFalse);
    expect(sanitized.containsKey('unknown'), isFalse);
    final badEmpty = sanitizeMotionSelections({
      'empty.reveal': 'builtin.tap.fireworks',
      'emptyMusic': 'builtin.unknown',
    });
    expect(badEmpty, isEmpty);
  });

  test('作用域优先级：instance > anchor > role > global，同层精确 match 优先', () {
    const globalProgram = MotionProgram(
      id: 'g',
      name: 'global',
      layers: [MotionLayer(effect: MotionEffectKind.fade)],
    );
    const roleProgram = MotionProgram(
      id: 'r',
      name: 'role',
      layers: [MotionLayer(effect: MotionEffectKind.pop)],
    );
    const anchorProgram = MotionProgram(
      id: 'a',
      name: 'anchor',
      layers: [MotionLayer(effect: MotionEffectKind.snow)],
    );
    const instanceProgram = MotionProgram(
      id: 'i',
      name: 'instance',
      layers: [MotionLayer(effect: MotionEffectKind.scaleFade)],
    );
    final profile = MotionProfile(
      programs: const {
        'g': globalProgram,
        'r': roleProgram,
        'a': anchorProgram,
        'i': instanceProgram,
      },
      bindings: Map.unmodifiable({
        for (final binding in const [
          MotionBinding(
            trigger: MotionTriggerKind.press,
            scope: MotionTargetScope.global(),
            programId: 'g',
          ),
          MotionBinding(
            trigger: MotionTriggerKind.press,
            scope: MotionTargetScope(MotionScopeLevel.role, 'button'),
            programId: 'r',
          ),
          MotionBinding(
            trigger: MotionTriggerKind.press,
            scope: MotionTargetScope(MotionScopeLevel.anchor, 'parse.submit'),
            programId: 'a',
          ),
          MotionBinding(
            trigger: MotionTriggerKind.press,
            scope: MotionTargetScope(
              MotionScopeLevel.instance,
              'homeCard.parse',
            ),
            programId: 'i',
          ),
        ])
          binding.key: binding,
      }),
    );
    expect(
      profile
          .resolve(
            MotionTriggerKind.press,
            target: const MotionTarget(roleId: 'button'),
          )!
          .program
          .id,
      'r',
    );
    expect(
      profile
          .resolve(
            MotionTriggerKind.press,
            target: const MotionTarget(
              anchorId: 'parse.submit',
              roleId: 'button',
            ),
          )!
          .program
          .id,
      'a',
    );
    expect(
      profile
          .resolve(
            MotionTriggerKind.press,
            target: const MotionTarget(
              instanceId: 'homeCard.parse',
              anchorId: 'parse.submit',
              roleId: 'button',
            ),
          )!
          .program
          .id,
      'i',
    );
    expect(
      profile
          .resolve(
            MotionTriggerKind.press,
            target: const MotionTarget(roleId: 'other'),
          )!
          .program
          .id,
      'g',
    );

    // 同一作用域精确 surface match 覆盖通配。
    const dialogProgram = MotionProgram(
      id: 'dialog',
      name: 'dialog',
      layers: [MotionLayer(effect: MotionEffectKind.scaleFade)],
    );
    final surfaceProfile = MotionProfile(
      programs: const {'g': globalProgram, 'dialog': dialogProgram},
      bindings: Map.unmodifiable({
        for (final binding in const [
          MotionBinding(
            trigger: MotionTriggerKind.surfaceOpen,
            scope: MotionTargetScope.global(),
            programId: 'g',
          ),
          MotionBinding(
            trigger: MotionTriggerKind.surfaceOpen,
            scope: MotionTargetScope.global(),
            match: {'surface': 'dialog'},
            programId: 'dialog',
          ),
        ])
          binding.key: binding,
      }),
    );
    expect(
      surfaceProfile
          .resolve(MotionTriggerKind.surfaceOpen, match: {'surface': 'dialog'})!
          .program
          .id,
      'dialog',
    );
    expect(
      surfaceProfile
          .resolve(MotionTriggerKind.surfaceOpen, match: {'surface': 'sheet'})!
          .program
          .id,
      'g',
    );
  });

  test('绑定模式：replace 覆盖，add 下层在前叠层，none 可静音', () {
    const globalProgram = MotionProgram(
      id: 'global',
      name: '全局烟花',
      layers: [MotionLayer(effect: MotionEffectKind.fireworks)],
    );
    const localProgram = MotionProgram(
      id: 'local',
      name: '本地飘雪回弹',
      layers: [
        MotionLayer(effect: MotionEffectKind.snow),
        MotionLayer(effect: MotionEffectKind.pop),
      ],
    );
    const none = MotionProgram(id: 'none', name: '无', layers: []);
    const scope = MotionTargetScope(
      MotionScopeLevel.anchor,
      MotionAnchorIds.recommendSource,
    );
    const target = MotionTarget(anchorId: MotionAnchorIds.recommendSource);
    final replaceProfile = MotionProfile(
      programs: const {'global': globalProgram, 'local': localProgram},
      bindings: Map.unmodifiable({
        for (final binding in const [
          MotionBinding(
            trigger: MotionTriggerKind.tap,
            scope: MotionTargetScope.global(),
            programId: 'global',
          ),
          MotionBinding(
            trigger: MotionTriggerKind.tap,
            scope: scope,
            programId: 'local',
          ),
        ])
          binding.key: binding,
      }),
    );
    final replace = replaceProfile.resolve(
      MotionTriggerKind.tap,
      target: target,
    )!;
    expect(replace.program.layers.map((l) => l.effect), [
      MotionEffectKind.snow,
      MotionEffectKind.pop,
    ]);

    final addProfile = MotionProfile(
      programs: const {'global': globalProgram, 'local': localProgram},
      bindings: Map.unmodifiable({
        for (final binding in const [
          MotionBinding(
            trigger: MotionTriggerKind.tap,
            scope: MotionTargetScope.global(),
            programId: 'global',
          ),
          MotionBinding(
            trigger: MotionTriggerKind.tap,
            scope: scope,
            programId: 'local',
            mode: MotionBindingMode.add,
          ),
        ])
          binding.key: binding,
      }),
    );
    final add = addProfile.resolve(MotionTriggerKind.tap, target: target)!;
    expect(add.program.layers.map((l) => l.effect), [
      MotionEffectKind.fireworks,
      MotionEffectKind.snow,
      MotionEffectKind.pop,
    ]);
    expect(add.chain, hasLength(2));

    final noneProfile = MotionProfile(
      programs: const {'global': globalProgram, 'none': none},
      bindings: Map.unmodifiable({
        for (final binding in const [
          MotionBinding(
            trigger: MotionTriggerKind.tap,
            scope: MotionTargetScope.global(),
            programId: 'global',
          ),
          MotionBinding(
            trigger: MotionTriggerKind.tap,
            scope: scope,
            programId: 'none',
          ),
        ])
          binding.key: binding,
      }),
    );
    expect(
      noneProfile
          .resolve(MotionTriggerKind.tap, target: target)!
          .program
          .isNone,
      isTrue,
    );

    const visualProgram = MotionProgram(
      id: 'visual',
      name: '唱片声波',
      layers: [],
      visual: MotionVisualKind.musicRecord,
    );
    final visualAdd = MotionProfile(
      programs: const {
        'visual': visualProgram,
        'upper': MotionProgram(
          id: 'upper',
          name: '上层淡入',
          layers: [MotionLayer(effect: MotionEffectKind.fade)],
        ),
      },
      bindings: Map.unmodifiable({
        for (final binding in const [
          MotionBinding(
            trigger: MotionTriggerKind.emptyReveal,
            scope: MotionTargetScope.global(),
            programId: 'visual',
          ),
          MotionBinding(
            trigger: MotionTriggerKind.emptyReveal,
            scope: MotionTargetScope(MotionScopeLevel.anchor, 'musicEmpty'),
            programId: 'upper',
            mode: MotionBindingMode.add,
          ),
        ])
          binding.key: binding,
      }),
    );
    final merged = visualAdd.resolve(
      MotionTriggerKind.emptyReveal,
      target: MotionAnchorIds.musicEmptyTarget,
    )!;
    expect(merged.program.visual, MotionVisualKind.musicRecord);
    expect(merged.program.hasLayerMotion, isTrue);
    expect(merged.program.isNone, isFalse);
  });

  test('主题默认方案与选择表快照 JSON 往返', () {
    final theme = DeepseekLightTheme();
    final base = theme.tokens.motion;
    final effective = effectiveMotionProfile(base);
    // 浅色主题（高级 motionProfile）覆盖了 route.enter：横向共享轴 + 弹簧，特殊位置仍来自内置。
    final enter = effective.resolve(MotionTriggerKind.routeEnter)!;
    expect(enter.program.layers.first.effect, MotionEffectKind.slideFade);
    expect(enter.program.springKey, 'standardFastSpatial');
    expect(enter.program.spring, Springs.standardFastSpatial);
    final loading = effective.resolve(
      MotionTriggerKind.loadingLoop,
      target: const MotionTarget(anchorId: MotionAnchorIds.parsingCard),
    )!;
    expect(loading.program.id, 'builtin.loading.breathe');
    // 主题自定义程序不在目录里，保存为预设选择表时回落到内置默认成品。
    final snapshotSelections = motionSelectionsFromProfile(effective);
    expect(snapshotSelections['route.enter'], 'builtin.enter.sharedAxis');
    expect(snapshotSelections['parseLoading'], 'builtin.loading.breathe');
    expect(snapshotSelections['recommendSourceTap'], 'builtin.tap.snow');

    final selections = Map<String, String>.from(snapshotSelections)
      ..['route.enter'] = 'builtin.fade'
      ..['recommendSourceTap'] = 'builtin.tap.fireworks';
    final preset = MotionPreset(
      id: 'p1',
      name: '预设',
      colorIndex: 2,
      selections: selections,
    );
    final restored = MotionPreset.fromJson(
      jsonDecode(jsonEncode(preset.toJson())),
    )!;
    expect(restored.id, 'p1');
    expect(restored.name, '预设');
    expect(restored.colorIndex, 2);
    expect(restored.selections, selections);
    expect(
      restored.profile
          .resolve(MotionTriggerKind.routeEnter)!
          .program
          .layers
          .first
          .effect,
      MotionEffectKind.fade,
    );
    expect(
      restored.profile.resolve(MotionTriggerKind.tap)!.program.id,
      'builtin.tap.fireworks',
    );
    expect(MotionPreset.fromJson({'id': 'x', 'name': 'x'}), isNull);
    expect(
      MotionPreset.fromJson({
        'id': 'old',
        'name': '旧',
        'profile': {'programs': [], 'bindings': []},
      }),
      isNull,
    );
  });

  test('内置通用预设：轻简更轻，灵动使用烟花点击', () {
    expect(builtInMotionPresets, hasLength(2));
    final brief = builtInMotionPresets.firstWhere((p) => p.name == '轻简');
    final lively = builtInMotionPresets.firstWhere((p) => p.name == '灵动');
    final baseSelections = defaultMotionSelections();
    for (final preset in [brief, lively]) {
      expect(preset.selections.keys, containsAll(baseSelections.keys));
      for (final entry in preset.selections.entries) {
        if (entry.value == motionInheritSelection) continue;
        expect(builtinMotionPrograms.containsKey(entry.value), isTrue);
      }
    }
    expect(
      brief.profile.resolve(MotionTriggerKind.routeEnter)!.program.id,
      'builtin.fade',
    );
    expect(
      brief.profile.resolve(MotionTriggerKind.tap)!.program.id,
      'builtin.tap.snow',
    );
    expect(
      lively.profile.resolve(MotionTriggerKind.routeEnter)!.program.id,
      'builtin.enter.sharedAxis',
    );
    expect(
      lively.profile.resolve(MotionTriggerKind.tap)!.program.id,
      'builtin.tap.fireworks',
    );
    expect(
      lively.profile.resolve(MotionTriggerKind.itemRemove)!.program.id,
      'builtin.dissolve',
    );
    expect(
      lively.profile
          .resolve(
            MotionTriggerKind.surfaceOpen,
            target: const MotionTarget(
              anchorId: MotionAnchorIds.drawer,
              surfaceId: 'drawer',
            ),
            match: {'surface': 'drawer'},
          )!
          .program
          .id,
      'builtin.drawer.stagger',
    );
    expect(
      lively.profile.resolve(MotionTriggerKind.progressChange)!.program.id,
      'builtin.progress.blocks',
    );
    expect(
      brief.profile.resolve(MotionTriggerKind.emptyReveal)!.program.id,
      builtinNoneProgramId,
    );
    expect(
      lively.profile.resolve(MotionTriggerKind.emptyReveal)!.program.id,
      'builtin.scale',
    );
    expect(
      brief.profile
          .resolve(
            MotionTriggerKind.emptyReveal,
            target: MotionAnchorIds.musicEmptyTarget,
          )!
          .program
          .id,
      'builtin.empty.musicRecord',
    );
    expect(
      lively.profile
          .resolve(
            MotionTriggerKind.emptyReveal,
            target: MotionAnchorIds.musicEmptyTarget,
          )!
          .program
          .id,
      'builtin.empty.musicRecord',
    );
    // 特殊位置保留默认成品（推荐源点击默认飘雪）。
    final briefSource = brief.profile.resolve(
      MotionTriggerKind.tap,
      target: const MotionTarget(anchorId: MotionAnchorIds.recommendSource),
    )!;
    expect(briefSource.program.id, 'builtin.tap.snow');
    expect(briefSource.program.durationMs, 900);
    final drawer = brief.profile.resolve(
      MotionTriggerKind.surfaceOpen,
      target: const MotionTarget(
        anchorId: MotionAnchorIds.drawer,
        surfaceId: 'drawer',
      ),
      match: {'surface': 'drawer'},
    )!;
    expect(drawer.program.id, 'builtin.drawer.slide');
  });

  test('主题 motionProfile 解析、extends 合并与导出，四个内置主题有差异', () {
    final clean = ThemePalette.fromJson({
      ...DeepseekLightTheme().palette.toJson(),
      'motionProfile': <String, Object>{},
    })!;
    expect(clean.motionProfile.isEmpty, isTrue);

    final custom = ThemePalette.fromJson({
      'id': 'custom-motion',
      'name': '自定义动效',
      'format': 'chengyu-theme',
      'motionProfile': {
        'programs': [
          {
            'id': 'theme.tap',
            'name': '自定义点击',
            'tier': 'strong',
            'duration': 420,
            'layers': [
              {
                'effect': 'snow',
                'params': {'count': 99, 'unknown': 3},
              },
            ],
          },
        ],
        'bindings': [
          {'trigger': 'tap', 'scope': 'global', 'program': 'theme.tap'},
        ],
      },
    }, base: clean)!;
    final tokens = buildTokens(custom);
    final effective = effectiveMotionProfile(tokens.motion);
    final tap = effective.resolve(MotionTriggerKind.tap)!;
    expect(tap.program.id, 'theme.tap');
    expect(tap.program.durationMs, 420);
    expect(tap.program.tier, MotionTier.strong);
    final resolved = resolvedMotionFrom(
      program: tap.program,
      trigger: MotionTriggerKind.tap,
      fast: const Duration(milliseconds: 90),
      base: const Duration(milliseconds: 150),
      standard: Curves.easeOutCubic,
    );
    expect(resolved.layers.first.recipe.param('count', 0), 32);
    expect(resolved.layers.first.recipe.params.containsKey('unknown'), isFalse);
    final exported = custom.toJson();
    expect(exported['motionProfile'], isA<Map>());

    final child = ThemePalette.fromJson({
      'id': 'child-motion',
      'name': '子主题',
      'format': 'chengyu-theme',
      'extends': 'custom-motion',
      'motionProfile': {
        'programs': [
          {
            'id': 'theme.press',
            'name': '子主题按压',
            'layers': [
              {'effect': 'sink'},
            ],
          },
        ],
        'bindings': [
          {'trigger': 'press', 'scope': 'global', 'program': 'theme.press'},
        ],
      },
    }, base: custom)!;
    final childEffective = effectiveMotionProfile(buildTokens(child).motion);
    expect(
      childEffective.resolve(MotionTriggerKind.tap)!.program.id,
      'theme.tap',
    );
    expect(
      childEffective.resolve(MotionTriggerKind.press)!.program.id,
      'theme.press',
    );

    final routeDx = <double>{};
    final routeSprings = <String?>{};
    for (final theme in [
      DeepseekLightTheme(),
      DeepseekDarkTheme(),
      PixelDarkTheme(),
      PixelLightTheme(),
    ]) {
      final base = theme.tokens.motion;
      final resolved = resolveMotionFromProfile(
        profile: effectiveMotionProfile(base),
        base: base,
        trigger: MotionTriggerKind.routeEnter,
      )!;
      expect(resolved.sharedAxisDx, isNotNull, reason: theme.id);
      expect(resolved.spring, isNotNull, reason: theme.id);
      routeDx.add(resolved.sharedAxisDx!);
      routeSprings.add(resolved.program.springKey);
    }
    expect(routeDx.length, greaterThan(1));
    expect(routeSprings.length, greaterThan(1));
    final pixel = effectiveMotionProfile(PixelDarkTheme().tokens.motion);
    expect(
      pixel.resolve(MotionTriggerKind.itemRemove)!.program.layers.first.effect,
      MotionEffectKind.split,
    );
    expect(
      pixel
          .resolve(MotionTriggerKind.progressChange)!
          .program
          .layers
          .first
          .effect,
      MotionEffectKind.runner,
    );
  });

  test('仓库内置预设文件与代码选择表一致', () {
    for (final preset in builtInMotionPresets) {
      final file = File('motion-presets/${preset.name}.json');
      expect(file.existsSync(), isTrue, reason: file.path);
      expect(
        jsonDecode(file.readAsStringSync()),
        preset.toJson(),
        reason: file.path,
      );
    }
  });
}
