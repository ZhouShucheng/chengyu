import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/features/music/session/music_cover_color.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/features/music/widgets/music_artwork_loader.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
  test('封面取色同时缓存低清封面 PNG 纹理，供仿汽水虚化背景使用', () async {
    const coverPng =
        'iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAYAAAAf8/9hAAAAKklEQVR4nGPYsO/af3y4YdoOvJhh1IBhYUBG3aL/+LBPXANePGrAsDAAALJPsB+ByGtRAAAAAElFTkSuQmCC';
    MusicCoverColorCache.resetForTest();
    MusicArtworkCache.resetForTest();
    addTearDown(MusicCoverColorCache.resetForTest);
    addTearDown(MusicArtworkCache.resetForTest);
    MusicArtworkCache.loaderOverride = (_) async => base64Decode(coverPng);
    const track = MusicTrack(
      title: 'T',
      location: DownloadLocation.file('/t.m4a'),
      cover: 'embedded:content://art/test',
    );
    final profile = await MusicCoverColorCache.loadProfile(track);
    expect(profile, isNotNull);
    expect(profile!.textureBytes, isNotNull);
    expect(profile.textureBytes!.length, greaterThan(0));
    final cached = await MusicCoverColorCache.loadProfile(track);
    expect(cached!.textureBytes, same(profile.textureBytes));
  });

  test('封面虚化蒙层有纹理时使用半透明氛围色，无纹理保留不透明渐变', () {
    final backdrop = coverBackdropColors(const Color(0xFF778899));
    final plain = coverBackdropLayerColors(backdrop, textured: false);
    expect(plain, [backdrop.start, backdrop.middle, backdrop.finish]);
    final textured = coverBackdropLayerColors(backdrop, textured: true);
    expect(textured, hasLength(3));
    for (final color in textured) {
      expect(color.a, lessThan(1));
      expect(color.a, greaterThan(0));
    }
  });

  test('封面取色缓存按封面 key 缓存主色与无封面结果，失败回落 null', () async {
    MusicCoverColorCache.resetForTest();
    addTearDown(MusicCoverColorCache.resetForTest);
    const green = Color(0xFF22AA55);
    var calls = 0;
    MusicCoverColorCache.loaderOverride = (track) async {
      calls += 1;
      if (track.cover == 'https://example.com/bad.jpg') {
        throw StateError('decode failed');
      }
      return track.cover == 'https://example.com/a.jpg' ? green : null;
    };
    const a = MusicTrack(
      title: 'A',
      location: DownloadLocation.file('/a.m4a'),
      cover: 'https://example.com/a.jpg',
    );
    const bad = MusicTrack(
      title: 'B',
      location: DownloadLocation.file('/b.m4a'),
      cover: 'https://example.com/bad.jpg',
    );
    const none = MusicTrack(
      title: 'C',
      location: DownloadLocation.file('/c.m4a'),
    );

    expect(MusicCoverColorCache.contains(a), isFalse);
    expect(MusicCoverColorCache.peek(a), isNull);
    expect(await MusicCoverColorCache.load(a), green);
    expect(calls, 1);
    expect(MusicCoverColorCache.contains(a), isTrue);
    expect(MusicCoverColorCache.peek(a), green);
    expect(MusicCoverColorCache.peekProfile(a)?.color, green);
    expect(
      MusicCoverColorCache.peekProfile(a)?.lightDirection,
      MusicCoverProfile.fallbackLightDirection,
    );
    // 命中缓存不重复取色。
    expect(await MusicCoverColorCache.load(a), green);
    expect(calls, 1);

    expect(await MusicCoverColorCache.load(bad), isNull);
    expect(MusicCoverColorCache.contains(bad), isTrue);
    expect(MusicCoverColorCache.peek(bad), isNull);
    expect(await MusicCoverColorCache.load(none), isNull);
  });

  test('像素主色量化跳过近黑近白与透明像素', () {
    // 2×2：3 个绿色 + 1 个白色；白色被跳过，应得到绿色主色。
    final rgba = Uint8List.fromList([
      0,
      180,
      80,
      255,
      0,
      180,
      80,
      255,
      0,
      180,
      80,
      255,
      255,
      255,
      255,
      255,
    ]);
    expect(
      MusicCoverColorCache.dominantColorFromRgba(rgba, 2, 2),
      const Color.fromARGB(255, 0, 180, 80),
    );
    // 全透明 / 空像素返回 null。
    final empty = Uint8List.fromList([0, 0, 0, 0, 0, 0, 0, 0]);
    expect(MusicCoverColorCache.dominantColorFromRgba(empty, 2, 1), isNull);
  });

  Uint8List quadrantRgba({required bool darkBottomRight, int size = 8}) {
    final rgba = Uint8List(size * size * 4);
    const light = [224, 210, 186, 255];
    const dark = [58, 82, 104, 255];
    for (var y = 0; y < size; y += 1) {
      for (var x = 0; x < size; x += 1) {
        final topLeft = x < size / 2 && y < size / 2;
        final color = (darkBottomRight ? topLeft : !topLeft) ? light : dark;
        final off = (y * size + x) * 4;
        rgba[off] = color[0];
        rgba[off + 1] = color[1];
        rgba[off + 2] = color[2];
        rgba[off + 3] = color[3];
      }
    }
    return rgba;
  }

  test('封面明暗方向由实际像素分布决定，纯色回落默认纵向', () {
    // 左上亮、右下暗 → 从右下暗端指向左上亮端（x / y 都为负）。
    final bottomRightDark = MusicCoverColorCache.analyzeRgba(
      quadrantRgba(darkBottomRight: true),
      8,
      8,
    );
    expect(bottomRightDark, isNotNull);
    expect(bottomRightDark!.lightDirection.dx, lessThan(-0.3));
    expect(bottomRightDark.lightDirection.dy, lessThan(-0.3));
    expect(bottomRightDark.lightDirection.distance, closeTo(1.0, 0.001));

    // 左上暗、右下亮 → 方向反过来。
    final topLeftDark = MusicCoverColorCache.analyzeRgba(
      quadrantRgba(darkBottomRight: false),
      8,
      8,
    );
    expect(topLeftDark, isNotNull);
    expect(topLeftDark!.lightDirection.dx, greaterThan(0.3));
    expect(topLeftDark.lightDirection.dy, greaterThan(0.3));

    // 左右方向：左暗右亮 → 水平向右。
    const width = 8;
    const height = 8;
    final horizontal = Uint8List(width * height * 4);
    for (var y = 0; y < height; y += 1) {
      for (var x = 0; x < width; x += 1) {
        final value = x < width / 2 ? 70 : 210;
        final off = (y * width + x) * 4;
        horizontal[off] = value;
        horizontal[off + 1] = 150;
        horizontal[off + 2] = 130;
        horizontal[off + 3] = 255;
      }
    }
    final horizontalDir = MusicCoverColorCache.lightDirectionFromRgba(
      horizontal,
      width,
      height,
    );
    expect(horizontalDir, isNotNull);
    expect(horizontalDir!.dx, greaterThan(0.85));
    expect(horizontalDir.dy.abs(), lessThan(0.2));

    // 纯色 / 透明：没有方向，analyzeRgba 回落默认纵向（上暗下亮）。
    final uniform = Uint8List.fromList([
      for (var i = 0; i < 16; i += 1) ...[120, 160, 130, 255],
    ]);
    final uniformProfile = MusicCoverColorCache.analyzeRgba(uniform, 4, 4);
    expect(uniformProfile, isNotNull);
    expect(
      uniformProfile!.lightDirection,
      MusicCoverProfile.fallbackLightDirection,
    );
    expect(MusicCoverColorCache.lightDirectionFromRgba(uniform, 4, 4), isNull);
    final empty = Uint8List(16 * 4);
    expect(MusicCoverColorCache.analyzeRgba(empty, 4, 4), isNull);
  });

  test('封面氛围色取面积平均而非最鲜艳主色，并压成低饱和中等偏深底色', () {
    // 3 个米白像素 + 1 个高饱和粉色像素：平均色应偏米白暖灰，而不是纯粉。
    final rgba = Uint8List.fromList([
      245,
      235,
      225,
      255,
      245,
      235,
      225,
      255,
      245,
      235,
      225,
      255,
      230,
      100,
      140,
      255,
    ]);
    final average = MusicCoverColorCache.averageColorFromRgba(rgba, 2, 2);
    expect(average, const Color.fromARGB(255, 241, 201, 204));
    final profile = MusicCoverColorCache.analyzeRgba(rgba, 2, 2);
    expect(profile, isNotNull);
    expect(profile!.ambientColor, average);
    expect(profile.ambient, average);
    expect(profile.color, isNot(profile.ambient));

    final ambient = coverAmbientColor(profile.ambient);
    final hsl = HSLColor.fromColor(ambient);
    expect(hsl.saturation, lessThanOrEqualTo(0.24));
    expect(ambient.computeLuminance(), inInclusiveRange(0.12, 0.17));
    expect(contrastRatio(Colors.white, ambient), greaterThanOrEqualTo(4.5));
    expect(
      coverAmbientColor(const Color(0xFFF0EAE2)).computeLuminance(),
      inInclusiveRange(0.12, 0.17),
    );
  });

  test('封面取色主题保留排版参数，统一派生低饱和深底浅字色板', () {
    const light = DeepseekLightTheme();
    const dark = DeepseekDarkTheme();
    const green = Color(0xFF22AA55);
    const purple = Color(0xFFAA44CC);
    final tintedLight = coverTintedTheme(light, green);
    final tintedDark = coverTintedTheme(dark, green);
    final purpleLight = coverTintedTheme(light, purple);

    expect(tintedLight.id, light.id);
    expect(tintedLight.name, light.name);
    expect(tintedLight.kind, ThemeKind.night);
    expect(tintedDark.kind, ThemeKind.night);
    expect(tintedLight.tokens.type.family, light.tokens.type.family);
    expect(
      tintedLight.tokens.type.body.fontSize,
      light.tokens.type.body.fontSize,
    );
    expect(
      tintedLight.tokens.metrics.buttonHeight,
      light.tokens.metrics.buttonHeight,
    );

    final lt = tintedLight.tokens;
    final dt = tintedDark.tokens;
    expect(lt.colors.page, isNot(light.tokens.colors.page));
    expect(lt.colors.page.computeLuminance(), inInclusiveRange(0.12, 0.17));
    expect(dt.colors.page, lt.colors.page);
    expect(lt.colors.text.computeLuminance(), greaterThan(0.5));
    expect(lt.soda.foreground.computeLuminance(), greaterThan(0.5));
    expect(
      contrastRatio(lt.colors.text, lt.colors.page),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrastRatio(dt.colors.text, dt.colors.page),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrastRatio(lt.colors.label, lt.colors.page),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrastRatio(lt.soda.playForeground, lt.soda.played),
      greaterThanOrEqualTo(4.5),
    );
    // 局部色板、模式 token 与背景图案都跟随封面氛围色。
    expect(lt.soda.backgroundTop, isNot(light.tokens.soda.backgroundTop));
    expect(lt.music.backgroundTop, isNot(light.tokens.music.backgroundTop));
    expect(lt.patterns.page.base, lt.colors.page);
    expect(lt.patterns.page.dot, lt.colors.pageDot);
    expect(lt.colors.page, isNot(purpleLight.tokens.colors.page));

    // 暗端在右下、亮端在左上 → 渐变从右下指向左上，统一柔和氛围渐变。
    const diagonal = Offset(-1, -1);
    final backdrop = coverBackdropColors(green, lightDirection: diagonal);
    expect(backdrop.begin.x, closeTo(0.6505, 0.001));
    expect(backdrop.begin.y, closeTo(0.6505, 0.001));
    expect(backdrop.end.x, closeTo(-0.6505, 0.001));
    expect(backdrop.end.y, closeTo(-0.6505, 0.001));
    expect(backdrop.start, isNot(backdrop.finish));
    expect(
      backdrop.start.computeLuminance(),
      lessThan(backdrop.middle.computeLuminance()),
    );
    expect(
      backdrop.middle.computeLuminance(),
      lessThan(backdrop.finish.computeLuminance()),
    );
    expect(backdrop.start.computeLuminance(), inInclusiveRange(0.10, 0.17));
    expect(
      backdrop.finish.computeLuminance() - backdrop.start.computeLuminance(),
      lessThan(0.04),
    );
    expect(
      contrastRatio(Colors.white, backdrop.finish),
      greaterThanOrEqualTo(4.5),
    );

    // 封面接近纯色时使用默认纵向方向（上暗下亮）。
    final fallback = coverBackdropColors(green);
    expect(fallback.begin.x, 0);
    expect(fallback.begin.y, closeTo(-0.92, 0.001));
    expect(fallback.end.y, closeTo(0.92, 0.001));
  });
}
