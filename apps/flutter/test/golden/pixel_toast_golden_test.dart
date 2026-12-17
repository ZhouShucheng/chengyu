import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:toolbox_app/ui/ui.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final pixel = FontLoader(const PixelDarkTheme().tokens.type.family)
      ..addFont(
        rootBundle.load('assets/fonts/fusion-pixel-12px-proportional-sc.ttf'),
      );
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await Future.wait([pixel.load(), icons.load()]);
  });

  testWidgets('轻提示原子组件：默认与自定义样式', (tester) async {
    tester.view.physicalSize = const Size(390, 240);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const theme = PixelDarkTheme();
    await tester.pumpWidget(
      MotionScope(
        reduceMotion: true,
        child: AppThemeScope(
          theme: theme,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildMaterialTheme(theme),
            home: ColoredBox(
              color: theme.tokens.colors.page,
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(theme.tokens.metrics.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const PixelToast(message: '内置主题不能删除'),
                      SizedBox(height: theme.tokens.metrics.lg),
                      const PixelToast(
                        message: '已复制主题提示词',
                        style: PixelToastStyle(
                          background: Color(0xFF16324F),
                          foreground: Color(0xFFD7E9FF),
                          border: Color(0xFF64B5F6),
                          shadow: false,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pixel_toast_pixel.png'),
    );
  });
}
