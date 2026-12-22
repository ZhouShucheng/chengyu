import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_http.dart';
import 'package:chengyu_app/capabilities/music_feed/music_feed_types.dart';

void main() {
  test('MusicFeedTransport 默认限制 2 MB，封面请求可单独放宽响应体上限', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final payload = Uint8List(2 * 1024 * 1024 + 1024);
    server.listen((request) async {
      try {
        request.response.headers.contentType = ContentType('image', 'jpeg');
        request.response.add(payload);
        await request.response.close();
      } catch (_) {
        // 默认上限触发提前断开时忽略连接关闭异常。
      }
    });
    final transport = createMusicFeedTransport();
    addTearDown(transport.close);
    final url = 'http://127.0.0.1:${server.port}/cover.jpg';
    await expectLater(
      transport.send(MusicFeedHttpRequest(method: 'GET', url: url)),
      throwsA(
        isA<MusicFeedException>().having(
          (error) => error.code,
          'code',
          'BAD_RESPONSE',
        ),
      ),
    );
    final response = await transport.send(
      MusicFeedHttpRequest(
        method: 'GET',
        url: url,
        maxBodyBytes: 4 * 1024 * 1024,
      ),
    );
    expect(response.status, 200);
    expect(response.bodyBytes?.length, payload.length);
  });
}
