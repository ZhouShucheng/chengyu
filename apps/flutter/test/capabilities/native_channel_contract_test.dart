import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/merge/merge.dart';
import 'package:chengyu_app/capabilities/network/system_proxy.dart';
import 'package:chengyu_app/capabilities/notify/notify.dart';
import 'package:chengyu_app/capabilities/playback/media3_video_io.dart';
import 'package:chengyu_app/capabilities/files/text_decoding.dart';
import 'package:chengyu_app/capabilities/playback/background_playback.dart';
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
  const media3Channel = MethodChannel('chengyu/media3_player');
  const videoLibraryChannel = MethodChannel('chengyu/video_library');
  const networkProxyChannel = MethodChannel('chengyu/network_proxy');
  const videoFramesChannel = MethodChannel('chengyu/video_frames');
  const backgroundPlaybackChannel = MethodChannel(
    'chengyu/background_playback',
  );
  const textCodecChannel = MethodChannel('chengyu/text_codec');

  tearDown(() {
    messenger.setMockMethodCallHandler(filesChannel, null);
    messenger.setMockMethodCallHandler(notifyChannel, null);
    messenger.setMockMethodCallHandler(vaultChannel, null);
    messenger.setMockMethodCallHandler(ffmpegChannel, null);
    messenger.setMockMethodCallHandler(appChannel, null);
    messenger.setMockMethodCallHandler(playerSystemChannel, null);
    messenger.setMockMethodCallHandler(media3Channel, null);
    messenger.setMockMethodCallHandler(videoLibraryChannel, null);
    messenger.setMockMethodCallHandler(networkProxyChannel, null);
    messenger.setMockMethodCallHandler(videoFramesChannel, null);
    messenger.setMockMethodCallHandler(backgroundPlaybackChannel, null);
    messenger.setMockMethodCallHandler(textCodecChannel, null);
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
    expect(await merger.version(), 'ffmpeg version test');

    expect(calls.map((call) => call.method), ['run', 'run', 'run']);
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
    expect((calls[2].arguments as Map)['args'], ['-version']);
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

  test('chengyu/player_system 画中画能力与状态回调契约', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(playerSystemChannel, (call) async {
      calls.add(call);
      if (call.method == 'isPictureInPictureSupported') return true;
      if (call.method == 'enterPictureInPicture') return true;
      return null;
    });
    final system = createPlayerSystem();
    expect(await system.supportsPictureInPicture(), isTrue);
    expect(await system.enterPictureInPicture(aspectRatio: 9 / 16), isTrue);
    expect(calls.map((call) => call.method), [
      'isPictureInPictureSupported',
      'enterPictureInPicture',
    ]);
    expect(calls[1].arguments, {'aspectRatio': 9 / 16});

    final events = <bool>[];
    final subscription = system.pictureInPictureChanges.listen(events.add);
    addTearDown(subscription.cancel);
    await messenger.handlePlatformMessage(
      'chengyu/player_system',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('pipChanged', {'active': true}),
      ),
      (_) {},
    );
    await messenger.handlePlatformMessage(
      'chengyu/player_system',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('pipChanged', {'active': false}),
      ),
      (_) {},
    );
    await Future<void>.delayed(Duration.zero);
    expect(events, [true, false]);
  });

  test('chengyu/media3_player 播放、音轨 / 字幕、滤镜、均衡器、解码器契约', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(media3Channel, (call) async {
      calls.add(call);
      if (call.method == 'create') {
        return {'playerId': 7, 'textureId': 11};
      }
      if (call.method == 'getState') {
        return {
          'initialized': true,
          'playing': false,
          'buffering': false,
          'completed': false,
          'positionMs': 1200,
          'durationMs': 60000,
          'bufferedEndMs': 8000,
          'speed': 1,
          'volume': 1,
          'width': 1080,
          'height': 1920,
          'rotationDegrees': 0,
          'decoderName': 'c2.android.avc.decoder',
          'equalizerSupported': true,
          'audioTracks': [
            {
              'id': 'audio:0:0',
              'label': '中文',
              'language': 'zh',
              'codec': 'mp4a.40.2',
              'channels': 2,
              'selected': true,
            },
            {
              'id': 'audio:0:1',
              'label': 'English',
              'language': 'en',
              'codec': 'mp4a.40.2',
              'channels': 6,
              'selected': false,
            },
          ],
          'subtitleTracks': [
            {
              'id': 'text:0:0',
              'label': '简体中文',
              'language': 'zh',
              'external': false,
              'selected': true,
            },
          ],
          'cues': ['第一行字幕'],
          'cueDetails': [
            {
              'text': '第一行字幕',
              'foregroundColor': 0xFFFFFF00,
              'backgroundColor': 0x80000000,
              'bold': true,
              'italic': true,
              'underline': true,
            },
          ],
          'chapters': [
            {'title': '开场', 'startMs': 0, 'endMs': 30000},
            {'title': '正片', 'startMs': 30000, 'endMs': 60000},
          ],
        };
      }
      return null;
    });

    final controller = await Media3VideoController.open(
      uri: '/videos/a.mp4',
      contentType: 'file',
    );
    expect(controller.position, const Duration(milliseconds: 1200));
    expect(controller.duration, const Duration(seconds: 60));
    expect(controller.aspectRatio, closeTo(1080 / 1920, 1e-6));
    expect(controller.bufferedRanges.single.end, const Duration(seconds: 8));
    expect(controller.supportsTracks, isTrue);
    expect(controller.supportsEqualizer, isTrue);
    expect(controller.audioTracks, hasLength(2));
    expect(controller.audioTracks.first.selected, isTrue);
    expect(controller.audioTracks[1].channels, 6);
    expect(controller.subtitleTracks.single.label, '简体中文');
    expect(controller.subtitleCues, ['第一行字幕']);
    expect(controller.subtitleCueDetails.single.bold, isTrue);
    expect(controller.subtitleCueDetails.single.italic, isTrue);
    expect(controller.subtitleCueDetails.single.foregroundColor, 0xFFFFFF00);
    expect(controller.chapters, hasLength(2));
    expect(controller.chapters.first.title, '开场');
    expect(controller.chapters.last.start, const Duration(seconds: 30));
    expect(controller.decoderName, 'c2.android.avc.decoder');

    await controller.selectAudioTrack('audio:0:1');
    await controller.selectSubtitleTrack(null);
    await controller.addExternalSubtitle(
      path: '/tmp/sub.vtt',
      label: 'Demo',
      language: 'zh',
      mimeType: 'text/vtt',
    );
    await controller.setVideoFilter(
      const VideoFilterSettings(
        brightness: 0.2,
        contrast: -0.1,
        saturation: 0.3,
      ),
    );
    await controller.setEqualizer(
      const VideoEqualizerSettings(
        enabled: true,
        bands: [0.1, 0.2, 0.3, 0.4, 0.5],
      ),
    );
    await controller.setDecoderPreference(VideoDecoderPreference.software);
    await controller.play();
    await controller.pause();
    await controller.seek(const Duration(seconds: 3));
    await controller.setSpeed(1.5);
    await controller.setVolume(0.2);
    await controller.close();

    final actionable = calls
        .where((call) => call.method != 'getState')
        .toList(growable: false);
    expect(actionable.map((call) => call.method), [
      'create',
      'selectAudioTrack',
      'selectSubtitleTrack',
      'addSubtitle',
      'setVideoFilter',
      'setEqualizer',
      'setDecoderPreference',
      'play',
      'pause',
      'seek',
      'setSpeed',
      'setVolume',
      'dispose',
    ]);
    expect(actionable[0].arguments, {
      'uri': '/videos/a.mp4',
      'contentType': 'file',
    });
    expect(actionable[1].arguments, {'playerId': 7, 'trackId': 'audio:0:1'});
    expect(actionable[2].arguments, {'playerId': 7, 'trackId': null});
    expect(actionable[3].arguments, {
      'playerId': 7,
      'path': '/tmp/sub.vtt',
      'label': 'Demo',
      'language': 'zh',
      'mimeType': 'text/vtt',
    });
    expect(actionable[4].arguments, {
      'playerId': 7,
      'brightness': 0.2,
      'contrast': -0.1,
      'saturation': 0.3,
      'hue': 0.0,
      'gamma': 0.0,
      'sharpen': 0.0,
    });
    expect(actionable[5].arguments, {
      'playerId': 7,
      'enabled': true,
      'bands': [0.1, 0.2, 0.3, 0.4, 0.5],
    });
    expect(actionable[6].arguments, {'playerId': 7, 'preference': 'software'});
    expect(actionable[7].arguments, {'playerId': 7});
    expect(actionable[9].arguments, {'playerId': 7, 'positionMs': 3000});
    expect(actionable[10].arguments, {'playerId': 7, 'speed': 1.5});
    expect(actionable[11].arguments, {'playerId': 7, 'volume': 0.2});
    expect(actionable[12].arguments, {'playerId': 7});
  });

  test('chengyu/media3_player 原生错误映射为可读失败并释放', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(media3Channel, (call) async {
      calls.add(call);
      if (call.method == 'create') {
        return {'playerId': 9, 'textureId': 4};
      }
      if (call.method == 'getState') {
        return {
          'initialized': false,
          'error': {'code': '2001', 'message': '网络不可用'},
        };
      }
      return null;
    });
    await expectLater(
      Media3VideoController.open(uri: '/videos/b.mp4', contentType: 'file'),
      throwsA(
        isA<MediaPlaybackFailure>().having(
          (failure) => failure.kind,
          'kind',
          MediaPlaybackFailureKind.network,
        ),
      ),
    );
    expect(calls.map((call) => call.method), ['create', 'getState', 'dispose']);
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

  test('chengyu/video_frames 精确截图传滤镜参数并返回图像字节', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(videoFramesChannel, (call) async {
      calls.add(call);
      if (call.method == 'captureFrame') return Uint8List.fromList([1, 2, 3]);
      return null;
    });
    messenger.setMockMethodCallHandler(media3Channel, (call) async {
      if (call.method == 'create') {
        return {'playerId': 5, 'textureId': 2};
      }
      if (call.method == 'getState') {
        return {'initialized': true, 'positionMs': 4200, 'durationMs': 10000};
      }
      return null;
    });
    final controller = await Media3VideoController.open(
      uri: '/videos/shot.mp4',
      contentType: 'file',
      location: DownloadLocation.file('/videos/shot.mp4'),
    );
    final bytes = await controller.captureFrame(
      filter: const VideoFilterSettings(
        brightness: 0.1,
        hue: 0.2,
        gamma: 0.3,
        sharpen: 0.4,
      ),
    );
    expect(bytes, [1, 2, 3]);
    final call = calls.singleWhere((item) => item.method == 'captureFrame');
    expect(call.arguments, {
      'location': '/videos/shot.mp4',
      'contentUri': false,
      'timeMs': 4200,
      'brightness': 0.1,
      'contrast': 0.0,
      'saturation': 0.0,
      'hue': 0.2,
      'gamma': 0.3,
      'sharpen': 0.4,
    });
    await controller.close();
  });

  test('chengyu/background_playback 前台服务方法与通知动作回传契约', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(backgroundPlaybackChannel, (call) async {
      calls.add(call);
      return null;
    });
    final service = MethodChannelBackgroundPlaybackService();
    final actions = <BackgroundPlaybackAction>[];
    final subscription = service.actions.listen(actions.add);
    addTearDown(subscription.cancel);
    await service.start(title: '标题', text: '第 1 集', playing: true);
    await service.update(title: '标题', text: '第 1 集', playing: false);
    await service.stop();
    expect(calls.map((call) => call.method), ['start', 'update', 'stop']);
    expect(calls.first.arguments, {
      'title': '标题',
      'text': '第 1 集',
      'playing': true,
    });
    expect((calls[1].arguments as Map)['playing'], isFalse);

    await messenger.handlePlatformMessage(
      'chengyu/background_playback',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('action', 'pause'),
      ),
      (_) {},
    );
    await messenger.handlePlatformMessage(
      'chengyu/background_playback',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('action', 'play'),
      ),
      (_) {},
    );
    await messenger.handlePlatformMessage(
      'chengyu/background_playback',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('action', 'stop'),
      ),
      (_) {},
    );
    await Future<void>.delayed(Duration.zero);
    expect(actions, [
      BackgroundPlaybackAction.pause,
      BackgroundPlaybackAction.play,
      BackgroundPlaybackAction.stop,
    ]);
  });

  test('chengyu/text_codec 编码探测与平台代码页解码契约', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(textCodecChannel, (call) async {
      calls.add(call);
      if (call.method == 'decode') {
        final args = call.arguments as Map;
        return '解码-${args['encoding']}';
      }
      return null;
    });
    final decoded = await decodeTextBytes([
      0xC4,
      0xE3,
      0xBA,
      0xC3,
    ], encoding: 'gb18030');
    expect(decoded.text, '解码-gb18030');
    expect(decoded.encoding, 'gb18030');
    expect(calls.single.method, 'decode');
    expect(
      (calls.single.arguments as Map)['bytes'],
      base64Encode([0xC4, 0xE3, 0xBA, 0xC3]),
    );
    expect((calls.single.arguments as Map)['encoding'], 'gb18030');
  });
}
