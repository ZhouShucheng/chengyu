import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/clip/clip_types.dart';
import 'package:chengyu_app/capabilities/clip/range_proxy_io.dart';
import 'package:chengyu_app/core/media/cancel.dart';

void main() {
  test('本地 Range 代理只转发请求的字节并校验令牌路径', () async {
    final payload = Uint8List.fromList(
      List.generate(4096, (index) => index % 251),
    );
    final ranges = <String?>[];
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    upstream.listen((request) async {
      final range = request.headers.value(HttpHeaders.rangeHeader);
      ranges.add(range);
      final match = RegExp(r'^bytes=(\d+)-(\d+)$').firstMatch(range ?? '');
      if (match == null) {
        request.response.statusCode = HttpStatus.ok;
        request.response.add(payload);
      } else {
        final start = int.parse(match.group(1)!);
        final end = int.parse(match.group(2)!);
        request.response.statusCode = HttpStatus.partialContent;
        request.response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-$end/${payload.length}',
        );
        request.response.contentLength = end - start + 1;
        request.response.add(payload.sublist(start, end + 1));
      }
      await request.response.close();
    });

    final proxy = const IoClipRangeProxy();
    final bytes = <int>[];
    final session = await proxy.open(
      source: ClipSource(
        url: 'http://127.0.0.1:${upstream.port}/video.mp4',
        headers: const {'referer': 'https://example.com/'},
        fileName: '示例视频.mp4',
      ),
      cancel: CancelToken(),
      onBytes: bytes.add,
    );
    expect(session.totalBytes, payload.length);
    expect(session.url.host, '127.0.0.1');
    expect(session.url.path, matches(r'^/clip/[a-f0-9]{32}/input\.mp4$'));
    expect(ranges, ['bytes=0-0']);

    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    final request = await client.getUrl(session.url);
    request.headers.set(HttpHeaders.rangeHeader, 'bytes=100-199');
    final response = await request.close();
    final received = await response.fold<List<int>>(
      <int>[],
      (all, chunk) => all..addAll(chunk),
    );
    expect(response.statusCode, HttpStatus.partialContent);
    expect(
      response.headers.value(HttpHeaders.contentRangeHeader),
      'bytes 100-199/4096',
    );
    expect(received, payload.sublist(100, 200));
    expect(
      bytes.fold<int>(0, (sum, value) => sum + value),
      greaterThanOrEqualTo(100),
    );
    expect(ranges, ['bytes=0-0', 'bytes=100-199']);

    final unknown = await client.getUrl(
      session.url.replace(path: '/clip/not-the-token/input.mp4'),
    );
    final denied = await unknown.close();
    expect(denied.statusCode, HttpStatus.notFound);
    await denied.drain<void>();

    await session.close();
  });

  test('服务器不支持 Range 时明确返回不支持', () async {
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    upstream.listen((request) async {
      request.response.statusCode = HttpStatus.ok;
      request.response.add(List<int>.filled(2048, 7));
      await request.response.close();
    });

    final proxy = const IoClipRangeProxy();
    await expectLater(
      proxy.open(
        source: ClipSource(
          url: 'http://127.0.0.1:${upstream.port}/video.mp4',
          fileName: 'video.mp4',
        ),
        cancel: CancelToken(),
        onBytes: (_) {},
      ),
      throwsA(isA<ClipProxyUnsupported>()),
    );
  });

  test('主地址失败时尝试备用地址', () async {
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    final hits = <String>[];
    upstream.listen((request) async {
      hits.add(request.uri.path);
      if (request.uri.path == '/bad.mp4') {
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
        return;
      }
      request.response.statusCode = HttpStatus.partialContent;
      request.response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes 0-0/1024',
      );
      request.response.contentLength = 1;
      request.response.add([1]);
      await request.response.close();
    });

    final proxy = const IoClipRangeProxy();
    final session = await proxy.open(
      source: ClipSource(
        url: 'http://127.0.0.1:${upstream.port}/bad.mp4',
        backupUrls: ['http://127.0.0.1:${upstream.port}/good.mp4'],
        fileName: 'video.mp4',
      ),
      cancel: CancelToken(),
      onBytes: (_) {},
    );
    expect(session.totalBytes, 1024);
    expect(hits, ['/bad.mp4', '/good.mp4']);
    await session.close();
  });

  test('取消会中止等待中的上游探测', () async {
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    final pending = Completer<void>();
    upstream.listen((request) async {
      if (!pending.isCompleted) pending.complete();
      await Future<void>.delayed(const Duration(seconds: 5));
      try {
        await request.response.close();
      } catch (_) {}
    });

    final cancel = CancelToken();
    final future = const IoClipRangeProxy().open(
      source: ClipSource(
        url: 'http://127.0.0.1:${upstream.port}/slow.mp4',
        fileName: 'video.mp4',
      ),
      cancel: cancel,
      onBytes: (_) {},
    );
    await pending.future;
    cancel.cancel();
    await expectLater(
      future,
      throwsA(
        isA<CanceledException>().having(
          (error) => error.paused,
          'paused',
          isFalse,
        ),
      ),
    );
  });
}
