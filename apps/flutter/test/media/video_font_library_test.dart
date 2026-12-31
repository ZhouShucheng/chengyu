import 'dart:io';

import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/features/video/session/video_font_library.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/video_fakes.dart';

void main() {
  late List<int> fontBytes;

  setUpAll(() {
    fontBytes = File('assets/fonts/fusion-pixel-12px-proportional-sc.ttf')
        .readAsBytesSync();
  });

  test('导入多个字体文件到私有目录，列出、恢复加载并删除', () async {
    final files = FakeSubtitleFiles(
      picked: [
        const PickedFile(name: 'note.txt', bytes: [1, 2, 3]),
        PickedFile(name: '中文像素.ttf', bytes: fontBytes),
        const PickedFile(name: 'broken.otf', bytes: [1, 2, 3]),
      ],
    );
    final library = VideoFontLibrary(files);
    final imported = await library.importFonts();
    expect(imported, hasLength(1));
    final font = imported.single;
    expect(font.label, '中文像素');
    expect(font.family, 'video_sub_中文像素');
    expect(font.path, startsWith('/tmp/video-subtitles/video-subtitle-fonts/'));
    expect(files.written[font.path], fontBytes);

    final listed = await library.listFonts();
    expect(listed, hasLength(1));
    expect(listed.single.family, font.family);

    await library.ensureFamilyLoaded(font.family);
    await library.deleteFont(font);
    expect(await library.listFonts(), isEmpty);
  });

  test('拒绝不支持扩展名 / 过小 / 非字体头部的文件', () async {
    final files = FakeSubtitleFiles();
    final library = VideoFontLibrary(files);
    expect(await library.storeFontBytes('a.txt', fontBytes), isNull);
    expect(
      await library.storeFontBytes('a.ttf', fontBytes.take(8).toList()),
      isNull,
    );
    expect(
      await library.storeFontBytes('bad.ttf', List<int>.filled(32, 7)),
      isNull,
    );
    final stored = await library.storeFontBytes('ok.ttf', fontBytes);
    expect(stored, isNotNull);
    expect(stored!.family, 'video_sub_ok');
    expect(await library.storeFontBytes('ok.ttf', fontBytes), isNotNull);
    expect((await library.listFonts()), hasLength(1));
  });

  test('非 BinaryAppFiles 文件实现安全降级为空列表', () async {
    final library = VideoFontLibrary(_PlainFiles());
    expect(await library.listFonts(), isEmpty);
    expect(await library.importFonts(), isEmpty);
    expect(await library.storeFontBytes('x.ttf', fontBytes), isNotNull);
  });
}

class _PlainFiles implements AppFiles {
  final Map<String, List<int>> _bytes = {};

  @override
  Future<String> supportDir() async => '/tmp/plain';

  @override
  Future<String> downloadsDir() async => '/tmp/plain/downloads';

  @override
  Future<String?> readText(String path) async => null;

  @override
  Future<void> writeText(String path, String content) async {}

  @override
  Future<void> writeBytes(String path, List<int> bytes) async {
    _bytes[path] = bytes;
  }

  @override
  Future<List<int>?> pickFile() async => null;

  @override
  Future<String> saveToDownloads(String sourcePath, String fileName) async =>
      sourcePath;

  @override
  Future<void> deleteFile(String path) async {
    _bytes.remove(path);
  }

  @override
  Future<void> createZip(String zipPath, Map<String, String> entries) async {}

  @override
  Future<int?> fileSize(String path) async => _bytes[path]?.length;

  @override
  Future<List<String>> listSubdirs(String path) async => const [];

  @override
  Future<void> deleteDir(String path) async {}
}
