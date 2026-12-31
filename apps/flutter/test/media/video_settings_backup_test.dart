import 'dart:convert';

import 'package:chengyu_app/capabilities/playback/playback.dart';
import 'package:chengyu_app/features/video/session/video_models.dart';
import 'package:chengyu_app/features/video/session/video_settings_backup.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/video_fakes.dart';

void main() {
  test('设置备份往返导入手势 / HUD / 播放模式 / 字幕 / 预设，不含凭据字段', () {
    final source = const VideoPrefs(
      playbackMode: VideoPlaybackMode.singleLoop,
      backgroundPlayback: true,
      moreToolsTab: VideoMoreTab.tools,
      videoCacheLimitMb: 5120,
      gesture: VideoGestureSettings(
        leftAction: VideoDoubleTapAction.togglePlay,
        seekSeconds: 30,
        longPressVariableSpeed: false,
        longPressMaxSpeed: 3,
      ),
      hud: VideoHudArrangement(
        topRight: [VideoHudControl.screenshot],
        bottomRight: [VideoHudControl.playbackMode],
        menu: [VideoHudControl.speed, VideoHudControl.quality],
        hidden: [VideoHudControl.filter],
      ),
      subtitleOptions: VideoSubtitleStyleSettings(
        color: VideoSubtitleColor.yellow,
        outlineWidth: 1.5,
        shadowOpacity: 0.4,
        bottomOffset: 12,
        scale: 1.2,
        bold: true,
        fontFamily: 'demo',
        delayMs: -300,
        speed: 1.1,
        encoding: VideoSubtitleEncoding.gb18030,
      ),
      videoFilter: VideoFilterSettings(
        brightness: 0.2,
        hue: 0.1,
        gamma: -0.2,
        sharpen: 0.3,
      ),
      customFilterPresets: [
        VideoFilterPreset(
          id: 'f1',
          label: '夜景',
          settings: VideoFilterSettings(gamma: 0.4),
        ),
      ],
      customEqualizerPresets: [
        VideoEqualizerPreset(id: 'e1', label: '我的', bands: [0.2, 0, 0, 0, 0]),
      ],
      onlineSubtitles: VideoOnlineSubtitleSettings(
        preferredLanguage: 'en',
        customSourceName: 'Source',
        customSourceUrl: 'https://sub.example.com/list',
      ),
    );
    final raw = VideoSettingsBackup.encodeString(source);
    expect(raw, isNot(contains('apiKey')));
    expect(raw, isNot(contains('token')));
    expect(raw, isNot(contains('secret')));
    final result = VideoSettingsBackup.parse(raw);
    expect(result.ok, isTrue);
    expect(result.prefs, isNotNull);
    final restored = result.prefs!;
    expect(restored.playbackMode, VideoPlaybackMode.singleLoop);
    expect(restored.backgroundPlayback, isTrue);
    expect(restored.moreToolsTab, VideoMoreTab.tools);
    expect(restored.videoCacheLimitMb, 5120);
    expect(restored.gesture.leftAction, VideoDoubleTapAction.togglePlay);
    expect(restored.gesture.seekSeconds, 30);
    expect(restored.gesture.longPressVariableSpeed, isFalse);
    expect(restored.hud.topRight, [VideoHudControl.screenshot]);
    expect(restored.hud.hidden, [VideoHudControl.filter]);
    final all = [
      ...restored.hud.topRight,
      ...restored.hud.bottomRight,
      ...restored.hud.menu,
      ...restored.hud.hidden,
    ];
    expect(all.toSet(), VideoHudControl.values.toSet());
    expect(restored.subtitleOptions, source.subtitleOptions);
    expect(restored.videoFilter, source.videoFilter);
    expect(restored.customFilterPresets.single.label, '夜景');
    expect(restored.customEqualizerPresets.single.label, '我的');
    expect(
      restored.onlineSubtitles.customSourceUrl,
      'https://sub.example.com/list',
    );
  });

  test('损坏 / 错误 schema / 版本 / 枚举 / 范围 / 密钥字段备份被拒绝', () {
    final base = VideoSettingsBackup.encode(const VideoPrefs());
    expect(VideoSettingsBackup.parse('{').ok, isFalse);
    expect(
      VideoSettingsBackup.parse(jsonEncode({...base, 'schema': 'other'})).ok,
      isFalse,
    );
    expect(
      VideoSettingsBackup.parse(jsonEncode({...base, 'version': 99})).ok,
      isFalse,
    );
    expect(
      VideoSettingsBackup.parse(jsonEncode({...base, 'apiKey': 'x'})).ok,
      isFalse,
    );
    Map<String, Object?> withPrefs(Map<String, Object?> extra) {
      final prefs = Map<String, Object?>.of(
        (base['prefs'] as Map).cast<String, Object?>(),
      )..addAll(extra);
      return {...base, 'prefs': prefs};
    }

    expect(
      VideoSettingsBackup.parse(jsonEncode(withPrefs({'playbackMode': 'bad'})))
          .ok,
      isFalse,
    );
    expect(
      VideoSettingsBackup.parse(jsonEncode(withPrefs({'moreToolsTab': 'bad'})))
          .ok,
      isFalse,
    );
    expect(
      VideoSettingsBackup.parse(jsonEncode(withPrefs({'speed': 5}))).ok,
      isFalse,
    );
    expect(
      VideoSettingsBackup.parse(
        jsonEncode(withPrefs({'videoCacheLimitMb': -1})),
      ).ok,
      isFalse,
    );
    expect(
      VideoSettingsBackup.parse(
        jsonEncode(withPrefs({'backgroundPlayback': 'yes'})),
      ).ok,
      isFalse,
    );
    expect(
      VideoSettingsBackup.parse(
        jsonEncode(
          withPrefs({
            'videoFilter': {'sharpen': 2},
          }),
        ),
      ).ok,
      isFalse,
    );
    expect(
      VideoSettingsBackup.parse(
        jsonEncode(
          withPrefs({
            'hud': {
              'topRight': ['unknown'],
            },
          }),
        ),
      ).ok,
      isFalse,
    );
    expect(
      VideoSettingsBackup.parse(
        jsonEncode(
          withPrefs({
            'customEqualizerPresets': [
              {
                'id': 'x',
                'label': 'x',
                'bands': [0, 0],
              },
            ],
          }),
        ),
      ).ok,
      isFalse,
    );
    expect(
      VideoSettingsBackup.parse(
        jsonEncode(
          withPrefs({
            'onlineSubtitles': {'customSourceUrl': 'http://plain'},
          }),
        ),
      ).ok,
      isFalse,
    );
  });

  test('导出 / 导入文件走 AppFiles，导入失败不改动已有偏好', () async {
    final files = FakeSubtitleFiles();
    final source = const VideoPrefs(playbackMode: VideoPlaybackMode.shuffle);
    final exported = await VideoSettingsBackup.exportToFile(source, files);
    expect(exported.ok, isTrue);
    expect(exported.path, startsWith('Download/'));
    expect(files.savedToDownloads, hasLength(1));
    expect(files.texts.values.single, contains('"playbackMode": "shuffle"'));

    files.pickedFileBytes = utf8.encode('{bad');
    final failed = await VideoSettingsBackup.importFromFile(files);
    expect(failed.ok, isFalse);
    expect(failed.prefs, isNull);

    files.pickedFileBytes = utf8.encode(
      VideoSettingsBackup.encodeString(
        const VideoPrefs(playbackMode: VideoPlaybackMode.singleLoop),
      ),
    );
    final imported = await VideoSettingsBackup.importFromFile(files);
    expect(imported.ok, isTrue);
    expect(imported.prefs!.playbackMode, VideoPlaybackMode.singleLoop);

    files.pickedFileBytes = null;
    expect((await VideoSettingsBackup.importFromFile(files)).ok, isFalse);
  });
}
