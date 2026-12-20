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

    final greenBackdrop = coverBackdropColors(green, dark: false);
    expect(greenBackdrop.top, isNot(greenBackdrop.bottom));
    expect(greenBackdrop.top.computeLuminance(), greaterThan(0.5));
    final darkBackdrop = coverBackdropColors(green, dark: true);
    expect(darkBackdrop.top.computeLuminance(), lessThan(0.3));
  });
}
