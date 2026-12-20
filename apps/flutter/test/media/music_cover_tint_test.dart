import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/features/music/session/music_cover_color.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';
import 'package:chengyu_app/ui/ui.dart';

void main() {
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

  test('封面取色主题保留明暗与排版参数，整份颜色层跟随封面变化', () {
    const light = DeepseekLightTheme();
    const dark = DeepseekDarkTheme();
    const green = Color(0xFF22AA55);
    const purple = Color(0xFFAA44CC);
    final tintedLight = coverTintedTheme(light, green);
    final tintedDark = coverTintedTheme(dark, green);
    final purpleLight = coverTintedTheme(light, purple);

    expect(tintedLight.id, light.id);
    expect(tintedLight.kind, light.kind);
    expect(tintedLight.name, light.name);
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
    expect(lt.colors.page.computeLuminance(), greaterThan(0.55));
    expect(dt.colors.page.computeLuminance(), lessThan(0.25));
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
    // 整 app 变色：普通色板、经典音乐 token、soda token 与背景图案都跟随封面。
    expect(lt.soda.backgroundTop, isNot(light.tokens.soda.backgroundTop));
    expect(lt.music.backgroundTop, isNot(light.tokens.music.backgroundTop));
    expect(lt.patterns.page.base, lt.colors.page);
    expect(lt.patterns.page.dot, lt.colors.pageDot);
    expect(lt.colors.page, isNot(purpleLight.tokens.colors.page));

    // 暗端在右下、亮端在左上 → 渐变从右下指向左上。
    const diagonal = Offset(-1, -1);
    final greenBackdrop = coverBackdropColors(
      green,
      dark: false,
      lightDirection: diagonal,
    );
    expect(greenBackdrop.begin.x, closeTo(0.6505, 0.001));
    expect(greenBackdrop.begin.y, closeTo(0.6505, 0.001));
    expect(greenBackdrop.end.x, closeTo(-0.6505, 0.001));
    expect(greenBackdrop.end.y, closeTo(-0.6505, 0.001));
    expect(greenBackdrop.start, isNot(greenBackdrop.finish));
    expect(greenBackdrop.start.computeLuminance(), greaterThan(0.5));
    expect(
      greenBackdrop.start.computeLuminance(),
      lessThan(greenBackdrop.middle.computeLuminance()),
    );
    expect(
      greenBackdrop.middle.computeLuminance(),
      lessThan(greenBackdrop.finish.computeLuminance()),
    );
    expect(
      greenBackdrop.finish.computeLuminance() -
          greenBackdrop.start.computeLuminance(),
      lessThan(0.04),
    );

    final darkBackdrop = coverBackdropColors(
      green,
      dark: true,
      lightDirection: diagonal,
    );
    expect(darkBackdrop.start.computeLuminance(), lessThan(0.2));
    expect(
      darkBackdrop.start.computeLuminance(),
      lessThan(darkBackdrop.middle.computeLuminance()),
    );
    expect(
      darkBackdrop.middle.computeLuminance(),
      lessThan(darkBackdrop.finish.computeLuminance()),
    );
    expect(
      darkBackdrop.finish.computeLuminance() -
          darkBackdrop.start.computeLuminance(),
      lessThan(0.04),
    );

    // 封面接近纯色时使用默认纵向方向（上暗下亮）。
    final fallback = coverBackdropColors(green, dark: true);
    expect(fallback.begin.x, 0);
    expect(fallback.begin.y, closeTo(-0.92, 0.001));
    expect(fallback.end.y, closeTo(0.92, 0.001));
  });
}
