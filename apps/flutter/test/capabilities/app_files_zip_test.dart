import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/files/app_files_io.dart';

void main() {
  test('createZip 把多个文件写进一个 ZIP', () async {
    final dir = await Directory.systemTemp.createTemp('chengyu-zip-');
    addTearDown(() => dir.delete(recursive: true));
    final first = File('${dir.path}/video.mp4')
      ..writeAsBytesSync(List.generate(2048, (index) => index % 251));
    final second = File('${dir.path}/image.jpg')
      ..writeAsBytesSync(List.generate(512, (index) => index % 97));
    final zipPath = '${dir.path}/archive.zip';

    await IoAppFiles().createZip(zipPath, {
      first.path: '作品.mp4',
      second.path: '作品_封面.jpg',
    });

    final archive = ZipDecoder().decodeBytes(await File(zipPath).readAsBytes());
    expect(archive.files.map((file) => file.name), ['作品.mp4', '作品_封面.jpg']);
    expect(archive.files.first.content, first.readAsBytesSync());
    expect(archive.files.last.content, second.readAsBytesSync());
  });
}
