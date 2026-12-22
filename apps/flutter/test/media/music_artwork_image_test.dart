import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_artwork/music_artwork_image.dart';

const String _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('封面图片 provider：用 headers.set 覆盖默认 Dart UA 并加载图片', () async {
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
      final provider = musicArtworkImage(
        url,
        headers: const {'User-Agent': 'Mozilla/5.0 (Linux; Android 14)'},
      );
      expect(
        provider,
        musicArtworkImage(
          url,
          headers: const {'User-Agent': 'Mozilla/5.0 (Linux; Android 14)'},
        ),
      );
      expect(provider, isNot(musicArtworkImage(url)));

      final image = await _resolve(provider);
      expect(image.image.width, 1);
      expect(image.image.height, 1);
      expect(seenAgents.single, 'Mozilla/5.0 (Linux; Android 14)');
      image.image.dispose();

      // 不覆盖 UA 时被模拟 CDN 拒绝（与网易云封面 CDN 行为一致）。
      await expectLater(
        _resolve(musicArtworkImage(url)),
        throwsA(isA<NetworkImageLoadException>()),
      );
    }, _RealHttpOverrides());
  });
}

/// 绕过 `TestWidgetsFlutterBinding` 的 HTTP mock，使用真实本机 `HttpClient`。
class _RealHttpOverrides extends HttpOverrides {}

Future<ImageInfo> _resolve(ImageProvider provider) {
  final completer = Completer<ImageInfo>();
  final stream = provider.resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) {
      stream.removeListener(listener);
      if (!completer.isCompleted) completer.complete(info);
    },
    onError: (Object error, StackTrace? stack) {
      stream.removeListener(listener);
      if (!completer.isCompleted) completer.completeError(error, stack);
    },
  );
  stream.addListener(listener);
  return completer.future;
}
