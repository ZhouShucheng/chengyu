import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:chengyu_app/capabilities/network/system_proxy.dart';
import 'package:chengyu_app/capabilities/playback/playback_types.dart';
import 'package:chengyu_app/capabilities/playback/remote_audio_proxy_io.dart';
import 'package:flutter_test/flutter_test.dart';

class _RealHttpOverrides extends HttpOverrides {}

class _RecordingResolver implements SystemProxyResolver {
  _RecordingResolver(this.rule);

  String rule;
  final List<Uri> resolved = [];

  @override
  Future<String> resolve(Uri uri) async {
    resolved.add(uri);
    return rule;
  }
}

Future<T> _withRealHttp<T>(Future<T> Function() body) =>
    HttpOverrides.runWithHttpOverrides(body, _RealHttpOverrides());

Future<List<int>> _readAll(Stream<List<int>> stream) async {
  final builder = <int>[];
  await for (final chunk in stream) {
    builder.addAll(chunk);
  }
  return builder;
}

void main() {
  test('本机回环网关：直链按系统代理转发 Range 流并保留请求头与响应头', () async {
    final proxyHits = <String>[];
    final seenHeaders = <String, String>{};
    final upstreamPayload = List<int>.generate(24, (index) => index + 10);
    final fakeSystemProxy = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    addTearDown(() => fakeSystemProxy.close(force: true));
    fakeSystemProxy.listen((request) async {
      proxyHits.add(request.uri.toString());
      for (final name in const [
        'user-agent',
        'x-test',
        'range',
        'accept-encoding',
      ]) {
        final value = request.headers.value(name);
        if (value != null) seenHeaders[name] = value;
      }
      request.response
        ..statusCode = HttpStatus.partialContent
        ..headers.set('content-type', 'audio/mp4')
        ..headers.set('content-range', 'bytes 4-13/${upstreamPayload.length}')
        ..headers.set('accept-ranges', 'bytes')
        ..headers.set('content-length', '10')
        ..add(upstreamPayload.sublist(4, 14));
      await request.response.close();
    });

    final resolver = _RecordingResolver(
      'PROXY 127.0.0.1:${fakeSystemProxy.port}',
    );
    await _withRealHttp(() async {
      final proxy = await RemoteAudioLoopbackProxy.start(
        source: const RemoteAudioSource(
          url: 'http://media.example.invalid/audio/song.m4a',
          headers: {'User-Agent': 'TestAudioPlayer/1.0', 'X-Test': 'yes'},
        ),
        proxyResolver: resolver,
      );
      try {
        expect(proxy.localUri.host, '127.0.0.1');
        expect(proxy.localUri.path, endsWith('/stream.m4a'));

        final client = HttpClient();
        try {
          final request = await client.getUrl(proxy.localUri);
          request.headers.set(HttpHeaders.rangeHeader, 'bytes=4-13');
          final response = await request.close();
          expect(response.statusCode, HttpStatus.partialContent);
          expect(response.headers.value('content-type'), 'audio/mp4');
          expect(
            response.headers.value('content-range'),
            'bytes 4-13/${upstreamPayload.length}',
          );
          expect(response.headers.value('accept-ranges'), 'bytes');
          final bytes = await _readAll(response);
          expect(bytes, upstreamPayload.sublist(4, 14));
        } finally {
          client.close(force: true);
        }
      } finally {
        await proxy.close();
      }
    });

    expect(resolver.resolved.map((uri) => uri.toString()).toList(), [
      'http://media.example.invalid/audio/song.m4a',
    ]);
    expect(proxyHits, ['http://media.example.invalid/audio/song.m4a']);
    expect(seenHeaders['user-agent'], 'TestAudioPlayer/1.0');
    expect(seenHeaders['x-test'], 'yes');
    expect(seenHeaders['range'], 'bytes=4-13');
    expect(seenHeaders['accept-encoding'], 'identity');
  });

  test('本机回环网关：整段流被限速时改用有界分段续取，拖动从新位置继续', () async {
    // 模拟 googlevideo 行为：不带长度上界的整段流极慢，带上界的分段请求立刻返回。
    const total = 3 * 1024 * 1024;
    final ranges = <String>[];
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    upstream.listen((request) async {
      final range = request.headers.value(HttpHeaders.rangeHeader) ?? '';
      ranges.add(range);
      final match = RegExp(r'^bytes=(\d+)-(\d+)$').firstMatch(range);
      if (match == null) {
        // 整段直通：每 100ms 只给 4KB。
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.set('content-type', 'audio/mp4')
          ..headers.set('content-length', '$total');
        for (var index = 0; index < 40; index += 1) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          request.response.add(List<int>.filled(4096, 7));
        }
        await request.response.close();
        return;
      }
      final from = int.parse(match.group(1)!);
      final requestedTo = int.parse(match.group(2)!);
      final to = requestedTo < total - 1 ? requestedTo : total - 1;
      final slice = List<int>.generate(
        to - from + 1,
        (index) => (from + index) % 251,
      );
      request.response
        ..statusCode = HttpStatus.partialContent
        ..headers.set('content-type', 'audio/mp4')
        ..headers.set('accept-ranges', 'bytes')
        ..headers.set('content-range', 'bytes $from-$to/$total')
        ..headers.set('content-length', '${slice.length}')
        ..add(slice);
      await request.response.close();
    });

    await _withRealHttp(() async {
      final start = DateTime.now();
      final proxy = await RemoteAudioLoopbackProxy.start(
        source: RemoteAudioSource(
          url: 'http://127.0.0.1:${upstream.port}/song.m4a',
        ),
        proxyResolver: _RecordingResolver(systemProxyDirect),
      );
      try {
        final client = HttpClient();
        try {
          final request = await client.getUrl(proxy.localUri);
          final response = await request.close();
          expect(response.statusCode, HttpStatus.ok);
          expect(response.headers.value('content-length'), '$total');
          final bytes = await _readAll(response);
          final elapsed = DateTime.now().difference(start);
          expect(bytes.length, total);
          // 整段限速下 3MB 需要 75s，分段续取应在几秒内完成。
          expect(elapsed, lessThan(const Duration(seconds: 15)));

          final seek = await client.getUrl(proxy.localUri);
          seek.headers.set(HttpHeaders.rangeHeader, 'bytes=1048576-');
          final seekResponse = await seek.close();
          expect(seekResponse.statusCode, HttpStatus.partialContent);
          expect(
            seekResponse.headers.value('content-range'),
            'bytes 1048576-${total - 1}/$total',
          );
          final tail = await _readAll(seekResponse);
          expect(tail.length, total - 1048576);
          expect(tail.first, (1048576) % 251);
        } finally {
          client.close(force: true);
        }
      } finally {
        await proxy.close();
      }
    });

    // 所有上游请求都必须带长度上界；首段刻意小一些便于起播。
    expect(ranges.first, 'bytes=0-524287');
    expect(
      ranges.where((range) => !RegExp(r'^bytes=\d+-\d+$').hasMatch(range)),
      isEmpty,
    );
  });

  test('本机回环网关：上游 403、空响应体与 HTML 错误页保留精确失败分类', () async {
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    upstream.listen((request) async {
      switch (request.uri.path) {
        case '/forbidden.mp3':
          request.response
            ..statusCode = HttpStatus.forbidden
            ..write('Forbidden');
        case '/empty.m4a':
          request.response
            ..statusCode = HttpStatus.ok
            ..headers.set('content-type', 'audio/mp4');
        case '/html.mp3':
          request.response
            ..statusCode = HttpStatus.ok
            ..headers.set('content-type', 'text/html')
            ..write('<html>blocked</html>');
        default:
          request.response.statusCode = HttpStatus.notFound;
      }
      await request.response.close();
    });

    await _withRealHttp(() async {
      Future<MediaPlaybackFailure?> fetchFailure(String path) async {
        final proxy = await RemoteAudioLoopbackProxy.start(
          source: RemoteAudioSource(
            url: 'http://127.0.0.1:${upstream.port}$path',
          ),
          proxyResolver: _RecordingResolver(systemProxyDirect),
        );
        try {
          final client = HttpClient();
          try {
            final request = await client.getUrl(proxy.localUri);
            final response = await request.close();
            await response.drain<void>();
          } finally {
            client.close(force: true);
          }
          return proxy.lastFailure;
        } finally {
          await proxy.close();
        }
      }

      final forbidden = await fetchFailure('/forbidden.mp3');
      expect(forbidden?.kind, MediaPlaybackFailureKind.http);
      expect(forbidden?.code, 'HTTP_403');

      final empty = await fetchFailure('/empty.m4a');
      expect(empty?.kind, MediaPlaybackFailureKind.http);
      expect(empty?.code, 'EMPTY_BODY');

      final html = await fetchFailure('/html.mp3');
      expect(html?.kind, MediaPlaybackFailureKind.format);
      expect(html?.code, 'UNSUPPORTED_CONTENT_TYPE');
    });
  });

  test('本机回环网关：HLS 主清单与媒体清单全部改写回环地址并可经 Range 拉取初始化与分片', () async {
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    final upstreamRequests = <String>[];
    final initBytes = List<int>.generate(12, (index) => index + 1);
    final segmentBytes = List<int>.generate(12, (index) => index + 51);
    upstream.listen((request) async {
      upstreamRequests.add('${request.method} ${request.uri.path}');
      final path = request.uri.path;
      if (path == '/hls/master.m3u8') {
        expect(request.headers.value('user-agent'), 'TestAudioPlayer/1.0');
        expect(request.headers.value('referer'), 'https://media.example/');
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.set('content-type', 'application/vnd.apple.mpegurl')
          ..write('''
#EXTM3U
#EXT-X-MEDIA:URI="audio/audio.m3u8",TYPE=AUDIO,GROUP-ID="a",DEFAULT=YES,AUTOSELECT=YES
#EXT-X-STREAM-INF:BANDWIDTH=128000,AUDIO="a"
video/video.m3u8
''');
      } else if (path == '/hls/audio/audio.m3u8') {
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.set('content-type', 'application/vnd.apple.mpegurl')
          ..write('''
#EXTM3U
#EXT-X-VERSION:7
#EXT-X-TARGETDURATION:10
#EXT-X-MAP:URI="init.mp4"
#EXTINF:10,
#EXT-X-BYTERANGE:12@0
seg.ts
#EXT-X-ENDLIST
''');
      } else if (path == '/hls/audio/init.mp4') {
        expect(request.headers.value('range'), 'bytes=0-11');
        request.response
          ..statusCode = HttpStatus.partialContent
          ..headers.set('content-type', 'video/mp4')
          ..headers.set('content-range', 'bytes 0-11/12')
          ..add(initBytes);
      } else if (path == '/hls/audio/seg.ts') {
        expect(request.headers.value('range'), 'bytes=0-11');
        request.response
          ..statusCode = HttpStatus.partialContent
          ..headers.set('content-type', 'video/mp2t')
          ..headers.set('content-range', 'bytes 0-11/12')
          ..add(segmentBytes);
      } else {
        request.response.statusCode = HttpStatus.notFound;
      }
      await request.response.close();
    });

    await _withRealHttp(() async {
      final proxy = await RemoteAudioLoopbackProxy.start(
        source: RemoteAudioSource(
          url: 'http://127.0.0.1:${upstream.port}/hls/master.m3u8',
          headers: const {
            'User-Agent': 'TestAudioPlayer/1.0',
            'Referer': 'https://media.example/',
          },
        ),
        proxyResolver: _RecordingResolver(systemProxyDirect),
      );
      try {
        expect(proxy.localUri.path, endsWith('/index.m3u8'));

        final client = HttpClient();
        try {
          final masterRequest = await client.getUrl(proxy.localUri);
          final masterResponse = await masterRequest.close();
          expect(masterResponse.statusCode, HttpStatus.ok);
          final masterBody = await utf8.decoder.bind(masterResponse).join();
          final mediaUriMatch = RegExp(r'#EXT-X-MEDIA:[^\n]*URI="([^"]+)"')
              .firstMatch(masterBody);
          expect(mediaUriMatch, isNotNull);
          final mediaUri = mediaUriMatch!.group(1)!;
          expect(
            mediaUri,
            startsWith('http://127.0.0.1:${proxy.localUri.port}/'),
          );
          expect(Uri.parse(mediaUri).queryParameters, contains('u'));

          final mediaRequest = await client.getUrl(Uri.parse(mediaUri));
          final mediaResponse = await mediaRequest.close();
          expect(mediaResponse.statusCode, HttpStatus.ok);
          final mediaBody = await utf8.decoder.bind(mediaResponse).join();
          final mapUriMatch = RegExp(r'#EXT-X-MAP:[^\n]*URI="([^"]+)"')
              .firstMatch(mediaBody);
          expect(mapUriMatch, isNotNull);
          final mapUri = mapUriMatch!.group(1)!;
          expect(
            mapUri,
            startsWith('http://127.0.0.1:${proxy.localUri.port}/'),
          );
          final segLine = mediaBody
              .split('\n')
              .map((line) => line.trim())
              .firstWhere((line) => line.isNotEmpty && !line.startsWith('#'));
          expect(
            segLine,
            startsWith('http://127.0.0.1:${proxy.localUri.port}/'),
          );

          final mapRequest = await client.getUrl(Uri.parse(mapUri));
          mapRequest.headers.set(HttpHeaders.rangeHeader, 'bytes=0-11');
          final mapResponse = await mapRequest.close();
          expect(mapResponse.statusCode, HttpStatus.partialContent);
          expect(await _readAll(mapResponse), initBytes);

          final segRequest = await client.getUrl(Uri.parse(segLine));
          segRequest.headers.set(HttpHeaders.rangeHeader, 'bytes=0-11');
          final segResponse = await segRequest.close();
          expect(segResponse.statusCode, HttpStatus.partialContent);
          expect(segResponse.headers.value('content-type'), 'video/mp2t');
          expect(await _readAll(segResponse), segmentBytes);
        } finally {
          client.close(force: true);
        }
        expect(proxy.lastFailure, isNull);
      } finally {
        await proxy.close();
      }
    });

    expect(upstreamRequests, [
      'GET /hls/master.m3u8',
      'GET /hls/audio/audio.m3u8',
      'GET /hls/audio/init.mp4',
      'GET /hls/audio/seg.ts',
    ]);
  });

  test('本机回环网关：拒绝受保护 HLS 清单并标记受保护内容', () async {
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    upstream.listen((request) async {
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.set('content-type', 'application/vnd.apple.mpegurl')
        ..write('''
#EXTM3U
#EXT-X-KEY:METHOD=SAMPLE-AES,URI="skd://fairplay"
#EXTINF:10,
seg.ts
''');
      await request.response.close();
    });

    await _withRealHttp(() async {
      final proxy = await RemoteAudioLoopbackProxy.start(
        source: RemoteAudioSource(
          url: 'http://127.0.0.1:${upstream.port}/protected.m3u8',
        ),
        proxyResolver: _RecordingResolver(systemProxyDirect),
      );
      try {
        final client = HttpClient();
        try {
          final request = await client.getUrl(proxy.localUri);
          final response = await request.close();
          await response.drain<void>();
          expect(response.statusCode, HttpStatus.forbidden);
        } finally {
          client.close(force: true);
        }
        expect(
          proxy.lastFailure?.kind,
          MediaPlaybackFailureKind.protectedContent,
        );
        expect(proxy.lastFailure?.code, 'DRM');
      } finally {
        await proxy.close();
      }
    });
  });

  test('本机回环网关：连接失败与读取超时映射为网络或超时错误', () async {
    final closed = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final closedPort = closed.port;
    await closed.close(force: true);

    final slow = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => slow.close(force: true));
    slow.listen((request) async {
      await Future<void>.delayed(const Duration(seconds: 2));
      try {
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.set('content-type', 'audio/mp4')
          ..add(const [1, 2, 3]);
        await request.response.close();
      } catch (_) {}
    });

    await _withRealHttp(() async {
      final networkProxy = await RemoteAudioLoopbackProxy.start(
        source: RemoteAudioSource(
          url: 'http://127.0.0.1:$closedPort/audio.mp3',
        ),
        proxyResolver: _RecordingResolver(systemProxyDirect),
        connectTimeout: const Duration(seconds: 2),
      );
      try {
        final client = HttpClient();
        try {
          final request = await client.getUrl(networkProxy.localUri);
          final response = await request.close();
          await response.drain<void>();
          expect(response.statusCode, HttpStatus.badGateway);
        } finally {
          client.close(force: true);
        }
        expect(
          networkProxy.lastFailure?.kind,
          MediaPlaybackFailureKind.network,
        );
      } finally {
        await networkProxy.close();
      }

      final timeoutProxy = await RemoteAudioLoopbackProxy.start(
        source: RemoteAudioSource(
          url: 'http://127.0.0.1:${slow.port}/slow.mp3',
        ),
        proxyResolver: _RecordingResolver(systemProxyDirect),
        connectTimeout: const Duration(milliseconds: 300),
        readTimeout: const Duration(milliseconds: 300),
      );
      try {
        final client = HttpClient();
        try {
          final request = await client.getUrl(timeoutProxy.localUri);
          final response = await request.close();
          await response.drain<void>();
          expect(response.statusCode, HttpStatus.gatewayTimeout);
        } finally {
          client.close(force: true);
        }
        expect(
          timeoutProxy.lastFailure?.kind,
          MediaPlaybackFailureKind.timeout,
        );
      } finally {
        await timeoutProxy.close();
      }
    });
  });
}
