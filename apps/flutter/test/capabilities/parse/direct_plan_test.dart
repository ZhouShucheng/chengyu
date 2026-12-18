import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/parse/direct_plan.dart';
import 'package:chengyu_app/capabilities/parse/parse_types.dart';
import 'package:chengyu_app/core/media/cancel.dart';
import 'package:chengyu_app/core/media/failure.dart';
import 'package:chengyu_app/core/media/plan.dart';

void main() {
  test('把 /api/direct 结果映射为 MediaPlan', () {
    final plan = mediaPlanFromDirectResult({
      'platform': 'douyin',
      'kind': 'video',
      'title': '示例视频',
      'desc': '作品描述',
      'author': '示例作者',
      'cover': 'https://p3.douyinpic.com/cover.jpg',
      'durationMs': 12000,
      'publishedAt': 1796242781624,
      'qualityFallback': true,
      'archiveBase': '抖音_示例作者_示例视频',
      'notices': ['匿名最高 720P'],
      'items': [
        {
          'index': 0,
          'kind': 'video',
          'label': '1080p',
          'fileName': 'example.mp4',
          'size': 3500,
          'url': 'https://aweme.snssdk.com/aweme/v1/play/?video_id=1',
          'fetchUrl': 'https://v9.douyinvod.com/example.mp4',
        },
        {
          'index': 1,
          'kind': 'image',
          'label': '1080×1440',
          'fileName': 'image.jpg',
          'url': 'https://p3.douyinpic.com/image.jpg',
        },
        {
          'index': 2,
          'kind': 'audio',
          'label': '音频（AAC_抽轨）',
          'fileName': 'audio.m4a',
          'reason': 'AUDIO_REQUIRES_FFMPEG',
        },
      ],
    });

    expect(plan.platform, 'douyin');
    expect(plan.kind, MediaPlanKind.video);
    expect(plan.format, MediaPlanFormat.progressive);
    expect(plan.title, '示例视频');
    expect(plan.desc, '作品描述');
    expect(plan.author, '示例作者');
    expect(plan.cover, 'https://p3.douyinpic.com/cover.jpg');
    expect(plan.durationMs, 12000);
    expect(plan.publishedAt, 1796242781624);
    expect(plan.qualityFallback, isTrue);
    expect(plan.archiveBase, '抖音_示例作者_示例视频');
    expect(plan.notices, ['匿名最高 720P']);
    expect(plan.requiresMerge, isFalse);
    expect(plan.authRequired, isFalse);
    expect(plan.assets, hasLength(3));

    final video = plan.assets[0];
    expect(video.role, MediaAssetRole.video);
    expect(video.url, contains('aweme.snssdk.com'));
    expect(video.fetchUrl, contains('douyinvod.com'));
    expect(video.downloadUrl, video.fetchUrl);
    expect(video.size, 3500);
    expect(video.hasAudio, isTrue);

    final image = plan.assets[1];
    expect(image.role, MediaAssetRole.image);
    expect(image.url, 'https://p3.douyinpic.com/image.jpg');
    expect(image.fetchUrl, isNull);
    expect(image.downloadUrl, image.url);

    final audio = plan.assets[2];
    expect(audio.role, MediaAssetRole.audio);
    expect(audio.downloadUrl, isNull);
    expect(audio.unavailableReason, 'AUDIO_REQUIRES_FFMPEG');
  });

  test('DirectResult 全部字段映射到 MediaPlan', () {
    final plan = mediaPlanFromDirectResult({
      'platform': 'douyin',
      'kind': 'live',
      'title': '全字段样本',
      'desc': '描述',
      'author': '作者',
      'cover': 'https://example.com/cover.jpg',
      'durationMs': 3210,
      'publishedAt': 1700000000000,
      'live': {'detected': true, 'motionAvailable': true, 'provider': 'local'},
      'qualityFallback': true,
      'archiveBase': '抖音_作者_全字段样本',
      'notices': ['提示一', '提示二'],
      'items': [
        {
          'index': 0,
          'kind': 'video',
          'label': '1080p',
          'fileName': 'full.mp4',
          'size': 2048,
          'width': 1080,
          'height': 1920,
          'codec': 'avc',
          'bitrate': 2300000,
          'url': 'https://example.com/full.mp4',
          'fetchUrl': 'https://cdn.example.com/full.mp4',
          'reason': 'REFERER_REQUIRED',
        },
      ],
    });

    expect(plan.platform, 'douyin');
    expect(plan.kind, MediaPlanKind.live);
    expect(plan.format, MediaPlanFormat.live);
    expect(plan.title, '全字段样本');
    expect(plan.desc, '描述');
    expect(plan.author, '作者');
    expect(plan.cover, 'https://example.com/cover.jpg');
    expect(plan.durationMs, 3210);
    expect(plan.publishedAt, 1700000000000);
    expect(plan.live, {
      'detected': true,
      'motionAvailable': true,
      'provider': 'local',
    });
    expect(plan.qualityFallback, isTrue);
    expect(plan.archiveBase, '抖音_作者_全字段样本');
    expect(plan.notices, ['提示一', '提示二']);
    expect(plan.assets.single.index, 0);
    expect(plan.assets.single.role, MediaAssetRole.video);
    expect(plan.assets.single.label, '1080p');
    expect(plan.assets.single.fileName, 'full.mp4');
    expect(plan.assets.single.size, 2048);
    expect(plan.assets.single.width, 1080);
    expect(plan.assets.single.height, 1920);
    expect(plan.assets.single.codec, 'avc');
    expect(plan.assets.single.bitrate, 2300000);
    expect(plan.assets.single.url, 'https://example.com/full.mp4');
    expect(plan.assets.single.fetchUrl, 'https://cdn.example.com/full.mp4');
    expect(plan.assets.single.unavailableReason, 'REFERER_REQUIRED');
  });

  test('图文与实况保留对应格式和封面信息', () {
    final images = mediaPlanFromDirectResult({
      'platform': 'kuaishou',
      'kind': 'images',
      'title': '图文',
      'notices': <Object?>[],
      'items': [
        {
          'index': 0,
          'kind': 'image',
          'label': '图片',
          'fileName': 'a.jpg',
          'url': 'https://example.com/a.jpg',
        },
      ],
    });
    expect(images.kind, MediaPlanKind.images);
    expect(images.format, MediaPlanFormat.image);

    final live = mediaPlanFromDirectResult({
      'platform': 'douyin',
      'kind': 'live',
      'title': '实况',
      'live': {'detected': true, 'motionAvailable': false},
      'items': <Object?>[],
    });
    expect(live.kind, MediaPlanKind.live);
    expect(live.format, MediaPlanFormat.live);
    expect(live.live?['motionAvailable'], isFalse);
    expect(live.assets, isEmpty);
  });

  test('DirectApiParseEngine 发送参数并解析成功响应', () async {
    final transport = _FakeTransport((body) async {
      expect(body['text'], 'https://v.douyin.com/abc/');
      expect(body['maxHeight'], 720);
      expect(body['fileNameTemplate'], {'video': '{title}'});
      expect(body.containsKey('plan'), isFalse);
      return DirectApiResponse(
        status: 200,
        body: jsonEncode({
          'result': {
            'platform': 'bilibili',
            'kind': 'video',
            'title': '固定样本',
            'notices': ['匿名最高 720P'],
            'items': [
              {
                'index': 0,
                'kind': 'video',
                'label': '720P',
                'fileName': 'sample.mp4',
                'url': 'https://example.com/sample.mp4',
                'fetchUrl': 'https://example.com/sample.mp4',
              },
            ],
          },
        }),
      );
    });
    final engine = DirectApiParseEngine(transport: transport);
    final plan = await engine.resolve(
      ' https://v.douyin.com/abc/ ',
      options: const ParseOptions(
        maxHeight: 720,
        fileNameTemplate: {'video': '{title}'},
      ),
    );
    expect(plan.platform, 'bilibili');
    expect(plan.assets.single.downloadUrl, 'https://example.com/sample.mp4');
    await engine.close();
    expect(transport.closed, isTrue);
  });

  test('服务端错误体映射为 MediaFailure', () async {
    final engine = DirectApiParseEngine(
      transport: _FakeTransport(
        (_) async => DirectApiResponse(
          status: 401,
          body: jsonEncode({
            'error': {
              'code': 'UNAUTHORIZED',
              'message': '缺少或错误的 Token',
              'action': 'open-settings',
              'retryable': false,
              'hint': '请检查访问设置',
            },
          }),
        ),
      ),
    );
    await expectLater(
      engine.resolve('https://v.douyin.com/abc/'),
      throwsA(
        isA<MediaFailure>()
            .having((e) => e.code, 'code', 'UNAUTHORIZED')
            .having((e) => e.message, 'message', '缺少或错误的 Token')
            .having((e) => e.status, 'status', 401)
            .having((e) => e.action, 'action', FailureAction.openSettings)
            .having((e) => e.hint, 'hint', '请检查访问设置'),
      ),
    );
  });

  test('非法响应、网络错误、超时与取消都有统一错误码', () async {
    final malformed = DirectApiParseEngine(
      transport: _FakeTransport(
        (_) async => const DirectApiResponse(status: 200, body: '{"result":'),
      ),
    );
    await expectLater(
      malformed.resolve('x'),
      throwsA(
        isA<MediaFailure>().having((e) => e.code, 'code', 'BAD_RESPONSE'),
      ),
    );

    final network = DirectApiParseEngine(
      transport: _FakeTransport((_) async => throw StateError('offline')),
    );
    await expectLater(
      network.resolve('x'),
      throwsA(isA<MediaFailure>().having((e) => e.code, 'code', 'NETWORK')),
    );

    final slow = DirectApiParseEngine(
      transport: _FakeTransport((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        return const DirectApiResponse(status: 200, body: '{}');
      }),
    );
    await expectLater(
      slow.resolve(
        'x',
        options: const ParseOptions(timeout: Duration(milliseconds: 5)),
      ),
      throwsA(isA<MediaFailure>().having((e) => e.code, 'code', 'TIMEOUT')),
    );

    final cancel = CancelToken()..cancel();
    final cancelTransport = _FakeTransport((_) async {
      fail('取消后不应发出请求');
    });
    final canceled = DirectApiParseEngine(transport: cancelTransport);
    await expectLater(
      canceled.resolve('x', cancel: cancel),
      throwsA(isA<MediaFailure>().having((e) => e.code, 'code', 'CANCELED')),
    );
    expect(cancelTransport.requests, 0);
  });
}

class _FakeTransport implements DirectApiTransport {
  _FakeTransport(this.handler);

  final Future<DirectApiResponse> Function(Map<String, dynamic> body) handler;
  int requests = 0;
  bool closed = false;

  @override
  Future<DirectApiResponse> postDirect({
    required Map<String, dynamic> body,
    required Duration timeout,
    CancelToken? cancel,
  }) {
    requests += 1;
    return handler(body);
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}
