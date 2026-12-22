import 'dart:convert';

import 'package:chengyu_app/capabilities/music_cache/music_cache_storage.dart';

/// 内存实现的在线缓存文件能力：测试可控制下载内容、失败、移动失败与目录选择。
class FakeMusicCacheStorage implements MusicCacheStorage {
  FakeMusicCacheStorage({
    this.supported = true,
    this.supportsFolderPicker = true,
    this.pickedFolder,
  });

  @override
  bool supported;

  @override
  bool supportsFolderPicker;

  String? pickedFolder;

  String root = '/storage/Download';

  bool failPrepare = false;
  bool failMove = false;
  bool failDelete = false;
  String defaultDownloadContentType = 'audio/mpeg';
  List<int> defaultAudioBytes = const [1, 2, 3, 4];

  /// 自定义下载响应；返回 null 时使用默认字节。
  Future<MusicCacheDownloadResult> Function({
    required String url,
    required Map<String, String> headers,
    required String targetPath,
    MusicCacheCancelToken? cancelToken,
  })?
  downloadHandler;

  final Map<String, List<int>> files = {};
  final List<String> preparedFolders = [];
  final List<({String url, Map<String, String> headers, String targetPath})>
  downloads = [];
  final List<({String from, String to})> moves = [];

  @override
  String get defaultFolder => defaultMusicCacheFolder;

  @override
  String displayPath(String folder) {
    final normalized =
        normalizeMusicCacheFolder(folder) ?? defaultMusicCacheFolder;
    return 'Download/$normalized/';
  }

  @override
  String? normalizeFolder(String raw) => normalizeMusicCacheFolder(raw);

  @override
  Future<String?> pickFolder() async => pickedFolder;

  @override
  Future<String?> rootPath(String folder) async {
    if (!supported) return null;
    final normalized = normalizeMusicCacheFolder(folder);
    if (normalized == null) return null;
    return '$root/$normalized';
  }

  @override
  Future<String?> prepareFolder(String folder) async {
    if (!supported || failPrepare) return null;
    final normalized = normalizeMusicCacheFolder(folder);
    if (normalized == null) return null;
    preparedFolders.add(normalized);
    return '$root/$normalized';
  }

  @override
  Future<bool?> fileExists(String path) async => files.containsKey(path);

  @override
  Future<int?> fileSize(String path) async => files[path]?.length;

  @override
  Future<bool> deleteFile(String path) async {
    if (failDelete) return false;
    files.remove(path);
    return true;
  }

  @override
  Future<bool> moveFile(String fromPath, String toPath) async {
    if (failMove) return false;
    final data = files.remove(fromPath);
    if (data == null) return false;
    files[toPath] = data;
    moves.add((from: fromPath, to: toPath));
    return true;
  }

  @override
  Future<bool> writeText(String path, String text) async {
    files[path] = utf8.encode(text);
    return true;
  }

  @override
  Future<bool> writeBytes(String path, List<int> bytes) async {
    files[path] = List<int>.of(bytes);
    return true;
  }

  @override
  Future<String?> readText(String path) async {
    final data = files[path];
    if (data == null) return null;
    return utf8.decode(data);
  }

  @override
  Future<MusicCacheDownloadResult> downloadFile({
    required String url,
    required Map<String, String> headers,
    required String targetPath,
    MusicCacheCancelToken? cancelToken,
  }) async {
    downloads.add((
      url: url,
      headers: Map<String, String>.of(headers),
      targetPath: targetPath,
    ));
    if (cancelToken?.isCancelled ?? false) {
      return const MusicCacheDownloadResult.cancelled();
    }
    final handler = downloadHandler;
    if (handler != null) {
      final result = await handler(
        url: url,
        headers: headers,
        targetPath: targetPath,
        cancelToken: cancelToken,
      );
      if (result.ok && !(cancelToken?.isCancelled ?? false)) {
        files[targetPath] = List<int>.of(defaultAudioBytes);
      }
      return result;
    }
    if (cancelToken?.isCancelled ?? false) {
      return const MusicCacheDownloadResult.cancelled();
    }
    files[targetPath] = List<int>.of(defaultAudioBytes);
    return MusicCacheDownloadResult(
      ok: true,
      contentType: defaultDownloadContentType,
      bytes: defaultAudioBytes.length,
    );
  }

  @override
  Future<void> close() async {}
}
