import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late int nativeCopies;
  late List<Map<Object?, Object?>> nativeArgs;
  late List<Map<Object?, Object?>> nativeFolderCalls;
  late List<Map<Object?, Object?>> detailedNativeCalls;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = MethodChannel('chengyu/files');

  setUp(() {
    temp = Directory.systemTemp.createTempSync('chengyu-direct-');
    nativeCopies = 0;
    nativeArgs = [];
    nativeFolderCalls = [];
    detailedNativeCalls = [];
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  void mockChannel({required String? publicDir, bool detailedNative = false}) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'publicDownloadsDir') return publicDir;
      if (call.method == 'saveToDownloadsDetailed' && detailedNative) {
        final args = (call.arguments as Map).cast<Object?, Object?>();
        detailedNativeCalls.add(args);
        final folder = args['folder'] as String?;
        final name = args['fileName'];
        return {
          'displayPath': folder == null || folder.isEmpty
              ? 'Download/$name'
              : 'Download/$folder/$name',
          'files': [
            {'fileName': name, 'uri': 'content://media/external/file/77'},
          ],
        };
      }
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
      if (call.method == 'saveFolderToDownloadsDetailed' && detailedNative) {
        final args = (call.arguments as Map).cast<Object?, Object?>();
        detailedNativeCalls.add(args);
        final folder = args['folder'] as String?;
        final name = args['folderName'];
        final files = args['files'] as List;
        return {
          'displayPath': folder == null || folder.isEmpty
              ? 'Download/$name'
              : 'Download/$folder/$name',
          'files': [
            for (var index = 0; index < files.length; index += 1)
              {
                'fileName': (files[index] as Map)['fileName'],
                'uri': 'content://media/external/file/${100 + index}',
              },
          ],
        };
      }
      if (call.method == 'saveFolderToDownloads') {
        final args = (call.arguments as Map).cast<Object?, Object?>();
        nativeFolderCalls.add(args);
        final folder = args['folder'] as String?;
        final name = args['folderName'];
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
    final access = files as DownloadStorage;

    expect(await access.prepareWorkspace('成屿'), '${temp.path}/成屿');
    expect(await access.prepareWorkspace('我的视频/抖音'), '${temp.path}/我的视频/抖音');
    expect(await access.prepareWorkspace(''), temp.path);
    expect(Directory('${temp.path}/我的视频/抖音').existsSync(), isTrue);
  });

  test('下载目录里的成品直接改名发布，不再原生复制', () async {
    mockChannel(publicDir: temp.path);
    final files = createAppFiles();
    final access = files as DownloadStorage;
    final work = await access.prepareWorkspace('成屿');
    final source = File('$work/.tbx-t1/0-video.mp4');
    source.parent.createSync(recursive: true);
    source.writeAsStringSync('video-bytes');

    final saved = await access.publish(source.path, '视频.mp4', '成屿');

    expect(saved, 'Download/成屿/视频.mp4');
    expect(File('${temp.path}/成屿/视频.mp4').readAsStringSync(), 'video-bytes');
    expect(source.existsSync(), isFalse);
    expect(nativeCopies, 0);
  });

  test('同名文件已存在时自动加序号，不覆盖旧文件', () async {
    mockChannel(publicDir: temp.path);
    File('${temp.path}/成屿/视频.mp4')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('old');
    final files = createAppFiles();
    final access = files as DownloadStorage;
    final work = await access.prepareWorkspace('成屿');
    final source = File('$work/.tbx-t1/0-video.mp4');
    source.parent.createSync(recursive: true);
    source.writeAsStringSync('new');

    final saved = await access.publish(source.path, '视频.mp4', '成屿');

    expect(saved, 'Download/成屿/视频 (1).mp4');
    expect(File('${temp.path}/成屿/视频.mp4').readAsStringSync(), 'old');
    expect(File('${temp.path}/成屿/视频 (1).mp4').readAsStringSync(), 'new');
    expect(nativeCopies, 0);
  });

  test('成品文件名里的路径分隔符不会逃出下载目录', () async {
    mockChannel(publicDir: temp.path);
    final files = createAppFiles();
    final access = files as DownloadStorage;
    final work = await access.prepareWorkspace('成屿');
    final source = File('$work/.tbx-t1/0-a.mp4');
    source.parent.createSync(recursive: true);
    source.writeAsStringSync('safe');

    final saved = await access.publish(source.path, '../逃逸.mp4', '成屿');

    expect(saved, 'Download/成屿/逃逸.mp4');
    expect(File('${temp.path}/成屿/逃逸.mp4').readAsStringSync(), 'safe');
    expect(File('${temp.path}/逃逸.mp4').existsSync(), isFalse);
  });

  test('无法同目录改名时回退到原生 MediaStore 复制并带上子目录', () async {
    mockChannel(publicDir: temp.path);
    final files = createAppFiles();
    final access = files as DownloadStorage;
    final source = File('${temp.path}/private-0-video.mp4')
      ..writeAsStringSync('copy');

    final saved = await access.publish(source.path, 'video.mp4', '我的视频');

    expect(saved, 'Download/我的视频/video.mp4');
    expect(nativeCopies, 1);
    expect(nativeArgs.single['folder'], '我的视频');
  });

  test('多个成品直接改名放进下载目录里的同名文件夹', () async {
    mockChannel(publicDir: temp.path);
    final files = createAppFiles();
    final access = files as DownloadStorage;
    final folders = files as FolderDownloadStorage;
    final work = await access.prepareWorkspace('成屿');
    final video = File('$work/.tbx-t1/0-video.mp4')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('video-bytes');
    final image = File('$work/.tbx-t1/1-image.jpg')
      ..writeAsStringSync('image-bytes');

    final saved = await folders.publishFolder(
      folder: '成屿',
      folderName: '作品',
      files: [
        FolderDownloadFile(path: video.path, fileName: '作品.mp4'),
        FolderDownloadFile(path: image.path, fileName: '作品_封面.jpg'),
      ],
    );

    expect(saved, 'Download/成屿/作品');
    expect(File('${temp.path}/成屿/作品/作品.mp4').readAsStringSync(), 'video-bytes');
    expect(
      File('${temp.path}/成屿/作品/作品_封面.jpg').readAsStringSync(),
      'image-bytes',
    );
    expect(video.existsSync(), isFalse);
    expect(image.existsSync(), isFalse);
    expect(nativeFolderCalls, isEmpty);

    final again = File('$work/.tbx-t2/0-video.mp4')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('new');
    final second = await folders.publishFolder(
      folder: '成屿',
      folderName: '作品',
      files: [FolderDownloadFile(path: again.path, fileName: '作品.mp4')],
    );
    expect(second, 'Download/成屿/作品 (1)');
    expect(File('${temp.path}/成屿/作品/作品.mp4').readAsStringSync(), 'video-bytes');
    expect(File('${temp.path}/成屿/作品 (1)/作品.mp4').readAsStringSync(), 'new');
  });

  test('同名文件夹内重复文件名自动去重不覆盖', () async {
    mockChannel(publicDir: temp.path);
    final files = createAppFiles();
    final access = files as DownloadStorage;
    final folders = files as FolderDownloadStorage;
    final work = await access.prepareWorkspace('成屿');
    final first = File('$work/.tbx-t-dup/0-first.jpg')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('first');
    final second = File('$work/.tbx-t-dup/1-second.jpg')
      ..writeAsStringSync('second');

    final saved = await folders.publishFolder(
      folder: '成屿',
      folderName: '重复',
      files: [
        FolderDownloadFile(path: first.path, fileName: 'same.jpg'),
        FolderDownloadFile(path: second.path, fileName: 'same.jpg'),
      ],
    );

    expect(saved, 'Download/成屿/重复');
    expect(File('${temp.path}/成屿/重复/same.jpg').readAsStringSync(), 'first');
    expect(File('${temp.path}/成屿/重复/same_2.jpg').readAsStringSync(), 'second');
  });

  test('无法直接建文件夹时回退原生把多个成品保存到同名文件夹', () async {
    mockChannel(publicDir: null);
    final files = createAppFiles();
    final folders = files as FolderDownloadStorage;
    final privateRoot = Directory.systemTemp.createTempSync('chengyu-private-');
    addTearDown(() {
      if (privateRoot.existsSync()) privateRoot.deleteSync(recursive: true);
    });
    final video = File('${privateRoot.path}/0-video.mp4')
      ..writeAsStringSync('v');
    final audio = File('${privateRoot.path}/1-audio.m4a')
      ..writeAsStringSync('a');

    final saved = await folders.publishFolder(
      folder: '成屿',
      folderName: '作品',
      files: [
        FolderDownloadFile(path: video.path, fileName: '视频.mp4'),
        FolderDownloadFile(path: audio.path, fileName: '音频.m4a'),
      ],
    );

    expect(saved, 'Download/成屿/作品');
    expect(nativeFolderCalls, hasLength(1));
    final args = nativeFolderCalls.single;
    expect(args['folder'], '成屿');
    expect(args['folderName'], '作品');
    final rawFiles = args['files'] as List;
    expect(rawFiles, hasLength(2));
    expect((rawFiles[0] as Map)['fileName'], '视频.mp4');
  });

  test('发布可播放位置：直接改名返回真实路径和实际文件名', () async {
    mockChannel(publicDir: temp.path);
    File('${temp.path}/成屿/视频.mp4')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('old');
    final files = createAppFiles();
    final work = await (files as DownloadStorage).prepareWorkspace('成屿');
    final source = File('$work/.tbx-t1/0-video.mp4')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('new');

    final saved = await (files as PlayableDownloadStorage).publishPlayable(
      source.path,
      '视频.mp4',
      '成屿',
    );

    expect(saved.displayPath, 'Download/成屿/视频 (1).mp4');
    expect(saved.files, hasLength(1));
    expect(saved.files.single.fileName, '视频 (1).mp4');
    expect(saved.files.single.location.kind, DownloadLocationKind.file);
    expect(saved.files.single.location.value, '${temp.path}/成屿/视频 (1).mp4');
  });

  test('文件夹发布可播放位置：返回去重后的真实文件名与实际路径', () async {
    mockChannel(publicDir: temp.path);
    final files = createAppFiles();
    final work = await (files as DownloadStorage).prepareWorkspace('成屿');
    final first = File('$work/.tbx-t2/0-first.jpg')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('first');
    final second = File('$work/.tbx-t2/1-second.jpg')
      ..writeAsStringSync('second');

    final saved = await (files as PlayableDownloadStorage)
        .publishPlayableFolder(
          folder: '成屿',
          folderName: '重复',
          files: [
            FolderDownloadFile(path: first.path, fileName: 'same.jpg'),
            FolderDownloadFile(path: second.path, fileName: 'same.jpg'),
          ],
        );

    expect(saved, isNotNull);
    expect(saved!.displayPath, 'Download/成屿/重复');
    expect(saved.files.map((file) => file.fileName), [
      'same.jpg',
      'same_2.jpg',
    ]);
    expect(saved.files.every((file) => !file.location.isContentUri), isTrue);
    expect(saved.files.first.location.value, '${temp.path}/成屿/重复/same.jpg');
    expect(saved.files.last.location.value, '${temp.path}/成屿/重复/same_2.jpg');
  });

  test('回退 MediaStore 时返回 content URI 位置', () async {
    mockChannel(publicDir: temp.path, detailedNative: true);
    final files = createAppFiles();
    final source = File('${temp.path}/private-0-video.mp4')
      ..writeAsStringSync('copy');

    final saved = await (files as PlayableDownloadStorage).publishPlayable(
      source.path,
      'video.mp4',
      '我的视频',
    );

    expect(saved.displayPath, 'Download/我的视频/video.mp4');
    expect(saved.files.single.fileName, 'video.mp4');
    expect(saved.files.single.location.kind, DownloadLocationKind.contentUri);
    expect(
      saved.files.single.location.value,
      'content://media/external/file/77',
    );
    expect(detailedNativeCalls, hasLength(1));
    expect(detailedNativeCalls.single['folder'], '我的视频');
  });

  test('文件夹回退 MediaStore 时返回每个成品的 content URI', () async {
    mockChannel(publicDir: null, detailedNative: true);
    final files = createAppFiles();
    final privateRoot = Directory.systemTemp.createTempSync('chengyu-private-');
    addTearDown(() {
      if (privateRoot.existsSync()) privateRoot.deleteSync(recursive: true);
    });
    final video = File('${privateRoot.path}/0-video.mp4')
      ..writeAsStringSync('v');
    final audio = File('${privateRoot.path}/1-audio.m4a')
      ..writeAsStringSync('a');

    final saved = await (files as PlayableDownloadStorage)
        .publishPlayableFolder(
          folder: '成屿',
          folderName: '作品',
          files: [
            FolderDownloadFile(path: video.path, fileName: '视频.mp4'),
            FolderDownloadFile(path: audio.path, fileName: '音频.m4a'),
          ],
        );

    expect(saved!.displayPath, 'Download/成屿/作品');
    expect(saved.files.map((file) => file.fileName), ['视频.mp4', '音频.m4a']);
    expect(saved.files[0].location.kind, DownloadLocationKind.contentUri);
    expect(saved.files[0].location.value, 'content://media/external/file/100');
    expect(saved.files[1].location.value, 'content://media/external/file/101');
  });

  test('清理任务工作目录与启动孤儿目录', () async {
    mockChannel(publicDir: temp.path);
    final files = createAppFiles();
    final access = files as DownloadStorage;
    const folder = 'chengyu';
    final root = '${temp.path}/$folder';
    for (final name in ['.tbx-old', '.tbx-keep']) {
      Directory('$root/$name').createSync(recursive: true);
    }
    Directory('$root/其他目录').createSync(recursive: true);

    await access.cleanupTaskWork(folder, 'keep');
    expect(Directory('$root/.tbx-keep').existsSync(), isFalse);
    expect(Directory('$root/其他目录').existsSync(), isTrue);

    Directory('$root/.tbx-old').createSync();
    await access.cleanupOrphans(folder, {'keep'});
    expect(Directory('$root/.tbx-old').existsSync(), isFalse);
    expect(Directory('$root/其他目录').existsSync(), isTrue);
  });

  test('Android 展示路径由能力层提供，不硬编码在共享层', () async {
    final storage = createDownloadStorage();
    expect(storage.supportsFolderPicker, isTrue);
    expect(storage.displayPath('成屿'), 'Download/成屿/');
    expect(storage.displayPath(''), 'Download/');
    expect(storage.displayPath('../逃逸'), 'Download/chengyu/');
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
    final access = files as DownloadStorage;

    expect(await access.prepareWorkspace('成屿'), '${temp.path}/成屿');
    expect(requests, 1);

    expect(await access.prepareWorkspace('成屿'), '${temp.path}/成屿');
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
    final access = files as DownloadStorage;

    expect(await access.prepareWorkspace('成屿'), isNull);
    expect(await access.prepareWorkspace('成屿'), isNull);
    expect(requests, 1);
  });
}
