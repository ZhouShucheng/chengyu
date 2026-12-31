import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/ui/theme/color_overrides.dart';
import 'package:chengyu_app/ui/theme/themes/palette_theme.dart';
import 'package:chengyu_app/ui/theme/themes/registry.dart';

void main() {
  const palettes = [
    deepseekLightPalette,
    deepseekDarkPalette,
    pixelDarkPalette,
    pixelLightPalette,
  ];

  for (final palette in palettes) {
    test('${palette.name}：五级字号与字重保持层级', () {
      final type = buildTokens(palette).type;
      final sizes = [
        type.display.fontSize!,
        type.heading.fontSize!,
        type.label.fontSize!,
        type.body.fontSize!,
        type.caption.fontSize!,
      ];

      expect(sizes[0], greaterThan(sizes[1]));
      expect(sizes[1], greaterThan(sizes[2]));
      expect(sizes[2], greaterThan(sizes[3]));
      expect(sizes[3], greaterThan(sizes[4]));

      expect(type.label.fontWeight, FontWeight.w500);
      expect(type.body.fontWeight, FontWeight.w400);
      expect(type.button.fontSize, type.body.fontSize);
      expect(type.micro.fontSize!, lessThan(type.caption.fontSize!));
    });
  }

  test('L1–L4 用 text，L5 用 muted；图标与 micro 用 label 色', () {
    for (final palette in palettes) {
      final tokens = buildTokens(palette);
      expect(tokens.type.display.color, tokens.colors.text);
      expect(tokens.type.heading.color, tokens.colors.text);
      expect(tokens.type.label.color, tokens.colors.text);
      expect(tokens.type.body.color, tokens.colors.text);
      expect(tokens.type.caption.color, tokens.colors.muted);
      expect(tokens.type.button.color, tokens.colors.text);
      expect(tokens.type.micro.color, tokens.colors.label);
      expect(tokens.colors.icon, tokens.colors.label);
    }
  });

  test('对比度按 text > label > muted 递减', () {
    for (final palette in palettes) {
      final tokens = buildTokens(palette);
      final text = contrastRatio(tokens.colors.text, tokens.colors.page);
      final label = contrastRatio(tokens.colors.label, tokens.colors.page);
      final muted = contrastRatio(tokens.colors.muted, tokens.colors.page);
      expect(text, greaterThan(label), reason: palette.name);
      expect(label, greaterThan(muted), reason: palette.name);
    }
  });

  test('自定义字体色后仍保持 L3 > L4 > L5 的层级', () {
    final tokens = buildTokens(
      deepseekLightPalette,
      textOverride: const Color(0xFF1B5E20),
    );

    expect(tokens.type.label.color, tokens.colors.text);
    expect(tokens.type.body.color, tokens.colors.text);
    expect(tokens.type.caption.color, tokens.colors.muted);
    expect(tokens.colors.text, const Color(0xFF1B5E20));
    expect(tokens.colors.label, isNot(tokens.colors.text));
    expect(tokens.colors.muted, isNot(tokens.colors.label));
    expect(
      contrastRatio(tokens.colors.text, tokens.colors.page),
      greaterThan(contrastRatio(tokens.colors.label, tokens.colors.page)),
    );
    expect(
      contrastRatio(tokens.colors.label, tokens.colors.page),
      greaterThan(contrastRatio(tokens.colors.muted, tokens.colors.page)),
    );
  });

  test('fontScale 只整体缩放，不改变层级比例', () {
    final light = buildTokens(deepseekLightPalette).type;
    final pixel = buildTokens(pixelDarkPalette).type;

    final lightRatio = light.display.fontSize! / light.body.fontSize!;
    final pixelRatio = pixel.display.fontSize! / pixel.body.fontSize!;
    expect(lightRatio, closeTo(pixelRatio, 0.001));
  });

  test('底部标签专属排版：选中加粗放大，随主题整体缩放', () {
    final light = buildTokens(deepseekLightPalette);
    final pixel = buildTokens(pixelDarkPalette);

    expect(light.tabBar.label.fontSize, closeTo(14 * 1.15, 0.001));
    expect(light.tabBar.selectedLabel.fontSize, closeTo(16 * 1.15, 0.001));
    expect(pixel.tabBar.label.fontSize, 14);
    expect(pixel.tabBar.selectedLabel.fontSize, 16);
    for (final tokens in [light, pixel]) {
      expect(tokens.tabBar.label.fontWeight, FontWeight.w600);
      expect(tokens.tabBar.selectedLabel.fontWeight, FontWeight.w700);
      expect(tokens.tabBar.label.color, tokens.colors.muted);
      expect(tokens.tabBar.selectedLabel.color, tokens.colors.text);
    }
  });
}
