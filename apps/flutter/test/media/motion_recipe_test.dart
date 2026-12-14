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
      expect(recipe.preset, MotionPreset.standard);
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

  test('主题可以覆盖效果、预设、时长、曲线、步进与白名单参数', () {
    final palette = ThemePalette.fromJson({
      'id': 'custom',
      'name': '自定义',
      'format': 'toolbox-theme',
      'motionEffects': {
        'pageEnter': {
          'effect': 'scaleFade',
          'preset': 'strong',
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
    expect(enter.preset, MotionPreset.strong);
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
        'itemRemoved': {'preset': 'soft'},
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
  });

  test('事件词表固定 16 项，全部已接入真实交互', () {
    expect(MotionEvent.values, hasLength(16));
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
    ]);
    expect(MotionEvent.parse('pageEnter'), MotionEvent.pageEnter);
    expect(MotionEvent.parse('sheetOpen'), MotionEvent.sheetOpen);
    expect(MotionEvent.parse('nope'), isNull);
  });

  test('第二批效果：预设、参数白名单与越界夹取', () {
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
          'preset': 'strong',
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
          'preset': 'soft',
          'params': {'angle': 270, 'gap': 5, 'spin': 5},
        },
        'contentSwap': {
          'effect': 'dissolve',
          'preset': 'strong',
          'params': {'cols': 100, 'rows': 1},
        },
        'dialogClose': {
          'effect': 'shake',
          'preset': 'strong',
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
