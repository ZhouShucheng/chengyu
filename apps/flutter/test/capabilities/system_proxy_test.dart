import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/network/system_proxy.dart';

class _FakeResolver implements SystemProxyResolver {
  String rule = systemProxyDirect;
  final List<Uri> resolved = [];

  @override
  Future<String> resolve(Uri uri) async {
    resolved.add(uri);
    return rule;
  }
}

/// 绕过 TestWidgetsFlutterBinding 的 HTTP mock，使用真实本机 HttpClient。
class _RealHttpOverrides extends HttpOverrides {}

void main() {
  test('系统代理：PROXY 规则真正走代理，DIRECT 规则直连，规则变化后切换客户端', () async {
    final proxyHits = <String>[];
    final proxy = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => proxy.close(force: true));
    proxy.listen((request) async {
      proxyHits.add(request.uri.toString());
      request.response
        ..statusCode = HttpStatus.ok
        ..write('via-proxy');
      await request.response.close();
    });

    final directHits = <String>[];
    final target = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => target.close(force: true));
    target.listen((request) async {
      directHits.add(request.uri.path);
      request.response
        ..statusCode = HttpStatus.ok
        ..write('direct');
      await request.response.close();
    });

    final resolver = _FakeResolver()..rule = 'PROXY 127.0.0.1:${proxy.port}';
    final clients = SystemHttpClients(resolver: resolver);
    addTearDown(clients.close);

    await HttpOverrides.runWithHttpOverrides(() async {
      final proxiedUri = Uri.parse('http://example.invalid/proxied');
      final proxiedClient = await clients.clientFor(proxiedUri);
      final proxiedRequest = await proxiedClient.getUrl(proxiedUri);
      final proxiedResponse = await proxiedRequest.close();
      expect(proxiedResponse.statusCode, HttpStatus.ok);
      expect(await utf8.decoder.bind(proxiedResponse).join(), 'via-proxy');

      resolver.rule = systemProxyDirect;
      final directUri = Uri.parse('http://127.0.0.1:${target.port}/direct');
      final directClient = await clients.clientFor(directUri);
      expect(identical(directClient, proxiedClient), isFalse);
      final directRequest = await directClient.getUrl(directUri);
      final directResponse = await directRequest.close();
      expect(directResponse.statusCode, HttpStatus.ok);
      expect(await utf8.decoder.bind(directResponse).join(), 'direct');
    }, _RealHttpOverrides());

    expect(proxyHits, ['http://example.invalid/proxied']);
    expect(directHits, ['/direct']);
    expect(resolver.resolved.map((uri) => uri.host), [
      'example.invalid',
      '127.0.0.1',
    ]);
  });

  test('系统代理：独立客户端按目标 URI 使用系统规则', () async {
    final proxyHits = <String>[];
    final proxy = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => proxy.close(force: true));
    proxy.listen((request) async {
      proxyHits.add(request.uri.toString());
      request.response
        ..statusCode = HttpStatus.ok
        ..write('ok');
      await request.response.close();
    });
    final resolver = _FakeResolver()..rule = 'PROXY 127.0.0.1:${proxy.port}';
    await HttpOverrides.runWithHttpOverrides(() async {
      final uri = Uri.parse('http://media.example.invalid/audio');
      final client = await createSystemHttpClient(uri, resolver: resolver);
      final request = await client.getUrl(uri);
      final response = await request.close();
      expect(response.statusCode, HttpStatus.ok);
      await response.drain<void>();
      client.close(force: true);
    }, _RealHttpOverrides());
    expect(proxyHits, ['http://media.example.invalid/audio']);
  });

  test('系统代理：关闭后的客户端池拒绝新请求', () async {
    final clients = SystemHttpClients(resolver: _FakeResolver());
    clients.close();
    await expectLater(
      clients.clientFor(Uri.parse('https://example.invalid/')),
      throwsA(isA<StateError>()),
    );
  });
}
