import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/merge/merge.dart';
import 'package:chengyu_app/capabilities/network/system_proxy.dart';
import 'package:chengyu_app/capabilities/notify/notify.dart';
import 'package:chengyu_app/capabilities/playback/playback.dart';
import 'package:chengyu_app/capabilities/player_system/player_system.dart';
import 'package:chengyu_app/capabilities/system/system_navigation.dart';
import 'package:chengyu_app/capabilities/vault/vault.dart';
import 'package:chengyu_app/capabilities/video_library/video_library_io.dart';
import 'package:chengyu_app/capabilities/video_library/video_library_types.dart';

/// Dart ↔ Kotlin 通道契约：通道名、方法名与参数键必须和
/// `android/app/src/main/kotlin/.../channels/*Channel.kt` 里的常量一致。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  const filesChannel = MethodChannel('chengyu/files');
  const notifyChannel = MethodChannel('chengyu/notify');
  const vaultChannel = MethodChannel('chengyu/vault');
  const ffmpegChannel = MethodChannel('chengyu/ffmpeg');
  const appChannel = MethodChannel('chengyu/app');
  const playerSystemChannel = MethodChannel('chengyu/player_system');
  const videoLibraryChannel = MethodChannel('chengyu/video_library');
  const networkProxyChannel = MethodChannel('chengyu/network_proxy');

  tearDown(() {
    messenger.setMockMethodCallHandler(filesChannel, null);
    messenger.setMockMethodCallHandler(notifyChannel, null);
    messenger.setMockMethodCallHandler(vaultChannel, null);
    messenger.setMockMethodCallHandler(ffmpegChannel, null);
    messenger.setMockMethodCallHandler(appChannel, null);
    messenger.setMockMethodCallHandler(playerSystemChannel, null);
    messenger.setMockMethodCallHandler(videoLibraryChannel, null);
    messenger.setMockMethodCallHandler(networkProxyChannel, null);
  });

  test('chengyu/files 通道与 DownloadStorage 契约', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(filesChannel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'publicDownloadsDir':
          // 不可写路径：触发 requestPublicDownloadsAccess 分支。
          return '/dev/null/chengyu';
        case 'requestPublicDownloadsAccess':
          return false;
        case 'pickDownloadFolder':
          return '成屿/子目录';
        case 'saveToDownloads':
          return 'Download/成屿/文件.mp4';
        case 'pickFile':
          return base64Encode([1, 2, 3]);
        case 'pickFiles':
          return [
            {
              'name': 'a.html',
              'data': base64Encode([1, 2]),
            },
            {'name': 'b.html', 'error': '文件超过 16 MB'},
          ];
        case 'takeSharedFiles':
          return [
            {
              'name': '共享.html',
              'data': base64Encode([3, 4]),
            },
          ];
      }
      return null;
    });

    final files = createAppFiles();
    final storage = files as DownloadStorage;
    expect(await storage.prepareWorkspace('成屿'), isNull);
    expect(await storage.pickFolder(), '成屿/子目录');
    expect(
      await files.saveToDownloads('/tmp/a.mp4', '文件.mp4'),
      'Download/成屿/文件.mp4',
    );
    expect(await files.pickFile(), [1, 2, 3]);

    final picked = await (files as MultiFilePicker).pickFiles();
    expect(picked, hasLength(2));
    expect(picked[0].name, 'a.html');
    expect(picked[0].bytes, [1, 2]);
    expect(picked[0].error, isNull);
    expect(picked[1].name, 'b.html');
    expect(picked[1].bytes, isNull);
    expect(picked[1].error, '文件超过 16 MB');

    final shared = await (files as SharedFileSource).takeSharedFiles();
    expect(shared, hasLength(1));
    expect(shared.single.name, '共享.html');
    expect(shared.single.bytes, [3, 4]);

    expect(calls.map((call) => call.method), [
      'publicDownloadsDir',
      'requestPublicDownloadsAccess',
      'pickDownloadFolder',
      'saveToDownloads',
      'pickFile',
      'pickFiles',
      'takeSharedFiles',
    ]);
    final save = calls[3].arguments as Map;
    expect(save, {'path': '/tmp/a.mp4', 'fileName': '文件.mp4'});
  });

  test('chengyu/files 批量选择超限时映射为可读错误', () async {
    messenger.setMockMethodCallHandler(filesChannel, (call) async {
      if (call.method == 'pickFiles') {
        throw PlatformException(
          code: 'TOO_MANY_FILES',
          message: '一次最多选择 20 个文件',
        );
      }
      return null;
    });
    await expectLater(
      (createAppFiles() as MultiFilePicker).pickFiles(),
      throwsA(
        isA<PickedFilesException>().having(
          (error) => error.message,
          'message',
          '一次最多选择 20 个文件',
        ),
      ),
    );
  });

  test('chengyu/files 文件夹发布契约', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(filesChannel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'publicDownloadsDir':
          return '/dev/null/chengyu';
        case 'saveFolderToDownloads':
          return 'Download/成屿/作品';
      }
      return null;
    });

    final storage = createAppFiles() as FolderDownloadStorage;
    final saved = await storage.publishFolder(
      folder: '成屿',
      folderName: '作品',
      files: const [FolderDownloadFile(path: '/tmp/a.mp4', fileName: '视频.mp4')],
    );
    expect(saved, 'Download/成屿/作品');
    expect(calls.map((call) => call.method), [
      'publicDownloadsDir',
      'saveFolderToDownloadsDetailed',
      'saveFolderToDownloads',
    ]);
    expect(calls.last.arguments, {
      'folder': '成屿',
      'folderName': '作品',
      'files': [
        {'path': '/tmp/a.mp4', 'fileName': '视频.mp4'},
      ],
    });
  });

  test('chengyu/files 可播放位置与图片读取契约', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(filesChannel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'publicDownloadsDir':
          return '/dev/null/chengyu';
        case 'saveToDownloadsDetailed':
          return {
            'displayPath': 'Download/成屿/a.mp4',
            'files': [
              {'fileName': 'a.mp4', 'uri': 'content://media/external/file/7'},
            ],
          };
        case 'saveFolderToDownloadsDetailed':
          return {
            'displayPath': 'Download/成屿/作品',
            'files': [
              {'fileName': '图.jpg', 'uri': 'content://media/external/file/9'},
            ],
          };
        case 'readMediaBytes':
          return Uint8List.fromList([1, 2, 3]);
      }
      return null;
    });

    final files = createAppFiles();
    final playable = files as PlayableDownloadStorage;
    final single = await playable.publishPlayable('/tmp/a.mp4', 'a.mp4', '成屿');
    expect(single.displayPath, 'Download/成屿/a.mp4');
    expect(single.files.single.location.kind, DownloadLocationKind.contentUri);
    expect(
      single.files.single.location.value,
      'content://media/external/file/7',
    );

    final folder = await playable.publishPlayableFolder(
      folder: '成屿',
      folderName: '作品',
      files: const [FolderDownloadFile(path: '/tmp/a.jpg', fileName: '图.jpg')],
    );
    expect(folder!.displayPath, 'Download/成屿/作品');
    expect(folder.files.single.fileName, '图.jpg');
    expect(
      folder.files.single.location.value,
      'content://media/external/file/9',
    );

    final engine = createPlaybackEngine();
    expect(engine.supported, isTrue);
    final bytes = await engine.loadImage(
      const DownloadLocation.contentUri('content://media/external/file/9'),
    );
    expect(bytes, [1, 2, 3]);
    final readCall = calls.firstWhere(
      (call) => call.method == 'readMediaBytes',
    );
    expect(readCall.arguments, {'uri': 'content://media/external/file/9'});
    expect(
      calls.map((call) => call.method),
      containsAll([
        'publicDownloadsDir',
        'saveToDownloadsDetailed',
        'saveFolderToDownloadsDetailed',
        'readMediaBytes',
      ]),
    );
  });

  test('chengyu/notify 方法名与参数键', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(notifyChannel, (call) async {
      calls.add(call);
      return null;
    });

    final notifier = createTaskNotifier();
    const color = 0xFF112233;
    await notifier.requestPermission();
    await notifier.start(
      title: '标题',
      text: '正在下载',
      progress: 0.25,
      color: color,
    );
    await notifier.update(
      title: '标题',
      text: '50%',
      progress: 0.5,
      color: color,
    );
    await notifier.finish(title: '标题', text: '已完成', ok: true, color: color);
    await notifier.stop();
    await notifier.openDownloads();

    expect(calls.map((call) => call.method), [
      'requestPermission',
      'start',
      'update',
      'finish',
      'stop',
      'openDownloads',
    ]);
    expect(calls[1].arguments, {
      'title': '标题',
      'text': '正在下载',
      'progress': 0.25,
      'color': color.toSigned(32),
    });
    expect(calls[2].arguments, {
      'title': '标题',
      'text': '50%',
      'progress': 0.5,
      'color': color.toSigned(32),
    });
    expect(calls[3].arguments, {
      'title': '标题',
      'text': '已完成',
      'ok': true,
      'color': color.toSigned(32),
    });
  });

  test('chengyu/app 通道方法名', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(appChannel, (call) async {
      calls.add(call);
      return null;
    });
    final navigation = createSystemNavigation();
    await navigation.moveToBackground();
    expect(calls.map((call) => call.method), ['moveToBackground']);
  });

  test('chengyu/vault 方法名与参数键', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(vaultChannel, (call) async {
      calls.add(call);
      if (call.method == 'loadAll') return {'douyin': 'cookie'};
      return null;
    });

    final vault = createCredentialVault();
    expect(await vault.loadAll(), {'douyin': 'cookie'});
    await vault.save('douyin', 'cookie');
    await vault.remove('douyin');

    expect(calls.map((call) => call.method), ['loadAll', 'save', 'remove']);
    expect(calls[1].arguments, {'platform': 'douyin', 'value': 'cookie'});
    expect(calls[2].arguments, {'platform': 'douyin'});
  });

  test('chengyu/ffmpeg 方法名与参数键', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(ffmpegChannel, (call) async {
      calls.add(call);
      final args = (call.arguments as Map)['args'] as List;
      if (args.first == '-version') {
        return {'code': 0, 'output': 'ffmpeg version test'};
      }
      return {'code': 0, 'output': ''};
    });

    final merger = createMediaMerger();
    await merger.merge(
      video: '/tmp/video.m4s',
      audio: '/tmp/audio.m4s',
      output: '/tmp/out.mp4',
    );
    await merger.extractAudio(video: '/tmp/out.mp4', output: '/tmp/out.m4a');
    await merger.decryptCenc(
      video: '/tmp/enc.mp4',
      audio: '/tmp/audio.m4s',
      keyHex: '00112233445566778899AABBCCDDEEFF',
      output: '/tmp/clear.mp4',
    );
    expect(await merger.version(), 'ffmpeg version test');

    expect(calls.map((call) => call.method), ['run', 'run', 'run', 'run']);
    expect((calls[0].arguments as Map)['args'], [
      '-y',
      '-i',
      '/tmp/video.m4s',
      '-i',
      '/tmp/audio.m4s',
      '-c',
      'copy',
      '-movflags',
      '+faststart',
      '/tmp/out.mp4',
    ]);
    expect((calls[1].arguments as Map)['args'], [
      '-y',
      '-i',
      '/tmp/out.mp4',
      '-vn',
      '-c:a',
      'copy',
      '-movflags',
      '+faststart',
      '/tmp/out.m4a',
    ]);
    expect((calls[2].arguments as Map)['args'], [
      '-y',
      '-decryption_key',
      '00112233445566778899aabbccddeeff',
      '-i',
      '/tmp/enc.mp4',
      '-decryption_key',
      '00112233445566778899aabbccddeeff',
      '-i',
      '/tmp/audio.m4s',
      '-map',
      '0:v:0?',
      '-map',
      '1:a:0?',
      '-sn',
      '-dn',
      '-c',
      'copy',
      '-movflags',
      '+faststart',
      '/tmp/clear.mp4',
    ]);
    expect((calls[3].arguments as Map)['args'], ['-version']);
  });

  test('chengyu/player_system 亮度与音量契约', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(playerSystemChannel, (call) async {
      calls.add(call);
      if (call.method == 'getBrightness') return 0.25;
      if (call.method == 'getVolume') return 0.75;
      return null;
    });
    final system = createPlayerSystem();
    expect(await system.getBrightness(), 0.25);
    await system.setBrightness(0.6);
    await system.resetBrightness();
    expect(await system.getVolume(), 0.75);
    await system.setVolume(0.4);

    expect(calls.map((call) => call.method), [
      'getBrightness',
      'setBrightness',
      'resetBrightness',
      'getVolume',
      'setVolume',
    ]);
    expect(calls[1].arguments, {'value': 0.6});
    expect(calls[4].arguments, {'value': 0.4});
  });

  test('chengyu/video_library 权限、扫描、缩略图契约', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(videoLibraryChannel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'status':
          return 'denied';
        case 'requestPermission':
          return 'limited';
        case 'listVideos':
          return [
            {
              'id': '42',
              'uri': 'content://media/external/video/media/42',
              'name': '演示视频.mp4',
              'durationMs': 65000,
              'sizeBytes': 2048,
              'width': 1920,
              'height': 1080,
              'modifiedAt': 1790000000,
              'folder': 'Download/chengyu/',
            },
          ];
        case 'loadThumbnail':
          return Uint8List.fromList([1, 2, 3]);
      }
      return null;
    });
    const library = ChannelVideoLibrary(supportedOverride: true);
    expect(await library.permissionStatus(), VideoLibraryPermission.denied);
    expect(await library.requestPermission(), VideoLibraryPermission.limited);
    final items = await library.listVideos();
    expect(items.single.id, '42');
    expect(items.single.title, '演示视频');
    expect(items.single.duration, const Duration(seconds: 65));
    expect(items.single.sizeBytes, 2048);
    expect(items.single.width, 1920);
    expect(items.single.folder, 'Download/chengyu/');
    expect(items.single.modifiedAt.millisecondsSinceEpoch, 1790000000000);
    expect(
      await library.loadThumbnail(
        'content://media/external/video/media/42',
        width: 200,
        height: 200,
      ),
      [1, 2, 3],
    );
    await library.openSettings();

    expect(calls.map((call) => call.method), [
      'status',
      'requestPermission',
      'listVideos',
      'loadThumbnail',
      'openSettings',
    ]);
    expect(calls[3].arguments, {
      'uri': 'content://media/external/video/media/42',
      'width': 200,
      'height': 200,
    });
  });

  test('chengyu/network_proxy 通道返回系统代理决定', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(networkProxyChannel, (call) async {
      calls.add(call);
      if (call.method == 'resolveProxy') {
        final args = call.arguments as Map;
        expect(args['url'], 'https://www.youtube.com/embed/dQw4w9WgXcQ');
        return 'PROXY 127.0.0.1:8080';
      }
      return null;
    });
    final rule = await const AndroidSystemProxyResolver().resolve(
      Uri.parse('https://www.youtube.com/embed/dQw4w9WgXcQ'),
    );
    expect(rule, 'PROXY 127.0.0.1:8080');
    expect(calls.map((call) => call.method), ['resolveProxy']);
  });
}
