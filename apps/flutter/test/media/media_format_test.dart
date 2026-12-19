import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/core/media/plan.dart';
import 'package:chengyu_app/features/media/media_format.dart';

void main() {
  test('下载项说明保持一行', () {
    const video = MediaAsset(
      index: 0,
      role: MediaAssetRole.video,
      label: '1080p',
      fileName: '作品.mp4',
      url: 'https://cdn/video.mp4',
      size: 5 * 1024 * 1024,
      width: 1920,
      height: 1080,
    );
    expect(assetSummary(video), '视频 · 1080p · 5 MB');

    const audio = MediaAsset(
      index: 1,
      role: MediaAssetRole.audio,
      label: '音频（AAC_抽轨）',
      fileName: '作品_音频.m4a',
      extractFromIndex: 0,
      size: 1200 * 1024,
    );
    expect(assetSummary(audio), '音频（AAC_抽轨） · 1.2 MB');

    const cover = MediaAsset(
      index: -1,
      role: MediaAssetRole.image,
      label: '封面',
      fileName: '作品_封面.jpg',
      url: 'https://cdn/cover.jpg',
      size: 600 * 1024,
      width: 1696,
      height: 2560,
    );
    expect(assetSummary(cover), '封面 · 1696×2560 · 600 KB');
  });

  test('封面优先使用服务端生成的文件名', () {
    const plan = MediaPlan(
      platform: 'bilibili',
      kind: MediaPlanKind.video,
      title: '示例',
      format: 'progressive',
      requiresMerge: false,
      authRequired: false,
      notices: [],
      cover: 'https://cdn/cover.jpg',
      coverFileName: 'B站_作者_示例_20261212_封面.jpg',
      assets: [
        MediaAsset(
          index: 0,
          role: MediaAssetRole.video,
          label: '1080p',
          fileName: 'B站_作者_示例_20261212_1080p.mp4',
          url: 'https://cdn/video.mp4',
        ),
      ],
    );

    expect(coverAssetFor(plan)!.fileName, 'B站_作者_示例_20261212_封面.jpg');
  });

  test('封面复用同 URL 图片的尺寸与大小', () {
    const plan = MediaPlan(
      platform: 'douyin',
      kind: MediaPlanKind.images,
      title: '示例',
      format: 'image',
      requiresMerge: false,
      authRequired: false,
      notices: [],
      cover: 'https://cdn/1.jpg',
      assets: [
        MediaAsset(
          index: 0,
          role: MediaAssetRole.image,
          label: '1696×2560',
          fileName: '示例_1.jpg',
          url: 'https://cdn/1.jpg',
          size: 600 * 1024,
          width: 1696,
          height: 2560,
        ),
      ],
    );

    final cover = coverAssetFor(plan)!;
    expect(cover.size, 600 * 1024);
    expect(cover.width, 1696);
    expect(cover.height, 2560);
    expect(assetSummary(cover), '封面 · 1696×2560 · 600 KB');
  });

  test('图文计划同样提供音频下载项', () {
    const plan = MediaPlan(
      platform: 'douyin',
      kind: MediaPlanKind.images,
      title: '示例',
      format: 'image',
      requiresMerge: false,
      authRequired: false,
      notices: [],
      assets: [
        MediaAsset(
          index: 0,
          role: MediaAssetRole.image,
          label: '1080×1440',
          fileName: '示例_1.jpg',
          url: 'https://cdn/1.jpg',
        ),
        MediaAsset(
          index: 1,
          role: MediaAssetRole.audio,
          label: '音频（AAC）',
          fileName: '示例.m4a',
          url: 'https://cdn/audio.m4a',
        ),
        MediaAsset(
          index: 2,
          role: MediaAssetRole.audio,
          label: '音频（AAC_抽轨）',
          fileName: '示例_音频.m4a',
          extractFromIndex: 0,
        ),
      ],
    );

    expect(selectableAssets(plan, audioExtraction: false).map((a) => a.index), [
      0,
      1,
    ]);
    expect(selectableAssets(plan, audioExtraction: true).map((a) => a.index), [
      0,
      1,
      2,
    ]);
    expect(defaultSelection(plan), {0});
  });

  test('抽轨音频只在支持 ffmpeg 时可勾选', () {
    const plan = MediaPlan(
      platform: 'douyin',
      kind: MediaPlanKind.video,
      title: '示例',
      format: 'progressive',
      requiresMerge: false,
      authRequired: false,
      notices: [],
      assets: [
        MediaAsset(
          index: 0,
          role: MediaAssetRole.video,
          label: '1080p',
          fileName: '示例.mp4',
          url: 'https://cdn/video.mp4',
        ),
        MediaAsset(
          index: 1,
          role: MediaAssetRole.audio,
          label: '音频（AAC_抽轨）',
          fileName: '示例_音频.m4a',
          extractFromIndex: 0,
        ),
      ],
    );

    expect(selectableAssets(plan, audioExtraction: false).map((a) => a.index), [
      0,
    ]);
    expect(selectableAssets(plan, audioExtraction: true).map((a) => a.index), [
      0,
      1,
    ]);
  });

  test('默认勾选视频与图片，音频下载项默认不勾选但仍有最佳格式', () {
    const plan = MediaPlan(
      platform: 'bilibili',
      kind: MediaPlanKind.video,
      title: '示例',
      format: 'dash',
      requiresMerge: true,
      authRequired: false,
      notices: [],
      assets: [
        MediaAsset(
          index: 0,
          role: MediaAssetRole.video,
          label: '1920×1080',
          fileName: '示例.mp4',
          url: 'https://cdn/video.m4s',
        ),
        MediaAsset(
          index: 1,
          role: MediaAssetRole.audio,
          label: '音频（AAC）',
          fileName: '示例_音频.m4a',
          url: 'https://cdn/audio.m4s',
        ),
      ],
    );
    expect(defaultSelection(plan), {0});

    const progressive = MediaPlan(
      platform: 'bilibili',
      kind: MediaPlanKind.video,
      title: '示例',
      format: 'progressive',
      requiresMerge: false,
      authRequired: false,
      notices: [],
      assets: [
        MediaAsset(
          index: 0,
          role: MediaAssetRole.video,
          label: '720p',
          fileName: '示例.mp4',
          url: 'https://cdn/video.mp4',
        ),
        MediaAsset(
          index: 1,
          role: MediaAssetRole.audio,
          label: '音频（AAC_抽轨）',
          fileName: '示例_音频.m4a',
          extractFromIndex: 0,
        ),
      ],
    );
    expect(defaultSelection(progressive), {0});
    expect(defaultAudioIndex(progressive, audioExtraction: true), 1);
    expect(defaultAudioIndex(progressive, audioExtraction: false), isNull);
  });

  test('设置画质只决定默认视频档位，卡片可改选其他档位', () {
    const plan = MediaPlan(
      platform: 'bilibili',
      kind: MediaPlanKind.video,
      title: '多档位示例',
      format: 'dash',
      requiresMerge: true,
      authRequired: false,
      notices: [],
      assets: [
        MediaAsset(
          index: 0,
          role: MediaAssetRole.video,
          label: '1920×1080',
          fileName: 'v1080.mp4',
          url: 'https://cdn/1080.m4s',
          width: 1920,
          height: 1080,
          codec: 'avc',
          bitrate: 4000000,
          size: 60000000,
        ),
        MediaAsset(
          index: 1,
          role: MediaAssetRole.video,
          label: '1280×720',
          fileName: 'v720.mp4',
          url: 'https://cdn/720.m4s',
          width: 1280,
          height: 720,
          codec: 'avc',
          bitrate: 1500000,
          size: 20000000,
        ),
        MediaAsset(
          index: 2,
          role: MediaAssetRole.video,
          label: '640×480',
          fileName: 'v480.mp4',
          url: 'https://cdn/480.m4s',
          width: 640,
          height: 480,
          codec: 'avc',
          bitrate: 800000,
          size: 10000000,
        ),
        MediaAsset(
          index: 3,
          role: MediaAssetRole.audio,
          label: '音频（AAC）',
          fileName: 'audio_64.m4a',
          url: 'https://cdn/a64.m4s',
          codec: 'aac',
          bitrate: 64000,
          size: 1000000,
        ),
        MediaAsset(
          index: 4,
          role: MediaAssetRole.audio,
          label: '音频（AAC）',
          fileName: 'audio_192.m4a',
          url: 'https://cdn/a192.m4s',
          codec: 'aac',
          bitrate: 192000,
          size: 2500000,
        ),
      ],
    );
    expect(defaultSelection(plan), {0});
    expect(defaultSelection(plan, maxHeight: 1080), {0});
    expect(defaultSelection(plan, maxHeight: 720), {1});
    expect(defaultSelection(plan, maxHeight: 480), {2});
    expect(defaultSelection(plan, maxHeight: 360), {2});
    expect(defaultVideoIndex(plan, maxHeight: 720), 1);
    expect(defaultAudioIndex(plan, audioExtraction: true), 4);
    expect(audioVariantSummary(plan.assets[4]), 'AAC · 192 kbps');
    expect(videoVariantDetail(plan.assets[0]), 'H.264 · 4 Mbps · 57.2 MB');
  });

  test('同分辨率默认优先 H.264，音频抽轨只在支持提取时可选', () {
    const plan = MediaPlan(
      platform: 'kuaishou',
      kind: MediaPlanKind.video,
      title: '编码示例',
      format: 'progressive',
      requiresMerge: false,
      authRequired: false,
      notices: [],
      assets: [
        MediaAsset(
          index: 0,
          role: MediaAssetRole.video,
          label: '1080p',
          fileName: 'hevc.mp4',
          url: 'https://cdn/hevc.mp4',
          width: 1080,
          height: 1920,
          codec: 'hevc',
        ),
        MediaAsset(
          index: 1,
          role: MediaAssetRole.video,
          label: '1080p',
          fileName: 'avc.mp4',
          url: 'https://cdn/avc.mp4',
          width: 1080,
          height: 1920,
          codec: 'avc',
        ),
        MediaAsset(
          index: 2,
          role: MediaAssetRole.audio,
          label: '音频（AAC_抽轨）',
          fileName: 'audio.m4a',
          extractFromIndex: 0,
          codec: 'aac',
        ),
      ],
    );
    expect(defaultSelection(plan), {1});
    expect(defaultAudioIndex(plan, audioExtraction: true), 2);
    expect(defaultAudioIndex(plan, audioExtraction: false), isNull);
    expect(selectableAudioVariants(plan, audioExtraction: false), isEmpty);
    expect(selectableAudioVariants(plan, audioExtraction: true), hasLength(1));
  });

  test('视频画质 / 音频格式说明与文案', () {
    expect(codecDisplayName('avc1.640028'), 'H.264');
    expect(codecDisplayName('hevc'), 'H.265');
    expect(codecDisplayName('mp4a.40.2'), 'AAC');
    expect(bitrateLabel(4100000), '4.1 Mbps');
    expect(bitrateLabel(162000), '162 kbps');
    expect(bitrateLabel(null), '');
    const video = MediaAsset(
      index: 0,
      role: MediaAssetRole.video,
      label: '1080p',
      fileName: 'v.mp4',
      url: 'https://cdn/v.mp4',
      size: 5 * 1024 * 1024,
      width: 1080,
      height: 1920,
      codec: 'hevc',
      bitrate: 2300000,
    );
    expect(videoVariantTitle(video), '1080p');
    expect(videoVariantDetail(video), 'H.265 · 2.3 Mbps · 5 MB');
    expect(videoVariantSummary(video), '1080p · H.265');
    const audio = MediaAsset(
      index: 1,
      role: MediaAssetRole.audio,
      label: '音频（AAC）',
      fileName: 'a.m4a',
      url: 'https://cdn/a.m4a',
      size: 2 * 1024 * 1024,
      codec: 'aac',
      bitrate: 162000,
    );
    expect(audioVariantTitle(audio), 'AAC');
    expect(audioVariantDetail(audio), '162 kbps · M4A · 2 MB');
    expect(audioVariantSummary(audio), 'AAC · 162 kbps');
  });

  test('超过 2 个下载项才放进同名文件夹', () {
    expect(shouldSaveAsFolder(2), isFalse);
    expect(shouldSaveAsFolder(3), isTrue);
  });

  test('同一批输出文件名重复时追加序号并保留扩展名', () {
    expect(uniqueOutputFileNames(['a.jpg', 'a.jpg', 'a.jpg']), [
      'a.jpg',
      'a_2.jpg',
      'a_3.jpg',
    ]);
    expect(uniqueOutputFileNames(['a.jpg', 'a_2.jpg', 'a.jpg']), [
      'a.jpg',
      'a_2.jpg',
      'a_3.jpg',
    ]);
    expect(uniqueOutputFileNames(['clip', 'clip']), ['clip', 'clip_2']);
  });
}
