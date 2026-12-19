import 'dart:typed_data';

import 'video_library_types.dart';

/// 不支持读取系统媒体库的平台（Web / 桌面测试）。
class UnsupportedVideoLibrary implements VideoLibrary {
  const UnsupportedVideoLibrary();

  @override
  bool get supported => false;

  @override
  Future<VideoLibraryPermission> permissionStatus() async =>
      VideoLibraryPermission.denied;

  @override
  Future<VideoLibraryPermission> requestPermission() async =>
      VideoLibraryPermission.denied;

  @override
  Future<void> openSettings() async {}

  @override
  Future<List<LocalVideoItem>> listVideos() async => const [];

  @override
  Future<Uint8List?> loadThumbnail(
    String uri, {
    int width = 320,
    int height = 320,
  }) async => null;
}

VideoLibrary createVideoLibrary() => const UnsupportedVideoLibrary();
