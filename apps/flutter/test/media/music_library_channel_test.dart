import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/music_library/music_library_io.dart';
import 'package:chengyu_app/capabilities/music_library/music_library_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('chengyu/music_library');

  test('本地音乐通道解析权限、音频列表、文件夹、封面与授权释放', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          switch (call.method) {
            case 'status':
              return 'denied';
            case 'requestPermission':
              return 'granted';
            case 'listAllMusic':
              return [
                {
                  'id': '1',
                  'uri': 'content://media/external/audio/media/1',
                  'title': '晴天',
                  'artist': '周杰伦',
                  'album': '',
                  'durationMs': 269000,
                  'modifiedAt': 1700000000,
                  'folder': 'Music/周杰伦',
                  'filePath': '/storage/emulated/0/Music/周杰伦/晴天.mp3',
                  'sizeBytes': 4096,
                },
                {'id': 'bad'},
              ];
            case 'listMusicInFolders':
              return [
                {
                  'id': 'content://tree/doc',
                  'uri': 'content://tree/doc',
                  'title': '夜曲',
                  'durationMs': 0,
                  'folder': 'Music',
                },
              ];
            case 'pickFolder':
              return {'uri': 'content://tree/music', 'name': 'Music'};
            case 'loadArtwork':
              return Uint8List.fromList([1, 2, 3]);
            default:
              return null;
          }
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    const library = ChannelMusicLibrary(supportedOverride: true);
    expect(await library.permissionStatus(), MusicLibraryPermission.denied);
    expect(await library.requestPermission(), MusicLibraryPermission.granted);

    final all = await library.listAllMusic();
    expect(all.length, 1);
    expect(all.single.displayTitle, '晴天');
    expect(all.single.displayArtist, '周杰伦');
    expect(all.single.displayFolder, 'Music/周杰伦');
    expect(all.single.duration, const Duration(minutes: 4, seconds: 29));
    expect(all.single.filePath, '/storage/emulated/0/Music/周杰伦/晴天.mp3');
    expect(all.single.displayFolder, isNotEmpty);

    final folders = await library.listMusicInFolders(['content://tree/music']);
    expect(folders.single.displayTitle, '夜曲');
    expect(folders.single.displayArtist, isNull);
    expect(folders.single.displayFolder, 'Music');

    final folder = await library.pickFolder();
    expect(folder?.name, 'Music');
    expect(folder?.uri, 'content://tree/music');

    expect(await library.loadArtwork('content://media/1'), [1, 2, 3]);

    await library.releaseFolder('content://tree/music');
    await library.openSettings();

    final folderCall = calls.firstWhere(
      (call) => call.method == 'listMusicInFolders',
    );
    expect(folderCall.arguments, {
      'uris': ['content://tree/music'],
    });
    final releaseCall = calls.firstWhere(
      (call) => call.method == 'releaseFolder',
    );
    expect(releaseCall.arguments, {'uri': 'content://tree/music'});
    expect(calls.any((call) => call.method == 'openSettings'), isTrue);
  });

  test('未支持的平台返回空数据且不调用通道', () async {
    var called = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          called = true;
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    const library = ChannelMusicLibrary(supportedOverride: false);
    expect(library.supported, isFalse);
    expect(await library.permissionStatus(), MusicLibraryPermission.denied);
    expect(await library.listAllMusic(), isEmpty);
    expect(await library.listMusicInFolders(['tree://a']), isEmpty);
    expect(await library.pickFolder(), isNull);
    expect(await library.loadArtwork('uri'), isNull);
    await library.releaseFolder('uri');
    await library.openSettings();
    expect(called, isFalse);
  });
}
