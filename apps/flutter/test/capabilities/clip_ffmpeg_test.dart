import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/clip/clip_types.dart';
import 'package:chengyu_app/capabilities/clip/range_proxy_io.dart';
import 'package:chengyu_app/core/media/cancel.dart';

void main() {
  test('本地代理配合真实 ffmpeg 只读取片段所需范围', () async {
    ProcessResult probe;
    try {
      probe = await Process.run('ffmpeg', ['-version']);
    } catch (_) {
      return;
    }
    if (probe.exitCode != 0) return;

    final temp = await Directory.systemTemp.createTemp('chengyu-clip-');
    addTearDown(() async {
      try {
        await temp.delete(recursive: true);
      } catch (_) {}
    });
    final source = File('${temp.path}/source.mp4');
    final generated = await Process.run('ffmpeg', [
      '-y',
      '-f',
      'lavfi',
      '-i',
      'testsrc=size=640x360:rate=24',
      '-f',
      'lavfi',
      '-i',
      'sine=frequency=440:sample_rate=44100',
      '-t',
      '60',
      '-c:v',
      'mpeg4',
      '-b:v',
      '1800k',
      '-c:a',
      'aac',
      '-b:a',
      '64k',
      '-movflags',
      '+faststart',
      source.path,
    ]);
    expect(generated.exitCode, 0, reason: '${generated.stderr}');
    final payload = await source.readAsBytes();
    expect(payload.length, greaterThan(2 * 1024 * 1024));

    final ranges = <String>[];
    var served = 0;
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    upstream.listen((request) async {
      try {
        final header = request.headers.value(HttpHeaders.rangeHeader);
        ranges.add(header ?? '');
        final match = RegExp(r'^bytes=(\d+)-(\d+)$').firstMatch(header ?? '');
        if (match == null) {
          request.response.statusCode = HttpStatus.ok;
          request.response.add(payload);
          served += payload.length;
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
          served += end - start + 1;
        }
        await request.response.close();
      } catch (_) {
        // 本地代理取消或关闭连接时上游写入可能被打断，测试忽略
      }
    });

    final proxy = const IoClipRangeProxy(blockSize: 64 * 1024);
    final session = await proxy.open(
      source: ClipSource(
        url: 'http://127.0.0.1:${upstream.port}/source.mp4',
        fileName: 'source.mp4',
      ),
      cancel: CancelToken(),
      onBytes: (_) {},
    );
    addTearDown(() => session.close().catchError((_) {}));
    final output = File('${temp.path}/clip.mp4');
    final trimmed = await Process.run('ffmpeg', [
      '-y',
      '-loglevel',
      'verbose',
      '-recv_buffer_size',
      '65536',
      '-ss',
      '45.000',
      '-i',
      session.url.toString(),
      '-t',
      '1.500',
      '-map',
      '0:v:0?',
      '-map',
      '0:a:0?',
      '-sn',
      '-dn',
      '-c',
      'copy',
      '-avoid_negative_ts',
      'make_zero',
      '-movflags',
      '+faststart',
      output.path,
    ]);
    await session.close();

    expect(trimmed.exitCode, 0, reason: '${trimmed.stderr}');
    expect(await output.exists(), isTrue);
    expect(await output.length(), greaterThan(0));
    expect(served, lessThan(payload.length ~/ 2), reason: '不能下载完整文件');
    expect(ranges.length, greaterThan(1));
    expect(ranges.every((range) => range.startsWith('bytes=')), isTrue);
    expect(
      ranges.any((range) {
        final match = RegExp(r'^bytes=(\d+)-').firstMatch(range);
        return match != null && int.parse(match.group(1)!) > 1500 * 1024;
      }),
      isTrue,
      reason: '应当直接跳到片段附近的字节范围，而不是从头顺序读取',
    );
  }, timeout: const Timeout(Duration(minutes: 2)));
}
