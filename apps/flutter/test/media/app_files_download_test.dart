import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toolbox_app/capabilities/files/app_files.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late int nativeCopies;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('toolbox/files');

  setUp(() {
    temp = Directory.systemTemp.createTempSync('toolbox-direct-');
    nativeCopies = 0;
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  void mockChannel({required String? publicDir}) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'publicDownloadsDir') return publicDir;
      if (call.method == 'saveToDownloads') {
        nativeCopies += 1;
        final args = call.arguments as Map;
        return 'Download/${args['fileName']}';
      }
      return null;
    });
  }

  test('有公共下载目录时任务直接使用 .toolbox 工作目录', () async {
    mockChannel(publicDir: temp.path);
    final files = createAppFiles();

    final work = await files.downloadsDir();

    expect(work, '${temp.path}/.toolbox');
    expect(Directory(work).existsSync(), isTrue);
  });

  test('工作目录里的成品直接改名到公共下载，不再原生复制', () async {
    mockChannel(publicDir: temp.path);
    final files = createAppFiles();
    final work = await files.downloadsDir();
    final source = File('$work/t1/0-video.mp4');
    source.parent.createSync(recursive: true);
    source.writeAsStringSync('video-bytes');

    final saved = await files.saveToDownloads(source.path, '视频.mp4');

    expect(saved, 'Download/视频.mp4');
    expect(File('${temp.path}/视频.mp4').readAsStringSync(), 'video-bytes');
    expect(source.existsSync(), isFalse);
    expect(nativeCopies, 0);
  });

  test('同名文件已存在时自动加序号，不覆盖旧文件', () async {
    mockChannel(publicDir: temp.path);
    File('${temp.path}/视频.mp4').writeAsStringSync('old');
    final files = createAppFiles();
    final work = await files.downloadsDir();
    final source = File('$work/t1/0-video.mp4');
    source.parent.createSync(recursive: true);
    source.writeAsStringSync('new');

    final saved = await files.saveToDownloads(source.path, '视频.mp4');

    expect(saved, 'Download/视频 (1).mp4');
    expect(File('${temp.path}/视频.mp4').readAsStringSync(), 'old');
    expect(File('${temp.path}/视频 (1).mp4').readAsStringSync(), 'new');
    expect(nativeCopies, 0);
  });

  test('成品文件名里的路径分隔符不会逃出下载目录', () async {
    mockChannel(publicDir: temp.path);
    final files = createAppFiles();
    final work = await files.downloadsDir();
    final source = File('$work/t1/0-a.mp4');
    source.parent.createSync(recursive: true);
    source.writeAsStringSync('safe');

    final saved = await files.saveToDownloads(source.path, '../逃逸.mp4');

    expect(saved, 'Download/逃逸.mp4');
    expect(File('${temp.path}/逃逸.mp4').readAsStringSync(), 'safe');
    expect(File('${temp.path}/../逃逸.mp4').existsSync(), isFalse);
  });

  test('首次下载前申请直写权限，授权后使用公共下载工作目录', () async {
    final blocker = File('${temp.path}/blocked')..writeAsStringSync('x');
    var publicDir = blocker.path;
    var requests = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'publicDownloadsDir') return publicDir;
      if (call.method == 'requestPublicDownloadsAccess') {
        requests += 1;
        publicDir = temp.path;
        return true;
      }
      return null;
    });
    final files = createAppFiles();
    final access = files as DirectDownloadsAccess;

    expect(await access.ensureDirectDownloads(), isTrue);
    expect(requests, 1);
    expect(await files.downloadsDir(), '${temp.path}/.toolbox');

    expect(await access.ensureDirectDownloads(), isTrue);
    expect(requests, 1);
  });

  test('拒绝直写授权后同一会话不再反复弹窗', () async {
    final blocker = File('${temp.path}/blocked')..writeAsStringSync('x');
    var requests = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'publicDownloadsDir') return blocker.path;
      if (call.method == 'requestPublicDownloadsAccess') {
        requests += 1;
        return false;
      }
      return null;
    });
    final files = createAppFiles();
    final access = files as DirectDownloadsAccess;

    expect(await access.ensureDirectDownloads(), isFalse);
    expect(await access.ensureDirectDownloads(), isFalse);
    expect(requests, 1);
  });

  test('不能直写公共目录时回退到原生 MediaStore 复制', () async {
    mockChannel(publicDir: null);
    final files = createAppFiles();
    final source = File('${temp.path}/video.mp4')..writeAsStringSync('copy');

    final saved = await files.saveToDownloads(source.path, 'video.mp4');

    expect(saved, 'Download/video.mp4');
    expect(nativeCopies, 1);
  });
}
