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
}
