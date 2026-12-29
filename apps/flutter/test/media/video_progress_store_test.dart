import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/features/video/session/video_progress_store.dart';

import '../support/fake_ios_files.dart';

void main() {
  test('播放位置按来源 key 持久化到本机 JSON，可重新读取与清除', () async {
    final files = FakeIosFiles();
    final store = JsonVideoProgressStore(files: files);
    await store.save(
      'file:/downloads/a.mp4',
      const Duration(seconds: 42),
      const Duration(minutes: 2),
    );
    await store.save(
      'contentUri:content://media/video/1',
      const Duration(seconds: 8),
      const Duration(minutes: 1),
    );

    final reopened = JsonVideoProgressStore(files: files);
    expect(
      await reopened.load('file:/downloads/a.mp4'),
      const Duration(seconds: 42),
    );
    expect(
      await reopened.load('contentUri:content://media/video/1'),
      const Duration(seconds: 8),
    );
    expect(await reopened.load('file:/missing.mp4'), isNull);

    await reopened.clear('file:/downloads/a.mp4');
    final afterClear = JsonVideoProgressStore(files: files);
    expect(await afterClear.load('file:/downloads/a.mp4'), isNull);
    expect(
      await afterClear.load('contentUri:content://media/video/1'),
      const Duration(seconds: 8),
    );
    expect(
      files.files.containsKey(
        '/library/application-support/video-progress.json',
      ),
      isTrue,
    );
  });

  test('损坏的进度文件或缺少字段的条目被忽略', () async {
    final files = FakeIosFiles();
    files.files['/library/application-support/video-progress.json'] = 'broken';
    final store = JsonVideoProgressStore(files: files);
    expect(await store.load('file:/a.mp4'), isNull);

    files.files['/library/application-support/video-progress.json'] = '''
{
  "file:/a.mp4": {"positionMs": 1200, "durationMs": 5000},
  "file:/bad.mp4": {"positionMs": "x"},
  "file:/zero.mp4": {"positionMs": 0, "durationMs": 5000}
}
''';
    final healthy = JsonVideoProgressStore(files: files);
    expect(
      await healthy.load('file:/a.mp4'),
      const Duration(milliseconds: 1200),
    );
    expect(await healthy.load('file:/bad.mp4'), isNull);
    expect(await healthy.load('file:/zero.mp4'), isNull);
  });
}
