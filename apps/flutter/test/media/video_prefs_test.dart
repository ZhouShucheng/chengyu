import 'package:chengyu_app/capabilities/playback/playback.dart';
import 'package:chengyu_app/features/video/session/video_models.dart';
import 'package:chengyu_app/features/video/session/video_prefs_controller.dart';
import 'package:chengyu_app/features/video/session/video_stores.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('视频偏好默认铺满并写入 v3', () {
    const prefs = VideoPrefs();
    expect(prefs.fit, VideoFitMode.cover);
    final json = prefs.toJson();
    expect(json['version'], VideoPrefs.currentVersion);
    expect(json['fit'], 'cover');
  });

  test('「更多」工具页签默认播放并持久化，未知值回退播放', () {
    const defaults = VideoPrefs();
    expect(defaults.moreToolsTab, VideoMoreTab.play);
    final saved = defaults.copyWith(moreToolsTab: VideoMoreTab.tools);
    final parsed = VideoPrefs.fromJson(saved.toJson());
    expect(parsed.moreToolsTab, VideoMoreTab.tools);
    final legacy = VideoPrefs.fromJson({'version': 3});
    expect(legacy.moreToolsTab, VideoMoreTab.play);
    final unknown = VideoPrefs.fromJson({
      'version': 3,
      'moreToolsTab': 'unknown',
    });
    expect(unknown.moreToolsTab, VideoMoreTab.play);

    final sink = MemoryVideoPrefsSink();
    final controller = VideoPrefsController(sink: sink);
    controller.setMoreToolsTab(VideoMoreTab.picture);
    expect(controller.moreToolsTab, VideoMoreTab.picture);
    expect(sink.prefs.moreToolsTab, VideoMoreTab.picture);
    addTearDown(controller.dispose);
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
  _phase3PrefsTests();
}

void _phase3PrefsTests() {
  test('v3 新字段默认值：手势 / HUD / 播放模式 / 后台播放 / 字幕样式 / 在线字幕', () {
    const prefs = VideoPrefs();
    expect(prefs.gesture.leftAction, VideoDoubleTapAction.seekBackward);
    expect(prefs.gesture.centerAction, VideoDoubleTapAction.togglePlay);
    expect(prefs.gesture.rightAction, VideoDoubleTapAction.seekForward);
    expect(prefs.gesture.seekSeconds, 10);
    expect(prefs.gesture.longPressVariableSpeed, isTrue);
    expect(prefs.gesture.longPressMinSpeed, 0.2);
    expect(prefs.gesture.longPressMaxSpeed, 4.0);
    expect(prefs.hud.topRight, isEmpty);
    expect(prefs.hud.bottomRight, isEmpty);
    expect(prefs.hud.menu, VideoHudArrangement.defaultMenu);
    expect(prefs.hud.menu, containsAll(VideoHudControl.values));
    expect(prefs.hud.hidden, isEmpty);
    expect(prefs.playbackMode, VideoPlaybackMode.sequence);
    expect(prefs.backgroundPlayback, isFalse);
    expect(prefs.subtitleOptions, const VideoSubtitleStyleSettings());
    expect(prefs.onlineSubtitles.preferredLanguage, 'zh');
    expect(prefs.onlineSubtitles.customSourceUrl, isEmpty);
    expect(prefs.customFilterPresets, isEmpty);
    expect(prefs.customEqualizerPresets, isEmpty);
  });

  test('v2 读取补齐 HUD 新控件到更多菜单，并丢弃未知 / 重复控件', () {
    final prefs = VideoPrefs.fromJson({
      'version': 2,
      'sourceId': 'local',
      'speed': 1,
      'fit': 'cover',
      'sleepTimerMinutes': 0,
      'hud': {
        'topRight': ['screenshot', 'unknown', 'screenshot'],
        'bottomRight': ['playbackMode'],
        'menu': ['speed', 'quality', 'screenshot'],
        'hidden': ['fit'],
      },
    });
    expect(prefs.hud.topRight, [VideoHudControl.screenshot]);
    expect(prefs.hud.bottomRight, [VideoHudControl.playbackMode]);
    expect(prefs.hud.hidden, [VideoHudControl.fit]);
    expect(prefs.hud.menu.take(2), [
      VideoHudControl.speed,
      VideoHudControl.quality,
    ]);
    expect(
      prefs.hud.menu,
      containsAll([
        VideoHudControl.chapters,
        VideoHudControl.onlineSubtitles,
        VideoHudControl.hudLayout,
        VideoHudControl.settingsBackup,
      ]),
    );
    final all = [
      ...prefs.hud.topRight,
      ...prefs.hud.bottomRight,
      ...prefs.hud.menu,
      ...prefs.hud.hidden,
    ];
    expect(all.toSet().length, VideoHudControl.values.length);
  });

  test('v3 新设置持久化往返，非法值被夹紧 / 过滤', () {
    final prefs = VideoPrefs.fromJson({
      'version': 3,
      'sourceId': 'hongguo',
      'speed': 2,
      'fit': 'stretch',
      'sleepTimerMinutes': 15,
      'muted': true,
      'subtitleOptions': {
        'color': 'yellow',
        'outlineWidth': 9,
        'shadowOpacity': 0.4,
        'bottomOffset': 24,
        'scale': 1.25,
        'bold': true,
        'fontFamily': ' video_sub_demo ',
        'delayMs': -800,
        'speed': 1.1,
        'encoding': 'gb18030',
      },
      'gesture': {
        'leftAction': 'togglePlay',
        'centerAction': 'none',
        'rightAction': 'seekBackward',
        'seekSeconds': 15,
        'longPressVariableSpeed': false,
        'longPressMinSpeed': 0.5,
        'longPressMaxSpeed': 3.0,
      },
      'hud': {
        'topRight': ['screenshot'],
        'bottomRight': ['playbackMode'],
        'menu': ['speed'],
        'hidden': ['filter'],
      },
      'playbackMode': 'shuffle',
      'backgroundPlayback': true,
      'customFilterPresets': [
        {
          'id': 'filter-1',
          'label': 'my',
          'settings': {'brightness': 0.2, 'hue': 0.1, 'sharpen': 0.4},
        },
        {'id': '', 'label': 'bad'},
      ],
      'customEqualizerPresets': [
        {
          'id': 'eq-1',
          'label': 'rock',
          'bands': [2, -2, 0.5],
        },
      ],
      'onlineSubtitles': {
        'preferredLanguage': 'en',
        'openSubtitlesEnabled': false,
        'customSourceName': 'My Source',
        'customSourceUrl': 'http://insecure.example/sub.json',
      },
    });
    expect(prefs.subtitleOptions.color, VideoSubtitleColor.yellow);
    expect(prefs.subtitleOptions.outlineWidth, 4);
    expect(prefs.subtitleOptions.shadowOpacity, 0.4);
    expect(prefs.subtitleOptions.bottomOffset, 24);
    expect(prefs.subtitleOptions.scale, 1.25);
    expect(prefs.subtitleOptions.bold, isTrue);
    expect(prefs.subtitleOptions.fontFamily, 'video_sub_demo');
    expect(prefs.subtitleOptions.delayMs, -800);
    expect(prefs.subtitleOptions.speed, 1.1);
    expect(prefs.subtitleOptions.encoding, VideoSubtitleEncoding.gb18030);
    expect(prefs.gesture.leftAction, VideoDoubleTapAction.togglePlay);
    expect(prefs.gesture.centerAction, VideoDoubleTapAction.none);
    expect(prefs.gesture.rightAction, VideoDoubleTapAction.seekBackward);
    expect(prefs.gesture.seekSeconds, 15);
    expect(prefs.gesture.longPressVariableSpeed, isFalse);
    expect(prefs.gesture.longPressMinSpeed, 0.5);
    expect(prefs.gesture.longPressMaxSpeed, 3.0);
    expect(prefs.playbackMode, VideoPlaybackMode.shuffle);
    expect(prefs.backgroundPlayback, isTrue);
    expect(prefs.customFilterPresets.single.id, 'filter-1');
    expect(prefs.customFilterPresets.single.settings.hue, 0.1);
    expect(prefs.customEqualizerPresets.single.bands, [1, -1, 0.5, 0, 0]);
    expect(prefs.onlineSubtitles.preferredLanguage, 'en');
    expect(prefs.onlineSubtitles.openSubtitlesEnabled, isFalse);
    expect(prefs.onlineSubtitles.customSourceName, 'My Source');
    expect(prefs.onlineSubtitles.customSourceUrl, isEmpty);

    final encoded = prefs.toJson();
    final decoded = VideoPrefs.fromJson(encoded);
    expect(decoded.gesture, prefs.gesture);
    expect(decoded.hud, prefs.hud);
    expect(decoded.playbackMode, VideoPlaybackMode.shuffle);
    expect(decoded.backgroundPlayback, isTrue);
    expect(decoded.subtitleOptions, prefs.subtitleOptions);
    expect(decoded.customFilterPresets.single.label, 'my');
    expect(decoded.customEqualizerPresets.single.label, 'rock');
    expect(encoded['version'], 3);
  });

  test('手势范围与秒数夹紧，HUD 移动、排序与重置', () {
    final gesture = const VideoGestureSettings().copyWith(
      seekSeconds: 0,
      longPressMinSpeed: 3,
      longPressMaxSpeed: 0.5,
    );
    expect(gesture.seekSeconds, 1);
    expect(gesture.longPressMinSpeed, 2.0);
    expect(gesture.longPressMaxSpeed, 2.0);

    var hud = VideoHudArrangement.defaults;
    hud = hud.moveTo(VideoHudControl.screenshot, VideoHudSlot.topRight);
    expect(hud.topRight, [VideoHudControl.screenshot]);
    expect(hud.menu, isNot(contains(VideoHudControl.screenshot)));
    hud = hud.moveTo(VideoHudControl.playbackMode, VideoHudSlot.topRight);
    expect(hud.topRight, [
      VideoHudControl.screenshot,
      VideoHudControl.playbackMode,
    ]);
    hud = hud.reorder(VideoHudSlot.topRight, VideoHudControl.playbackMode, -1);
    expect(hud.topRight, [
      VideoHudControl.playbackMode,
      VideoHudControl.screenshot,
    ]);
    expect(
      hud.reorder(VideoHudSlot.topRight, VideoHudControl.playbackMode, -1),
      hud,
    );
    expect(
      hud.moveTo(VideoHudControl.playbackMode, VideoHudSlot.topRight),
      hud,
    );
    hud = hud.moveTo(VideoHudControl.speed, VideoHudSlot.hidden);
    expect(hud.hidden, [VideoHudControl.speed]);
    expect(VideoHudArrangement.fromJson(hud.toJson()), hud);
  });

  test('偏好控制器支持预设保存 / 覆盖 / 删除与整体替换', () async {
    final sink = MemoryVideoPrefsSink();
    final controller = VideoPrefsController(sink: sink);
    addTearDown(controller.dispose);
    controller.saveFilterPreset(' 夜景 ', const VideoFilterSettings(gamma: 0.3));
    controller.saveFilterPreset('夜景', const VideoFilterSettings(gamma: 0.4));
    expect(controller.customFilterPresets, hasLength(1));
    expect(controller.customFilterPresets.single.settings.gamma, 0.4);
    final filterId = controller.customFilterPresets.single.id;
    controller.deleteFilterPreset(filterId);
    expect(controller.customFilterPresets, isEmpty);

    controller.saveEqualizerPreset('我的', const [0.5, -0.5, 2]);
    expect(controller.customEqualizerPresets.single.bands, [
      0.5,
      -0.5,
      1,
      0,
      0,
    ]);
    final eqId = controller.customEqualizerPresets.single.id;
    controller.deleteEqualizerPreset('missing');
    expect(controller.customEqualizerPresets, hasLength(1));
    controller.deleteEqualizerPreset(eqId);
    expect(controller.customEqualizerPresets, isEmpty);

    controller.setHud(
      controller.hud.moveTo(VideoHudControl.screenshot, VideoHudSlot.topRight),
    );
    expect(controller.hud.topRight, [VideoHudControl.screenshot]);
    controller.resetHud();
    expect(controller.hud, VideoHudArrangement.defaults);

    controller.replace(
      const VideoPrefs(
        playbackMode: VideoPlaybackMode.singleLoop,
        backgroundPlayback: true,
        gesture: VideoGestureSettings(seekSeconds: 30),
      ),
    );
    expect(controller.playbackMode, VideoPlaybackMode.singleLoop);
    expect(controller.backgroundPlayback, isTrue);
    expect(controller.gesture.seekSeconds, 30);
    expect(sink.prefs.playbackMode, VideoPlaybackMode.singleLoop);
  });

  test('扩展滤镜数值夹紧与相等比较', () {
    const filter = VideoFilterSettings(hue: 0.2, gamma: -0.3, sharpen: 0.4);
    expect(filter.isDefault, isFalse);
    expect(filter.copyWith(sharpen: 5).sharpen, 1);
    expect(filter.copyWith(gamma: -5).gamma, -1);
    expect(VideoFilterSettings.fromJson(filter.toJson()), filter);
    expect(const VideoFilterSettings(brightness: 0.1).isDefault, isFalse);
  });
}
