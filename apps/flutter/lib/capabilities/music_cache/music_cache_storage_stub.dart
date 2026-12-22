import 'music_cache_types.dart';

class UnsupportedMusicCacheStorage implements MusicCacheStorage {
  const UnsupportedMusicCacheStorage();

  @override
  bool get supported => false;

  @override
  bool get supportsFolderPicker => false;

  @override
  String get defaultFolder => defaultMusicCacheFolder;

  @override
  String displayPath(String folder) {
    final normalized =
        normalizeMusicCacheFolder(folder) ?? defaultMusicCacheFolder;
    return '$normalized/';
  }

  @override
  String? normalizeFolder(String raw) => normalizeMusicCacheFolder(raw);

  @override
  Future<String?> pickFolder() async => null;

  @override
  Future<String?> rootPath(String folder) async => null;

  @override
  Future<String?> prepareFolder(String folder) async => null;

  @override
  Future<bool?> fileExists(String path) async => false;

  @override
  Future<int?> fileSize(String path) async => null;

  @override
  Future<bool> deleteFile(String path) async => true;

  @override
  Future<bool> moveFile(String fromPath, String toPath) async => false;

  @override
  Future<bool> writeText(String path, String text) async => false;

  @override
  Future<bool> writeBytes(String path, List<int> bytes) async => false;

  @override
  Future<String?> readText(String path) async => null;

  @override
  Future<MusicCacheDownloadResult> downloadFile({
    required String url,
    required Map<String, String> headers,
    required String targetPath,
    MusicCacheCancelToken? cancelToken,
  }) async => const MusicCacheDownloadResult.failed();

  @override
  Future<void> close() async {}
}

MusicCacheStorage createMusicCacheStorage() =>
    const UnsupportedMusicCacheStorage();
