import 'dart:io';

import 'package:chengyu_app/capabilities/music_cache/music_cache_storage_io.dart';
import 'package:flutter_test/flutter_test.dart';

class _RealHttpOverrides extends HttpOverrides {}

Future<T> _withRealHttp<T>(Future<T> Function() body) =>
    HttpOverrides.runWithHttpOverrides(body, _RealHttpOverrides());

void main() {
  test('在线缓存下载：整段流被限速时改用有界分段续取并完整落盘', () async {
    // 模拟 googlevideo：不带长度上界的整段流极慢，带上界的分段请求立刻返回。
    const total = 3 * 1024 * 1024;
    final ranges = <String>[];
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    upstream.listen((request) async {
      final range = request.headers.value(HttpHeaders.rangeHeader) ?? '';
      ranges.add(range);
      final match = RegExp(r'^bytes=(\d+)-(\d+)$').firstMatch(range);
      if (match == null) {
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

    final dir = await Directory.systemTemp.createTemp('cw-cache-test');
    addTearDown(() => dir.delete(recursive: true));
    final target = File('${dir.path}/song.m4a');

    await _withRealHttp(() async {
      final storage = IoMusicCacheStorage();
      final started = DateTime.now();
      final result = await storage.downloadFile(
        url: 'http://127.0.0.1:${upstream.port}/song.m4a',
        headers: const {'X-Test': 'yes'},
        targetPath: target.path,
      );
      final elapsed = DateTime.now().difference(started);
      expect(result.ok, isTrue);
      expect(result.bytes, total);
      expect(result.contentType, 'audio/mp4');
      // 整段限速下 3MB 需要 75s，分段续取应在几秒内完成。
      expect(elapsed, lessThan(const Duration(seconds: 15)));
    });

    expect(await target.length(), total);
    expect(
      ranges.where((range) => !RegExp(r'^bytes=\d+-\d+$').hasMatch(range)),
      isEmpty,
    );
    expect(ranges.first, 'bytes=0-4194303');
  });
}
