import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/download/download_io.dart';
import 'package:chengyu_app/capabilities/download/download_types.dart';

void main() {
  late HttpServer server;
  late Uint8List payload;
  late List<String> ranges;
  late int backupHits;
  late Directory temp;

  setUp(() async {
    final random = Random(7);
    payload = Uint8List.fromList(
      List<int>.generate(512 * 1024, (_) => random.nextInt(256)),
    );
    ranges = [];
    backupHits = 0;
    temp = await Directory.systemTemp.createTemp('download-test-');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      if (request.uri.path == '/backup') backupHits += 1;
      final header = request.headers.value(HttpHeaders.rangeHeader);
      final response = request.response;
      if (header == null) {
        response.statusCode = HttpStatus.ok;
        response.headers.contentLength = payload.length;
        for (var offset = 0; offset < payload.length; offset += 8192) {
          response.add(
            payload.sublist(offset, min(offset + 8192, payload.length)),
          );
          await response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
      } else {
        ranges.add(header);
        final match = RegExp(r'bytes=(\d+)-(\d*)').firstMatch(header);
        final start = int.parse(match!.group(1)!);
        final endText = match.group(2)!;
        final end = endText.isEmpty ? payload.length - 1 : int.parse(endText);
        final slice = payload.sublist(start, min(end + 1, payload.length));
        response.statusCode = HttpStatus.partialContent;
        response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-${start + slice.length - 1}/${payload.length}',
        );
        response.headers.contentLength = slice.length;
        for (var offset = 0; offset < slice.length; offset += 8192) {
          response.add(slice.sublist(offset, min(offset + 8192, slice.length)));
          await response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
      }
      await response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await temp.delete(recursive: true);
  });

  test('分块下载字节一致', () async {
    final target = '${temp.path}/video.mp4';
    final progress = <int>[];
    final result = await const IoDownloader().download(
      DownloadRequest(
        url: 'http://127.0.0.1:${server.port}/video',
        targetPath: target,
        expectedSize: payload.length,
        connections: 4,
        chunkMinBytes: 64 * 1024,
      ),
      onProgress: (received, total) {
        expect(total, payload.length);
        progress.add(received);
      },
    );

    expect(result.bytes, payload.length);
    expect(await File(target).readAsBytes(), payload);
    expect(ranges.length, greaterThanOrEqualTo(4), reason: '应至少发起 4 个分块请求');
    expect(progress.last, payload.length);
    expect(
      Directory('$target.parts').existsSync(),
      isFalse,
      reason: '完成后应清理临时目录',
    );
  });

  test('已完成的块不会重复下载', () async {
    final target = '${temp.path}/resume.mp4';
    const parts = 4;
    final partSize = (payload.length / parts).ceil();
    final dir = Directory('$target.parts')..createSync(recursive: true);
    File('${dir.path}/meta.json')
        .writeAsStringSync('{"total":${payload.length},"parts":$parts}');
    File('${dir.path}/part-0.bin')
        .writeAsBytesSync(payload.sublist(0, partSize));

    await const IoDownloader().download(
      DownloadRequest(
        url: 'http://127.0.0.1:${server.port}/video',
        targetPath: target,
        expectedSize: payload.length,
        connections: 4,
        chunkMinBytes: 64 * 1024,
      ),
    );

    expect(await File(target).readAsBytes(), payload);
    final partRequests = ranges.where((value) => value != 'bytes=0-0');
    final firstChunk = partRequests.where(
      (value) => value.startsWith('bytes=0-'),
    );
    expect(firstChunk, isEmpty, reason: 'part 0 已完成，不应再请求');
  });

  test('分块暂停后从 .tmp 末尾继续', () async {
    final target = '${temp.path}/chunk-resume.mp4';
    const parts = 4;
    const offset = 40 * 1024;
    final partSize = (payload.length / parts).ceil();
    final dir = Directory('$target.parts')..createSync(recursive: true);
    File('${dir.path}/meta.json')
        .writeAsStringSync('{"total":${payload.length},"parts":$parts}');
    File('${dir.path}/part-0.bin.tmp')
        .writeAsBytesSync(payload.sublist(0, offset));

    await const IoDownloader().download(
      DownloadRequest(
        url: 'http://127.0.0.1:${server.port}/video',
        targetPath: target,
        expectedSize: payload.length,
        connections: 4,
        chunkMinBytes: 64 * 1024,
      ),
    );

    expect(await File(target).readAsBytes(), payload);
    final partRequests = ranges.where((value) => value != 'bytes=0-0');
    expect(
      partRequests.any((value) => value.startsWith('bytes=$offset-')),
      isTrue,
      reason: '应从 .tmp 已写入的偏移继续，而不是重下整个分块',
    );
    expect(
      partRequests.any((value) => value.startsWith('bytes=0-')),
      isFalse,
      reason: 'part 0 已写了一半，不应从 0 重下',
    );
    expect(partSize, greaterThan(offset));
  });

  test('单流暂停后从 .part 断点继续，不从头重下', () async {
    const offset = 128 * 1024;
    final target = '${temp.path}/single-resume.mp4';
    File('$target.part').writeAsBytesSync(payload.sublist(0, offset));
    final progress = <int>[];

    final result = await const IoDownloader().download(
      DownloadRequest(
        url: 'http://127.0.0.1:${server.port}/video',
        targetPath: target,
        connections: 1,
        chunkMinBytes: 4 * 1024 * 1024,
      ),
      onProgress: (received, total) => progress.add(received),
    );

    expect(result.bytes, payload.length);
    expect(await File(target).readAsBytes(), payload);
    expect(
      ranges,
      contains('bytes=$offset-'),
      reason: '应从 .part 已写字节继续请求 Range',
    );
    expect(progress.first, greaterThanOrEqualTo(offset));
    final downloads = ranges.where((value) => value != 'bytes=0-0');
    expect(downloads.any((value) => value.startsWith('bytes=0-')), isFalse);
    expect(downloads, contains('bytes=$offset-'));
  });

  test('主地址网络异常时回退备用地址', () async {
    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final deadPort = probe.port;
    await probe.close();
    final target = '${temp.path}/fallback.mp4';

    final result = await const IoDownloader().download(
      DownloadRequest(
        url: 'http://127.0.0.1:$deadPort/video',
        backupUrls: ['http://127.0.0.1:${server.port}/video'],
        targetPath: target,
        expectedSize: payload.length,
        connections: 1,
        chunkMinBytes: 64 * 1024,
      ),
    );

    expect(result.bytes, payload.length);
    expect(await File(target).readAsBytes(), payload);
  });

  test('分块下载暂停时不被当成失败，不切换备用地址且保留断点', () async {
    final target = '${temp.path}/pause-chunks.mp4';
    final cancel = CancelToken();
    var notifications = 0;

    await expectLater(
      const IoDownloader().download(
        DownloadRequest(
          url: 'http://127.0.0.1:${server.port}/video',
          backupUrls: ['http://127.0.0.1:${server.port}/backup'],
          targetPath: target,
          expectedSize: payload.length,
          connections: 2,
          chunkMinBytes: 64 * 1024,
        ),
        cancel: cancel,
        onProgress: (received, total) {
          notifications += 1;
          if (notifications >= 2) cancel.pause();
        },
      ),
      throwsA(
        isA<DownloadCanceled>().having(
          (error) => error.paused,
          'paused',
          isTrue,
        ),
      ),
    );

    expect(Directory('$target.parts').existsSync(), isTrue);
    expect(File('$target.parts/part-0.bin.tmp').existsSync(), isTrue);
    expect(backupHits, 0);

    // 恢复时沿用同一任务目标路径，从已写入分块继续并完成。
    final resumed = await const IoDownloader().download(
      DownloadRequest(
        url: 'http://127.0.0.1:${server.port}/video',
        backupUrls: ['http://127.0.0.1:${server.port}/backup'],
        targetPath: target,
        expectedSize: payload.length,
        connections: 2,
        chunkMinBytes: 64 * 1024,
      ),
    );
    expect(resumed.bytes, payload.length);
    expect(await File(target).readAsBytes(), payload);
    expect(backupHits, 0);
  });

  test('主地址卡住时不等待超时，错峰探测后立即从备用地址下载', () async {
    final hangServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    hangServer.listen((request) {
      // 收到请求后故意不返回响应头，模拟 TLS 握手 / 连接卡死。
    });
    final target = '${temp.path}/slow-primary.mp4';
    try {
      final watch = Stopwatch()..start();
      final result =
          await const IoDownloader(
            hedgeDelay: Duration(milliseconds: 100),
            connectionTimeout: Duration(seconds: 2),
            probeTimeout: Duration(seconds: 2),
          ).download(
            DownloadRequest(
              url: 'http://127.0.0.1:${hangServer.port}/hang',
              backupUrls: ['http://127.0.0.1:${server.port}/video'],
              targetPath: target,
              expectedSize: payload.length,
              connections: 1,
              chunkMinBytes: 64 * 1024,
            ),
          );

      expect(result.bytes, payload.length);
      expect(await File(target).readAsBytes(), payload);
      expect(
        watch.elapsedMilliseconds,
        lessThan(1500),
        reason: '主地址卡住时应在 hedgeDelay 后直接使用备用地址',
      );
    } finally {
      await hangServer.close(force: true);
    }
  });

  test('所有地址都网络异常时抛出 DownloadFailure', () async {
    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final deadPort = probe.port;
    await probe.close();
    final target = '${temp.path}/network-failed.mp4';

    await expectLater(
      const IoDownloader().download(
        DownloadRequest(
          url: 'http://127.0.0.1:$deadPort/video',
          targetPath: target,
          connections: 1,
        ),
      ),
      throwsA(isA<DownloadFailure>()),
    );
  });

  test('取消后保留断点', () async {
    final target = '${temp.path}/cancel.mp4';
    final cancel = CancelToken();
    var calls = 0;

    await expectLater(
      const IoDownloader().download(
        DownloadRequest(
          url: 'http://127.0.0.1:${server.port}/video',
          targetPath: target,
          connections: 1,
          chunkMinBytes: 64 * 1024,
        ),
        cancel: cancel,
        onProgress: (received, total) {
          calls += 1;
          if (calls == 2) cancel.cancel();
        },
      ),
      throwsA(isA<DownloadCanceled>()),
    );

    expect(File('$target.part').existsSync(), isTrue);
    expect(File(target).existsSync(), isFalse);
  });

  test('403 错误页不会被当成媒体文件保存', () async {
    final errorServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    errorServer.listen((request) async {
      try {
        request.response.statusCode = HttpStatus.forbidden;
        request.response.headers.contentType = ContentType.html;
        request.response.write('<html>forbidden</html>');
        await request.response.close();
      } catch (_) {
        // 客户端关闭连接
      }
    });
    final target = '${temp.path}/forbidden.mp4';
    try {
      await expectLater(
        const IoDownloader().download(
          DownloadRequest(
            url: 'http://127.0.0.1:${errorServer.port}/error',
            targetPath: target,
            connections: 1,
          ),
        ),
        throwsA(
          isA<DownloadFailure>().having(
            (error) => error.code,
            'code',
            'URL_EXPIRED',
          ),
        ),
      );
      expect(File(target).existsSync(), isFalse);
    } finally {
      await errorServer.close(force: true);
    }
  });

  test('平台预估大小与 CDN 实际大小不同时，以响应总大小为准完成下载', () async {
    final target = '${temp.path}/estimated.mp4';
    final result = await const IoDownloader().download(
      DownloadRequest(
        url: 'http://127.0.0.1:${server.port}/video',
        targetPath: target,
        expectedSize: payload.length + 1024 * 1024,
        connections: 1,
      ),
    );

    expect(result.bytes, payload.length);
    expect(await File(target).readAsBytes(), payload);
  });

  test('响应体卡住时按超时失败，不会一直等待', () async {
    final stallServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    stallServer.listen((request) async {
      try {
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentType = ContentType('video', 'mp4');
        request.response.contentLength = 100000;
        request.response.add(List<int>.filled(1024, 1));
        await request.response.flush();
      } catch (_) {
        // 客户端超时断开
      }
    });
    final target = '${temp.path}/stalled.mp4';
    try {
      final watch = Stopwatch()..start();
      await expectLater(
        const IoDownloader(
          chunkTimeout: Duration(milliseconds: 250),
          probeTimeout: Duration(seconds: 2),
        ).download(
          DownloadRequest(
            url: 'http://127.0.0.1:${stallServer.port}/stalled',
            targetPath: target,
            expectedSize: 100000,
            connections: 1,
          ),
        ),
        throwsA(isA<DownloadFailure>()),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
      expect(File(target).existsSync(), isFalse);
    } finally {
      await stallServer.close(force: true);
    }
  });
}
