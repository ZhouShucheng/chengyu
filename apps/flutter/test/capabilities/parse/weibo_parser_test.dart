import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/parse/src/models.dart';
import 'package:chengyu_app/capabilities/parse/src/shared/audio.dart';
import 'package:chengyu_app/capabilities/parse/src/weibo/share.dart';
import 'package:chengyu_app/capabilities/parse/src/weibo/url.dart';

Map<String, dynamic> _statusVideoPayload() => {
  'id': '5373174806220044',
  'mid': '5373174806220044',
  'created_at': 'Sun Dec 06 17:09:25 +0800 2026',
  'text': '分享视频 <a href="https://video.weibo.com/show?fid=1034:5373110698836036">视频</a>',
  'user': {'id': 2610367125, 'screen_name': '烧妹嫣嫣'},
  'pics': null,
  'page_info': {
    'type': 'video',
    'object_type': 11,
    'page_url': 'https://video.weibo.com/show?fid=1034%3A5373110698836036',
    'page_title': '烧妹嫣嫣的微博视频',
    'video_orientation': 'vertical',
    'page_pic': {
      'url': 'https://wx2.sinaimg.cn/orj480/cover.jpg',
      'width': '480',
      'height': '853',
    },
    'media_info': {
      'stream_url': 'https://f.video.weibocdn.com/u0/sd.mp4?label=mp4_hd&template=540x960.24.0',
      'stream_url_hd': 'https://f.video.weibocdn.com/u0/sd.mp4?label=mp4_hd&template=540x960.24.0',
      'duration': 15.301,
    },
    'urls': {
      'mp4_720p_mp4': 'https://f.video.weibocdn.com/u0/hd.mp4?label=mp4_720p&template=720x1280.24.0&ssig=a',
      'mp4_hd_mp4': 'https://f.video.weibocdn.com/u0/sd.mp4?label=mp4_hd&template=540x960.24.0&ssig=b',
      'mp4_ld_mp4': 'https://f.video.weibocdn.com/u0/sd.mp4?label=mp4_hd&template=540x960.24.0&ssig=b',
    },
  },
};

Map<String, dynamic> _componentPayload() => {
  'mid': 5373174806220044,
  'id': '1034:5373110698836036',
  'oid': '1034:5373110698836036',
  'title': '烧妹嫣嫣的微博视频',
  'author': '烧妹嫣嫣',
  'nickname': '烧妹嫣嫣',
  'text': '分享视频 ​',
  'real_date': 1796532881,
  'duration_time': 15.301,
  'video_orientation': 'vertical',
  'cover_image': '//wx2.sinaimg.cn/orj480/cover.jpg',
  'stream_url': 'http://f.video.weibocdn.com/u0/sd.mp4?label=mp4_hd&template=540x960.24.0',
  'urls': {
    '高清 720P': '//f.video.weibocdn.com/u0/hd.mp4?label=mp4_720p&template=720x1280.24.0&ssig=a',
    '标清 480P': '//f.video.weibocdn.com/u0/sd.mp4?label=mp4_hd&template=540x960.24.0&ssig=b',
  },
};

Map<String, dynamic> _imagePayload() => {
  'id': '5376765628257103',
  'mid': '5376765628257103',
  'created_at': 'Wed Dec 16 14:58:04 +0800 2026',
  'text': '第一行标题<br />正文含 &amp; 和 &lt;tag&gt;<span class="url-icon">表情</span>',
  'user': {'id': 5386924056, 'screen_name': '王玮晨'},
  'pics': [
    {
      'pid': 'a',
      'url': 'https://wx3.sinaimg.cn/orj360/a.jpg',
      'large': {
        'size': 'large',
        'url': 'https://wx3.sinaimg.cn/mw2000/a.jpg',
        'geo': {'width': '1179', 'height': '2006', 'croped': false},
      },
      'original': {'width': 1179, 'height': 2006, 'size': 525916},
    },
    {
      'pid': 'b',
      'url': 'https://wx2.sinaimg.cn/orj360/b.jpg',
      'large': {
        'size': 'large',
        'url': 'https://wx2.sinaimg.cn/mw2000/b.jpg',
        'geo': {'width': '2000', 'height': '2667', 'croped': false},
      },
    },
  ],
  'page_info': {'type': 'search_topic', 'object_type': 0},
};

Map<String, dynamic> _retweetPayload() => {
  'created_at': 'Wed Dec 16 14:58:04 +0800 2026',
  'text': '转发',
  'user': {'screen_name': '转发者'},
  'pics': const <Object?>[],
  'retweeted_status': {
    ..._imagePayload(),
    'text': '原微博标题<br />原微博正文',
    'user': {'screen_name': '原作者'},
  },
};

void main() {
  test('提取微博链接、识别视频页 / 状态页与媒体域名白名单', () {
    expect(
      extractUrl(
        '【视频】https://video.weibo.com/show?fid=1034:5373110698836036 分享视频 复制此链接，打开微博查看',
      ),
      'https://video.weibo.com/show?fid=1034:5373110698836036',
    );
    expect(
      extractUrl(
        'https://weibo.com/5386924056/5376765628257103?refer_flag=1001030103_',
      ),
      'https://weibo.com/5386924056/5376765628257103?refer_flag=1001030103_',
    );
    expect(extractUrl('https://t.cn/AXHoFTgT'), 'https://t.cn/AXHoFTgT');
    expect(
      extractUrl('https://example.com/5386924056/5376765628257103'),
      isNull,
    );
    expect(extractUrl('https://weibo.com.evil.com/1/abc'), isNull);
    expect(extractUrl('https://pan.baidu.com/s/abc'), isNull);
    expect(isWeiboHost('video.weibo.com'), true);
    expect(isWeiboHost('weibo.com.evil.com'), false);
    expect(isShortLink(Uri.parse('https://t.cn/AXHoFTgT')), true);
    expect(isShortLink(Uri.parse('https://weibo.com/1/abc')), false);

    final video = parseWeiboLink(
      Uri.parse('https://video.weibo.com/show?fid=1034:5373110698836036'),
    );
    expect(video?.kind, WeiboLinkKind.video);
    expect(video?.oid, '1034:5373110698836036');
    expect(video?.fallbackId, '5373110698836036');

    final h5 = parseWeiboLink(
      Uri.parse('https://h5.video.weibo.com/show/1034:123456'),
    );
    expect(h5?.oid, '1034:123456');
    final tv = parseWeiboLink(
      Uri.parse('https://weibo.com/tv/show/1034:123456'),
    );
    expect(tv?.oid, '1034:123456');
    final mVideo = parseWeiboLink(
      Uri.parse('https://m.weibo.cn/s/video/index?object_id=1042151:123456'),
    );
    expect(mVideo?.oid, '1042151:123456');

    final status = parseWeiboLink(
      Uri.parse('https://weibo.com/5386924056/5376765628257103'),
    );
    expect(status?.kind, WeiboLinkKind.status);
    expect(status?.id, '5376765628257103');
    final bid = parseWeiboLink(
      Uri.parse('https://weibo.com/5386924056/Rwd1wyE35'),
    );
    expect(bid?.id, 'Rwd1wyE35');
    final mobile = parseWeiboLink(
      Uri.parse('https://m.weibo.cn/status/5376765628257103'),
    );
    expect(mobile?.id, '5376765628257103');
    final detail = parseWeiboLink(
      Uri.parse('https://m.weibo.cn/detail/Rwd1wyE35'),
    );
    expect(detail?.id, 'Rwd1wyE35');
    final layer = parseWeiboLink(
      Uri.parse('https://weibo.com/u/5386924056?layerid=5376765628257103'),
    );
    expect(layer?.id, '5376765628257103');
    final layer2 = parseWeiboLink(
      Uri.parse('https://weibo.com/5386924056?layerid=5376765628257103'),
    );
    expect(layer2?.id, '5376765628257103');
    expect(parseWeiboLink(Uri.parse('https://weibo.com/5386924056')), isNull);
    expect(
      parseWeiboLink(Uri.parse('https://weibo.com/ttarticle/p/show?id=1')),
      isNull,
    );
    expect(parseWeiboLink(Uri.parse('https://t.cn/AXHoFTgT')), isNull);
    expect(
      parseWeiboLink(Uri.parse('https://video.weibo.com/show?fid=1034')),
      isNull,
    );

    expect(isWeiboMediaHost('wx1.sinaimg.cn'), true);
    expect(isWeiboMediaHost('f.video.weibocdn.com'), true);
    expect(isWeiboMediaHost('sinaimg.cn'), false);
    expect(isWeiboMediaHost('sinaimg.cn.evil.com'), false);
    expect(isWeiboMediaHost('evilweibocdn.com'), false);
    expect(isWeiboMediaHost('f.video.weibocdn.com.evil.com'), false);
    expect(
      toWeiboMediaUrl('//wx2.sinaimg.cn/mw2000/a.jpg?token=1'),
      'https://wx2.sinaimg.cn/mw2000/a.jpg?token=1',
    );
    expect(
      toWeiboMediaUrl(
        'http://f.video.weibocdn.com/u0/a.mp4?ab=,1-2&ssig=abc%2Fd',
      ),
      'https://f.video.weibocdn.com/u0/a.mp4?ab=,1-2&ssig=abc%2Fd',
    );
    expect(toWeiboMediaUrl('https://evil.example.com/a.jpg'), isNull);
    expect(safeBaseName('   ', 'weibo_1'), 'weibo_1');
  });

  test('微博视频状态选最高清晰度、保留抽轨音频与画质上限', () {
    final resolved = resolveWeiboStatus(_statusVideoPayload());
    expect(resolved.platform, 'weibo');
    expect(resolved.kind, 'video');
    expect(resolved.title, '烧妹嫣嫣的微博视频');
    expect(resolved.author, '烧妹嫣嫣');
    expect(
      resolved.publishedAt,
      DateTime.utc(2026, 12, 6, 9, 9, 25).millisecondsSinceEpoch,
    );
    expect(resolved.durationMs, 15301);
    expect(resolved.cover, 'https://wx2.sinaimg.cn/orj480/cover.jpg');
    expect(resolved.qualityFallback, false);
    expect(resolved.items.length, 3);
    expect(resolved.items[0].label, '720×1280');
    expect(resolved.items[1].label, '540×960');
    final video = resolved.items[0];
    expect(video.kind, MediaKind.video);
    expect(video.label, '720×1280');
    expect(video.source, contains('/u0/hd.mp4?'));
    final audio = resolved.items[2];
    expect(audio.index, 2);
    expect(audio.kind, MediaKind.audio);
    expect(audio.label, extractedAudioLabel);
    expect(audio.extractFromBase, video.fileNameBase);
    expect(audio.extractVideoSource, video.source);
    expect(
      resolved.coverCandidates?.any((item) => item.kind == 'origin'),
      true,
    );

    final capped = resolveWeiboStatus(_statusVideoPayload(), maxHeight: 540);
    expect(capped.items.length, 3);
    expect(capped.items.map((item) => item.label).take(2), [
      '720×1280',
      '540×960',
    ]);
    expect(capped.qualityFallback, false);

    final above = resolveWeiboStatus(_statusVideoPayload(), maxHeight: 2160);
    expect(above.items[0].label, '720×1280');
    expect(above.qualityFallback, true);

    final below = resolveWeiboStatus(_statusVideoPayload(), maxHeight: 480);
    expect(below.items.length, 3);
    expect(below.qualityFallback, false);
  });

  test('微博组件视频页解析标题、作者、封面与多档清晰度', () {
    final resolved = resolveWeiboVideoInfo(
      _componentPayload(),
      fallbackId: '5373110698836036',
    );
    expect(resolved.platform, 'weibo');
    expect(resolved.kind, 'video');
    expect(resolved.title, '烧妹嫣嫣的微博视频');
    expect(resolved.author, '烧妹嫣嫣');
    expect(resolved.publishedAt, 1796532881000);
    expect(resolved.durationMs, 15301);
    expect(resolved.cover, 'https://wx2.sinaimg.cn/orj480/cover.jpg');
    expect(resolved.items.length, 3);
    expect(resolved.items[0].label, '720×1280');
    expect(
      resolved.items[0].source,
      'https://f.video.weibocdn.com/u0/hd.mp4?label=mp4_720p&template=720x1280.24.0&ssig=a',
    );
    expect(resolved.items[1].label, '540×960');
    expect(resolved.items[2].kind, MediaKind.audio);

    final capped = resolveWeiboVideoInfo(
      _componentPayload(),
      fallbackId: '5373110698836036',
      maxHeight: 540,
    );
    expect(capped.items.length, 3);
    expect(capped.items[0].label, '720×1280');
    expect(capped.items[1].label, '540×960');
  });

  test('微博图文取最大尺寸原图、保留缩略图备用地址并支持转发回退', () {
    final resolved = resolveWeiboStatus(_imagePayload());
    expect(resolved.platform, 'weibo');
    expect(resolved.kind, 'images');
    expect(resolved.title, '第一行标题');
    expect(resolved.desc, '第一行标题\n正文含 & 和 <tag>表情');
    expect(resolved.author, '王玮晨');
    expect(
      resolved.publishedAt,
      DateTime.utc(2026, 12, 16, 6, 58, 4).millisecondsSinceEpoch,
    );
    expect(resolved.cover, 'https://wx3.sinaimg.cn/mw2000/a.jpg');
    expect(resolved.items.length, 2);
    final first = resolved.items[0];
    expect(first.kind, MediaKind.image);
    expect(first.label, '1179×2006');
    expect(first.source, 'https://wx3.sinaimg.cn/mw2000/a.jpg');
    expect(first.fallbackSources, ['https://wx3.sinaimg.cn/orj360/a.jpg']);
    expect(first.size, 525916);
    expect(resolved.items[1].label, '2000×2667');
    expect(resolved.items[1].size, isNull);

    final retweeted = resolveWeiboStatus(_retweetPayload());
    expect(retweeted.kind, 'images');
    expect(retweeted.author, '原作者');
    expect(retweeted.title, '原微博标题');
    expect(retweeted.items.length, 2);

    expect(
      () => resolveWeiboStatus({'text': '纯文字没有图片', 'pics': []}),
      throwsA(
        isA<ParseAppError>().having((error) => error.code, 'code', 'NO_MEDIA'),
      ),
    );
  });

  test('微博正文里超出 Unicode 范围的实体不会抛异常', () {
    expect(
      cleanWeiboText('&#x110000; &#99999999; 正常'),
      '&#x110000; &#99999999; 正常',
    );
  });
}
