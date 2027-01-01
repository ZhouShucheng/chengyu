import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  const light = DeepseekLightTheme();
  final cleanPalette = ThemePalette.fromJson({
    ...light.palette.toJson(),
    'motionEffects': <String, Object>{},
  })!;
  final tokens = buildTokens(cleanPalette);

  test('每个事件都有默认配方', () {
    for (final event in MotionEvent.values) {
      final recipe = tokens.motion.recipeFor(event);
      expect(recipe.event, event);
      expect(recipe.effect, event.defaultEffect);
      expect(recipe.tier, MotionTier.standard);
      expect(recipe.steps, isNull);
    }
    expect(
      tokens.motion.recipeFor(MotionEvent.dialogOpen).effect,
      MotionEffectKind.scaleFade,
    );
    expect(
      tokens.motion.recipeFor(MotionEvent.itemRemoved).effect,
      MotionEffectKind.sizeFade,
    );
    expect(
      tokens.motion.recipeFor(MotionEvent.pageEnter).duration,
      tokens.motion.base,
    );
    expect(
      tokens.motion.recipeFor(MotionEvent.dialogOpen).duration,
      tokens.motion.fast,
    );
    expect(
      tokens.motion.recipeFor(MotionEvent.dialogOpen).param('scale', 0),
      0.90,
    );
    expect(tokens.motion.recipeFor(MotionEvent.pageEnter).param('dy', 0), 0.10);
    expect(
      tokens.motion.recipeFor(MotionEvent.screenTap).effect,
      MotionEffectKind.fireworks,
    );
    expect(
      tokens.motion.recipeFor(MotionEvent.screenTap).duration,
      const Duration(milliseconds: 700),
    );
    expect(
      tokens.motion.recipeFor(MotionEvent.screenTap).param('count', 0),
      12,
    );
  });

  test('主题可以覆盖效果、档位、时长、曲线、步进与白名单参数', () {
    final palette = ThemePalette.fromJson({
      'id': 'custom',
      'name': '自定义',
      'format': 'chengyu-theme',
      'motionEffects': {
        'pageEnter': {
          'effect': 'scaleFade',
          'tier': 'strong',
          'duration': 420,
          'curve': 'linear',
          'steps': 6,
          'params': {'scale': 0.8, 'bogus': 1},
        },
        // 语义事件不能设为 none，回落到默认效果。
        'itemRemoved': {'effect': 'none'},
        // 装饰事件允许关掉。
        'toastShow': {'effect': 'none'},
        // 未知效果被忽略。
        'dialogOpen': {'effect': 'teleport'},
      },
    }, base: cleanPalette);
    expect(palette, isNotNull);

    final motion = buildTokens(palette!).motion;
    final enter = motion.recipeFor(MotionEvent.pageEnter);
    expect(enter.effect, MotionEffectKind.scaleFade);
    expect(enter.tier, MotionTier.strong);
    expect(enter.duration, const Duration(milliseconds: 420));
    expect(enter.curve, Curves.linear);
    expect(enter.steps, 6);
    expect(enter.param('scale', 0), 0.8);
    expect(enter.params.containsKey('bogus'), isFalse);

    expect(
      motion.recipeFor(MotionEvent.itemRemoved).effect,
      MotionEffectKind.sizeFade,
    );
    expect(
      motion.recipeFor(MotionEvent.toastShow).effect,
      MotionEffectKind.none,
    );
    expect(
      motion.recipeFor(MotionEvent.dialogOpen).effect,
      MotionEffectKind.scaleFade,
    );

    // 步进把进度量化到 6 帧。
    expect(enter.progress(0.2), closeTo(1 / 6, 1e-9));
    expect(enter.progress(0.5), closeTo(0.5, 1e-9));
    expect(enter.progress(1), 1);
  });

  test('extends 按事件逐个合并 motionEffects', () {
    final parent = ThemePalette.fromJson({
      'id': 'parent',
      'name': '父主题',
      'format': 'chengyu-theme',
      'motionEffects': {
        'pageEnter': {'effect': 'scaleFade', 'tier': 'strong'},
        'itemRemoved': {'effect': 'dissolve'},
      },
    }, base: const PixelDarkTheme().palette)!;
    final palette = ThemePalette.fromJson({
      'id': 'child',
      'name': '子主题',
      'format': 'chengyu-theme',
      'motionEffects': {
        'itemRemoved': {'tier': 'soft'},
      },
    }, base: parent);
    expect(palette, isNotNull);
    expect(palette!.motionEffects.containsKey('pageEnter'), isTrue);
    expect(palette.motionEffects.containsKey('itemRemoved'), isTrue);
    final json = palette.toJson();
    expect(json['motionEffects'], isA<Map>());
  });

  test('内置主题默认保持平滑，步进只由主题包显式配置', () {
    for (final theme in const <AppTheme>[
      DeepseekLightTheme(),
      DeepseekDarkTheme(),
      PixelDarkTheme(),
      PixelLightTheme(),
    ]) {
      for (final event in MotionEvent.values) {
        expect(
          theme.tokens.motion.recipeFor(event).steps,
          isNull,
          reason: '${theme.id} -> ${event.key}',
        );
      }
    }
  });

  test('四个内置主题各带一套不同的主题动画效果', () {
    final lightMotion = const DeepseekLightTheme().tokens.motion;
    final darkMotion = const DeepseekDarkTheme().tokens.motion;
    final pixelDarkMotion = const PixelDarkTheme().tokens.motion;
    final pixelLightMotion = const PixelLightTheme().tokens.motion;

    expect(
      lightMotion.recipeFor(MotionEvent.pageEnter).effect,
      MotionEffectKind.fade,
    );
    expect(
      lightMotion.recipeFor(MotionEvent.itemRemoved).effect,
      MotionEffectKind.dissolve,
    );
    expect(
      lightMotion.recipeFor(MotionEvent.reorderLift).effect,
      MotionEffectKind.hover,
    );

    expect(
      darkMotion.recipeFor(MotionEvent.itemRemoved).effect,
      MotionEffectKind.dissolve,
    );
    expect(
      darkMotion.recipeFor(MotionEvent.progressUpdate).effect,
      MotionEffectKind.blocks,
    );
    expect(
      darkMotion.recipeFor(MotionEvent.buttonPress).effect,
      MotionEffectKind.sink,
    );

    expect(
      pixelDarkMotion.recipeFor(MotionEvent.itemRemoved).effect,
      MotionEffectKind.split,
    );
    expect(
      pixelDarkMotion.recipeFor(MotionEvent.progressUpdate).effect,
      MotionEffectKind.runner,
    );
    expect(
      pixelDarkMotion.recipeFor(MotionEvent.buttonPress).effect,
      MotionEffectKind.squish,
    );

    expect(
      pixelLightMotion.recipeFor(MotionEvent.pageEnter).effect,
      MotionEffectKind.scaleFade,
    );
    expect(
      pixelLightMotion.recipeFor(MotionEvent.progressUpdate).effect,
      MotionEffectKind.blocks,
    );
    expect(
      pixelLightMotion.recipeFor(MotionEvent.reorderLift).effect,
      MotionEffectKind.hover,
    );
    for (final theme in const [
      DeepseekLightTheme(),
      DeepseekDarkTheme(),
      PixelDarkTheme(),
      PixelLightTheme(),
    ]) {
      expect(theme.palette.motionEffects, isNotEmpty, reason: theme.name);
    }
  });

  test('效果降级目标：组合效果回落到更轻的效果', () {
    expect(MotionEffectKind.slideFade.fallback, MotionEffectKind.fade);
    expect(MotionEffectKind.scaleFade.fallback, MotionEffectKind.fade);
    expect(MotionEffectKind.sizeFade.fallback, MotionEffectKind.fade);
    expect(MotionEffectKind.split.fallback, MotionEffectKind.sizeFade);
    expect(MotionEffectKind.shatter.fallback, MotionEffectKind.dissolve);
    expect(MotionEffectKind.dissolve.fallback, MotionEffectKind.sizeFade);
    expect(MotionEffectKind.shake.fallback, MotionEffectKind.fade);
    expect(MotionEffectKind.fade.fallback, MotionEffectKind.fade);
    expect(MotionEffectKind.none.fallback, MotionEffectKind.none);
    expect(MotionEffectKind.fill.fallback, MotionEffectKind.fill);
    expect(MotionEffectKind.press.fallback, MotionEffectKind.press);
    expect(MotionEffectKind.lift.fallback, MotionEffectKind.lift);
    expect(MotionEffectKind.starfield.fallback, MotionEffectKind.none);
    expect(MotionEffectKind.runner.fallback, MotionEffectKind.fill);
    expect(MotionEffectKind.blocks.fallback, MotionEffectKind.fill);
    expect(MotionEffectKind.squish.fallback, MotionEffectKind.press);
    expect(MotionEffectKind.sink.fallback, MotionEffectKind.press);
    expect(MotionEffectKind.tilt.fallback, MotionEffectKind.lift);
    expect(MotionEffectKind.hover.fallback, MotionEffectKind.lift);
    expect(MotionEffectKind.rain.fallback, MotionEffectKind.starfield);
    expect(MotionEffectKind.bubbles.fallback, MotionEffectKind.starfield);
    expect(MotionEffectKind.fireworks.fallback, MotionEffectKind.none);
    expect(MotionEffectKind.snow.fallback, MotionEffectKind.none);
    expect(MotionEffectKind.pop.fallback, MotionEffectKind.fade);
  });

  test('事件词表固定 27 项，全部已接入真实交互', () {
    expect(MotionEvent.values, hasLength(27));
    expect(MotionEvent.values.every((event) => event.wired), isTrue);
    expect(MotionEvent.values.map((e) => e.key), [
      'pageEnter',
      'pageExit',
      'tabSwitch',
      'dialogOpen',
      'dialogClose',
      'popoverOpen',
      'popoverClose',
      'sheetOpen',
      'sheetClose',
      'drawerOpen',
      'drawerClose',
      'toastShow',
      'itemAdded',
      'itemRemoved',
      'contentSwap',
      'homeCardOpen',
      'submitSuccess',
      'submitFail',
      'themeSwitch',
      'progressUpdate',
      'buttonPress',
      'screenTap',
      'backgroundAmbient',
      'reorderLift',
      'selectionToggle',
      'imageReveal',
      'reorderSettle',
    ]);
    expect(MotionEvent.parse('pageEnter'), MotionEvent.pageEnter);
    expect(MotionEvent.parse('sheetOpen'), MotionEvent.sheetOpen);
    expect(MotionEvent.parse('progressUpdate'), MotionEvent.progressUpdate);
    expect(MotionEvent.parse('nope'), isNull);
  });

  test('首页卡片与侧边栏事件默认配方', () {
    final motion = PixelDarkTheme().tokens.motion;
    final card = motion.recipeFor(MotionEvent.homeCardOpen);
    expect(card.effect, MotionEffectKind.scaleFade);
    expect(card.duration, PixelDarkTheme().tokens.motion.base);
    final open = motion.recipeFor(MotionEvent.drawerOpen);
    expect(open.effect, MotionEffectKind.slideFade);
    expect(open.param('dx', 0), -1);
    expect(open.param('dy', 1), 0);
    final close = motion.recipeFor(MotionEvent.drawerClose);
    expect(close.effect, MotionEffectKind.slideFade);
    expect(close.param('dx', 0), -1);
    expect(close.param('dy', 1), 0);
  });

  test('每个事件都有非空效果白名单，默认效果在白名单内', () {
    for (final event in MotionEvent.values) {
      expect(event.allowedEffects, isNotEmpty, reason: event.key);
      expect(
        event.allowedEffects.contains(event.defaultEffect),
        isTrue,
        reason: event.key,
      );
      if (event != MotionEvent.backgroundAmbient) {
        expect(event.defaultEffect, isNot(MotionEffectKind.none));
      }
    }
    expect(
      MotionEvent.tabSwitch.allowedEffects.contains(MotionEffectKind.none),
      isTrue,
    );
    expect(MotionEvent.toastShow.allowsNone, isTrue);
    expect(MotionEvent.themeSwitch.allowsNone, isTrue);
    expect(MotionEvent.screenTap.allowsNone, isTrue);
    expect(MotionEvent.backgroundAmbient.allowsNone, isTrue);
    for (final event in MotionEvent.values) {
      if (event == MotionEvent.tabSwitch ||
          event == MotionEvent.toastShow ||
          event == MotionEvent.themeSwitch ||
          event == MotionEvent.screenTap ||
          event == MotionEvent.backgroundAmbient) {
        continue;
      }
      expect(event.allowsNone, isFalse, reason: event.key);
    }
    for (final event in MotionEvent.values) {
      for (final effect in event.allowedEffects) {
        expect(
          motionEffectDrivers[effect]?.contains(event.driver),
          isTrue,
          reason: '${event.key} -> ${effect.key}',
        );
      }
    }
    expect(MotionEvent.progressUpdate.allowedEffects, {
      MotionEffectKind.fill,
      MotionEffectKind.runner,
      MotionEffectKind.blocks,
    });
    expect(MotionEvent.buttonPress.allowedEffects, {
      MotionEffectKind.press,
      MotionEffectKind.squish,
      MotionEffectKind.sink,
    });
    expect(MotionEvent.reorderLift.allowedEffects, {
      MotionEffectKind.lift,
      MotionEffectKind.tilt,
      MotionEffectKind.hover,
    });
    expect(MotionEvent.screenTap.allowedEffects, {
      MotionEffectKind.fireworks,
      MotionEffectKind.snow,
      MotionEffectKind.none,
    });
    expect(MotionEvent.backgroundAmbient.allowedEffects, {
      MotionEffectKind.starfield,
      MotionEffectKind.rain,
      MotionEffectKind.bubbles,
      MotionEffectKind.none,
    });
    expect(MotionEvent.selectionToggle.allowedEffects, {
      MotionEffectKind.pop,
      MotionEffectKind.fade,
      MotionEffectKind.scaleFade,
    });
    expect(MotionEvent.imageReveal.allowedEffects, {
      MotionEffectKind.fade,
      MotionEffectKind.scaleFade,
      MotionEffectKind.dissolve,
    });
    expect(MotionEvent.reorderSettle.allowedEffects, {
      MotionEffectKind.pop,
      MotionEffectKind.fade,
      MotionEffectKind.scaleFade,
    });
  });

  test('进出与反馈事件的白名单按语义收紧', () {
    const enterEvents = [
      MotionEvent.pageEnter,
      MotionEvent.dialogOpen,
      MotionEvent.popoverOpen,
      MotionEvent.sheetOpen,
      MotionEvent.drawerOpen,
    ];
    const exitEvents = [
      MotionEvent.pageExit,
      MotionEvent.dialogClose,
      MotionEvent.popoverClose,
      MotionEvent.sheetClose,
      MotionEvent.drawerClose,
      MotionEvent.itemRemoved,
    ];
    for (final event in [...enterEvents, ...exitEvents]) {
      expect(event.allowedEffects.contains(MotionEffectKind.shake), isFalse);
      expect(event.allowedEffects.contains(MotionEffectKind.fade), isTrue);
    }
    for (final event in enterEvents) {
      expect(event.allowedEffects.contains(MotionEffectKind.split), isFalse);
      expect(event.allowedEffects.contains(MotionEffectKind.shatter), isFalse);
    }
    for (final event in exitEvents) {
      expect(event.allowedEffects.contains(MotionEffectKind.split), isTrue);
      expect(event.allowedEffects.contains(MotionEffectKind.shatter), isTrue);
    }
    for (final event in MotionEvent.values) {
      if (event == MotionEvent.submitFail) {
        expect(event.allowedEffects.contains(MotionEffectKind.shake), isTrue);
      } else {
        expect(event.allowedEffects.contains(MotionEffectKind.shake), isFalse);
      }
      final splitAllowed = event.allowedEffects.contains(
        MotionEffectKind.split,
      );
      expect(splitAllowed, exitEvents.contains(event), reason: event.key);
    }
  });

  test('白名单外的效果被拒绝并回落到事件默认效果', () {
    final palette = ThemePalette.fromJson({
      'id': 'whitelist',
      'name': '白名单',
      'format': 'chengyu-theme',
      'motionEffects': {
        'progressUpdate': {'effect': 'split', 'tier': 'strong'},
        'buttonPress': {'effect': 'shatter'},
        'backgroundAmbient': {'effect': 'dissolve'},
        'reorderLift': {'effect': 'tear'},
        'pageEnter': {'effect': 'fill'},
        'themeSwitch': {'effect': 'lift'},
        'dialogClose': {'effect': 'shake'},
        'itemAdded': {'effect': 'split'},
        'submitFail': {'effect': 'shatter'},
      },
    }, base: light.palette)!;
    final motion = buildTokens(palette).motion;
    expect(
      motion.recipeFor(MotionEvent.progressUpdate).effect,
      MotionEffectKind.fill,
    );
    expect(
      motion.recipeFor(MotionEvent.progressUpdate).tier,
      MotionTier.strong,
    );
    expect(
      motion.recipeFor(MotionEvent.buttonPress).effect,
      MotionEffectKind.press,
    );
    expect(
      motion.recipeFor(MotionEvent.backgroundAmbient).effect,
      MotionEffectKind.none,
    );
    expect(
      motion.recipeFor(MotionEvent.reorderLift).effect,
      MotionEffectKind.lift,
    );
    expect(
      motion.recipeFor(MotionEvent.pageEnter).effect,
      MotionEffectKind.slideFade,
    );
    expect(
      motion.recipeFor(MotionEvent.themeSwitch).effect,
      MotionEffectKind.fade,
    );
    expect(
      motion.recipeFor(MotionEvent.dialogClose).effect,
      MotionEffectKind.scaleFade,
    );
    expect(
      motion.recipeFor(MotionEvent.itemAdded).effect,
      MotionEffectKind.sizeFade,
    );
    expect(
      motion.recipeFor(MotionEvent.submitFail).effect,
      MotionEffectKind.shake,
    );
    // 白名单外的效果配置不会生效，背景星点也保持关闭。
    expect(buildTokens(palette).backgroundMotion, isNull);
  });

  test('旧主题的 preset 字段兼容导入，导出写 tier', () {
    final palette = ThemePalette.fromJson({
      'id': 'legacy-preset',
      'name': '旧字段',
      'format': 'chengyu-theme',
      'motionEffects': {
        'itemRemoved': {
          'effect': 'shatter',
          'preset': 'soft',
          'params': {'cols': 4},
        },
      },
    }, base: light.palette)!;
    final entry = palette.motionEffects['itemRemoved'] as Map;
    expect(entry['tier'], 'soft');
    expect(entry.containsKey('preset'), isFalse);
    expect(
      buildTokens(palette).motion.recipeFor(MotionEvent.itemRemoved).tier,
      MotionTier.soft,
    );
    final exported = palette.toJson();
    final effects = exported['motionEffects'] as Map;
    final exportedEntry = effects['itemRemoved'] as Map;
    expect(exportedEntry['tier'], 'soft');
    expect(exportedEntry.containsKey('preset'), isFalse);

    // 直接解析配方时也兼容旧字段名。
    final direct = resolveMotionRecipe(
      MotionEvent.itemRemoved,
      {'effect': 'shatter', 'preset': 'strong'},
      fast: light.tokens.motion.fast,
      base: light.tokens.motion.base,
      standard: light.tokens.motion.standard,
    );
    expect(direct.tier, MotionTier.strong);
  });

  test('新效果的档位与参数夹取', () {
    final palette = ThemePalette.fromJson({
      'id': 'new-effects',
      'name': '新效果',
      'format': 'chengyu-theme',
      'motionEffects': {
        'buttonPress': {
          'effect': 'press',
          'tier': 'strong',
          'params': {'scale': 0.2},
        },
        'reorderLift': {
          'effect': 'lift',
          'tier': 'strong',
          'params': {'scale': 99},
        },
        'backgroundAmbient': {'effect': 'starfield'},
      },
    }, base: light.palette)!;
    final tokens = buildTokens(palette);
    final press = tokens.motion.recipeFor(MotionEvent.buttonPress);
    expect(press.effect, MotionEffectKind.press);
    expect(press.param('scale', 0), 0.85);
    final lift = tokens.motion.recipeFor(MotionEvent.reorderLift);
    expect(lift.effect, MotionEffectKind.lift);
    expect(lift.param('scale', 0), 1.25);
    expect(
      tokens.motion.recipeFor(MotionEvent.backgroundAmbient).effect,
      MotionEffectKind.starfield,
    );
    expect(tokens.backgroundMotion, isNotNull);
    expect(tokens.backgroundMotion!.stars, 120);

    // backgroundAmbient 显式设为 none 可以关闭旧 backgroundMotion 的星点。
    final disabled = ThemePalette.fromJson({
      'id': 'stars-off',
      'name': '关闭星点',
      'format': 'chengyu-theme',
      'backgroundMotion': {'stars': 24},
      'motionEffects': {
        'backgroundAmbient': {'effect': 'none'},
      },
    }, base: light.palette)!;
    final disabledTokens = buildTokens(disabled);
    expect(disabledTokens.backgroundMotion, isNull);
    expect(
      disabledTokens.motion.recipeFor(MotionEvent.backgroundAmbient).effect,
      MotionEffectKind.none,
    );
  });

  test('新增效果：别名、档位与参数夹取', () {
    expect(MotionEffectKind.parse('progressRunner'), MotionEffectKind.runner);
    expect(MotionEffectKind.parse('progressBlocks'), MotionEffectKind.blocks);
    expect(MotionEffectKind.parse('squish'), MotionEffectKind.squish);
    expect(MotionEffectKind.parse('sink'), MotionEffectKind.sink);
    expect(MotionEffectKind.parse('tilt'), MotionEffectKind.tilt);
    expect(MotionEffectKind.parse('hover'), MotionEffectKind.hover);
    expect(MotionEffectKind.parse('rain'), MotionEffectKind.rain);
    expect(MotionEffectKind.parse('bubbles'), MotionEffectKind.bubbles);
    expect(MotionEffectKind.parse('pop'), MotionEffectKind.pop);

    final palette = ThemePalette.fromJson({
      'id': 'new-wave',
      'name': '新增效果',
      'format': 'chengyu-theme',
      'motionEffects': {
        'progressUpdate': {
          'effect': 'runner',
          'tier': 'strong',
          'params': {'bounce': 9, 'cols': 3},
        },
        'buttonPress': {
          'effect': 'squish',
          'tier': 'strong',
          'params': {'stretch': 5},
        },
        'reorderLift': {
          'effect': 'tilt',
          'tier': 'strong',
          'params': {'angle': 90, 'scale': 9},
        },
        'reorderSettle': {
          'effect': 'pop',
          'tier': 'strong',
          'params': {'scale': 9},
        },
        'backgroundAmbient': {'effect': 'rain'},
      },
    }, base: light.palette)!;
    final tokens = buildTokens(palette);
    final motion = tokens.motion;
    final runner = motion.recipeFor(MotionEvent.progressUpdate);
    expect(runner.effect, MotionEffectKind.runner);
    expect(runner.param('bounce', 0), 1);
    expect(runner.params.containsKey('cols'), isFalse);
    final squish = motion.recipeFor(MotionEvent.buttonPress);
    expect(squish.effect, MotionEffectKind.squish);
    expect(squish.param('stretch', 0), 0.25);
    final tilt = motion.recipeFor(MotionEvent.reorderLift);
    expect(tilt.effect, MotionEffectKind.tilt);
    expect(tilt.param('angle', 0), 15);
    expect(tilt.param('scale', 0), 1.15);
    final pop = motion.recipeFor(MotionEvent.reorderSettle);
    expect(pop.effect, MotionEffectKind.pop);
    expect(pop.param('scale', 0), 0.3);
    expect(
      motion.recipeFor(MotionEvent.backgroundAmbient).effect,
      MotionEffectKind.rain,
    );
    expect(tokens.backgroundMotion, isNotNull);

    final blocksPalette = ThemePalette.fromJson({
      'id': 'blocks',
      'name': '分段',
      'format': 'chengyu-theme',
      'motionEffects': {
        'progressUpdate': {
          'effect': 'blocks',
          'params': {'cols': 99},
        },
        'buttonPress': {
          'effect': 'sink',
          'params': {'depth': 5},
        },
        'reorderLift': {
          'effect': 'hover',
          'params': {'rise': 5, 'scale': 9},
        },
      },
    }, base: light.palette)!;
    final m2 = buildTokens(blocksPalette).motion;
    expect(m2.recipeFor(MotionEvent.progressUpdate).param('cols', 0), 24);
    expect(m2.recipeFor(MotionEvent.buttonPress).param('depth', 0), 0.15);
    expect(m2.recipeFor(MotionEvent.reorderLift).param('rise', 0), 0.25);
    expect(m2.recipeFor(MotionEvent.reorderLift).param('scale', 0), 1.15);
  });

  test('烟花与飘雪：解析、档位参数、夹取、默认时长与回退', () {
    expect(MotionEffectKind.parse('fireworks'), MotionEffectKind.fireworks);
    expect(MotionEffectKind.parse('snow'), MotionEffectKind.snow);
    expect(isMotionParticleEffect(MotionEffectKind.fireworks), isTrue);
    expect(isMotionParticleEffect(MotionEffectKind.snow), isTrue);
    expect(isMotionParticleEffect(MotionEffectKind.pop), isFalse);
    expect(isMotionParticleEffect(MotionEffectKind.starfield), isFalse);

    final palette = ThemePalette.fromJson({
      'id': 'particles',
      'name': '粒子',
      'format': 'chengyu-theme',
      'motionEffects': {
        'screenTap': {
          'effect': 'snow',
          'tier': 'strong',
          'params': {'count': 99, 'spread': 9},
        },
      },
    }, base: cleanPalette)!;
    final motion = buildTokens(palette).motion;
    final tap = motion.recipeFor(MotionEvent.screenTap);
    expect(tap.effect, MotionEffectKind.snow);
    expect(tap.tier, MotionTier.strong);
    expect(tap.param('count', 0), 32);
    expect(tap.param('spread', 0), 2);
    expect(tap.duration, const Duration(milliseconds: 900));
    final soft = resolveMotionRecipe(
      MotionEvent.screenTap,
      {'effect': 'fireworks', 'tier': 'soft'},
      fast: light.tokens.motion.fast,
      base: light.tokens.motion.base,
      standard: light.tokens.motion.standard,
    );
    expect(soft.effect, MotionEffectKind.fireworks);
    expect(soft.param('count', 0), 8);
    expect(soft.param('spread', 0), 0.85);
    expect(soft.duration, const Duration(milliseconds: 700));

    final custom = resolveMotionRecipe(
      MotionEvent.screenTap,
      {
        'effect': 'fireworks',
        'duration': 420,
        'params': {'count': 1, 'spread': 0.1, 'unknown': 2},
      },
      fast: light.tokens.motion.fast,
      base: light.tokens.motion.base,
      standard: light.tokens.motion.standard,
    );
    expect(custom.duration, const Duration(milliseconds: 420));
    expect(custom.param('count', 0), 4);
    expect(custom.param('spread', 0), 0.4);
    expect(custom.params.containsKey('unknown'), isFalse);

    // screenTap 白名单之外的 pop 被拒绝并回落到默认烟花。
    final rejected = resolveMotionRecipe(
      MotionEvent.screenTap,
      {'effect': 'pop'},
      fast: light.tokens.motion.fast,
      base: light.tokens.motion.base,
      standard: light.tokens.motion.standard,
    );
    expect(rejected.effect, MotionEffectKind.fireworks);
    // 显式关闭仍然允许。
    final off = resolveMotionRecipe(
      MotionEvent.screenTap,
      {'effect': 'none'},
      fast: light.tokens.motion.fast,
      base: light.tokens.motion.base,
      standard: light.tokens.motion.standard,
    );
    expect(off.effect, MotionEffectKind.none);
  });

  test('第二批效果：档位、参数白名单与越界夹取', () {
    expect(MotionEffectKind.parse('split'), MotionEffectKind.split);
    expect(MotionEffectKind.parse('tear'), MotionEffectKind.split);
    expect(MotionEffectKind.parse('shatter'), MotionEffectKind.shatter);
    expect(MotionEffectKind.parse('dissolve'), MotionEffectKind.dissolve);
    expect(MotionEffectKind.parse('shake'), MotionEffectKind.shake);

    final palette = ThemePalette.fromJson({
      'id': 'fx',
      'name': '特效',
      'format': 'chengyu-theme',
      'motionEffects': {
        'itemRemoved': {
          'effect': 'shatter',
          'tier': 'strong',
          'params': {
            'cols': 99,
            'rows': 99,
            'spread': 9,
            'spin': 9,
            'bogus': 3,
          },
        },
        'pageExit': {
          'effect': 'split',
          'tier': 'soft',
          'params': {'angle': 270, 'gap': 5, 'spin': 5},
        },
        'contentSwap': {
          'effect': 'dissolve',
          'tier': 'strong',
          'params': {'cols': 100, 'rows': 1},
        },
        'submitFail': {
          'effect': 'shake',
          'tier': 'strong',
          'params': {'amplitude': 5},
        },
      },
    }, base: light.palette)!;
    final motion = buildTokens(palette).motion;

    final shatter = motion.recipeFor(MotionEvent.itemRemoved);
    expect(shatter.effect, MotionEffectKind.shatter);
    expect(shatter.param('cols', 0), 8);
    expect(shatter.param('rows', 0), 6);
    expect(shatter.param('spread', 0), 4);
    expect(shatter.param('spin', 0), 3);
    expect(shatter.params.containsKey('bogus'), isFalse);

    final split = motion.recipeFor(MotionEvent.pageExit);
    expect(split.effect, MotionEffectKind.split);
    expect(split.param('angle', 0), 180);
    expect(split.param('gap', 0), 1.5);
    expect(split.param('spin', 0), 1);

    final dissolve = motion.recipeFor(MotionEvent.contentSwap);
    expect(dissolve.param('cols', 0), 16);
    expect(dissolve.param('rows', 0), 2);

    final shake = motion.recipeFor(MotionEvent.submitFail);
    expect(shake.param('amplitude', 0), 0.2);

    // 默认配方：submitFail 用抖动，动作表从底部滑入（dy = 1）。
    expect(
      motion.recipeFor(MotionEvent.submitFail).effect,
      MotionEffectKind.shake,
    );
    expect(motion.recipeFor(MotionEvent.sheetOpen).param('dy', 0), 1);
    expect(motion.recipeFor(MotionEvent.sheetClose).param('dy', 0), 1);
    expect(
      motion.recipeFor(MotionEvent.sheetOpen).duration,
      tokens.motion.base,
    );
  });
}
