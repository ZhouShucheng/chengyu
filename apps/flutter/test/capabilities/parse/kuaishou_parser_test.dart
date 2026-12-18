import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/parse/src/kuaishou/live.dart';
import 'package:chengyu_app/capabilities/parse/src/kuaishou/share.dart';
import 'package:chengyu_app/capabilities/parse/src/kuaishou/url.dart';
import 'package:chengyu_app/capabilities/parse/src/models.dart';
import 'package:chengyu_app/capabilities/parse/src/shared/audio.dart';

import 'test_support.dart';

String _shareHtml(Object payload) =>
    '<html><script>window.INIT_STATE = ${jsonEncode(payload)};</script></html>';

void main() {
  test('提取快手链接、作品 ID 与图片节点', () {
    expect(
      extractUrl(
        '陪伴是最长情的告白 https://v.kuaishou.com/5xXNiL 复制此链接，打开【快手App】直接观看！',
      ),
      'https://v.kuaishou.com/5xXNiL',
    );
    expect(
      extractUrl('v.kuaishou.com/K4SNZGEI'),
      'https://v.kuaishou.com/K4SNZGEI',
    );
    expect(
      extractUrl('看这个 https://www.kuaishou.com/short-video/3x2rv2wcjtsk9km。'),
      'https://www.kuaishou.com/short-video/3x2rv2wcjtsk9km',
    );
    expect(extractUrl('https://example.com/video/1234567890'), null);
    expect(
      extractUrl('https://evilkuaishou.com/short-video/3x2rv2wcjtsk9km'),
      null,
    );
    expect(
      extractUrl('https://kuaishou.com.evil.com/short-video/3x2rv2wcjtsk9km'),
      null,
    );
    expect(isKuaishouHost('v.m.chenzhongtech.com'), true);
    expect(isKuaishouHost('kuaishou.com.cn'), false);
    expect(
      parsePhotoId(
        Uri.parse('https://www.kuaishou.com/short-video/3x2rv2wcjtsk9km'),
      ),
      '3x2rv2wcjtsk9km',
    );
    expect(
      parsePhotoId(
        Uri.parse('https://v.m.chenzhongtech.com/fw/photo/3xq8t5ribufar4i'),
      ),
      '3xq8t5ribufar4i',
    );
    expect(
      parsePhotoId(
        Uri.parse(
          'https://www.kuaishou.com/photo/3xk2abcdefgh/3x2rv2wcjtsk9km',
        ),
      ),
      '3x2rv2wcjtsk9km',
    );
    expect(
      parsePhotoId(
        Uri.parse(
          'https://v.m.chenzhongtech.com/fw/photo/123?photoId=3xq8t5ribufar4i',
        ),
      ),
      '3xq8t5ribufar4i',
    );
    expect(parsePhotoId(Uri.parse('https://v.kuaishou.com/K4SNZGEI')), null);
    expect(isKuaishouMediaHost('p6.a.yximgs.com'), true);
    expect(isKuaishouMediaHost('p6.kwimgs.com'), false);
    expect(
      imageUrlCandidates('https://p23.a.yximgs.com/ufile/a.webp?x=1').take(2),
      [
        'https://p6.a.yximgs.com/ufile/a.webp?x=1',
        'https://p17.a.yximgs.com/ufile/a.webp?x=1',
      ],
    );
    expect(preferredImageUrl('https://evil.com/a.jpg'), null);
    expect(safeBaseName('   ', 'kuaishou_1'), 'kuaishou_1');
  });

  test('解析 INIT_STATE 视频、编码优先级与画质上限', () {
    final videoState = {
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
          'mainMvUrls': [
            {'url': 'https://txmov2.a.kwimgs.com/upic/720.mp4'},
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
    final photo = readPhoto(_shareHtml(videoState));
    expect(photo?['caption'], '含 } 和 { 的文案 #测试');
    expect(pickVideo(photo!)?.url, 'https://v23-3.kwaicdn.com/avc-1080.mp4');
    expect(pickVideo(photo, 720)?.label, '720p');
    expect(pickVideo(photo, 480)?.label, '720p');
    final low = toResolvedMedia(photo, '3xq8t5ribufar4i', 480);
    expect(low.items, hasLength(3));
    expect(low.qualityFallback, false);
    final fallback = toResolvedMedia(photo, '3xq8t5ribufar4i', 2160);
    expect(fallback.qualityFallback, true);
    expect(fallback.items[0].label, '1080p');
    final resolved = toResolvedMedia(photo, '3xq8t5ribufar4i');
    expect(resolved.platform, 'kuaishou');
    expect(resolved.kind, 'video');
    expect(resolved.durationMs, 9533);
    expect(resolved.cover, 'https://p6.a.yximgs.com/upic/cover.jpg');
    expect(resolved.items, hasLength(3));
    expect(resolved.items[0].label, '1080p');
    expect(resolved.items[0].codec, 'avc');
    expect(resolved.items[0].width, 1080);
    expect(resolved.items[0].height, 1920);
    expect(resolved.items[1].label, '720p');
    expect(resolved.items[1].codec, 'hevc');
    expect(resolved.items[2].index, 2);
    expect(resolved.items[2].label, extractedAudioLabel);
    expect(resolved.items[2].extractFromBase, resolved.items[0].fileNameBase);
    expect(resolved.items[2].extractVideoSource, resolved.items[0].source);
  });

  test('图集、单图、直给音频与实况', () {
    final atlasState = {
      'weird_key': {
        'result': 1,
        'photo': {
          'photoId': '5234871758319383836',
          'photoType': 'VERTICAL_ATLAS',
          'caption': '自由的味道',
          'userName': '作者乙',
          'width': 1080,
          'height': 1440,
          'coverUrls': [
            {'url': 'https://p4.a.yximgs.com/upic/cover.jpg'},
          ],
          'mainMvUrls': <Object?>[],
          'ext_params': {
            'atlas': {
              'cdnList': [
                {'cdn': 'p23.a.yximgs.com'},
              ],
              'cdn': ['p2.a.yximgs.com'],
              'list': [
                '/ufile/atlas/a_0.webp',
                '/ufile/atlas/a_1.webp',
                '/ufile/atlas/a_0.webp',
              ],
              'size': [
                {'w': 1080, 'h': 1440},
                {'w': 1080, 'h': 1458},
              ],
            },
          },
        },
      },
    };
    final atlas = readPhoto(_shareHtml(atlasState));
    final images = toResolvedMedia(atlas!, '5234871758319383836');
    expect(images.kind, 'images');
    expect(images.items.length, 2);
    expect(images.items[0].label, '1080×1440');
    expect(images.items[1].label, '1080×1458');
    expect(
      images.items[0].source,
      'https://p6.a.yximgs.com/ufile/atlas/a_0.webp',
    );
    expect(images.items[0].fileNameBase, '自由的味道_1');

    final single = readPhoto(
      _shareHtml({
        'photo': {
          'photoId': '3x2rv2wcjtsk9km',
          'photoType': 'SINGLE_PICTURE',
          'caption': '只有一张图',
          'userName': '作者丙',
          'width': 1080,
          'height': 1440,
          'coverUrls': [
            {'url': 'https://p4.a.yximgs.com/upic/single.jpg'},
          ],
        },
      }),
    );
    final singleResolved = toResolvedMedia(single!, '3x2rv2wcjtsk9km');
    expect(singleResolved.kind, 'images');
    expect(
      singleResolved.items.single.source,
      'https://p6.a.yximgs.com/upic/single.jpg',
    );

    final sound = readPhoto(
      _shareHtml({
        'photo': {
          'photoId': '3xsoundtrack',
          'photoType': 'VIDEO',
          'caption': '测试音轨',
          'mainMvUrls': [
            {'url': 'https://v23-3.kwaicdn.com/video.mp4'},
          ],
          'soundTrack': {
            'audioUrls': [
              {'url': 'https://hw.a.yximgs.com/bs2/audio.m4a'},
            ],
          },
        },
      }),
    );
    final soundResolved = toResolvedMedia(sound!, '3xsoundtrack');
    expect(soundResolved.items[1].label, directAudioLabel);
    expect(soundResolved.items[1].audioDirect, true);
    expect(
      soundResolved.items[1].source,
      'https://hw.a.yximgs.com/bs2/audio.m4a',
    );

    final livePhoto = readPhoto(
      _shareHtml({
        'photo': {
          'photoId': '3xliveaudio',
          'photoType': 'SINGLE_PICTURE',
          'caption': '实况',
          'soundTrack': {
            'audioUrls': [
              {'url': 'https://hw.a.yximgs.com/bs2/live.m4a'},
            ],
          },
          'ext_params': {
            'single': {'music': '/ufile/atlas/a.m4a'},
          },
        },
      }),
    );
    expect(liveAudioUrl(livePhoto!), 'https://hw.a.yximgs.com/bs2/live.m4a');
    expect(isKuaishouLivePhoto(livePhoto), true);
    expect(isKuaishouLivePhoto({'photoType': 'SINGLE_PICTURE'}), false);
    expect(
      extractInitState('<script>window.INIT_STATE = {};</script>'),
      isEmpty,
    );
    expect(
      extractInitState('<script>window.INIT_STATE = {bad};</script>'),
      null,
    );
  });

  test('未配置凭据的实况单图返回 NO_CREDENTIAL', () async {
    final transport = FakeTransport((request) async {
      throw StateError('不应访问网络：${request.url}');
    });
    final photo = {
      'photoId': '3x2rv2wcjtsk9km',
      'photoType': 'SINGLE_PICTURE',
      'ext_params': {
        'single': {'music': '/ufile/atlas/a.m4a'},
      },
    };
    final result = await getKuaishouLive(
      photo,
      '3x2rv2wcjtsk9km',
      'https://v.kuaishou.com/abc',
      ParseAbortSignal(),
      testHost(transport),
    );
    expect(result.detected, true);
    expect(result.videos, isEmpty);
    expect(result.reason, 'NO_CREDENTIAL');
  });
}
