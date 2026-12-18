import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/parse/parse_engine_io.dart';
import 'package:chengyu_app/capabilities/parse/parse_types.dart';
import 'package:chengyu_app/core/media/plan.dart';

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
    expect(plan.assets.length, 4);
    final videos = plan.assets
        .where((asset) => asset.role == MediaAssetRole.video)
        .toList();
    expect(videos.map((asset) => asset.label), ['1080p', '720p', '540p']);
    final video = videos.first;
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
    expect(audio.index, 3);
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
        expect(uri.queryParameters['qn'], '120');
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
    final videos = plan.assets
        .where((asset) => asset.role == MediaAssetRole.video)
        .toList();
    expect(videos, hasLength(2));
    final video = videos.first;
    expect(video.label, '1920×1080');
    expect(video.width, 1920);
    expect(video.height, 1080);
    expect(video.codec, 'avc');
    expect(video.bitrate, 1000);
    expect(video.url, 'https://upos-sz.bilivideo.com/video-1080.m4s');
    expect(video.backupUrls, [
      'https://upos-sz.bilivideo.com/video-1080-backup.m4s',
    ]);
    expect(video.headers['referer'], 'https://www.bilibili.com/');
    expect(video.hasAudio, false);
    expect(video.size, 7500);
    final second = videos[1];
    expect(second.label, '1280×720');
    expect(second.codec, 'hevc');
    expect(second.bitrate, 800);
    expect(second.url, 'https://upos-sz.bilivideo.com/video-720.m4s');
    expect(second.size, 6000);
    final audio = plan.assets.last;
    expect(audio.role, MediaAssetRole.audio);
    expect(audio.index, 2);
    expect(audio.url, 'https://upos-sz.bilivideo.com/audio.m4s');
    expect(audio.extractFromIndex, isNull);
    expect(audio.size, 15000);
    expect(audio.codec, 'aac');
    expect(audio.bitrate, 2000);
    expect(plan.assets.length, 3);
    await engine.close();
  });

  test('B 站 DASH 列出全部视频档位与音频流（AAC / E-AC-3 / FLAC）', () async {
    final transport = FakeTransport((request) async {
      final uri = Uri.parse(request.url);
      if (uri.path.contains('/x/web-interface/view')) {
        return jsonResponse(request.url, {
          'code': 0,
          'data': {
            'bvid': 'BV1dashmulti',
            'aid': 1,
            'title': '多音轨视频',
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
        expect(uri.queryParameters['qn'], '120');
        return jsonResponse(request.url, {
          'code': 0,
          'data': {
            'timelength': 60000,
            'dash': {
              'video': [
                {
                  'id': 80,
                  'base_url': 'https://upos-sz.bilivideo.com/v1080.m4s',
                  'backup_url': <String>[],
                  'bandwidth': 4000000,
                  'width': 1920,
                  'height': 1080,
                  'codecid': 7,
                },
                {
                  'id': 80,
                  'base_url': 'https://upos-sz.bilivideo.com/v1080-hevc.m4s',
                  'backup_url': <String>[],
                  'bandwidth': 3000000,
                  'width': 1920,
                  'height': 1080,
                  'codecid': 12,
                },
              ],
              'audio': [
                {
                  'id': 30280,
                  'base_url': 'https://upos-sz.bilivideo.com/a192.m4s',
                  'backup_url': <String>[],
                  'bandwidth': 192000,
                  'codecs': 'mp4a.40.2',
                  'mimeType': 'audio/mp4',
                },
                {
                  'id': 30216,
                  'base_url': 'https://upos-sz.bilivideo.com/a64.m4s',
                  'backup_url': <String>[],
                  'bandwidth': 64000,
                  'codecs': 'mp4a.40.2',
                  'mimeType': 'audio/mp4',
                },
              ],
              'dolby': {
                'audio': [
                  {
                    'id': 30250,
                    'base_url': 'https://upos-sz.bilivideo.com/a-eac3.m4s',
                    'backup_url': <String>[],
                    'bandwidth': 448000,
                    'codecs': 'ec-3',
                    'mimeType': 'audio/mp4',
                  },
                ],
              },
              'flac': {
                'audio': [
                  {
                    'id': 30251,
                    'base_url': 'https://upos-sz.bilivideo.com/a-flac.m4s',
                    'backup_url': <String>[],
                    'bandwidth': 1500000,
                    'codecs': 'fLaC',
                    'mimeType': 'audio/mp4',
                  },
                ],
              },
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
            'cookie': 'SESSDATA=abc',
            'updatedAt': 0,
            'source': 'file',
          },
        },
      ),
    );
    final plan = await engine.resolve(
      'https://www.bilibili.com/video/BV1dashmulti',
    );
    final videos = plan.assets
        .where((asset) => asset.role == MediaAssetRole.video)
        .toList();
    final audios = plan.assets
        .where((asset) => asset.role == MediaAssetRole.audio)
        .toList();
    expect(videos, hasLength(2));
    expect(videos.map((asset) => asset.codec).toList(), ['avc', 'hevc']);
    expect(audios, hasLength(4));
    expect(audios.map((asset) => (asset.codec, asset.bitrate)).toList(), [
      ('flac', 1500000),
      ('eac3', 448000),
      ('aac', 192000),
      ('aac', 64000),
    ]);
    expect(audios.every((asset) => asset.extractFromIndex == null), isTrue);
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

  test('百度视频完整链路：短链展开、分享页 jsonData 与直链探测', () async {
    final transport = FakeTransport((request) async {
      final uri = Uri.parse(request.url);
      if (uri.host == 'mr.baidu.com' && uri.path == '/r/27QXKgCdnMc') {
        expect(request.redirect, ParseRedirect.manual);
        return ParseHttpResponse(
          status: 302,
          url: request.url,
          headers: const {
            'location': 'https://mbd.baidu.com/newspage/data/videoshare?nid=sv_7559061383644706199&rawFrom=feed_video_landing',
          },
          body: '',
        );
      }
      if (uri.host == 'mbd.baidu.com' &&
          uri.path == '/newspage/data/videoshare') {
        expect(request.headers['accept'], contains('text/html'));
        return textResponse(
          request.url,
          _baiduPageHtml(_baiduVideoPayload),
          headers: const {'content-type': 'text/html; charset=utf-8'},
        );
      }
      if (uri.host == 'vd2.bdstatic.com') {
        expect(request.headers['range'], 'bytes=0-0');
        return ParseHttpResponse(
          status: 206,
          url: request.url,
          headers: const {
            'content-range': 'bytes 0-0/920020',
            'access-control-allow-origin': '*',
            'content-type': 'video/mp4',
          },
          body: '',
        );
      }
      throw StateError('unexpected request: ${request.method} ${request.url}');
    });
    final engine = DartParseEngine(transport: transport);
    final plan = await engine.resolve(
      '【穿紧身牛仔裤的小姐姐，拍照时显得格外利落好看】https://mr.baidu.com/r/27QXKgCdnMc?f=cp&u=1ffc77545fc5ea51 ￥1.vcd://¥^ZaQ3IDtpO3^% 复制此条消息，打开「百度APP」后直接查看',
      options: const ParseOptions(
        maxHeight: 1080,
        fileNameTemplate: {'video': '{platform}_{title}'},
      ),
    );
    expect(plan.platform, 'baidu');
    expect(plan.kind, MediaPlanKind.video);
    expect(plan.format, 'progressive');
    expect(plan.requiresMerge, false);
    expect(plan.assets.length, 3);
    final video = plan.assets.first;
    expect(video.role, MediaAssetRole.video);
    expect(video.label, '1080×1920');
    expect(video.width, 1080);
    expect(video.height, 1920);
    expect(
      video.url,
      'https://vd2.bdstatic.com/mda-smc61094zrmcdzby/1080p/h264_cae/1797135323140910251/mda-smc61094zrmcdzby.mp4?v_from_s=bdapp-resbox-hnb',
    );
    expect(video.fetchUrl, video.url);
    expect(video.size, 920020);
    expect(video.headers, isEmpty);
    expect(video.hasAudio, true);
    expect(video.fileName, startsWith('百度_穿紧身牛仔裤的小姐姐'));
    expect(video.fileName, endsWith('.mp4'));
    final second = plan.assets[1];
    expect(second.role, MediaAssetRole.video);
    expect(second.label, '540×960');
    final audio = plan.assets.last;
    expect(audio.role, MediaAssetRole.audio);
    expect(audio.index, 2);
    expect(audio.url, isNull);
    expect(audio.extractFromIndex, 0);
    expect(audio.unavailableReason, isNull);
    expect(audio.fileName, endsWith('_音频.m4a'));
    await engine.close();
  });

  test('百度动态图文完整链路：短链展开、无水印原图与备份 CORS 地址', () async {
    final transport = FakeTransport((request) async {
      final uri = Uri.parse(request.url);
      if (uri.host == 'mr.baidu.com' && uri.path == '/r/27QXR9NnKlW') {
        return ParseHttpResponse(
          status: 302,
          url: request.url,
          headers: const {
            'location': 'https://mbd.baidu.com/newspage/data/dtlandingshare?sourceFrom=dt_landing&nid=dt_5103763347339224743',
          },
          body: '',
        );
      }
      if (uri.host == 'mbd.baidu.com' &&
          uri.path == '/newspage/data/dtlandingshare') {
        return textResponse(
          request.url,
          _baiduPageHtml(_baiduDtPayload),
          headers: const {'content-type': 'text/html; charset=utf-8'},
        );
      }
      if (uri.host == 'pic.rmb.bdstatic.com') {
        return ParseHttpResponse(
          status: 206,
          url: request.url,
          headers: const {
            'content-range': 'bytes 0-0/194994',
            'content-type': 'image/jpeg',
          },
          body: '',
        );
      }
      throw StateError('unexpected request: ${request.method} ${request.url}');
    });
    final engine = DartParseEngine(transport: transport);
    final plan = await engine.resolve(
      '【邳州一中校服美女火了！】https://mr.baidu.com/r/27QXR9NnKlW?f=cp&u=5f77a06dfda8f024 复制此条消息',
      options: const ParseOptions(
        fileNameTemplate: {'images': '{platform}_{title}_{index}'},
      ),
    );
    expect(plan.platform, 'baidu');
    expect(plan.kind, MediaPlanKind.images);
    expect(plan.format, 'image');
    expect(plan.assets, hasLength(1));
    final image = plan.assets.single;
    expect(image.role, MediaAssetRole.image);
    expect(image.label, '1080×1360');
    expect(image.width, 1080);
    expect(image.height, 1360);
    expect(image.url, 'https://pic.rmb.bdstatic.com/bjh/a.jpeg');
    expect(image.fetchUrl, isNull);
    expect(image.backupUrls, [
      'https://pics0.baidu.com/feed/a.jpeg@f_auto,h_1360,s_0,w_1080?token=abc',
    ]);
    expect(image.size, 194994);
    expect(image.headers, isEmpty);
    expect(image.fileName, startsWith('百度_邳州一中'));
    expect(image.fileName, endsWith('_1.jpg'));
    expect(plan.cover, image.url);
    await engine.close();
  });

  test('微博视频完整链路：组件接口、直链探测与 Referer 请求头', () async {
    final transport = FakeTransport((request) async {
      final uri = Uri.parse(request.url);
      if (uri.host == 'video.weibo.com' && uri.path == '/show') {
        expect(request.redirect, ParseRedirect.follow);
        return ParseHttpResponse(
          status: 302,
          url: request.url,
          headers: const {
            'location': 'https://h5.video.weibo.com/show/1034:5373110698836036',
          },
          body: '',
        );
      }
      if (uri.host == 'h5.video.weibo.com' && uri.path == '/api/component') {
        expect(request.method, 'POST');
        expect(uri.queryParameters['page'], '/show/1034:5373110698836036');
        expect(request.headers['PAGE-REFERER'], '/show/1034:5373110698836036');
        expect(
          request.headers['referer'],
          'https://h5.video.weibo.com/show/1034:5373110698836036',
        );
        expect(request.headers['content-type'], isNotEmpty);
        expect(request.body, contains('Component_Play_Playinfo'));
        return jsonResponse(request.url, {
          'code': '100000',
          'msg': 'succ',
          'data': {'Component_Play_Playinfo': _weiboComponentPayload},
        });
      }
      if (uri.host == 'f.video.weibocdn.com') {
        expect(request.headers['referer'], 'https://weibo.com/');
        expect(request.headers['user-agent'], isNotEmpty);
        expect(request.headers['range'], 'bytes=0-0');
        return ParseHttpResponse(
          status: 206,
          url: request.url,
          headers: const {
            'content-range': 'bytes 0-0/1859803',
            'content-type': 'video/mp4',
            'access-control-allow-origin': 'https://weibo.com',
          },
          body: '',
        );
      }
      throw StateError('unexpected request: ${request.method} ${request.url}');
    });
    final engine = DartParseEngine(transport: transport);
    final plan = await engine.resolve(
      '【视频】https://video.weibo.com/show?fid=1034:5373110698836036 分享视频 复制此链接，打开微博查看',
      options: const ParseOptions(
        maxHeight: 1080,
        fileNameTemplate: {'video': '{platform}_{title}'},
      ),
    );
    expect(plan.platform, 'weibo');
    expect(plan.kind, MediaPlanKind.video);
    expect(plan.format, 'progressive');
    expect(plan.requiresMerge, false);
    expect(plan.assets.length, 3);
    final video = plan.assets.first;
    expect(video.role, MediaAssetRole.video);
    expect(video.label, '720×1280');
    expect(video.width, 720);
    expect(video.height, 1280);
    expect(video.url, startsWith('https://f.video.weibocdn.com/u0/hd.mp4?'));
    expect(video.fetchUrl, isNull);
    expect(video.size, 1859803);
    expect(video.headers['referer'], 'https://weibo.com/');
    expect(video.headers['user-agent'], isNotEmpty);
    expect(video.hasAudio, true);
    expect(video.fileName, startsWith('微博_烧妹嫣嫣的微博视频'));
    expect(video.fileName, endsWith('.mp4'));
    final second = plan.assets[1];
    expect(second.label, '540×960');
    expect(second.url, startsWith('https://f.video.weibocdn.com/u0/sd.mp4?'));
    final audio = plan.assets.last;
    expect(audio.role, MediaAssetRole.audio);
    expect(audio.index, 2);
    expect(audio.url, isNull);
    expect(audio.extractFromIndex, 0);
    expect(audio.headers['referer'], 'https://weibo.com/');
    expect(audio.fileName, endsWith('_音频.m4a'));
    expect(plan.cover, 'https://wx2.sinaimg.cn/orj480/cover.jpg');
    expect(plan.coverFileName, isNotNull);
    await engine.close();
  });

  test('微博图文完整链路：t.cn 短链、状态接口与最大原图探测', () async {
    final transport = FakeTransport((request) async {
      final uri = Uri.parse(request.url);
      if (uri.host == 't.cn' && uri.path == '/AXHoFTgT') {
        expect(request.redirect, ParseRedirect.manual);
        return ParseHttpResponse(
          status: 302,
          url: request.url,
          headers: const {'location': 'https://weibo.com/12345/Abcdef123'},
          body: '',
        );
      }
      if (uri.host == 'm.weibo.cn' && uri.path == '/statuses/show') {
        expect(uri.queryParameters['id'], 'Abcdef123');
        expect(request.headers['x-requested-with'], 'XMLHttpRequest');
        expect(request.headers['referer'], 'https://m.weibo.cn/');
        return jsonResponse(request.url, {'ok': 1, 'data': _weiboImagePayload});
      }
      if (uri.host == 'wx3.sinaimg.cn' || uri.host == 'wx2.sinaimg.cn') {
        expect(request.headers['referer'], 'https://weibo.com/');
        expect(request.headers['user-agent'], isNotEmpty);
        expect(request.headers['range'], 'bytes=0-0');
        final size = uri.host == 'wx3.sinaimg.cn' ? 525916 : 698975;
        return ParseHttpResponse(
          status: 206,
          url: request.url,
          headers: {
            'content-range': 'bytes 0-0/$size',
            'content-type': 'image/jpeg',
            'access-control-allow-origin': 'https://weibo.com',
          },
          body: '',
        );
      }
      throw StateError('unexpected request: ${request.method} ${request.url}');
    });
    final engine = DartParseEngine(transport: transport);
    final plan = await engine.resolve(
      'https://t.cn/AXHoFTgT',
      options: const ParseOptions(
        fileNameTemplate: {'images': '{platform}_{title}_{index}'},
      ),
    );
    expect(plan.platform, 'weibo');
    expect(plan.kind, MediaPlanKind.images);
    expect(plan.format, 'image');
    expect(plan.assets, hasLength(2));
    final first = plan.assets[0];
    expect(first.role, MediaAssetRole.image);
    expect(first.label, '1179×2006');
    expect(first.width, 1179);
    expect(first.height, 2006);
    expect(first.url, 'https://wx3.sinaimg.cn/mw2000/a.jpg');
    expect(first.fetchUrl, isNull);
    expect(first.backupUrls, ['https://wx3.sinaimg.cn/orj360/a.jpg']);
    expect(first.size, 525916);
    expect(first.headers['referer'], 'https://weibo.com/');
    expect(first.headers['user-agent'], isNotEmpty);
    expect(first.fileName, startsWith('微博_第一行标题'));
    expect(first.fileName, endsWith('_1.jpg'));
    final second = plan.assets[1];
    expect(second.label, '2000×2667');
    expect(second.size, 698975);
    expect(plan.cover, first.url);
    await engine.close();
  });
}

const _weiboComponentPayload = {
  'mid': 5373174806220044,
  'id': '1034:5373110698836036',
  'title': '烧妹嫣嫣的微博视频',
  'author': '烧妹嫣嫣',
  'nickname': '烧妹嫣嫣',
  'text': '分享视频',
  'real_date': 1796532881,
  'duration_time': 15.301,
  'video_orientation': 'vertical',
  'cover_image': '//wx2.sinaimg.cn/orj480/cover.jpg',
  'urls': {
    '高清 720P': '//f.video.weibocdn.com/u0/hd.mp4?label=mp4_720p&template=720x1280.24.0&ssig=a',
    '标清 480P': '//f.video.weibocdn.com/u0/sd.mp4?label=mp4_hd&template=540x960.24.0&ssig=b',
  },
};

const _weiboImagePayload = {
  'id': '5376765628257103',
  'created_at': 'Wed Dec 16 14:58:04 +0800 2026',
  'text': '第一行标题<br />正文',
  'user': {'screen_name': '王玮晨'},
  'pics': [
    {
      'url': 'https://wx3.sinaimg.cn/orj360/a.jpg',
      'large': {
        'url': 'https://wx3.sinaimg.cn/mw2000/a.jpg',
        'geo': {'width': '1179', 'height': '2006'},
      },
    },
    {
      'url': 'https://wx2.sinaimg.cn/orj360/b.jpg',
      'large': {
        'url': 'https://wx2.sinaimg.cn/mw2000/b.jpg',
        'geo': {'width': '2000', 'height': '2667'},
      },
    },
  ],
};

String _baiduPageHtml(Object payload) =>
    '<html><script>window.jsonData = ${jsonEncode(payload)};</script></html>';

const _baiduVideoPayload = {
  'errno': '0',
  'data': {
    'id': '7559061383644706199',
    'nid': 'sv_7559061383644706199',
    'title': '穿紧身牛仔裤的小姐姐，拍照时显得格外利落好看',
    'videoWidth': '540',
    'videoHeight': '960',
    'videoInfo': {
      'posterImage': 'http://vd3.bdstatic.com/cover.jpg@f_auto',
      'title': '穿紧身牛仔裤的小姐姐，拍照时显得格外利落好看',
      'vid': '7559061383644706199',
      'duration': '10',
      'play_url':
          'https://vd2.bdstatic.com/mda/540p.mp4?v_from_s=bdapp-resbox-hnb',
      'width': '540',
      'height': '960',
      'clarityArr': [
        {
          'key': '1080p',
          'url': 'http://vd2.bdstatic.com/mda-smc61094zrmcdzby/1080p/h264_cae/1797135323140910251/mda-smc61094zrmcdzby.mp4?v_from_s=bdapp-resbox-hnb',
          'videoSize': 0.9,
          'vodVideoHW': '1920\$\$1080',
        },
      ],
    },
    'author': {'name': '笔筒山', 'publish_time': 1797135313},
  },
};

const _baiduDtPayload = {
  'data': {
    'nid': 'dt_5103763347339224743',
    'author': {'name': '热点点滴说', 'publish_time': 1797374030},
    'content': {
      'dt': {
        'title': [
          {'type': 'text', 'content': '邳州一中校服美女火了！这才是青春该有的样子'},
        ],
        'image_items': [
          {
            'image_url': 'https://pics0.baidu.com/feed/a.jpeg@f_auto,h_1360,s_0,w_1080?token=abc',
            'hd_image_url': 'https://pic.rmb.bdstatic.com/bjh/a.jpeg?x-bce-process=image/watermark,text_abc',
            'w_h_rate': 0.794,
            'original': {
              'width': 1080,
              'height': 1360,
              'size': 194994,
              'url': 'http://pic.rmb.bdstatic.com/bjh/a.jpeg?x-bce-process=image/watermark,text_abc',
            },
          },
        ],
      },
    },
  },
};
