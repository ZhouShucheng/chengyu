import 'dart:convert';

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
    // 视频播放器浮层统一系统无衬线纯白字与纯白按钮 / 进度，不跟主题强调色。
    for (final tokens in [light, dark, pixelDark, pixelLight]) {
      expect(tokens.player.foreground, const Color(0xFFFFFFFF));
      expect(tokens.player.played, const Color(0xFFFFFFFF));
      expect(tokens.player.thumb, const Color(0xFFFFFFFF));
      expect(tokens.player.buffered, const Color(0xB3FFFFFF));
      expect(tokens.player.buffered.a, greaterThan(tokens.player.track.a));
      expect(tokens.player.type.title.fontFamily, 'sans-serif');
      expect(tokens.player.type.title.color, const Color(0xFFFFFFFF));
      expect(tokens.player.type.title.shadows, isNotEmpty);
      expect(tokens.player.type.actionLabel.fontFamily, 'sans-serif');
      expect(tokens.player.type.actionLabel.color, const Color(0xFFFFFFFF));
      expect(tokens.player.type.scrubTime.fontFamily, 'sans-serif');
      expect(tokens.player.type.scrubTime.color, const Color(0xFFFFFFFF));
      expect(tokens.player.type.scrubTotal.color, const Color(0x99FFFFFF));
      expect(tokens.player.seekRange, const Color(0xFF8E8E93));
      expect(tokens.player.compactBarHeight, 44);
      expect(tokens.player.feedCornerRadius, 16);
      expect(
        tokens.player.seekExpandedHeight,
        greaterThan(tokens.player.seekNormalHeight),
      );
      expect(tokens.player.tabMuted, const Color(0x99FFFFFF));
    }
  });

  test('播放器字幕三档字号递增、底边距区分控件态，新工具图标可解析', () {
    for (final tokens in [
      buildTokens(deepseekLightPalette),
      buildTokens(deepseekDarkPalette),
      buildTokens(pixelDarkPalette),
      buildTokens(pixelLightPalette),
    ]) {
      final p = tokens.player;
      final small = p.type.subtitleSmall.fontSize!;
      final medium = p.type.subtitleMedium.fontSize!;
      final large = p.type.subtitleLarge.fontSize!;
      expect(small, lessThan(medium));
      expect(medium, lessThan(large));
      expect(p.type.subtitleMedium.color, const Color(0xFFFFFFFF));
      expect(p.type.subtitleMedium.fontFamily, 'sans-serif');
      expect(p.subtitleControlsInset, greaterThan(p.subtitleBottomInset));
      expect(tokens.icons.audioTrack, isNotNull);
      expect(tokens.icons.subtitles, isNotNull);
      expect(tokens.icons.equalizer, isNotNull);
      expect(tokens.icons.filter, isNotNull);
      expect(tokens.icons.decoder, isNotNull);
      expect(tokens.icons.pictureInPicture, isNotNull);
    }
  });

  test('主题包可用 playerSeekRange 覆盖进度条拖动高亮段', () {
    final json = pixelDarkPalette.toJson();
    final colors = json['colors'] as Map<String, dynamic>;
    colors['playerSeekRange'] = '#FF3366';
    final parsed = ThemePalette.fromJson(json, base: pixelDarkPalette);
    expect(parsed, isNotNull);
    final tokens = buildTokens(parsed!);
    expect(tokens.player.seekRange, const Color(0xFFFF3366));
    expect(tokens.player.played, const Color(0xFFFFFFFF));
    expect(
      parsed.toJson()['colors'],
      containsPair('playerSeekRange', '#FF3366'),
    );
  });

  test('主题包可用 playerBuffered 覆盖进度条已缓冲段', () {
    final json = pixelDarkPalette.toJson();
    final colors = json['colors'] as Map<String, dynamic>;
    colors['playerBuffered'] = '#66CCFF';
    final parsed = ThemePalette.fromJson(json, base: pixelDarkPalette);
    expect(parsed, isNotNull);
    final tokens = buildTokens(parsed!);
    expect(tokens.player.buffered, const Color(0xFF66CCFF));
    expect(
      parsed.toJson()['colors'],
      containsPair('playerBuffered', '#66CCFF'),
    );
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

  test('仿汽水播放器 token 独立派生，与经典模式分开配色', () {
    final light = buildTokens(deepseekLightPalette);
    final dark = buildTokens(deepseekDarkPalette);
    final pixelDark = buildTokens(pixelDarkPalette);
    final pixelLight = buildTokens(pixelLightPalette);

    expect(light.soda.backgroundTop, isNot(light.soda.backgroundBottom));
    expect(light.soda.backgroundBottom.computeLuminance(), greaterThan(0.8));
    expect(light.soda.foreground.computeLuminance(), lessThan(0.2));
    expect(light.soda.played, light.colors.accent);
    expect(dark.soda.backgroundBottom.computeLuminance(), lessThan(0.2));
    expect(dark.soda.foreground.computeLuminance(), greaterThan(0.5));
    expect(
      pixelLight.soda.backgroundTop,
      isNot(pixelLight.soda.backgroundBottom),
    );
    expect(pixelDark.soda.playForeground, isNot(pixelDark.soda.played));
    expect(light.soda.playGlow.a, greaterThan(0));
    expect(dark.soda.playGlow.a, greaterThan(0));

    // 仿汽水与经典模式使用各自的配色，不共用同一套 token。
    expect(light.soda.backgroundTop, isNot(light.music.backgroundTop));
    expect(dark.soda.surface, isNot(dark.music.surface));
    expect(pixelDark.soda.accentSoft, isNot(pixelDark.music.accentSoft));
  });

  test('仿汽水歌词使用独立样式 token，可覆盖字号 / 字重 / 颜色', () {
    final light = buildTokens(deepseekLightPalette);
    final pixel = buildTokens(pixelDarkPalette);

    expect(pixel.soda.lyric.currentStyle.fontWeight, FontWeight.w500);
    expect(pixel.soda.lyric.nextStyle.fontWeight, FontWeight.w400);
    expect(
      pixel.soda.lyric.currentStyle.fontWeight,
      isNot(pixel.type.heading.fontWeight),
    );
    expect(
      pixel.soda.lyric.nextStyle.fontSize,
      greaterThan(pixel.type.body.fontSize ?? 0),
    );
    expect(pixel.soda.lyric.currentStyle.fontSize, closeTo(16, 0.01));
    expect(pixel.soda.lyric.nextStyle.fontSize, closeTo(15, 0.01));
    expect(light.soda.lyric.currentStyle.fontSize, closeTo(16 * 1.15, 0.01));
    expect(light.soda.lyric.nextStyle.fontSize, closeTo(15 * 1.15, 0.01));

    final json = pixelDarkPalette.toJson();
    final colors = json['colors'] as Map<String, dynamic>;
    colors['sodaLyricCurrent'] = '#AABBCC';
    colors['sodaLyricNext'] = '#CCBBAA';
    final metrics = Map<String, dynamic>.from(
      (json['metrics'] as Map?) ?? const {},
    );
    metrics['sodaLyricCurrentSize'] = 20;
    metrics['sodaLyricNextSize'] = 18;
    metrics['sodaLyricCurrentWeight'] = 600;
    json['metrics'] = metrics;
    final parsed = ThemePalette.fromJson(json, base: pixelDarkPalette);
    expect(parsed, isNotNull);
    final tokens = buildTokens(parsed!);
    expect(tokens.soda.lyric.currentStyle.color, const Color(0xFFAABBCC));
    expect(tokens.soda.lyric.nextStyle.color, const Color(0xFFCCBBAA));
    expect(tokens.soda.lyric.currentStyle.fontSize, closeTo(20, 0.01));
    expect(tokens.soda.lyric.nextStyle.fontSize, closeTo(18, 0.01));
    expect(tokens.soda.lyric.currentStyle.fontWeight, FontWeight.w600);
    expect(
      parsed.toJson()['colors'],
      containsPair('sodaLyricCurrent', '#AABBCC'),
    );
  });

  test('主题包可用 soda* 额外颜色覆盖仿汽水播放器 token', () {
    final json = pixelDarkPalette.toJson();
    final colors = json['colors'] as Map<String, dynamic>;
    colors['sodaPlayed'] = '#22C55E';
    colors['sodaBackgroundTop'] = '#113322';
    colors['sodaSurface'] = '#223344';
    colors['sodaAccentSoft'] = '#3322C55E';
    colors['sodaPlayForeground'] = '#FFFFFF';
    colors['sodaPlayGlow'] = '#3322C55E';

    final parsed = ThemePalette.fromJson(json, base: pixelDarkPalette);
    expect(parsed, isNotNull);
    final tokens = buildTokens(parsed!);
    final defaults = buildTokens(pixelDarkPalette);
    expect(tokens.soda.played, const Color(0xFF22C55E));
    expect(tokens.soda.backgroundTop, const Color(0xFF113322));
    expect(tokens.soda.surface, const Color(0xFF223344));
    expect(tokens.soda.accentSoft, const Color(0x3322C55E));
    expect(tokens.soda.playForeground, const Color(0xFFFFFFFF));
    expect(tokens.soda.playGlow, const Color(0x3322C55E));
    expect(tokens.soda.backgroundBottom, defaults.soda.backgroundBottom);
    expect(tokens.music.backgroundTop, defaults.music.backgroundTop);
    expect(parsed.toJson()['colors'], containsPair('sodaPlayed', '#22C55E'));
  });

  test('旧主题包缺少 soda* 字段时使用派生默认值', () {
    final legacy = pixelDarkPalette.toJson();
    final colors = legacy['colors'] as Map<String, dynamic>;
    colors.removeWhere((key, _) => key.startsWith('soda'));
    final parsed = ThemePalette.fromJson(legacy, base: pixelDarkPalette);
    expect(parsed, isNotNull);
    final tokens = buildTokens(parsed!);
    final defaults = buildTokens(pixelDarkPalette);
    expect(tokens.soda.backgroundTop, defaults.soda.backgroundTop);
    expect(tokens.soda.surface, defaults.soda.surface);
    expect(tokens.soda.played, defaults.soda.played);
    expect(tokens.soda.accentSoft, defaults.soda.accentSoft);
    expect(tokens.soda.playForeground, defaults.soda.playForeground);
    expect(tokens.soda.playGlow, defaults.soda.playGlow);
    expect(tokens.soda.lyric.currentStyle, defaults.soda.lyric.currentStyle);
    expect(tokens.soda.lyric.nextStyle, defaults.soda.lyric.nextStyle);
    expect(tokens.soda.progressTrack, defaults.soda.progressTrack);
    expect(tokens.soda.progressPlayed, defaults.soda.progressPlayed);
    expect(tokens.soda.progressThumb, defaults.soda.progressThumb);
    expect(tokens.soda.tabPlaySize, defaults.soda.tabPlaySize);
    expect(tokens.soda.tabPlayStroke, defaults.soda.tabPlayStroke);
    expect(tokens.soda.tabPlayIconSize, defaults.soda.tabPlayIconSize);
    expect(tokens.soda.tabEqualizerPeriod, defaults.soda.tabEqualizerPeriod);
    expect(tokens.soda.tabEqualizerColor, defaults.soda.tabEqualizerColor);
    expect(tokens.soda.tabEqualizerScrim, defaults.soda.tabEqualizerScrim);
  });

  test('仿汽水进度条高对比前景色与底栏播放圆键尺寸可覆盖', () {
    final light = buildTokens(deepseekLightPalette);
    final dark = buildTokens(deepseekDarkPalette);
    final pixel = buildTokens(pixelDarkPalette);
    for (final tokens in [light, dark, pixel]) {
      expect(tokens.soda.progressPlayed, tokens.soda.foreground);
      expect(tokens.soda.progressThumb, tokens.soda.foreground);
      expect(tokens.soda.progressTrack.a, closeTo(0.28, 0.01));
      expect(tokens.soda.progressThumbGlow.a, 0);
      expect(tokens.soda.tabPlaySize, 52);
      expect(tokens.soda.tabPlayStroke, 2.5);
      expect(tokens.soda.tabPlayIconSize, 30);
      expect(tokens.soda.progressTouchHeight, 26);
      expect(tokens.soda.actionIconSize, 32);
      expect(tokens.soda.actionButtonSize, 48);
      expect(tokens.soda.actionGap, 20);
      expect(tokens.soda.tabEqualizerBarWidth, 2);
      expect(tokens.soda.tabEqualizerGap, 2);
      expect(tokens.soda.tabEqualizerMinHeight, 4);
      expect(tokens.soda.tabEqualizerMaxHeight, 11);
      expect(
        tokens.soda.tabEqualizerPeriod,
        const Duration(milliseconds: 1100),
      );
      expect(tokens.soda.tabEqualizerColor, const Color(0xFFFFFFFF));
      expect(tokens.soda.tabEqualizerScrim, const Color(0x59000000));
    }

    final json = pixelDarkPalette.toJson();
    final colors = json['colors'] as Map<String, dynamic>;
    colors['sodaProgressTrack'] = '#40FFFFFF';
    colors['sodaProgressPlayed'] = '#F0FFFFFF';
    colors['sodaProgressThumb'] = '#FFFFFFFF';
    colors['sodaProgressThumbGlow'] = '#33FFFFFF';
    colors['sodaTabEqualizer'] = '#FFD23F';
    colors['sodaTabEqualizerScrim'] = '#66000000';
    final metrics = Map<String, dynamic>.from(
      (json['metrics'] as Map?) ?? const {},
    );
    metrics['sodaTabPlaySize'] = 56;
    metrics['sodaTabPlayStroke'] = 3;
    metrics['sodaTabPlayIconSize'] = 32;
    metrics['sodaProgressTouchHeight'] = 22;
    metrics['sodaActionIconSize'] = 34;
    metrics['sodaActionButtonSize'] = 52;
    metrics['sodaActionGap'] = 24;
    metrics['sodaTabEqualizerBarWidth'] = 3;
    metrics['sodaTabEqualizerGap'] = 2.5;
    metrics['sodaTabEqualizerMinHeight'] = 5;
    metrics['sodaTabEqualizerMaxHeight'] = 12;
    metrics['sodaTabEqualizerPeriod'] = 900;
    json['metrics'] = metrics;
    final parsed = ThemePalette.fromJson(json, base: pixelDarkPalette);
    expect(parsed, isNotNull);
    final tokens = buildTokens(parsed!);
    expect(tokens.soda.progressTrack, const Color(0x40FFFFFF));
    expect(tokens.soda.progressPlayed, const Color(0xF0FFFFFF));
    expect(tokens.soda.progressThumb, const Color(0xFFFFFFFF));
    expect(tokens.soda.progressThumbGlow, const Color(0x33FFFFFF));
    expect(tokens.soda.tabPlaySize, 56);
    expect(tokens.soda.tabPlayStroke, 3);
    expect(tokens.soda.tabPlayIconSize, 32);
    expect(tokens.soda.progressTouchHeight, 22);
    expect(tokens.soda.actionIconSize, 34);
    expect(tokens.soda.actionButtonSize, 52);
    expect(tokens.soda.actionGap, 24);
    expect(tokens.soda.tabEqualizerBarWidth, 3);
    expect(tokens.soda.tabEqualizerGap, 2.5);
    expect(tokens.soda.tabEqualizerMinHeight, 5);
    expect(tokens.soda.tabEqualizerMaxHeight, 12);
    expect(tokens.soda.tabEqualizerPeriod, const Duration(milliseconds: 900));
    expect(tokens.soda.tabEqualizerColor, const Color(0xFFFFD23F));
    expect(tokens.soda.tabEqualizerScrim, const Color(0x66000000));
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

  test('播放器进度条标记与氛围遮罩 token 有默认值并可被主题包覆盖', () {
    final defaults = buildTokens(pixelDarkPalette);
    expect(defaults.player.seekBookmark, const Color(0xFFFFD54F));
    expect(defaults.player.seekBookmarkWidth, 3);
    expect(defaults.player.seekBookmarkHeight, 10);
    expect(defaults.player.ambientScrim, const Color(0x8A000000));
    expect(defaults.player.ambientOpacity, closeTo(0.58, 0.001));
    expect(defaults.player.ambientBlurSigma, 36);
    expect(defaults.player.ambientCornerRadius, 18);

    final json = pixelDarkPalette.toJson();
    final colors = json['colors'] as Map<String, dynamic>;
    colors['playerSeekBookmark'] = '#FF3366';
    colors['playerAmbientScrim'] = '#112233';
    final parsed = ThemePalette.fromJson(json, base: pixelDarkPalette);
    expect(parsed, isNotNull);
    final tokens = buildTokens(parsed!);
    expect(tokens.player.seekBookmark, const Color(0xFFFF3366));
    expect(tokens.player.ambientScrim, const Color(0xFF112233));
    expect(tokens.player.seekBookmarkWidth, defaults.player.seekBookmarkWidth);
    expect(
      parsed.toJson()['colors'],
      containsPair('playerSeekBookmark', '#FF3366'),
    );
    expect(
      parsed.toJson()['colors'],
      containsPair('playerAmbientScrim', '#112233'),
    );
  });

  test('工具菜单新增图标走主题图标 token 且可被主题包映射', () {
    final defaults = buildTokens(pixelDarkPalette);
    expect(defaults.icons.bookmarkAdd.data, Icons.bookmark_add_outlined);
    expect(defaults.icons.fitScreen.data, Icons.fit_screen_outlined);
    expect(defaults.icons.flip.data, Icons.flip);
    final icons = Map<String, dynamic>.from(
      (pixelDarkPalette.toJson()['icons'] as Map?) ?? const {},
    );
    icons['bookmark_add'] = 'bookmark';
    icons['fit_screen'] = 'fullscreen';
    icons['flip'] = 'screen_rotation';
    final json = pixelDarkPalette.toJson()..['icons'] = icons;
    final parsed = ThemePalette.fromJson(json, base: pixelDarkPalette);
    expect(parsed, isNotNull);
    final tokens = buildTokens(parsed!);
    expect(tokens.icons.bookmarkAdd.data, Icons.bookmark);
    expect(tokens.icons.fitScreen.data, Icons.fullscreen);
    expect(tokens.icons.flip.data, Icons.screen_rotation);
  });

  test('仿汽水操作行内置实心圆角矢量图标可被主题包覆盖', () {
    final defaults = buildTokens(pixelDarkPalette);
    expect(defaults.icons.sodaFavorite.svgBytes, isNotNull);
    expect(defaults.icons.musicSearch.svgBytes, isNotNull);
    expect(defaults.icons.sodaComment.svgBytes, isNotNull);
    expect(defaults.icons.sodaShare.svgBytes, isNotNull);
    expect(defaults.icons.sodaMore.svgBytes, isNotNull);
    final moreSvg = utf8.decode(defaults.icons.sodaMore.svgBytes!);
    expect(moreSvg, contains('cx="16"'));
    expect(moreSvg, isNot(contains('cx="28.6"')));

    final icons = Map<String, dynamic>.from(
      (pixelDarkPalette.toJson()['icons'] as Map?) ?? const {},
    );
    icons['soda_favorite'] = 'favorite';
    icons['soda_comment'] = 'comment_filled';
    icons['soda_share'] = 'share_filled';
    icons['soda_more'] = 'more_vert';
    final json = pixelDarkPalette.toJson()..['icons'] = icons;
    final parsed = ThemePalette.fromJson(json, base: pixelDarkPalette);
    expect(parsed, isNotNull);
    final tokens = buildTokens(parsed!);
    expect(tokens.icons.sodaFavorite.svgBytes, isNull);
    expect(tokens.icons.sodaFavorite.data, Icons.favorite);
    expect(tokens.icons.sodaComment.svgBytes, isNull);
    expect(tokens.icons.sodaComment.data, Icons.comment);
    expect(tokens.icons.sodaShare.svgBytes, isNull);
    expect(tokens.icons.sodaShare.data, Icons.share);
    expect(tokens.icons.sodaMore.svgBytes, isNull);
    expect(tokens.icons.sodaMore.data, Icons.more_vert);
  });
}
