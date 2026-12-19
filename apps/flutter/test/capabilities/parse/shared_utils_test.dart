import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/parse/src/models.dart';
import 'package:chengyu_app/capabilities/parse/src/shared/audio.dart';
import 'package:chengyu_app/capabilities/parse/src/shared/codec.dart';
import 'package:chengyu_app/capabilities/parse/src/shared/cover.dart';
import 'package:chengyu_app/capabilities/parse/src/shared/filename.dart';
import 'package:chengyu_app/capabilities/parse/src/shared/naming.dart';
import 'package:chengyu_app/capabilities/parse/src/shared/plan.dart';
import 'package:chengyu_app/capabilities/parse/src/shared/probe.dart';
import 'package:chengyu_app/capabilities/parse/src/shared/quality.dart';
import 'package:chengyu_app/capabilities/parse/src/shared/third_party.dart';

import 'test_support.dart';

void main() {
  group('文件名模板', () {
    const fields = FileNameFields(
      title: '测试标题',
      author: '作者甲',
      platform: '抖音',
      kind: '视频',
      index: 1,
      label: '1080p',
      resolution: '1080×1920',
      date: '20261204',
      time: '153000',
      pubdate: '20261120',
      pubtime: '090000',
    );

    test('UTF-8 字节计数', () {
      expect(byteLength('abc'), 3);
      expect(byteLength('测试'), 6);
      expect(byteLength('🎬🌈'), 8);
      expect(byteLength('a测🎬b'), 9);
      expect(byteLength(''), 0);
      expect(truncateUtf8('a测🎬b', 5), 'a测');
    });

    test('默认模板与图片 / 实况模板', () {
      expect(
        renderFileNameBase(defaultFileNameTemplates.video, fields),
        '抖音_作者甲_测试标题_20261120_1080×1920',
      );
      expect(
        renderFileNameBase(
          defaultFileNameTemplates.images,
          fields.copyWith(kind: '图文'),
        ),
        '抖音_作者甲_测试标题_20261120_1080×1920_1',
      );
      expect(
        renderFileNameBase(
          defaultFileNameTemplates.live,
          fields.copyWith(kind: '实况'),
        ),
        '抖音_作者甲_测试标题_20261120_1080×1920_live1',
      );
    });

    test('空字段与超长标题', () {
      expect(
        renderFileNameBase(
          defaultFileNameTemplates.video,
          const FileNameFields(
            title: '测试标题',
            author: '',
            platform: '抖音',
            kind: '视频',
            pubdate: '',
            resolution: '',
          ),
        ),
        '抖音_测试标题',
      );
      final base = renderFileNameBase(
        defaultFileNameTemplates.video,
        fields.copyWith(title: '超长标题' * 60),
      );
      expect(byteLength(base), lessThanOrEqualTo(maxFileBaseBytes));
      expect(base, startsWith('抖音_作者甲_'));
      expect(base, endsWith('_20261120_1080×1920'));
    });

    test('超长标题按扩展名预留预算，保留序号与封面后缀', () {
      final coverBase = renderCoverFileNameBase(
        fields.copyWith(title: '超长标题' * 60),
      );
      expect(byteLength(coverBase), lessThanOrEqualTo(maxFileBaseBytes - 7));
      expect(coverBase, endsWith('_20261120'));
      final imageBase = renderFileNameBase(
        defaultFileNameTemplates.images,
        fields.copyWith(kind: '图文', title: '超长标题' * 60),
        maxBytes: maxFileBaseBytes - '.jpg'.length,
      );
      expect(
        byteLength(imageBase),
        lessThanOrEqualTo(maxFileBaseBytes - '.jpg'.length),
      );
      expect(imageBase, endsWith('_20261120_1080×1920_1'));
    });

    test('非法字符、未知字段与默认封面名', () {
      expect(
        renderFileNameBase(
          '{title}_{author}',
          fields.copyWith(title: 'a/b:c*d?', author: ' 作者甲 '),
        ),
        'a b c d_作者甲',
      );
      expect(
        () => validateTemplateString('{title}_{unknown}'),
        throwsA(isA<ParseAppError>()),
      );
      expect(
        () => validateTemplateString('   '),
        throwsA(isA<ParseAppError>()),
      );
      expect(
        () => validateTemplateString('{title'),
        throwsA(isA<ParseAppError>()),
      );
      expect(
        validateFileNameTemplates(null).video,
        defaultFileNameTemplates.video,
      );
      expect(validateFileNameTemplates({'video': '{title}'}).video, '{title}');
      expect(
        () => validateFileNameTemplates('bad'),
        throwsA(isA<ParseAppError>()),
      );
      expect(renderCoverFileNameBase(fields), '抖音_作者甲_测试标题_20261120');
      final parts = dateTimeParts(
        DateTime(2026, 12, 4, 15, 30).millisecondsSinceEpoch,
      );
      expect(parts.date, '20261204');
      expect(parts.time, '153000');
    });
  });

  group('画质与编码', () {
    test('短边、范围与上限筛选', () {
      expect(shortSide(width: 1920, height: 1080), 1080);
      expect(shortSide(width: 1080, height: 1920), 1080);
      expect(shortSide(width: 0, height: 1280), 1280);
      final items = [
        (width: 3840, height: 2160),
        (width: 1080, height: 1920),
        (width: 720, height: 1280),
      ];
      expect(qualityRange(items), (min: 720, max: 2160));
      expect(qualityRange(const []), null);
      final filtered = filterByMaxHeight(items, 1080, (item) => item);
      expect(filtered, [items[1], items[2]]);
      final fallback = filterByMaxHeight(items, 200, (item) => item);
      expect(fallback, [items[2]]);
    });

    test('编码优先级', () {
      expect(codecRank('avc1.640028') < codecRank('hev1.1.6'), true);
      expect(codecRank('HEVC') < codecRank('av01.0.08M'), true);
      expect(codecRank('vp9') < codecRank('vp8'), true);
      expect(codecRank(null), 5);
      expect(bilibiliCodecRank(7), 0);
      expect(bilibiliCodecRank(12), 1);
      expect(bilibiliCodecRank(13), 2);
      expect(bilibiliCodecRank(99), 5);
    });
  });

  group('封面、命名与计划映射', () {
    ResolvedMedia sample() => ResolvedMedia(
      platform: 'douyin',
      kind: 'video',
      title: '计划视频',
      author: '作者',
      publishedAt: DateTime.utc(2026, 12, 6).millisecondsSinceEpoch,
      cover: 'https://cdn.example.com/cover.jpg',
      items: [
        MediaSource(
          index: 0,
          kind: MediaKind.video,
          label: '1080p',
          fileNameBase: 'base',
          source: 'video-id',
          direct: DirectInfo(
            openUrl: 'https://cdn.example.com/play',
            fetchUrl: 'https://cdn.example.com/video.mp4',
            size: 2048,
          ),
        ),
        MediaSource(
          index: 1,
          kind: MediaKind.audio,
          label: extractedAudioLabel,
          fileNameBase: 'base_音频',
          source: 'video-id',
          extractFromBase: 'base',
          direct: DirectInfo(reason: 'AUDIO_REQUIRES_FFMPEG'),
        ),
      ],
    );

    test('封面候选顺序与白名单', () {
      final candidates = buildCoverCandidates(
        sample(),
        'cover',
        (host) => host.endsWith('.douyinpic.com'),
        options: const CoverCandidateOptions(
          origins: ['https://p3.douyinpic.com/origin.webp'],
          thumb: 'https://p3.douyinpic.com/thumb.webp',
        ),
      );
      expect(candidates.map((item) => item.kind), ['origin', 'frame', 'thumb']);
      final images = ResolvedMedia(
        platform: 'douyin',
        kind: 'images',
        title: '图文',
        items: const [],
      );
      expect(buildCoverCandidates(images, 'cover', (_) => true), isEmpty);
    });

    test('默认模板生成文件名、封面名与 MediaPlan', () {
      final resolved = sample();
      final names = nameMediaAssets(
        resolved,
        defaultFileNameTemplates,
        now: DateTime(2026, 12, 15, 12, 0, 0),
      );
      expect(names.names[0], '抖音_作者_计划视频_20261206.mp4');
      expect(names.names[1], '抖音_作者_计划视频_20261206_音频.m4a');
      expect(names.coverFileName, '抖音_作者_计划视频_20261206_封面.jpg');
      final host = testHost(
        FakeTransport((request) async => jsonResponse(request.url, {})),
      );
      final plan = toMediaPlan(
        resolved,
        defaultFileNameTemplates,
        host,
        now: DateTime(2026, 12, 15, 12, 0, 0),
      );
      expect(plan['planVersion'], 1);
      expect(plan['format'], 'progressive');
      expect(plan['requiresMerge'], false);
      final assets = plan['assets'] as List;
      expect((assets[0] as Map)['url'], 'https://cdn.example.com/video.mp4');
      expect((assets[0] as Map)['hasAudio'], true);
      expect((assets[0] as Map).containsKey('headers'), false);
      expect((assets[1] as Map)['url'], null);
      expect((assets[1] as Map)['extractFromIndex'], 0);
      expect((assets[1] as Map).containsKey('unavailableReason'), false);
    });

    test('B 站 DASH 带 Referer 并标记合流', () {
      final resolved = ResolvedMedia(
        platform: 'bilibili',
        kind: 'video',
        title: 'DASH 视频',
        items: [
          MediaSource(
            index: 0,
            kind: MediaKind.video,
            label: '1920×1080',
            fileNameBase: 'base',
            source: 'https://cdn.example.com/video.m4s',
            fallbackSources: const ['https://cdn2.example.com/video.m4s'],
            audioSource: 'https://cdn.example.com/audio.m4s',
          ),
          MediaSource(
            index: 1,
            kind: MediaKind.audio,
            label: directAudioLabel,
            fileNameBase: 'base_音频',
            source: 'https://cdn.example.com/audio.m4s',
            audioDirect: true,
          ),
        ],
      );
      final host = testHost(
        FakeTransport((request) async => jsonResponse(request.url, {})),
      );
      final plan = toMediaPlan(
        resolved,
        defaultFileNameTemplates,
        host,
        now: DateTime(2026, 12, 15),
      );
      expect(plan['format'], 'dash');
      expect(plan['requiresMerge'], true);
      final assets = plan['assets'] as List;
      final video = assets[0] as Map;
      expect(video['hasAudio'], false);
      expect((video['headers'] as Map)['referer'], 'https://www.bilibili.com/');
      expect((video['headers'] as Map)['user-agent'], host.bilibiliUserAgent);
      expect((assets[1] as Map).containsKey('extractFromIndex'), false);
    });

    test('超长标题的多张同分辨率图片保留序号且不重名', () {
      final resolved = ResolvedMedia(
        platform: 'douyin',
        kind: 'images',
        title: '西安出发岗什卡3天2夜，打卡人生第一座雪。' * 30,
        author: '小驴爱旅游',
        publishedAt: DateTime.utc(2026, 12, 17).millisecondsSinceEpoch,
        cover: 'https://cdn.example.com/cover.jpg',
        items: [
          for (var i = 0; i < 4; i += 1)
            MediaSource(
              index: i,
              kind: MediaKind.image,
              label: '1344×1792',
              fileNameBase: 'image_${i + 1}',
              source: 'https://cdn.example.com/${i + 1}.jpg',
            ),
        ],
      );
      final named = nameMediaAssets(
        resolved,
        defaultFileNameTemplates,
        now: DateTime(2026, 12, 19, 12),
      );
      final names = [for (var i = 0; i < 4; i += 1) named.names[i]!];
      expect(names.toSet(), hasLength(4));
      for (var i = 0; i < names.length; i += 1) {
        expect(byteLength(names[i]), lessThanOrEqualTo(maxFileBaseBytes));
        expect(names[i], endsWith('_1344×1792_${i + 1}.jpg'));
      }
      expect(named.coverFileName, isNotNull);
      expect(
        byteLength(named.coverFileName!),
        lessThanOrEqualTo(maxFileBaseBytes),
      );
      expect(named.coverFileName, endsWith('_封面.jpg'));
    });

    test('自定义模板缺少序号时自动去重', () {
      final resolved = ResolvedMedia(
        platform: 'douyin',
        kind: 'images',
        title: '重复图片',
        items: [
          for (var i = 0; i < 3; i += 1)
            MediaSource(
              index: i,
              kind: MediaKind.image,
              label: '1080×1920',
              fileNameBase: 'image_${i + 1}',
              source: 'https://cdn.example.com/${i + 1}.jpg',
            ),
        ],
      );
      final named = nameMediaAssets(
        resolved,
        defaultFileNameTemplates.copyWith(images: '{title}'),
        now: DateTime(2026, 12, 19, 12),
      );
      expect(
        [named.names[0], named.names[1], named.names[2]],
        ['重复图片.jpg', '重复图片_2.jpg', '重复图片_3.jpg'],
      );
    });

    test('超长标题的视频与抽轨音频保留后缀', () {
      final resolved = ResolvedMedia(
        platform: 'douyin',
        kind: 'video',
        title: '超长标题' * 60,
        author: '作者',
        publishedAt: DateTime.utc(2026, 12, 17).millisecondsSinceEpoch,
        cover: 'https://cdn.example.com/cover.jpg',
        items: [
          MediaSource(
            index: 0,
            kind: MediaKind.video,
            label: '1080×1920',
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
      final named = nameMediaAssets(
        resolved,
        defaultFileNameTemplates,
        now: DateTime(2026, 12, 19, 12),
      );
      expect(named.names[0], endsWith('_1080×1920.mp4'));
      expect(byteLength(named.names[0]!), lessThanOrEqualTo(maxFileBaseBytes));
      expect(named.names[1], endsWith('_音频.m4a'));
      expect(byteLength(named.names[1]!), lessThanOrEqualTo(maxFileBaseBytes));
      expect(named.coverFileName, endsWith('_封面.jpg'));
    });

    test('图文 archiveBase 与实况追加', () {
      final items = [
        MediaSource(
          index: 0,
          kind: MediaKind.image,
          label: '1080×1920',
          fileNameBase: 'base_1',
          source: 'https://cdn.example.com/1.jpg',
        ),
      ];
      final motionMs = appendLiveMedia(items, const [
        LiveMotionSource(
          source: 'https://x/1.mp4',
          label: '实况动图 1',
          durationMs: 2200,
        ),
      ], 'douyin_1');
      expect(motionMs, 2200);
      expect(items[1].kind, MediaKind.video);
      expect(items[1].fileNameBase, 'douyin_1_live1');
      expect(items[2].extractFromBase, 'douyin_1_live1');
    });
  });

  test('第三方地址提取与 host 解析', () {
    expect(hostOf('https://api.example.com/parse'), 'api.example.com');
    expect(hostOf('not a url'), null);
    expect(
      extractThirdPartyVideoUrl({
        'data': {
          'cover': 'https://img.example.com/a.webp',
          'video_url': 'https://cdn.example.com/live.mp4',
        },
      }),
      'https://cdn.example.com/live.mp4',
    );
    expect(
      extractThirdPartyVideoUrl({
        'urls': [
          'https://cdn.example.com/a.mp4',
          'https://img.example.com/a.jpg',
        ],
      }),
      'https://cdn.example.com/a.mp4',
    );
    expect(extractThirdPartyVideoUrl({'text': 'no url here'}), null);
  });

  test('Range 大小解析与并发限制', () async {
    final host = testHost(
      FakeTransport((request) async => jsonResponse(request.url, {})),
    );
    expect(
      parseTotalSize(
        HostResponse(
          status: 206,
          url: 'x',
          headers: const {'content-range': 'bytes 0-0/2486698'},
        ),
      ),
      2486698,
    );
    expect(
      parseTotalSize(
        HostResponse(
          status: 200,
          url: 'x',
          headers: const {'content-length': '908302'},
        ),
      ),
      908302,
    );
    expect(
      parseTotalSize(HostResponse(status: 200, url: 'x', headers: const {})),
      null,
    );
    expect(host.userAgent.isNotEmpty, true);

    var active = 0;
    var peak = 0;
    final results = await mapLimit([1, 2, 3, 4, 5], 2, (value, _) async {
      active += 1;
      if (active > peak) peak = active;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      active -= 1;
      return value * 2;
    });
    expect(results, [2, 4, 6, 8, 10]);
    expect(peak, lessThanOrEqualTo(2));
  });
}
