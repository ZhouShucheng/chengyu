import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/ui/ui.dart';

void main() {
  const light = DeepseekLightTheme();
  final tokens = light.tokens;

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
      0.98,
    );
  });

  test('主题可以覆盖效果、档位、时长、曲线、步进与白名单参数', () {
    final palette = ThemePalette.fromJson({
      'id': 'custom',
      'name': '自定义',
      'format': 'toolbox-theme',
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
    }, base: light.palette);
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
    const base = PixelDarkTheme();
    final palette = ThemePalette.fromJson({
      'id': 'child',
      'name': '子主题',
      'format': 'toolbox-theme',
      'motionEffects': {
        'itemRemoved': {'tier': 'soft'},
      },
    }, base: base.palette);
    expect(palette, isNotNull);
    expect(palette!.motionEffects.containsKey('pageEnter'), isTrue);
    expect(palette.motionEffects.containsKey('itemRemoved'), isTrue);
    final json = palette.toJson();
    expect(json['motionEffects'], isA<Map>());
  });

  test('内置像素主题演示 8 帧步进，浅色与深色保持平滑', () {
    final pixel = const PixelDarkTheme().tokens.motion;
    expect(pixel.recipeFor(MotionEvent.pageEnter).steps, 8);
    expect(pixel.recipeFor(MotionEvent.itemRemoved).steps, 8);
    expect(pixel.recipeFor(MotionEvent.toastShow).steps, 8);
    expect(pixel.recipeFor(MotionEvent.dialogOpen).steps, isNull);

    final pixelLight = const PixelLightTheme().tokens.motion;
    expect(pixelLight.recipeFor(MotionEvent.pageEnter).steps, 8);

    expect(tokens.motion.recipeFor(MotionEvent.pageEnter).steps, isNull);
    expect(
      const DeepseekDarkTheme().tokens.motion
          .recipeFor(MotionEvent.itemRemoved)
          .steps,
      isNull,
    );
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
  });

  test('事件词表固定 20 项，全部已接入真实交互', () {
    expect(MotionEvent.values, hasLength(20));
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
      'toastShow',
      'itemAdded',
      'itemRemoved',
      'contentSwap',
      'submitSuccess',
      'submitFail',
      'themeSwitch',
      'progressUpdate',
      'buttonPress',
      'backgroundAmbient',
      'reorderLift',
    ]);
    expect(MotionEvent.parse('pageEnter'), MotionEvent.pageEnter);
    expect(MotionEvent.parse('sheetOpen'), MotionEvent.sheetOpen);
    expect(MotionEvent.parse('progressUpdate'), MotionEvent.progressUpdate);
    expect(MotionEvent.parse('nope'), isNull);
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
    expect(MotionEvent.backgroundAmbient.allowsNone, isTrue);
    for (final event in MotionEvent.values) {
      if (event == MotionEvent.tabSwitch ||
          event == MotionEvent.toastShow ||
          event == MotionEvent.themeSwitch ||
          event == MotionEvent.backgroundAmbient) {
        continue;
      }
      expect(event.allowsNone, isFalse, reason: event.key);
    }
    expect(MotionEvent.progressUpdate.allowedEffects, {MotionEffectKind.fill});
    expect(MotionEvent.buttonPress.allowedEffects, {MotionEffectKind.press});
    expect(MotionEvent.reorderLift.allowedEffects, {MotionEffectKind.lift});
    expect(MotionEvent.backgroundAmbient.allowedEffects, {
      MotionEffectKind.starfield,
      MotionEffectKind.none,
    });
  });

  test('白名单外的效果被拒绝并回落到事件默认效果', () {
    final palette = ThemePalette.fromJson({
      'id': 'whitelist',
      'name': '白名单',
      'format': 'toolbox-theme',
      'motionEffects': {
        'progressUpdate': {'effect': 'split', 'tier': 'strong'},
        'buttonPress': {'effect': 'shatter'},
        'backgroundAmbient': {'effect': 'dissolve'},
        'reorderLift': {'effect': 'tear'},
        'pageEnter': {'effect': 'fill'},
        'themeSwitch': {'effect': 'lift'},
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
    // 白名单外的效果配置不会生效，背景星点也保持关闭。
    expect(buildTokens(palette).backgroundMotion, isNull);
  });

  test('旧主题的 preset 字段兼容导入，导出写 tier', () {
    final palette = ThemePalette.fromJson({
      'id': 'legacy-preset',
      'name': '旧字段',
      'format': 'toolbox-theme',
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
      {'effect': 'shake', 'preset': 'strong'},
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
      'format': 'toolbox-theme',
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
      'format': 'toolbox-theme',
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

  test('第二批效果：档位、参数白名单与越界夹取', () {
    expect(MotionEffectKind.parse('split'), MotionEffectKind.split);
    expect(MotionEffectKind.parse('tear'), MotionEffectKind.split);
    expect(MotionEffectKind.parse('shatter'), MotionEffectKind.shatter);
    expect(MotionEffectKind.parse('dissolve'), MotionEffectKind.dissolve);
    expect(MotionEffectKind.parse('shake'), MotionEffectKind.shake);

    final palette = ThemePalette.fromJson({
      'id': 'fx',
      'name': '特效',
      'format': 'toolbox-theme',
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
        'dialogClose': {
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

    final shake = motion.recipeFor(MotionEvent.dialogClose);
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
