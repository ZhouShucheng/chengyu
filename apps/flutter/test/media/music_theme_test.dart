import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  test('音乐播放器 token 随日间 / 夜间主题派生，视频保持深色', () {
    final light = buildTokens(deepseekLightPalette);
    final dark = buildTokens(deepseekDarkPalette);
    final pixelDark = buildTokens(pixelDarkPalette);
    final pixelLight = buildTokens(pixelLightPalette);

    expect(light.music.backgroundTop, isNot(light.music.backgroundBottom));
    expect(light.music.backgroundBottom.computeLuminance(), greaterThan(0.8));
    expect(light.music.foreground.computeLuminance(), lessThan(0.2));
    expect(light.music.played, light.colors.accent);
    expect(light.music.accentSoft, isNot(light.music.played));
    expect(light.music.accentSoft, isNot(light.colors.page));
    expect(light.music.sheet, deepseekLightPalette.panel);

    expect(dark.music.backgroundTop, isNot(dark.music.backgroundBottom));
    expect(dark.music.backgroundBottom.computeLuminance(), lessThan(0.2));
    expect(dark.music.foreground.computeLuminance(), greaterThan(0.5));
    expect(dark.music.played, dark.colors.accent);

    expect(pixelDark.music.backgroundBottom, isNot(const Color(0xFF000000)));
    expect(pixelDark.music.disc, isNot(pixelDark.music.backgroundBottom));
    expect(
      pixelLight.music.backgroundTop,
      isNot(pixelLight.music.backgroundBottom),
    );

    // 实心播放键的图标前景色与强调色有对比，光晕带透明度。
    expect(light.music.playForeground, isNot(light.music.played));
    expect(dark.music.playForeground, isNot(dark.music.played));
    expect(light.music.playGlow.a, greaterThan(0));
    expect(dark.music.playGlow.a, greaterThan(0));

    // 视频播放器继续使用固定的深色舞台，不随日间主题变浅。
    expect(light.player.background, const Color(0xFF000000));
    expect(dark.player.background, const Color(0xFF000000));
  });

  test('主题包可用 music* 额外颜色覆盖音乐播放器 token', () {
    final json = pixelDarkPalette.toJson();
    final colors = json['colors'] as Map<String, dynamic>;
    colors['musicPlayed'] = '#FF3366';
    colors['musicAccentSoft'] = '#33FF3366';
    colors['musicPlayForeground'] = '#FFFFFF';
    colors['musicPlayGlow'] = '#33FF3366';
    colors['musicDisc'] = '#112233';
    colors['musicBackgroundTop'] = '#223344';

    final parsed = ThemePalette.fromJson(json, base: pixelDarkPalette);
    expect(parsed, isNotNull);
    final tokens = buildTokens(parsed!);
    final defaults = buildTokens(pixelDarkPalette);
    expect(tokens.music.played, const Color(0xFFFF3366));
    expect(tokens.music.accentSoft, const Color(0x33FF3366));
    expect(tokens.music.playForeground, const Color(0xFFFFFFFF));
    expect(tokens.music.playGlow, const Color(0x33FF3366));
    expect(tokens.music.disc, const Color(0xFF112233));
    expect(tokens.music.backgroundTop, const Color(0xFF223344));
    expect(tokens.music.backgroundBottom, defaults.music.backgroundBottom);
    expect(parsed.toJson()['colors'], containsPair('musicPlayed', '#FF3366'));
  });

  test('旧主题包缺少 music* 字段时使用派生默认值', () {
    final legacy = pixelDarkPalette.toJson();
    final colors = legacy['colors'] as Map<String, dynamic>;
    colors.removeWhere((key, _) => key.startsWith('music'));
    final parsed = ThemePalette.fromJson(legacy, base: pixelDarkPalette);
    expect(parsed, isNotNull);
    final tokens = buildTokens(parsed!);
    final defaults = buildTokens(pixelDarkPalette);
    expect(tokens.music.backgroundTop, defaults.music.backgroundTop);
    expect(tokens.music.disc, defaults.music.disc);
    expect(tokens.music.played, defaults.music.played);
    expect(tokens.music.accentSoft, defaults.music.accentSoft);
    expect(tokens.music.playForeground, defaults.music.playForeground);
    expect(tokens.music.playGlow, defaults.music.playGlow);
  });
}
