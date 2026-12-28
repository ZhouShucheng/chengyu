import 'package:flutter_test/flutter_test.dart';
import 'package:chengyu_app/capabilities/files/app_files.dart';
import 'package:chengyu_app/capabilities/music_library/music_library.dart';
import 'package:chengyu_app/features/music/session/music_library_controller.dart';
import 'package:chengyu_app/features/music/session/music_library_store.dart';
import 'package:chengyu_app/features/music/session/music_sources.dart';
import 'package:chengyu_app/features/music/session/music_track.dart';

import '../support/fake_ios_files.dart';
import '../support/fake_music_library.dart';

LocalMusicItem _item(
  String id,
  String title, {
  String folder = 'Music',
  String? filePath,
  String? artist = '歌手',
  Duration duration = const Duration(minutes: 3),
}) => LocalMusicItem(
  id: id,
  uri: 'content://media/external/audio/media/$id',
  title: title,
  artist: artist,
  duration: duration,
  folder: folder,
  filePath: filePath,
  modifiedAt: DateTime(2026, 12, 20, 10),
);

void main() {
  test('本地音乐 JSON 存储保存模式、文件夹与扫描缓存并可重新读取', () async {
    final files = FakeIosFiles();
    final store = JsonMusicLibraryStore(files: files);
    await store.save(
      MusicLibraryData(
        mode: MusicLibraryMode.folders,
        folders: const [MusicFolder(uri: 'tree://music', name: 'Music')],
        askedAudioPermission: true,
        allItems: [
          _item('1', '晴天', filePath: '/storage/emulated/0/Music/a.mp3'),
        ],
        folderItems: [_item('2', '夜曲', folder: 'Music/周杰伦')],
      ),
    );
    expect(
      files.files.containsKey(
        '/library/application-support/music-library.json',
      ),
      isTrue,
    );
    final loaded = await JsonMusicLibraryStore(files: files).load();
    expect(loaded, isNotNull);
    expect(loaded!.mode, MusicLibraryMode.folders);
    expect(loaded.artistFolder, isNull);
    expect(loaded.albumFolder, isNull);
    expect(loaded.folders.single.name, 'Music');
    expect(loaded.askedAudioPermission, isTrue);
    expect(loaded.allItems.single.title, '晴天');
    expect(loaded.allItems.single.filePath, '/storage/emulated/0/Music/a.mp3');
    expect(loaded.folderItems.single.folder, 'Music/周杰伦');
    expect(loaded.folderItems.single.duration, const Duration(minutes: 3));

    files.files['/library/application-support/music-library.json'] = '{bad';
    expect(await JsonMusicLibraryStore(files: files).load(), isNull);
  });

  test('全部音乐模式按权限扫描、按文件去重并持久化缓存', () async {
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
      allItems: [
        _item('1', '晴天', filePath: '/storage/emulated/0/Music/a.mp3'),
        _item('2', '晴天副本', filePath: '/storage/emulated/0/Music/a.mp3'),
        _item('3', '夜曲'),
      ],
    );
    final store = MemoryMusicLibraryStore();
    final controller = MusicLibraryController(library: library, store: store);
    addTearDown(controller.dispose);

    await controller.load();
    expect(controller.mode, MusicLibraryMode.all);
    expect(controller.permission, MusicLibraryPermission.granted);
    expect(controller.items, isEmpty);

    await controller.refresh();
    expect(library.allScans, 1);
    expect(controller.items.map((item) => item.title), ['晴天', '夜曲']);
    expect(store.data, isNotNull);
    expect(store.data!.allItems.length, 2);
    expect(controller.scanning, isFalse);

    // 重新创建控制器可先显示缓存。
    final reopened = MusicLibraryController(
      library: FakeMusicLibrary(permission: MusicLibraryPermission.granted),
      store: store,
    );
    addTearDown(reopened.dispose);
    await reopened.load();
    expect(reopened.items.map((item) => item.title), ['晴天', '夜曲']);
  });

  test('未授权时不扫描全部音乐；请求权限后自动刷新并记住已请求', () async {
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.denied,
      requestResult: MusicLibraryPermission.granted,
      allItems: [_item('1', '晴天', filePath: '/storage/emulated/0/Music/a.mp3')],
    );
    final store = MemoryMusicLibraryStore();
    final controller = MusicLibraryController(library: library, store: store);
    addTearDown(controller.dispose);

    await controller.load();
    await controller.refresh();
    expect(library.allScans, 0);
    expect(controller.items, isEmpty);

    final permission = await controller.requestPermission();
    expect(permission, MusicLibraryPermission.granted);
    expect(library.permissionRequests, 1);
    expect(library.allScans, 1);
    expect(controller.askedAudioPermission, isTrue);
    expect(store.data!.askedAudioPermission, isTrue);
    expect(controller.items.single.title, '晴天');
  });

  test('指定文件夹模式添加、去重、移除文件夹并只扫描已添加目录', () async {
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.denied,
      allItems: [_item('1', '不应出现')],
      folderItems: [_item('2', '文件夹歌曲', folder: 'Music/周杰伦')],
    )..nextFolder = const MusicFolder(uri: 'tree://music', name: 'Music');
    final store = MemoryMusicLibraryStore(
      const MusicLibraryData(mode: MusicLibraryMode.folders),
    );
    final controller = MusicLibraryController(library: library, store: store);
    addTearDown(controller.dispose);

    await controller.load();
    // 文件夹模式不需要系统音频权限。
    await controller.refresh();
    expect(library.folderScans, 0);
    expect(controller.items, isEmpty);

    await controller.addFolder();
    expect(controller.folders.single.name, 'Music');
    expect(library.folderScans, 1);
    expect(library.scannedTreeUris, ['tree://music']);
    expect(controller.items.single.title, '文件夹歌曲');

    // 重复选择同一文件夹会被忽略。
    library.nextFolder = const MusicFolder(uri: 'tree://music', name: 'Music');
    await controller.addFolder();
    expect(controller.folders.length, 1);

    await controller.removeFolder('tree://music');
    expect(library.releasedTreeUris, ['tree://music']);
    expect(controller.folders, isEmpty);
    expect(controller.items, isEmpty);
    expect(store.data!.folders, isEmpty);
  });

  test('切换来源模式恢复对应缓存，并只刷新有权限 / 有文件夹的模式', () async {
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
      allItems: [
        _item('1', '全部歌曲', filePath: '/storage/emulated/0/Music/all.mp3'),
      ],
      folderItems: [_item('2', '文件夹歌曲', folder: 'Music')],
    );
    final store = MemoryMusicLibraryStore();
    final controller = MusicLibraryController(library: library, store: store);
    addTearDown(controller.dispose);

    await controller.load();
    await controller.refresh();
    expect(controller.items.single.title, '全部歌曲');

    await controller.setMode(MusicLibraryMode.folders);
    expect(controller.items, isEmpty);
    expect(library.folderScans, 0);

    library.nextFolder = const MusicFolder(uri: 'tree://music', name: 'Music');
    await controller.addFolder();
    expect(controller.items.single.title, '文件夹歌曲');
    expect(controller.mode, MusicLibraryMode.folders);

    await controller.setMode(MusicLibraryMode.all);
    expect(controller.items.single.title, '全部歌曲');
    expect(library.allScans, 2);
    expect(store.data!.mode, MusicLibraryMode.all);
  });

  test('扫描失败时保留已有缓存并暴露错误文案', () async {
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
      allItems: [
        _item('1', '缓存歌曲', filePath: '/storage/emulated/0/Music/a.mp3'),
      ],
    );
    final store = MemoryMusicLibraryStore();
    final controller = MusicLibraryController(library: library, store: store);
    addTearDown(controller.dispose);

    await controller.load();
    await controller.refresh();
    expect(controller.items.single.title, '缓存歌曲');

    library.listError = StateError('扫描失败');
    await controller.refresh();
    expect(controller.error, isNotNull);
    expect(controller.items.single.title, '缓存歌曲');
    expect(controller.scanning, isFalse);
  });

  test('同一文件在已下载与本地音乐间共享播放身份与进度 key', () {
    final item = _item(
      '1',
      '同一首',
      filePath: '/storage/emulated/0/Download/chengyu/song.m4a',
    );
    final local = localMusicTrack(item);
    const downloaded = MusicTrack(
      title: '同一首',
      location: DownloadLocation.file(
        '/storage/emulated/0/Download/chengyu/song.m4a',
      ),
    );
    expect(local.location.kind, DownloadLocationKind.contentUri);
    expect(local.progressKey, downloaded.progressKey);
    expect(local, downloaded);
    expect(local.cover, 'embedded:${item.uri}');
  });

  test('艺术家 / 专辑各自记来源文件夹：互不影响，切换后持久化并可重新读取', () async {
    final store = MemoryMusicLibraryStore(
      const MusicLibraryData(
        folders: [MusicFolder(uri: 'tree://music', name: 'Music')],
      ),
    );
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
    );
    final controller = MusicLibraryController(library: library, store: store);
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.sourceFor(artist: true), MusicLibraryMode.all);

    await controller.setViewFolder('tree://music', artist: true);
    expect(controller.artistFolder, 'tree://music');
    expect(controller.albumFolder, isNull);
    expect(controller.sourceFor(artist: true), MusicLibraryMode.folders);
    expect(controller.sourceFor(artist: false), MusicLibraryMode.all);
    // 歌曲列表的来源不受影响。
    expect(controller.mode, MusicLibraryMode.all);
    expect(store.data!.artistFolder, 'tree://music');

    await controller.setViewFolder('tree://music', artist: false);
    expect(store.data!.albumFolder, 'tree://music');

    final reloaded = MusicLibraryController(
      library: FakeMusicLibrary(permission: MusicLibraryPermission.granted),
      store: store,
    );
    addTearDown(reloaded.dispose);
    await reloaded.load();
    expect(reloaded.artistFolder, 'tree://music');
    expect(reloaded.albumFolder, 'tree://music');
    expect(reloaded.mode, MusicLibraryMode.all);
  });

  test('文件夹被移除后艺术家 / 专辑来源回落全部音乐', () async {
    final store = MemoryMusicLibraryStore(
      const MusicLibraryData(
        artistFolder: 'tree://music',
        albumFolder: 'tree://music',
        folders: [MusicFolder(uri: 'tree://music', name: 'Music')],
      ),
    );
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
    );
    final controller = MusicLibraryController(library: library, store: store);
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.artistFolder, 'tree://music');

    await controller.removeFolder('tree://music');
    expect(controller.artistFolder, isNull);
    expect(controller.albumFolder, isNull);
    expect(store.data!.artistFolder, isNull);
    expect(store.data!.albumFolder, isNull);

    // 载入时文件夹已不在授权列表里，也回落全部音乐。
    final stale = MusicLibraryController(
      library: FakeMusicLibrary(permission: MusicLibraryPermission.granted),
      store: MemoryMusicLibraryStore(
        const MusicLibraryData(artistFolder: 'tree://gone'),
      ),
    );
    addTearDown(stale.dispose);
    await stale.load();
    expect(stale.artistFolder, isNull);
  });

  test('itemsInFolder 只保留该文件夹（含子目录）的条目', () async {
    final store = MemoryMusicLibraryStore(
      const MusicLibraryData(
        folders: [
          MusicFolder(uri: 'tree://music', name: 'Music'),
          MusicFolder(uri: 'tree://music2', name: 'Music2'),
        ],
        folderItems: [
          LocalMusicItem(
            id: '1',
            uri: 'content://media/external/audio/media/1',
            title: '根目录',
            folder: 'Music',
          ),
          LocalMusicItem(
            id: '2',
            uri: 'content://media/external/audio/media/2',
            title: '子目录',
            folder: 'Music/周杰伦',
          ),
          LocalMusicItem(
            id: '3',
            uri: 'content://media/external/audio/media/3',
            title: '同前缀',
            folder: 'Music2/别的',
          ),
        ],
      ),
    );
    final controller = MusicLibraryController(
      library: FakeMusicLibrary(permission: MusicLibraryPermission.granted),
      store: store,
    );
    addTearDown(controller.dispose);
    await controller.load();

    expect(controller.itemsInFolder('tree://music').map((item) => item.title), [
      '根目录',
      '子目录',
    ]);
    expect(controller.countInFolder('tree://music'), 2);
    expect(controller.countInFolder('tree://music2'), 1);
    // 未知 uri 退回整路缓存，而不是空列表。
    expect(controller.itemsInFolder('tree://gone').length, 3);
  });

  test('refreshSource 只更新那一路缓存，不改动歌曲列表来源', () async {
    final library = FakeMusicLibrary(
      permission: MusicLibraryPermission.granted,
      allItems: [_item('1', '晴天')],
      folderItems: [_item('2', '夜曲')],
    );
    final store = MemoryMusicLibraryStore(
      const MusicLibraryData(
        mode: MusicLibraryMode.all,
        folders: [MusicFolder(uri: 'tree://music', name: 'Music')],
      ),
    );
    final controller = MusicLibraryController(library: library, store: store);
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.itemsFor(MusicLibraryMode.all), isEmpty);

    await controller.refreshSource(MusicLibraryMode.folders);
    expect(controller.itemsFor(MusicLibraryMode.folders).single.title, '夜曲');
    expect(controller.itemsFor(MusicLibraryMode.all), isEmpty);
    expect(controller.mode, MusicLibraryMode.all);
    expect(controller.items, isEmpty);

    await controller.refreshSource(MusicLibraryMode.all);
    expect(controller.itemsFor(MusicLibraryMode.all).single.title, '晴天');
    expect(controller.items.single.title, '晴天');
    expect(library.folderScans, 1);
    expect(library.allScans, 1);
  });
}
