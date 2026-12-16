import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/core/home/home_tile.dart';
import 'package:toolbox_app/ui/ui.dart';

void main() {
  test('默认首页 token 与形状集合', () {
    final dark = PixelDarkTheme().tokens;
    expect(dark.homeShapes, defaultHomeTileShapes);
    expect(dark.metrics.homeHeaderHeight, 48);
    expect(dark.metrics.homeTabIndicatorWidth, 28);
    expect(dark.metrics.homeTabIndicatorHeight, 3);
    expect(dark.metrics.menuWidth, 24);
    expect(dark.metrics.menuLineHeight, 3);
    expect(dark.metrics.menuLineGap, 4);
    expect(dark.metrics.homeGridGap, 12);
    expect(dark.metrics.homeTileCut, 10);
    expect(dark.metrics.drawerWidth, 300);
    expect(dark.metrics.radiusHomeTile, 0);
    expect(DeepseekLightTheme().tokens.metrics.radiusHomeTile, 14);
    expect(DeepseekDarkTheme().tokens.metrics.radiusHomeTile, 14);
    expect(dark.icons.home.data, Icons.home_outlined);
    expect(dark.icons.notes.data, Icons.notes);
    expect(dark.icons.music.data, Icons.music_note);
    expect(dark.icons.ledger.data, Icons.receipt_long);
    expect(dark.icons.dragHandle.data, Icons.drag_indicator);
  });

  test('旧主题包缺少 homeShapes 时用默认值，新字段可覆盖并往返', () {
    final legacy = pixelDarkPalette.toJson()..remove('homeShapes');
    final parsed = ThemePalette.fromJson(jsonDecode(jsonEncode(legacy)));
    expect(parsed, isNotNull);
    expect(parsed!.homeShapes, defaultHomeTileShapes);

    final custom = pixelDarkPalette.toJson()
      ..['homeShapes'] = ['pill', 'circle']
      ..['metrics'] = {
        'homeHeaderHeight': 56,
        'menuWidth': 28,
        'homeGridGap': 20,
        'drawerWidth': 280,
      }
      ..['radii'] = {'homeTile': 8}
      ..['icons'] = {'notes': 'edit_note', 'music': 'play_arrow'};
    final parsedCustom = ThemePalette.fromJson(jsonDecode(jsonEncode(custom)));
    expect(parsedCustom, isNotNull);
    expect(parsedCustom!.homeShapes, [
      HomeTileShape.pill,
      HomeTileShape.circle,
    ]);
    final tokens = buildTokens(parsedCustom);
    expect(tokens.homeShapes, [HomeTileShape.pill, HomeTileShape.circle]);
    expect(tokens.metrics.homeHeaderHeight, 56);
    expect(tokens.metrics.menuWidth, 28);
    expect(tokens.metrics.homeGridGap, 20);
    expect(tokens.metrics.drawerWidth, 280);
    expect(tokens.metrics.radiusHomeTile, 8);
    expect(tokens.icons.notes.data, Icons.edit_note);
    expect(tokens.icons.music.data, Icons.play_arrow);

    final roundTrip = ThemePalette.fromJson(
      jsonDecode(jsonEncode(parsedCustom.toJson())),
    );
    expect(roundTrip!.homeShapes, [HomeTileShape.pill, HomeTileShape.circle]);
    expect(roundTrip.toJson()['homeShapes'], ['pill', 'circle']);
  });

  test('homeShapes 非法时拒绝导入，extends 继承并可覆盖', () {
    final invalid = pixelDarkPalette.toJson()..['homeShapes'] = ['triangle'];
    expect(ThemePalette.fromJson(jsonDecode(jsonEncode(invalid))), isNull);
    final wrongType = pixelDarkPalette.toJson()..['homeShapes'] = 'circle';
    expect(ThemePalette.fromJson(jsonDecode(jsonEncode(wrongType))), isNull);

    final inherited = ThemePalette.fromJson({
      'id': 'child',
      'name': '子主题',
    }, base: pixelDarkPalette);
    expect(inherited, isNotNull);
    expect(inherited!.homeShapes, defaultHomeTileShapes);

    final overridden = ThemePalette.fromJson({
      'id': 'child',
      'name': '子主题',
      'homeShapes': ['cut'],
    }, base: pixelDarkPalette);
    expect(overridden!.homeShapes, [HomeTileShape.cut]);
  });
}
