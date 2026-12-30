import 'dart:io';

import 'package:chengyu_app/capabilities/merge/merge.dart';
import 'package:chengyu_app/capabilities/network/system_proxy.dart';
import 'package:chengyu_app/capabilities/video_remote/video_remote.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('下载并解密后复用本地缓存，同时支持备用地址回退', () async {
    final temp = await Directory.systemTemp.createTemp('video_remote_test_');
    addTearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });
    var primaryHits = 0;
    var backupHits = 0;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      if (request.uri.path == '/fail.mp4') {
        primaryHits++;
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
        return;
      }
      backupHits++;
      request.response.statusCode = HttpStatus.ok;
      request.response.add([1, 2, 3, 4, 5, 6]);
      await request.response.close();
    });

    final merger = _FakeMerger();
    final preparer = IoRemoteVideoPreparer(
      merger: merger,
      proxyResolver: _DirectProxyResolver(),
      directory: () async => temp,
      supported: true,
    );
    addTearDown(preparer.dispose);

    final base = 'http://127.0.0.1:${server.port}';
    final first = await preparer.prepare(
      RemoteVideoRequest(
        cacheKey: 'ep-1-720p',
        url: '$base/fail.mp4',
        backupUrl: '$base/ok.mp4',
        keyHex: '00112233445566778899aabbccddeeff',
      ),
    );
    expect(primaryHits, 1);
    expect(backupHits, 1);
    expect(merger.calls, 1);
    expect(await File(first.path).exists(), isTrue);

    final second = await preparer.prepare(
      RemoteVideoRequest(
        cacheKey: 'ep-1-720p',
        url: '$base/fail.mp4',
        backupUrl: '$base/ok.mp4',
        keyHex: '00112233445566778899aabbccddeeff',
      ),
    );
    expect(second.path, first.path);
    expect(backupHits, 1);
    expect(merger.calls, 1);
  });

  test('取消准备时会中断并清理临时分片文件', () async {
    final temp = await Directory.systemTemp.createTemp('video_remote_cancel_');
    addTearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });
    final preparer = IoRemoteVideoPreparer(
      merger: _FakeMerger(),
      proxyResolver: _DirectProxyResolver(),
      directory: () async => temp,
      supported: true,
    );
    addTearDown(preparer.dispose);

    final cancel = CancelToken()..cancel();
    await expectLater(
      () => preparer.prepare(
        RemoteVideoRequest(
          cacheKey: 'ep-cancel',
          url: 'http://127.0.0.1:1/never.mp4',
          cancel: cancel,
        ),
      ),
      throwsA(
        isA<RemoteVideoFailure>().having(
          (error) => error.code,
          'code',
          'CANCELLED',
        ),
      ),
    );
    expect(temp.listSync(), isEmpty);
  });
}

class _DirectProxyResolver implements SystemProxyResolver {
  @override
  Future<String> resolve(Uri uri) async => systemProxyDirect;
}

class _FakeMerger implements MediaMerger {
  int calls = 0;

  @override
  bool get supported => true;

  @override
  Future<void> decryptCenc({
    required String video,
    required String output,
    required String keyHex,
    String? audio,
  }) async {
    calls++;
    await File(output).writeAsBytes(await File(video).readAsBytes());
  }

  @override
  Future<void> extractAudio({
    required String video,
    required String output,
  }) async {}

  @override
  Future<void> merge({
    required String video,
    required String audio,
    required String output,
  }) async {}

  @override
  Future<void> trim({
    required String input,
    required String output,
    required int startMs,
    required int endMs,
  }) async {}

  @override
  Future<String> version() async => 'ffmpeg fake';
}
