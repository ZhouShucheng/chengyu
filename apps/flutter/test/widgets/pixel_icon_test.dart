import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/ui/ui.dart';

final _svg = Uint8List.fromList(
  utf8.encode(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
    '<path d="M4 4h16v16H4z"/></svg>',
  ),
);

void main() {
  test('SVG 校验拒绝脚本、外部引用与大文件', () {
    expect(isSafeThemeSvg(_svg), isTrue);
    for (final bad in [
      '<svg xmlns="http://www.w3.org/2000/svg"><script/></svg>',
      '<svg xmlns="http://www.w3.org/2000/svg"><use href="https://x/y.svg#a"/></svg>',
      '<svg xmlns="http://www.w3.org/2000/svg"><path onload="x"/></svg>',
      '<!DOCTYPE svg><svg/>',
      '<svg><filter id="f"/></svg>',
    ]) {
      expect(isSafeThemeSvg(Uint8List.fromList(utf8.encode(bad))), isFalse);
    }
    expect(isSafeThemeSvg(Uint8List(maxThemeSvgBytes + 1)), isFalse);
  });

  testWidgets('PixelIcon 渲染 SVG，并按 tint 决定是否着色', (tester) async {
    Future<void> pump(ThemeIcon icon) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: PixelIcon(icon, size: 24, color: Colors.red)),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pump(ThemeIcon(Icons.check, svgBytes: _svg));
    final tinted = tester.widget<SvgPicture>(find.byType(SvgPicture));
    expect(tinted.colorFilter, isNotNull);
    expect(find.byType(Icon), findsNothing);

    await pump(ThemeIcon(Icons.check, svgBytes: _svg, tint: false));
    final plain = tester.widget<SvgPicture>(find.byType(SvgPicture));
    expect(plain.colorFilter, isNull);
  });

  testWidgets('PixelIcon 没有资源时回退 Material 字形', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PixelIcon(ThemeIcon(Icons.check), size: 24, color: Colors.red),
        ),
      ),
    );
    expect(find.byIcon(Icons.check), findsOneWidget);
  });
}
