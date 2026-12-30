import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/features/video/session/video_subtitles.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_ios_files.dart';
import '../support/video_fakes.dart';

class _WriteFailingFiles extends FakeSubtitleFiles {
  _WriteFailingFiles()
    : super(
        picked: [
          const PickedFile(name: 'x.srt', bytes: [1]),
        ],
      );

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {
    throw StateError('disk full');
  }
}

void main() {
  test('字幕扩展名映射到 Media3 可用 MIME 类型', () {
    expect(subtitleMimeTypeForName('电影.srt'), 'application/x-subrip');
    expect(subtitleMimeTypeForName('MOVIE.SRT'), 'application/x-subrip');
    expect(subtitleMimeTypeForName('字幕.ass'), 'text/x-ssa');
    expect(subtitleMimeTypeForName('字幕.ssa'), 'text/x-ssa');
    expect(subtitleMimeTypeForName('caption.vtt'), 'text/vtt');
    expect(subtitleMimeTypeForName('caption.ttml'), 'application/ttml+xml');
    expect(subtitleMimeTypeForName('caption.xml'), 'application/ttml+xml');
    expect(subtitleMimeTypeForName('note.txt'), isNull);
    expect(subtitleMimeTypeForName('video.mp4'), isNull);
  });

  test('选择本地字幕文件并写入应用支持目录，返回挂载信息', () async {
    final files = FakeSubtitleFiles(
      picked: [
        const PickedFile(name: '电影.srt', bytes: [1, 2, 3]),
        const PickedFile(name: '第二份.vtt', bytes: [4, 5]),
      ],
    );
    final mounted = await pickAndStoreSubtitleFile(files);
    expect(mounted, isNotNull);
    expect(mounted!.label, '电影');
    expect(mounted.language, 'und');
    expect(mounted.mimeType, 'application/x-subrip');
    expect(mounted.path, endsWith('.srt'));
    expect(mounted.path, startsWith('/tmp/video-subtitles/video-subtitles/'));
    expect(files.pickCalls, 1);
    expect(files.written[mounted.path], [1, 2, 3]);
  });

  test('跳过失败与不支持的文件，命中第一个有效字幕', () async {
    final files = FakeSubtitleFiles(
      picked: [
        const PickedFile(name: '失败.srt', error: '读取失败'),
        const PickedFile(name: '说明.txt', bytes: [1]),
        const PickedFile(name: '空.vtt', bytes: []),
        const PickedFile(name: '正片.ass', bytes: [7, 8, 9]),
      ],
    );
    final mounted = await pickAndStoreSubtitleFile(files);
    expect(mounted, isNotNull);
    expect(mounted!.label, '正片');
    expect(mounted.mimeType, 'text/x-ssa');
    expect(mounted.path, endsWith('.ass'));
    expect(files.written[mounted.path], [7, 8, 9]);
  });

  test('取消 / 无有效文件 / 文件系统异常都返回 null 不抛出', () async {
    expect(await pickAndStoreSubtitleFile(FakeSubtitleFiles()), isNull);
    expect(
      await pickAndStoreSubtitleFile(
        FakeSubtitleFiles(
          picked: [
            const PickedFile(name: 'note.txt', bytes: [1]),
          ],
        ),
      ),
      isNull,
    );
    expect(await pickAndStoreSubtitleFile(FakeIosFiles()), isNull);
    expect(await pickAndStoreSubtitleFile(_WriteFailingFiles()), isNull);
  });
}
