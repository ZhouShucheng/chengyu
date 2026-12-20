import 'dart:typed_data';

import 'package:chengyu_app/capabilities/music_library/music_library.dart';

/// 测试用本地音乐能力：可配置权限、扫描结果、文件夹选择与异常。
class FakeMusicLibrary implements MusicLibrary {
  FakeMusicLibrary({
    this.supported = true,
    this.permission = MusicLibraryPermission.denied,
    this.requestResult = MusicLibraryPermission.granted,
    List<LocalMusicItem>? allItems,
    List<LocalMusicItem>? folderItems,
  }) : allItems = allItems ?? [],
       folderItems = folderItems ?? [];

  @override
  bool supported;

  MusicLibraryPermission permission;

  /// 调用 `requestPermission` 后返回的状态（同时写回 [permission]）。
  MusicLibraryPermission requestResult;

  List<LocalMusicItem> allItems;
  List<LocalMusicItem> folderItems;
  List<String> scannedTreeUris = [];
  List<String> releasedTreeUris = [];
  MusicFolder? nextFolder;
  int permissionRequests = 0;
  int allScans = 0;
  int folderScans = 0;
  int artworkLoads = 0;
  bool openedSettings = false;
  Uint8List? artworkBytes;
  Object? listError;

  @override
  Future<MusicLibraryPermission> permissionStatus() async => permission;

  @override
  Future<MusicLibraryPermission> requestPermission() async {
    permissionRequests += 1;
    permission = requestResult;
    return permission;
  }

  @override
  Future<void> openSettings() async {
    openedSettings = true;
  }

  @override
  Future<List<LocalMusicItem>> listAllMusic() async {
    allScans += 1;
    final error = listError;
    if (error != null) throw error;
    return List<LocalMusicItem>.of(allItems);
  }

  @override
  Future<List<LocalMusicItem>> listMusicInFolders(List<String> treeUris) async {
    folderScans += 1;
    scannedTreeUris = List<String>.of(treeUris);
    final error = listError;
    if (error != null) throw error;
    return List<LocalMusicItem>.of(folderItems);
  }

  @override
  Future<MusicFolder?> pickFolder() async {
    final folder = nextFolder;
    nextFolder = null;
    return folder;
  }

  @override
  Future<void> releaseFolder(String treeUri) async {
    releasedTreeUris.add(treeUri);
  }

  @override
  Future<Uint8List?> loadArtwork(String uri) async {
    artworkLoads += 1;
    return artworkBytes;
  }
}
