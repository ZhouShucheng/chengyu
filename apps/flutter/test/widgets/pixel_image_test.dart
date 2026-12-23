import 'dart:convert';
import 'dart:io';

import 'package:chengyu_app/ui/ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const String _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

/// 绕过 `TestWidgetsFlutterBinding` 的 HTTP mock，使用真实本机 `HttpClient`。
class _RealHttpOverrides extends HttpOverrides {}

Future<void> _pumpPixelImage(
  WidgetTester tester, {
  required String url,
  required Map<String, String> headers,
}) async {
  await tester.pumpWidget(
    MotionScope(
      reduceMotion: true,
      child: AppThemeScope(
        theme: defaultTheme,
        child: AppUiScope(
          slots: AppUiSlots.empty,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              body: Center(
                child: PixelImage(url: url, headers: headers, cacheWidth: 32),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('PixelImage 用 headers.set 写入网易云等 CDN 要求的 User-Agent 并加载图片', (
    tester,
  ) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final seenAgents = <String?>[];
    server.listen((request) async {
      final agent = request.headers.value('user-agent');
      seenAgents.add(agent);
      if (agent == null || agent.startsWith('Dart/')) {
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
        return;
      }
      request.response.headers.contentType = ContentType('image', 'png');
      request.response.add(base64Decode(_pngBase64));
      await request.response.close();
    });
    final url = 'http://127.0.0.1:${server.port}/cover.png';

    await HttpOverrides.runWithHttpOverrides(() async {
      await tester.runAsync(() async {
        await _pumpPixelImage(
          tester,
          url: url,
          headers: const {'User-Agent': 'Mozilla/5.0 (Windows NT 10.0)'},
        );
        await Future<void>.delayed(const Duration(milliseconds: 300));
        await tester.pump();
      });
    }, _RealHttpOverrides());

    expect(seenAgents, ['Mozilla/5.0 (Windows NT 10.0)']);
    expect(find.byType(RawImage), findsOneWidget);
  });
}
