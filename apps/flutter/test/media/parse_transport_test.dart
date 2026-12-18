import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/parse/parse_transport_io.dart';
import 'package:chengyu_app/capabilities/parse/parse_types.dart';

void main() {
  late HttpServer server;
  late IoParseTransport transport;
  late String origin;
  final seen = <String, String>{};

  setUp(() async {
    transport = IoParseTransport(defaultTimeoutMs: 2000);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    origin = 'http://127.0.0.1:${server.port}';
    server.listen((request) async {
      final path = request.uri.path;
      if (path == '/headers') {
        seen['referer'] = request.headers.value('referer') ?? '';
        seen['cookie'] = request.headers.value('cookie') ?? '';
        final response = request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..headers.add(HttpHeaders.setCookieHeader, 'a=1; Path=/')
          ..headers.add(HttpHeaders.setCookieHeader, 'b=2; Path=/');
        response.write(jsonEncode({'path': path}));
        await response.close();
        return;
      }
      if (path == '/redirect') {
        final response = request.response
          ..statusCode = HttpStatus.found
          ..headers.set(HttpHeaders.locationHeader, '/final');
        await response.close();
        return;
      }
      if (path == '/slow') {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        request.response.write('late');
        await request.response.close();
        return;
      }
      request.response.write('final');
      await request.response.close();
    });
  });

  tearDown(() async {
    await transport.close();
    await server.close(force: true);
  });

  test('透传请求头并拆分 Set-Cookie', () async {
    final response = await transport.send(
      ParseHttpRequest(
        url: '$origin/headers',
        headers: const {
          'referer': 'https://www.bilibili.com/',
          'cookie': 'SESSDATA=test',
        },
      ),
    );

    expect(response.status, 200);
    expect(response.headers['content-type'], contains('application/json'));
    expect(jsonDecode(response.body), {'path': '/headers'});
    expect(seen['referer'], 'https://www.bilibili.com/');
    expect(seen['cookie'], 'SESSDATA=test');
    expect(response.setCookie, hasLength(2));
    expect(response.setCookie.first, startsWith('a=1'));
  });

  test('跟随重定向时返回最终地址', () async {
    final response = await transport.send(
      ParseHttpRequest(url: '$origin/redirect'),
    );
    expect(response.status, 200);
    expect(response.url, '$origin/final');
    expect(response.body, 'final');
  });

  test('手动重定向只返回 302 与 Location', () async {
    final response = await transport.send(
      ParseHttpRequest(url: '$origin/redirect', redirect: ParseRedirect.manual),
    );
    expect(response.status, HttpStatus.found);
    expect(response.headers['location'], '/final');
    expect(response.url, '$origin/redirect');
  });

  test('请求超时抛 TimeoutException', () async {
    await expectLater(
      transport.send(ParseHttpRequest(url: '$origin/slow', timeoutMs: 60)),
      throwsA(isA<TimeoutException>()),
    );
  });

  test('关闭后拒绝新请求', () async {
    await transport.close();
    await expectLater(
      transport.send(ParseHttpRequest(url: '$origin/final')),
      throwsA(isA<TransportClosedError>()),
    );
  });
}
