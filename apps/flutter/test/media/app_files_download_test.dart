import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toolbox_app/capabilities/files/app_files.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late int nativeCopies;
  late List<Map<Object?, Object?>> nativeArgs;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('toolbox/files');

  setUp(() {
    temp = Directory.systemTemp.createTempSync('toolbox-direct-');
    nativeCopies = 0;
    nativeArgs = [];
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
        nativeArgs.add(args.cast<Object?, Object?>());
        final folder = args['folder'] as String?;
        final name = args['fileName'];
        return folder == null || folder.isEmpty
            ? 'Download/$name'
            : 'Download/$folder/$name';
      }
      return null;
    });
  }

  test('准备公共下载子目录：默认 / 嵌套 / 根目录', () async {
    mockChannel(publicDir: temp.path);
    final files = createAppFiles();
    final access = files as DirectDownloadsAccess;

    expect(await access.prepareDownloadFolder('工具箱'), '${temp.path}/工具箱');
    expect(
      await access.prepareDownloadFolder('我的视频/抖音'),
      '${temp.path}/我的视频/抖音',
    );
    expect(await access.prepareDownloadFolder(''), temp.path);
    expect(Directory('${temp.path}/我的视频/抖音').existsSync(), isTrue);
  });

  test('下载目录里的成品直接改名发布，不再原生复制', () async {
    mockChannel(publicDir: temp.path);
    final files = createAppFiles();
    final access = files as DirectDownloadsAccess;
    final work = await access.prepareDownloadFolder('工具箱');
    final source = File('$work/.tbx-t1/0-video.mp4');
    source.parent.createSync(recursive: true);
    source.writeAsStringSync('video-bytes');

    final saved = await access.publishDownload(source.path, '视频.mp4', '工具箱');

    expect(saved, 'Download/工具箱/视频.mp4');
    expect(File('${temp.path}/工具箱/视频.mp4').readAsStringSync(), 'video-bytes');
    expect(source.existsSync(), isFalse);
    expect(nativeCopies, 0);
  });

  test('同名文件已存在时自动加序号，不覆盖旧文件', () async {
    mockChannel(publicDir: temp.path);
    File('${temp.path}/工具箱/视频.mp4')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('old');
    final files = createAppFiles();
    final access = files as DirectDownloadsAccess;
    final work = await access.prepareDownloadFolder('工具箱');
    final source = File('$work/.tbx-t1/0-video.mp4');
    source.parent.createSync(recursive: true);
    source.writeAsStringSync('new');

    final saved = await access.publishDownload(source.path, '视频.mp4', '工具箱');

    expect(saved, 'Download/工具箱/视频 (1).mp4');
    expect(File('${temp.path}/工具箱/视频.mp4').readAsStringSync(), 'old');
    expect(File('${temp.path}/工具箱/视频 (1).mp4').readAsStringSync(), 'new');
    expect(nativeCopies, 0);
  });

  test('成品文件名里的路径分隔符不会逃出下载目录', () async {
    mockChannel(publicDir: temp.path);
    final files = createAppFiles();
    final access = files as DirectDownloadsAccess;
    final work = await access.prepareDownloadFolder('工具箱');
    final source = File('$work/.tbx-t1/0-a.mp4');
    source.parent.createSync(recursive: true);
    source.writeAsStringSync('safe');

    final saved = await access.publishDownload(source.path, '../逃逸.mp4', '工具箱');

    expect(saved, 'Download/工具箱/逃逸.mp4');
    expect(File('${temp.path}/工具箱/逃逸.mp4').readAsStringSync(), 'safe');
    expect(File('${temp.path}/逃逸.mp4').existsSync(), isFalse);
  });

  test('无法同目录改名时回退到原生 MediaStore 复制并带上子目录', () async {
    mockChannel(publicDir: temp.path);
    final files = createAppFiles();
    final access = files as DirectDownloadsAccess;
    final source = File('${temp.path}/private-0-video.mp4')
      ..writeAsStringSync('copy');

    final saved = await access.publishDownload(
      source.path,
      'video.mp4',
      '我的视频',
    );

    expect(saved, 'Download/我的视频/video.mp4');
    expect(nativeCopies, 1);
    expect(nativeArgs.single['folder'], '我的视频');
  });

  test('清理任务工作目录与启动孤儿目录', () async {
    mockChannel(publicDir: temp.path);
    final files = createAppFiles();
    final access = files as DirectDownloadsAccess;
    final root = '${temp.path}/工具箱';
    for (final name in ['.tbx-old', '.tbx-keep']) {
      Directory('$root/$name').createSync(recursive: true);
    }
    Directory('$root/其他目录').createSync(recursive: true);
    final legacy = Directory('${temp.path}/.toolbox/old')
      ..createSync(recursive: true);

    await access.cleanupTaskWork('工具箱', 'keep');
    expect(Directory('$root/.tbx-keep').existsSync(), isFalse);
    expect(Directory('$root/其他目录').existsSync(), isTrue);

    Directory('$root/.tbx-old').createSync();
    await access.cleanupOrphanTaskWork('工具箱', {'keep'});
    expect(Directory('$root/.tbx-old').existsSync(), isFalse);
    expect(Directory('$root/其他目录').existsSync(), isTrue);
    expect(legacy.parent.existsSync(), isFalse);
  });

  test('首次下载前申请直写权限，授权后可用', () async {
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
    expect(await access.prepareDownloadFolder('工具箱'), '${temp.path}/工具箱');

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
}
