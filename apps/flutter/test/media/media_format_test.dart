import 'package:flutter_test/flutter_test.dart';
import 'package:toolbox_app/core/media/plan.dart';
import 'package:toolbox_app/features/media/media_format.dart';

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

  test('DASH 默认只勾选视频，音频是额外下载项', () {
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
  });

  test('超过 2 个下载项才放进同名文件夹', () {
    expect(shouldSaveAsFolder(2), isFalse);
    expect(shouldSaveAsFolder(3), isTrue);
  });
}
