import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/media/plan.dart';
import '../merge/merge.dart';
import 'parse_engine_io.dart';
import 'parse_types.dart';
import 'self_test_types.dart';
import 'src/models.dart';
import 'src/shared/filename.dart';
import 'src/shared/naming.dart';

/// 真机自检：先验证 Dart 解析引擎内部，再用固定样本跑完整解析链路（不访问外网）。
Future<ParseSelfTestResult> runParseSelfTest() async {
  final stages = <SelfTestStage>[await _engineProbe()];
  if (stages.last.ok) stages.add(await _chainProbe());
  stages.add(await _ffmpegProbe());
  return ParseSelfTestResult(stages);
}

Future<SelfTestStage> _ffmpegProbe() async {
  final merger = createMediaMerger();
  if (!merger.supported) {
    return const SelfTestStage(
      title: 'ffmpeg',
      ok: true,
      lines: ['当前平台不支持本地音视频处理'],
    );
  }
  try {
    final version = await merger.version();
    final ok = version.toLowerCase().contains('ffmpeg version');
    return SelfTestStage(
      title: 'ffmpeg',
      ok: ok,
      lines: [version],
      error: ok ? null : 'ffmpeg 版本输出不正确',
    );
  } catch (error) {
    return SelfTestStage(title: 'ffmpeg', ok: false, error: _trim('$error'));
  }
}

Future<SelfTestStage> _engineProbe() async {
  final started = DateTime.now();
  try {
    final resolved = ResolvedMedia(
      platform: 'bilibili',
      kind: 'video',
      title: '固定样本',
      author: '作者',
      publishedAt: 1700000000000,
      cover: 'https://i0.hdslb.com/sample.jpg',
      items: [
        MediaSource(
          index: 0,
          kind: MediaKind.video,
          label: '1920×1080',
          fileNameBase: 'base',
          source: 'https://example.com/video.mp4',
        ),
      ],
    );
    final now = DateTime(2026, 12, 15, 12, 0, 0);
    final named = nameMediaAssets(resolved, defaultFileNameTemplates, now: now);
    final firstName = named.names[0] ?? '';
    final coverName = nameCoverFileName(resolved, now: now);
    final uri = Uri.parse('https://www.bilibili.com/video/BV1test?p=2');
    final hash = md5.convert(utf8.encode('abc')).toString();
    final checks = <String, bool>{
      'URL 解析':
          uri.host == 'www.bilibili.com' && uri.queryParameters['p'] == '2',
      '命名结果': firstName.isNotEmpty,
      '封面命名': coverName?.endsWith('_封面.jpg') ?? false,
      'md5': hash == '900150983cd24fb0d6963f7d28e17f72',
    };
    final lines = <String>[
      'Dart 解析器（无 JS 运行时）',
      'URL：${uri.host} / p=${uri.queryParameters['p']}',
      '命名：${firstName.isEmpty ? '空' : firstName}',
      '封面：${coverName ?? '空'}',
      'md5：$hash',
      '耗时 ${DateTime.now().difference(started).inMilliseconds} ms',
    ];
    final failed = checks.entries
        .where((entry) => !entry.value)
        .map((entry) => entry.key)
        .toList();
    return SelfTestStage(
      title: 'Dart 解析器',
      ok: failed.isEmpty,
      lines: lines,
      error: failed.isEmpty ? null : '校验未通过：${failed.join('、')}',
    );
  } catch (error) {
    return SelfTestStage(title: 'Dart 解析器', ok: false, error: _trim('$error'));
  }
}

Future<SelfTestStage> _chainProbe() async {
  final transport = _FixtureTransport();
  final engine = DartParseEngine(
    transport: transport,
    state: MemoryParseStateStore(),
  );
  final started = DateTime.now();
  try {
    final plan = await engine.resolve(
      'https://www.bilibili.com/video/BV1test',
      options: const ParseOptions(plan: true),
    );
    final asset = plan.assets.isEmpty ? null : plan.assets.first;
    final referer = asset?.headers['referer'] ?? '';
    final ok =
        plan.platform == 'bilibili' &&
        plan.kind == MediaPlanKind.video &&
        plan.format == 'progressive' &&
        plan.assets.isNotEmpty &&
        (asset?.downloadUrl?.startsWith('https://') ?? false) &&
        (asset?.fileName.endsWith('.mp4') ?? false) &&
        referer.contains('bilibili.com');

    return SelfTestStage(
      title: '解析链路（固定样本）',
      ok: ok,
      lines: [
        '计划：${plan.platform} / ${plan.kind.name} / ${plan.assets.length} 个资源',
        '格式：${plan.format}，需要合流：${plan.requiresMerge}',
        '网络请求：${transport.requests} 次',
        '文件名：${asset?.fileName ?? '空'}',
        'Referer：${referer.isEmpty ? '无' : referer}',
        '耗时 ${DateTime.now().difference(started).inMilliseconds} ms',
      ],
      error: ok ? null : '解析链路校验未通过',
    );
  } catch (error) {
    return SelfTestStage(
      title: '解析链路（固定样本）',
      ok: false,
      error: _trim('$error'),
    );
  } finally {
    await engine.close();
  }
}

/// 固定样本；不访问真实平台。
class _FixtureTransport implements ParseTransport {
  int requests = 0;

  @override
  Future<ParseHttpResponse> send(ParseHttpRequest request) async {
    requests += 1;
    final uri = Uri.parse(request.url);
    if (uri.path.contains('/x/frontend/finger/spi')) {
      return _json(request.url, {
        'code': 0,
        'data': {'b_3': 'test-buvid3', 'b_4': 'test-buvid4'},
      });
    }
    if (uri.path.contains('/x/web-interface/view')) {
      return _json(request.url, {
        'code': 0,
        'data': {
          'bvid': 'BV1test',
          'aid': 1,
          'title': '固定样本',
          'pic': '',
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
      return _json(request.url, {
        'code': 0,
        'data': {
          'quality': 64,
          'durl': [
            {
              'url': 'https://upos-sz-mirrorcos.bilivideo.com/sample.m4s',
              'backup_url': <String>[],
            },
          ],
        },
      });
    }
    throw StateError('未覆盖的请求：${uri.host}${uri.path}');
  }

  @override
  Future<void> close() async {}

  ParseHttpResponse _json(String url, Map<String, dynamic> payload) =>
      ParseHttpResponse(
        status: 200,
        url: url,
        headers: const {'content-type': 'application/json; charset=utf-8'},
        body: jsonEncode(payload),
      );
}

String _trim(String value) {
  final text = value.replaceAll('\n', ' ');
  return text.length > 240 ? '${text.substring(0, 240)}…' : text;
}
