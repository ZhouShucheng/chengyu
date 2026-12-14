import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/ui/theme/color_overrides.dart';
import 'package:toolbox_app/ui/theme/themes/palette_theme.dart';
import 'package:toolbox_app/ui/theme/themes/registry.dart';

void main() {
  test('deriveTextRole 保留主题原来的明度层级', () {
    final palette = deepseekLightPalette;
    const text = Color(0xFF1B5E20);
    final label = deriveTextRole(text: text, page: palette.page, mix: 0.18);
    final muted = deriveTextRole(text: text, page: palette.page, mix: 0.42);

    expect(label.computeLuminance(), greaterThan(text.computeLuminance()));
    expect(muted.computeLuminance(), greaterThan(label.computeLuminance()));
    expect(contrastRatio(muted, palette.page), greaterThanOrEqualTo(2.0));
  });

  test('ensureContrast 能把颜色推到阈值', () {
    final result = ensureContrast(
      const Color(0xFFEEEEEE),
      const Color(0xFFFFFFFF),
      4.5,
    );
    expect(
      contrastRatio(result, const Color(0xFFFFFFFF)),
      greaterThanOrEqualTo(4.4),
    );
  });

  test('autoReadableText 在同一明暗的背景上都达到 4.5', () {
    final backgrounds = [
      const Color(0xFFFFFFFF),
      const Color(0xFFF4F5F7),
      const Color(0xFFEEF0F3),
    ];
    final result = autoReadableText(const Color(0xFFFFFFFF), backgrounds);
    expect(contrastAgainst(result, backgrounds), greaterThanOrEqualTo(4.4));
  });

  test('高对比与柔和预设可用', () {
    expect(highContrastText(const Color(0xFFFFFFFF)).toARGB32(), 0xFF000000);
    expect(highContrastText(const Color(0xFF000000)).toARGB32(), 0xFFFFFFFF);
    final soft = softTextColor(
      const Color(0xFF1B1C1E),
      const Color(0xFFFFFFFF),
    );
    expect(
      contrastRatio(soft, const Color(0xFFFFFFFF)),
      greaterThanOrEqualTo(4.4),
    );
  });

  test('buildTokens 应用字体色并派生 label / muted / disabled', () {
    final tokens = buildTokens(
      deepseekLightPalette,
      textOverride: const Color(0xFF1B5E20),
    );

    expect(tokens.colors.text.toARGB32(), 0xFF1B5E20);
    expect(tokens.colors.label.toARGB32(), isNot(0xFF1B5E20));
    expect(tokens.colors.muted.toARGB32(), isNot(0xFF1B5E20));
    expect(tokens.colors.disabled.toARGB32(), isNot(0xFF1B5E20));
    expect(
      tokens.colors.accent.toARGB32(),
      deepseekLightPalette.accent.toARGB32(),
    );
    expect(
      tokens.colors.danger.toARGB32(),
      deepseekLightPalette.danger.toARGB32(),
    );
    expect(tokens.type.label.color?.toARGB32(), 0xFF1B5E20);
    expect(tokens.type.body.color?.toARGB32(), tokens.colors.label.toARGB32());
    expect(
      tokens.type.caption.color?.toARGB32(),
      tokens.colors.muted.toARGB32(),
    );
  });

  test('字体色与强调色可以同时覆盖', () {
    final tokens = buildTokens(
      deepseekLightPalette,
      accentOverride: const Color(0xFFD97757),
      textOverride: const Color(0xFF1B5E20),
    );

    expect(tokens.colors.accent.toARGB32(), 0xFFD97757);
    expect(tokens.colors.text.toARGB32(), 0xFF1B5E20);
    expect(
      contrastRatio(tokens.colors.text, tokens.colors.page),
      greaterThan(1),
    );
  });
}
