import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/ui/theme/color_overrides.dart';
import 'package:chengyu_app/ui/theme/theme_color_role.dart';
import 'package:chengyu_app/ui/theme/themes/palette_theme.dart';
import 'package:chengyu_app/ui/theme/themes/registry.dart';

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
    expect(tokens.type.body.color?.toARGB32(), tokens.colors.text.toARGB32());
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

  test('分级颜色只覆盖对应角色，icon 与 micro 独立', () {
    final tokens = buildTokens(
      deepseekLightPalette,
      textOverride: const Color(0xFF1B5E20),
      textRoleOverrides: const {
        TextColorRole.heading: Color(0xFFB71C1C),
        TextColorRole.icon: Color(0xFF1565C0),
        TextColorRole.micro: Color(0xFF6A1B9A),
      },
    );

    expect(tokens.type.heading.color?.toARGB32(), 0xFFB71C1C);
    expect(tokens.type.display.color?.toARGB32(), 0xFF1B5E20);
    expect(tokens.type.body.color?.toARGB32(), 0xFF1B5E20);
    expect(tokens.type.button.color?.toARGB32(), 0xFF1B5E20);
    expect(tokens.colors.icon.toARGB32(), 0xFF1565C0);
    expect(tokens.type.micro.color?.toARGB32(), 0xFF6A1B9A);
    expect(
      tokens.type.caption.color?.toARGB32(),
      tokens.colors.muted.toARGB32(),
    );
  });

  test('主题包 icon 色优先于 label 派生', () {
    final base = deepseekLightPalette;
    final palette = ThemePalette(
      id: 'icon-test',
      name: '图标色',
      page: base.page,
      pageDot: base.pageDot,
      panel: base.panel,
      panelDot: base.panelDot,
      sunk: base.sunk,
      sunkDot: base.sunkDot,
      frame: base.frame,
      shade: base.shade,
      accent: base.accent,
      accentDark: base.accentDark,
      success: base.success,
      danger: base.danger,
      text: base.text,
      muted: base.muted,
      label: base.label,
      icon: const Color(0xFF123456),
      field: base.field,
      fieldDot: base.fieldDot,
      focus: base.focus,
    );
    final tokens = buildTokens(palette);
    expect(tokens.colors.icon.toARGB32(), 0xFF123456);

    final overridden = buildTokens(
      palette,
      textRoleOverrides: const {TextColorRole.icon: Color(0xFFFF0000)},
    );
    expect(overridden.colors.icon.toARGB32(), 0xFFFF0000);
  });

  test('autoReadableColor 支持自定义阈值', () {
    const background = Color(0xFFFFFFFF);
    final result = autoReadableColor(const Color(0xFFFFFFFF), const [
      background,
    ], minRatio: 3.0);
    expect(contrastRatio(result, background), greaterThanOrEqualTo(2.9));
  });
}
