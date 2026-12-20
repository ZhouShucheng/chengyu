import 'dart:typed_data';

import 'music_library_types.dart';

/// 不支持的平台（Web / 桌面）：本地音乐扫描不可用。
class UnsupportedMusicLibrary implements MusicLibrary {
  const UnsupportedMusicLibrary();

  @override
  bool get supported => false;

  @override
  Future<MusicLibraryPermission> permissionStatus() async =>
      MusicLibraryPermission.denied;

  @override
  Future<MusicLibraryPermission> requestPermission() async =>
      MusicLibraryPermission.denied;

  @override
  Future<void> openSettings() async {}

  @override
  Future<List<LocalMusicItem>> listAllMusic() async => const [];

  @override
  Future<List<LocalMusicItem>> listMusicInFolders(
    List<String> treeUris,
  ) async => const [];

  @override
  Future<MusicFolder?> pickFolder() async => null;

  @override
  Future<void> releaseFolder(String treeUri) async {}

  @override
  Future<Uint8List?> loadArtwork(String uri) async => null;
}

MusicLibrary createMusicLibrary() => const UnsupportedMusicLibrary();
