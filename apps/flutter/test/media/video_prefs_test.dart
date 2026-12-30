import 'package:chengyu_app/capabilities/playback/playback.dart';
import 'package:chengyu_app/features/video/session/video_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('视频偏好默认铺满并写入 v2', () {
    const prefs = VideoPrefs();
    expect(prefs.fit, VideoFitMode.cover);
    final json = prefs.toJson();
    expect(json['version'], VideoPrefs.currentVersion);
    expect(json['fit'], 'cover');
  });

  test('旧版 v1 默认的适应读取时迁移为铺满，其它偏好保留', () {
    final prefs = VideoPrefs.fromJson({
      'version': 1,
      'sourceId': 'local',
      'speed': 1.25,
      'fit': 'contain',
      'sleepTimerMinutes': 30,
    });
    expect(prefs.fit, VideoFitMode.cover);
    expect(prefs.sourceId, 'local');
    expect(prefs.speed, 1.25);
    expect(prefs.sleepTimerMinutes, 30);
  });

  test('v2 手动选择的适应会保留，拉伸也不受影响', () {
    final contain = VideoPrefs.fromJson({
      'version': VideoPrefs.currentVersion,
      'fit': 'contain',
      'sourceId': 'local',
      'speed': 1,
      'sleepTimerMinutes': 0,
    });
    expect(contain.fit, VideoFitMode.contain);
    final stretch = VideoPrefs.fromJson({
      'version': 1,
      'fit': 'stretch',
      'sourceId': 'local',
      'speed': 1,
      'sleepTimerMinutes': 0,
    });
    expect(stretch.fit, VideoFitMode.stretch);
  });

  test('静音 / 镜像 / 氛围模式默认关闭并随偏好持久化', () {
    const defaults = VideoPrefs();
    expect(defaults.muted, isFalse);
    expect(defaults.mirror, isFalse);
    expect(defaults.ambientMode, isFalse);
    final enabled = defaults.copyWith(
      muted: true,
      mirror: true,
      ambientMode: true,
    );
    final parsed = VideoPrefs.fromJson(enabled.toJson());
    expect(parsed.muted, isTrue);
    expect(parsed.mirror, isTrue);
    expect(parsed.ambientMode, isTrue);
    final legacy = VideoPrefs.fromJson({
      'version': 1,
      'sourceId': 'local',
      'speed': 1,
      'fit': 'contain',
      'sleepTimerMinutes': 15,
    });
    expect(legacy.muted, isFalse);
    expect(legacy.mirror, isFalse);
    expect(legacy.ambientMode, isFalse);
  });

  test('字幕样式 / 字号 / 滤镜 / 均衡器 / 解码器偏好持久化', () {
    const defaults = VideoPrefs();
    expect(defaults.subtitleSize, VideoSubtitleSize.medium);
    expect(defaults.subtitleStyle, VideoSubtitleStyle.outline);
    expect(defaults.videoFilter, VideoFilterSettings.neutral);
    expect(defaults.equalizer.enabled, isFalse);
    expect(defaults.equalizer.bands, [0, 0, 0, 0, 0]);
    expect(defaults.decoderPreference, VideoDecoderPreference.auto);

    final configured = defaults.copyWith(
      subtitleSize: VideoSubtitleSize.large,
      subtitleStyle: VideoSubtitleStyle.box,
      videoFilter: const VideoFilterSettings(
        brightness: 0.25,
        contrast: -0.1,
        saturation: 0.4,
      ),
      equalizer: const VideoEqualizerSettings(
        enabled: true,
        bands: [0.5, -0.25, 0, 0.1, -0.4],
      ),
      decoderPreference: VideoDecoderPreference.software,
    );
    final parsed = VideoPrefs.fromJson(configured.toJson());
    expect(parsed.subtitleSize, VideoSubtitleSize.large);
    expect(parsed.subtitleStyle, VideoSubtitleStyle.box);
    expect(
      parsed.videoFilter,
      const VideoFilterSettings(
        brightness: 0.25,
        contrast: -0.1,
        saturation: 0.4,
      ),
    );
    expect(parsed.equalizer.enabled, isTrue);
    expect(parsed.equalizer.bands, [0.5, -0.25, 0, 0.1, -0.4]);
    expect(parsed.decoderPreference, VideoDecoderPreference.software);
  });

  test('旧偏好缺少新字段时回退默认值，异常值被夹紧', () {
    final legacy = VideoPrefs.fromJson({
      'version': 2,
      'sourceId': 'local',
      'speed': 1,
      'fit': 'contain',
      'sleepTimerMinutes': 0,
      'muted': true,
      'subtitleSize': 'huge',
      'subtitleStyle': 'glass',
      'videoFilter': {'brightness': 9, 'contrast': 'x', 'saturation': -9},
      'equalizer': {
        'enabled': true,
        'bands': [-5, 5, 0.2],
      },
      'decoderPreference': 'npu',
    });
    expect(legacy.muted, isTrue);
    expect(legacy.subtitleSize, VideoSubtitleSize.medium);
    expect(legacy.subtitleStyle, VideoSubtitleStyle.outline);
    expect(
      legacy.videoFilter,
      const VideoFilterSettings(brightness: 1, contrast: 0, saturation: -1),
    );
    expect(legacy.equalizer.enabled, isTrue);
    expect(legacy.equalizer.bands, [-1, 1, 0.2, 0, 0]);
    expect(legacy.decoderPreference, VideoDecoderPreference.auto);
  });

  test('滤镜与均衡器值对象夹紧范围并做相等比较', () {
    const neutral = VideoFilterSettings();
    expect(neutral.isDefault, isTrue);
    expect(neutral.copyWith(brightness: 3).brightness, 1);
    expect(
      const VideoFilterSettings(
        brightness: 0.2,
        contrast: 0.1,
        saturation: 0.3,
      ).isDefault,
      isFalse,
    );
    final eq = const VideoEqualizerSettings().copyWith(
      enabled: true,
      bands: [2, -2, 0.5],
    );
    expect(eq.bands, [1, -1, 0.5, 0, 0]);
    expect(
      eq,
      const VideoEqualizerSettings(enabled: true, bands: [1, -1, 0.5, 0, 0]),
    );
  });
}
