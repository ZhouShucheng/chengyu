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

  test('效果降级目标：组合效果回落到 fade', () {
    expect(MotionEffectKind.slideFade.fallback, MotionEffectKind.fade);
    expect(MotionEffectKind.scaleFade.fallback, MotionEffectKind.fade);
    expect(MotionEffectKind.sizeFade.fallback, MotionEffectKind.fade);
    expect(MotionEffectKind.fade.fallback, MotionEffectKind.fade);
    expect(MotionEffectKind.none.fallback, MotionEffectKind.none);
  });

  test('事件词表固定 14 项，已接入 7 个', () {
    expect(MotionEvent.values, hasLength(14));
    expect(MotionEvent.values.where((event) => event.wired).map((e) => e.key), [
      'pageEnter',
      'pageExit',
      'dialogOpen',
      'dialogClose',
      'popoverOpen',
      'popoverClose',
      'itemRemoved',
    ]);
    expect(MotionEvent.parse('pageEnter'), MotionEvent.pageEnter);
    expect(MotionEvent.parse('nope'), isNull);
  });
}
