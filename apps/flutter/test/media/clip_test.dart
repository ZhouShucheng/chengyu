import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/core/media/clip.dart';

void main() {
  test('片段模型 JSON 往返并拒绝不合法范围', () {
    const clip = MediaClip(startMs: 83000, endMs: 125000);
    final restored = MediaClip.fromJson(clip.toJson());
    expect(restored.startMs, 83000);
    expect(restored.endMs, 125000);
    expect(restored.durationMs, 42000);

    expect(
      () => MediaClip.fromJson({'startMs': 5000, 'endMs': 4000}),
      throwsFormatException,
    );
    expect(
      () => MediaClip.fromJson({'startMs': 0, 'endMs': 500}),
      throwsFormatException,
    );
    expect(() => MediaClip.fromJson({'startMs': 0}), throwsFormatException);
  });

  test('时间显示、片段文件名与小时格式', () {
    expect(clipClockSeconds(0), '0:00');
    expect(clipClockSeconds(137), '2:17');
    expect(clipClockSeconds(3725), '1:02:05');
    expect(clipClock(137000), '2:17');

    const clip = MediaClip(startMs: 83000, endMs: 125000);
    expect(clipFileLabel(clip), '1m23s-2m05s');
    expect(clipFileName('示例视频.mp4', clip), '示例视频_片段_1m23s-2m05s.mp4');
    expect(clipFileName('带点.名字.m4a', clip), '带点.名字_片段_1m23s-2m05s.m4a');
    expect(clipFileName('无扩展名', clip), '无扩展名_片段_1m23s-2m05s');

    const longClip = MediaClip(startMs: 0, endMs: 3661000);
    expect(clipFileLabel(longClip), '0m00s-1h01m01s');
  });
}
