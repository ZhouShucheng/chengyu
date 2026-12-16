import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:toolbox_app/capabilities/parse/parse_engine_io.dart';
import 'package:toolbox_app/capabilities/parse/parse_types.dart';
import 'package:toolbox_app/core/media/plan.dart';

import 'test_support.dart';

String _shareHtml(Object payload) =>
    '<html><script>window._ROUTER_DATA = ${jsonEncode(payload)};</script></html>';

String _initStateHtml(Object payload) =>
    '<html><script>window.INIT_STATE = ${jsonEncode(payload)};</script></html>';

void main() {
  test('抖音视频完整链路：ttwid、分享页、播放探测与计划映射', () async {
    final douyinRouterData = {
      'loaderData': {
        'video_(id)/page': {
          'videoInfoRes': {
            'item_list': [
              {
                'aweme_id': '7624728488368732900',
                'desc': '含 } 和 { 的文案 #测试',
                'create_time': 1782648326,
                'author': {'nickname': '作者甲'},
                'video': {
                  'play_addr': {'uri': 'v0300fg10000abc'},
                  'cover': {
                    'url_list': ['https://p3.douyinpic.com/cover.webp'],
                  },
                  'duration': 15000,
                  'width': 1080,
                  'height': 1920,
                },
              },
            ],
          },
        },
      },
    };
    final transport = FakeTransport((request) async {
      final uri = Uri.parse(request.url);
      if (request.method == 'POST' &&
          uri.host == 'ttwid.bytedance.com' &&
          uri.path.contains('/register')) {
        return jsonResponse(request.url, {
          'redirect_url': 'https://ttwid.bytedance.com/callback',
        });
      }
      if (uri.host == 'ttwid.bytedance.com' && uri.path == '/callback') {
        return ParseHttpResponse(
          status: 200,
          url: request.url,
          headers: const {},
          setCookie: const ['ttwid=test-ttwid; Path=/'],
          body: '',
        );
      }
      if (uri.host == 'm.douyin.com' && uri.path.startsWith('/share/video/')) {
        return textResponse(
          request.url,
          _shareHtml(douyinRouterData),
          headers: const {'content-type': 'text/html'},
        );
      }
      if (uri.host == 'aweme.snssdk.com' && uri.path == '/aweme/v1/play/') {
        return ParseHttpResponse(
          status: 302,
          url: request.url,
          headers: const {
            'location': 'https://v5-colda.douyinvod.com/video/tos/test.mp4',
          },
          body: '',
        );
      }
      if (uri.host.endsWith('.douyinvod.com')) {
        throw StateError('cdn blocked from datacenter');
      }
      throw StateError(
        'unexpected request: ${request.method} ${uri.host}${uri.path}',
      );
    });
    final engine = DartParseEngine(transport: transport);
    final plan = await engine.resolve(
      'https://www.douyin.com/video/7624728488368732900',
      options: const ParseOptions(
        maxHeight: 1080,
        fileNameTemplate: {'video': '{platform}_{title}'},
      ),
    );
    expect(plan.platform, 'douyin');
    expect(plan.kind, MediaPlanKind.video);
    expect(plan.format, 'progressive');
    expect(plan.assets.length, 2);
    final video = plan.assets.first;
    expect(video.role, MediaAssetRole.video);
    expect(video.label, '1080p');
    expect(video.url, 'https://v5-colda.douyinvod.com/video/tos/test.mp4');
    expect(video.fetchUrl, 'https://v5-colda.douyinvod.com/video/tos/test.mp4');
    expect(video.fileName, startsWith('抖音_'));
    expect(video.fileName, endsWith('.mp4'));
    expect(video.headers, isEmpty);
    expect(video.hasAudio, true);
    final audio = plan.assets.last;
    expect(audio.role, MediaAssetRole.audio);
    expect(audio.url, isNull);
    expect(audio.extractFromIndex, 0);
    expect(audio.fileName, endsWith('_音频.m4a'));
    expect(audio.unavailableReason, isNull);
    final twtidRequest = transport.requests.firstWhere(
      (item) => item.headers['cookie'] == 'ttwid=test-ttwid',
    );
    expect(twtidRequest.url, contains('/share/video/7624728488368732900'));
    await engine.close();
  });

  test('快手视频完整链路：分享页 INIT_STATE、直链探测与平台请求头', () async {
    final state = {
      'tusjoh.0sftu0{u0tibsf0x0xfc': {
        'result': 1,
        'photo': {
          'photoId': '3xq8t5ribufar4i',
          'photoType': 'VIDEO',
          'caption': '含 } 和 { 的文案 #测试',
          'userName': '作者甲',
          'duration': 9533,
          'width': 720,
          'height': 1280,
          'coverUrls': [
            {'url': 'https://p23.a.yximgs.com/upic/cover.jpg'},
          ],
          'manifest': {
            'adaptationSet': [
              {
                'representation': [
                  {
                    'width': 720,
                    'height': 1280,
                    'videoCodec': 'hevc',
                    'qualityType': '720p',
                    'fileSize': 100,
                    'url': 'https://v23-3.kwaicdn.com/hevc-720.mp4',
                  },
                  {
                    'width': 1080,
                    'height': 1920,
                    'videoCodec': 'avc',
                    'qualityType': '1080p',
                    'fileSize': 200,
                    'url': 'https://v23-3.kwaicdn.com/avc-1080.mp4',
                  },
                ],
              },
            ],
          },
        },
      },
    };
    final transport = FakeTransport((request) async {
      final uri = Uri.parse(request.url);
      if (uri.path.startsWith('/fw/photo/')) {
        return textResponse(
          request.url,
          _initStateHtml(state),
          headers: const {'content-type': 'text/html'},
        );
      }
      if (uri.host.endsWith('.kwaicdn.com')) {
        return ParseHttpResponse(
          status: 206,
          url: request.url,
          headers: const {
            'content-range': 'bytes 0-0/2048',
            'access-control-allow-origin': '*',
            'content-type': 'video/mp4',
          },
          body: '',
        );
      }
      throw StateError('unexpected request: ${uri.host}${uri.path}');
    });
    final engine = DartParseEngine(transport: transport);
    final plan = await engine.resolve(
      'https://www.kuaishou.com/short-video/3xq8t5ribufar4i',
      options: const ParseOptions(
        fileNameTemplate: {'video': '{platform}_{title}'},
      ),
    );
    expect(plan.platform, 'kuaishou');
    expect(plan.kind, MediaPlanKind.video);
    expect(plan.format, 'progressive');
    final video = plan.assets.first;
    expect(video.label, '1080p');
    expect(video.url, 'https://v23-3.kwaicdn.com/avc-1080.mp4');
    expect(video.size, 2048);
    expect(video.headers['referer'], 'https://www.kuaishou.com/');
    expect(video.headers['user-agent'], isNotEmpty);
    expect(video.fileName, startsWith('快手_'));
    expect(video.fileName, endsWith('.mp4'));
    expect(video.hasAudio, true);
    final audio = plan.assets.last;
    expect(audio.role, MediaAssetRole.audio);
    expect(audio.url, isNull);
    expect(audio.extractFromIndex, 0);
    expect(audio.fileName, endsWith('_音频.m4a'));
    final pageRequest = transport.requests.firstWhere(
      (item) => item.url.contains('/fw/photo/'),
    );
    expect(pageRequest.headers['accept'], '*/*');
    await engine.close();
  });

  test('B 站带 SESSDATA 走 DASH 合流，原样发送 Cookie 且不请求匿名指纹', () async {
    final transport = FakeTransport((request) async {
      final uri = Uri.parse(request.url);
      if (uri.path.contains('/x/frontend/finger/spi')) {
        throw StateError('带登录 Cookie 时不应请求匿名指纹');
      }
      if (uri.path.contains('/x/web-interface/view')) {
        expect(request.headers['cookie'], 'SESSDATA=abc; buvid3=user-b3');
        return jsonResponse(request.url, {
          'code': 0,
          'data': {
            'bvid': 'BV1dash',
            'aid': 1,
            'title': 'DASH 固定样本',
            'pic': 'https://i0.hdslb.com/cover.jpg',
            'duration': 60,
            'pubdate': 1700000000,
            'owner': {'name': '作者'},
            'pages': [
              {
                'cid': 456,
                'duration': 60,
                'dimension': {'width': 1920, 'height': 1080},
              },
            ],
          },
        });
      }
      if (uri.path.contains('/x/player/playurl')) {
        expect(uri.queryParameters['fnval'], '16');
        expect(uri.queryParameters['qn'], '116');
        return jsonResponse(request.url, {
          'code': 0,
          'data': {
            'timelength': 60000,
            'dash': {
              'video': [
                {
                  'id': 80,
                  'base_url': 'https://upos-sz.bilivideo.com/video-1080.m4s',
                  'backup_url': [
                    'https://upos-sz.bilivideo.com/video-1080-backup.m4s',
                  ],
                  'bandwidth': 1000,
                  'width': 1920,
                  'height': 1080,
                  'codecid': 7,
                },
                {
                  'id': 64,
                  'base_url': 'https://upos-sz.bilivideo.com/video-720.m4s',
                  'bandwidth': 800,
                  'width': 1280,
                  'height': 720,
                  'codecid': 12,
                },
              ],
              'audio': [
                {
                  'id': 30280,
                  'base_url': 'https://upos-sz.bilivideo.com/audio.m4s',
                  'bandwidth': 2000,
                  'codecid': 0,
                },
              ],
            },
          },
        });
      }
      throw StateError('unexpected request: ${request.url}');
    });
    final engine = DartParseEngine(
      transport: transport,
      host: const ParseHostConfig(
        credentials: {
          'bilibili': {
            'cookie': 'SESSDATA=abc; buvid3=user-b3',
            'updatedAt': 0,
            'source': 'file',
          },
        },
      ),
    );
    final plan = await engine.resolve(
      'https://www.bilibili.com/video/BV1dash',
      options: const ParseOptions(
        maxHeight: 1080,
        fileNameTemplate: {'video': '{platform}_{title}'},
      ),
    );
    expect(plan.format, 'dash');
    expect(plan.requiresMerge, true);
    final video = plan.assets.first;
    expect(video.label, '1920×1080');
    expect(video.width, 1920);
    expect(video.height, 1080);
    expect(video.url, 'https://upos-sz.bilivideo.com/video-1080.m4s');
    expect(video.backupUrls, [
      'https://upos-sz.bilivideo.com/video-1080-backup.m4s',
    ]);
    expect(video.headers['referer'], 'https://www.bilibili.com/');
    expect(video.hasAudio, false);
    expect(video.size, 7500);
    final audio = plan.assets.last;
    expect(audio.role, MediaAssetRole.audio);
    expect(audio.url, 'https://upos-sz.bilivideo.com/audio.m4s');
    expect(audio.extractFromIndex, isNull);
    expect(audio.size, 15000);
    expect(plan.assets.length, 2);
    await engine.close();
  });

  test('B 站首次 412 刷新 buvid 并重试一次', () async {
    var viewCalls = 0;
    final seenCookies = <String>[];
    final transport = FakeTransport((request) async {
      final uri = Uri.parse(request.url);
      if (uri.path.contains('/x/frontend/finger/spi')) {
        return jsonResponse(request.url, {
          'code': 0,
          'data': {'b_3': 'BUVID3-FROM-SPI', 'b_4': 'BUVID4'},
        });
      }
      if (uri.path.contains('/x/web-interface/view')) {
        viewCalls += 1;
        seenCookies.add(request.headers['cookie'] ?? '');
        if (viewCalls == 1) {
          return textResponse(request.url, 'blocked', status: 412);
        }
        return jsonResponse(request.url, {
          'code': 0,
          'data': {
            'bvid': 'BV1test',
            'aid': 1,
            'title': '测试',
            'pic': '',
            'duration': 60,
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
              },
            ],
          },
        });
      }
      throw StateError('unexpected request: ${request.url}');
    });
    final engine = DartParseEngine(transport: transport);
    final plan = await engine.resolve('https://www.bilibili.com/video/BV1test');
    expect(plan.platform, 'bilibili');
    expect(viewCalls, 2);
    expect(seenCookies[0], contains('buvid3=BUVID3-FROM-SPI'));
    expect(seenCookies[1], contains('buvid3=BUVID3-FROM-SPI'));
    await engine.close();
  });
}
