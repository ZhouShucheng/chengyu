import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:toolbox_app/capabilities/parse/src/douyin/direct.dart';
import 'package:toolbox_app/capabilities/parse/src/douyin/format.dart';
import 'package:toolbox_app/capabilities/parse/src/douyin/live.dart';
import 'package:toolbox_app/capabilities/parse/src/douyin/share.dart';
import 'package:toolbox_app/capabilities/parse/src/douyin/url.dart';
import 'package:toolbox_app/capabilities/parse/src/models.dart';
import 'package:toolbox_app/capabilities/parse/src/shared/audio.dart';

import 'test_support.dart';

String _shareHtml(Object payload) =>
    '<html><script>window._ROUTER_DATA = ${jsonEncode(payload)};</script></html>';

void main() {
  test('提取抖音链接与作品 ID', () {
    expect(
      extractUrl(
        '7.92 复制打开抖音，看看【某某的作品】 https://v.douyin.com/J4IQiholWbo/ 复制此链接',
      ),
      'https://v.douyin.com/J4IQiholWbo/',
    );
    expect(
      extractUrl('v.douyin.com/J4IQiholWbo/'),
      'https://v.douyin.com/J4IQiholWbo/',
    );
    expect(
      extractUrl('看这个 https://www.douyin.com/video/7624728488368732900。'),
      'https://www.douyin.com/video/7624728488368732900',
    );
    expect(extractUrl('https://example.com/video/123456'), null);
    expect(extractUrl('https://evildouyin.com/video/123456'), null);
    expect(extractUrl('看看 evil-douyin.com/video/123456'), null);
    for (final host in [
      'douyin.com',
      'www.douyin.com',
      'm.douyin.com',
      'v.douyin.com',
      'iesdouyin.com',
    ]) {
      expect(isDouyinHost(host), true, reason: host);
    }
    for (final host in ['douyin.com.cn', 'tiktok.com', 'example.com']) {
      expect(isDouyinHost(host), false, reason: host);
    }
    final target = parseAwemeTarget(
      Uri.parse('https://www.douyin.com/video/7624728488368732900'),
    );
    expect(target?.kind, 'video');
    expect(target?.id, '7624728488368732900');
    expect(
      parseAwemeTarget(
        Uri.parse('https://www.douyin.com/note/7643104807914401929'),
      )?.kind,
      'note',
    );
    expect(
      parseAwemeTarget(
        Uri.parse(
          'https://www.douyin.com/user/abc?modal_id=7624728488368732900',
        ),
      )?.kind,
      'unknown',
    );
    expect(parseAwemeTarget(Uri.parse('https://www.douyin.com/')), null);
  });

  test('解析分享页视频、图文与画质档位', () {
    final videoHtml = _shareHtml({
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
        'video_layout': {'layout': 'x'},
      },
      'errors': null,
    });
    final item = readShareItem(videoHtml, 'video');
    expect(item?['desc'], '含 } 和 { 的文案 #测试');
    final resolved = toResolvedMedia(item!, '7624728488368732900', 720);
    expect(resolved.kind, 'video');
    expect(resolved.author, '作者甲');
    expect(resolved.durationMs, 15000);
    expect(resolved.items.length, 2);
    expect(resolved.items[0].kind, MediaKind.video);
    expect(resolved.items[0].source, 'v0300fg10000abc');
    expect(resolved.items[0].maxHeight, 720);
    expect(resolved.items[1].kind, MediaKind.audio);
    expect(resolved.items[1].label, extractedAudioLabel);
    expect(resolved.items[1].extractFromBase, resolved.items[0].fileNameBase);
    expect(
      resolved.items[1].fileNameBase,
      '${resolved.items[0].fileNameBase}_音频',
    );
    expect(resolved.cover, 'https://p3.douyinpic.com/cover.webp');

    final noteHtml = _shareHtml({
      'loaderData': {
        'note_(id)/page': {
          'videoInfoRes': {
            'item_list': [
              {
                'aweme_id': '7643104807914401929',
                'desc': '图文作品',
                'author': {'nickname': '作者乙'},
                'images': [
                  {
                    'url_list': [
                      'https://p5.douyinpic.com/clean~tplv-dy-aweme-images:q75.webp',
                    ],
                    'download_url_list': [
                      'https://p5.douyinpic.com/water~tplv-dy-water-v2.webp',
                    ],
                    'width': 1080,
                    'height': 1920,
                  },
                  {
                    'url_list': [
                      'https://p26.douyinpic.com/clean2~tplv-dy-aweme-images:q75.webp',
                    ],
                    'width': 1080,
                    'height': 1920,
                  },
                ],
              },
            ],
          },
        },
      },
    });
    final noteItem = readShareItem(noteHtml, 'video');
    expect(noteItem?['aweme_id'], '7643104807914401929');
    final images = toResolvedMedia(noteItem!, '7643104807914401929');
    expect(images.kind, 'images');
    expect(images.items.length, 2);
    expect(images.items[0].label, '1080×1920');
    for (final media in images.items) {
      expect(media.source.contains('water-v2'), false);
      expect(media.source.contains('aweme-images'), true);
    }

    expect(ratiosForMaxHeight(null), ['1080p', '720p', '540p']);
    expect(ratiosForMaxHeight(720), ['720p', '540p']);
    final tooLow = planDouyinQuality(['1080p'], 720);
    expect(tooLow.tooLow, true);
    expect(tooLow.ratios, isEmpty);
    expect(tooLow.availableMaxHeight, 1080);
    expect(planDouyinQuality(['1080p', '720p'], 720).ratios, ['720p']);
  });

  test('实况识别与 Web 详情签名', () {
    expect(isLivePhotoDetailImage({'video': <String, dynamic>{}}), true);
    expect(isLivePhotoDetailImage({'live_photo_type': 1}), true);
    expect(isLivePhotoDetailImage({'clip_type': 1}), true);
    expect(
      isLivePhotoDetailImage({
        'url_list': [
          'https://p26-sign.douyinpic.com/a~tplv-dy-lqen-new:1660:2142:80.webp',
        ],
      }),
      false,
    );
    final host = testHost(
      FakeTransport((request) async => jsonResponse(request.url, {})),
    );
    final signed = signWebDetailUrl(
      'https://www.douyin.com/aweme/v1/web/aweme/detail/',
      'aweme_id=123&aid=6383',
      'uifid123',
      1700000000,
      host,
    );
    expect(
      signed,
      'https://www.douyin.com/aweme/v1/web/aweme/detail/?aweme_id=123&aid=6383&uifid=uifid123&timestamp=1700000000&x-secsdk-web-signature=d8460e8c4fab714ddf40d5d84282fbfd',
    );
    final item = buildLiveMediaSource(
      const LiveMotionSource(
        source: 'https://cdn.example.com/a.mp4',
        label: '实况动图（第三方）',
        allowedHost: 'cdn.example.com',
      ),
      0,
      'base',
    );
    expect(item.allowedHost, 'cdn.example.com');
  });

  test('抖音探测失败时仍返回播放地址与抽轨标记', () async {
    final transport = FakeTransport(
      (request) async => textResponse(request.url, 'blocked', status: 403),
    );
    final host = testHost(transport);
    final resolved = ResolvedMedia(
      platform: 'douyin',
      kind: 'video',
      title: '测试',
      items: [
        MediaSource(
          index: 0,
          kind: MediaKind.video,
          label: '待下载',
          fileNameBase: 'base',
          source: 'video-id',
        ),
        MediaSource(
          index: 1,
          kind: MediaKind.audio,
          label: extractedAudioLabel,
          fileNameBase: 'base_音频',
          source: 'video-id',
          extractFromBase: 'base',
        ),
      ],
    );
    await enrichDouyinDirect(resolved, 1080, ParseAbortSignal(), host);
    expect(resolved.items[0].direct?.openUrl, contains('aweme/v1/play'));
    expect(resolved.items[0].direct?.fetchUrl, isNull);
    expect(resolved.items[1].direct?.reason, 'AUDIO_REQUIRES_FFMPEG');
  });
}
