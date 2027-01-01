import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:chengyu_app/ui/ui.dart';

final _svg = Uint8List.fromList(
  utf8.encode(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 16">'
    '<rect width="8" height="16" fill="#102030"/></svg>',
  ),
);

const _colors = {
  'page': '#000000',
  'pageDot': '#111111',
  'panel': '#161616',
  'panelDot': '#1C1C1C',
  'sunk': '#0A0A0A',
  'sunkDot': '#121212',
  'frame': '#2A2A2A',
  'shade': '#000000',
  'accent': '#00E5FF',
  'accentDark': '#0088AA',
  'success': '#39FF88',
  'danger': '#FF3D8B',
  'text': '#FFFFFF',
  'muted': '#AAAAAA',
  'label': '#CCCCCC',
  'field': '#101010',
  'fieldDot': '#181818',
  'focus': '#FF4FD8',
};

void main() {
  Map<String, Object> ambientProfile(String effect) => {
    'programs': [
      {
        'id': 'theme.ambient',
        'name': '背景',
        'layers': [
          {'effect': effect},
        ],
      },
    ],
    'bindings': [
      {'trigger': 'ambient', 'scope': 'global', 'program': 'theme.ambient'},
    ],
  };
  testWidgets('SVG 背景用 SvgPicture 铺满页面', (tester) async {
    final palette = ThemePalette.fromJson({
      'id': 'svg-background',
      'name': 'SVG 背景',
      'colors': _colors,
    });
    expect(palette, isNotNull);
    final theme = PaletteTheme(
      palette!,
      resources: ThemeResources(backgroundSvgBytes: _svg),
    );

    await tester.pumpWidget(
      AppThemeScope(
        theme: theme,
        child: const MaterialApp(
          home: Scaffold(
            body: Stack(fit: StackFit.expand, children: [CheckerBackground()]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final picture = tester.widget<SvgPicture>(find.byType(SvgPicture));
    expect(picture.fit, BoxFit.cover);
    expect(find.byType(CustomPaint), findsWidgets);
  });

  testWidgets('backgroundMotion 叠加星点动效层', (tester) async {
    final palette = ThemePalette.fromJson({
      'id': 'starfield',
      'name': '星空',
      'colors': _colors,
      'motionProfile': ambientProfile('starfield'),
      'backgroundMotion': {
        'stars': 24,
        'twinkle': 0.6,
        'speed': 0.5,
        'drift': 0.05,
        'colors': ['#FFFFFF', '#5CF8FF', '#FF4FD8'],
      },
    });
    expect(palette, isNotNull);
    final theme = PaletteTheme(palette!);

    await tester.pumpWidget(
      AppThemeScope(
        theme: theme,
        child: const MaterialApp(
          home: Scaffold(
            body: Stack(fit: StackFit.expand, children: [CheckerBackground()]),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(find.byType(PixelStarfield), findsOneWidget);
    expect(
      tester.widget<PixelStarfield>(find.byType(PixelStarfield)).motion.stars,
      24,
    );
  });

  testWidgets('星点动效会持续请求新帧', (tester) async {
    final palette = ThemePalette.fromJson({
      'id': 'starfield-ticking',
      'name': '动态星空',
      'colors': _colors,
      'motionProfile': ambientProfile('starfield'),
      'backgroundMotion': {
        'stars': 24,
        'colors': ['#FFFFFF'],
      },
    });
    final theme = PaletteTheme(palette!);

    await tester.pumpWidget(
      AppThemeScope(
        theme: theme,
        child: const MaterialApp(
          home: Scaffold(
            body: Stack(fit: StackFit.expand, children: [CheckerBackground()]),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.binding.hasScheduledFrame, isTrue);

    // 结束测试前移除动画组件，避免遗留 Ticker。
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('关闭系统动画时星点保持静态并可稳定结束', (tester) async {
    final palette = ThemePalette.fromJson({
      'id': 'starfield-still',
      'name': '静态星空',
      'colors': _colors,
      'motionProfile': ambientProfile('starfield'),
      'backgroundMotion': {
        'stars': 24,
        'colors': ['#FFFFFF'],
      },
    });
    final theme = PaletteTheme(palette!);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: AppThemeScope(
          theme: theme,
          child: const MaterialApp(
            home: Scaffold(
              body: Stack(
                fit: StackFit.expand,
                children: [CheckerBackground()],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PixelStarfield), findsOneWidget);
  });

  testWidgets('没有 SVG 背景时不会渲染 SvgPicture', (tester) async {
    final palette = ThemePalette.fromJson({
      'id': 'plain',
      'name': '纯色',
      'colors': _colors,
    });
    final theme = PaletteTheme(palette!);

    await tester.pumpWidget(
      AppThemeScope(
        theme: theme,
        child: const MaterialApp(
          home: Scaffold(
            body: Stack(fit: StackFit.expand, children: [CheckerBackground()]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SvgPicture), findsNothing);
    expect(find.byType(PixelStarfield), findsNothing);
  });
}
