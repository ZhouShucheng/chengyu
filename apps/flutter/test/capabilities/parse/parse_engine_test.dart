import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/parse/parse_engine_io.dart';
import 'package:chengyu_app/capabilities/parse/parse_types.dart';
import 'package:chengyu_app/core/media/failure.dart';
import 'package:chengyu_app/core/media/plan.dart';

import 'test_support.dart';

ParseHttpResponse _fixture(ParseHttpRequest request) {
  final uri = Uri.parse(request.url);
  if (uri.path.contains('/x/frontend/finger/spi')) {
    return jsonResponse(request.url, {
      'code': 0,
      'data': {'b_3': 'test-buvid3', 'b_4': 'test-buvid4'},
    });
  }
  if (uri.path.contains('/x/web-interface/view')) {
    return jsonResponse(request.url, {
      'code': 0,
      'data': {
        'bvid': 'BV1test',
        'aid': 1,
        'title': '固定样本',
        'pic': 'https://i0.hdslb.com/bfs/archive/cover.jpg',
        'duration': 60,
        'pubdate': 1700000000,
        'owner': {'name': '作者'},
        'pages': [
          {
            'cid': 123,
            'duration': 60,
            'dimension': {'width': 1920, 'height': 1080},
          },
        ],
      },
    });
  }
  if (uri.path.contains('/x/player/playurl')) {
    return jsonResponse(request.url, {
      'code': 0,
      'data': {
        'quality': 64,
        'durl': [
          {
            'url': 'https://upos-sz-mirrorcos.bilivideo.com/sample.m4s',
            'backup_url': <String>[],
            'size': 9194902,
          },
        ],
      },
    });
  }
  throw StateError('unexpected request: ${uri.host}${uri.path}');
}

void main() {
  test('固定样本解析链路输出 MediaPlan、封面名与抽轨音频', () async {
    final transport = FakeTransport((request) async => _fixture(request));
    final state = MemoryParseStateStore();
    final engine = DartParseEngine(transport: transport, state: state);
    final plan = await engine.resolve(
      'https://www.bilibili.com/video/BV1test',
      options: const ParseOptions(
        fileNameTemplate: {'video': '{platform}_{title}'},
      ),
    );
    expect(plan.platform, 'bilibili');
    expect(plan.kind, MediaPlanKind.video);
    expect(plan.format, 'progressive');
    expect(plan.requiresMerge, false);
    expect(plan.assets.length, 2);
    expect(plan.assets.first.role, MediaAssetRole.video);
    expect(plan.assets.first.url, startsWith('https://'));
    expect(plan.assets.first.fileName, 'B站_固定样本.mp4');
    expect(plan.assets.first.size, 9194902);
    expect(plan.coverFileName, 'B站_作者_固定样本_20231114_封面.jpg');
    expect(plan.assets.first.headers['referer'], contains('bilibili.com'));
    final audio = plan.assets.last;
    expect(audio.role, MediaAssetRole.audio);
    expect(audio.url, isNull);
    expect(audio.extractFromIndex, 0);
    expect(state.snapshot()['buvid'], isA<Map>());
    await engine.close();
  });

  test('非法模板返回 INVALID_TEMPLATE 错误', () async {
    final engine = DartParseEngine(
      transport: FakeTransport((request) async => _fixture(request)),
    );
    await expectLater(
      engine.resolve(
        'https://www.bilibili.com/video/BV1test',
        options: const ParseOptions(fileNameTemplate: {'video': '{nope}'}),
      ),
      throwsA(
        isA<MediaFailure>().having((e) => e.code, 'code', 'INVALID_TEMPLATE'),
      ),
    );
  });

  test('不支持的链接返回 UNSUPPORTED_PLATFORM', () async {
    final engine = DartParseEngine(
      transport: FakeTransport((request) async => _fixture(request)),
    );
    await expectLater(
      engine.resolve('https://example.com/video/123'),
      throwsA(
        isA<MediaFailure>().having(
          (e) => e.code,
          'code',
          'UNSUPPORTED_PLATFORM',
        ),
      ),
    );
  });
}
