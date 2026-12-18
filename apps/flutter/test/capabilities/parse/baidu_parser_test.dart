import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/parse/src/baidu/share.dart';
import 'package:chengyu_app/capabilities/parse/src/baidu/url.dart';
import 'package:chengyu_app/capabilities/parse/src/models.dart';
import 'package:chengyu_app/capabilities/parse/src/shared/audio.dart';

String _pageHtml(Object payload, {String marker = 'window.jsonData'}) =>
    '<html><script>$marker = ${jsonEncode(payload)};</script></html>';

Map<String, dynamic> _videoPayload() => {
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
          'url':
              'http://vd2.bdstatic.com/mda/1080p.mp4?v_from_s=bdapp-resbox-hnb',
          'videoSize': 0.9,
          'vodVideoHW': '1920\$\$1080',
        },
        {
          'key': 'sc',
          'url':
              'https://vd2.bdstatic.com/mda/720p.mp4?v_from_s=bdapp-resbox-hnb',
          'videoSize': 0.5,
          'vodVideoHW': '1280\$\$720',
        },
        {
          'key': 'sd',
          'url':
              'https://vd2.bdstatic.com/mda/540p.mp4?v_from_s=bdapp-resbox-hnb',
          'videoSize': 0.4,
          'vodVideoHW': '960\$\$540',
        },
      ],
    },
    'author': {'name': '笔筒山', 'publish_time': 1797135313},
  },
};

Map<String, dynamic> _dtPayload() => {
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

Map<String, dynamic> _newsPayload() => {
  'errno': '0',
  'data': {
    'pageInfo': {
      'common': {'title': '浅灰上衣搭配紧身牛仔裤，随性又凸显线条'},
      'head': {
        'resourcename': 'lv恋晶',
        'updatetime': 1796358571000,
        'attention': {'name': 'lv恋晶'},
      },
      'content': {
        'imglist': {
          '6': {
            'url':
                'https://pics1.baidu.com/feed/a.jpeg@f_auto?token=abc&f=jpeg',
            'width': 640,
            'height': 1138,
            'size': 69479,
            'original': {
              'url': 'https://pic.rmb.bdstatic.com/bjh/a.jpeg?x-bce-process=image/resize,w_1242/watermark,text_abc',
              'width': 1242,
              'size': 698975,
            },
          },
          '7': {
            'url':
                'https://pics2.baidu.com/feed/b.jpeg@f_auto?token=def&f=jpeg',
            'width': 640,
            'height': 1138,
            'original': {
              'url': 'https://pic.rmb.bdstatic.com/bjh/b.jpeg?x-bce-process=image/resize,w_1242',
              'width': 1242,
            },
          },
        },
      },
    },
  },
};

void main() {
  test('提取百度分享链接、短链与媒体域名白名单', () {
    expect(
      extractUrl(
        '【穿紧身牛仔裤的小姐姐，拍照时显得格外利落好看】https://mr.baidu.com/r/27QXKgCdnMc?f=cp&u=1ffc77545fc5ea51 ￥1.vcd://¥^ZaQ3IDtpO3^% 复制此条消息，打开「百度APP」后直接查看',
      ),
      'https://mr.baidu.com/r/27QXKgCdnMc?f=cp&u=1ffc77545fc5ea51',
    );
    expect(
      extractUrl(
        'https://ml.mbd.baidu.com/r/27eoF2X0rkc?f=cp&u=9b21d544d1bea30a&urlext=%7B%22cuid%22%3A%220avEagamvf058HihlP248gaPB80HPvf3livj8guH28KQ0qqSB%22%7D',
      ),
      'https://ml.mbd.baidu.com/r/27eoF2X0rkc?f=cp&u=9b21d544d1bea30a&urlext=%7B%22cuid%22%3A%220avEagamvf058HihlP248gaPB80HPvf3livj8guH28KQ0qqSB%22%7D',
    );
    expect(extractUrl('https://pan.baidu.com/s/abc'), isNull);
    expect(extractUrl('https://mr.baidu.com.evil.com/r/1'), isNull);
    expect(isBaiduHost('mr.baidu.com'), true);
    expect(isBaiduHost('mr.baidu.com.evil.com'), false);
    expect(isShortLink(Uri.parse('https://mr.baidu.com/r/27QXKgCdnMc')), true);
    expect(
      isShortLink(Uri.parse('https://ml.mbd.baidu.com/r/27eoF2X0rkc')),
      true,
    );
    expect(
      isShortLink(
        Uri.parse('https://mbd.baidu.com/newspage/data/videoshare?nid=sv_1'),
      ),
      false,
    );
    expect(isBaiduMediaHost('vd2.bdstatic.com'), true);
    expect(isBaiduMediaHost('pic.rmb.bdstatic.com'), true);
    expect(isBaiduMediaHost('pics0.baidu.com'), true);
    expect(isBaiduMediaHost('f7.baidu.com'), true);
    expect(isBaiduMediaHost('bdstatic.com.evil.com'), false);
    expect(isBaiduMediaHost('pics0.baidu.com.evil.com'), false);
    expect(isBaiduMediaHost('pan.baidu.com'), false);
    expect(
      cleanOriginalImageUrl(
        'http://pic.rmb.bdstatic.com/bjh/a.jpeg?x-bce-process=image/watermark,text_abc',
      ),
      'https://pic.rmb.bdstatic.com/bjh/a.jpeg',
    );
    expect(
      cleanOriginalImageUrl(
        'https://pics1.baidu.com/feed/a.jpeg@f_auto?token=abc&f=jpeg',
      ),
      'https://pics1.baidu.com/feed/a.jpeg@f_auto?token=abc&f=jpeg',
    );
    expect(cleanOriginalImageUrl('https://evil.example.com/a.jpeg'), isNull);
    expect(safeBaseName('   ', 'baidu_1'), 'baidu_1');
  });

  test('读取 jsonData 并解析视频清晰度、竖屏分辨率与抽轨音频', () {
    final data = readBaiduData(_pageHtml(_videoPayload()));
    expect(data?['title'], '穿紧身牛仔裤的小姐姐，拍照时显得格外利落好看');
    final globalData = readBaiduData(
      _pageHtml(_newsPayload(), marker: 'global.jsonData'),
    );
    expect(
      ((globalData?['pageInfo'] as Map?)?['common'] as Map?)?['title'],
      '浅灰上衣搭配紧身牛仔裤，随性又凸显线条',
    );
    expect(readBaiduData('<html></html>'), isNull);

    final resolved = toResolvedMedia(data!, fallbackId: 'sv_7559');
    expect(resolved.platform, 'baidu');
    expect(resolved.kind, 'video');
    expect(resolved.title, '穿紧身牛仔裤的小姐姐，拍照时显得格外利落好看');
    expect(resolved.author, '笔筒山');
    expect(resolved.publishedAt, 1797135313000);
    expect(resolved.durationMs, 10000);
    expect(resolved.cover, 'https://vd3.bdstatic.com/cover.jpg@f_auto');
    expect(resolved.qualityFallback, false);
    expect(resolved.items.length, 4);
    expect(resolved.items.map((item) => item.label).toList(), [
      '1080×1920',
      '720×1280',
      '540×960',
      extractedAudioLabel,
    ]);
    final video = resolved.items[0];
    expect(video.kind, MediaKind.video);
    expect(video.label, '1080×1920');
    expect(video.width, 1080);
    expect(video.height, 1920);
    expect(
      video.source,
      'https://vd2.bdstatic.com/mda/1080p.mp4?v_from_s=bdapp-resbox-hnb',
    );
    expect(video.size, (0.9 * 1024 * 1024).round());
    expect(resolved.items[1].label, '720×1280');
    expect(resolved.items[2].label, '540×960');
    final audio = resolved.items[3];
    expect(audio.index, 3);
    expect(audio.kind, MediaKind.audio);
    expect(audio.label, extractedAudioLabel);
    expect(audio.extractFromBase, video.fileNameBase);
    expect(audio.extractVideoSource, video.source);
    expect(
      resolved.coverCandidates?.any((item) => item.kind == 'origin'),
      true,
    );
  });

  test('百度视频返回全部清晰度，画质上限只影响默认选中', () {
    final data = readBaiduData(_pageHtml(_videoPayload()))!;
    final capped = toResolvedMedia(data, fallbackId: 'sv_7559', maxHeight: 720);
    expect(capped.items, hasLength(4));
    expect(capped.items.map((item) => item.label).take(3), [
      '1080×1920',
      '720×1280',
      '540×960',
    ]);
    expect(capped.qualityFallback, false);

    final low = toResolvedMedia(data, fallbackId: 'sv_7559', maxHeight: 480);
    expect(low.items, hasLength(4));
    expect(low.qualityFallback, false);

    final above = toResolvedMedia(data, fallbackId: 'sv_7559', maxHeight: 2160);
    expect(above.items[0].label, '1080×1920');
    expect(above.qualityFallback, true);
  });

  test('百度动态图文取干净原图，直链模式改用 CORS 图片', () {
    final data = readBaiduData(_pageHtml(_dtPayload()))!;
    final resolved = toResolvedMedia(data, fallbackId: 'dt_5103');
    expect(resolved.kind, 'images');
    expect(resolved.title, '邳州一中校服美女火了！这才是青春该有的样子');
    expect(resolved.author, '热点点滴说');
    expect(resolved.publishedAt, 1797374030000);
    expect(resolved.cover, 'https://pic.rmb.bdstatic.com/bjh/a.jpeg');
    final image = resolved.items[0];
    expect(image.kind, MediaKind.image);
    expect(image.source, 'https://pic.rmb.bdstatic.com/bjh/a.jpeg');
    expect(image.label, '1080×1360');
    expect(image.size, 194994);
    expect(image.fallbackSources, [
      'https://pics0.baidu.com/feed/a.jpeg@f_auto,h_1360,s_0,w_1080?token=abc',
    ]);

    final direct = toResolvedMedia(data, fallbackId: 'dt_5103', direct: true);
    expect(
      direct.items[0].source,
      'https://pics0.baidu.com/feed/a.jpeg@f_auto,h_1360,s_0,w_1080?token=abc',
    );
    expect(direct.items[0].fallbackSources, isNull);
  });

  test('百度资讯图文兼容 imglist 对象并推导原图尺寸', () {
    final data = readBaiduData(
      _pageHtml(_newsPayload(), marker: 'global.jsonData'),
    )!;
    final resolved = toResolvedMedia(data, fallbackId: 'news_1032');
    expect(resolved.kind, 'images');
    expect(resolved.author, 'lv恋晶');
    expect(resolved.publishedAt, 1796358571000);
    expect(resolved.items.length, 2);
    final first = resolved.items[0];
    expect(first.source, 'https://pic.rmb.bdstatic.com/bjh/a.jpeg');
    expect(first.label, '1242×2208');
    expect(first.size, 698975);
    expect(first.fallbackSources, [
      'https://pics1.baidu.com/feed/a.jpeg@f_auto?token=abc&f=jpeg',
    ]);
    expect(resolved.items[1].source, 'https://pic.rmb.bdstatic.com/bjh/b.jpeg');
  });
}
